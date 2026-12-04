import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:local_auth/local_auth.dart';

import 'ads.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Premium Plus security settings: the shared security PIN (App Lock + Photo Vault),
/// App Lock options, Photo Vault files and Scam Protection history.
///
/// iOS note: Apple does not let an app lock OTHER apps. App Lock on iOS locks
/// THIS app (and the Photo Vault inside it) with a PIN / Face ID / Touch ID.
class SecurityStore {
  SecurityStore._();

  static SharedPreferences? _p;
  static final _auth = LocalAuthentication();

  static Future<void> init() async {
    _p ??= await SharedPreferences.getInstance();
  }

  static String _hash(String pin) => sha256.convert(utf8.encode('pc+::$pin')).toString();

  // ---------------------------------------------------------------- PIN
  static bool get hasPin => (_p?.getString('sec_pin') ?? '').isNotEmpty;

  static Future<void> setPin(String pin) async => _p?.setString('sec_pin', _hash(pin));

  static bool checkPin(String pin) => hasPin && _p?.getString('sec_pin') == _hash(pin);

  /// Recovery question (used when the PIN is forgotten).
  static String get question => _p?.getString('sec_q') ?? '';

  static Future<void> setRecovery(String question, String answer) async {
    await _p?.setString('sec_q', question);
    await _p?.setString('sec_a', _hash(answer.trim().toLowerCase()));
  }

  static bool checkAnswer(String answer) =>
      question.isNotEmpty && _p?.getString('sec_a') == _hash(answer.trim().toLowerCase());

  // ---------------------------------------------------------------- App Lock
  static bool get appLockEnabled => _p?.getBool('lock_on') ?? false;
  static Future<void> setAppLock(bool on) async => _p?.setBool('lock_on', on);

  static bool get biometrics => _p?.getBool('lock_bio') ?? true;
  static Future<void> setBiometrics(bool on) async => _p?.setBool('lock_bio', on);

  /// Relock delay after the app goes to the background (ms). 0 = immediately.
  static int get relockMs => _p?.getInt('lock_relock') ?? 0;
  static Future<void> setRelockMs(int ms) async => _p?.setInt('lock_relock', ms);

