# Stellar Build — Ankora (अंकोरा) मोबाइल ऐप

यह फ़ोल्डर **Ankora के मोबाइल ऐप (APK / Play Store)** की योजना और आगे उसका कोड रखने के लिए है।
वेब वाला Ankora (Next.js, v0.2) रिपो की जड़ में जैसा है वैसा ही रहेगा। यह हिस्सा उससे अलग है।

This folder holds the plan, and later the code, for the **Ankora mobile app (APK / Play Store)**.
The web Ankora (Next.js, v0.2) in the repo root stays as it is; this part is kept separate.

- Owner: Ranjeet Nishad (Pi @RK33), Infinora Labs
- License: Apache-2.0 (same as the repo)
- Status: **v0.1 तैयारी — Flutter ऐप का पहला ढाँचा (testnet), अभी किसी फ़ोन पर चलाकर नहीं जाँचा** (18 Dec 2026)

---

## हिंदी

### तय बातें (मालिक के आदेश से)
1. Ankora **Stellar** पर बनेगा। Pi SDK से इसका कोई लेना-देना नहीं।
2. Ankora = **वॉलेट (Mother App)**। Infinora और बाक़ी ऐप इसी से जुड़ेंगे (Infinora Connect)।
3. **Infinora टोकन अलग** रहेगा — Stellar पर अपना asset, जो Ankora में दिखेगा। वॉलेट के अंदर नहीं "बनेगा"।
4. पहले **APK** से चलेगा, फिर Google Play की कोशिश।
5. सुरक्षा सबसे ऊपर: वॉलेट **non-custodial** — चाबी सिर्फ़ यूज़र के फ़ोन की सुरक्षित चिप में (passkey), हमारे सर्वर पर कभी नहीं।
6. नाम अभी **Ankora** ही रहेगा।
7. Pi Browser वाले ऐप (Infinora आदि) में Stellar टोकन नहीं जुड़ेगा (वहाँ सिर्फ़ Pi; listing में "Pi Exclusive Transactions" टिक है)।

