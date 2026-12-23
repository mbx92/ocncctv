/// Format angka & tanggal gaya Indonesia, tanpa perlu inisialisasi locale intl.
library;

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

/// 26420000 → "26.420.000"
String formatNumber(num? value) {
  final n = (value ?? 0).round();
  final neg = n < 0;
  final digits = n.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  return neg ? '-$buf' : buf.toString();
}

/// 26420000 → "Rp 26.420.000"
String formatIDR(num? value) {
  final n = (value ?? 0).round();
  return n < 0 ? '-Rp ${formatNumber(-n)}' : 'Rp ${formatNumber(n)}';
}

/// 8940000 → "Rp 8,9 jt", 1250000000 → "Rp 1,3 M", 50000 → "Rp 50 rb".
String formatCompactIDR(num? value) {
  final n = (value ?? 0).round();
  final a = n.abs();
  final sign = n < 0 ? '-' : '';
  String one(double v) {
    final s = v.toStringAsFixed(1);
    return (s.endsWith('.0') ? s.substring(0, s.length - 2) : s).replaceAll('.', ',');
  }

  if (a >= 1000000000) return '${sign}Rp ${one(a / 1000000000)} M';
  if (a >= 1000000) return '${sign}Rp ${one(a / 1000000)} jt';
  if (a >= 1000) return '${sign}Rp ${one(a / 1000)} rb';
  return '${sign}Rp $a';
}

/// 25.94 → "25,9%"
String formatPercent(num? value, {int digits = 1}) => '${(value ?? 0).toStringAsFixed(digits).replaceAll('.', ',')}%';

/// "2026-11-24" / DateTime → DateTime (tanggal lokal, tanpa jam).
DateTime? parseYmd(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return DateTime(value.year, value.month, value.day);
  final s = value.toString();
  if (s.length < 10) return null;
  final d = DateTime.tryParse(s.substring(0, 10));
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// → "2026-11-24" (format query API).
String toYmd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// → "24 Nov"
String formatDayMonth(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// → "24 Nov 2026"
String formatDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// Rentang ringkas: "1 sampai 28 Nov 2026", "28 Okt sampai 3 Nov 2026".
String formatRange(DateTime from, DateTime to) {
  if (from.year != to.year) return '${formatDate(from)} sampai ${formatDate(to)}';
  if (from.month != to.month) return '${formatDayMonth(from)} sampai ${formatDate(to)}';
  if (from.day == to.day) return formatDate(to);
  return '${from.day} sampai ${formatDate(to)}';
}

const _ones = [
  '',
  'satu',
  'dua',
  'tiga',
  'empat',
  'lima',
  'enam',
  'tujuh',
  'delapan',
  'sembilan',
  'sepuluh',
  'sebelas',
];

String _below1000(int n) {
  if (n < 12) return _ones[n];
  if (n < 20) return '${_ones[n - 10]} belas';
  if (n < 100) {
    final rest = n % 10;
    return '${_ones[n ~/ 10]} puluh${rest > 0 ? ' ${_ones[rest]}' : ''}';
  }
  final h = n ~/ 100;
  final rest = n % 100;
  final head = h == 1 ? 'seratus' : '${_ones[h]} ratus';
  return rest > 0 ? '$head ${_below1000(rest)}' : head;
}

/// Terbilang rupiah: 16426200 → "enam belas juta empat ratus dua puluh enam ribu dua ratus rupiah".
String terbilang(int value) {
  var n = value.abs();
  if (n == 0) return 'nol rupiah';
  const scales = [(1000000000000, 'triliun'), (1000000000, 'miliar'), (1000000, 'juta'), (1000, 'ribu')];
  final parts = <String>[];
  for (final (size, name) in scales) {
    final chunk = n ~/ size;
    if (chunk > 0) {
      parts.add(size == 1000 && chunk == 1 ? 'seribu' : '${_below1000(chunk)} $name');
      n %= size;
    }
  }
  if (n > 0) parts.add(_below1000(n));
  return '${value < 0 ? 'minus ' : ''}${parts.join(' ')} rupiah';
}

/// → "24 Nov 2026 06.00" (jam lokal).
String formatDateTime(DateTime d) {
  final l = d.toLocal();
  return '${formatDate(l)} ${l.hour.toString().padLeft(2, '0')}.${l.minute.toString().padLeft(2, '0')}';
}

const monthNamesLong = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

const weekdayNames = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

/// → "Selasa, 24 November"
String formatDayLong(DateTime d) => '${weekdayNames[d.weekday - 1]}, ${d.day} ${monthNamesLong[d.month - 1]}';

/// → "November 2026"
String formatMonth(DateTime d) => '${monthNamesLong[d.month - 1]} ${d.year}';

/// → "Selasa, 24 November 2026"
String formatLongDate(DateTime d) =>
    '${weekdayNames[d.weekday - 1]}, ${d.day} ${monthNamesLong[d.month - 1]} ${d.year}';

/// "hari ini", "kemarin", "5 hari lalu", "2 hari lagi".
String relativeDay(DateTime d, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final diff = DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  return switch (diff) {
    0 => 'hari ini',
    1 => 'kemarin',
    -1 => 'besok',
    > 0 => '$diff hari lalu',
    _ => '${-diff} hari lagi',
  };
}

/// Catatan lama memakai "·", "→", dan garis panjang; di layar ditulis dengan koma.
String plainText(String? s) => (s ?? '').replaceAll(RegExp(' [·→–—] '), ', ');
