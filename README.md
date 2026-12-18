# Ankora (अंकोरा) — Infinora Labs

**Stellar पर passkey wallet — फ़िंगरप्रिंट/चेहरे से, बिना 24 शब्द।**
A passkey smart wallet on Stellar — fingerprint or face, no seed phrase.

> स्थिति / Status: **v0.1, सिर्फ़ Stellar TESTNET**. यहाँ का XLM नकली है। Mainnet बाद में, audit के बाद।
> Testnet only. The XLM here is test money. Mainnet comes later, after an audit.

---

## हिंदी

### यह क्या है
Ankora, Infinora Labs का "Mother App" है। पहला हिस्सा: एक wallet जो
- फ़िंगरप्रिंट/चेहरे (passkey) से बनता और खुलता है — चाबी फ़ोन की सुरक्षित चिप में रहती है, हमारे पास कभी नहीं आती;
- Stellar blockchain पर एक **smart account** (OpenZeppelin `stellar-accounts` v0.8.0) है;
- नेटवर्क फ़ीस यूज़र नहीं देता — OpenZeppelin Stellar Channels relayer देता है (testnet पर मुफ़्त)।

### अभी क्या-क्या चलता है (v0.1)
1. फ़िंगरप्रिंट से नया wallet बनाना (एक बार की मंज़ूरी, 30–60 सेकंड)।
2. उसी या नए फ़ोन/कंप्यूटर पर passkey से wallet खोलना।
3. मुफ़्त test XLM लेना (Friendbot)।
4. बैलेंस देखना, XLM भेजना (हर बार फ़िंगरप्रिंट)।
5. हर लेन-देन का stellar.expert लिंक।
6. हिंदी / English।

### v0.2 — सुरक्षा (13 Dec 2026)
7. **चाबियाँ दिखना:** wallet पर कितनी passkey और कितनी backup चाबी लगी हैं। सिर्फ़ एक चाबी हो तो चेतावनी।
8. **दूसरी passkey जोड़ना:** दूसरा फ़ोन, कंप्यूटर या security key, ताकि एक device खो जाए तो wallet बंद न हो।
9. **Recovery Kit:** ब्राउज़र में एक backup Stellar चाबी बनती है, एक बार दिखती है, प्रिंट/PDF होती है, और मालिक के आख़िरी 6 अक्षर लिखने के बाद ही wallet पर (Delegated signer) जुड़ती है। गुप्त चाबी कहीं सेव या भेजी नहीं जाती।
10. **विरासत पत्र:** उसी प्रिंट में परिवार के लिए हाथ से भरने वाला हिस्सा (मालिक, वारिस, काग़ज़ कहाँ है) और आसान निर्देश।
11. **पता शेयर करें** बटन।

### Vercel पर चलाना (मालिक के लिए)
1. Vercel → **Add New → Project** → GitHub से `Infinora-Labs/ankora` चुनें → **Deploy**। (Framework अपने-आप Next.js पकड़ेगा।)
2. कोई env ज़रूरी नहीं। testnet relayer की मुफ़्त key सर्वर अपने-आप ले लेता है।
   - चाहें तो अपनी key: https://channels.openzeppelin.com/testnet/gen खोलें → key को Vercel → Settings → Environment Variables में `CHANNELS_API_KEY` नाम से डालें (Secret; GitHub/चैट में कभी नहीं)।
3. खुलने वाले पते (जैसे `ankora-xxx.vercel.app`) पर Chrome/Safari में जाएँ → नाम लिखें → "फ़िंगरप्रिंट से नया wallet बनाएँ"।

ध्यान: passkey उसी डोमेन से बँधती है। testnet डोमेन: `ankora-opal.vercel.app` (Vercel का लिंक); mainnet बाद में `ankora.infinoraworld.com` पर (अलग passkeys)। डोमेन बदला तो पुराने डोमेन वाले wallet नए डोमेन पर passkey से नहीं खुलेंगे — testnet में यह ठीक है।

### नियम
- कोई secret (relayer key, seed) कभी GitHub/चैट में नहीं — सिर्फ़ Vercel env।
- INP अभी सिर्फ़ points हैं; कोई दाम/मुनाफ़े का वादा नहीं।
- Mainnet से पहले: audit, relayer की पूरी जाँच (wallet/token allowlist, fee सीमा), "Recovery Kit से वापसी" ऐप के अंदर।

### आगे (Roadmap)
देखें [`docs/ROADMAP.md`](docs/ROADMAP.md): Recovery Kit (लिखित backup चाबी), Guardians, वारिस (nominee), Infinora Connect SDK, INP, साथी ऐप।

---

## English

### What it is
Ankora is the Infinora Labs "mother app". Part one is a wallet that is created and unlocked with a passkey (WebAuthn, secp256r1), lives on Stellar as an OpenZeppelin smart account, and never charges the user a network fee (fees are sponsored through OpenZeppelin Stellar Channels).

### Stack
- **Next.js 16** (App Router), React 19, plain JavaScript.
- **smart-account-kit 0.11** + **@stellar/stellar-sdk 17** (browser only, loaded lazily).
- `app/api/send` — server relay to `https://channels.openzeppelin.com/testnet`:
  same-origin only, per-IP rate limit, body checks, and only two kinds of calls are sponsored:
  deploying the Ankora smart-account WASM (`c514d35e…`) or invoking a contract.
  Uses `CHANNELS_API_KEY` if set, otherwise a free testnet key from `/gen`.

### v0.2 security
- Key list of the default context rule (passkeys vs. delegated backup keys).
- Add a second passkey (`kit.signers.addPasskey` + `signAndSubmitAdmin`).
- Recovery Kit: a backup Stellar keypair made in the browser, shown once, printable with a family "heritage letter"; the owner types the last 6 characters, then it is added as a Delegated signer (`kit.signers.addDelegated`). On testnet the key's account is created with Friendbot first. The secret is never stored or sent.
- In-app "restore from Recovery Kit" is the next step (v0.3).

### Testnet contracts
| What | Id |
|---|---|
| Smart account WASM (stellar-accounts v0.8.0) | `c514d35ea67eaea9bfc1fb3327854c0c06111bc1ddebd4fe217c504c1004b9e1` |
| WebAuthn verifier | `CC7EKIHQP3TN4CARQDND6CEOY2UXLWWC2X5GHTD5NLAT7BG5GPZIOM3F` |
| Native XLM (SAC) | `CDLZFC3SYJYDZT7K67VZ75HPJVIEUVNIXF47ZG2FB2RMQQVU2HHGCYSC` |

Source: [stellar/smart-account-kit](https://github.com/stellar/smart-account-kit) testnet defaults.

### Develop
```bash
npm install
npm run dev      # http://localhost:3000 (passkeys work on localhost)
npm test         # relay + recovery unit tests
npm run build
```

### Security
Unaudited, testnet only. The smart-account contracts and SDK carry their own warnings (see their READMEs). Do not hold real value. See [SECURITY.md](SECURITY.md).

### License
Apache-2.0 © 2026 Infinora Labs.
