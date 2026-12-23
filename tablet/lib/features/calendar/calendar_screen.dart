import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../projects/project_data.dart';
import '../rab/rab_detail_data.dart' show errorText;
import 'calendar_data.dart';

/// U3–U4 · Kalender: grid bulan + agenda hari terpilih (jadwal & tanggal proyek).
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  DateTime _selected = dayOnly(DateTime.now());
  AgendaFilter _filter = AgendaFilter.all;

  void _select(DateTime d) {
    setState(() => _selected = dayOnly(d));
    final month = ref.read(calendarMonthProvider);
    if (d.month != month.month || d.year != month.year) ref.read(calendarMonthProvider.notifier).set(d);
  }

  Future<void> _edit({CalendarEvent? event}) async {
    final input = await showEventDialog(context, date: event?.date ?? _selected, event: event);
    if (input == null || !mounted) return;
    try {
      final repo = ref.read(calendarRepositoryProvider);
      if (event == null) {
        await repo.create(input);
      } else {
        await repo.update(event.id, input);
      }
      ref.invalidate(calendarEventsProvider);
      _select(input.date);
      if (mounted) showMessage(context, event == null ? 'Jadwal ditambahkan' : 'Jadwal disimpan');
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  Future<void> _delete(CalendarEvent e) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus jadwal',
      message: 'Hapus "${e.title}" pada ${formatDate(e.date)}?',
      confirmText: 'Hapus',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(calendarRepositoryProvider).delete(e.id);
      ref.invalidate(calendarEventsProvider);
    } catch (err) {
      if (mounted) showMessage(context, errorText(err), error: true);
    }
  }

  Future<void> _schedule(ProjectSummary p) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selected,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 2, 12, 31),
      helpText: 'Rencana mulai ${p.name}',
    );
    if (picked == null || !mounted) return;
    try {
      await ref.read(projectRepositoryProvider).schedule(p.id, picked);
      ref.invalidate(projectListProvider);
      _select(picked);
      if (mounted) showMessage(context, 'Proyek dijadwalkan');
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(calendarMonthProvider);
    final events = ref.watch(calendarEventsProvider);
    final projects = ref.watch(projectListProvider);
    final agenda = buildAgenda(events.value ?? const [], projects.value ?? const [], filter: _filter);
    final error = events.hasError && !events.hasValue ? events.error : null;
    final todayCount = agenda[dayOnly(DateTime.now())]?.length ?? 0;
    final monthCount = agenda.entries
        .where((e) => e.key.year == month.year && e.key.month == month.month)
        .fold<int>(0, (s, e) => s + e.value.length);
    final waiting = unscheduledProjects(projects.value ?? const []);

    final grid = _MonthGrid(
      month: month,
      selected: _selected,
      agenda: agenda,
      onSelect: _select,
      loading: events.isLoading && !events.hasValue,
      count: monthCount,
    );
    final side = Column(
      children: [
        _DayAgenda(
          day: _selected,
          items: agenda[_selected] ?? const [],
          onAdd: () => _edit(),
          onEdit: (e) => _edit(event: e),
          onDelete: _delete,
        ),
        if (waiting.isNotEmpty) ...[
          const SizedBox(height: 20),
          Panel(
            title: 'Belum dijadwalkan',
            trailing: Text('${waiting.length} proyek', style: AppFonts.sans(color: context.tokens.textMuted)),
            child: Column(
              children: [
                for (final (i, p) in waiting.indexed)
                  ListLine(
                    title: p.name,
                    subtitle: p.customerName,
                    trailing: OutlinedButton(
                      key: Key('calendar-schedule-${p.id}'),
                      onPressed: () => _schedule(p),
                      child: const Text('Jadwalkan'),
                    ),
                    last: i == waiting.length - 1,
                  ),
              ],
            ),
          ),
        ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Kalender',
          subtitle: todayCount == 0 ? 'Tidak ada agenda hari ini' : '$todayCount agenda hari ini',
          actions: [
            SegmentedTabs<AgendaFilter>(
              values: AgendaFilter.values,
              value: _filter,
              label: (f) => f.label,
              keyPrefix: 'calendar-filter',
              onChanged: (f) => setState(() => _filter = f),
            ),
            OutlinedButton(
              key: const Key('calendar-today'),
              onPressed: () => _select(DateTime.now()),
              child: const Text('Hari ini'),
            ),
            FilledButton.icon(
              key: const Key('calendar-add'),
              onPressed: () => _edit(),
              icon: const Icon(HeroiconsOutline.plus),
              label: const Text('Tambah jadwal'),
            ),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 12),
            child: NoteBox(errorText(error), tone: Tone.red),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              if (c.maxWidth >= 1000) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(32, 0, 0, 24),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: grid),
                            const SizedBox(height: 14),
                            const _Legend(),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 412,
                        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 32, 0), child: side),
                      ),
                    ],
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                children: [
                  SizedBox(height: 600, child: grid),
                  const SizedBox(height: 14),
                  const _Legend(),
                  const SizedBox(height: 20),
                  side,
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 20,
    children: [
      for (final (label, tone) in const [
        ('Cek lokasi', Tone.amber),
        ('Proyek', Tone.sky),
        ('Meeting', Tone.violet),
        ('Selesai', Tone.green),
      ])
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(radius: 4, backgroundColor: tone.fg),
            const SizedBox(width: 8),
            Text(label, style: AppFonts.sans(color: context.tokens.textMuted)),
          ],
        ),
    ],
  );
}

