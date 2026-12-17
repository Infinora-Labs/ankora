/* Digital Asset Links for the Ankora Android app (served at
   /.well-known/assetlinks.json through a rewrite in next.config.mjs).
   Lets the app use the same passkeys as this website (same rpId).

   Vercel env (public values, not secrets):
     ANKORA_ANDROID_SHA256   SHA-256 signing fingerprint(s), comma-separated,
                             "AA:BB:…" form (shown in the APK build log)
     ANKORA_ANDROID_PACKAGE  optional, default com.infinoralabs.ankora */
export const dynamic = "force-dynamic";

const FP = /^([0-9A-F]{2}:){31}[0-9A-F]{2}$/;

export function statements(env = process.env) {
  const fps = String(env.ANKORA_ANDROID_SHA256 || "")
    .split(",").map((s) => s.trim().toUpperCase()).filter((s) => FP.test(s));
  if (!fps.length) return [];
  const pkg = String(env.ANKORA_ANDROID_PACKAGE || "com.infinoralabs.ankora").trim();
  if (!/^[a-zA-Z][\w]*(\.[a-zA-Z][\w]*)+$/.test(pkg)) return [];
  return [{
    relation: ["delegate_permission/common.get_login_creds", "delegate_permission/common.handle_all_urls"],
    target: { namespace: "android_app", package_name: pkg, sha256_cert_fingerprints: fps },
  }];
}

export function GET() {
  return new Response(JSON.stringify(statements()), {
    headers: { "content-type": "application/json", "cache-control": "public, max-age=300" },
  });
}
