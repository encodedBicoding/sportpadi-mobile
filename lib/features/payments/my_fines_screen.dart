import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sportpadi_mobile/core/theme/app_colors.dart';
import 'package:sportpadi_mobile/data/payments/payment_models.dart';
import 'package:sportpadi_mobile/data/payments/payments_repository.dart';
import 'package:sportpadi_mobile/features/payments/checkout_flow.dart';
import 'package:sportpadi_mobile/features/wards/ward_widgets.dart';
import 'package:sportpadi_mobile/shared/format/formatters.dart';
import 'package:sportpadi_mobile/shared/widgets/async_view.dart';
import 'package:sportpadi_mobile/shared/widgets/pull_refresh.dart';
import 'package:sportpadi_mobile/shared/widgets/ui.dart';
import 'package:sportpadi_mobile/shared/widgets/sp_header.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';

/// My fines (2026) — what's owed up top, then the list by state; active
/// ones are settled via hosted checkout. My wards' fines are listed too
/// ("Ward · Tobi"): any of their guardians may pay them (Wards 3).
class MyFinesScreen extends ConsumerStatefulWidget {
  const MyFinesScreen({super.key});

  @override
  ConsumerState<MyFinesScreen> createState() => _MyFinesScreenState();
}

class _MyFinesScreenState extends ConsumerState<MyFinesScreen> {
  String _filter = 'active'; // active | paid | pardoned

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fines = ref.watch(myFinesProvider);
    final all = fines.valueOrNull ?? const <Fine>[];
    final open = all.where((f) => f.isActive).toList();
    int count(String s) => all.where((f) => f.status == s).length;
    // One currency is the norm; if fines span several, don't sum across them.
    final currencies = open.map((f) => f.currency).toSet();
    final owed = currencies.length == 1
        ? formatMoney(open.fold<int>(0, (a, f) => a + f.amountMinor),
            open.first.currency, open.first.currencyExponent)
        : null;

