import { test } from "node:test";
import assert from "node:assert/strict";
import { xdr, Address, Keypair, StrKey } from "@stellar/stellar-sdk";
import { relay, parseBody, checkFunc, checkOrigin, RelayError, resetKeyCache } from "../lib/relay.js";
import { ACCOUNT_WASM_HASH, NATIVE_TOKEN } from "../lib/config.js";

const invoke = () => xdr.HostFunction.hostFunctionTypeInvokeContract(new xdr.InvokeContractArgs({
  contractAddress: Address.fromString(NATIVE_TOKEN).toScAddress(), functionName: "transfer", args: [],
})).toXDR("base64");
const deploy = (hashHex) => xdr.HostFunction.hostFunctionTypeCreateContractV2(new xdr.CreateContractArgsV2({
  contractIdPreimage: xdr.ContractIdPreimage.contractIdPreimageFromAddress(new xdr.ContractIdPreimageFromAddress({
    address: Address.fromString(Keypair.random().publicKey()).toScAddress(), salt: Buffer.alloc(32, 1) })),
  executable: xdr.ContractExecutable.contractExecutableWasm(Buffer.from(hashHex, "hex")),
  constructorArgs: [],
})).toXDR("base64");
const upload = () => xdr.HostFunction.hostFunctionTypeUploadContractWasm(Buffer.from([0, 97, 115, 109])).toXDR("base64");

test("body shape", () => {
  assert.throws(() => parseBody(""), RelayError);
  assert.throws(() => parseBody("{bad"), /JSON/);
  assert.throws(() => parseBody(JSON.stringify({ xdr: "AAAA" })), /envelopes/);
  assert.throws(() => parseBody(JSON.stringify({ func: "AAAA" })), /auth/);
  assert.throws(() => parseBody(JSON.stringify({ func: "AAAA", auth: Array(9).fill("AAAA") })), /auth/);
  assert.deepEqual(parseBody(JSON.stringify({ func: "AAAA", auth: [] })), { func: "AAAA", auth: [] });
});

test("only our wallet deploy or contract calls", () => {
  assert.equal(checkFunc(invoke()), "invoke");
  assert.equal(checkFunc(deploy(ACCOUNT_WASM_HASH)), "deploy");
  assert.throws(() => checkFunc(deploy("00".repeat(32))), /Ankora smart-account/);
  assert.throws(() => checkFunc(upload()), /not sponsored/);
  assert.throws(() => checkFunc("AAAA"), /HostFunction/);
});

test("origin", () => {
  assert.doesNotThrow(() => checkOrigin("https://ankora.vercel.app", "ankora.vercel.app"));
  assert.throws(() => checkOrigin("https://evil.example", "ankora.vercel.app"), /not allowed/);
  assert.equal(checkOrigin(null, "x"), "app");   // Ankora mobile app sends no Origin
  assert.equal(checkOrigin("https://ankora.vercel.app", "ankora.vercel.app"), "web");
  assert.doesNotThrow(() => checkOrigin("https://a.example", "x", "https://a.example"));
});

test("forwards to relayer with a /gen key and returns the SDK shape", async () => {
  resetKeyCache();
  const calls = [];
  const fetchFn = async (url, init) => {
    calls.push([url, init]);
    if (url.endsWith("/gen")) return new Response(JSON.stringify({ apiKey: "test-key-1234567890" }), { status: 200 });
    assert.equal(init.headers.authorization, "Bearer test-key-1234567890");
    const b = JSON.parse(init.body);
    assert.ok(b.params.func && Array.isArray(b.params.auth));
    return new Response(JSON.stringify({ success: true, data: { transactionId: "t1", hash: "h1", status: "confirmed" } }), { status: 200 });
  };
  const out = await relay({ text: JSON.stringify({ func: invoke(), auth: [] }), origin: "https://a.app", host: "a.app", ip: "1.1.1.1", env: {}, fetchFn });
  assert.equal(out.status, 200);
  assert.deepEqual(out.body, { success: true, data: { transactionId: "t1", hash: "h1", status: "confirmed" } });
  assert.equal(calls.length, 2);
});

test("relayer failure becomes success:false", async () => {
  resetKeyCache();
  const fetchFn = async (url) => url.endsWith("/gen")
    ? new Response(JSON.stringify({ apiKey: "test-key-1234567890" }))
    : new Response(JSON.stringify({ success: false, error: "simulation failed" }), { status: 400 });
  const out = await relay({ text: JSON.stringify({ func: invoke(), auth: [] }), origin: "https://a.app", host: "a.app", ip: "2.2.2.2", env: {}, fetchFn });
  assert.equal(out.status, 502);
  assert.equal(out.body.success, false);
  assert.match(out.body.error, /simulation failed/);
});

test("rate limit", async () => {
  const fetchFn = async () => new Response(JSON.stringify({ success: true, data: { hash: "h" } }));
  const go = () => relay({ text: JSON.stringify({ func: invoke(), auth: [] }), origin: "https://a.app", host: "a.app", ip: "9.9.9.9", env: { CHANNELS_API_KEY: "envkey-1234567890" }, fetchFn });
  for (let i = 0; i < 10; i++) await go();
  await assert.rejects(go, /Too many/);
});
