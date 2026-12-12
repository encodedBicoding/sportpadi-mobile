import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:sportpadi_mobile/data/billing/iap_repository.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:sportpadi_mobile/core/links/web_handoff.dart';
import 'package:sportpadi_mobile/core/theme/app_colors.dart';
import 'package:sportpadi_mobile/data/payments/payment_models.dart';
import 'package:sportpadi_mobile/data/profile/profile_repository.dart'
    show meProvider;
import 'package:sportpadi_mobile/data/wallet/wallet_models.dart';
import 'package:sportpadi_mobile/data/wallet/wallet_repository.dart';
import 'package:sportpadi_mobile/features/wallet/fee_bearer_card.dart';
import 'package:sportpadi_mobile/features/wallet/earnings.dart';
import 'package:sportpadi_mobile/features/wallet/fee_terms_card.dart';
import 'package:sportpadi_mobile/features/wallet/wallet_tips.dart';
import 'package:sportpadi_mobile/shared/format/formatters.dart';
import 'package:sportpadi_mobile/shared/format/instant.dart' show fmtInstant;
import 'package:sportpadi_mobile/shared/widgets/async_view.dart';
import 'package:sportpadi_mobile/shared/widgets/info_tip.dart';
import 'package:sportpadi_mobile/shared/widgets/pull_refresh.dart';
import 'package:sportpadi_mobile/shared/widgets/sp_page_bits.dart';
import 'package:sportpadi_mobile/shared/widgets/ui.dart';
import 'package:sportpadi_mobile/shared/widgets/sp_header.dart';
import 'package:sportpadi_mobile/features/groups/groups_providers.dart'
    show groupProvider;
import 'package:sportpadi_mobile/shared/widgets/sp_sheet.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';

/// Group wallet for admins — mirrors the web wallet page: balance hero
/// (withdrawable for Stripe, settled-to-bank for auto-settling providers),
/// withdraw, multi-admin approvals, settlement bank, and the activity ledger.
/// Bank onboarding itself opens in the browser (the provider's hosted form,
/// or our web form for Paystack/Flutterwave).
class GroupWalletScreen extends ConsumerStatefulWidget {
  const GroupWalletScreen({super.key, required this.groupId});
  final String groupId;

  @override
  ConsumerState<GroupWalletScreen> createState() => _GroupWalletScreenState();
}