class _MonthGrid extends ConsumerWidget {
  const _MonthGrid({
    required this.month,
    required this.selected,
    required this.agenda,
    required this.onSelect,
    required this.loading,
    required this.count,
  });

  final DateTime month;
  final DateTime selected;
  final Map<DateTime, List<AgendaItem>> agenda;
  final ValueChanged<DateTime> onSelect;
  final bool loading;
  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final first = DateTime(month.year, month.month, 1);
    final start = first.subtract(Duration(days: first.weekday - 1));
    final days = DateTime(month.year, month.month + 1, 0).day;
    final rows = ((first.weekday - 1 + days) / 7).ceil();
    final today = dayOnly(DateTime.now());

    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      fill: true,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        formatMonth(month),
                        key: const Key('calendar-month'),
                        style: AppFonts.sans(size: 17, weight: FontWeight.w600, color: t.text),
                      ),
                    ),
                    const SizedBox(width: 8),
                    for (final (key, dir, icon, label) in const [
                      ('calendar-prev', -1, HeroiconsOutline.chevronLeft, 'Bulan sebelumnya'),
                      ('calendar-next', 1, HeroiconsOutline.chevronRight, 'Bulan berikutnya'),
                    ])
                      IconButton(
                        key: Key(key),
                        tooltip: label,
                        onPressed: () => ref.read(calendarMonthProvider.notifier).shift(dir),
                        icon: Icon(icon, size: 18),
                      ),
                  ],
                ),
              ),
              if (loading)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              else
                Text('$count agenda', style: AppFonts.sans(color: t.textMuted)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (final (i, d) in ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'].indexed)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: SmallLabel(d, color: i == 6 ? Palette.red600 : null),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Column(
              children: [
                for (var r = 0; r < rows; r++)
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var c = 0; c < 7; c++)
                          Expanded(
                            child: Builder(
                              builder: (context) {
                                final day = DateTime(start.year, start.month, start.day + r * 7 + c);
                                return _DayCell(
                                  day: day,
                                  inMonth: day.month == month.month,
                                  isToday: day == today,
                                  isSelected: day == selected,
                                  items: agenda[day] ?? const [],
                                  onTap: () => onSelect(day),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.isToday,
    required this.isSelected,
    required this.items,
    required this.onTap,
  });

  final DateTime day;
  final bool inMonth;
  final bool isToday;
  final bool isSelected;
  final List<AgendaItem> items;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.all(3),
      child: Material(
        color: isSelected ? t.night : (inMonth ? t.surfaceMuted : Colors.transparent),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('calendar-day-${toYmd(day)}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: LayoutBuilder(
              builder: (context, c) {
                final fit = ((c.maxHeight - 22) / 20).floor().clamp(0, 4);
                final shown = items.take(items.length > fit ? (fit - 1).clamp(0, 4) : fit).toList();
                final more = items.length - shown.length;
                Widget chip(String text, Tone tone) => Container(
                  margin: const EdgeInsets.only(top: 2),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(5)),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.sans(size: 12, weight: FontWeight.w500, color: tone.fg, height: 1.2),
                  ),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 20,
                      child: Text(
                        '${day.day}',
                        style: AppFonts.sans(
                          weight: FontWeight.w600,
                          color: isSelected
                              ? Palette.white
                              : !inMonth
                              ? t.textMuted
                              : isToday
                              ? t.primaryText
                              : day.weekday == 7
                              ? Palette.red600
                              : t.text,
                        ),
                      ),
                    ),
                    for (final item in shown) chip(item.title, item.tone),
                    if (more > 0 && fit > 0) chip('$more lagi', Tone.gray),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _DayAgenda extends StatelessWidget {
  const _DayAgenda({
    required this.day,
    required this.items,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  final DateTime day;
  final List<AgendaItem> items;
  final VoidCallback onAdd;
  final ValueChanged<CalendarEvent> onEdit;
  final ValueChanged<CalendarEvent> onDelete;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Panel(
      key: const Key('calendar-agenda'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  formatDayLong(day),
                  key: const Key('calendar-selected'),
                  style: AppFonts.sans(size: 17, weight: FontWeight.w600, color: t.text),
                ),
              ),
              Text(items.isEmpty ? '' : '${items.length} agenda', style: AppFonts.sans(color: t.textMuted)),
            ],
          ),
          const SizedBox(height: 4),
          if (items.isEmpty)
            Row(
              children: [
                Expanded(
                  child: Text('Tidak ada agenda.', style: AppFonts.sans(color: t.textMuted)),
                ),
                LinkAction('Tambah', onTap: onAdd),
              ],
            )
          else
            for (final (i, item) in items.indexed)
              _AgendaTile(item: item, onEdit: onEdit, onDelete: onDelete, last: i == items.length - 1),
        ],
      ),
    );
  }
}

class _AgendaTile extends StatelessWidget {
  const _AgendaTile({required this.item, required this.onEdit, required this.onDelete, required this.last});

  final AgendaItem item;
  final ValueChanged<CalendarEvent> onEdit;
  final ValueChanged<CalendarEvent> onDelete;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final e = item.event;
    return ListLine(
      title: item.timedTitle,
      subtitle: [?item.customerName, ?e?.notes].join(', '),
      last: last,
      onTap: e != null ? () => onEdit(e) : () => context.go('/projects/${item.project!.id}'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusBadge(item.isEvent ? item.badge : (item.badge == 'Selesai' ? 'Selesai' : 'Proyek'), tone: item.tone),
          if (e != null)
            PopupMenuButton<String>(
              tooltip: 'Aksi',
              icon: const Icon(HeroiconsOutline.ellipsisVertical, size: 18),
              onSelected: (v) => v == 'edit' ? onEdit(e) : onDelete(e),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Ubah')),
                PopupMenuItem(value: 'delete', child: Text('Hapus')),
              ],
            ),
        ],
      ),
    );
  }
}

