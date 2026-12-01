// Request handling for the AI Studio Worker.
//   POST /v1/generate  { subject, style, mood, depth?, requestId }  ->  { image, contentType, width, height, quota }
//   GET  /v1/quota[?refresh=1]                                      ->  { plan, limit, used, remaining, resetsAt, available }
// Both require `Authorization: Bearer <Firebase ID token>`. Generation is Pro-only. Nothing is logged.

import { AuthError, googleKeyStore, verifyFirebaseToken } from "./auth.js";
import { assemblePrompt, parseSelection } from "./prompts.js";
import { PRO_MONTHLY, dayKey, freeAllowance, parsePositive } from "./quota.js";
import { isProSubscriber } from "./revenuecat.js";

export const MODEL = "@cf/black-forest-labs/flux-2-klein-9b";
export const IMAGE_WIDTH = 880;
export const IMAGE_HEIGHT = 1904;
export const MAX_BODY_BYTES = 512;
const MAX_IMAGE_BASE64 = Math.ceil((8 * 1024 * 1024) / 3) * 4;
const REQUEST_ID = /^[A-Za-z0-9-]{16,64}$/;

const HEADERS = {
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store",
  "x-content-type-options": "nosniff",
  "referrer-policy": "no-referrer",
  "content-security-policy": "default-src 'none'; frame-ancestors 'none'",
};

const json = (status, body) => new Response(JSON.stringify(body), { status, headers: HEADERS });
const errorResponse = (status, code, extra = {}) => json(status, { error: code, ...extra });

async function readBoundedText(request, limit) {
  if (Number(request.headers.get("content-length") ?? "0") > limit) return null;
  if (!request.body) return "";
  const reader = request.body.getReader();
  const chunks = [];
  let total = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > limit) {
      await reader.cancel();
      return null;
    }
    chunks.push(value);
  }
  const bytes = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return new TextDecoder("utf-8", { fatal: true }).decode(bytes);
}

/** Splits the generate body into the curated selection and the client's idempotency key. */
export function parseGenerateBody(body) {
  if (body === null || typeof body !== "object" || Array.isArray(body)) return null;
  const { requestId, ...rest } = body;
  if (typeof requestId !== "string" || !REQUEST_ID.test(requestId)) return null;
  const selection = parseSelection(rest);
  return selection ? { selection, requestId } : null;
}

export function sniffImageType(base64) {
  if (typeof base64 !== "string") return null;
  if (base64.startsWith("/9j/")) return "image/jpeg";
  if (base64.startsWith("iVBORw0KGgo")) return "image/png";
  if (base64.startsWith("UklGR")) return "image/webp";
  return null;
}

function randomSeed() {
  return crypto.getRandomValues(new Uint32Array(1))[0] % 2_147_483_647;
}

/** Calls Workers AI. FLUX.2 [klein] takes multipart input even for a prompt-only request. */
export async function runWorkersAI(ai, prompt, seed) {
  const form = new FormData();
  form.append("prompt", prompt);
  form.append("width", String(IMAGE_WIDTH));
  form.append("height", String(IMAGE_HEIGHT));
  form.append("seed", String(seed));
  const encoded = new Response(form);
  const result = await ai.run(MODEL, { multipart: { body: encoded.body, contentType: encoded.headers.get("content-type") } });
  return result?.image;
}

/** Expands an IPv6 address into eight 16-bit groups, or returns null. */
export function ipv6Groups(address) {
  if (typeof address !== "string" || !address.includes(":")) return null;
  let text = address.split("%")[0].toLowerCase();
  const v4 = text.match(/(\d+)\.(\d+)\.(\d+)\.(\d+)$/);
  if (v4) {
    const [a, b, c, d] = v4.slice(1).map(Number);
    if ([a, b, c, d].some((n) => n > 255)) return null;
    text = text.slice(0, -v4[0].length) + `${((a << 8) | b).toString(16)}:${((c << 8) | d).toString(16)}`;
  }
  const halves = text.split("::");
  if (halves.length > 2) return null;
  const head = halves[0] ? halves[0].split(":") : [];
  const tail = halves.length === 2 && halves[1] ? halves[1].split(":") : [];
  const missing = 8 - head.length - tail.length;
  if (halves.length === 1 ? missing !== 0 : missing < 1) return null;
  const groups = [...head, ...Array(halves.length === 2 ? missing : 0).fill("0"), ...tail];
  if (groups.some((group) => !/^[0-9a-f]{1,4}$/.test(group))) return null;
  return groups.map((group) => group.padStart(4, "0"));
}

/** Rate-limit key: the full IPv4 address, or the /64 network of an IPv6 address. */
export function rateLimitKey(address) {
  const groups = ipv6Groups(address);
  if (groups) return `${groups.slice(0, 4).join(":")}::/64`;
  return typeof address === "string" && address.length > 0 && address.length <= 64 ? address : "unknown";
}

/** The app sends `?refresh=1` when its own purchase state says Pro, so a fresh buyer is not held back by a cached "no". */
function wantsRefresh(request) {
  return new URL(request.url).searchParams.get("refresh") === "1";
}

function projectsFrom(env) {
  return String(env.FIREBASE_PROJECTS ?? "").split(",").map((item) => item.trim()).filter(Boolean);
}

