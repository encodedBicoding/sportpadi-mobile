import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sportpadi_mobile/core/theme/app_colors.dart';
import 'package:sportpadi_mobile/data/payments/payment_models.dart';
import 'package:sportpadi_mobile/data/payments/refund_requests.dart';
import 'package:sportpadi_mobile/features/wallet/earnings.dart'
    show lagosDayLong;
import 'package:sportpadi_mobile/shared/widgets/sp_page_bits.dart';
import 'package:sportpadi_mobile/shared/widgets/sp_sheet.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';

/// The server's limits on a reason (`askRefund`: 10–1000, trimmed). Dart's
/// `String.length` counts as the server's JavaScript does (UTF-16 units).
const _reasonMin = 10;
const _reasonMax = 1000;

/// Payments Phase 2A, item 2.21 (spec §4.8, §7.3): on a ticket SportPadi sold
/// (a Paystack group's), SportPadi's support line and — only when the server
/// says `canAskRefund` — "Ask for a refund". Once asked: the request's status,
/// SportPadi's reply-by date (the end of the 3rd working day, on the Lagos
/// calendar), its decision and message, and "Cancel my request" while open.
/// The app's twin of the web's `AskRefund`.
///
/// While refund requests are switched off the server answers
/// `canAskRefund: false` and there is no request, so only the support line
/// shows: nothing is hidden by hand. "Sent" is said only after the server
/// answered; an amount only as SportPadi decided it. [onChanged] re-reads the
/// ticket, so the button and status follow the server again.
class AskRefundPanel extends ConsumerStatefulWidget {
  const AskRefundPanel(
      {super.key, required this.ticket, required this.onChanged});
  final MyTicket ticket;
  final Future<void> Function() onChanged;

  @override
  ConsumerState<AskRefundPanel> createState() => _AskRefundPanelState();
}

class _AskRefundPanelState extends ConsumerState<AskRefundPanel> {
  /// What the server answered to an ask / a cancel, shown until the ticket
  /// is read again (then the ticket's own fields speak).
  RefundRequestRef? _override;
  bool _cancelling = false;

  /// The cancel confirm is up: set before it opens, so two fast taps never
  /// stack two confirms (mobile review LOW-2).
  bool _cancelConfirmOpen = false;
  String? _cancelError;

