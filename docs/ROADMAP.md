# Ankora roadmap (Stellar)

Updated: 13 Dec 2026 · Owner: Ranjeet Nishad (Pi @RK33), Infinora Labs

## Done — v0.1 (testnet)
- [x] Next.js 16 app, Hindi/English, Apache-2.0
- [x] Passkey smart wallet (OpenZeppelin stellar-accounts v0.8.0) — create + open on any device
- [x] Fee-sponsored submission (`/api/send` → OpenZeppelin Stellar Channels, testnet)
- [x] Free test XLM, balance, send XLM, explorer links
- [x] Relay unit tests

## Done — v0.2 Security (13 Dec 2026, testnet, unaudited)
- [x] Key list (passkeys / backup keys) with a one-key warning
- [x] Add a second device (second passkey) from the wallet
- [x] **Recovery Kit**: backup Stellar key (Delegated signer on the default rule), shown once, printable; owner confirms the last 6 characters before it is added
- [x] Printable "विरासत पत्र" (heritage letter) for the family, inside the kit
- [x] Share address

## Next — v0.3 Recovery (see Infinora `roadmap/RECOVERY-INHERITANCE.md`)
- [ ] **Restore from Recovery Kit** in the app: type the secret on a new phone → find the wallet by the backup address → add a new passkey signed by the backup key (multi-signer flow)
- [ ] Wallet for phones that cannot save passkeys (PIN-protected key on the device) — needs a deploy path without a passkey
- [ ] Remove a lost key (with a waiting period)
- [ ] Later: ML-DSA (quantum-safe) backup when the verifier exists
- [ ] **Guardians**: 2-of-3 family/friends rule to add a new key (threshold policy)
- [ ] **Nominee (वारिस)**: if the owner is inactive N months, the nominee can take over after a waiting period the owner can cancel
- [ ] Daily spending limit for the passkey (spending-limit policy)

## v0.3 — Connect + points
- [ ] **Infinora Connect** SDK: any app can ask an Ankora wallet to approve a payment (user approves every time, non-custodial)
- [ ] INP as shared points record across apps (no price promise)
- [ ] Gita: transparent donations (Stellar Disbursement Platform)

## Plan of 18 Dec 2026 (see `docs/PLAN.md`)
- [x] Mobile (Flutter) v0.1 wallet + v0.2 recovery in `stellar-build-ankora/app` — CI APK build passes
- [ ] v0.3: recovery password (Argon2id-encrypted backup), daily spending limit, PIN key for phones without passkeys
- [ ] v0.4: guardians (2-of-3), nominee with inactivity + 30-day cancellable wait (own Soroban contract + audit)
- [ ] Repos: `labs-apps` (private), `ankora-connect` + `ankora-registry` (public) — see `docs/ECOSYSTEM.md`
- [ ] Infinora Labs login: "Continue with Ankora" + unique username; secret key only inside Ankora

## Grants (owner)
- [ ] SCF Interest Form (communityfund.stellar.org) — English draft in Infinora `roadmap/STELLAR.md`
- [ ] Join Stellar India chapter / Stellar Dev Discord
- [ ] 2-minute demo video of v0.1 (Hindi + English subtitles)

## Before mainnet
- [ ] Port the full checks of `stellar/smart-account-kit/relayer-proxy` (wallet/token allowlists, fee caps, simulation)
- [ ] Own relayer key (mainnet keys need GitHub login), monitoring
- [ ] Audit; limits on balances