/** Builds the fetch handler. Dependencies are injectable so tests run without the network. */
export function createHandler(deps = {}) {
  const keyStore = deps.getKey ?? googleKeyStore();
  const now = deps.now ?? (() => Date.now());
  const userState = deps.userState ?? ((env, name) => env.USER_STATE.get(env.USER_STATE.idFromName(name)));
  const dailyCap = deps.dailyCap ?? ((env) => env.DAILY_CAP_STATE.get(env.DAILY_CAP_STATE.idFromName("global")));
  const lookupPro = deps.lookupPro ?? ((uid, env) => isProSubscriber(uid, { apiKey: env.REVENUECAT_PUBLIC_KEY }));
  const runModel = deps.runModel ?? ((env, prompt, seed) => runWorkersAI(env.AI, prompt, seed));

  async function withinRateLimit(request, env) {
    if (deps.rateLimit) return deps.rateLimit(request);
    if (!env.IP_LIMIT) return false; // unconfigured: closed
    const key = rateLimitKey(request.headers.get("cf-connecting-ip"));
    const { success } = await env.IP_LIMIT.limit({ key });
    return success;
  }

  async function authenticate(request, env) {
    const match = (request.headers.get("authorization") ?? "").match(/^Bearer ([A-Za-z0-9._-]+)$/);
    if (!match) throw new AuthError("missing");
    return verifyFirebaseToken(match[1], {
      projects: projectsFrom(env),
      nowSeconds: Math.floor(now() / 1000),
      getKey: keyStore,
    });
  }

  /** Pro status, cached in the user's object (10 min Pro, 2 min not Pro). `refresh` skips a cached "no". */
  async function proStatus(user, uid, env, refresh) {
    const cached = await user.cachedPro(now());
    if (cached === true || (cached === false && !refresh)) return cached;
    const value = await lookupPro(uid, env);
    await user.storePro(value, now());
    return value;
  }

  async function quota(request, env) {
    const { uid, project } = await authenticate(request, env);
    const user = userState(env, `${project}:${uid}`);
    let isPro;
    try {
      isPro = await proStatus(user, uid, env, wantsRefresh(request));
    } catch {
      return errorResponse(503, "busy");
    }
    const available = await dailyCap(env).open({ day: dayKey(new Date(now())), cap: parsePositive(env.DAILY_CAP) });
    const current = isPro ? await user.usage({ limit: PRO_MONTHLY, nowMs: now() }) : freeAllowance();
    return json(200, { ...current, available });
  }

  async function generate(request, env) {
    const text = await readBoundedText(request, MAX_BODY_BYTES);
    if (text === null) return errorResponse(413, "payload_too_large");
    const { uid, project } = await authenticate(request, env);
    if (!(request.headers.get("content-type") ?? "").startsWith("application/json")) {
      return errorResponse(415, "unsupported_media_type");
    }
    let parsed;
    try {
      parsed = parseGenerateBody(JSON.parse(text));
    } catch {
      parsed = null;
    }
    if (!parsed) return errorResponse(400, "invalid_request");
    const { selection, requestId } = parsed;
    const user = userState(env, `${project}:${uid}`);

    // A retry of a request that already finished gets the same image without a second charge.
    const finished = await user.result(requestId, now());
    if (finished) return success(finished, await user.usage({ limit: PRO_MONTHLY, nowMs: now() }));

    let isPro;
    try {
      isPro = await proStatus(user, uid, env, wantsRefresh(request));
    } catch {
      return errorResponse(503, "busy");
    }
    if (!isPro) return errorResponse(403, "pro_required", { quota: freeAllowance() });

    const reservation = await user.reserve({ requestId, limit: PRO_MONTHLY, nowMs: now() });
    if (reservation.status === "finished") return success(reservation, await user.usage({ limit: PRO_MONTHLY, nowMs: now() }));
    if (reservation.status === "in_progress") return errorResponse(409, "in_progress");
    if (reservation.status === "retry_limit") return errorResponse(422, "retry_limit");
    if (reservation.status === "quota") return errorResponse(429, "quota_exceeded", { quota: reservation.quota });

    // The same day key for reserve and release, even if the generation runs past midnight UTC.
    const day = dayKey(new Date(now()));
    const slot = await dailyCap(env).reserve({ day, cap: parsePositive(env.DAILY_CAP) });
    if (!slot) {
      await user.refund({ requestId });
      return errorResponse(503, "busy");
    }

    let image = null;
    try {
      image = await runModel(env, assemblePrompt(selection), randomSeed());
    } catch {
      image = null;
    }
    const contentType = sniffImageType(image);
    if (!contentType || image.length > MAX_IMAGE_BASE64) {
      // Nothing was delivered: the user's charge and the global daily slot both go back.
      await user.refund({ requestId });
      await dailyCap(env).release({ day });
      return errorResponse(502, "generation_failed");
    }
    await user.complete({ requestId, image, contentType, nowMs: now() });
    return success({ image, contentType }, reservation.quota);
  }

  function success({ image, contentType }, quotaState) {
    return json(200, { image, contentType, width: IMAGE_WIDTH, height: IMAGE_HEIGHT, quota: quotaState });
  }

  return async function fetch(request, env) {
    const url = new URL(request.url);
    // Native clients send no Origin. Browsers do, and get no CORS grant.
    if (request.headers.has("origin")) return errorResponse(403, "forbidden");
    if (url.pathname !== "/v1/generate" && url.pathname !== "/v1/quota") return errorResponse(404, "not_found");
    try {
      if (!(await withinRateLimit(request, env))) return errorResponse(429, "rate_limited");
      if (url.pathname === "/v1/generate") {
        return request.method === "POST" ? await generate(request, env) : errorResponse(405, "method_not_allowed");
      }
      return request.method === "GET" ? await quota(request, env) : errorResponse(405, "method_not_allowed");
    } catch (error) {
      if (error instanceof AuthError) return errorResponse(401, "unauthorized");
      return errorResponse(503, "busy");
    }
  };
}
