import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/format.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import 'common.dart';

/// Satu jadwal hari ini atau besok (`schedule` di `/api/dashboard` dan `/api/me/home`).
class ScheduleItem {
  const ScheduleItem({
    required this.date,
    required this.kind,
    required this.title,
    this.time,
    this.customer,
    this.technicians = const [],
    this.to = '/calendar',
  });

  factory ScheduleItem.fromJson(Map<String, dynamic> j) => ScheduleItem(
    date: '${j['date'] ?? ''}',
    time: j['time'] as String?,
    kind: '${j['kind'] ?? 'Jadwal'}',
    title: '${j['title'] ?? ''}',
    customer: (j['customer'] as String?)?.replaceAll(' · ', ', '),
    technicians: [for (final t in (j['technicians'] as List? ?? const [])) '$t'],
    to: '${j['to'] ?? '/calendar'}',
  );

  final String date;
  final String? time;
  final String kind;
  final String title;
  final String? customer;
  final List<String> technicians;
  final String to;

  int? get minutes {
    final p = time?.split(':');
    if (p == null || p.length < 2) return null;
    final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
    return h == null || m == null ? null : h * 60 + m;
  }
}

/// Data jadwal hanya punya jam mulai; lebar kotak ini hanya untuk tampilan.
const blockMinutes = 90;
const noTechnician = 'Belum ada teknisi';

class BoardLane {
  BoardLane(this.name);

  final String name;
  final blocks = <({ScheduleItem item, int from, int to, int row})>[];
  int rows = 0;
}

