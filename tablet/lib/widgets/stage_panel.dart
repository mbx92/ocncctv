import 'package:flutter/material.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import 'common.dart';

enum StageState { done, current, todo }

typedef StageStep = ({String label, String note, StageState state, VoidCallback? onTap});
typedef StageFigure = ({String label, String value, bool bad});

/// Panel gelap di atas halaman detail: tahap, angka utama, dan lingkaran.
class StagePanel extends StatelessWidget {
  const StagePanel({
    super.key,
    required this.steps,
    required this.figures,
    required this.outer,
    this.inner,
    required this.ringValue,
    required this.ringCaption,
    required this.stageText,
  });

  final List<StageStep> steps;
  final List<StageFigure> figures;

  /// 0 sampai 1.
  final double outer;
  final double? inner;
  final String ringValue;
  final String ringCaption;

  /// Pengganti garis tahap di layar sempit.
  final String stageText;

  static Color _color(StageState s) => switch (s) {
    StageState.done => Accent.c400,
    StageState.current => Palette.redSolid,
    StageState.todo => InkColor.c700,
  };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final wide = c.maxWidth >= (steps.length > 5 ? 980 : 760);
      final ring = RingGauge(
        outer: outer,
        inner: inner,
        value: ringValue,
        caption: ringCaption,
        size: wide ? 168 : 132,
      );
      if (wide) {
        return NightPanel(
          padding: const EdgeInsets.fromLTRB(32, 24, 32, 24),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [_timeline(), const SizedBox(height: 28), _figures(figures.length)],
                ),
              ),
              const SizedBox(width: 32),
              ring,
            ],
          ),
        );
      }
      return NightPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ring,
                const SizedBox(width: 28),
                Expanded(child: _figures(2)),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                for (final (i, s) in steps.indexed) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: Container(
                      height: 6,
                      decoration: BoxDecoration(color: _color(s.state), borderRadius: BorderRadius.circular(3)),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Text(stageText, style: AppFonts.sans(color: NightPanel.text)),
          ],
        ),
      );
    },
  );

  Widget _timeline() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, s) in steps.indexed)
        Expanded(
          child: Semantics(
            button: s.onTap != null,
            child: InkWell(
              key: Key('stage-$i'),
              onTap: s.onTap,
              borderRadius: BorderRadius.circular(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 20,
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        if (i < steps.length - 1)
                          Container(
                            margin: const EdgeInsets.only(left: 10),
                            height: 4,
                            color: steps[i + 1].state == StageState.todo && s.state != StageState.done
                                ? InkColor.c700
                                : s.state == StageState.done
                                ? Accent.c400
                                : InkColor.c700,
                          ),
                        Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(color: _color(s.state), shape: BoxShape.circle),
                          child: s.state == StageState.done
                              ? const Icon(HeroiconsOutline.check, size: 13, color: Color(0xFF10181E))
                              : null,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.sans(
                            size: 13,
                            weight: FontWeight.w500,
                            color: s.state == StageState.todo ? NightPanel.muted : NightPanel.text,
                            height: 1.3,
                          ),
                        ),
                        if (s.note.isNotEmpty)
                          Text(
                            s.note,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.sans(
                              size: 12,
                              color: s.state == StageState.current ? Palette.red300 : NightPanel.muted,
                              height: 1.35,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );

  Widget _figures(int perRow) {
    Widget cell(StageFigure f) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          f.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppFonts.sans(size: 12, color: NightPanel.muted),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            f.value,
            style: AppFonts.sans(
              size: 20,
              weight: FontWeight.w600,
              color: f.bad ? Palette.red300 : NightPanel.text,
              letterSpacing: -0.4,
            ),
          ),
        ),
      ],
    );
    return Column(
      children: [
        for (var i = 0; i < figures.length; i += perRow) ...[
          if (i > 0) const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var k = i; k < i + perRow; k++) ...[
                if (k > i) const SizedBox(width: 16),
                Expanded(child: k < figures.length ? cell(figures[k]) : const SizedBox()),
              ],
            ],
          ),
        ],
      ],
    );
  }
}
