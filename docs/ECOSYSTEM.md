# Ankora ecosystem — सबके लिए खुला, सुरक्षा की जाँच के साथ

Owner: Ranjeet Nishad (Pi @RK33), Infinora Labs · Updated: 18 Dec 2026 · Status: **सिद्धांत और योजना (कोड अभी नहीं)**

## मूल सिद्धांत (मालिक के शब्दों में)
- हम Web3 इकोसिस्टम बना रहे हैं — **Pi SDK से अलग**, Stellar पर, Ankora वॉलेट के साथ।
- **किसी को रोकेंगे नहीं, किसी पर पाबंदी नहीं।** डिसेंट्रलाइज़ेशन का मतलब ही है कि रास्ता सबके लिए खुला रहे।
- हमारा काम सिर्फ़ **तकनीकी सुरक्षा की जाँच** है, ताकि कोई स्कैमर ऐप लेकर न आए और सिस्टम न बिगाड़े।
- कमी मिले तो **बताकर सुधार करवाएँगे, फिर listing** देंगे।
- हमारी अपनी टीम के ऐप (labs-apps) भी **इसी जाँच** से गुज़रेंगे — सबके लिए एक नियम।

## रिपो का ढाँचा
| रिपो | किसके लिए | कौन |
|---|---|---|
| `Infinora-Labs/ankora` (public) | वॉलेट | हमारी टीम; audit |
| `Infinora-Labs/labs-apps` (private) | हमारे अपने ऐप (Infinora मदर ऐप, Gilli, Vastu, POM, Gita, Nagrama) | हमारी टीम |
| `Infinora-Labs/ankora-connect` (public, Apache-2.0) — नया | **बाहरी डेवलपर** के लिए SDK + docs + उदाहरण ऐप | कोई भी, अपने GitHub खाते से |
| `Infinora-Labs/ankora-registry` (public) — नया | listing की सूची, जाँच के नियम, जाँच के नतीजे | सबके सामने |

बाहरी डेवलपर को हमारे private रिपो की ज़रूरत नहीं — वे अपने GitHub से `ankora-connect` इस्तेमाल करेंगे।

## बाहरी डेवलपर का रास्ता
1. `ankora-connect` SDK लगाएँ (JS / Flutter) → "Ankora से जोड़ें" (लॉगिन) और "Ankora से पेमेंट"।
2. ऐप का कोई चाबी या seed कभी न माँगे — हर पेमेंट Ankora में यूज़र की मंज़ूरी से।
3. अपना डोमेन साबित करें: `https://<डोमेन>/.well-known/ankora.json` (ऐप का नाम, डेवलपर, GitHub रिपो, contract ids, privacy/terms)।
4. registry में आवेदन (GitHub Pull Request) → अपने-आप जाँच + इंसानी जाँच → नतीजा सबके सामने।

## जाँच क्या है (पाबंदी नहीं, सुरक्षा)
**अपने-आप (हर आवेदन पर):**
- डोमेन HTTPS, `ankora.json` सही, privacy/terms मौजूद।
- ऐप seed/secret नहीं माँगता; नक़ली Ankora स्क्रीन (phishing) नहीं बनाता।
- Contracts: जाने-पहचाने/verified WASM; बिना सीमा की मंज़ूरी (unlimited approval) या छिपा `transfer` नहीं।
- पेमेंट वाले ऐप: रकम और पाने वाला साफ़ दिखे।

**इंसानी जाँच (पेमेंट या पैसे वाले ऐप):** कोड/contract की समीक्षा, टेस्टनेट पर चलाकर देखना।

**नतीजे (कारण के साथ, सबके सामने):**
- ✅ **Listed** — जाँच पास।
- 🛠️ **सुधार चाहिए** — क्या ठीक करना है, साफ़ लिखा; ठीक होते ही listing।
- ⚠️ **जाँच नहीं हुई** — ऐप फिर भी Ankora से जुड़ सकता है (on-chain किसी को रोका नहीं जा सकता), बस वॉलेट चेतावनी दिखाएगा।
- ⛔ **सिर्फ़ साबित धोखा** (scam/phishing/चोरी वाला contract) — वॉलेट में लाल चेतावनी; कारण और सबूत सार्वजनिक; अपील का रास्ता।

## वॉलेट (Ankora) में यूज़र की सुरक्षा — फ़ैसला यूज़र का
- हर मंज़ूरी की साफ़ स्क्रीन: कौन-सा ऐप/डोमेन, क्या कर रहा है, कितनी रकम, किसे।
- ऐप का दर्जा दिखे (Listed / जाँच नहीं / धोखा-चेतावनी) — रोकना नहीं, बताना।
- प्रति-ऐप सीमा (session key + रोज़ की सीमा), "जुड़े हुए ऐप" पेज से एक टैप में हटाना।
- रोज़ की भेजने की सीमा (spending limit policy)।

## समुदाय और भरोसा
- धोखे की रिपोर्ट का खुला फ़ॉर्म; हर फ़ैसले का कारण सार्वजनिक।
- Bug bounty (सुरक्षा की ग़लती बताने पर इनाम)।
- हमारे contracts और वॉलेट का कोड खुला; बाहरी audit।
- वैकल्पिक "Verified डेवलपर" बैज (जो चाहे पहचान दे) — ज़रूरी नहीं, ताकि खुलापन बना रहे।
- Listing मुफ़्त (शुरुआत में); अच्छे ऐप के लिए grants।

## Pi से अलग
- Pi वाले ऐप (Infinora-world) जैसे हैं वैसे रहेंगे — वहाँ Pi के नियम।
- Ankora संसार में Pi SDK नहीं; INP/Infinora टोकन "points"/asset — कोई दाम या मुनाफ़े का वादा नहीं।

---

## English (short)
Open, permissionless ecosystem on Stellar with the Ankora wallet, separate from Pi. Nobody is blocked; Infinora Labs only reviews **technical security**. Outside developers build from their own GitHub with a public `ankora-connect` SDK (no access to our private repos needed), prove their domain via `/.well-known/ankora.json`, and apply through a public `ankora-registry` (pull request). Automated + human checks; public results: Listed / Needs fix / Not reviewed (still works, wallet warns) / Proven scam (red warning, public evidence, appeal). Our own apps pass the same review. The wallet protects users with clear approval screens, app status badges, per-app limits and one-tap revoke — it informs rather than blocks.


## Ankora DApp browser — open by default (standing rule, 19 Dec 2026)

Every app opened inside Ankora's in-app browser gets the same freedom as a normal
browser like Chrome. Ankora does **not** block features the way some closed app
browsers do. Required, always on:

- **Picture-in-picture** for video, and a **floating / mini window** so the user can keep using the wallet.
- **Downloads** (PDF, images, files) saved to the phone, with the system "open / share".
- **File upload** and the **camera / microphone** (asked with the normal Android permission prompt).
- **Fullscreen** video, new tabs / pop-ups (shown as tabs), copy / paste, share, back / forward, reload.
- Location, notifications and other web permissions: the site asks, the user decides (never silently on, never hard-blocked).

What Ankora adds on top is **safety, not restriction**: the address bar with the real domain and 🔒,
a warning before leaving for an unknown site, the app's verified badge from `ankora-registry`, and a clear
confirmation screen for every sign-in or payment request (ankora-connect). The user stays in control.

Implementation note: the Flutter app uses a full-featured WebView (download, file chooser, permission and
fullscreen callbacks) plus Android's picture-in-picture mode; the React web wallet opens apps in an
embedded frame where the site allows it, otherwise in a new browser tab.
