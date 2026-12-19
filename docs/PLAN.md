# Infinora Labs — Stellar / Ankora योजना (सारे फ़ैसले और सुझाव)

Owner: Ranjeet Nishad (Pi @RK33), Infinora Labs · Updated: 18 Dec 2026
यह फ़ाइल 17–18 Dec 2026 की बातचीत के सारे फ़ैसले और Claude के सुझाव एक जगह रखती है।
संबंधित: [`ECOSYSTEM.md`](ECOSYSTEM.md) (खुला इकोसिस्टम) · [`ROADMAP.md`](ROADMAP.md) · [`../stellar-build-ankora/README.md`](../stellar-build-ankora/README.md) (मोबाइल ऐप)

---

## 1. दिशा (मालिक का फ़ैसला)
- अपना **Web3 इकोसिस्टम**, **Pi SDK से अलग**, **Stellar** पर।
- **Ankora = Mother App / वॉलेट।** हमारे और बाहरी डेवलपर के सारे ऐप इसी से जुड़ेंगे।
- **Infinora टोकन अलग** रहेगा — Stellar पर अपना asset, Ankora में दिखेगा। (वॉलेट के अंदर "बनता" नहीं।)
- पहले **APK**, फिर Google Play। सुरक्षा सबसे ऊपर। नाम अभी **Ankora**।
- **अपना नया blockchain अभी नहीं** (सलाह): Stellar पर अपने ऐप + वॉलेट + asset ही "अपना नेटवर्क"। नई चेन बाद में, सच में ज़रूरत हो तो।
- Pi वाले ऐप (`Infinora-world`) **जैसे हैं वैसे** — Pi review चल रहा है, listing में "Pi Exclusive Transactions" का वादा है। उनमें Stellar टोकन/रिचार्ज/Google Ads नहीं।
- CA/वकील से बात हो चुकी (मालिक के अनुसार)। फिर भी याद रहे: भारत में FIU-IND (FINgate) रजिस्ट्रेशन, VDA पर 30% टैक्स + 1% TDS; टोकन बेचकर पैसा जुटाना (ICO) नहीं; INP/टोकन का कोई दाम/मुनाफ़े का वादा नहीं।

## 2. तकनीक
- मोबाइल: **Flutter** + आधिकारिक `stellar_flutter_sdk` (OpenZeppelin smart accounts + passkeys)। दूसरा विकल्प Kotlin Multiplatform (जब उसका smart-account हिस्सा पक्का हो)।
- वॉलेट: **non-custodial passkey smart account** — चाबी फ़ोन की सुरक्षित चिप में, हमारे पास कभी नहीं।
- पूरा ढाँचा: Flutter ऐप + वेब Ankora (Next.js) + fee relay (Vercel) + Stellar contracts।
- वेब और ऐप एक ही डोमेन — एक ही passkey दोनों में। **testnet: `ankora-opal.vercel.app`** (Vercel का अपना लिंक, कोई DNS नहीं); **mainnet (बाद में): `ankora.infinoraworld.com`** (अलग Vercel प्रोजेक्ट/branch, अलग APK)। passkey डोमेन से हमेशा बँधती है, इसलिए टेस्ट असली डोमेन पर नहीं।
- Google Play: non-custodial वॉलेट उसकी crypto licensing policy से बाहर।

## 3. वॉलेट की सुरक्षा और रिकवरी (परतें)
| परत | स्थिति |
|---|---|
| Passkey (Google Password Manager में सिंक — नए फ़ोन पर उसी Google खाते से) | ✅ v0.1 |
| दूसरी passkey / दूसरा डिवाइस | ✅ v0.2 |
| **Recovery Kit** (काग़ज़ वाली बैकअप चाबी + विरासत पत्र) | ✅ v0.2 |
| **Recovery Kit से नए फ़ोन पर वापस खोलना** | ✅ v0.2 |
| **रिकवरी पासवर्ड** — बैकअप चाबी फ़ोन में ही पासवर्ड (Argon2id) से एन्क्रिप्ट; डिब्बा Google Drive/हमारे सर्वर पर; हमें पासवर्ड नहीं पता; कम से कम 12 अक्षर या 6 शब्द; भूलने पर हम भी नहीं खोल सकते — इसलिए अकेली परत नहीं | v0.3 |
| रोज़ की भेजने की सीमा (spending limit policy) | v0.3 |
| PIN वाली चाबी (जिन फ़ोन में passkey नहीं) | v0.3 |
| **Guardians** — 3 में से 2 भरोसेमंद लोग नई चाबी जोड़ सकें | v0.4 |
| **नॉमिनी (वारिस)** — मालिक N महीने (6/12) निष्क्रिय → नॉमिनी दावा → 30 दिन इंतज़ार (मालिक एक फ़िंगरप्रिंट से रद्द कर सके) → अधिकार; इसके लिए **अपना Soroban contract + बाहरी audit** | v0.4 |
| बाहरी audit, फिर mainnet | mainnet से पहले |

