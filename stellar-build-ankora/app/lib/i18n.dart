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
    'amount_empty': {'hi': 'रकम लिखें', 'en': 'Enter an amount'},
    'amount_bad': {'hi': 'रकम सही नहीं', 'en': 'Amount is not valid'},
    'amount_decimals': {'hi': 'दशमलव के बाद ज़्यादा से ज़्यादा 7 अंक', 'en': 'At most 7 digits after the point'},
    'amount_zero': {'hi': 'रकम 0 से ज़्यादा हो', 'en': 'Amount must be more than 0'},
    'amount_more': {'hi': 'बैलेंस से ज़्यादा', 'en': 'More than your balance'},
    'err_address': {'hi': 'पता सही नहीं (G… या C… होना चाहिए)', 'en': 'Address is not valid (must start with G… or C…)'},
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
