/// Ankora mobile — network settings (Stellar TESTNET only).
///
/// Everything here is public by design (contract ids, URLs). Never put a
/// secret key, seed, relayer API key or signing key in this file.
///
/// The same contracts as the web Ankora (repo root, lib/config.js), so a
/// passkey made on the web and in the app can open the same wallet when both
/// use the same domain ([rpId]).
library;

class AnkoraConfig {
  AnkoraConfig._();

  /// Domain the passkeys belong to. It must serve
  /// `https://RP_ID/.well-known/assetlinks.json` naming this app.
  /// Override at build time: --dart-define=RP_ID=ankora.example.com
  static const String rpId =
      String.fromEnvironment('RP_ID', defaultValue: 'ankora-opal.vercel.app');

  static const String rpName = 'Ankora';

  /// Fee-sponsoring relay (web Ankora /api/send). Users never pay fees.
  /// Override at build time: --dart-define=RELAYER_URL=https://…/api/send
  static const String relayerUrl = String.fromEnvironment(
    'RELAYER_URL',
    defaultValue: 'https://ankora-opal.vercel.app/api/send',
  );

  static const String rpcUrl = 'https://soroban-testnet.stellar.org';

  /// OpenZeppelin stellar-accounts v0.8.0 smart-account build (testnet).
  static const String accountWasmHash =
      'c514d35ea67eaea9bfc1fb3327854c0c06111bc1ddebd4fe217c504c1004b9e1';

  /// WebAuthn (secp256r1) verifier — same one the web Ankora uses.
  static const String webauthnVerifier =
      'CC7EKIHQP3TN4CARQDND6CEOY2UXLWWC2X5GHTD5NLAT7BG5GPZIOM3F';

  /// Native XLM as a Soroban token (Stellar Asset Contract).
  static const String nativeToken =
      'CDLZFC3SYJYDZT7K67VZ75HPJVIEUVNIXF47ZG2FB2RMQQVU2HHGCYSC';

  /// OpenZeppelin stellar-accounts v0.8.0 simple-threshold policy (testnet).
  /// With threshold 1 on the default rule, ANY one key (passkey OR backup)
  /// can approve. Without a policy the contract needs ALL signers.
  static const String thresholdPolicy = 'CAZ2WFUDXGX265LOEARFEOYYUL6F4BYWXZLGUAWZNJY3MRFPNLSZVS4S';

  /// Horizon (classic accounts, DEX paths) — used by the plain G account.
  static const String horizonUrl = 'https://horizon-testnet.stellar.org';

  /// Swap prototype: Circle's USDC on testnet (classic asset, DEX).
  static const String usdcCode = 'USDC';
  static const String usdcIssuer = 'GBBD47IF6LWK7P7MDEVSCWR7DPUWV3NY3DTQEVFL4NAT4AQH3ZLLFLA5';

  /// Ankora swap fee → Infinora treasury (in the same transaction, shown
  /// before the swap). Off until a treasury address is set at build time:
  /// --dart-define=ANKORA_TREASURY=G… (a multisig account).
  static const String treasury = String.fromEnvironment(
    'ANKORA_TREASURY',
    // testnet treasury (owner's testnet G, 18 Dec 2026) — mainnet needs its own multisig
    defaultValue: isTestnet ? 'GCHMM3MA2V7DPG3NJPHN4Q3ICMUCFCAVW5WH2RJSHDAOVWYSKGR2CPWF' : '',
  );
  static const int swapFeeBps = int.fromEnvironment('ANKORA_SWAP_FEE_BPS', defaultValue: 30); // 0.30 %

  /// Testnet test points for the XLM/TINP pool (fixed supply, issuer locked).
  /// Test only — no value, no promise of any price.
  static const String tinpCode = 'TINP';
  static const String tinpIssuer = 'GBTHKWLMUBM77SLH3ZK4E5P6S3VGLCNKMAVYKUMMDL63H7ULCAQRKNG4';

  /// XLM kept in the G account so it stays open (base reserve + signers +
  /// trustline) and can pay its own fees.
  static const String gKeepXlm = '3';

  static const String explorer = 'https://stellar.expert/explorer/testnet';

  static const bool isTestnet = true;
}