class _GroupWalletScreenState extends ConsumerState<GroupWalletScreen>
    with WidgetsBindingObserver {
  bool _busy = false;

  /// The bank-change decision in flight (`confirm` | `reject`): the spinner
  /// shows on the pressed button only.
  String? _bankDeciding;

  /// Sent to the plan page to resume: show what the wallet is now when they're back.
  bool _awayResuming = false;

  /// "These details are right" (2A §4.5 R7): the confirm dialog is up, or the
  /// call is in flight. Set before anything is awaited, so a double tap sends
  /// once and says one thing (the web's review LOW-1).
  bool _payoutConfirmOpen = false;
  bool _payoutConfirmSending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awayResuming) {
      _awayResuming = false;
      _refetch();
    }
  }

  /// "Resume" on a paused wallet: the group's plan — bought in the app on
  /// iOS (App Store), on the web elsewhere (same as the group menu's
  /// "Upgrade plan"). The wallet unpauses as soon as the plan is back.
  Future<void> _resume() async {
    if (_canBuyInApp) {
      await context.push('/groups/${widget.groupId}/plan');
      if (mounted) _refetch();
      return;
    }
    _awayResuming = true;
    await _openWeb(webPayPath(widget.groupId, 'upgrade'));
  }

  bool _planEmailFired = false;

  /// Where a plan-locked feature sends an admin.
  ///
  /// On iOS the plan is bought in the app through the App Store, so the honest
  /// thing — and what Apple asks for — is a plain button that opens it.
  /// Elsewhere there is no in-app purchase to offer, so we keep the old quiet
  /// behaviour: state the fact and have the server email the admin the details
  /// out of band, with no CTA and no link-out.
  bool get _canBuyInApp => IapRepository.supportedPlatform;

  void _maybeEmailPlanInfo() {
    if (_canBuyInApp || _planEmailFired) return;
    _planEmailFired = true;
    Future.microtask(() =>
        ref.read(walletRepositoryProvider).requestPlanEmail(widget.groupId));
  }

  /// The upgrade button, on platforms where we can actually sell a plan.
  Widget? _planCta(String label) => _canBuyInApp
      ? SpButton(
          label: label,
          icon: Icons.workspace_premium_outlined,
          onTap: () => context.push('/groups/${widget.groupId}/plan'),
        )
      : null;

  void _refetch() {
    ref.invalidate(walletOverviewProvider(widget.groupId));
    ref.invalidate(feeSettingProvider(widget.groupId));
    ref.invalidate(walletWithdrawalsProvider(widget.groupId));
    ref.invalidate(walletPayoutsProvider(widget.groupId));
    ref.invalidate(walletLedgerProvider(widget.groupId));
  }

  /// Pull to refresh: everything on the page (balance, the group name in the
  /// header, the withdrawals entry and the activity list), holding the
  /// spinner until it's back.
  Future<void> _pullRefresh() {
    // Withdrawals / activity are only on screen once the wallet is viewable.
    final sectionsShown = ref
        .read(walletOverviewProvider(widget.groupId))
        .maybeWhen(data: (o) => o.viewable, orElse: () => false);
    // An Earnings group's entry reads no withdrawal requests (it has none to
    // count): nothing to wait for there.
    final earnings = ref
        .read(walletOverviewProvider(widget.groupId))
        .maybeWhen(data: (o) => o.earnings, orElse: () => false);
    _refetch();
    ref.invalidate(groupProvider(widget.groupId));
    return settleAll([
      ref.read(walletOverviewProvider(widget.groupId).future),
      ref.read(groupProvider(widget.groupId).future),
      if (sectionsShown) ...[
        if (!earnings)
          ref.read(walletWithdrawalsProvider(widget.groupId).future),
        ref.read(walletLedgerProvider(widget.groupId).future),
      ],
    ]);
  }

  Future<void> _openWeb(String path) async {
    // Signed in already (one-tap hand-off), so the web page doesn't ask for
    // a second login. Custom Tabs / SFSafariViewController, not a bare VIEW
    // intent: the app is a verified handler for this host, so
    // externalApplication can be routed straight back to us.
    final url = await signedInWebUriFor(ref, path);
    await launchUrl(url, mode: LaunchMode.inAppBrowserView);
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _run(Future<void> Function() fn) async {
    setState(() => _busy = true);
    try {
      await fn();
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// "Continue with Stripe" — mint/resume the hosted onboarding link and open it.
  Future<void> _continueOnboarding() => _run(() async {
        final url = await ref
            .read(walletRepositoryProvider)
            .resumeOnboarding(widget.groupId);
        if (url == null) {
          _snack(l10n.wallet_nothingLeftToFinish);
          _refetch();
          return;
        }
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.wallet_finishInYourBrowser),
            content: Text(l10n.wallet_completeTheProvidersFormThen),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
            ],
          ),
        );
        _refetch();
      });

  Future<void> _refreshStatus() => _run(() async {
        final r = await ref
            .read(walletRepositoryProvider)
            .refreshStatus(widget.groupId);
        _refetch();
        if (r.walletStatus == 'active') {
          _snack(l10n.wallet_walletActivated2);
        } else if (r.actionNeeded) {
          final what = r.due.isNotEmpty
              ? r.due.first.label.toLowerCase()
              : 'the next step';
          _snack(l10n.wallet_notDoneYetTheProvider(what));
        } else if (r.step == 'under_review') {
          _snack(l10n.wallet_everythingIsSubmittedTheProvider);
        } else if (r.step == 'rejected') {
          _snack(l10n.wallet_theProviderDeclinedThisAccount);
        } else {
          _snack(l10n.wallet_setupIsntFinishedYetContinue);
        }
      });

  Future<void> _withdraw(WalletOverview ov) async {
    final acct = ov.settlementAccount;
    final policy = ov.policy;
    if (acct == null || policy == null) return;
    final amountMinor = await showSpSheet<int>(
      context,
      builder: (_) => _WithdrawSheet(
          policy: policy, currency: ov.currency, exponent: ov.currencyExponent),
    );
    if (amountMinor == null) return;
    await _run(() async {
      await ref.read(walletRepositoryProvider).requestWithdrawal(widget.groupId,
          paymentAccountId: acct.id, amountMinor: amountMinor);
      _snack(l10n.wallet_withdrawalRequestedEveryGroupAdmin2);
      _refetch();
      if (mounted) context.push('/groups/${widget.groupId}/wallet/withdrawals');
    });
  }

  /// Another admin's Confirm / Reject on a pending change of payout account
  /// (payments 1.14). A change decided, lapsed or replaced meanwhile comes
  /// back as the server's own sentence; the page is read again either way so
  /// it shows what is true now.
  Future<void> _decideBankChange(BankChange bc, String decision) async {
    if (_bankDeciding != null) return;
    setState(() => _bankDeciding = decision);
    try {
      final status = await ref.read(walletRepositoryProvider).confirmBankChange(
          widget.groupId,
          changeId: bc.changeId,
          decision: decision);
      // Only the server's own word is said: an answer this build can't read
      // says nothing (never "rejected" after a Confirm) and the re-read
      // below shows what is true.
      if (status == 'applied') {
        _snack(l10n.wallet_bankChangeApplied);
      } else if (status == 'rejected') {
        _snack(l10n.wallet_bankChangeWasRejected);
      }
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) {
        setState(() => _bankDeciding = null);
        _refetch();
      }
    }
  }

  /// "These details are right" after the bank sent a payout back (2A §4.5
  /// R7): a confirm naming the bank and last four, then the server's answer —
  /// `cleared` says whether there was a bank problem to clear; a refusal is
  /// shown as the server words it. One call and one message per confirm.
  Future<void> _confirmPayoutAccount(PaymentAccount? acct) async {
    if (_payoutConfirmOpen || _payoutConfirmSending) return;
    _payoutConfirmOpen = true;
    bool? ok;
    try {
      ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.wallet_earningsConfirmTitle),
          content: Text(l10n.wallet_earningsConfirmBody(
              acct?.bankName ?? '—', acct?.accountLast4 ?? '—')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.wallet_cancel)),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () {
                // The latch goes up before the dialog closes: a second tap
                // on this button finds it set and does nothing.
                if (_payoutConfirmSending) return;
                _payoutConfirmSending = true;
                Navigator.pop(ctx, true);
              },
              child: Text(l10n.wallet_earningsDetailsAreRight),
            ),
          ],
        ),
      );
    } finally {
      _payoutConfirmOpen = false;
    }
    if (ok != true) {
      _payoutConfirmSending = false;
      return;
    }
    if (mounted) setState(() {});
    try {
      final cleared = await ref
          .read(walletRepositoryProvider)
          .confirmPayoutAccount(widget.groupId);
      _snack(cleared
          ? l10n.wallet_earningsConfirmDone
          : l10n.wallet_earningsConfirmNothing);
    } catch (e) {
      _snack('$e');
    } finally {
      _payoutConfirmSending = false;
      if (mounted) {
        setState(() {});
        _refetch();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ov = ref.watch(walletOverviewProvider(widget.groupId));
    final groupName =
        ref.watch(groupProvider(widget.groupId)).valueOrNull?.name;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: SpHeader(
              // The server's words (2A, D31): "Earnings" for a group SportPadi
              // pays automatically, "Wallet" for everyone else.
              title: ov.valueOrNull?.earnings == true
                  ? context.l10n.wallet_walletEarnings
                  : context.l10n.wallet_wallet,
              subtitle: groupName,
              actions: [
                if (ov.valueOrNull != null) _statusBadge(ov.valueOrNull!, p),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _pullRefresh,
              // Loading / error aren't scrollable on their own.
              child: _pullable(
                  ov,
                  AsyncView<WalletOverview>(
                    value: ov,
                    onRetry: _refetch,
                    data: (o) => ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
                      children: _body(o, p),
                    ),
                  )),
            ),
          ),
        ]),
      ),
    );
  }

  WalletTips _tips(WalletOverview o) => WalletTips(
        provider: o.policy?.providerName != null
            ? o.policy!.providerLabel
            : o.settlementAccount?.providerLabel,
        maturationDays: o.policy?.maturationDays ?? 0,
        periodDays: o.policy?.periodDays ?? 0,
        earnings: o.earnings,
      );

  Widget _statusBadge(WalletOverview o, AppPalette p) {
    if (!o.exists) return const SizedBox.shrink();
    final s = o.status ?? '';
    final tone = switch (s) {
      'active' => p.accent,
      'frozen' => p.amber,
      _ => p.muted,
    };
    final tip = _tips(o).walletStatus(s);
    final badge = SpBadge(
        s.isEmpty ? '' : '${s[0].toUpperCase()}${s.substring(1)}',
        tone: tone);
    if (tip == null) return badge;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      badge,
      SpInfoTip(tip, color: tone),
    ]);
  }

  List<Widget> _body(WalletOverview o, AppPalette p) {
    // No wallet + not entitled → neutral locked state. App-store rules forbid
    // in-app upgrade CTAs, purchase link-outs or even naming the plan, so
    // (uniformly on every platform) the app states the fact and the server
    // emails the admin instead.
    if (o.planGated && !o.viewable) {
      _maybeEmailPlanInfo();
      return [
        _centered(
          p,
          icon: Icons.lock_outline_rounded,
          tone: p.muted,
          title: context.l10n.wallet_theWalletIsntEnabledFor,
          body: context.l10n.wallet_ticketSalesAGroupBalance,
          cta: _planCta(context.l10n.wallet_seePlans),
        ),
      ];
    }

    // Not activated yet — never started, or provider onboarding in progress.
    if (!o.viewable) {
      final acct = o.settlementAccount;
      if (acct == null) {
        return [
          _centered(
            p,
            icon: Icons.account_balance_rounded,
            tone: p.accent,
            title: context.l10n.wallet_setUpPaymentCollection,
            body: context.l10n.wallet_connectYourGroupsBankOnce,
            cta: SpButton(
              label: context.l10n.wallet_connectBankOpensBrowser,
              icon: Icons.open_in_new_rounded,
              onTap: () =>
                  _openWeb('/groups/${widget.groupId}/wallet/activate'),
            ),
            footnote: context.l10n.wallet_bankDetailsAreEnteredOn,
          ),
        ];
      }
      return [_onboardingCard(o, acct, p)];
    }

    final policy = o.policy;
    final acct = o.settlementAccount;
    final pausedByPlan = o.planGated && o.viewable;
    if (pausedByPlan) _maybeEmailPlanInfo();
    return [
      if (o.testMode)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            SpBadge(context.l10n.wallet_testModeNoRealMoney2, tone: p.amber),
            SpInfoTip(_tips(o).testMode, color: p.amber),
          ]),
        ),
      if (o.isFrozen || pausedByPlan)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _pausedNotice(p,
              byPlan: pausedByPlan,
              earnings: o.earnings,
              canStillPay: o.isFrozen && (policy?.frozenCanWithdraw ?? false)),
        ),
      // A change of payout account waiting for a second admin.
      if (policy?.bankChange != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _bankChangeNotice(policy!.bankChange!, p),
        ),
      // (No "add a primary card for renewals" prompt here: it's subscription
      // billing, which the app must not surface — App Store 3.1.1.)
      _balanceCard(o, policy, acct, p),
      const SizedBox(height: 14),
      // What SportPadi keeps on each payment, where the rate comes from, and the statement.
      FeeTermsCard(groupId: widget.groupId),
      const SizedBox(height: 14),
      // One-time: who covers the fees on tickets, fines and tournament fees.
      FeeBearerCard(groupId: widget.groupId, disabled: o.paused),
      const SizedBox(height: 14),
      _sectionTitle(context.l10n.wallet_settlementAccount, p,
          tip: _tips(o).settlementAccount,
          trailing: !o.paused
              ? TextButton(
                  onPressed: () =>
                      _openWeb('/groups/${widget.groupId}/wallet/activate'),
                  child: Text(context.l10n.wallet_replace),
                )
              : null),
      if (acct == null)
        GlassCard(
          child: Column(children: [
            Text(context.l10n.wallet_noBankConnectedYet,
                style: TextStyle(color: p.muted, fontSize: 13)),
            const SizedBox(height: 10),
            SpButton(
              label: context.l10n.wallet_connectBank,
              icon: Icons.account_balance_rounded,
              onTap: () =>
                  _openWeb('/groups/${widget.groupId}/wallet/activate'),
            ),
          ]),
        )
      else
        _accountCard(acct, o.currency, p),
      const SizedBox(height: 14),
      _withdrawalsSection(p, earnings: o.earnings),
      const SizedBox(height: 14),
      _sectionTitle(context.l10n.wallet_activity, p, tip: _tips(o).activity),
      _ledgerSection(o, p),
    ];
  }

  // ── pieces ────────────────────────────────────────────────────────────

  Widget _centered(AppPalette p,
      {required IconData icon,
      required Color tone,
      required String title,
      required String body,
      Widget? cta,
      String? footnote}) {
    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: tone.withAlpha(34),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(icon, color: tone, size: 28),
        ),
        const SizedBox(height: 14),
        Text(title,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: p.ink, fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(body,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 13, height: 1.45)),
        if (cta != null) ...[const SizedBox(height: 16), cta],
        if (footnote != null) ...[
          const SizedBox(height: 10),
          Text(footnote,
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, fontSize: 11)),
        ],
      ]),
    );
  }

  /// "Payments paused" — why, and the way back (web `SpNotice` on the wallet
  /// page): the plan ended, so new payments are on hold; settled money and
  /// records are safe; Resume restarts the plan.
  Widget _pausedNotice(AppPalette p,
      {required bool byPlan, bool canStillPay = false, bool earnings = false}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: p.orangeTint, borderRadius: BorderRadius.circular(20)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
              color: p.surface, borderRadius: BorderRadius.circular(14)),
          child: Icon(Icons.pause_circle_outline_rounded,
              color: p.orangeInk, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 2),
            Text(context.l10n.wallet_paymentsPaused,
                style: TextStyle(
                    color: p.ink, fontSize: 14.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(
              // A frozen group that may still be paid what was released
              // (payments 1.16): the payout control stays, and this says why.
              canStillPay
                  ? context.l10n.wallet_frozenCanStillWithdraw
                  : byPlan
                      ? (earnings
                          ? context.l10n.wallet_yourGroupsPlanHasEndedEarnings
                          : context.l10n.wallet_yourGroupsPlanHasEnded)
                      : (earnings
                          ? context
                              .l10n.wallet_newPaymentsAndWithdrawalsAreEarnings
                          : context.l10n.wallet_newPaymentsAndWithdrawalsAre),
              style:
                  TextStyle(color: p.orangeInk, fontSize: 12.5, height: 1.45),
            ),
            if (byPlan) ...[
              const SizedBox(height: 10),
              SpPill(
                label: context.l10n.wallet_resume,
                icon: Icons.workspace_premium_outlined,
                height: 34,
                onTap: _resume,
              ),
            ],
          ]),
        ),
      ]),
    );
  }

  /// A change of payout account waiting for a second admin (web `SpNotice`
  /// on the wallet page, same place): Confirm / Reject for any other admin;
  /// the one who asked only sees that it waits.
  Widget _bankChangeNotice(BankChange bc, AppPalette p) {
    final deciding = _bankDeciding;
    // Not deciding: the requester, or an admin made admin after the change was asked for (ruling 1) — told apart by
    // who asked. An older server without the id: the requester's line, as before.
    final meId = ref.watch(meProvider).valueOrNull?.userId;
    final mine = bc.requestedById == null || bc.requestedById == meId;
    Widget pill(String decision, String label, IconData icon) => SpPill(
          label: label,
          icon: deciding == decision ? Icons.hourglass_top_rounded : icon,
          tone: decision == 'confirm' ? SpPillTone.ink : SpPillTone.outline,
          height: 34,
          onTap:
              deciding != null ? null : () => _decideBankChange(bc, decision),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: p.orangeTint, borderRadius: BorderRadius.circular(20)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
              color: p.surface, borderRadius: BorderRadius.circular(14)),
          child:
              Icon(Icons.account_balance_rounded, color: p.orangeInk, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 2),
            Text(
              bc.canDecide
                  // A change of the holder's details only keeps the same bank account (ruling 2).
                  ? (bc.changesDestination
                      ? context.l10n.wallet_bankChangePending(
                          bc.requestedByName,
                          bc.bankName ?? '—',
                          bc.accountLast4 ?? '—',
                          bc.expiresAt != null ? fmtInstant(bc.expiresAt) : '—')
                      : context.l10n.wallet_bankChangePendingHolder(
                          bc.requestedByName,
                          bc.bankName ?? '—',
                          bc.accountLast4 ?? '—',
                          bc.expiresAt != null
                              ? fmtInstant(bc.expiresAt)
                              : '—'))
                  : mine
                      ? context.l10n.wallet_bankChangePendingMine
                      : context.l10n
                          .wallet_bankChangePendingOther(bc.requestedByName),
              style:
                  TextStyle(color: p.orangeInk, fontSize: 12.5, height: 1.45),
            ),
            ..._bankChangeDetails(bc, p),
            if (bc.canDecide) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                pill('confirm', context.l10n.wallet_bankChangeConfirm,
                    Icons.check_rounded),
                pill('reject', context.l10n.wallet_bankChangeReject,
                    Icons.close_rounded),
              ]),
            ],
          ]),
        ),
      ]),
    );
  }

  /// What a pending change of payout account changes, and the two names side by side (security review M3, rulings 2
  /// and 4): the holder name an admin typed and the name the bank returned. A mismatch is flagged so the admin deciding
  /// looks twice — a prompt, not a verdict (short forms and club names differ). Only the bank and last four are shown.
  List<Widget> _bankChangeDetails(BankChange bc, AppPalette p) {
    final l = context.l10n;
    final style = TextStyle(color: p.orangeInk, fontSize: 12.5, height: 1.45);
    final label = <String, String>{
      'destination': l.wallet_bankChangeChangedDestination,
      'holderName': l.wallet_accountHolderName,
      'holderEmail': l.wallet_contactEmail,
      'holderPhone': l.wallet_contactPhone,
    };
    // Rows written before the change list existed changed the destination.
    final changes = (bc.changes.isEmpty ? const ['destination'] : bc.changes)
        .where(label.containsKey)
        .toList();
    return [
      if (!bc.canDecide) ...[
        const SizedBox(height: 6),
        Text(
            l.wallet_bankChangeAccount(
                bc.bankName ?? '—', bc.accountLast4 ?? '—'),
            style: style),
      ],
      if (changes.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l.wallet_bankChangeWhatChanges,
                style: style.copyWith(fontWeight: FontWeight.w700)),
            for (final c in changes) SpBadge(label[c]!, tone: p.orangeInk),
          ],
        ),
      ],
      const SizedBox(height: 6),
      if (bc.holderName != null)
        Text(l.wallet_bankChangeNameEntered(bc.holderName!), style: style),
      Text(
          bc.bankAccountName != null
              ? l.wallet_bankChangeNameAtBank(bc.bankAccountName!)
              : l.wallet_bankChangeNameAtBankUnknown,
          style: style),
      if (bc.holderEmail != null)
        Text(l.wallet_bankChangeNewEmail(bc.holderEmail!), style: style),
      if (bc.nameMismatch) ...[
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.warning_amber_rounded, size: 14, color: p.danger),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(l.wallet_bankChangeNameMismatch,
                style: style.copyWith(
                    color: p.danger, fontWeight: FontWeight.w700)),
          ),
        ]),
      ],
    ];
  }

  Widget _sectionTitle(String t, AppPalette p,
      {Widget? trailing, String? tip}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 8, 0, 10),
      child: Row(children: [
        Expanded(
          child: TipText(t,
              tip: tip,
              style: TextStyle(
                  color: p.ink, fontSize: 17, fontWeight: FontWeight.w700)),
        ),
        if (trailing != null) trailing,
      ]),
    );
  }

  Widget _onboardingCard(WalletOverview o, PaymentAccount acct, AppPalette p) {
    final prog = o.progress;
    final step = prog?.step ??
        (acct.status == 'verifying' ? 'under_review' : 'provide_details');
    final provider = acct.providerLabel;
    final actionNeeded = prog?.actionNeeded ?? acct.status != 'verifying';
    final due = prog?.due ?? const <OnboardingItem>[];
    final pending = prog?.pending ?? const <OnboardingItem>[];

    final headline = switch (step) {
      'rejected' => context.l10n.wallet_declinedThisAccount(provider),
      'under_review' => context.l10n.wallet_isReviewingYourDetails(provider),
      'verify_identity' =>
        context.l10n.wallet_isWaitingOnYouOneMoreStep(provider),
      _ => context.l10n.wallet_finishSettingUpWith(provider),
    };
    final blurb = switch (step) {
      'rejected' => prog?.disabledReason != null
          ? context.l10n.wallet_reasonContactSupportToSort(prog!.disabledReason!
              .replaceFirst(RegExp(r'^rejected\.'), '')
              .replaceAll('_', ' '))
          : context.l10n.wallet_contactSupportToSortThis,
      'under_review' => context.l10n.wallet_everythingIsSubmittedThisUsually2,
      'verify_identity' =>
        context.l10n.wallet_yourFirstFormWentThrough2(provider),
      _ => context.l10n.wallet_youStartedSetupButDidnt2(provider),
    };
    final steps = <(String, String)>[
      (
        context.l10n.wallet_accountDetails,
        step == 'provide_details' ? 'now' : 'done'
      ),
      (
        context.l10n.wallet_identityCheck,
        step == 'verify_identity'
            ? 'now'
            : step == 'provide_details'
                ? 'todo'
                : 'done'
      ),
      (
        context.l10n.wallet_review(provider),
        step == 'under_review'
            ? 'now'
            : step == 'ready'
                ? 'done'
                : 'todo'
      ),
      (context.l10n.wallet_payoutsOn, step == 'ready' ? 'done' : 'todo'),
    ];

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
                color: p.accentTint, borderRadius: BorderRadius.circular(20)),
            child: Icon(Icons.account_balance_rounded,
                color: p.greenText, size: 28),
          ),
        ),
        const SizedBox(height: 12),
        Text(headline,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: p.ink, fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(blurb,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 13, height: 1.45)),
        const SizedBox(height: 14),
        for (final s in steps)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Icon(
                s.$2 == 'done'
                    ? Icons.check_circle_rounded
                    : s.$2 == 'now'
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                size: 18,
                color: s.$2 == 'done'
                    ? p.accent
                    : s.$2 == 'now'
                        ? p.amber
                        : p.muted,
              ),
              const SizedBox(width: 8),
              Text(s.$1,
                  style: TextStyle(
                      color: s.$2 == 'todo' ? p.muted : p.ink,
                      fontSize: 13,
                      fontWeight:
                          s.$2 == 'now' ? FontWeight.w700 : FontWeight.w500)),
            ]),
          ),
        if (due.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(context.l10n.wallet_stillNeeds(provider),
              style: TextStyle(
                  color: p.ink, fontSize: 12.5, fontWeight: FontWeight.w700)),
          for (final d in due)
            Text('• ${d.label}',
                style: TextStyle(color: p.amber, fontSize: 12.5)),
        ],
        if (pending.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
              context.l10n
                  .wallet_beingVerified(pending.map((x) => x.label).join(', ')),
              style: TextStyle(color: p.muted, fontSize: 12)),
        ],
        const SizedBox(height: 16),
        if (step != 'rejected' && actionNeeded)
          SpButton(
            label: step == 'verify_identity'
                ? context.l10n.wallet_verifyIdentityWith(provider)
                : context.l10n.wallet_continueWith(provider),
            icon: Icons.open_in_new_rounded,
            expand: true,
            onTap: _busy ? null : _continueOnboarding,
          ),
        const SizedBox(height: 8),
        Material(
          color: p.surface,
          shape: StadiumBorder(side: BorderSide(color: p.line)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: _busy ? null : _refreshStatus,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 13),
              child:
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.refresh_rounded, size: 18, color: p.ink),
                const SizedBox(width: 6),
                Text(context.l10n.wallet_refreshStatus,
                    style: TextStyle(
                        color: p.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _balanceCard(WalletOverview o, WithdrawalPolicy? policy,
      PaymentAccount? acct, AppPalette p) {
    final cur = o.currency;
    final exp = o.currencyExponent;
    final appControlled = o.isStripe;
    final withdrawable = policy?.cappedWithdrawable ?? 0;
    final held = policy?.heldMinor ?? 0;
    final settled = policy?.settledToBankMinor ?? 0;
    // Payments Phase 1 (api.md): a frozen group that may still be paid keeps
    // the payout control; payouts made by SportPadi on a schedule have none;
    // a freeze after a change of payout account, or a provider that cannot
    // pay now, keeps the button in sight but not usable.
    final frozenCanPay = o.isFrozen && (policy?.frozenCanWithdraw ?? false);
    final automatic = policy?.payoutsAutomatic ?? false;
    // Payments Phase 2A: a group SportPadi pays automatically, by the
    // server's word — the Earnings words, the action slot instead of
    // Withdraw, and no provider split or request lines (the web's page).
    final earnings = o.earnings;
    final frozenUntil = policy?.frozenUntil;
    final unavailable = policy?.payoutsUnavailable ?? false;
    final disputed = policy?.disputedMinor ?? 0;
    final pendingLocked = policy?.pendingApprovalMinor ?? 0;
    final underReview = policy?.ownerReviewPendingMinor ?? 0;
    final canWithdraw = appControlled &&
        ((o.isActive && !o.paused) || frozenCanPay) &&
        acct != null &&
        acct.hasProviderAccount &&
        (policy?.withdrawalsEnabled ?? true) &&
        withdrawable > 0 &&
        !(policy?.dayBlocked ?? false) &&
        !automatic &&
        !earnings &&
        frozenUntil == null &&
        !unavailable;

    final providerKnown =
        appControlled && !earnings && (policy?.hasProviderFigure ?? false);
    final providerLabel =
        policy?.providerLabel ?? context.l10n.wallet_yourPaymentProvider;
    final matured = policy?.withdrawableMinor ?? 0;
    final settling = policy?.settlingAtProviderMinor ?? 0;
    final eyebrow = earnings
        // The headline follows the server's payoutState (the web's
        // earningsHeroLabel): "Due — in your next payout" only when the next
        // run sends it.
        ? (policy?.payoutState == 'scheduled'
            ? context.l10n.wallet_availableToWithdraw2Earnings
            : earningsHeroLabel(policy, cur, exp).toUpperCase())
        : !appControlled
            ? context.l10n.wallet_collected2
            : providerKnown
                ? context.l10n
                    .wallet_availableAtNow2(providerLabel.toUpperCase())
                : context.l10n.wallet_availableToWithdraw2;
    final tips = _tips(o);
    // The "…in your next payout" tip only beside the label that says so.
    final eyebrowTip = earnings
        ? (policy?.payoutState == 'scheduled' ? tips.availableToWithdraw : null)
        : !appControlled
            ? tips.settledDirect
            : providerKnown
                ? tips.availableAtProvider
                : tips.availableToWithdraw;

    const mint = Color(0xFF6EDC9E);
    const warm = Color(0xFFFFB57D);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: p.hero,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TipText(eyebrow,
            tip: eyebrowTip,
            style: TextStyle(
                color: providerKnown ? mint : p.heroMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2)),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
              formatMoney(
                  // An Earnings group's figure is what is due (the server's
                  // payableNowMinor, §4.5 R3) — no request cap applies.
                  earnings
                      ? (policy?.payableNow ?? 0)
                      : appControlled
                          ? withdrawable
                          : o.collectedMinor,
                  cur,
                  exp),
              style: TextStyle(
                  color: p.onHero,
                  fontSize: 36,
                  letterSpacing: -0.8,
                  fontWeight: FontWeight.w800)),
        ),
        if (appControlled && !earnings && policy?.providerName != null) ...[
          const SizedBox(height: 6),
          TipText(
              context.l10n
                  .wallet_maturedOnSportPadi3(formatMoney(matured, cur, exp)),
              tip: tips.maturedOnSportPadi,
              style: TextStyle(
                  color: p.onHero,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700)),
          if (!providerKnown || !unavailable) ...[
            const SizedBox(height: 2),
            TipText(
              !providerKnown
                  ? context.l10n
                      .wallet_couldntReadYourBalanceJust2(providerLabel)
                  : settling > 0
                      ? context.l10n.wallet_isStillSettlingWithAnd(
                          formatMoney(settling, cur, exp), providerLabel)
                      : context.l10n.wallet_fullySettledWith(providerLabel),
              tip: providerKnown && settling > 0
                  ? tips.settlingAtProvider
                  : null,
              style: TextStyle(
                  color: providerKnown && settling > 0 ? warm : p.heroMuted,
                  fontSize: 12,
                  height: 1.4),
            ),
          ],
        ],
        // Held by open disputes — already off the figure above.
        if (disputed > 0) ...[
          const SizedBox(height: 6),
          TipText(
            '${formatMoney(disputed, cur, exp)} · ${context.l10n.wallet_heldByDispute}',
            tip: context.l10n.wallet_heldByDisputeTip,
            style: const TextStyle(color: warm, fontSize: 12, height: 1.4),
          ),
        ],
        if (appControlled && !earnings && pendingLocked > 0) ...[
          const SizedBox(height: 6),
          TipText(
            context.l10n.wallet_isLockedByAWithdrawal2(
                formatMoney(pendingLocked, cur, exp)),
            tip: tips.lockedByApproval,
            style: const TextStyle(color: warm, fontSize: 12, height: 1.4),
          ),
        ],
        // What SportPadi is reviewing is already inside the locked figure
        // above (api.md), so it reads "of that", never as a second sum.
        if (appControlled && !earnings && underReview > 0) ...[
          const SizedBox(height: 4),
          Text(
            pendingLocked >= underReview
                ? context.l10n.wallet_ofWhichWithSportpadi(
                    formatMoney(underReview, cur, exp))
                : context.l10n.wallet_withdrawalWithSportpadi(
                    formatMoney(underReview, cur, exp)),
            style: const TextStyle(color: warm, fontSize: 12, height: 1.4),
          ),
        ],
        // Where Withdraw is for everyone else: what happens next (2A §7.2).
        if (earnings) _earningsSlot(o, policy, acct, p),
        if (appControlled &&
            !earnings &&
            (automatic || frozenUntil != null || unavailable)) ...[
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(Icons.pause_circle_outline_rounded,
                  size: 14, color: warm),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                automatic
                    ? context.l10n.wallet_payoutsAreAutomatic
                    : frozenUntil != null
                        ? context.l10n
                            .wallet_payoutsPausedUntil(fmtInstant(frozenUntil))
                        : context.l10n.wallet_payoutsUnavailable,
                style: const TextStyle(
                    color: warm,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.4),
              ),
            ),
          ]),
        ],
        if (appControlled && !automatic && !earnings) ...[
          const SizedBox(height: 10),
          if (policy != null &&
              policy.dayBlocked &&
              policy.nextPayoutDate != null)
            Text(
                context.l10n.wallet_withdrawalsOpenOn2(
                    formatDayYear(policy.nextPayoutDate)),
                style: const TextStyle(color: warm, fontSize: 12))
          else if (policy != null && !policy.withdrawalsEnabled)
            Text(context.l10n.wallet_withdrawalsArePausedForThis,
                style: const TextStyle(color: warm, fontSize: 12)),
          const SizedBox(height: 10),
          Material(
            color:
                canWithdraw && !_busy ? Colors.white : p.onHero.withAlpha(30),
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: canWithdraw && !_busy ? () => _withdraw(o) : null,
              child: SizedBox(
                height: 50,
                child:
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.arrow_outward_rounded,
                      size: 18,
                      color: canWithdraw && !_busy
                          ? const Color(0xFF0E1411)
                          : p.heroMuted),
                  const SizedBox(width: 7),
                  Text(context.l10n.wallet_withdrawToBank,
                      style: TextStyle(
                          color: canWithdraw && !_busy
                              ? const Color(0xFF0E1411)
                              : p.heroMuted,
                          fontSize: 14,
                          fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(children: [
          _stat(
              earnings
                  ? context.l10n.wallet_settledToBankEarnings
                  : context.l10n.wallet_settledToBank,
              formatMoney(settled, cur, exp),
              p,
              tip: tips.settledToBank),
          const SizedBox(width: 8),
          _stat(
              earnings
                  ? context.l10n.wallet_maturingEarnings
                  : context.l10n.wallet_maturing,
              formatMoney(held, cur, exp),
              p,
              muted: held <= 0,
              tip: tips.maturing),
          const SizedBox(width: 8),
          _stat(context.l10n.wallet_collected,
              formatMoney(o.collectedMinor, cur, exp), p,
              tip: tips.collected),
        ]),
        const SizedBox(height: 14),
        Text(
          earnings
              ? context.l10n.wallet_ticketRevenueCollectsInYour2Earnings(policy !=
                          null &&
                      policy.maturationDays > 0
                  ? ' ${context.l10n.wallet_recentRevenueMaturesOverDaysEarnings(policy.maturationDays)}'
                  : '')
              : appControlled
                  ? context.l10n.wallet_ticketRevenueCollectsInYour2(policy !=
                              null &&
                          policy.maturationDays > 0
                      ? ' ${context.l10n.wallet_recentRevenueMaturesOverDays(policy.maturationDays)}'
                      : '')
                  : context.l10n.wallet_ticketMoneySettlesStraightTo3,
          style: TextStyle(color: p.heroMuted, fontSize: 11.5, height: 1.5),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Icon(Icons.receipt_long_rounded, size: 14, color: p.heroMuted),
          const SizedBox(width: 6),
          Text(context.l10n.wallet_ticketPaymentsToDate(o.ticketCount),
              style: TextStyle(color: p.heroMuted, fontSize: 12)),
        ]),
      ]),
    );
  }

  /// The Earnings action slot (2A §7.2), same place as Withdraw: the next
  /// payout (weekday and time on the Lagos clock, the server's amount), or
  /// what stands in the way — review, delay, a hold with SportPadi's reason,
  /// a bank problem (with "These details are right"), a bank-change pause
  /// with its end, a missing bank account, money carried below the minimum,
  /// debt, a paused run. Every state and figure is the server's.
  Widget _earningsSlot(WalletOverview o, WithdrawalPolicy? policy,
      PaymentAccount? acct, AppPalette p) {
    final slot = earningsSlot(policy, o.currency, o.currencyExponent);
    if (slot == null) return const SizedBox.shrink();
    const warm = Color(0xFFFFB57D);
    const mint = Color(0xFF6EDC9E);
    final fg = slot.warn ? warm : p.onHero;
    final icon = switch (slot.kind) {
      SlotKind.next => Icons.event_available_rounded,
      SlotKind.bankProblem => Icons.warning_amber_rounded,
      SlotKind.noAccount => Icons.account_balance_rounded,
      SlotKind.carried => Icons.schedule_rounded,
      SlotKind.sentence ||
      SlotKind.bankChangePause =>
        slot.warn ? Icons.pause_circle_outline_rounded : Icons.schedule_rounded,
    };
    final open = policy?.openPayout;
    final busy = _payoutConfirmSending;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: slot.warn ? warm.withAlpha(36) : p.onHero.withAlpha(22),
            borderRadius: BorderRadius.circular(18),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(icon,
                    size: 16, color: slot.kind == SlotKind.next ? mint : fg),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(slot.text,
                    style: TextStyle(
                        color: fg,
                        fontSize: 13,
                        height: 1.4,
                        fontWeight: slot.kind == SlotKind.bankProblem
                            ? FontWeight.w800
                            : FontWeight.w600)),
              ),
            ]),
            if (slot.kind == SlotKind.bankProblem) ...[
              const SizedBox(height: 6),
              Text(context.l10n.wallet_earningsBankProblemHelp,
                  style: TextStyle(color: fg, fontSize: 12.5, height: 1.45)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                SpPill(
                  label: context.l10n.wallet_earningsDetailsAreRight,
                  icon:
                      busy ? Icons.hourglass_top_rounded : Icons.check_rounded,
                  tone: SpPillTone.soft,
                  height: 34,
                  onTap: busy ? null : () => _confirmPayoutAccount(acct),
                ),
                SpPill(
                  label: context.l10n.wallet_replace,
                  icon: Icons.open_in_new_rounded,
                  tone: SpPillTone.outline,
                  height: 34,
                  onTap: () =>
                      _openWeb('/groups/${widget.groupId}/wallet/activate'),
                ),
              ]),
            ],
            if (slot.kind == SlotKind.noAccount) ...[
              const SizedBox(height: 10),
              SpPill(
                label: context.l10n.wallet_connectBank,
                icon: Icons.account_balance_rounded,
                tone: SpPillTone.soft,
                height: 34,
                onTap: () =>
                    _openWeb('/groups/${widget.groupId}/wallet/activate'),
              ),
            ],
          ]),
        ),
        if (slot.kind == SlotKind.next || slot.kind == SlotKind.carried) ...[
          const SizedBox(height: 8),
          Text(context.l10n.wallet_earningsAutomaticNote,
              style:
                  TextStyle(color: p.heroMuted, fontSize: 11.5, height: 1.4)),
        ],
        if (open != null &&
            open.reference.isNotEmpty &&
            (slot.kind == SlotKind.sentence ||
                slot.kind == SlotKind.bankProblem)) ...[
          const SizedBox(height: 6),
          Text(context.l10n.wallet_earningsOpenPayoutRef(open.reference),
              style: TextStyle(color: p.heroMuted, fontSize: 11.5)),
        ],
      ]),
    );
  }

  /// A figure tile on the dark balance card.
  Widget _stat(String label, String value, AppPalette p,
      {bool muted = false, String? tip}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: p.onHero.withAlpha(18),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: muted ? p.heroMuted : p.onHero,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          TipText(label,
              tip: tip,
              maxLines: 1,
              style: TextStyle(color: p.heroMuted, fontSize: 10.5)),
        ]),
      ),
    );
  }

  Widget _accountCard(PaymentAccount a, String currency, AppPalette p) {
    return GlassCard(
      child: Row(children: [
        SpIconTile(Icons.account_balance_rounded,
            bg: p.accentTint, fg: p.greenText),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                '${a.providerLabel}${a.bankName != null ? ' · ${a.bankName}' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: p.ink, fontSize: 14, fontWeight: FontWeight.w700)),
            Text(
              '${a.accountLast4 != null ? '•••• ${a.accountLast4}' : (a.holderName ?? '')} · ${a.country ?? ''} · $currency',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
            if (a.bankAccountName != null)
              Text(
                context.l10n.wallet_bankChangeNameAtBank(a.bankAccountName!),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
          ]),
        ),
        SpBadge(a.payoutEnabled ? context.l10n.wallet_ready : a.status,
            tone: a.payoutEnabled ? p.accent : p.muted),
        SpInfoTip(
            WalletTips(provider: a.providerLabel).accountStatus(
                payoutEnabled: a.payoutEnabled, status: a.status),
            color: a.payoutEnabled ? p.accent : p.muted),
      ]),
    );
  }

  /// Entry to the transparent withdrawal log (its own page, like the web
  /// `/wallet/approvals`): who requested, who approved or rejected, and when
  /// each payout reached the bank.
  Widget _withdrawalsSection(AppPalette p, {bool earnings = false}) {
    // An Earnings group has no requests to approve: its entry opens the
    // payouts SportPadi made (2A §7.3), and nothing is counted here.
    final page = earnings
        ? null
        : ref.watch(walletWithdrawalsProvider(widget.groupId)).valueOrNull;
    // Only what an admin can act on is "awaiting approval"; a payout the group
    // approved that waits only for SportPadi's review is counted apart.
    final pending = page?.awaitingAdmins ?? 0;
    final withSportpadi = page?.withSportpadi ?? 0;
    return GlassCard(
      padding: const EdgeInsets.all(14),
      onTap: () => context.push('/groups/${widget.groupId}/wallet/withdrawals'),
      child: Row(children: [
        SpIconTile(Icons.fact_check_outlined,
            bg: pending > 0 ? p.orangeTint : p.surface2,
            fg: pending > 0 ? p.orangeInk : p.muted),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TipText(
                earnings
                    ? context.l10n.wallet_withdrawalRequestsEarnings
                    : context.l10n.wallet_withdrawalRequests,
                tip: WalletTips(earnings: earnings).withdrawalRequests,
                style: TextStyle(
                    color: p.ink, fontSize: 14, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(
              pending > 0
                  ? context.l10n.wallet_awaitingApproval2(pending)
                  : withSportpadi > 0
                      ? context.l10n
                          .wallet_waitingForSportpadiCount(withSportpadi)
                      : earnings
                          ? context
                              .l10n.wallet_whoRequestedWhoApprovedOrEarnings
                          : context.l10n.wallet_whoRequestedWhoApprovedOr,
              style: TextStyle(
                  color: pending > 0 ? p.orangeInk : p.muted,
                  fontSize: 11.5,
                  fontWeight: pending > 0 ? FontWeight.w700 : FontWeight.w400),
            ),
            if (pending > 0 && withSportpadi > 0)
              Text(context.l10n.wallet_waitingForSportpadiCount(withSportpadi),
                  style: TextStyle(
                      color: p.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600)),
          ]),
        ),
        const SizedBox(width: 8),
        if (pending > 0) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
                color: p.orange, borderRadius: BorderRadius.circular(999)),
            child: Text('$pending',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 6),
        ],
        Icon(Icons.chevron_right_rounded, color: p.muted, size: 20),
      ]),
    );
  }

  Widget _ledgerSection(WalletOverview o, AppPalette p) {
    final led = ref.watch(walletLedgerProvider(widget.groupId));
    return led.when(
      loading: () => GlassCard(
          child: Center(
              child: Text(context.l10n.wallet_loadingActivity,
                  style: TextStyle(color: p.muted, fontSize: 13)))),
      error: (e, _) => GlassCard(
          child: Center(
              child:
                  Text('$e', style: TextStyle(color: p.muted, fontSize: 13)))),
      data: (entries) {
        if (entries.isEmpty) {
          return GlassCard(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              Text(context.l10n.wallet_noActivityYet,
                  style: TextStyle(color: p.muted, fontSize: 13)),
              const SizedBox(height: 2),
              Text(context.l10n.wallet_ticketPaymentsWillAppearHere2,
                  style: TextStyle(color: p.muted, fontSize: 11.5)),
            ]),
          );
        }
        return SpListCard(children: [
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
              child: Row(children: [
                SpIconTile(
                  e.isCredit
                      ? Icons.south_west_rounded
                      : Icons.north_east_rounded,
                  bg: e.isCredit ? p.accentTint : p.surface2,
                  fg: e.isCredit ? p.greenText : p.muted,
                  size: 38,
                  iconSize: 17,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.description ??
                              e.type?.replaceAll('_', ' ') ??
                              context.l10n.wallet_transaction,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: p.ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w600),
                        ),
                        if (e.createdAt != null)
                          Text(timeAgo(e.createdAt),
                              style: TextStyle(color: p.muted, fontSize: 12)),
                      ]),
                ),
                const SizedBox(width: 8),
                Text(
                  '${e.isCredit ? '+' : '−'}${formatMoney(e.amount, o.currency, o.currencyExponent)}',
                  style: TextStyle(
                      color: e.isCredit ? p.greenText : p.ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w800),
                ),
              ]),
            ),
        ]);
      },
    );
  }
}

