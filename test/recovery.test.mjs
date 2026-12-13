import { test } from "node:test";
import assert from "node:assert/strict";
import { Keypair } from "@stellar/stellar-sdk";
import { newBackupKey, confirmTail, secretMatches, validSecret, groupSecret, summarize, short } from "../lib/recovery.js";

const VERIFIER = "CC7EKIHQP3TN4CARQDND6CEOY2UXLWWC2X5GHTD5NLAT7BG5GPZIOM3F";

test("backup key is a real Stellar keypair", () => {
  const k = newBackupKey();
  assert.match(k.pub, /^G[A-Z2-7]{55}$/);
  assert.ok(validSecret(k.secret));
  assert.equal(Keypair.fromSecret(k.secret).publicKey(), k.pub);
  assert.notEqual(newBackupKey().pub, k.pub);
});

test("owner must type the last 6 characters", () => {
  const { secret } = newBackupKey();
  const tail = secret.slice(-6);
  assert.ok(confirmTail(secret, tail));
  assert.ok(confirmTail(secret, tail.toLowerCase()));
  assert.ok(confirmTail(secret, tail.slice(0, 3) + " " + tail.slice(3)));
  assert.ok(!confirmTail(secret, tail.slice(1)));
  assert.ok(!confirmTail(secret, "AAAAAA") || tail === "AAAAAA");
  assert.ok(!confirmTail("", ""));
});

test("secret matches only its own public key", () => {
  const a = newBackupKey(), b = newBackupKey();
  assert.ok(secretMatches(a.secret, a.pub));
  assert.ok(!secretMatches(a.secret, b.pub));
  assert.ok(!secretMatches("not a key", a.pub));
});

test("secret grouped by 4 for hand copying", () => {
  const { secret } = newBackupKey();
  const g = groupSecret(secret);
  assert.equal(g.replace(/ /g, ""), secret);
  assert.equal(g.split(" ").length, 14);
});

test("signer summary counts passkeys and backup keys", () => {
  const g = newBackupKey().pub;
  const s = summarize([
    { tag: "External", values: [VERIFIER, new Uint8Array(80)] },
    { tag: "External", values: [VERIFIER, new Uint8Array(90)] },
    { tag: "Delegated", values: [g] },
    { tag: "External", values: ["COTHER", new Uint8Array(32)] },
    null,
  ], VERIFIER);
  assert.deepEqual(s, { passkeys: 2, backups: [g], other: 1 });
  assert.equal(short(g).length, 13);
});
