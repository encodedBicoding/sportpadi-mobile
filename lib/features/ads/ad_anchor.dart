import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart' show TemplateType;

import 'package:sportpadi_mobile/core/ads/admob.dart';
import 'package:sportpadi_mobile/data/ads/ads_repository.dart' show AdContext;
import 'package:sportpadi_mobile/data/ads/placements.dart';
import 'package:sportpadi_mobile/features/ads/ad_display.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';

/// Ad anchors (web twin: components/ads/placements.tsx). A screen ships the
/// anchor; the owner console says what fills it, if anything:
///
///   AdAnchor(anchor: 'event.detail_bottom')          — a single spot
///   final ads = AdInterleave.of(ref, 'leaderboard.rows', rows.length);
///   for (final (i, r) in rows.indexed) ...[row(r), ...ads.afterRow(i)]
///
/// Both fills already collapse to nothing when there is nothing to show:
/// [AdDisplay] when the engine has no ad for this viewer, [AdMobNativeCard]
/// until a native ad has actually loaded. So an unfilled anchor costs the
/// screen no space, and a network no-fill never leaves a hole.
class AdAnchor extends ConsumerWidget {
  const AdAnchor({
    super.key,
    required this.anchor,
    this.fallback,
    this.hasContent = true,
    this.padding = EdgeInsets.zero,
    this.context = const {},
  });

  final String anchor;

  /// Another anchor whose fill is used while [anchor] has none (My profile →
  /// the player-profile spot, so one console setting covers both profiles).
  final String? fallback;

  /// What the screen shows ({'group': {'id': …}}): ads linking to
  /// /groups/{group.id}/… open THIS group (packages/lib/src/adLinks.ts).
  final AdContext context;

  /// False while the screen is empty/loading, so a unit never shows on a
  /// screen without content.
  final bool hasContent;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!hasContent) return const SizedBox.shrink();
    var p = ref.watch(placementProvider(anchor));
    var source = anchor;
    final fb = fallback;
    if (fb != null && !(p != null && (p.isFirstParty || p.isAdMob))) {
      final alt = ref.watch(placementProvider(fb));
      if (alt != null && (alt.isFirstParty || alt.isAdMob)) {
        p = alt;
        source = fb;
      }
    }
    if (p == null) return const SizedBox.shrink();
    return _fill(p, source, 0, padding, this.context);
  }
}

Widget _fill(AdPlacement p, String anchor, int position, EdgeInsets padding,
    [AdContext context = const {}]) {
  Widget w;
  String label;
  if (p.isFirstParty) {
    label = 'slot "${p.slotKey}"';
    w = Padding(
      // Each position gets its own key so a list never recycles one serve
      // into another slot.
      key: ValueKey('ad:$anchor:$position:${p.slotKey}'),
      padding: padding,
      child: AdDisplay(slots: [p.slotKey!], context: context),
    );
  } else if (p.isAdMob) {
    label = l10n.common_adMob(p.format);
    // One ad request per position; the key keeps a disposed ad from being
    // reused when the list rebuilds. The format is the console's choice.
    final unit = p.unitForThisDevice;
    w = switch (p.format) {
      'native_small' => AdMobNativeCard(
          key: ValueKey('admob:$anchor:$position:$unit'),
          template: TemplateType.small,
          padding: padding,
          adUnitId: unit,
        ),
      'banner_inline' => AdMobInlineBanner(
          key: ValueKey('admob:$anchor:$position:$unit'),
          kind: AdMobInlineKind.adaptive,
          padding: padding,
          adUnitId: unit,
        ),
      'mrec' => AdMobInlineBanner(
          key: ValueKey('admob:$anchor:$position:$unit'),
          kind: AdMobInlineKind.mrec,
          padding: padding,
          adUnitId: unit,
        ),
      _ => AdMobNativeCard(
          key: ValueKey('admob:$anchor:$position:$unit'),
          padding: padding,
          adUnitId: unit,
        ),
    };
  } else {
    return const SizedBox.shrink();
  }
  // Debug builds outline every resolved anchor and say what it holds, so
  // "the console says X but nothing shows" is visible at a glance (an
  // empty frame here = the fill itself had nothing: no matching ad, or no
  // AdMob fill yet). Release builds get the bare widget.
  if (!kDebugMode) return w;
  return _DebugFrame(label: '$anchor #$position · $label', child: w);
}

class _DebugFrame extends StatelessWidget {
  const _DebugFrame({required this.label, required this.child});
  final String label;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.deepOrange.withAlpha(140)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: Text(context.l10n.common_adAnchor(label),
                style: const TextStyle(
                    color: Colors.deepOrange,
                    fontSize: 10,
                    fontWeight: FontWeight.w600)),
          ),
          child,
        ]),
      );
}

/// Row interleaving for a list anchor. Build once per build() with the row
/// count, then ask [after] for each row index — it answers with the ad
/// widget for that gap, or null.
class AdInterleave {
  AdInterleave._(this._p, this._anchor, this._rows, this.padding,
      [this.context = const {}]);

  /// Watches the anchor's placement — call during build().
  static AdInterleave of(
    WidgetRef ref,
    String anchor,
    int count, {
    bool hasMore = false,
    EdgeInsets padding = const EdgeInsets.only(bottom: 6),
    AdContext context = const {},
  }) =>
      from(ref.watch(placementProvider(anchor)), anchor, count,
          hasMore: hasMore, padding: padding, context: context);

  /// From a placement already watched higher up (for builders that run
  /// outside the widget's own build, e.g. AsyncView's `data:`).
  /// [hasMore]: the list paginates — keep the last row ad-free.
  static AdInterleave from(
    AdPlacement? p,
    String anchor,
    int count, {
    bool hasMore = false,
    EdgeInsets padding = const EdgeInsets.only(bottom: 6),
    AdContext context = const {},
  }) =>
      AdInterleave._(p, anchor,
          p?.adRows(count, hasMore: hasMore) ?? const [], padding, context);

  final AdPlacement? _p;
  final String _anchor;
  final List<int> _rows;
  final EdgeInsets padding;

  /// What the screen shows — see [AdAnchor.context].
  final AdContext context;

  bool get any => _rows.isNotEmpty;

  Widget? after(int index) {
    final p = _p;
    if (p == null) return null;
    final pos = _rows.indexOf(index);
    if (pos < 0) return null;
    return _fill(p, _anchor, pos, padding, context);
  }

  /// [after] as a spreadable list (one widget or none) for collection-for
  /// bodies: `...ads.afterRow(i)`.
  List<Widget> afterRow(int index) {
    final w = after(index);
    return w == null ? const [] : [w];
  }
}
