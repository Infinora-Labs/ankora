/* Ankora — network settings (Stellar TESTNET).
   Contract ids are the shared testnet deployments published by
   stellar/smart-account-kit (OpenZeppelin stellar-accounts v0.8.0). */
export const NETWORK = "testnet";
export const NETWORK_PASSPHRASE = "Test SDF Network ; September 2015";
export const RPC_URL = "https://soroban-testnet.stellar.org";
export const RELAYER_BASE_URL = "https://channels.openzeppelin.com/testnet";
export const EXPLORER = "https://stellar.expert/explorer/testnet";

/* smart account build that new wallets deploy (stellar-accounts v0.8.0) */
export const ACCOUNT_WASM_HASH = "c514d35ea67eaea9bfc1fb3327854c0c06111bc1ddebd4fe217c504c1004b9e1";
export const ACCEPTED_WASM_HASHES = [ACCOUNT_WASM_HASH];
export const WEBAUTHN_VERIFIER = "CC7EKIHQP3TN4CARQDND6CEOY2UXLWWC2X5GHTD5NLAT7BG5GPZIOM3F";
/* native XLM as a Soroban token (Stellar Asset Contract) */
export const NATIVE_TOKEN = "CDLZFC3SYJYDZT7K67VZ75HPJVIEUVNIXF47ZG2FB2RMQQVU2HHGCYSC";

export const APP_NAME = "Ankora";
