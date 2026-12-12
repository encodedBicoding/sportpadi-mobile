import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:sportpadi_mobile/core/network/api_exception.dart';
import 'package:sportpadi_mobile/core/theme/app_colors.dart';
import 'package:sportpadi_mobile/data/payments/payment_models.dart'
    show formatMoney;
import 'package:sportpadi_mobile/data/wallet/wallet_models.dart';
import 'package:sportpadi_mobile/data/wallet/wallet_repository.dart';
import 'package:sportpadi_mobile/features/groups/groups_providers.dart';
import 'package:sportpadi_mobile/features/wallet/earnings.dart';
import 'package:sportpadi_mobile/features/wallet/wallet_tips.dart';
import 'package:sportpadi_mobile/shared/widgets/info_tip.dart';
import 'package:sportpadi_mobile/shared/widgets/pull_refresh.dart';
import 'package:sportpadi_mobile/shared/widgets/sp_leading.dart';
import 'package:sportpadi_mobile/shared/widgets/sp_page_bits.dart';
import 'package:sportpadi_mobile/shared/widgets/sp_sheet.dart';
import 'package:sportpadi_mobile/shared/widgets/ui.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';

/// The server answers 20 payouts a page (REST `view=payouts`, no `limit`).
const _page = 20;

/// "Payouts" for a group SportPadi pays automatically (payments 2A §4.4,
/// §4.5 R6, §7.3) — the app's twin of the web's `EarningsPayouts`: the
/// supplier payouts newest first, each with its state, amount, fee, what
/// reached the bank and the account (bank and last four only), and a
/// statement of what it paid for, shared as the CSV. Nothing to approve or
/// reject (§4.2 R5). A payout reads "Paid" only once the server's `outcome`
/// says so — before that "Being sent" / "Confirming with the bank".
class EarningsPayoutsScreen extends ConsumerStatefulWidget {
  const EarningsPayoutsScreen({super.key, required this.groupId});
  final String groupId;

  @override
  ConsumerState<EarningsPayoutsScreen> createState() =>
      _EarningsPayoutsScreenState();
}

class _EarningsPayoutsScreenState extends ConsumerState<EarningsPayoutsScreen> {
  /// Pages after the first (the provider holds the first).
  final List<SupplierPayout> _older = [];
  bool _loadingOlder = false;

  /// The last page fetched was short: there is nothing older.
  bool _noMore = false;

  /// Bumped by every refresh: an older page that comes back after one belongs
  /// to the list that was cleared, and is dropped (no duplicates, no rows out
  /// of order — mobile review LOW-6).
  int _generation = 0;

  Future<void> _pullRefresh() {
    setState(() {
      _generation++;
      _older.clear();
      _noMore = false;
    });
    ref.invalidate(walletPayoutsProvider(widget.groupId));
    ref.invalidate(groupProvider(widget.groupId));
    return settleAll([
      ref.read(walletPayoutsProvider(widget.groupId).future),
      ref.read(groupProvider(widget.groupId).future),
    ]);
  }

