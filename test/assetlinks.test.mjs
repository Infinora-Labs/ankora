import { test } from "node:test";
import assert from "node:assert/strict";
import { statements } from "../app/api/assetlinks/route.js";

const FP = "AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99";

test("empty without a fingerprint", () => {
  assert.deepEqual(statements({}), []);
  assert.deepEqual(statements({ ANKORA_ANDROID_SHA256: "not-a-fingerprint" }), []);
});

test("one statement with the app package and fingerprints", () => {
  const s = statements({ ANKORA_ANDROID_SHA256: `${FP.toLowerCase()}, ${FP}` });
  assert.equal(s.length, 1);
  assert.equal(s[0].target.package_name, "com.infinoralabs.ankora");
  assert.deepEqual(s[0].target.sha256_cert_fingerprints, [FP, FP]);
  assert.ok(s[0].relation.includes("delegate_permission/common.get_login_creds"));
});

test("bad package name is refused", () => {
  assert.deepEqual(statements({ ANKORA_ANDROID_SHA256: FP, ANKORA_ANDROID_PACKAGE: "x;rm" }), []);
});