  @override
  void didUpdateWidget(covariant AskRefundPanel old) {
    super.didUpdateWidget(old);
    if (!identical(old.ticket, widget.ticket)) _override = null;
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _refresh() async {
    final id = widget.ticket.id;
    ref.invalidate(myRefundRequestProvider(id));
    await widget.onChanged();
  }

  Future<void> _ask() async {
    final asked = await showSpSheet<RefundRequestRef>(
      context,
      builder: (_) => _AskSheet(paymentId: widget.ticket.id),
    );
    if (asked == null || !mounted) return;
    setState(() => _override = asked);
    final due = asked.dueAt;
    _snack(due != null
        ? l10n.wallet_askRefundSent(lagosDayLong(due))
        : l10n.wallet_askRefundHeading);
    await _refresh();
  }

  Future<void> _cancel(String requestId) async {
    // Never post an empty id (the server refuses it): the button is hidden then.
    if (_cancelling || _cancelConfirmOpen || requestId.isEmpty) return;
    _cancelConfirmOpen = true;
    bool? ok;
    try {
      ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.wallet_askRefundCancel),
          content: Text(l10n.wallet_askRefundCancelConfirm),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.wallet_askRefundKeep)),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.wallet_askRefundCancel),
            ),
          ],
        ),
      );
    } finally {
      _cancelConfirmOpen = false;
    }
    if (ok != true || !mounted || _cancelling) return;
    setState(() {
      _cancelling = true;
      _cancelError = null;
    });
    try {
      await ref.read(refundRequestsRepositoryProvider).withdraw(requestId);
      if (!mounted) return;
      setState(() =>
          _override = RefundRequestRef(id: requestId, status: 'withdrawn'));
      _snack(l10n.wallet_askRefundCancelled);
    } catch (e) {
      // "This request is being decided — try again in a minute." (SportPadi is
      // deciding it right now) or "already decided": as the server says it.
      if (mounted) setState(() => _cancelError = '$e');
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = widget.ticket;
    final reqRef = _override ?? t.refundRequest;
    // After an ask, the old `canAskRefund` is stale until the ticket is read
    // again: no second button meanwhile.
    final canAsk = _override == null && t.canAskRefund;
    final support = t.sellerSupportEmail;
    final mine = reqRef != null
        ? ref.watch(myRefundRequestProvider(t.id)).valueOrNull
        : null;
    // The detail is the latest word unless an answer of ours is newer.
    final r = _override == null ? mine : null;
    final status = r?.status ?? reqRef?.status;
    final dueAt = r?.dueAt ?? reqRef?.dueAt;
    final isOpen = status == 'open' || status == 'deciding';
    if (support == null && !(canAsk && !isOpen) && status == null) {
      return const SizedBox.shrink();
    }

    final amount = r?.decisionAmountMinor;
    String money(int m) => formatMoney(m, t.currency, t.currencyExponent);
    final String? line = switch (status) {
      null => null,
      'open' || 'deciding' => dueAt != null
          ? context.l10n.wallet_askRefundStatusOpen(lagosDayLong(dueAt))
          : context.l10n.wallet_askRefundHeading,
      'refunded' => amount != null
          ? context.l10n.wallet_askRefundStatusRefunded(money(amount))
          : context.l10n.wallet_askRefundDecidedShort,
      'partly_refunded' => amount != null
          ? context.l10n.wallet_askRefundStatusPartly(money(amount))
          : context.l10n.wallet_askRefundDecidedShort,
      'declined' => context.l10n.wallet_askRefundStatusDeclined,
      'withdrawn' => context.l10n.wallet_askRefundStatusWithdrawn,
      'closed' => context.l10n.wallet_askRefundStatusClosed,
      _ => context.l10n.wallet_askRefundDecidedShort,
    };
    final fg = isOpen ? p.orangeInk : p.ink;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (line != null) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isOpen ? p.orangeTint : p.surface2,
            borderRadius: BorderRadius.circular(18),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.undo_rounded, size: 16, color: fg),
              const SizedBox(width: 6),
              Expanded(
                child: Text(context.l10n.wallet_askRefundHeading,
                    style: TextStyle(
                        color: fg, fontSize: 13, fontWeight: FontWeight.w800)),
              ),
            ]),
            const SizedBox(height: 2),
            Text(line,
                style: TextStyle(
                    color: fg,
                    fontSize: 13,
                    height: 1.4,
                    fontWeight: FontWeight.w600)),
            if (r?.messageToBuyer != null) ...[
              const SizedBox(height: 6),
              Text(context.l10n.wallet_askRefundMessage(r!.messageToBuyer!),
                  style: TextStyle(color: fg, fontSize: 12.5, height: 1.4)),
            ],
            if (r != null && r.reason.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(context.l10n.wallet_askRefundYourReason(r.reason),
                  style: TextStyle(
                      color: fg.withAlpha(200), fontSize: 12.5, height: 1.4)),
            ],
            // Only with a request id to cancel: an answer without one shows
            // no Cancel until the ticket is read again (review LOW-4).
            if (isOpen &&
                reqRef != null &&
                (r?.id ?? reqRef.id).isNotEmpty) ...[
              const SizedBox(height: 10),
              SpPill(
                label: context.l10n.wallet_askRefundCancel,
                icon: _cancelling
                    ? Icons.hourglass_top_rounded
                    : Icons.close_rounded,
                tone: SpPillTone.outline,
                height: 34,
                onTap: _cancelling ? null : () => _cancel(r?.id ?? reqRef.id),
              ),
            ],
            if (_cancelError != null) ...[
              const SizedBox(height: 6),
              Text(_cancelError!,
                  style: TextStyle(
                      color: p.danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600)),
            ],
          ]),
        ),
      ],
      if (canAsk && !isOpen) ...[
        const SizedBox(height: 14),
        SpPill(
          label: context.l10n.wallet_askRefundButton,
          icon: Icons.undo_rounded,
          tone: SpPillTone.outline,
          expand: true,
          onTap: _ask,
        ),
      ],
      if (support != null) ...[
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child:
                  Icon(Icons.support_agent_rounded, size: 14, color: p.muted),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: SelectableText(
                  context.l10n.wallet_ticketSupportLine(support),
                  style:
                      TextStyle(color: p.muted, fontSize: 12.5, height: 1.45)),
            ),
          ]),
        ),
      ],
    ]);
  }
}

