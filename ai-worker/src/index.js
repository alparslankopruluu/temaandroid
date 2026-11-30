// ScreenMotion AI Studio Worker.
//   POST /v1/generate  { subject, style, mood, depth? }  ->  { image, contentType, width, height, quota }
//   GET  /v1/quota                                       ->  { plan, limit, used, remaining, resetsAt, available }
// Both require `Authorization: Bearer <Firebase ID token>`. Nothing about prompts or images is logged.

import { AuthError, googleKeyStore, verifyFirebaseToken } from "./auth.js";
import { assemblePrompt, parseSelection } from "./prompts.js";
import {
  CapError, DEFAULT_LIMITS, acquireLock, allowance, dailyCapOpen, parseCap, readAllowance, releaseLock,
  reserveDailySlot, writeUsage,
} from "./quota.js";
import { isProSubscriber } from "./revenuecat.js";

export const MODEL = "@cf/black-forest-labs/flux-2-klein-9b";
export const IMAGE_WIDTH = 768;
export const IMAGE_HEIGHT = 1664;
export const MAX_BODY_BYTES = 512;
const MAX_IMAGE_BYTES = 8 * 1024 * 1024;

const SECURITY_HEADERS = {
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store",
  "x-content-type-options": "nosniff",
  "referrer-policy": "no-referrer",
  "content-security-policy": "default-src 'none'; frame-ancestors 'none'",
};

function json(status, body) {
  return new Response(JSON.stringify(body), { status, headers: SECURITY_HEADERS });
}

const errorResponse = (status, code, extra = {}) => json(status, { error: code, ...extra });

async function readBoundedText(request, limit) {
  const declared = Number(request.headers.get("content-length") ?? "0");
  if (declared > limit) return null;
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
  const result = await ai.run(MODEL, {
    multipart: { body: encoded.body, contentType: encoded.headers.get("content-type") },
  });
  return result?.image;
}

function limitsFrom(env) {
  const free = Number(env.FREE_TOTAL);
  const pro = Number(env.PRO_MONTHLY);
  return {
    freeTotal: Number.isInteger(free) && free >= 0 ? free : DEFAULT_LIMITS.freeTotal,
    proMonthly: Number.isInteger(pro) && pro >= 0 ? pro : DEFAULT_LIMITS.proMonthly,
  };
}

function projectsFrom(env) {
  return String(env.FIREBASE_PROJECTS ?? "").split(",").map((item) => item.trim()).filter(Boolean);
}

/** Builds the fetch handler. Dependencies are injectable so tests run without the network. */
export function createHandler(deps = {}) {
  const keyStore = deps.getKey ?? googleKeyStore();
  const now = deps.now ?? (() => new Date());

  async function authenticate(request, env) {
    const header = request.headers.get("authorization") ?? "";
    const match = header.match(/^Bearer ([A-Za-z0-9._-]+)$/);
    if (!match) throw new AuthError("missing");
    return verifyFirebaseToken(match[1], {
      projects: projectsFrom(env),
      nowSeconds: Math.floor(now().getTime() / 1000),
      getKey: keyStore,
    });
  }

  function lookupPro(uid, env) {
    if (deps.isPro) return deps.isPro(uid);
    return isProSubscriber(uid, { apiKey: env.REVENUECAT_PUBLIC_KEY, nowMs: now().getTime() });
  }

  function generateImage(env, prompt, seed) {
    if (deps.runModel) return deps.runModel(prompt, seed);
    return runWorkersAI(env.AI, prompt, seed);
  }

  async function quota(request, env) {
    const { uid, project } = await authenticate(request, env);
    let isPro;
    try {
      isPro = await lookupPro(uid, env);
    } catch {
      return errorResponse(503, "busy");
    }
    const at = now();
    const current = await readAllowance(env.QUOTA, { project, uid, isPro, now: at, limits: limitsFrom(env) });
    const available = await dailyCapOpen(env.QUOTA, { cap: parseCap(env.DAILY_CAP), now: at });
    return json(200, { ...current, available });
  }

  async function generate(request, env) {
    const text = await readBoundedText(request, MAX_BODY_BYTES);
    if (text === null) return errorResponse(413, "payload_too_large");
    const { uid, project } = await authenticate(request, env);
    if (!(request.headers.get("content-type") ?? "").startsWith("application/json")) {
      return errorResponse(415, "unsupported_media_type");
    }
    let selection;
    try {
      selection = parseSelection(JSON.parse(text));
    } catch {
      selection = null;
    }
    if (!selection) return errorResponse(400, "invalid_request");

    let isPro;
    try {
      isPro = await lookupPro(uid, env);
    } catch {
      return errorResponse(503, "busy");
    }
    const at = now();
    const limits = limitsFrom(env);
    const current = await readAllowance(env.QUOTA, { project, uid, isPro, now: at, limits });
    if (current.remaining <= 0) return errorResponse(429, "quota_exceeded", { quota: current });

    if (!(await acquireLock(env.QUOTA, { project, uid }))) return errorResponse(409, "in_progress");
    try {
      try {
        await reserveDailySlot(env.QUOTA, { cap: parseCap(env.DAILY_CAP), now: at });
      } catch (error) {
        if (error instanceof CapError) return errorResponse(503, "busy");
        throw error;
      }
      // Count before calling the model so a dropped connection cannot yield free images; refund on failure.
      await writeUsage(env.QUOTA, { project, uid, isPro, now: at, used: current.used + 1 });
      let image;
      try {
        image = await generateImage(env, assemblePrompt(selection), randomSeed());
      } catch {
        image = null;
      }
      const contentType = sniffImageType(image);
      if (!contentType || image.length > Math.ceil(MAX_IMAGE_BYTES / 3) * 4) {
        await writeUsage(env.QUOTA, { project, uid, isPro, now: at, used: current.used });
        return errorResponse(502, "generation_failed", { quota: current });
      }
      const after = allowance({ isPro, used: current.used + 1, now: at, limits });
      return json(200, { image, contentType, width: IMAGE_WIDTH, height: IMAGE_HEIGHT, quota: after });
    } finally {
      await releaseLock(env.QUOTA, { project, uid });
    }
  }

  return async function fetch(request, env) {
    const url = new URL(request.url);
    // Native clients send no Origin. Browsers do, and get no CORS grant.
    if (request.headers.has("origin")) return errorResponse(403, "forbidden");
    if (!env.QUOTA) return errorResponse(503, "busy");
    try {
      if (url.pathname === "/v1/generate") {
        return request.method === "POST" ? await generate(request, env) : errorResponse(405, "method_not_allowed");
      }
      if (url.pathname === "/v1/quota") {
        return request.method === "GET" ? await quota(request, env) : errorResponse(405, "method_not_allowed");
      }
      return errorResponse(404, "not_found");
    } catch (error) {
      if (error instanceof AuthError) return errorResponse(401, "unauthorized");
      return errorResponse(503, "busy");
    }
  };
}

export default { fetch: createHandler() };