- **Face Lock:** कोई चेहरा-डेटाबेस नहीं। passkey फ़ोन का अपना लॉक (फ़िंगरप्रिंट/Face/PIN) इस्तेमाल करती है; चेहरा सिर्फ़ फ़ोन की चिप में। अपने सर्वर पर चेहरे रखना निजता क़ानून (DPDP) और चोरी — दोनों का जोखिम।
- नियम: जब तक कम से कम एक बैकअप न हो, ऐप "सिर्फ़ एक चाबी" की लाल चेतावनी दिखाए (v0.2 में है)।

## 4. रिपो का ढाँचा
| रिपो | किसके लिए |
|---|---|
| `Infinora-Labs/ankora` (public) | वॉलेट (वेब + `stellar-build-ankora/app` Flutter) |
| `Infinora-Labs/labs-apps` (private, नया) | हमारी टीम के ऐप: `apps/infinora` (मदर ऐप), gilli, vastu, pom, gita, nagrama; `packages/ankora-connect`, ui, i18n; `services/recharge` |
| `Infinora-Labs/ankora-connect` (public, नया) | बाहरी डेवलपर का SDK + docs + उदाहरण |
| `Infinora-Labs/ankora-registry` (public, नया) | listing, जाँच के नियम और नतीजे |
- Pi वाले ऐप का कोड **कॉपी करके, Pi SDK निकालकर** labs-apps में; पुराने रिपो को नहीं छूना।
- बाहरी डेवलपर अपने GitHub से आएँगे — उन्हें हमारे private रिपो की ज़रूरत नहीं। (पूरा: ECOSYSTEM.md)

## 5. Infinora (Labs) में लॉगिन
- **लॉगिन = "Ankora से जारी रखें"** (passkey/फ़िंगरप्रिंट); सर्वर की चुनौती पर वॉलेट साइन करता है।
- **Username = पहचान**, पासवर्ड नहीं: 3–20 अक्षर `a-z 0-9 _`, unique; आरक्षित (`admin`, `infinora`, `ankora`, `support`, `official`…) और नक़ल वाले नाम बंद; साल में 1 बदलाव; पुराना नाम 90 दिन किसी को नहीं। username वॉलेट पते से जुड़ा — `@नाम` पर पैसे भेज सकें।
- ईमेल/फ़ोन **वैकल्पिक** (रसीद, सूचना, रिचार्ज) — लॉगिन का तरीका नहीं (SMS ख़र्च, SIM-swap ख़तरा, Google पर निर्भरता)।
- लैपटॉप/PC: QR → फ़ोन के Ankora से मंज़ूरी (WhatsApp Web जैसा)।
- फ़ोन खोया: पहले Ankora में Recovery, फिर Infinora में "Ankora से जारी रखें"।
- **पक्का नियम: secret key (S…) सिर्फ़ Ankora में टाइप हो — Infinora या किसी और ऐप में कभी नहीं** (नक़ली ऐप से चोरी रोकने के लिए)।
- Session की समय-सीमा, डिवाइस सूची, "सब जगह से लॉगआउट" (जैसा Pi वाले ऐप में बनाया)।

## 6. मदर ऐप: रिचार्ज, सब्सक्रिप्शन, Ads
- **रिचार्ज** (मोबाइल/DTH/बिल): B2B रिचार्ज API कंपनी; यूज़र UPI/कार्ड से भुगतान (Razorpay/Cashfree जैसे gateway); सर्वर API बुलाए; INP सिर्फ़ cashback points।
  - कंपनी चुनना: 3–4 से लिखित रेट; BBPS (NPCI) अधिकृत साझेदारी, GST बिल, test API, settlement समय, uptime। IndiaMart के "सबसे ज़्यादा कमीशन" दावों पर सीधे भरोसा नहीं। आम तौर पर DTH पर मोबाइल से ज़्यादा, बिल पर कम कमीशन।
  - API keys सिर्फ़ सर्वर env में।
- **सब्सक्रिप्शन:** Play Store पर डिजिटल सुविधाओं के लिए आम तौर पर Google Play Billing (Google फ़ीस) ज़रूरी; असली सेवाओं (रिचार्ज) पर नहीं; APK में UPI Autopay। Play Store से पहले नियम ताज़ा जाँचना।
- **Ads:** ऐप में AdMob (इनाम वाले भी), वेब पर AdSense; Pi वाले ऐप में Pi Ad Network ही।

