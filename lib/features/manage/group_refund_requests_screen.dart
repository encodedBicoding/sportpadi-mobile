import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sportpadi_mobile/core/network/api_exception.dart';
import 'package:sportpadi_mobile/core/theme/app_colors.dart';
import 'package:sportpadi_mobile/data/payments/payment_models.dart'
    show formatMoney;
import 'package:sportpadi_mobile/data/payments/refund_requests.dart';
import 'package:sportpadi_mobile/features/groups/groups_providers.dart';
import 'package:sportpadi_mobile/features/wallet/earnings.dart' show lagosDay;
import 'package:sportpadi_mobile/shared/widgets/pull_refresh.dart';
import 'package:sportpadi_mobile/shared/widgets/sp_header.dart';
import 'package:sportpadi_mobile/shared/widgets/sp_page_bits.dart';
import 'package:sportpadi_mobile/shared/widgets/ui.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';

/// The group's refund requests (payments Phase 2A, §4.8 R6; the web's
/// `/groups/[id]/tickets/refund-requests`): buyers of the group's tickets ask
/// SportPadi, SportPadi decides, and the group's admins may add a comment
/// for SportPadi first. Open requests (earliest reply-by date first) and
/// those decided in the last 30 days. The buyer's reason is masked by the
/// server; a decision shows its status, amount and date only — never
/// SportPadi's message to the buyer. Notifications about a request open here.
class GroupRefundRequestsScreen extends ConsumerStatefulWidget {
  const GroupRefundRequestsScreen({super.key, required this.groupId});
  final String groupId;

  @override
  ConsumerState<GroupRefundRequestsScreen> createState() =>
      _GroupRefundRequestsScreenState();
}

class _GroupRefundRequestsScreenState
    extends ConsumerState<GroupRefundRequestsScreen> {
  bool _decided = false;

  GroupRefundKey get _key =>
      (groupId: widget.groupId, status: _decided ? 'decided' : 'open');

  Future<void> _pull() {
    ref.invalidate(groupRefundRequestsProvider(_key));
    ref.invalidate(groupProvider(widget.groupId));
    return settleAll([
      ref.read(groupRefundRequestsProvider(_key).future),
      ref.read(groupProvider(widget.groupId).future),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final groupName =
        ref.watch(groupProvider(widget.groupId)).valueOrNull?.name;
    final list = ref.watch(groupRefundRequestsProvider(_key));
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: SpHeader(
              title: context.l10n.wallet_refundRequestsTitle,
              subtitle: groupName,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
            child: SpSegmented(
              options: [
                context.l10n.wallet_refundRequestsOpenTab,
                context.l10n.wallet_refundRequestsDecidedTab,
              ],
              index: _decided ? 1 : 0,
              onChanged: (i) => setState(() => _decided = i == 1),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _pull,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
                children: [
                  Text(context.l10n.wallet_refundRequestsIntro,
                      style: TextStyle(
                          color: p.muted, fontSize: 13, height: 1.45)),
                  const SizedBox(height: 12),
                  ...list.when<List<Widget>>(
                    loading: () => [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Text(context.l10n.wallet_refundRequestsLoading,
                              style: TextStyle(color: p.muted, fontSize: 13)),
                        ),
                      ),
                    ],
                    error: (e, _) => [
                      SpEmpty(
                        icon: Icons.undo_rounded,
                        text: e is ApiException && e.statusCode == 403
                            ? context.l10n.wallet_refundRequestsOnlyAdmins
                            : '$e',
                      ),
                    ],
                    data: (rows) => rows.isEmpty
                        ? [
                            SpEmpty(
                              icon: Icons.undo_rounded,
                              text: _decided
                                  ? context
                                      .l10n.wallet_refundRequestsEmptyDecided
                                  : context.l10n.wallet_refundRequestsEmptyOpen,
                            ),
                          ]
                        : [
                            for (final r in rows) ...[
                              _RequestCard(
                                key: ValueKey(r.id),
                                request: r,
                                onChanged: () => ref.invalidate(
                                    groupRefundRequestsProvider(_key)),
                              ),
                              const SizedBox(height: 10),
                            ],
                          ],
                  ),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard(
      {super.key, required this.request, required this.onChanged});
  final GroupRefundRequest request;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = request;
    String money(int m) => formatMoney(m, r.currency, r.currencyExponent);
    final title = r.eventTitle ?? r.ticketTitle ?? context.l10n.wallet_ticket2;
    final d = r.decision;
    final String? decided = d == null
        ? null
        : switch (d.status) {
            'refunded' => context.l10n.wallet_refundRequestsDecisionRefunded(
                d.amountMinor != null ? money(d.amountMinor!) : '—'),
            'partly_refunded' => context.l10n
                .wallet_refundRequestsDecisionPartly(
                    d.amountMinor != null ? money(d.amountMinor!) : '—'),
            'declined' => context.l10n.wallet_refundRequestsDecisionDeclined,
            'withdrawn' => context.l10n.wallet_refundRequestsDecisionWithdrawn,
            'closed' => context.l10n.wallet_refundRequestsDecisionClosed,
            _ => d.status,
          };
    final small = TextStyle(color: p.muted, fontSize: 12, height: 1.4);
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: p.ink, fontSize: 15, fontWeight: FontWeight.w700)),
              if (r.eventTitle != null && r.ticketTitle != null)
                Text(r.ticketTitle!,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
              Text(context.l10n.wallet_refundRequestsBuyer(r.buyerName),
                  style: small),
            ]),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.42),
            child: SpBadge(
              r.open
                  ? (r.dueAt != null
                      ? context.l10n
                          .wallet_refundRequestsDue(lagosDay(r.dueAt!))
                      : context.l10n.wallet_refundRequestsOpenTab)
                  : context.l10n.wallet_refundRequestsDecidedTab,
              tone: r.open ? p.orangeInk : p.muted,
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Text(
            context.l10n
                .wallet_refundRequestsRefundable(money(r.refundableMinor)),
            style: TextStyle(
                color: p.ink, fontSize: 12.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
              color: p.surface2, borderRadius: BorderRadius.circular(14)),
          child: Text(context.l10n.wallet_refundRequestsReason(r.reason),
              style: TextStyle(color: p.ink, fontSize: 13.5, height: 1.4)),
        ),
        if (r.masked) ...[
          const SizedBox(height: 4),
          Text(context.l10n.wallet_refundRequestsMaskedNote, style: small),
        ],
        if (decided != null) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
                color: p.accentTint, borderRadius: BorderRadius.circular(14)),
            child: Text(
                d?.decidedAt != null
                    ? '$decided · ${context.l10n.wallet_refundRequestsDecidedOn(lagosDay(d!.decidedAt!))}'
                    : decided,
                style: TextStyle(
                    color: p.greenText,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600)),
          ),
        ],
        if (r.organiserComment != null) ...[
          const SizedBox(height: 8),
          Text(
              context.l10n
                      .wallet_refundRequestsCommentOnFile(r.organiserComment!) +
                  (r.organiserRecommends == 'refund'
                      ? ' · ${context.l10n.wallet_refundRequestsRecommendRefund}'
                      : r.organiserRecommends == 'no_refund'
                          ? ' · ${context.l10n.wallet_refundRequestsRecommendNoRefund}'
                          : ''),
              style: small),
        ],
        if (r.open) _CommentForm(request: r, onDone: onChanged),
      ]),
    );
  }
}

