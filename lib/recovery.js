/* Ankora — Recovery Kit helpers (pure, no network; unit-tested).
   The Recovery Kit is a backup Stellar key (G… / S…) added to the wallet as a
   "Delegated" signer on its default rule. The secret (S…) is made in the
   browser, shown once for the owner to write/print, and never stored or sent. */
import { Keypair, StrKey } from "@stellar/stellar-sdk";

export function newBackupKey() {
  const kp = Keypair.random();
  return { pub: kp.publicKey(), secret: kp.secret() };
}

/* the owner proves they wrote the secret down: type its last 6 characters */
export const CHECK_LEN = 6;
export function confirmTail(secret, typed) {
  const a = String(secret || "").trim().toUpperCase();
  const b = String(typed || "").replace(/\s+/g, "").toUpperCase();
  return a.length > CHECK_LEN && b.length === CHECK_LEN && a.endsWith(b);
}

/* secret ↔ public key match (used when someone types a kit back in) */
export function secretMatches(secret, pub) {
  try { return Keypair.fromSecret(String(secret).trim()).publicKey() === pub; } catch { return false; }
}

export function validSecret(secret) {
  return StrKey.isValidEd25519SecretSeed(String(secret || "").trim());
}

/* the secret in groups of 4 so it is easy to copy by hand: SABC DEFG … */
export function groupSecret(secret) {
  return String(secret || "").replace(/(.{4})/g, "$1 ").trim();
}

/* signer list of the wallet's default rule → simple counts for the UI.
   Signer shape (OpenZeppelin bindings): { tag: "Delegated", values: [G…] }
   or { tag: "External", values: [verifierAddress, keyData] }. */
export function summarize(signers, webauthnVerifier) {
  const out = { passkeys: 0, backups: [], other: 0 };
  for (const s of signers || []) {
    if (!s || !s.tag) continue;
    if (s.tag === "Delegated" && StrKey.isValidEd25519PublicKey(String(s.values && s.values[0]))) out.backups.push(s.values[0]);
    else if (s.tag === "External" && s.values && s.values[0] === webauthnVerifier) out.passkeys += 1;
    else out.other += 1;
  }
  return out;
}

export function short(a, n = 6) {
  a = String(a || "");
  return a.length > n * 2 + 1 ? `${a.slice(0, n)}…${a.slice(-n)}` : a;
}