## 7. Native सुविधाएँ (जो Pi Browser में बंद थीं) — सुरक्षा के साथ खुली
| सुविधा | कहाँ पहले | सुरक्षा का नियम |
|---|---|---|
| तैरती कॉल/मीटिंग (असली Android PiP) | Infinora | कॉल के दौरान notification दिखे; माइक/कैमरा यूज़र चालू करे |
| बैकग्राउंड कॉल + आने वाली कॉल की पूरी स्क्रीन | Infinora | end-to-end encryption; Android 14+ सही foreground-service घोषणा |
| अपनी push notification (FCM) | सब | notification में निजी बात नहीं; हर प्रकार अलग से बंद हो सके |
| फ़ोन की अपनी आवाज़ (TTS, ऑफ़लाइन) + लॉक-स्क्रीन ऑडियो | गीता | Azure की ज़रूरत नहीं |
| प्रिंट / PDF सेव-शेयर | वास्तु | फ़ाइल सिर्फ़ यूज़र के चुने फ़ोल्डर में |
| ऑफ़लाइन (पढ़ना, पुरानी चैट, नक्शे) | गीता, Infinora, वास्तु | फ़ोन का डेटा एन्क्रिप्टेड |
| QR स्कैन से पेमेंट; आगे NFC | Ankora | रकम/पाने वाला साफ़, फ़िंगरप्रिंट |
| Home-screen widget (बैलेंस, आज का श्लोक, मीटिंग) | Ankora, गीता | बैलेंस छिपाने का विकल्प |
| ऐप-से-ऐप deep link (Infinora ↔ Ankora) | सब | सिर्फ़ verified App Links |
| कंप्यूटर ऐप (Windows/Mac/Linux, Flutter) | बाद में | वही passkey |
- "फ़ोन स्वतंत्र, यूज़र स्वतंत्र": डेटा export, कोई lock-in नहीं; अनुमति तभी जब ज़रूरत (कारण के साथ); वैकल्पिक ऐप-लॉक + auto-lock; कम बैटरी/डेटा; कोई छिपी ट्रैकिंग नहीं; Play Data Safety सच।
- पक्की रेखा: **पैसा, चाबी और निजी डेटा हमेशा यूज़र की मंज़ूरी से** — बाक़ी सब खुला।

## 8. क्रम
1. Ankora APK v0.2 की कई फ़ोनों पर जाँच (डोमेन + `ANKORA_ANDROID_SHA256` + redeploy के बाद)।
2. पक्की APK साइनिंग key (GitHub Secrets)।
3. `labs-apps` + `ankora-connect` (लॉगिन); पहले Infinora मदर ऐप (Pi SDK की जगह Ankora)।
4. रिचार्ज (मालिक की चुनी कंपनी), Ads, सब्सक्रिप्शन; native सुविधाएँ।
5. बाक़ी ऐप एक-एक करके; `ankora-registry` + बाहरी डेवलपर docs।
6. Ankora v0.3 (रिकवरी पासवर्ड, सीमा, PIN) → v0.4 (Guardians, नॉमिनी contract) → audit → mainnet → Play Store।

---

## English (short)
Own Web3 ecosystem on Stellar, separate from Pi; Ankora is the non-custodial passkey wallet / mother app; Infinora token is a separate Stellar asset. Flutter + official stellar_flutter_sdk. Recovery in layers (synced passkey, second device, paper Recovery Kit + restore — done in v0.2; password-encrypted backup, spending limit, PIN key — v0.3; guardians and a time-locked nominee contract with audit — v0.4). No face database: passkeys use the phone's own biometrics. Repos: ankora (public), labs-apps (private, our apps copied without Pi SDK), ankora-connect and ankora-registry (public, outside developers). Login in Infinora Labs = "Continue with Ankora" + a unique username (identity, not a password); email/phone optional; the secret key is only ever typed in Ankora. Mother app: recharge via a BBPS-authorised B2B API paid by UPI/card, AdMob/AdSense, subscriptions per Play Billing rules. Native features (real PiP calls, background calls, own push, offline TTS, print/PDF, offline mode, QR pay, widgets, verified deep links) are open, but money, keys and private data always need the user's approval.


## Standing rule (18 Dec 2026): every Infinora app connects to the Ankora wallet

Every change from now on keeps this in mind, so a new repo can plug in at once:
- **ankora-connect** — one standard for all apps: `ankora://connect` (deep link, with a web
  fallback page) for sign-in by signing a challenge (SEP-10 / SEP-53 style), and
  `ankora://pay` for payment requests. Small client package + copy-paste README template.
- The wallet code stays modular (wallet / chain / UI apart) so the connect screen is one page.
- **ankora-registry** lists each app (name, domain, icon) so the wallet can show who is asking.


## Standing rule (19 Dec 2026): the in-app browser is open like Chrome

Apps inside Ankora may use PiP, floating windows, downloads (PDF), uploads, camera/mic, fullscreen —
nothing is blocked (unlike closed app browsers). Ankora only adds safety: real domain, 🔒, warnings,
verified badge, confirm screens. Details: `docs/ECOSYSTEM.md` → "Ankora DApp browser".