  static Future<bool> get biometricsAvailable async {
    try {
      return await _auth.canCheckBiometrics && await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> authenticateBiometric(String reason) async {
    try {
      AdService.instance.suppressNextAppOpen();
      return await _auth.authenticate(localizedReason: reason);
    } catch (_) {
      return false;
    }
  }

  // ---------------------------------------------------------------- Photo Vault
  static Future<Directory> vaultDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/vault');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<List<File>> vaultFiles() async {
    final dir = await vaultDir();
    final files = dir.listSync().whereType<File>().toList()
      ..sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    return files;
  }

  /// Copies [source] into the vault (app-private, excluded from Photos).
  static Future<File> addToVault(File source) async {
    final dir = await vaultDir();
    final name = '${DateTime.now().microsecondsSinceEpoch}_${source.uri.pathSegments.last}';
    return source.copy('${dir.path}/$name');
  }

  // ---------------------------------------------------------------- Scam history
  static List<Map<String, dynamic>> get scamHistory {
    final raw = _p?.getString('scam_history');
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  static Future<void> addScamHistory(ScamResult r) async {
    final list = scamHistory
      ..insert(0, {'url': r.url, 'level': r.level.name, 'at': DateTime.now().millisecondsSinceEpoch});
    if (list.length > 30) list.removeRange(30, list.length);
    await _p?.setString('scam_history', jsonEncode(list));
  }

  static Future<void> clearScamHistory() async => _p?.remove('scam_history');
}

enum ScamLevel { safe, suspicious, dangerous }

class ScamResult {
  const ScamResult(this.url, this.host, this.level, this.reasons, this.score);

  final String url;
  final String host;
  final ScamLevel level;
  final List<String> reasons;
  final int score;
}

/// On-device link checker — same rules as Android `ScamDetector.kt`.
/// No link is ever sent anywhere.
class ScamDetector {
  ScamDetector._();

  static final _urlRegex = RegExp(
    r'''\b((?:https?://|www\.)[^\s<>"'()]+|(?:[a-z0-9-]+\.)+[a-z]{2,}/[^\s<>"'()]*|(?:[a-z0-9-]+\.)+(?:com|net|org|info|biz|io|co|me|ly|xyz|top|click|link|online|site|shop|store|live|app|pk|in|uk|ru|cn|tk|ml|ga|cf|gq|icu|cyou|buzz|sbs|win|vip|club|work|rest|fit|cam|support|loan|bid|monster)\b)''',
    caseSensitive: false,
  );

  static const _shorteners = {
    'bit.ly', 'tinyurl.com', 't.co', 'goo.gl', 'ow.ly', 'is.gd', 'buff.ly', 'cutt.ly',
    'rebrand.ly', 'shorturl.at', 'rb.gy', 'tiny.cc', 's.id', 't.ly', 'v.gd', 'shorte.st',
  };

  static const _riskyTlds = {
    'zip', 'mov', 'xyz', 'top', 'click', 'link', 'gq', 'tk', 'ml', 'cf', 'ga', 'work',
    'rest', 'fit', 'cam', 'country', 'kim', 'loan', 'men', 'date', 'racing', 'review',
    'win', 'bid', 'stream', 'download', 'support', 'icu', 'cyou', 'buzz', 'monster', 'sbs',
  };

  static const Map<String, Set<String>> _brands = {
    'paypal': {'paypal.com', 'paypal.me'},
    'apple': {'apple.com', 'icloud.com'},
    'icloud': {'icloud.com', 'apple.com'},
    'google': {
      'google.com', 'google.com.pk', 'google.co.uk', 'google.co.in', 'google.ae', 'goo.gl',
      'youtube.com', 'gmail.com', 'googleusercontent.com', 'googleapis.com', 'googlevideo.com',
      'googlesyndication.com', 'googleadservices.com',
    },
    'gmail': {'gmail.com', 'google.com'},
    'microsoft': {'microsoft.com', 'microsoftonline.com', 'live.com', 'outlook.com', 'office.com'},
    'outlook': {'outlook.com', 'live.com', 'microsoft.com'},
    'amazon': {'amazon.com', 'amazon.co.uk', 'amazon.de', 'amazon.in', 'amazon.ae', 'amazonaws.com'},
    'netflix': {'netflix.com'},
    'facebook': {'facebook.com', 'facebook.net', 'fb.com', 'fb.me'},
    'instagram': {'instagram.com'},
    'whatsapp': {'whatsapp.com', 'whatsapp.net', 'wa.me'},
    'telegram': {'telegram.org', 't.me'},
    'binance': {'binance.com'},
    'coinbase': {'coinbase.com'},
    'metamask': {'metamask.io'},
    'dhl': {'dhl.com'},
    'fedex': {'fedex.com'},
    'jazzcash': {'jazzcash.com.pk'},
    'easypaisa': {'easypaisa.com.pk'},
    'hbl': {'hbl.com'},
    'meezan': {'meezanbank.com'},
    'steam': {'steampowered.com', 'steamcommunity.com'},
    'tiktok': {'tiktok.com'},
  };

  static const _baitWords = [
    'login', 'signin', 'verify', 'verification', 'secure', 'update', 'account', 'wallet',
    'bonus', 'prize', 'winner', 'free', 'gift', 'claim', 'reward', 'otp', 'kyc', 'unlock',
    'suspend', 'refund', 'payment', 'billing', 'support', 'recover',
  ];

  static const _riskyExtensions = ['.apk', '.exe', '.scr', '.bat', '.msi', '.jar', '.xapk', '.ipa', '.mobileconfig'];

  static List<String> extractUrls(String text) => _urlRegex
      .allMatches(text)
      .map((m) => m.group(0)!.replaceAll(RegExp(r'[.,;:!?]+$'), ''))
      .where((u) => u.length > 4)
      .toSet()
      .toList();

  static bool looksLikeLink(String text) {
    final t = text.trim();
    if (t.isEmpty || t.contains(' ')) return false;
    var host = t.contains('://') ? t.split('://')[1] : t;
    host = host.split('/').first.split('?').first.split('@').last.split(':').first;
    return host.contains('.') && host.split('.').last.length >= 2;
  }

  static ScamResult check(String raw) {
    final trimmed = raw.trim();
    final withScheme = trimmed.contains('://') ? trimmed : 'http://$trimmed';
    final uri = Uri.tryParse(withScheme.replaceAll(' ', '%20'));
    final rawAuthority = withScheme.split('://')[1].split('/').first;
    final host = ((uri?.host.isNotEmpty ?? false)
            ? uri!.host
            : rawAuthority.split('@').last.split(':').first)
        .toLowerCase()
        .replaceAll(RegExp(r'\.$'), '');
    final path = (uri?.path ?? '').toLowerCase();
    final reasons = <String>[];
    var score = 0;

    if (host.isEmpty) {
      return ScamResult(trimmed, host, ScamLevel.suspicious, ['The link address looks broken.'], 2);
    }
    if (RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host) || host.startsWith('[')) {
      score += 3;
      reasons.add('Uses a raw IP address instead of a website name.');
    }
    if (host.startsWith('xn--') || host.contains('.xn--')) {
      score += 3;
      reasons.add('Uses look-alike characters to imitate another website.');
    }
    if (rawAuthority.contains('@')) {
      score += 3;
      reasons.add('Hides the real destination behind an "@" in the address.');
    }
    final labels = host.split('.');
    final tld = labels.last;
    final registrable = _registrable(labels);
    if (_shorteners.contains(host) || _shorteners.contains(registrable)) {
      score += 1;
      reasons.add('Shortened link — the real destination is hidden.');
    }
    if (_riskyTlds.contains(tld)) {
      score += 2;
      reasons.add('Uses a domain ending (.$tld) that is common in scams.');
    }
    final normalized = host
        .replaceAll('0', 'o')
        .replaceAll('1', 'l')
        .replaceAll('3', 'e')
        .replaceAll('5', 's')
        .replaceAll('4', 'a')
        .replaceAll('rn', 'm');
    for (final e in _brands.entries) {
      if (!e.value.contains(registrable) &&
          (_mentions(host, e.key) || _mentions(normalized, e.key))) {
        score += 3;
        reasons.add('Pretends to be ${e.key[0].toUpperCase()}${e.key.substring(1)} but is not its real website.');
        break;
      }
    }
    final bait = _baitWords.where(host.contains).toList();
    if (bait.isNotEmpty) {
      score += bait.length > 2 ? 2 : bait.length;
      reasons.add('Uses bait words like "${bait.first}" in the address.');
    }
    if ('-'.allMatches(host).length >= 3) {
      score += 1;
      reasons.add('Unusually many hyphens in the website name.');
    }
    if (labels.length >= 5) {
      score += 1;
      reasons.add('Deeply nested sub-domains.');
    }
    if (trimmed.toLowerCase().startsWith('http://')) {
      score += 1;
      reasons.add('Not encrypted (http instead of https).');
    }
    if (_riskyExtensions.any(path.endsWith)) {
      score += 3;
      reasons.add('Downloads an app or program file directly.');
    }
    if (trimmed.length > 120) {
      score += 1;
      reasons.add('Very long, hard-to-read address.');
    }
    final level = score >= 3
        ? ScamLevel.dangerous
        : score >= 2
            ? ScamLevel.suspicious
            : ScamLevel.safe;
    if (level == ScamLevel.safe && reasons.isEmpty) {
      reasons.add('No common scam signs found. Still only open links you expected.');
    }
    return ScamResult(trimmed, host, level, reasons, score);
  }

  static bool _mentions(String host, String brand) {
    if (brand.length >= 6) return host.contains(brand);
    return host.split(RegExp(r'[.\-]')).contains(brand);
  }

  static String _registrable(List<String> labels) {
    if (labels.length <= 2) return labels.join('.');
    final tld = labels[labels.length - 1];
    final sld = labels[labels.length - 2];
    const second = {'co', 'com', 'org', 'net', 'gov', 'edu', 'ac', 'gob'};
    final take = tld.length == 2 && second.contains(sld) ? 3 : 2;
    return labels.sublist(labels.length - take).join('.');
  }
}