/// The ask form: the reason, the privacy sentence and the 3-working-day
/// clock, then Send. Pops with the request the server created; a refusal
/// (requests not open, already asked — with SportPadi's date — or several
/// today) stays in the sheet in the server's words.
class _AskSheet extends ConsumerStatefulWidget {
  const _AskSheet({required this.paymentId});
  final String paymentId;

  @override
  ConsumerState<_AskSheet> createState() => _AskSheetState();
}

class _AskSheetState extends ConsumerState<_AskSheet> {
  final _reason = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _reason.text.trim();
    // The latch is set before anything is awaited: one request per tap run.
    if (_sending || text.length < _reasonMin || text.length > _reasonMax) {
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final asked = await ref
          .read(refundRequestsRepositoryProvider)
          .ask(widget.paymentId, text);
      if (!mounted) return;
      // Asked, by the server's answer — only now is anything called "sent".
      Navigator.of(context)
          .pop(asked ?? const RefundRequestRef(id: '', status: 'open'));
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final trimmed = _reason.text.trim();
    final small = TextStyle(color: p.muted, fontSize: 12, height: 1.45);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SpSheetHeader(
        title: context.l10n.wallet_askRefundTitle,
        icon: Icons.undo_rounded,
        iconBg: p.orangeTint,
        iconFg: p.orangeInk,
      ),
      const SizedBox(height: 6),
      Text(context.l10n.wallet_askRefundIntro,
          style: TextStyle(color: p.ink, fontSize: 13, height: 1.45)),
      const SizedBox(height: 14),
      TextField(
        controller: _reason,
        minLines: 3,
        maxLines: 6,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: context.l10n.wallet_askRefundReasonLabel,
          alignLabelWithHint: true,
        ),
        // A refusal from an earlier try is not shown against a new reason.
        onChanged: (_) => setState(() => _error = null),
      ),
      if (trimmed.isNotEmpty && trimmed.length < _reasonMin) ...[
        const SizedBox(height: 6),
        Text(context.l10n.wallet_askRefundReasonTooShort,
            style: TextStyle(color: p.orangeInk, fontSize: 12)),
      ],
      const SizedBox(height: 10),
      Text(context.l10n.wallet_askRefundPrivacy, style: small),
      const SizedBox(height: 6),
      Text(context.l10n.wallet_askRefundClock, style: small),
      if (_error != null) ...[
        const SizedBox(height: 10),
        Text(_error!,
            style: TextStyle(
                color: p.danger, fontSize: 12.5, fontWeight: FontWeight.w600)),
      ],
      const SizedBox(height: 16),
      SpPill(
        label: context.l10n.wallet_askRefundSend,
        icon: _sending ? Icons.hourglass_top_rounded : Icons.send_rounded,
        expand: true,
        onTap: _sending ||
                trimmed.length < _reasonMin ||
                trimmed.length > _reasonMax
            ? null
            : _send,
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: _sending ? null : () => Navigator.of(context).pop(),
        child: Text(context.l10n.wallet_cancel),
      ),
    ]);
  }
}