/// [child] as is when [value] renders its (scrollable) data branch, else
/// wrapped so the loader / error can still be pulled.
Widget _pullable(AsyncValue<Object?> value, Widget child) => value.maybeWhen(
      data: (_) => child,
      orElse: () => PullableState(child: child),
    );

/// Amount entry for a withdrawal request. Pops with the amount in MINOR units.
class _WithdrawSheet extends StatefulWidget {
  const _WithdrawSheet(
      {required this.policy, required this.currency, required this.exponent});
  final WithdrawalPolicy policy;
  final String currency;
  final int exponent;

  @override
  State<_WithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends State<_WithdrawSheet> {
  final _amount = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int _pow10(int e) {
    var v = 1;
    for (var i = 0; i < e; i++) {
      v *= 10;
    }
    return v;
  }

  void _submit() {
    final v = double.tryParse(_amount.text.trim());
    if (v == null || v <= 0) {
      return setState(() => _error = context.l10n.wallet_enterAnAmount);
    }
    final minor = (v * _pow10(widget.exponent)).round();
    final pol = widget.policy;
    if (minor > pol.cappedWithdrawable) {
      final providerCapped = pol.hasProviderFigure &&
          pol.payableNow < pol.withdrawableMinor &&
          minor <= pol.withdrawableMinor;
      return setState(() => _error = providerCapped
          ? context.l10n.wallet_onlyHasSettledWithSo(
              formatMoney(pol.payableNow, widget.currency, widget.exponent),
              pol.providerLabel)
          : context.l10n.wallet_amountExceedsWhatYouCan);
    }
    Navigator.pop(context, minor);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pol = widget.policy;
    final cur = widget.currency;
    final exp = widget.exponent;
    final tips = WalletTips(
        provider: pol.providerName != null ? pol.providerLabel : null,
        maturationDays: pol.maturationDays,
        periodDays: pol.periodDays);
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SpSheetHeader(
            icon: Icons.account_balance_outlined,
            title: context.l10n.wallet_withdrawToBank,
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: p.surface2, borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              if (pol.hasProviderFigure) ...[
                _kv(context.l10n.wallet_availableAtNow(pol.providerLabel),
                    formatMoney(pol.providerAvailableMinor!, cur, exp), p,
                    tip: tips.availableAtProvider),
                _kv(context.l10n.wallet_maturedOnSportPadi2,
                    formatMoney(pol.withdrawableMinor, cur, exp), p,
                    tip: tips.maturedOnSportPadi),
                if (pol.settlingAtProviderMinor > 0)
                  _kv(context.l10n.wallet_stillSettlingWith(pol.providerLabel),
                      formatMoney(pol.settlingAtProviderMinor, cur, exp), p,
                      tip: tips.settlingAtProvider),
              ] else
                _kv(context.l10n.wallet_availableNow,
                    formatMoney(pol.withdrawableMinor, cur, exp), p,
                    tip: tips.availableToWithdraw),
              if (pol.heldMinor > 0)
                _kv(context.l10n.wallet_maturingDays(pol.maturationDays),
                    formatMoney(pol.heldMinor, cur, exp), p,
                    tip: tips.maturing),
              if (pol.pendingApprovalMinor > 0)
                _kv(context.l10n.wallet_lockedAwaitingApproval,
                    formatMoney(pol.pendingApprovalMinor, cur, exp), p,
                    tip: tips.lockedByApproval),
              if (pol.periodRemainingMinor != null)
                _kv(context.l10n.wallet_leftThisDayPeriod2(pol.periodDays),
                    formatMoney(pol.periodRemainingMinor!, cur, exp), p,
                    tip: tips.leftThisPeriod),
            ]),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: context.l10n.wallet_amount2,
              helperText: tips.withdrawAmount,
              helperMaxLines: 3,
              prefixText: '$cur ',
              errorText: _error,
              suffixIcon: TextButton(
                onPressed: () => setState(() {
                  _amount.text = (pol.cappedWithdrawable / _pow10(exp))
                      .toStringAsFixed(exp);
                  _error = null;
                }),
                child: Text(context.l10n.wallet_max),
              ),
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.wallet_anotherGroupAdminHasTo,
            style: TextStyle(color: p.muted, fontSize: 11.5),
          ),
          const SizedBox(height: 14),
          SpButton(
              label: context.l10n.wallet_requestWithdrawal,
              icon: Icons.arrow_outward_rounded,
              expand: true,
              onTap: _submit),
        ]);
  }

  Widget _kv(String k, String v, AppPalette p, {String? tip}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(
              child: TipText(k,
                  tip: tip, style: TextStyle(color: p.muted, fontSize: 12))),
          Text(v,
              style: TextStyle(
                  color: p.ink, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );
}
