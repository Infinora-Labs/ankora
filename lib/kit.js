/* Ankora — browser wallet (passkey smart account on Stellar testnet).
   Loaded only in the browser (dynamic import from the page). Holds no secrets:
   the passkey private key never leaves the phone/computer's secure chip. */
import { rpc, Asset, StrKey } from "@stellar/stellar-sdk";
import { SmartAccountKit, IndexedDBStorage } from "smart-account-kit";
import {
  RPC_URL, NETWORK_PASSPHRASE, ACCOUNT_WASM_HASH, ACCEPTED_WASM_HASHES,
  WEBAUTHN_VERIFIER, NATIVE_TOKEN, APP_NAME,
} from "./config.js";

let kit = null;
export function getKit() {
  if (kit) return kit;
  kit = new SmartAccountKit({
    rpcUrl: RPC_URL,
    networkPassphrase: NETWORK_PASSPHRASE,
    accountWasmHash: ACCOUNT_WASM_HASH,
    acceptedWasmHashes: ACCEPTED_WASM_HASHES,
    acceptedBirthWasmHashes: [ACCOUNT_WASM_HASH],
    webauthnVerifierAddress: WEBAUTHN_VERIFIER,
    relayerUrl: "/api/send",
    storage: new IndexedDBStorage(),
    rpName: APP_NAME,
    timeoutInSeconds: 30,
  });
  return kit;
}

/* silent restore of the last session (no fingerprint prompt) */
export async function restore() {
  const r = await getKit().connectWallet();
  return r ? r.contractId : null;
}

/* new wallet: one fingerprint/face prompt, deployed with fees paid by the relayer */
/* Save the passkey on THIS phone/computer (Google Password Manager, iCloud Keychain,
   Windows Hello) so nobody is sent to a QR code / "another device". Only when the
   device has no built-in passkey support do we leave the choice to the browser. */
async function onDevice() {
  try {
    return !!(window.PublicKeyCredential && PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable
      && await PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable());
  } catch { return false; }
}

export async function createWallet(name) {
  const local = await onDevice();
  const r = await getKit().createWallet(APP_NAME, name, {
    autoSubmit: true,
    authenticatorSelection: local ? { authenticatorAttachment: "platform", residentKey: "required" } : { residentKey: "required" },
  });
  if (r.submitResult && !r.submitResult.success) throw new Error(r.submitResult.error.message || "Deploy failed");
  return r.contractId;
}

/* existing wallet on this or a new device: pick the passkey, find its wallet, verify it */
export async function login() {
  const k = getKit();
  const { credentialId } = await k.authenticatePasskey();
  let list = [];
  try { list = (await k.discoverContractsByCredential(credentialId)) || []; } catch { list = []; }
  if (!list.length) throw Object.assign(new Error("no_wallet"), { code: "no_wallet" });
  const r = await k.connectWallet({ contractId: list[0].contract_id, credentialId });
  if (!r) throw new Error("connect_failed");
  return r.contractId;
}

export async function logout() { await getKit().disconnect(); }

export async function balance(contractId) {
  const server = new rpc.Server(RPC_URL);
  const r = await server.getSACBalance(contractId, Asset.native(), NETWORK_PASSPHRASE);
  return r.balanceEntry ? Number(r.balanceEntry.amount) / 1e7 : 0;
}

/* testnet only: free test XLM from Friendbot */
export async function fund() {
  const r = await getKit().fundWallet(NATIVE_TOKEN);
  if (!r.success) throw new Error(r.error.message || "Funding failed");
  return r;
}

export function validAddress(a) {
  a = String(a || "").trim();
  return StrKey.isValidEd25519PublicKey(a) || StrKey.isValidContract(a);
}

export async function send(to, amount) {
  const r = await getKit().transfer(NATIVE_TOKEN, to.trim(), amount);
  if (!r.success) throw new Error(r.error.message || "Transfer failed");
  return r.hash;
}

/* ---- v0.2 security: keys on the wallet's default rule ---- */
async function defaultRule() {
  const rules = await getKit().rules.getAll({ tag: "Default", values: undefined });
  if (!rules || !rules.length) throw new Error("No default rule on this wallet");
  return rules[0];
}

/* { passkeys, backups: [G…], other } — read-only, no fingerprint */
export async function keys() {
  const { summarize } = await import("./recovery.js");
  const r = await defaultRule();
  return summarize(r.signers, WEBAUTHN_VERIFIER);
}

async function submitAdmin(tx) {
  const r = await getKit().signAndSubmitAdmin(tx);
  if (!r.success) throw new Error((r.error && r.error.message) || "Transaction failed");
  return r.hash;
}

/* a second passkey: another phone, a computer, or a security key.
   Two prompts: create the new passkey, then approve with the current one. */
export async function addDevice(name) {
  const r = await defaultRule();
  const { transaction } = await getKit().signers.addPasskey(r.id, APP_NAME, name || "Ankora device");
  return submitAdmin(transaction);
}

/* Recovery Kit: add the backup key (G…) as a Delegated signer.
   Testnet: the key's account is created with Friendbot first (free), so it exists on chain. */
export async function addBackupKey(pub) {
  if (!StrKey.isValidEd25519PublicKey(pub)) throw new Error("Bad backup key");
  try { await fetch(`https://friendbot.stellar.org/?addr=${encodeURIComponent(pub)}`); } catch { /* already exists or offline: the signer still works */ }
  const r = await defaultRule();
  const tx = await getKit().signers.addDelegated(r.id, pub);
  return submitAdmin(tx);
}

export function cancelled(e) {
  const n = (e && (e.name || "")) + " " + (e && e.message || "");
  return /NotAllowedError|AbortError|cancel/i.test(n);
}
