import 'format.dart';

/// Pembaca JSON yang tahan nilai kosong. Dipakai tipe pembungkus (extension type) di fitur-fitur baru.
typedef Json = Map<String, dynamic>;

int asInt(Object? v) => v is num ? v.round() : (num.tryParse('${v ?? ''}')?.round() ?? 0);
double asNum(Object? v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);
String asStr(Object? v) => v == null ? '' : '$v'.trim();
bool asBool(Object? v) => v == true;

/// Tanggal saja; cap waktu UTC diubah dulu ke jam setempat.
DateTime? asDay(Object? v) {
  final s = asStr(v);
  return s.length > 10 ? parseYmd(DateTime.tryParse(s)?.toLocal()) : parseYmd(s);
}

DateTime? asTime(Object? v) => DateTime.tryParse(asStr(v))?.toLocal();

/// Peta yang sama dikembalikan apa adanya, supaya bisa dipakai sebagai kunci baris isian.
Json asMap(Object? v) => v is Json ? v : (v is Map ? v.cast<String, dynamic>() : const {});
List<Json> asMaps(Object? v) => [
  if (v is List)
    for (final r in v) asMap(r),
];

// ---------------------------------------------------------------------------
// Tanggal dan angka pendek

DateTime today() => parseYmd(DateTime.now())!;

/// Selisih hari `to - from`.
int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// "24 Nov", dengan tahun bila bukan tahun ini. Kosong bila tanpa tanggal.
String dayText(DateTime? d) => d == null
    ? ''
    : d.year == DateTime.now().year
    ? formatDayMonth(d)
    : formatDate(d);

/// "24 Nov, 14.05"
String dayTimeText(DateTime? d) =>
    d == null ? '' : '${dayText(d)}, ${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';

/// 12 atau 12,5: desimal hanya bila perlu.
String decimal(num v, {int digits = 2}) {
  if (v % 1 == 0) return formatNumber(v);
  final s = v.toStringAsFixed(digits).replaceAll(RegExp(r'0+$'), '');
  final p = s.split('.');
  return '${formatNumber(int.parse(p.first))},${p.last}';
}

String joinText(Iterable<String?> parts) => parts.where((p) => p != null && p.isNotEmpty).join(', ');

/// Nominal minus ditulis "-Rp 10.000".
String money(num v) => v < 0 ? '-${formatIDR(-v)}' : formatIDR(v);
