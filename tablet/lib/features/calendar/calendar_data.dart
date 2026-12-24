import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/providers.dart';
import '../../widgets/common.dart' show Tone;
import '../projects/project_data.dart';

int _int(Object? v) => (v is num) ? v.round() : (num.tryParse('${v ?? ''}')?.round() ?? 0);
String? _str(Object? v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? null : s;
}

/// Jenis jadwal — `server/utils/calendarEvent.js`.
enum EventKind {
  survey('Cek lokasi', Tone.amber),
  meeting('Meeting', Tone.violet),
  followup('Follow-up', Tone.accent),
  other('Lainnya', Tone.gray);

  const EventKind(this.label, this.tone);

  final String label;
  final Tone tone;

  static EventKind parse(Object? raw) =>
      EventKind.values.firstWhere((k) => k.name == '$raw', orElse: () => EventKind.survey);
}

/// Satu jadwal (`GET /api/calendar-events`).
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.date,
    required this.kind,
    required this.title,
    this.time,
    this.customerName,
    this.notes,
    this.customOrderId,
    this.productId,
  });

  factory CalendarEvent.fromJson(Map<String, dynamic> j) => CalendarEvent(
    id: _int(j['id']),
    date: parseYmd(j['date']) ?? DateTime.now(),
    kind: EventKind.parse(j['kind']),
    title: '${j['title'] ?? ''}',
    time: _str(j['time']),
    customerName: _str(j['customerName']),
    notes: _str(j['notes']),
    customOrderId: j['customOrderId'] == null ? null : _int(j['customOrderId']),
    productId: j['productId'] == null ? null : _int(j['productId']),
  );

  final int id;
  final DateTime date;
  final EventKind kind;
  final String title;

  /// "HH:mm", kosong bila sepanjang hari.
  final String? time;
  final String? customerName;
  final String? notes;
  final int? customOrderId;
  final int? productId;
}

class EventInput {
  const EventInput({
    required this.date,
    required this.kind,
    required this.title,
    this.time,
    this.customerName = '',
    this.notes = '',
  });

  final DateTime date;
  final EventKind kind;
  final String title;

  /// "HH:mm", null bila sepanjang hari.
  final String? time;
  final String customerName;
  final String notes;

  Map<String, Object?> toJson() => {
    'date': toYmd(date),
    'time': time,
    'kind': kind.name,
    'title': title.trim(),
    'customerName': customerName.trim(),
    'notes': notes.trim(),
  };
}

/// Item agenda: jadwal (kunjungan/meeting) atau tanggal proyek (rencana/mulai/selesai).
class AgendaItem {
  const AgendaItem.event(CalendarEvent this.event) : project = null, projectLabel = null;
  const AgendaItem.project(ProjectSummary this.project, String this.projectLabel) : event = null;

  final CalendarEvent? event;
  final ProjectSummary? project;

  /// Rencana, Mulai, atau Selesai.
  final String? projectLabel;

  bool get isEvent => event != null;
  String get title => event?.title ?? project!.name;

  /// "14.00 Cek lokasi"
  String get timedTitle => event?.time == null ? title : '${event!.time!.replaceAll(':', '.')} $title';
  String? get customerName => event?.customerName ?? project?.customerName;
  Tone get tone => event?.kind.tone ?? (projectLabel == 'Selesai' ? Tone.green : Tone.sky);
  String get badge => event?.kind.label ?? projectLabel!;
}

/// Tanggal proyek yang ditampilkan di kalender (sama dengan `projectEvent()` di web).
({DateTime date, String label})? projectDate(ProjectSummary p) {
  if (p.status == ProjectStatus.done || p.status == ProjectStatus.pending) {
    if (p.completedAt != null) return (date: p.completedAt!, label: 'Selesai');
    if (p.startedAt != null) return (date: p.startedAt!, label: 'Mulai');
    if (p.plannedStartDate != null) return (date: p.plannedStartDate!, label: 'Rencana');
    return null;
  }
  if (p.plannedStartDate != null) return (date: p.plannedStartDate!, label: p.startedAt != null ? 'Mulai' : 'Rencana');
  if (p.startedAt != null) return (date: p.startedAt!, label: 'Mulai');
  return null;
}

enum AgendaFilter {
  all('Semua'),
  events('Jadwal'),
  projects('Proyek');

  const AgendaFilter(this.label);

  final String label;
}

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Kelompokkan jadwal + proyek per tanggal (urut jam, lalu jadwal, lalu proyek).
Map<DateTime, List<AgendaItem>> buildAgenda(
  List<CalendarEvent> events,
  List<ProjectSummary> projects, {
  AgendaFilter filter = AgendaFilter.all,
}) {
  final map = <DateTime, List<AgendaItem>>{};
  void add(DateTime d, AgendaItem item) => (map[dayOnly(d)] ??= []).add(item);
  if (filter != AgendaFilter.projects) {
    for (final e in events) {
      add(e.date, AgendaItem.event(e));
    }
  }
  if (filter != AgendaFilter.events) {
    for (final p in projects) {
      final pd = projectDate(p);
      if (pd != null) add(pd.date, AgendaItem.project(p, pd.label));
    }
  }
  for (final list in map.values) {
    list.sort((a, b) {
      final time = (a.event?.time ?? '99').compareTo(b.event?.time ?? '99');
      if (time != 0) return time;
      if (a.isEvent != b.isEvent) return a.isEvent ? -1 : 1;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
  }
  return map;
}

/// Proyek yang belum punya tanggal rencana maupun mulai.
List<ProjectSummary> unscheduledProjects(List<ProjectSummary> projects) => [
  for (final p in projects)
    if (p.status != ProjectStatus.done && projectDate(p) == null) p,
];

class CalendarRepository {
  CalendarRepository(this.api);

  final ApiClient api;

  Future<List<CalendarEvent>> events(DateTimeRange range) async {
    final j = await api.get<List<dynamic>>(
      '/api/calendar-events',
      query: {'dateFrom': toYmd(range.start), 'dateTo': toYmd(range.end)},
    );
    return [for (final r in j.whereType<Map<String, dynamic>>()) CalendarEvent.fromJson(r)];
  }

  Future<void> create(EventInput input) => api.post<Object?>('/api/calendar-events', body: input.toJson());

  Future<void> update(int id, EventInput input) => api.put<Object?>('/api/calendar-events/$id', body: input.toJson());

  Future<void> delete(int id) => api.delete<Object?>('/api/calendar-events/$id');
}

final calendarRepositoryProvider = Provider<CalendarRepository>(
  (ref) => CalendarRepository(ref.watch(apiClientProvider)),
);

/// Bulan yang tampil (tanggal 1).
class CalendarMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  void shift(int months) => state = DateTime(state.year, state.month + months);
  void set(DateTime month) => state = DateTime(month.year, month.month);
}

final calendarMonthProvider = NotifierProvider<CalendarMonthNotifier, DateTime>(CalendarMonthNotifier.new);

/// Jadwal satu bulan, plus seminggu sebelum/sesudah untuk sel di luar bulan.
final calendarEventsProvider = FutureProvider.autoDispose<List<CalendarEvent>>((ref) {
  final m = ref.watch(calendarMonthProvider);
  return ref
      .watch(calendarRepositoryProvider)
      .events(DateTimeRange(start: DateTime(m.year, m.month, 1 - 7), end: DateTime(m.year, m.month + 1, 7)));
});
