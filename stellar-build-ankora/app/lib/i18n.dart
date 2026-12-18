/// Hindi / English strings for Ankora mobile.
library;

class L10n {
  L10n(this.lang);

  /// 'hi' or 'en'
  final String lang;

  String t(String key) => (_s[key] ?? const {})[lang] ?? (_s[key] ?? const {})['en'] ?? key;

  static const Map<String, Map<String, String>> _s = {
    'app': {'hi': 'अंकोरा', 'en': 'Ankora'},
    'testnet': {'hi': 'TESTNET — यहाँ का XLM नकली है', 'en': 'TESTNET — this XLM is test money'},
    'tagline': {
      'hi': 'फ़िंगरप्रिंट वाला वॉलेट। कोई 24 शब्द नहीं। चाबी सिर्फ़ आपके फ़ोन में।',
      'en': 'A fingerprint wallet. No 24 words. The key stays only in your phone.',
    },
    'name': {'hi': 'आपका नाम (वैकल्पिक)', 'en': 'Your name (optional)'},
    'create': {'hi': 'फ़िंगरप्रिंट से नया वॉलेट बनाएँ', 'en': 'Create a wallet with fingerprint'},
    'open': {'hi': 'मेरा वॉलेट खोलें', 'en': 'Open my wallet'},
    'creating': {'hi': 'वॉलेट बन रहा है… (30–60 सेकंड)', 'en': 'Creating your wallet… (30–60 seconds)'},
    'opening': {'hi': 'खुल रहा है…', 'en': 'Opening…'},
    'address': {'hi': 'आपका पता', 'en': 'Your address'},
    'copy': {'hi': 'पता कॉपी करें', 'en': 'Copy address'},
    'copied': {'hi': 'कॉपी हो गया', 'en': 'Copied'},
    'balance': {'hi': 'बैलेंस', 'en': 'Balance'},
    'refresh': {'hi': 'ताज़ा करें', 'en': 'Refresh'},
    'send': {'hi': 'XLM भेजें', 'en': 'Send XLM'},
    'to': {'hi': 'किसे (G… या C… पता)', 'en': 'To (G… or C… address)'},
    'amount': {'hi': 'कितना XLM', 'en': 'How much XLM'},
    'send_btn': {'hi': 'फ़िंगरप्रिंट से भेजें', 'en': 'Send with fingerprint'},
    'sending': {'hi': 'भेजा जा रहा है…', 'en': 'Sending…'},
    'sent': {'hi': 'भेज दिया ✅', 'en': 'Sent ✅'},
    'tx': {'hi': 'लेन-देन', 'en': 'Transaction'},
    'lock': {'hi': 'इस फ़ोन पर बंद करें', 'en': 'Lock on this phone'},
    'lock_hint': {
      'hi': 'वॉलेट Stellar पर रहता है; फ़िंगरप्रिंट से फिर खुल जाएगा।',
      'en': 'The wallet stays on Stellar; your fingerprint opens it again.',
    },
    'lang': {'hi': 'English', 'en': 'हिंदी'},
    'ok': {'hi': 'ठीक है', 'en': 'OK'},
    'sec_title': {'hi': 'सुरक्षा और रिकवरी', 'en': 'Security & recovery'},
    'sec_passkeys': {'hi': 'Passkey', 'en': 'Passkeys'},
    'sec_backups': {'hi': 'बैकअप चाबी', 'en': 'Backup keys'},
    'sec_one_key': {
      'hi': '⚠️ आपके वॉलेट पर सिर्फ़ एक चाबी है। फ़ोन और Google खाता दोनों खो गए तो वॉलेट हमेशा के लिए बंद हो सकता है। Recovery Kit बनाइए या दूसरी passkey जोड़िए।',
      'en': '⚠️ Your wallet has only one key. If you lose both the phone and the Google account, the wallet can be locked forever. Make a Recovery Kit or add another passkey.',
    },
    'add_passkey': {'hi': 'दूसरी passkey जोड़ें', 'en': 'Add another passkey'},
    'adding_passkey': {'hi': 'Passkey जुड़ रही है…', 'en': 'Adding passkey…'},
    'passkey_added': {'hi': 'नई passkey जुड़ गई ✅', 'en': 'New passkey added ✅'},
    'backup_device': {'hi': 'Ankora बैकअप डिवाइस', 'en': 'Ankora backup device'},
    'device_name': {'hi': 'इस फ़ोन का नाम (वैकल्पिक)', 'en': 'Name of this phone (optional)'},
    'kit_title': {'hi': 'Recovery Kit बनाएँ', 'en': 'Make a Recovery Kit'},
    'kit_intro': {
      'hi': 'एक बैकअप चाबी बनेगी, जो सिर्फ़ एक बार दिखेगी। उसे काग़ज़ पर साफ़-साफ़ लिखकर घर में सुरक्षित रखें। फ़ोन टूट जाए या Google खाता खो जाए, तो इसी से वॉलेट नए फ़ोन पर खुलेगा। चाबी हमारे पास कभी नहीं आती।',
      'en': 'A backup key will be made and shown only once. Write it clearly on paper and keep it safe at home. If the phone breaks or the Google account is lost, it opens the wallet on a new phone. We never receive the key.',
    },
    'kit_make': {'hi': 'बैकअप चाबी बनाएँ', 'en': 'Make the backup key'},
    'kit_warn': {
      'hi': 'यह चाबी किसी को न दिखाएँ, फ़ोटो न लें, WhatsApp/ईमेल पर न भेजें। जिसके पास यह चाबी है, वह वॉलेट चला सकता है।',
      'en': 'Never show this key to anyone, never photograph it, never send it on WhatsApp/email. Whoever has it can use the wallet.',
    },
    'kit_wallet': {'hi': 'वॉलेट का पता (C…)', 'en': 'Wallet address (C…)'},
    'kit_secret': {'hi': 'बैकअप चाबी (S…)', 'en': 'Backup key (S…)'},
    'kit_heritage': {
      'hi': 'विरासत पत्र (काग़ज़ पर हाथ से लिखें): मालिक का नाम · वारिस का नाम · यह काग़ज़ कहाँ रखा है। परिवार के लिए: Ankora ऐप खोलें → "Recovery Kit से वापस खोलें" → ऊपर का पता और चाबी लिखें।',
      'en': 'Heritage letter (write by hand on the paper): owner name · heir name · where this paper is kept. For the family: open Ankora → "Restore with Recovery Kit" → type the address and key above.',
    },
    'kit_last6': {'hi': 'लिख लिया? चाबी के आख़िरी 6 अक्षर लिखें', 'en': 'Written down? Type the last 6 characters of the key'},
    'kit_last6_wrong': {'hi': 'आख़िरी 6 अक्षर मेल नहीं खाए — काग़ज़ दोबारा देखें', 'en': 'The last 6 characters do not match — check your paper'},
    'kit_add': {'hi': 'फ़िंगरप्रिंट से बैकअप चाबी जोड़ें', 'en': 'Add the backup key with fingerprint'},
    'kit_done': {
      'hi': '✅ बैकअप चाबी वॉलेट पर जुड़ गई। काग़ज़ सुरक्षित रखें — यह चाबी इस फ़ोन में कहीं सेव नहीं हुई।',
      'en': '✅ The backup key is on the wallet. Keep the paper safe — the key is not saved anywhere on this phone.',
    },
    'restore_title': {'hi': 'Recovery Kit से वापस खोलें', 'en': 'Restore with Recovery Kit'},
    'restore_intro': {
      'hi': 'काग़ज़ वाले Recovery Kit से वॉलेट का पता और बैकअप चाबी लिखें। इस फ़ोन पर नई passkey बनेगी और वॉलेट पर जुड़ जाएगी।',
      'en': 'Type the wallet address and backup key from your paper Recovery Kit. A new passkey of this phone will be made and added to the wallet.',
    },
    'restore_btn': {'hi': 'वॉलेट वापस खोलें', 'en': 'Restore the wallet'},
    'restoring': {'hi': 'वॉलेट वापस खुल रहा है… (30–60 सेकंड)', 'en': 'Restoring the wallet… (30–60 seconds)'},
    'err_wallet_address': {'hi': 'वॉलेट का पता C… से शुरू होना चाहिए', 'en': 'The wallet address must start with C…'},
    'err_secret': {'hi': 'बैकअप चाबी सही नहीं (S… से शुरू, 56 अक्षर)', 'en': 'Backup key is not valid (starts with S…, 56 characters)'},
    'err_restore': {'hi': 'वापस खोलना नहीं हुआ — पता और चाबी जाँचें', 'en': 'Restore failed — check the address and key'},
    'amount_empty': {'hi': 'रकम लिखें', 'en': 'Enter an amount'},
    'amount_bad': {'hi': 'रकम सही नहीं', 'en': 'Amount is not valid'},
    'amount_decimals': {'hi': 'दशमलव के बाद ज़्यादा से ज़्यादा 7 अंक', 'en': 'At most 7 digits after the point'},
    'amount_zero': {'hi': 'रकम 0 से ज़्यादा हो', 'en': 'Amount must be more than 0'},
    'amount_more': {'hi': 'बैलेंस से ज़्यादा', 'en': 'More than your balance'},
    'err_address': {'hi': 'पता सही नहीं (G… या C… होना चाहिए)', 'en': 'Address is not valid (must start with G… or C…)'},
    'err_no_account': {'hi': 'यह पता Stellar पर अभी बना ही नहीं है — पहले उसमें XLM आना चाहिए', 'en': 'This address does not exist on Stellar yet'},
    'err_detail': {'hi': 'तकनीकी कारण (Claude को फ़ोटो भेजें)', 'en': 'Technical reason (send a screenshot)'},
    'ok': {'hi': 'ठीक है', 'en': 'OK'},
    'err_self': {'hi': 'अपने ही पते पर नहीं भेज सकते', 'en': 'You cannot send to your own address'},
    'err_cancelled': {'hi': 'आपने रद्द किया', 'en': 'You cancelled'},
    'err_passkey': {
      'hi': 'फ़िंगरप्रिंट/passkey नहीं चला। फ़ोन में स्क्रीन-लॉक और Google खाता होना ज़रूरी है।',
      'en': 'Fingerprint/passkey failed. The phone needs a screen lock and a Google account.',
    },
    'err_no_wallet': {'hi': 'इस passkey से कोई वॉलेट नहीं मिला', 'en': 'No wallet found for this passkey'},
    'err_send': {'hi': 'भेजना नहीं हुआ', 'en': 'Sending failed'},
    'err_network': {'hi': 'नेटवर्क या सर्वर की दिक़्क़त, फिर कोशिश करें', 'en': 'Network or server problem, please try again'},
  };
}
