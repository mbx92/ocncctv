import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(calendarMonthProvider);
    final events = ref.watch(calendarEventsProvider);
    final projects = ref.watch(projectListProvider);
    final agenda = buildAgenda(events.value ?? const [], projects.value ?? const [], filter: _filter);
    final loading = events.isLoading && !events.hasValue;
    final error = events.hasError && !events.hasValue ? events.error : null;
    final today = dayOnly(DateTime.now());
    final todayCount = agenda[today]?.length ?? 0;

    final grid = _MonthGrid(month: month, selected: _selected, agenda: agenda, onSelect: _select);
    final side = _DayAgenda(
      day: _selected,
      items: agenda[_selected] ?? const [],
      onAdd: () => _edit(),
      onEdit: (e) => _edit(event: e),
      onDelete: _delete,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Kalender',
          subtitle: todayCount == 0 ? 'Tidak ada agenda hari ini' : '$todayCount agenda hari ini',
          actions: [
            FilledButton.icon(
              key: const Key('calendar-add'),
              onPressed: () => _edit(),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Tambah jadwal'),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
          child: Row(
            children: [
              IconButton.outlined(
                key: const Key('calendar-prev'),
                onPressed: () => ref.read(calendarMonthProvider.notifier).shift(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 170,
                child: Text(
                  '${monthNamesLong[month.month - 1]} ${month.year}',
                  key: const Key('calendar-month'),
                  textAlign: TextAlign.center,
                  style: AppFonts.sans(size: 18, weight: FontWeight.w600, color: context.tokens.text),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                key: const Key('calendar-next'),
                onPressed: () => ref.read(calendarMonthProvider.notifier).shift(1),
                icon: const Icon(Icons.chevron_right),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                key: const Key('calendar-today'),
                onPressed: () => _select(DateTime.now()),
                child: const Text('Hari ini'),
              ),
              if (loading) ...[
                const SizedBox(width: 16),
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              ],
              const SizedBox(width: 16),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: SegmentedTabs<AgendaFilter>(
                      values: AgendaFilter.values,
                      value: _filter,
                      label: (f) => f.label,
                      keyPrefix: 'calendar-filter',
                      onChanged: (f) => setState(() => _filter = f),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(errorText(error), style: AppFonts.sans(size: 13, color: Palette.red700)),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              if (c.maxWidth >= 1000) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: grid),
                      const SizedBox(width: 16),
                      SizedBox(width: 340, child: side),
                    ],
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                children: [
                  SizedBox(height: 520, child: grid),
                  const SizedBox(height: 16),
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

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.month, required this.selected, required this.agenda, required this.onSelect});

  final DateTime month;
  final DateTime selected;
  final Map<DateTime, List<AgendaItem>> agenda;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final first = DateTime(month.year, month.month, 1);
    final start = first.subtract(Duration(days: first.weekday - 1));
    final days = DateTime(month.year, month.month + 1, 0).day;
    final rows = ((first.weekday - 1 + days) / 7).ceil();
    final today = dayOnly(DateTime.now());

    return Panel(
      padding: EdgeInsets.zero,
      fill: true,
      child: Column(
        children: [
          Container(
            color: t.surfaceMuted,
            height: 36,
            child: Row(
              children: [
                for (final (i, d) in ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'].indexed)
                  Expanded(
                    child: Center(
                      child: Text(
                        t.label(d),
                        style: AppFonts.sans(
                          size: 12,
                          weight: FontWeight.w600,
                          color: i >= 5 ? Palette.red600 : t.textMuted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(),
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
    final weekend = day.weekday >= 6;
    return Material(
      color: isSelected ? t.primarySoft : (inMonth ? t.surface : t.surfaceMuted),
      child: InkWell(
        key: Key('calendar-day-${toYmd(day)}'),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              right: BorderSide(color: t.border, width: 0.5),
              bottom: BorderSide(color: t.border, width: 0.5),
            ),
          ),
          padding: const EdgeInsets.all(6),
          child: LayoutBuilder(
            builder: (context, c) {
              // Sisa tinggi untuk chip agenda (tiap chip ±20 px).
              final fit = ((c.maxHeight - 30) / 20).floor().clamp(0, 4);
              final shown = items.take(items.length > fit ? (fit - 1).clamp(0, 4) : fit).toList();
              final more = items.length - shown.length;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: isToday ? BoxDecoration(color: t.primary, shape: BoxShape.circle) : null,
                    child: Text(
                      '${day.day}',
                      style: AppFonts.sans(
                        size: 13,
                        weight: isToday || isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isToday
                            ? Palette.white
                            : !inMonth
                            ? t.textMuted.withValues(alpha: 0.6)
                            : weekend
                            ? Palette.red600
                            : t.text,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  for (final item in shown)
                    Container(
                      margin: const EdgeInsets.only(top: 2),
                      height: 18,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        color: item.tone.bg,
                        borderRadius: BorderRadius.circular(3),
                        border: item.isEvent ? null : Border(left: BorderSide(color: item.tone.fg, width: 2)),
                      ),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.sans(size: 11, weight: FontWeight.w500, color: item.tone.fg),
                      ),
                    ),
                  if (more > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 2, left: 2),
                      child: Text('+$more lagi', style: AppFonts.sans(size: 11, color: t.textMuted)),
                    ),
                ],
              );
            },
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
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatLongDate(day),
                        key: const Key('calendar-selected'),
                        style: AppFonts.sans(size: 15, weight: FontWeight.w600, color: t.text),
                      ),
                      Text(
                        items.isEmpty ? 'Tidak ada agenda' : '${items.length} agenda',
                        style: AppFonts.sans(size: 12, color: t.textMuted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Tambah jadwal di tanggal ini',
                  onPressed: onAdd,
                  icon: Icon(Icons.add_circle_outline, color: t.primary),
                ),
              ],
            ),
          ),
          const Divider(),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(Icons.event_available_outlined, size: 36, color: t.textMuted),
                  const SizedBox(height: 8),
                  Text('Hari kosong.', style: AppFonts.sans(size: 13, color: t.textMuted)),
                ],
              ),
            )
          else
            for (final (i, item) in items.indexed) ...[
              if (i > 0) const Divider(),
              _AgendaTile(item: item, onEdit: onEdit, onDelete: onDelete),
            ],
        ],
      ),
    );
  }
}

class _AgendaTile extends StatelessWidget {
  const _AgendaTile({required this.item, required this.onEdit, required this.onDelete});

  final AgendaItem item;
  final ValueChanged<CalendarEvent> onEdit;
  final ValueChanged<CalendarEvent> onDelete;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = item.event;
    return InkWell(
      onTap: e != null ? () => onEdit(e) : () => context.go('/projects/${item.project!.id}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 4,
              height: 40,
              decoration: BoxDecoration(color: item.tone.fg, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      StatusBadge(item.badge, tone: item.tone),
                      if (!item.isEvent) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Proyek · ${item.project!.status.label}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.sans(size: 11, color: t.textMuted),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.title,
                    style: AppFonts.sans(size: 14, weight: FontWeight.w600, color: t.text),
                  ),
                  if (item.customerName != null)
                    Text(item.customerName!, style: AppFonts.sans(size: 12, color: t.textMuted)),
                  if (e?.notes != null) ...[
                    const SizedBox(height: 4),
                    Text(e!.notes!, style: AppFonts.sans(size: 12, color: t.text)),
                  ],
                ],
              ),
            ),
            if (e != null)
              PopupMenuButton<String>(
                tooltip: 'Aksi',
                onSelected: (v) => v == 'edit' ? onEdit(e) : onDelete(e),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Ubah')),
                  PopupMenuItem(value: 'delete', child: Text('Hapus')),
                ],
              )
            else
              Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(Icons.chevron_right, size: 20, color: t.textMuted),
              ),
          ],
        ),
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

  void _save() {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = 'Judul wajib diisi.');
      return;
    }
    Navigator.pop(
      context,
      EventInput(date: _date, kind: _kind, title: _title.text, customerName: _customer.text, notes: _notes.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AlertDialog(
      title: Text(widget.event == null ? 'Tambah jadwal' : 'Ubah jadwal'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SmallLabel('Jenis'),
              const SizedBox(height: 6),
              SegmentedTabs<EventKind>(
                values: EventKind.values,
                value: _kind,
                label: (k) => k.label,
                keyPrefix: 'event-kind',
                onChanged: (k) => setState(() => _kind = k),
              ),
              const SizedBox(height: 14),
              const SmallLabel('Tanggal'),
              const SizedBox(height: 6),
              OutlinedButton(
                key: const Key('event-date'),
                onPressed: _pickDate,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(formatLongDate(_date), style: AppFonts.sans(size: 14, color: t.text)),
                    ),
                    Icon(Icons.calendar_today_outlined, size: 16, color: t.textMuted),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const SmallLabel('Judul'),
              const SizedBox(height: 6),
              TextField(
                key: const Key('event-title'),
                controller: _title,
                autofocus: widget.event == null,
                decoration: const InputDecoration(hintText: 'mis. Survei pemasangan CCTV'),
              ),
              const SizedBox(height: 14),
              const SmallLabel('Pelanggan'),
              const SizedBox(height: 6),
              TextField(
                key: const Key('event-customer'),
                controller: _customer,
                decoration: const InputDecoration(hintText: 'Opsional'),
              ),
              const SizedBox(height: 14),
              const SmallLabel('Catatan'),
              const SizedBox(height: 6),
              TextField(
                key: const Key('event-notes'),
                controller: _notes,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(hintText: 'Alamat, kontak, jam…'),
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
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(key: const Key('event-save'), onPressed: _save, child: const Text('Simpan')),
      ],
    );
  }
}