/// Sama dengan `utils/scheduleBoard.js` di web.
class ScheduleBoard {
  ScheduleBoard(List<ScheduleItem> items) {
    final timed = items.where((i) => i.minutes != null).toList()..sort((a, b) => a.minutes!.compareTo(b.minutes!));
    untimed = items.where((i) => i.minutes == null).toList();
    var first = 8, last = 18;
    for (final i in timed) {
      first = math.min(first, i.minutes! ~/ 60);
      last = math.max(last, ((i.minutes! + blockMinutes) / 60).ceil());
    }
    start = first * 60;
    end = math.min(last, 24) * 60;
    final byName = <String, BoardLane>{};
    for (final item in timed) {
      for (final name in item.technicians.isEmpty ? const [noTechnician] : item.technicians) {
        final lane = byName.putIfAbsent(name, () => BoardLane(name));
        final from = item.minutes!;
        // Jadwal yang bertumpuk turun ke baris berikutnya di jalur yang sama.
        var row = 0;
        while (lane.blocks.any((b) => b.row == row && b.to > from)) {
          row++;
        }
        lane.blocks.add((item: item, from: from, to: math.min(from + blockMinutes, end), row: row));
        lane.rows = math.max(lane.rows, row + 1);
      }
    }
    lanes = byName.values.toList()
      ..sort((a, b) {
        if ((a.name == noTechnician) != (b.name == noTechnician)) return a.name == noTechnician ? 1 : -1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
  }

  late final int start;
  late final int end;
  late final List<BoardLane> lanes;
  late final List<ScheduleItem> untimed;
}

String _clock(int m) => '${'${m ~/ 60}'.padLeft(2, '0')}.${'${m % 60}'.padLeft(2, '0')}';

/// Panel gelap "Jadwal hari ini": satu jalur per teknisi di garis jam.
class SchedulePanel extends StatefulWidget {
  const SchedulePanel({super.key, required this.items, required this.today, this.clock = DateTime.now});

  final List<ScheduleItem> items;

  /// Hari ini menurut server (YYYY-MM-DD).
  final DateTime today;
  final DateTime Function() clock;

  @override
  State<SchedulePanel> createState() => _SchedulePanelState();
}

class _SchedulePanelState extends State<SchedulePanel> {
  bool _tomorrow = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Color _color(ScheduleItem i) => switch (i.kind) {
    'Cek lokasi' => Palette.amber400,
    'Meeting' => Palette.violet300,
    'Proyek sistem' || 'Follow-up' => Palette.green400,
    _ => Accent.c400,
  };

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final day = toYmd(widget.today.add(Duration(days: _tomorrow ? 1 : 0)));
    final items = widget.items.where((i) => i.date == day).toList();
    final board = ScheduleBoard(items);
    final now = widget.clock();
    final minutes = now.hour * 60 + now.minute;
    final showNow = !_tomorrow && toYmd(now) == day && minutes >= board.start && minutes <= board.end;
    final dayName = _tomorrow ? 'besok' : 'hari ini';

    return NightPanel(
      title: 'Jadwal $dayName',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(items.isEmpty ? '' : '${items.length} jadwal', style: AppFonts.sans(color: NightPanel.muted)),
          const SizedBox(width: 8),
          LinkAction(
            _tomorrow ? 'Lihat hari ini' : 'Lihat besok',
            key: const Key('schedule-day'),
            night: true,
            onTap: () => setState(() => _tomorrow = !_tomorrow),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (items.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: t.nightSoft, borderRadius: BorderRadius.circular(12)),
              child: Text('Tidak ada jadwal $dayName.', style: AppFonts.sans(color: NightPanel.muted)),
            ),
          if (board.lanes.isNotEmpty)
            LayoutBuilder(
              builder: (context, c) {
                const nameW = 100.0;
                final w = c.maxWidth - nameW;
                double x(int m) => (m - board.start) / (board.end - board.start) * w;
                return Stack(
                  children: [
                    Column(
                      children: [
                        for (final lane in board.lanes)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: nameW,
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 10),
                                    child: Text(
                                      lane.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFonts.sans(
                                        weight: FontWeight.w500,
                                        color: lane.name == noTechnician ? NightPanel.muted : NightPanel.text,
                                      ),
                                    ),
                                  ),
                                ),
                                Container(
                                  width: w,
                                  height: lane.rows * 46 + 6,
                                  decoration: BoxDecoration(
                                    color: t.nightSoft,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Stack(
                                    children: [
                                      for (final b in lane.blocks)
                                        Positioned(
                                          left: x(b.from) + 2,
                                          top: b.row * 46 + 4,
                                          width: math.max(x(b.to) - x(b.from) - 4, 24),
                                          height: 44,
                                          child: Material(
                                            color: _color(b.item),
                                            borderRadius: BorderRadius.circular(9),
                                            clipBehavior: Clip.antiAlias,
                                            child: InkWell(
                                              onTap: () => context.go(b.item.to),
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  mainAxisAlignment: MainAxisAlignment.center,
                                                  children: [
                                                    for (final (i, s) in [
                                                      b.item.title,
                                                      [_clock(b.from), ?b.item.customer].join(' '),
                                                    ].indexed)
                                                      Text(
                                                        s,
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: AppFonts.sans(
                                                          size: 12,
                                                          weight: i == 0 ? FontWeight.w600 : FontWeight.w400,
                                                          color: InkColor.c950,
                                                          height: 1.3,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Row(
                          children: [
                            SizedBox(
                              width: nameW,
                              child: Text(
                                showNow ? _clock(minutes) : '',
                                style: AppFonts.sans(weight: FontWeight.w600, color: Palette.red300),
                              ),
                            ),
                            SizedBox(
                              width: w,
                              height: 18,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  for (var h = board.start; h < board.end; h += 120)
                                    Positioned(
                                      left: x(h),
                                      child: Text(_clock(h), style: AppFonts.sans(size: 12, color: NightPanel.muted)),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (showNow)
                      Positioned(
                        left: nameW + x(minutes) - 1,
                        top: 0,
                        bottom: 24,
                        child: const IgnorePointer(
                          child: SizedBox(width: 2, child: ColoredBox(color: Palette.red500)),
                        ),
                      ),
                  ],
                );
              },
            ),
          if (board.untimed.isNotEmpty) ...[
            if (board.lanes.isNotEmpty) const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Tanpa jam', style: AppFonts.sans(color: NightPanel.muted)),
                for (final i in board.untimed)
                  Material(
                    color: t.navActiveBg,
                    borderRadius: BorderRadius.circular(9),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => context.go(i.to),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Text(
                          [i.title, ?i.customer].join(', '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.sans(color: Palette.white),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
