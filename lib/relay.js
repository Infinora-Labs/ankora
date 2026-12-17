/* Ankora — fee-sponsored submission (server only).
   The browser never pays fees and never sees a key: it POSTs the smart-account
   call ({ func, auth }) here, we check it and forward it to the OpenZeppelin
   Stellar Channels relayer, whose channel accounts pay the network fee.

   TESTNET ONLY for now. Mainnet needs the full checks of
   stellar/smart-account-kit relayer-proxy (wallet/token allowlists, fee caps). */
import { xdr } from "@stellar/stellar-sdk";
import { ACCOUNT_WASM_HASH, RELAYER_BASE_URL, NETWORK } from "./config.js";

export const MAX_BODY = 64 * 1024;
const MAX_AUTH = 8;
const RATE_PER_MIN = 10;
const KEY_FIELDS = ["apiKey", "api_key", "key", "token"];

export class RelayError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}

/* ---- request shape ---- */
const B64 = /^[A-Za-z0-9+/]+={0,2}$/;
export function parseBody(text) {
  if (typeof text !== "string" || !text) throw new RelayError(400, "Empty body");
  if (text.length > MAX_BODY) throw new RelayError(413, "Body too large");
  let b;
  try { b = JSON.parse(text); } catch { throw new RelayError(400, "Body is not JSON"); }
  if (!b || typeof b !== "object") throw new RelayError(400, "Body is not an object");
  if (b.xdr !== undefined) throw new RelayError(400, "Signed envelopes are not accepted here; send { func, auth }");
  if (typeof b.func !== "string" || !B64.test(b.func)) throw new RelayError(400, "func must be base64 XDR");
  if (!Array.isArray(b.auth) || b.auth.length > MAX_AUTH || !b.auth.every((a) => typeof a === "string" && B64.test(a)))
    throw new RelayError(400, "auth must be a short list of base64 XDR entries");
  return { func: b.func, auth: b.auth };
}

/* ---- what the call does: only our wallet deploy, or a contract call ---- */
export function checkFunc(funcB64) {
  let f;
  try { f = xdr.HostFunction.fromXDR(funcB64, "base64"); } catch { throw new RelayError(400, "func is not a HostFunction"); }
  /* SDK 17 XDR objects: `.type` + plain properties */
  const kind = f.type;
  if (kind === "hostFunctionTypeInvokeContract") return "invoke";
  if (kind === "hostFunctionTypeCreateContractV2") {
    const exe = f.createContractV2 && f.createContractV2.executable;
    if (!exe || exe.type !== "contractExecutableWasm") throw new RelayError(403, "Only wasm contracts can be deployed");
    const raw = exe.wasmHash && (exe.wasmHash.value || exe.wasmHash);
    const hash = Buffer.from(raw).toString("hex");
    if (hash !== ACCOUNT_WASM_HASH) throw new RelayError(403, "Only the Ankora smart-account build can be deployed");
    return "deploy";
  }
  throw new RelayError(403, "This kind of call is not sponsored");
}

/* ---- callers: our own web page, or the Ankora mobile app ----
   Browsers always send Origin on a cross-site POST, so another website can
   never use this relay. The Android app sends no Origin; that is allowed.
   (A script outside a browser can fake any Origin anyway, so the real limits
   are checkFunc + the per-IP rate limit. Mainnet needs Play Integrity /
   App Attest on top — see stellar-build-ankora/README.md.) */
export function checkOrigin(origin, host, extra) {
  const allowed = String(extra || "").split(",").map((s) => s.trim()).filter(Boolean);
  if (!origin) return "app";
  let u;
  try { u = new URL(origin); } catch { throw new RelayError(403, "Bad Origin"); }
  if (host && u.host === host) return "web";
  if (allowed.includes(u.origin)) return "web";
  throw new RelayError(403, "Origin not allowed");
}

/* ---- small per-IP limit (per server instance) ---- */
const hits = new Map();
export function rateLimit(ip, now = Date.now()) {
  const k = ip || "x", w = hits.get(k) || [];
  const recent = w.filter((t) => now - t < 60000);
  if (recent.length >= RATE_PER_MIN) throw new RelayError(429, "Too many requests, try again in a minute");
  recent.push(now); hits.set(k, recent);
  if (hits.size > 5000) hits.clear();
}

/* ---- relayer key: env CHANNELS_API_KEY, or a free testnet key from /gen ---- */
let cachedKey = null;
export function resetKeyCache() { cachedKey = null; }
async function apiKey(env, fetchFn) {
  if (env.CHANNELS_API_KEY) return env.CHANNELS_API_KEY.trim();
  if (cachedKey) return cachedKey;
  if (NETWORK !== "testnet") throw new RelayError(503, "Relayer key not configured");
  const r = await fetchFn(`${RELAYER_BASE_URL}/gen`);
  const text = await r.text();
  if (!r.ok) throw new RelayError(503, "Could not get a relayer key");
  let key = null;
  try { const j = JSON.parse(text); key = KEY_FIELDS.map((n) => j && j[n]).find((v) => typeof v === "string"); } catch { key = text; }
  key = (key || "").trim();
  if (key.length < 10 || key.length > 512) throw new RelayError(503, "Relayer gave no key");
  cachedKey = key;
  return key;
}

/* ---- forward ---- */
export async function relay({ text, origin, host, ip, env = process.env, fetchFn = fetch }) {
  if (NETWORK !== "testnet") throw new RelayError(503, "Ankora relay runs on testnet only for now");
  checkOrigin(origin, host, env.ALLOWED_ORIGINS);
  rateLimit(ip);
  const body = parseBody(text);
  checkFunc(body.func);
  const send = async (key) => fetchFn(`${RELAYER_BASE_URL}/`, {
    method: "POST",
    headers: { "content-type": "application/json", authorization: `Bearer ${key}` },
    body: JSON.stringify({ params: { func: body.func, auth: body.auth } }),
  });
  let key = await apiKey(env, fetchFn);
  let r = await send(key);
  if ((r.status === 401 || r.status === 403) && !env.CHANNELS_API_KEY) { resetKeyCache(); key = await apiKey(env, fetchFn); r = await send(key); }
  let j = null;
  try { j = await r.json(); } catch { /* not JSON */ }
  if (!j || j.success !== true) {
    const msg = (j && (j.error || (j.data && j.data.message))) || `Relayer error ${r.status}`;
    return { status: 502, body: { success: false, error: String(msg).slice(0, 300) } };
  }
  const d = j.data || {};
  return { status: 200, body: { success: true, data: { transactionId: d.transactionId, hash: d.hash, status: d.status } } };
}
