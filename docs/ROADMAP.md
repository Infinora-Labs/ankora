# Ankora roadmap (Stellar)

Updated: 12 Dec 2026 · Owner: Ranjeet Nishad (Pi @RK33), Infinora Labs

## Done — v0.1 (testnet)
- [x] Next.js 16 app, Hindi/English, Apache-2.0
- [x] Passkey smart wallet (OpenZeppelin stellar-accounts v0.8.0) — create + open on any device
- [x] Fee-sponsored submission (`/api/send` → OpenZeppelin Stellar Channels, testnet)
- [x] Free test XLM, balance, send XLM, explorer links
- [x] Relay unit tests

## Next — v0.2 Recovery (see Infinora `roadmap/RECOVERY-INHERITANCE.md`)
- [ ] **Recovery Kit**: a written backup key (Ed25519 external signer on its own context rule), shown once, printable; later ML-DSA (quantum-safe) when the verifier exists
- [ ] Add a second device (second passkey) from the wallet
- [ ] **Guardians**: 2-of-3 family/friends rule to add a new key (threshold policy)
- [ ] **Nominee (वारिस)**: if the owner is inactive N months, the nominee can take over after a waiting period the owner can cancel
- [ ] Daily spending limit for the passkey (spending-limit policy)
- [ ] "Infinora विरासत पत्र" — printable Hindi instructions for the family

## v0.3 — Connect + points
- [ ] **Infinora Connect** SDK: any app can ask an Ankora wallet to approve a payment (user approves every time, non-custodial)
- [ ] INP as shared points record across apps (no price promise)
- [ ] Gita: transparent donations (Stellar Disbursement Platform)

## Grants (owner)
- [ ] SCF Interest Form (communityfund.stellar.org) — English draft in Infinora `roadmap/STELLAR.md`
- [ ] Join Stellar India chapter / Stellar Dev Discord
- [ ] 2-minute demo video of v0.1 (Hindi + English subtitles)

## Before mainnet
- [ ] Port the full checks of `stellar/smart-account-kit/relayer-proxy` (wallet/token allowlists, fee caps, simulation)
- [ ] Own relayer key (mainnet keys need GitHub login), monitoring
- [ ] Audit; limits on balances
