# Security

- **Testnet only.** Ankora v0.1 runs on Stellar testnet. Do not use it for real value.
- The smart-account contracts (OpenZeppelin `stellar-accounts`) and `smart-account-kit` are published with their own "unaudited integration" warnings. Ankora inherits those risks.
- The passkey private key never leaves the user's device. The server never sees a secret of the user.
- `/api/send` only sponsors (a) deploying the Ankora smart-account WASM and (b) contract invocations, from the same origin, with a per-IP limit. It is not the mainnet design; see `docs/ROADMAP.md`.
- Secrets (`CHANNELS_API_KEY`) live only in the host's environment variables — never in git, chat, or screenshots.

Report a problem privately to the Infinora Labs maintainers (GitHub: Infinora-Labs).
