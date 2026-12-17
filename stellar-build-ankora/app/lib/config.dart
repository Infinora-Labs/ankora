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
      String.fromEnvironment('RP_ID', defaultValue: 'ankoratest.infinoraworld.com');

  static const String rpName = 'Ankora';

  /// Fee-sponsoring relay (web Ankora /api/send). Users never pay fees.
  /// Override at build time: --dart-define=RELAYER_URL=https://…/api/send
  static const String relayerUrl = String.fromEnvironment(
    'RELAYER_URL',
    defaultValue: 'https://ankoratest.infinoraworld.com/api/send',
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

  static const String explorer = 'https://stellar.expert/explorer/testnet';

  static const bool isTestnet = true;
}
