import assert from "node:assert/strict";
import { test } from "node:test";
import { AuthError, maxAgeSeconds, verifyFirebaseToken } from "../src/auth.js";
import { base64Url, claims, makeSigner } from "./helpers.js";

const NOW = 1_800_000_000;
const PROJECTS = ["screenmotion-dev", "screenmotion-prod"];
const signer = await makeSigner();
const verify = (token, nowSeconds = NOW) => verifyFirebaseToken(token, { projects: PROJECTS, nowSeconds, getKey: signer.getKey });

async function rejects(promise, reason) {
  await assert.rejects(promise, (error) => error instanceof AuthError && error.reason === reason);
}

test("accepts a valid token for each Firebase project", async () => {
  assert.deepEqual(await verify(await signer.sign(claims(NOW))), { uid: "user_123", project: "screenmotion-dev" });
  const prod = await signer.sign(claims(NOW, { aud: "screenmotion-prod" }));
  assert.deepEqual(await verify(prod), { uid: "user_123", project: "screenmotion-prod" });
});

test("rejects another project's audience", async () => {
  await rejects(verify(await signer.sign(claims(NOW, { aud: "someone-else" }))), "audience");
});

test("rejects an issuer that does not match the audience", async () => {
  const token = await signer.sign(claims(NOW, { iss: "https://securetoken.google.com/screenmotion-prod" }));
  await rejects(verify(token), "issuer");
});

test("rejects expired tokens and tokens issued in the future", async () => {
  await rejects(verify(await signer.sign(claims(NOW, { exp: NOW }))), "expired");
  await rejects(verify(await signer.sign(claims(NOW, { iat: NOW + 600 }))), "issued_at");
  await rejects(verify(await signer.sign(claims(NOW, { auth_time: NOW + 600 }))), "auth_time");
});

test("rejects a missing or oversized subject", async () => {
  await rejects(verify(await signer.sign(claims(NOW, { sub: "" }))), "subject");
  await rejects(verify(await signer.sign(claims(NOW, { sub: "a".repeat(129) }))), "subject");
  await rejects(verify(await signer.sign(claims(NOW, { sub: "../x" }))), "subject");
});

test("rejects a tampered payload", async () => {
  const token = await signer.sign(claims(NOW));
  const [head, , signature] = token.split(".");
  const forged = base64Url(JSON.stringify(claims(NOW, { sub: "attacker" })));
  await rejects(verify(`${head}.${forged}.${signature}`), "signature");
});

test("rejects a token signed by another key", async () => {
  const other = await makeSigner();
  await rejects(verify(await other.sign(claims(NOW))), "signature");
});

test("rejects alg none, HS256 and unknown key ids", async () => {
  const body = base64Url(JSON.stringify(claims(NOW)));
  await rejects(verify(`${base64Url(JSON.stringify({ alg: "none", kid: signer.kid }))}.${body}.`), "algorithm");
  await rejects(verify(`${base64Url(JSON.stringify({ alg: "HS256", kid: signer.kid }))}.${body}.abc`), "algorithm");
  await rejects(verify(await signer.sign(claims(NOW), { alg: "RS256", kid: "unknown" })), "key_id");
  await rejects(verify(await signer.sign(claims(NOW), { alg: "RS256" })), "key_id");
});

test("rejects malformed tokens", async () => {
  await rejects(verify(""), "malformed");
  await rejects(verify("a.b"), "malformed");
  await rejects(verify("a.b.c.d"), "malformed");
  await rejects(verify("!!.??.**"), "malformed");
  await rejects(verify("x".repeat(5000)), "malformed");
});

test("bounds the key cache lifetime", () => {
  assert.equal(maxAgeSeconds("public, max-age=19000, must-revalidate"), 19000);
  assert.equal(maxAgeSeconds("max-age=5"), 60);
  assert.equal(maxAgeSeconds("max-age=999999"), 21600);
  assert.equal(maxAgeSeconds(null), 3600);
});