  Future<void> _loadOlder(List<SupplierPayout> first) async {
    if (_loadingOlder) return;
    final last = _older.isNotEmpty ? _older.last : first.last;
    final generation = _generation;
    setState(() => _loadingOlder = true);
    try {
      final page = await ref
          .read(walletRepositoryProvider)
          .payouts(widget.groupId, cursor: last.createdAtRaw);
      if (!mounted || generation != _generation) return;
      setState(() {
        _older.addAll(page);
        if (page.length < _page) _noMore = true;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final group = ref.watch(groupProvider(widget.groupId)).valueOrNull;
    final first = ref.watch(walletPayoutsProvider(widget.groupId));
    return Scaffold(
      appBar: AppBar(
        leading: const SpLeading(),
        backgroundColor: p.bg,
        surfaceTintColor: p.bg,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TipText(context.l10n.wallet_withdrawalsEarnings,
                tip: WalletTips(earnings: true).withdrawalRequests,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            if (group != null)
              Text(group.name,
                  style: TextStyle(color: p.muted, fontSize: 11.5)),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _pullRefresh,
        child: first.when(
          loading: () => PullableState(
            child: Center(
              child: Text(context.l10n.wallet_loadingWithdrawalsEarnings,
                  style: TextStyle(color: p.muted, fontSize: 13)),
            ),
          ),
          // "Only group admins…" only when the server said FORBIDDEN; any
          // other failure says it could not load (the web's review LOW-6).
          error: (e, _) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
            children: [
              SpEmpty(
                icon: Icons.warning_amber_rounded,
                title: e is ApiException && e.statusCode == 403
                    ? context.l10n.wallet_onlyGroupAdminsCanReviewEarnings
                    : context.l10n.wallet_appCouldNotLoadPayouts,
                text: '$e',
              ),
            ],
          ),
          data: (rows) {
            final all = [...rows, ..._older];
            if (all.isEmpty) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 40, 16, 32),
                children: [
                  SpEmpty(
                    icon: Icons.fact_check_outlined,
                    title: context.l10n.wallet_noWithdrawalsYetEarnings,
                    text: context.l10n.wallet_requestsToPayTheWalletEarnings,
                  ),
                ],
              );
            }
            final more =
                !_noMore && (_older.isEmpty ? rows.length >= _page : true);
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                for (final x in all) ...[
                  _PayoutCard(groupId: widget.groupId, payout: x),
                  const SizedBox(height: 10),
                ],
                if (more)
                  SpPill(
                    label: context.l10n.wallet_payoutsShowOlder,
                    icon: _loadingOlder
                        ? Icons.hourglass_top_rounded
                        : Icons.expand_more_rounded,
                    tone: SpPillTone.outline,
                    expand: true,
                    onTap: _loadingOlder ? null : () => _loadOlder(rows),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The badge colour of a payout's outcome (the web's OUTCOME_TINT).
Color _outcomeTone(AppPalette p, String outcome) => switch (outcome) {
      'paid' => p.accent,
      'failed' || 'partly_failed' => p.danger,
      'waiting' => p.amber,
      _ => p.muted,
    };

class _PayoutCard extends StatelessWidget {
  const _PayoutCard({required this.groupId, required this.payout});
  final String groupId;
  final SupplierPayout payout;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final x = payout;
    String money(int m) => formatMoney(m, x.currency, x.currencyExponent);
    final d = x.destination;
    final cancel =
        x.state == 'cancelled' ? payoutCancelLabel(x.cancelReason) : null;
    final wait = x.state == 'waiting' ? payoutWaitLabel(x.waitingFor) : null;
    final small = TextStyle(color: p.muted, fontSize: 11.5, height: 1.4);
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(x.amountMinor != null ? money(x.amountMinor!) : '—',
                  style: TextStyle(
                      color: p.ink, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(
                  [
                    if (x.reference.isNotEmpty) x.reference,
                    if (x.createdAt != null)
                      context.l10n.wallet_appPayoutPreparedAt(
                          lagosDay(x.createdAt!), lagosTime(x.createdAt!)),
                  ].join(' · '),
                  style: small),
            ]),
          ),
          const SizedBox(width: 8),
          // A long outcome ("Confirming with the bank") wraps instead of
          // pushing the amount aside.
          ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.42),
            child: SpBadge(payoutOutcomeLabel(x.outcome),
                tone: _outcomeTone(p, x.outcome)),
          ),
        ]),
        // What it waits for, or why it was cancelled — the server's own
        // reason, in the group's words.
        if (wait != null) ...[
          const SizedBox(height: 8),
          _Note(text: wait, bg: p.orangeTint, fg: p.orangeInk),
        ],
        if (cancel != null) ...[
          const SizedBox(height: 8),
          _Note(text: cancel, bg: p.surface2, fg: p.muted),
        ],
        const SizedBox(height: 8),
        Text(
          x.amountMinor == null
              ? context.l10n.wallet_payoutAmountNotYet
              : x.netMinor == null || x.feesMinor == null
                  ? context.l10n.wallet_payoutAmountOnly(money(x.amountMinor!))
                  : context.l10n.wallet_payoutAmountLine(money(x.amountMinor!),
                      money(x.feesMinor!), money(x.netMinor!)),
          style: TextStyle(color: p.ink, fontSize: 12.5, height: 1.4),
        ),
        const SizedBox(height: 4),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child:
                Icon(Icons.account_balance_rounded, size: 14, color: p.muted),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              context.l10n.wallet_payoutTo(
                      d.bankName ?? '—', d.accountLast4 ?? '—') +
                  ((x.transfers ?? 0) > 1
                      ? ' · ${context.l10n.wallet_payoutTransferCount(x.transfers!)}'
                      : ''),
              style: small,
            ),
          ),
        ]),
        if (d.bankAccountName != null)
          Text(context.l10n.wallet_bankChangeNameAtBank(d.bankAccountName!),
              style: small),
        if (d.nameMismatch) ...[
          const SizedBox(height: 4),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child:
                  Icon(Icons.warning_amber_rounded, size: 14, color: p.danger),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(context.l10n.wallet_withdrawalNameMismatch,
                  style: TextStyle(
                      color: p.danger,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700)),
            ),
          ]),
        ],
        // "Handed to the bank" only from the server's sentAt.
        if (x.sentAt != null)
          Text(
              context.l10n.wallet_appPayoutSentAt(
                  lagosDay(x.sentAt!), lagosTime(x.sentAt!)),
              style: small),
        const SizedBox(height: 6),
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => showSpSheet<void>(
            context,
            builder: (_) =>
                _PayoutStatementSheet(groupId: groupId, payoutId: x.id),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(context.l10n.wallet_payoutStatementOpen,
                  style: TextStyle(
                      color: p.greenText,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700)),
              Icon(Icons.chevron_right_rounded, size: 16, color: p.greenText),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text, required this.bg, required this.fg});
  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        child: Text(text,
            style: TextStyle(
                color: fg,
                fontSize: 12,
                height: 1.4,
                fontWeight: FontWeight.w600)),
      );
}

