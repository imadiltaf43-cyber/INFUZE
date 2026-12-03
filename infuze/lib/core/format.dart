/// Small display formatters (no intl dependency).
abstract final class Fmt {
  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  static const _short = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// "March 2024"
  static String monthYear(DateTime d) => '${_months[d.month - 1]} ${d.year}';

  /// "Oct 24"
  static String dayMonth(DateTime d) => '${_short[d.month - 1]} ${d.day}';

  /// 200000 → "200,000"
  static String grouped(num n) {
    final s = n.round().abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return (n < 0 ? '-' : '') + b.toString();
  }

  /// 200000 → "Rs. 200,000"
  static String pkr(num n) => 'Rs. ${grouped(n)}';

  /// 350000 → "350K", 1250000 → "1.3M", 950 → "950"
  static String compact(num n) {
    final a = n.abs();
    String trim(double v) => v >= 100
        ? v.round().toString()
        : v.toStringAsFixed(1).replaceAll('.0', '');
    if (a >= 1e6) return '${trim(n / 1e6)}M';
    if (a >= 1e3) return '${trim(n / 1e3)}K';
    return n.round().toString();
  }

  /// "Rs. 350K"
  static String pkrCompact(num n) => 'Rs. ${compact(n)}';

  /// "Good morning" / "Good afternoon" / "Good evening"
  static String greeting([DateTime? now]) {
    final h = (now ?? DateTime.now()).hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }
}
