/// Small pure helpers for the Forgot Password screen (kept separate so they can be unit tested).
library;

const _knownDomains = [
  'gmail.com',
  'yahoo.com',
  'hotmail.com',
  'outlook.com',
  'icloud.com',
  'live.com',
];

/// "Did you mean …?" for a mistyped email, e.g. ayesha@gmial.com → ayesha@gmail.com,
/// ayesha@brand → ayesha@brand.com. Returns null when nothing looks wrong.
String? suggestEmail(String input) {
  final email = input.trim().toLowerCase();
  final at = email.lastIndexOf('@');
  if (at <= 0 || at == email.length - 1 || email.contains(' ')) return null;
  final user = email.substring(0, at);
  final domain = email.substring(at + 1);
  if (_knownDomains.contains(domain)) return null;

  String? best;
  var bestDistance = 3;
  for (final known in _knownDomains) {
    final d = _distance(domain, known);
    if (d < bestDistance) {
      best = known;
      bestDistance = d;
    }
  }
  if (best != null) return '$user@$best';
  if (!domain.contains('.')) {
    // "gmail" → gmail.com; any other bare domain gets ".com".
    final named = _knownDomains.where((k) => k.split('.').first == domain);
    return '$user@${named.isNotEmpty ? named.first : '$domain.com'}';
  }
  return null;
}

/// Levenshtein edit distance.
int _distance(String a, String b) {
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost]
          .reduce((x, y) => x < y ? x : y);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// 0–4: one point each for 12+ characters, upper + lower case, a digit and a symbol.
/// Passwords shorter than [minLength] score at most 1.
int passwordStrength(String p, {int minLength = 12}) {
  if (p.isEmpty) return 0;
  var score = 0;
  if (p.length >= minLength) score++;
  if (RegExp('[a-z]').hasMatch(p) && RegExp('[A-Z]').hasMatch(p)) score++;
  if (RegExp(r'\d').hasMatch(p)) score++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) score++;
  return p.length < minLength ? (score > 1 ? 1 : score) : score;
}

const passwordStrengthLabels = [
  'Too weak',
  'Weak password',
  'Fair password',
  'Good password',
  'Strong password',
];