/// The statement of one payout (§4.4): its lines in `seq` order, the totals,
/// its transfers, and the server's CSV — shared as a file through the phone's
/// own share sheet (save to Files, mail it to the treasurer…).
class _PayoutStatementSheet extends ConsumerStatefulWidget {
  const _PayoutStatementSheet({required this.groupId, required this.payoutId});
  final String groupId;
  final String payoutId;

  @override
  ConsumerState<_PayoutStatementSheet> createState() =>
      _PayoutStatementSheetState();
}

class _PayoutStatementSheetState extends ConsumerState<_PayoutStatementSheet> {
  bool _sharing = false;

  /// Where an iPad's share popover points: the tapped button.
  Rect? _originOf(BuildContext c) {
    final box = c.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _shareCsv(PayoutDetail d, Rect? origin) async {
    if (_sharing) return;
    final subject =
        context.l10n.wallet_payoutStatementTitle(d.payout.reference);
    setState(() => _sharing = true);
    // The statement is shared, not kept: the file goes once the share sheet
    // has closed (by then the receiving app has its own copy — review MED-1).
    File? file;
    try {
      // The server's own CSV text (`view=payout-csv`), shared as it came.
      final got = await ref.read(walletRepositoryProvider).payoutCsv(
          widget.groupId, widget.payoutId,
          reference: d.payout.reference);
      // The server's file name (`<reference>.csv`), kept to safe characters.
      var name = got.filename.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
      if (!name.toLowerCase().endsWith('.csv')) name = '$name.csv';
      final dir = await getTemporaryDirectory();
      file = File('${dir.path}/$name');
      await file.writeAsString(got.csv, flush: true);
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        subject: subject,
        sharePositionOrigin: origin,
      ));
    } catch (_) {
      // Security L8: never the raw exception (it can carry the request URL
      // and HTTP detail) and nothing logged — the neutral, translated line.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.wallet_appCouldNotLoadThisPage)));
      }
    } finally {
      try {
        await file?.delete();
      } catch (_) {
        // Already gone, or never written: nothing to clean.
      }
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final detail = ref.watch(walletPayoutDetailProvider(
        (groupId: widget.groupId, payoutId: widget.payoutId)));
    final d = detail.valueOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SpSheetHeader(
        title: d != null
            ? context.l10n.wallet_payoutStatementTitle(d.payout.reference)
            : context.l10n.wallet_payoutStatementOpen,
        icon: Icons.receipt_long_rounded,
        iconBg: p.accentTint,
        iconFg: p.greenText,
      ),
      const SizedBox(height: 8),
      ...detail.when<List<Widget>>(
        loading: () => [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
        error: (e, _) => [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text('$e',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted, fontSize: 13)),
          ),
        ],
        data: (d) => _body(context, p, d),
      ),
    ]);
  }

  List<Widget> _body(BuildContext context, AppPalette p, PayoutDetail d) {
    final x = d.payout;
    String money(int m) => formatMoney(m, x.currency, x.currencyExponent);
    Widget row(String k, String v, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Text(k, style: TextStyle(color: p.muted, fontSize: 13))),
            const SizedBox(width: 12),
            Text(v,
                style: TextStyle(
                    color: p.ink,
                    fontSize: 13,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
          ]),
        );
    return [
      Align(
        alignment: Alignment.centerLeft,
        child: SpBadge(payoutOutcomeLabel(x.outcome),
            tone: _outcomeTone(p, x.outcome)),
      ),
      const SizedBox(height: 10),
      if (d.items.isEmpty)
        Text(context.l10n.wallet_payoutStatementEmpty,
            style: TextStyle(color: p.muted, fontSize: 13))
      else
        for (final l in d.items)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: p.surface2))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.label ?? payoutItemLabel(l.kind),
                          style: TextStyle(
                              color: p.ink,
                              fontSize: 13,
                              fontWeight: FontWeight.w600)),
                      Text(
                          payoutItemLabel(l.kind) +
                              (l.occurredAt != null
                                  ? ' · ${context.l10n.wallet_payoutLineDate(lagosDay(l.occurredAt!))}'
                                  : ''),
                          style: TextStyle(color: p.muted, fontSize: 11.5)),
                    ]),
              ),
              const SizedBox(width: 10),
              Text(
                  '${l.amountMinor < 0 ? '−' : '+'}${money(l.amountMinor.abs())}',
                  style: TextStyle(
                      color: l.amountMinor < 0 ? p.ink : p.greenText,
                      fontSize: 13,
                      fontWeight: FontWeight.w700)),
            ]),
          ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: p.surface2, borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          row(context.l10n.wallet_payoutTotalAmount,
              x.amountMinor != null ? money(x.amountMinor!) : '—'),
          row(context.l10n.wallet_payoutTotalFee,
              x.feesMinor != null ? money(x.feesMinor!) : '—'),
          row(context.l10n.wallet_payoutTotalNet,
              x.netMinor != null ? money(x.netMinor!) : '—',
              bold: true),
        ]),
      ),
      if (d.transfers.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(context.l10n.wallet_payoutTransfersHeading.toUpperCase(),
            style: TextStyle(
                color: p.muted,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1)),
        const SizedBox(height: 4),
        for (final t in d.transfers)
          row('${t.reference} · ${transferLabel(t.status)}',
              t.netMinor != null ? money(t.netMinor!) : '—'),
      ],
      const SizedBox(height: 14),
      Builder(
        builder: (bc) => Align(
          alignment: Alignment.centerLeft,
          child: SpPill(
            label: context.l10n.wallet_csv,
            icon: _sharing
                ? Icons.hourglass_top_rounded
                : Icons.ios_share_rounded,
            tone: SpPillTone.outline,
            height: 34,
            onTap: _sharing ? null : () => _shareCsv(d, _originOf(bc)),
          ),
        ),
      ),
    ];
  }
}