/// An admin's comment for SportPadi, with an optional recommendation. "Being
/// decided" (SportPadi is deciding it right now) and "already decided" come
/// back as the server's sentence, and the list is read again.
class _CommentForm extends ConsumerStatefulWidget {
  const _CommentForm({required this.request, required this.onDone});
  final GroupRefundRequest request;
  final VoidCallback onDone;

  @override
  ConsumerState<_CommentForm> createState() => _CommentFormState();
}

class _CommentFormState extends ConsumerState<_CommentForm> {
  late final TextEditingController _comment =
      TextEditingController(text: widget.request.organiserComment ?? '');
  late String? _recommends = widget.request.organiserRecommends;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _comment.text.trim();
    if (_sending || text.isEmpty || text.length > 1000) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref
          .read(refundRequestsRepositoryProvider)
          .comment(widget.request.id, text, recommends: _recommends);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.wallet_refundRequestsCommentSent)));
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final trimmed = _comment.text.trim();
    final opts = <(String?, String)>[
      ('refund', context.l10n.wallet_refundRequestsRecommendRefund),
      ('no_refund', context.l10n.wallet_refundRequestsRecommendNoRefund),
      (null, context.l10n.wallet_refundRequestsRecommendNone),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(height: 1, color: p.surface2),
        const SizedBox(height: 10),
        TextField(
          controller: _comment,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: context.l10n.wallet_refundRequestsCommentLabel,
            alignLabelWithHint: true,
          ),
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 6),
        Text(context.l10n.wallet_refundRequestsCommentHint,
            style: TextStyle(color: p.muted, fontSize: 11.5)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final o in opts)
            ChoiceChip(
              label: Text(o.$2),
              selected: _recommends == o.$1,
              onSelected: (_) => setState(() => _recommends = o.$1),
            ),
        ]),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!,
              style: TextStyle(
                  color: p.danger,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: 10),
        SpPill(
          label: context.l10n.wallet_refundRequestsSendComment,
          icon: _sending ? Icons.hourglass_top_rounded : Icons.send_rounded,
          height: 34,
          onTap: _sending || trimmed.isEmpty || trimmed.length > 1000
              ? null
              : _send,
        ),
      ]),
    );
  }
}