/// Dialog tambah / ubah jadwal.
Future<EventInput?> showEventDialog(BuildContext context, {required DateTime date, CalendarEvent? event}) =>
    showDialog<EventInput>(
      context: context,
      builder: (_) => _EventDialog(date: date, event: event),
    );

class _EventDialog extends StatefulWidget {
  const _EventDialog({required this.date, this.event});

  final DateTime date;
  final CalendarEvent? event;

  @override
  State<_EventDialog> createState() => _EventDialogState();
}

class _EventDialogState extends State<_EventDialog> {
  late DateTime _date = widget.event?.date ?? widget.date;
  late EventKind _kind = widget.event?.kind ?? EventKind.survey;
  late final _title = TextEditingController(text: widget.event?.title ?? '');
  late final _customer = TextEditingController(text: widget.event?.customerName ?? '');
  late final _notes = TextEditingController(text: widget.event?.notes ?? '');
  late String? _time = widget.event?.time;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _customer.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 2, 12, 31),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final p = _time?.split(':').map(int.parse).toList();
    final picked = await showTimePicker(
      context: context,
      initialTime: p == null ? const TimeOfDay(hour: 9, minute: 0) : TimeOfDay(hour: p[0], minute: p[1]),
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (picked != null) {
      setState(() => _time = '${'${picked.hour}'.padLeft(2, '0')}:${'${picked.minute}'.padLeft(2, '0')}');
    }
  }

  void _save() {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = 'Judul wajib diisi.');
      return;
    }
    Navigator.pop(
      context,
      EventInput(
        date: _date,
        kind: _kind,
        title: _title.text,
        time: _time,
        customerName: _customer.text,
        notes: _notes.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.event == null ? 'Tambah jadwal' : 'Ubah jadwal'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Labeled(
                'Jenis',
                SegmentedTabs<EventKind>(
                  expand: true,
                  values: EventKind.values,
                  value: _kind,
                  label: (k) => k.label,
                  keyPrefix: 'event-kind',
                  onChanged: (k) => setState(() => _kind = k),
                ),
              ),
              const SizedBox(height: 16),
              Labeled(
                'Judul',
                TextField(
                  key: const Key('event-title'),
                  controller: _title,
                  autofocus: widget.event == null,
                  decoration: const InputDecoration(hintText: 'Survei pemasangan CCTV'),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Labeled(
                      'Tanggal',
                      PickerField(
                        key: const Key('event-date'),
                        text: formatDate(_date),
                        icon: HeroiconsOutline.calendar,
                        onTap: _pickDate,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: Labeled(
                      'Jam',
                      PickerField(
                        key: const Key('event-time'),
                        text: _time?.replaceAll(':', '.') ?? 'Tanpa jam',
                        muted: _time == null,
                        icon: HeroiconsOutline.clock,
                        onTap: _pickTime,
                        onClear: _time == null ? null : () => setState(() => _time = null),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Labeled(
                'Pelanggan',
                TextField(
                  key: const Key('event-customer'),
                  controller: _customer,
                  decoration: const InputDecoration(hintText: 'Boleh dikosongkan'),
                ),
              ),
              const SizedBox(height: 16),
              Labeled(
                'Catatan',
                TextField(
                  key: const Key('event-notes'),
                  controller: _notes,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(hintText: 'Alamat atau kontak'),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: AppFonts.sans(size: 13, color: Palette.red700)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(key: const Key('event-save'), onPressed: _save, child: const Text('Simpan')),
      ],
    );
  }
}