### तकनीक कौन-सी? (18 Dec 2026 की जाँच)
| विकल्प | Stellar smart account + passkey | फ़ायदा | कमी |
|---|---|---|---|
| **Flutter** (Dart) | ✅ आधिकारिक `stellar_flutter_sdk` में OpenZeppelin smart accounts + passkey (Android/iOS/Web) तैयार | वही contracts जो वेब Ankora में हैं; एक कोड से Android + iOS | Dart नई भाषा; हमारे सर्वर पर Flutter नहीं — APK GitHub Actions से बनेगा |
| **Kotlin Multiplatform + Compose** | 🟡 Soneso KMP SDK में smart account का काम (SCF #41 से funded) | सबसे "native", Android Keystore सीधे | ज़्यादा काम, smart account हिस्सा नया |
| **React Native + Expo** (RN 0.88 / Expo SDK 58) | 🟡 JS SDK + `react-native-passkeys` जोड़कर ख़ुद बनाना पड़ेगा | वेब Ankora का JS कोड कुछ हद तक दोबारा; EAS से cloud APK | smart-account-kit ब्राउज़र के लिए है, मोबाइल में ढालना पड़ेगा |
| Tauri Mobile / Capacitor | ❌ तैयार नहीं | वेब कोड ज़्यादा | वॉलेट के लिए कमज़ोर विकल्प |

**मेरी सलाह:** Flutter — क्योंकि Stellar का smart account + passkey वहाँ आज ही आधिकारिक रूप से तैयार है। दूसरा विकल्प: Kotlin Multiplatform (जब Soneso का smart account हिस्सा पक्का हो जाए)।
**याद रखें:** कोई framework अपने-आप "ज़्यादा सुरक्षित" नहीं होता। सुरक्षा डिज़ाइन से आती है — चाबी चिप में, audited contracts, सख़्त relayer।

### पूरा ढाँचा ("full stack")
```
[Ankora ऐप (Flutter)]  ──passkey से साइन──▶  [Relayer सर्वर (फ़ीस, Vercel/Cloudflare)]  ──▶  [Stellar: smart account contracts]
[Ankora वेब (Next.js)] ──वही passkey (एक ही डोमेन)──┘
[Infinora / बाक़ी ऐप] ──"Ankora से मंज़ूरी" (Infinora Connect)──▶ Ankora ऐप
```

### सुरक्षा योजना
1. चाबी: सिर्फ़ passkey (फ़ोन की चिप); seed नहीं; सर्वर पर कोई secret यूज़र का नहीं।
2. वेब और ऐप का एक ही डोमेन (rpId) `ankora-opal.vercel.app` + `assetlinks.json` (Android) — ताकि एक ही passkey दोनों में चले।
3. Relayer: सिर्फ़ हमारे contracts/तरीके, फ़ीस-सीमा, rate limit, simulation जाँच (smart-account-kit के relayer-proxy जैसी)।
4. ऐप: Play Integrity / root-emulator पहचान, R8 obfuscation, screenshot/रिकॉर्डिंग रोक (FLAG_SECURE), certificate pinning, सिर्फ़ HTTPS।
5. APK साइन करने वाली चाबी सिर्फ़ मालिक के पास — GitHub/चैट में कभी नहीं (CI में GitHub Secret)।
6. Recovery: दूसरी passkey, Recovery Kit, आगे Guardians / वारिस (ROADMAP देखें)।
7. Mainnet से पहले: बाहरी audit, रोज़ की भेजने की सीमा, bug bounty।

### Play Store और क़ानून (मैं वकील नहीं)
- Google Play: non-custodial वॉलेट उसकी crypto exchange/software wallet licensing policy के दायरे से बाहर है।
- भारत: वॉलेट/टोकन जारी करने वालों के लिए FIU-IND (FINgate) रजिस्ट्रेशन, VDA पर 30% टैक्स + 1% TDS। टोकन बेचकर पैसा जुटाना (ICO) नहीं। CA/वकील से पक्का करें; पहले कंपनी बनाएँ।
- INP / Infinora टोकन: कोई दाम या मुनाफ़े का वादा नहीं।

### क्रम (प्रस्ताव)
1. Ankora मोबाइल v0.1 (testnet): passkey से वॉलेट बनाना/खोलना, बैलेंस, XLM भेजना — वेब वाले contracts + relayer।
2. GitHub Actions से APK (हर push पर)।
3. Infinora टोकन: Stellar **testnet** पर अलग asset, Ankora में दिखाना।
4. Infinora Connect → audit → mainnet → Play Store।

कोड मालिक के "शुरू करिए" के बाद ही।

---

## v0.1 — क्या बना है (18 Dec 2026)

```
stellar-build-ankora/app/          Flutter ऐप (package: com.infinoralabs.ankora)
  lib/config.dart                  testnet पते (वेब Ankora जैसे ही contracts)
  lib/wallet.dart                  वॉलेट: passkey से बनाना/खोलना, बैलेंस, XLM भेजना
  lib/main.dart                    स्क्रीन (हिंदी/English)
  lib/amounts.dart, lib/i18n.dart  रकम की जाँच, भाषा
  test/                            unit tests
  android/                         सख़्त सेटिंग: FLAG_SECURE, बैकअप बंद, सिर्फ़ HTTPS, minSdk 28
.github/workflows/ankora-android.yml   हर push पर APK बनाता है (Artifacts → ankora-apk)
app/api/assetlinks/route.js + next.config.mjs   वेब पर /.well-known/assetlinks.json
lib/relay.js                       relay अब मोबाइल ऐप (बिना Origin) की भी सुनता है
```

- **ऐप में:** फ़िंगरप्रिंट से नया वॉलेट (testnet में मुफ़्त XLM), उसी passkey से खोलना, बैलेंस, XLM भेजना (हर बार फ़िंगरप्रिंट), "इस फ़ोन पर बंद करें"।
- **ऐप में नहीं:** कोई seed, कोई निजी चाबी, कोई API key। सिर्फ़ credential id और वॉलेट पता, एन्क्रिप्टेड (Android Keystore)।
- **testnet का समझौता:** वॉलेट बनाने का deploy सीधे Soroban RPC से (SDK का सार्वजनिक testnet deployer, जिसके पास बाद में वॉलेट पर कोई अधिकार नहीं)। भेजने की फ़ीस relay देता है। Mainnet पर: अपना deployer + relay में पूरे envelope की जाँच + Play Integrity।
- **सीमा:** इस सर्वर पर Flutter नहीं है, इसलिए कोड यहाँ compile नहीं हुआ। पहली जाँच GitHub Actions की build है — वहाँ जो ग़लती आएगी, ठीक करेंगे।

## v0.2 — Recovery (18 Dec 2026)
- **चाबियों की गिनती:** कितनी passkey, कितनी बैकअप चाबी; सिर्फ़ एक चाबी हो तो लाल चेतावनी।
- **दूसरी passkey जोड़ें:** दूसरा फ़ोन (QR), security key या दूसरा password manager।
- **Recovery Kit:** फ़ोन पर नई बैकअप चाबी बनती है, एक बार दिखती है (कॉपी/स्क्रीनशॉट नहीं), मालिक काग़ज़ पर लिखकर आख़िरी 6 अक्षर डालता है, फिर फ़िंगरप्रिंट से वॉलेट पर जुड़ती है। चाबी फ़ोन में सेव नहीं होती। साथ में विरासत पत्र का निर्देश।
- **Recovery Kit से वापस खोलें (नया फ़ोन):** वॉलेट पता (C…) + बैकअप चाबी (S…) → नई passkey बनकर वॉलेट पर जुड़ती है → चाबी memory से हटा दी जाती है।
- आगे (v0.3/v0.4): रिकवरी पासवर्ड (एन्क्रिप्टेड बैकअप), रोज़ की सीमा, Guardians (3 में 2), नॉमिनी (इंतज़ार वाला contract + audit)।

## इकोसिस्टम (बाहरी डेवलपर, listing)
सारे फ़ैसले और सुझाव एक जगह: [`docs/PLAN.md`](../docs/PLAN.md)। इकोसिस्टम: [`docs/ECOSYSTEM.md`](../docs/ECOSYSTEM.md): सबके लिए खुला, कोई पाबंदी नहीं — सिर्फ़ तकनीकी सुरक्षा की जाँच; बाहरी डेवलपर अपने GitHub से public `ankora-connect` SDK से जुड़ेंगे; हमारी टीम के ऐप private `labs-apps` में।

## मालिक के काम (क्रम से)
1. **डोमेन:** वेब Ankora (Vercel) को `ankora-opal.vercel.app` पर जोड़ें — passkey इसी डोमेन से बँधेगी (वेब और ऐप दोनों)।
2. **GitHub पर push** की अनुमति दें → Actions पहला APK बनाएगा।
3. **पक्की release key** (ताकि APK का fingerprint न बदले) — key लैपटॉप पर बनेगी, GitHub Secrets में जाएगी (`ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`)। चैट/रिपो में कभी नहीं।
4. build log में दिखा **SHA-256 fingerprint** Vercel env `ANKORA_ANDROID_SHA256` में डालें (यह public है) → redeploy।
5. APK फ़ोन में डालें (Android 9+, स्क्रीन-लॉक + Google खाता) → वॉलेट बनाकर देखें।

---

## English (short)

- Ankora mobile = non-custodial Stellar wallet (passkey smart account), separate from the Pi apps. The Infinora token will be its own Stellar asset shown in Ankora.
- Stack research (18 Dec 2026): **Flutter** recommended — the official `stellar_flutter_sdk` ships OpenZeppelin smart accounts with WebAuthn passkeys on Android/iOS/Web. Alternatives: Kotlin Multiplatform (Soneso KMP SDK smart-account work, SCF #41), React Native/Expo (needs own passkey→Soroban glue). Avoid demo/unaudited kits (e.g. `flutter_passkey_kit`).
- Same rpId for web and app (`ankora-opal.vercel.app` + assetlinks.json), strict relayer, Play Integrity, obfuscation, FLAG_SECURE, cert pinning, signing key never in git, external audit before mainnet.
- Google Play: non-custodial wallets are out of scope of its crypto licensing policy. India: FIU-IND registration and VDA tax apply to issuers/service providers — get legal advice.
- v0.1 scaffold (18 Dec 2026): Flutter app in `app/` (create/open wallet with passkey, balance, send XLM), hardened Android settings, CI APK build, `/.well-known/assetlinks.json` on the web app, relay accepts the mobile app. Not compiled locally (no Flutter here) — the first CI run is the compile check.


## v0.3 (18 Dec 2026) — G address, Receive QR, Swap prototype, stable key

- **Plain G account** next to the smart wallet (C): for exchanges and future bridges.
  Key in Android Keystore-encrypted storage; every use asks for the passkey (fingerprint).
  The Recovery Kit backup key is a co-signer, so a new phone gets the G account back too
  (old phone key switched off). Mainnet G creation is not built yet (needs funding from C).
- **G → C** in one tap ("Move to smart wallet"); send from C or G; C → G works (token transfer).
- **Receive** page with QR for C and G. **Swap prototype**: XLM ↔ USDC on the Stellar DEX (from G).
- Simpler home: balance cards + Send / Receive / Swap; error dialog shows the technical reason;
  each send shows how many seconds it took.
- CI runs a **real testnet check** (`flutter test --tags network`): G→G, G→C, token→G,
  recovery with the backup key, swap. First run: every step ~4.5–5 s (one Stellar ledger).
- **Stable signing key**: CI derives it from one secret phrase `ANKORA_SIGNING_SEED`
  (`tools/derive_keystore.py`), so the fingerprint stops changing.

Speed note: a Stellar ledger closes about every 5 seconds, so ~5 s per confirmed payment is
the network's floor; under 3 s is not possible for a confirmed transaction.


## v0.4 (18 Dec 2026)

- One G account **per smart wallet** (v0.3's phone-wide G moves to the first wallet opened).
- Every result shows the **full transaction hash**, copy, and a stellar.expert link; time split
  into network time and total time.
- **Transaction report**: C via Soroban RPC transfer events (~7 days, small ledger windows in
  parallel), G via Horizon (payments, swaps, token transfers).
- **QR scanner** (mobile_scanner) on the Send page; pasted/scanned text is searched for a G/C address.
- Faster C sends: context rule id passed directly, own 0.5 s confirmation polling; fingerprint
  reused for 2 minutes (Recovery Kit: 2 prompts instead of 3).
- **Tokens**: add any Soroban token by contract (USDC testnet quick-add), balances on home, send from C.
- **Live price** XLM / USDC (CoinGecko, mainnet market price; testnet coins have no value).
- CI testnet check now also covers history, token info, read speed (~80 ms) and prices.

## v0.5 (18 Dec 2026)

- Logo B (shield + gold hexagon + sprout): launcher icon (adaptive) and in-app header.
- APK per CPU: arm64 **21 MB** (was 70 MB), armeabi-v7a 18.7 MB; QR model from Google Play services.
- Dark testnet bar; sent = red, received = green; green tick on copy and on the selected option.
- Swap: rate, market price (CoinGecko) comparison, >5 % warning; **Ankora fee → treasury** in the
  same transaction (`--dart-define=ANKORA_TREASURY=G…`, `ANKORA_SWAP_FEE_BPS`, default 30 = 0.30 %);
  off until a treasury is set. CI proves it: 0.5 % of 10 XLM → treasury got exactly 0.05 XLM.

## v0.6 (19 Dec 2026)

- **Many wallets** in one app (registry: contract id + passkey credential id + name, max 25);
  header switcher, rename, "new / open another"; after lock, a saved wallet opens with the fingerprint.
- Header: logo top-left, wallet name in the middle, 🔔 notification centre (balance in/out, backup
  reminder; in-app only) on the right.
- **W addresses** (Protocol 30 "Bell", CAP-84 muxed contract addresses) accepted for sending.
- Swap pairs XLM ↔ USDC and **XLM ↔ TINP**; Ankora fee always in XLM to the treasury
  (testnet treasury = owner's testnet G). Horizon 504 timeouts no longer error: the hash is polled.
- **Pool page**: reserves, price, my share, add (other side automatic) / remove (10–100 %).
- Testnet **TINP** test points: issuer `GBTHKWLMUBM77SLH3ZK4E5P6S3VGLCNKMAVYKUMMDL63H7ULCAQRKNG4`
  (locked, fixed supply 10,000,000), XLM/TINP pool seeded 40,000 XLM / 400,000 TINP.
- CI testnet check: fee to treasury from both directions, TINP swaps, pool deposit + withdraw.
