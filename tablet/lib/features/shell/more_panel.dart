import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import 'app_shell.dart';
import 'profile_panel.dart';

/// Panel "Lainnya" di samping rel menu, sejajar dengan tombolnya ([anchor]).
Future<void> showMorePanel(
  BuildContext context, {
  required List<NavGroup> groups,
  required String active,
  required Rect anchor,
}) => showRailPanel(
  context,
  barrierLabel: 'Tutup menu lainnya',
  child: Builder(
    builder: (context) => CustomSingleChildLayout(
      delegate: _BesideRail(anchor, MediaQuery.paddingOf(context)),
      child: Material(
        type: MaterialType.transparency,
        child: MorePanel(groups: groups, active: active),
      ),
    ),
  ),
);

/// Sisi bawah panel sejajar tombol, digeser bila perlu agar tetap di dalam layar.
class _BesideRail extends SingleChildLayoutDelegate {
  const _BesideRail(this.anchor, this.padding);

  static const _gap = 16.0;

  final Rect anchor;
  final EdgeInsets padding;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints(
    maxWidth: math.min(400, math.max(0, constraints.maxWidth - anchor.right - _gap * 2)),
    maxHeight: math.max(0, constraints.maxHeight - padding.vertical - _gap * 2),
  );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final top = padding.top + _gap;
    final lowest = math.max(top, size.height - padding.bottom - _gap - childSize.height);
    return Offset(anchor.right + _gap, (anchor.bottom - childSize.height).clamp(top, lowest));
  }

  @override
  bool shouldRelayout(_BesideRail old) => old.anchor != anchor || old.padding != padding;
}

class MorePanel extends StatelessWidget {
  const MorePanel({super.key, required this.groups, required this.active});

  static const _columns = 3;

  final List<NavGroup> groups;
  final String active;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      key: const Key('more-panel'),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 32, offset: Offset(0, 12)),
          BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 1)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, g) in groups.indexed) ...[
              if (i > 0) const SizedBox(height: 20),
              Text(
                g.label,
                style: AppFonts.sans(size: 14, weight: FontWeight.w600, color: t.textMuted),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var c = 0; c < _columns; c++) ...[
                    if (c > 0) const SizedBox(width: 8),
                    Expanded(
                      child: c < g.items.length
                          ? _MoreTile(dest: g.items[c], active: g.items[c].path == active)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MoreTile extends StatelessWidget {
  const _MoreTile({required this.dest, required this.active});

  final NavDestination dest;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = active ? t.primaryText : t.text;
    return Semantics(
      selected: active,
      button: true,
      child: Material(
        color: active ? t.primarySoft : t.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: Key('nav-${dest.path}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            final router = GoRouter.of(context);
            Navigator.pop(context);
            router.go(dest.path);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 16),
            child: Column(
              children: [
                Icon(dest.icon, size: 26, color: color),
                const SizedBox(height: 6),
                Text(
                  dest.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.sans(size: 14, weight: FontWeight.w500, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