    Widget chip(String key, String label, int n) {
      final active = _filter == key;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: active ? p.hero : p.surface,
          shape: StadiumBorder(
              side: active ? BorderSide.none : BorderSide(color: p.line)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => setState(() => _filter = key),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text(n > 0 ? '$label · $n' : label,
                  style: TextStyle(
                      color: active ? p.onHero : p.ink,
                      fontSize: 12.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600)),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: SpHeader(title: context.l10n.wallet_myFines),
          ),
          Expanded(
            child: RefreshIndicator(
              // Pullable in every state; the spinner stays until it's back.
              onRefresh: () {
                ref.invalidate(myFinesProvider);
                return settleAll([ref.read(myFinesProvider.future)]);
              },
              child: fines.maybeWhen(
                orElse: () => PullableState(
                  child: AsyncView(
                    value: fines,
                    onRetry: () => ref.invalidate(myFinesProvider),
                    data: (_) => const SizedBox.shrink(),
                  ),
                ),
                data: (list) {
                  final shown = list.where((f) => f.status == _filter).toList();
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
                    children: [
                      // What you owe right now.
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: open.isEmpty ? p.accentTint : p.hero,
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Row(children: [
                          Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(open.isEmpty ? context.l10n.wallet_allClear : context.l10n.wallet_youOwe,
                                      style: TextStyle(
                                          color: open.isEmpty
                                              ? p.greenText
                                              : p.heroMuted,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 4),
                                  Text(
                                      open.isEmpty
                                          ? context.l10n.wallet_noUnpaidFines
                                          : owed ??
                                              context.l10n.wallet_unpaidFines(open.length),
                                      style: TextStyle(
                                          color:
                                              open.isEmpty ? p.ink : p.onHero,
                                          fontSize: open.isEmpty ? 20 : 30,
                                          letterSpacing: -0.5,
                                          fontWeight: FontWeight.w800)),
                                  if (open.isNotEmpty)
                                    Text(
                                        context.l10n.wallet_unpaidFines2(open.length),
                                        style: const TextStyle(
                                            color: Color(0xFFFFB57D),
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600)),
                                  if (open.isEmpty)
                                    Text(context.l10n.wallet_keepItThatWay,
                                        style: TextStyle(
                                            color: p.muted, fontSize: 12.5)),
                                ]),
                          ),
                          SpIconTile(
                            open.isEmpty
                                ? Icons.verified_rounded
                                : Icons.error_outline_rounded,
                            bg: open.isEmpty
                                ? p.surface
                                : p.onHero.withAlpha(24),
                            fg: open.isEmpty
                                ? p.greenText
                                : const Color(0xFFFFB57D),
                            size: 52,
                            iconSize: 26,
                          ),
                        ]),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 38,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            chip('active', context.l10n.wallet_unpaid, count('active')),
                            chip('paid', context.l10n.wallet_paid, count('paid')),
                            chip('pardoned', context.l10n.wallet_pardoned, count('pardoned')),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (shown.isEmpty)
                        GlassCard(
                          padding: const EdgeInsets.all(22),
                          child: Column(children: [
                            const SpIconTile(Icons.inbox_outlined,
                                size: 50, iconSize: 24),
                            const SizedBox(height: 10),
                            Text(
                                _filter == 'active'
                                    ? context.l10n.wallet_nothingToPay
                                    : _filter == 'paid'
                                        ? context.l10n.wallet_noPaidFinesYet
                                        : context.l10n.wallet_noPardonedFines,
                                style: TextStyle(color: p.muted, fontSize: 13)),
                          ]),
                        )
                      else
                        for (final f in shown) ...[
                          _FineRow(fine: f),
                          const SizedBox(height: 12),
                        ],
                    ],
                  );
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _FineRow extends ConsumerStatefulWidget {
  const _FineRow({required this.fine});
  final Fine fine;

  @override
  ConsumerState<_FineRow> createState() => _FineRowState();
}

class _FineRowState extends ConsumerState<_FineRow> {
  bool _busy = false;

  Future<void> _pay() async {
    setState(() => _busy = true);
    try {
      final url = await ref
          .read(paymentsRepositoryProvider)
          .startFineCheckout(widget.fine.id);
      if (!mounted) return;
      final done = await runHostedCheckout(context, url);
      if (done) ref.invalidate(myFinesProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final f = widget.fine;
    final sub = [
      if (f.groupName != null) f.groupName!,
      if (f.createdAt != null) 'issued ${timeAgo(f.createdAt)}',
    ].join(' · ');
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          SpIconTile(
            f.isActive ? Icons.error_outline_rounded : Icons.check_rounded,
            bg: f.isActive
                ? p.orangeTint
                : f.status == 'paid'
                    ? p.accentTint
                    : p.surface2,
            fg: f.isActive
                ? p.orangeInk
                : f.status == 'paid'
                    ? p.greenText
                    : p.muted,
            size: 46,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(f.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: p.ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 15)),
                if (sub.isNotEmpty)
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted, fontSize: 12)),
                if (f.forWard case final ward?) ...[
                  const SizedBox(height: 6),
                  WardForChip(ward.firstName),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(formatMoney(f.amountMinor, f.currency, f.currencyExponent),
                style: TextStyle(
                    color: p.ink, fontWeight: FontWeight.w800, fontSize: 15)),
            if (!f.isActive)
              Text(f.status == 'paid' ? context.l10n.wallet_paid2 : context.l10n.wallet_pardoned2,
                  style: TextStyle(
                      color: f.status == 'paid' ? p.greenText : p.muted,
                      fontSize: 10.5,
                      letterSpacing: 0.5,
                      fontWeight: FontWeight.w800)),
          ]),
        ]),
        if (f.isActive) ...[
          const SizedBox(height: 14),
          SpButton(
            label: _busy
                ? context.l10n.wallet_openingCheckout
                : f.forWard == null
                    ? context.l10n.wallet_payFine
                    : context.l10n.wallet_payFor2(f.forWard!.firstName),
            icon: Icons.lock_outline_rounded,
            expand: true,
            onTap: _busy ? null : _pay,
          ),
        ],
      ]),
    );
  }
}
