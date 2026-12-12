import 'package:sportpadi_mobile/shared/format/parse.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';

/// A group's settlement (bank) account at a payment provider.
class PaymentAccount {
  const PaymentAccount({
    required this.id,
    required this.provider,
    required this.status,
    required this.payoutEnabled,
    required this.detailsSubmitted,
    required this.isDefault,
    required this.hasProviderAccount,
    this.country,
    this.currency,
    this.holderName,
    this.bankName,
    this.accountLast4,
    this.bankAccountName,
  });
  final String id;
  final String provider; // stripe | paystack | flutterwave
  final String status;
  final bool payoutEnabled;
  final bool detailsSubmitted;
  final bool isDefault;
  final bool hasProviderAccount;
  final String? country;
  final String? currency;
  final String? holderName;
  final String? bankName;
  final String? accountLast4;

  /// The account's name as the bank returned it (the provider's account lookup); null when unknown.
  final String? bankAccountName;

  bool get isStripe => provider == 'stripe';
  String get providerLabel => switch (provider) {
        'stripe' => 'Stripe',
        'paystack' => l10n.common_paystack,
        'flutterwave' => l10n.common_flutterwave,
        _ => provider,
      };

  factory PaymentAccount.fromJson(Map<String, dynamic> j) => PaymentAccount(
        id: (j['id'] ?? '') as String,
        provider: parseStr(j['provider']) ?? '',
        status: parseStr(j['status']) ?? '',
        payoutEnabled: j['payoutEnabled'] == true,
        detailsSubmitted: j['detailsSubmitted'] == true,
        isDefault: j['isDefault'] == true,
        hasProviderAccount: j['hasProviderAccount'] == true,
        country: parseStr(j['country']),
        currency: parseStr(j['currency']),
        holderName: parseStr(j['holderName']),
        bankName: parseStr(j['bankName']),
        accountLast4: parseStr(j['accountLast4']),
        bankAccountName: parseStr(j['bankAccountName']),
      );
}

/// A single onboarding requirement the provider is waiting on ("Photo ID").
class OnboardingItem {
  const OnboardingItem({required this.key, required this.label});
  final String key;
  final String label;
  factory OnboardingItem.fromJson(Map<String, dynamic> j) => OnboardingItem(
        key: parseStr(j['key']) ?? '',
        label: parseStr(j['label']) ?? '',
      );
}

/// Where the organizer is in provider onboarding.
class OnboardingProgress {
  const OnboardingProgress({
    required this.step,
    required this.actionNeeded,
    required this.due,
    required this.pending,
    this.disabledReason,
    this.onboardingUrl,
    this.walletStatus,
  });
  final String
      step; // provide_details | verify_identity | under_review | ready | rejected
  final bool actionNeeded;
  final List<OnboardingItem> due;
  final List<OnboardingItem> pending;
  final String? disabledReason;
  final String? onboardingUrl;
  final String? walletStatus;

  factory OnboardingProgress.fromJson(Map<String, dynamic> j) {
    final prog = j['progress'] is Map
        ? Map<String, dynamic>.from(j['progress'] as Map)
        : <String, dynamic>{};
    List<OnboardingItem> items(dynamic v) => v is List
        ? [
            for (final x in v)
              OnboardingItem.fromJson(Map<String, dynamic>.from(x as Map)),
          ]
        : const [];
    return OnboardingProgress(
      step: parseStr(prog['step']) ?? 'provide_details',
      actionNeeded: prog['actionNeeded'] == true,
      due: items(prog['due']),
      pending: items(prog['pending']),
      disabledReason: parseStr(prog['disabledReason']),
      onboardingUrl: parseStr(j['onboardingUrl']),
      walletStatus: parseStr(j['walletStatus']),
    );
  }
}

/// Withdrawal rules + what's withdrawable right now.
class WithdrawalPolicy {
  const WithdrawalPolicy({
    required this.maturationDays,
    required this.heldMinor,
    this.pendingApprovalMinor = 0,
    required this.withdrawableMinor,
    required this.payoutDays,
    required this.payoutDayAllowedToday,
    required this.periodDays,
    required this.periodCapMinor,
    required this.periodUsedMinor,
    required this.withdrawalsEnabled,
    required this.availableBalance,
    required this.settledToBankMinor,
    this.nextPayoutDate,
    this.periodRemainingMinor,
    this.providerName,
    this.providerAvailableMinor,
    this.payableNowMinor,
    this.settlingAtProviderMinor = 0,
    this.disputedMinor = 0,
    this.ownerReviewPendingMinor = 0,
    this.sellerModel,
    this.payoutTrigger,
    this.blockedReason,
    this.blockedUntil,
    this.frozenCanWithdraw = false,
    this.bankChange,
    this.wording,
    this.nextPayoutAt,
    this.nextPayoutMinor,
    this.payoutState,
    this.payoutStateReason,
    this.openPayout,
    this.payoutMinimumMinor,
  });
  final int maturationDays;
  final int heldMinor;

  /// Locked by requests still awaiting approval (not yet debited).
  final int pendingApprovalMinor;
  final int withdrawableMinor;
  final List<int> payoutDays;
  final bool payoutDayAllowedToday;
  final DateTime? nextPayoutDate;
  final int periodDays;
  final int periodCapMinor;
  final int periodUsedMinor;
  final int? periodRemainingMinor;
  final bool withdrawalsEnabled;
  final int availableBalance;
  final int settledToBankMinor;

  /// Payment provider powering this wallet (`stripe`, `paystack`, `flutterwave`).
  final String? providerName;

  /// What the provider reports as settled and payable right now (null = unknown).
  final int? providerAvailableMinor;

  /// min(withdrawable on SportPadi, provider-available). Null when the server
  /// didn't send it (older API) — falls back to [withdrawableMinor].
  final int? payableNowMinor;

  /// Matured on SportPadi but still settling with the provider.
  final int settlingAtProviderMinor;

  // ── Payments Phase 1 (docs/wiki/api.md "Payments — Phase 1"). Every one of
  // these is absent on an older server and may carry a value this build does
  // not know: absent or unknown reads as today's screen.

  /// Held by open disputes (a buyer disputed a payment with their bank).
  /// Already taken off [withdrawableMinor] and [payableNowMinor].
  final int disputedMinor;

  /// Waiting for SportPadi's review — PART of [pendingApprovalMinor], never
  /// a second sum.
  final int ownerReviewPendingMinor;

  /// `organiser` | `platform` (who sells: the group, or SportPadi).
  final String? sellerModel;

  /// `request` | `schedule` — `schedule` = SportPadi pays out on its own.
  final String? payoutTrigger;

  /// `scheduled_payouts` | `bank_change_freeze` | `payouts_unavailable` |
  /// `owner_review` | null — the first that holds, in that order.
  final String? blockedReason;

  /// End of the freeze after a change of payout account.
  final DateTime? blockedUntil;

  /// A frozen wallet (plan without payments) that may still be paid what was
  /// released: keep the payout control.
  final bool frozenCanWithdraw;

  /// A change of payout account waiting for a second admin.
  final BankChange? bankChange;

  // ── Payments Phase 2A (api.md "Payments — Phase 2A: supplier payouts").
  // Absent on an older server: absent reads as today's screen.

  /// `wallet` | `earnings` — the server's one Earnings rule (`walletWording`).
  /// The app never works it out itself.
  final String? wording;

  /// The next payout slot (only while the run is on, for an Earnings group).
  final DateTime? nextPayoutAt;

  /// What the next run would send (the server's figure; null with the run off).
  final int? nextPayoutMinor;

  /// `scheduled` | `in_review` | `delayed` | `on_hold` | `bank_problem` |
  /// `carried` | `no_account` | `in_debt` | `paused` | `bank_change_pause`;
  /// null for a group that asks for its payouts. Its precedence is the
  /// server's; the app shows the state it is given.
  final String? payoutState;

  /// SportPadi's reason, only for `on_hold` (null for the legacy pause).
  final String? payoutStateReason;

  /// The payout being prepared or sent right now, if any.
  final OpenPayout? openPayout;

  /// The least SportPadi sends in one payout, in this wallet's currency (the
  /// server's `PAYOUT_MINIMUM_MINOR`: NGN 100000 = ₦1,000); null = none, or
  /// an older server. Added 2026-12-05 (2A step 6).
  final int? payoutMinimumMinor;

  /// The server said this group is paid automatically: the Earnings words.
  bool get earnings => wording == 'earnings';

  /// Payouts are made by SportPadi on a schedule: no withdraw action at all.
  bool get payoutsAutomatic =>
      payoutTrigger == 'schedule' || blockedReason == 'scheduled_payouts';

  /// Paused after a change of payout account, until [blockedUntil].
  DateTime? get frozenUntil =>
      blockedReason == 'bank_change_freeze' ? blockedUntil : null;

  /// The provider cannot pay now (SportPadi is arranging it); nothing is
  /// "settling" then.
  bool get payoutsUnavailable => blockedReason == 'payouts_unavailable';

  bool get hasProviderFigure => providerAvailableMinor != null;

  String get providerLabel {
    switch (providerName) {
      case 'stripe':
        return 'Stripe';
      case 'paystack':
        return l10n.common_paystack;
      case 'flutterwave':
        return l10n.common_flutterwave;
      default:
        return 'your payment provider';
    }
  }

  /// Payable right now: matured on SportPadi, capped by what the provider has settled.
  int get payableNow => payableNowMinor ?? withdrawableMinor;

  /// Withdrawable after the per-period cap and the provider's settled balance.
  int get cappedWithdrawable {
    final r = periodRemainingMinor;
    final base = payableNow;
    return r != null && r < base ? r : base;
  }

  bool get dayBlocked => !payoutDayAllowedToday && payoutDays.isNotEmpty;

  factory WithdrawalPolicy.fromJson(Map<String, dynamic> j) => WithdrawalPolicy(
        maturationDays: parseInt(j['maturationDays']) ?? 0,
        heldMinor: parseInt(j['heldMinor']) ?? 0,
        pendingApprovalMinor: parseInt(j['pendingApprovalMinor']) ?? 0,
        withdrawableMinor: parseInt(j['withdrawableMinor']) ?? 0,
        payoutDays: j['payoutDays'] is List
            ? [for (final d in j['payoutDays'] as List) parseInt(d) ?? 0]
            : const [],
        payoutDayAllowedToday: j['payoutDayAllowedToday'] != false,
        nextPayoutDate: parseDate(j['nextPayoutDate']),
        periodDays: parseInt(j['periodDays']) ?? 0,
        periodCapMinor: parseInt(j['periodCapMinor']) ?? 0,
        periodUsedMinor: parseInt(j['periodUsedMinor']) ?? 0,
        periodRemainingMinor: parseInt(j['periodRemainingMinor']),
        withdrawalsEnabled: j['withdrawalsEnabled'] != false,
        availableBalance: parseInt(j['availableBalance']) ?? 0,
        settledToBankMinor: parseInt(j['settledToBankMinor']) ?? 0,
        providerName: parseStr(j['providerName']),
        providerAvailableMinor: parseInt(j['providerAvailableMinor']),
        payableNowMinor: parseInt(j['payableNowMinor']),
        settlingAtProviderMinor: parseInt(j['settlingAtProviderMinor']) ?? 0,
        disputedMinor: parseInt(j['disputedMinor']) ?? 0,
        ownerReviewPendingMinor: parseInt(j['ownerReviewPendingMinor']) ?? 0,
        sellerModel: parseStr(j['sellerModel']),
        payoutTrigger: parseStr(j['payoutTrigger']),
        blockedReason: parseStr(j['blockedReason']),
        blockedUntil: parseDate(j['blockedUntil']),
        frozenCanWithdraw: j['frozenCanWithdraw'] == true,
        bankChange: BankChange.fromJson(j['bankChange']),
        wording: parseStr(j['wording']),
        nextPayoutAt: parseDate(j['nextPayoutAt']),
        nextPayoutMinor: parseInt(j['nextPayoutMinor']),
        payoutState: parseStr(j['payoutState']),
        payoutStateReason: parseStr(j['payoutStateReason']),
        openPayout: OpenPayout.fromJson(j['openPayout']),
        payoutMinimumMinor: parseInt(j['payoutMinimumMinor']),
      );
}

/// `withdrawalPolicy.openPayout` — the newest waiting / sending payout.
class OpenPayout {
  const OpenPayout(
      {required this.id,
      required this.reference,
      this.waitingFor,
      this.createdAt});
  final String id;
  final String reference;

  /// `review` | `freeze` | `funding` | `owner_hold` | `bank_problem` |
  /// `account`, or null (the next tick sends it).
  final String? waitingFor;
  final DateTime? createdAt;

  static OpenPayout? fromJson(dynamic v) {
    if (v is! Map) return null;
    final id = parseStr(v['id']);
    if (id == null) return null;
    return OpenPayout(
      id: id,
      reference: parseStr(v['reference']) ?? '',
      waitingFor: parseStr(v['waitingFor']),
      createdAt: parseDate(v['createdAt']),
    );
  }
}

/// A change of payout account another admin must confirm (`policy.bankChange`).
class BankChange {
  const BankChange({
    required this.changeId,
    required this.requestedByName,
    required this.canDecide,
    this.requestedById,
    this.bankName,
    this.accountLast4,
    this.holderName,
    this.bankAccountName,
    this.nameMismatch = false,
    this.changes = const [],
    this.holderEmail,
    this.requestedAt,
    this.expiresAt,
  });
  final String changeId;
  final String requestedByName;

  /// Who asked: tells the requester apart from an admin made admin since, who may not confirm either.
  final String? requestedById;

  /// The viewer is not the admin who asked and was an admin already when it was asked for: Confirm / Reject are theirs.
  final bool canDecide;
  final String? bankName;
  final String? accountLast4;

  /// The holder name the admin typed for the new account.
  final String? holderName;

  /// The account's name as the bank returned it; null when the provider gave none.
  final String? bankAccountName;

  /// Both names are known and differ: the admin deciding is told to look twice (a prompt, not a verdict).
  final bool nameMismatch;

  /// What the change changes: `destination` and / or `holderName`, `holderEmail`, `holderPhone`.
  final List<String> changes;

  /// The new contact e-mail, only when [changes] names it.
  final String? holderEmail;
  final DateTime? requestedAt;
  final DateTime? expiresAt;

  /// Rows written before the change list existed changed the destination.
  bool get changesDestination =>
      changes.isEmpty || changes.contains('destination');

  static BankChange? fromJson(dynamic v) {
    if (v is! Map) return null;
    final id = parseStr(v['changeId']);
    if (id == null) return null;
    final by = v['requestedBy'];
    return BankChange(
      changeId: id,
      requestedByName: (by is Map ? parseStr(by['displayName']) : null) ??
          l10n.common_unknown,
      canDecide: v['canDecide'] == true,
      requestedById: by is Map ? parseStr(by['userId']) : null,
      bankName: parseStr(v['bankName']),
      accountLast4: parseStr(v['accountLast4']),
      holderName: parseStr(v['holderName']),
      bankAccountName: parseStr(v['bankAccountName']),
      nameMismatch: v['nameMismatch'] == true,
      changes: parseStrList(v['changes']),
      holderEmail: parseStr(v['holderEmail']),
      requestedAt: parseDate(v['requestedAt']),
      expiresAt: parseDate(v['expiresAt']),
    );
  }
}

/// Everything the wallet screen needs, in one call.
class WalletOverview {
  const WalletOverview({
    required this.exists,
    required this.status,
    required this.currency,
    required this.currencyExponent,
    required this.testMode,
    required this.availableBalance,
    required this.accounts,
    required this.walletAllowed,
    this.hasPrimaryCard = true,
    required this.collectedMinor,
    required this.ticketCount,
    this.policy,
    this.progress,
    this.holdsFunds,
    this.wording,
    this.payoutTrigger,
  });
  final bool exists;
  final String? status; // pending | active | frozen | closed …
  final String currency;
  final int currencyExponent;
  final bool testMode;
  final int availableBalance;
  final List<PaymentAccount> accounts;
  final bool walletAllowed;
  final bool hasPrimaryCard; // a primary card backs plan renewals
  final int collectedMinor;
  final int ticketCount;
  final WithdrawalPolicy? policy;
  final OnboardingProgress? progress;

  /// Does SportPadi hold this group's money (ledger balance, maturation,
  /// in-app withdrawals)? The server decides per provider (Stripe and
  /// Paystack yes; Flutterwave settles to the bank itself). The REST overview
  /// sends it inside `policy`, not on `wallet` (see [WalletOverview.fromJson]).
  final bool? holdsFunds;

  /// `wallet` | `earnings` from `groupWallet.get` (2A §4.5 R4), before the
  /// policy is read; null on an older server.
  final String? wording;

  /// `request` | `schedule` — the same call's effective trigger.
  final String? payoutTrigger;

  /// The server's Earnings answer — the wallet's, else the policy's (both are
  /// the same rule on the server, `walletWording`). Anything else, a missing
  /// field from an older server included, is today's Wallet screen.
  bool get earnings => (wording ?? policy?.wording) == 'earnings';

  bool get isActive => status == 'active';
  bool get isFrozen => status == 'frozen';
  bool get viewable => exists && (isActive || isFrozen);
  bool get planGated => !walletAllowed;
  bool get paused => isFrozen || (planGated && viewable);

  /// The one settlement bank the group's money goes to.
  PaymentAccount? get settlementAccount {
    for (final a in accounts) {
      if (a.isDefault && a.status != 'disabled') return a;
    }
    for (final a in accounts) {
      if (a.status != 'disabled') return a;
    }
    return null;
  }

  /// The app drives this group's payouts (balance, Withdraw, the payout
  /// lines). The name is historical: Paystack groups are held too, and keep
  /// Withdraw (D32). The server's flag wins; the provider table below is only
  /// for a server that sends no flag at all, and matches the server's.
  bool get isStripe =>
      holdsFunds ??
      const {'stripe', 'paystack'}.contains(settlementAccount?.provider);

  factory WalletOverview.fromJson(Map<String, dynamic> j) {
    final w = j['wallet'] is Map
        ? Map<String, dynamic>.from(j['wallet'] as Map)
        : null;
    final summary = j['summary'] is Map
        ? Map<String, dynamic>.from(j['summary'] as Map)
        : const <String, dynamic>{};
    final accts = w?['paymentAccounts'] is List
        ? [
            for (final a in w!['paymentAccounts'] as List)
              PaymentAccount.fromJson(Map<String, dynamic>.from(a as Map)),
          ]
        : <PaymentAccount>[];
    // The REST `wallet` object is built by hand and has no `holdsFunds`; the
    // withdrawal policy carries the server's answer (`policy.holdsFunds`).
    // Reading only `wallet` made every Paystack group look "settled straight
    // to your bank": no Withdraw, and none of the payout lines.
    final pol = j['policy'] is Map ? j['policy'] as Map : null;
    return WalletOverview(
      exists: w != null,
      status: parseStr(w?['status']),
      holdsFunds: w?['holdsFunds'] is bool
          ? w!['holdsFunds'] as bool
          : pol?['holdsFunds'] is bool
              ? pol!['holdsFunds'] as bool
              : null,
      currency: parseStr(w?['currency']) ?? parseStr(summary['currency']) ?? '',
      currencyExponent: parseInt(w?['currencyExponent']) ??
          parseInt(summary['currencyExponent']) ??
          2,
      testMode: parseStr(w?['accountMode']) == 'test',
      availableBalance: parseInt(w?['availableBalance']) ?? 0,
      accounts: accts,
      walletAllowed: j['walletAllowed'] == true,
      hasPrimaryCard: j['hasPrimaryCard'] == true,
      collectedMinor: parseInt(summary['collected']) ?? 0,
      ticketCount: parseInt(summary['count']) ?? 0,
      policy: j['policy'] is Map
          ? WithdrawalPolicy.fromJson(
              Map<String, dynamic>.from(j['policy'] as Map))
          : null,
      progress: j['progress'] is Map
          ? OnboardingProgress.fromJson(
              Map<String, dynamic>.from(j['progress'] as Map))
          : null,
      wording: parseStr(w?['wording']),
      payoutTrigger: parseStr(w?['payoutTrigger']),
    );
  }
}

class Person {
  const Person(
      {required this.id, this.displayName, this.username, this.avatarUrl});
  final String id;
  final String? displayName;
  final String? username;
  final String? avatarUrl;
  String get name => displayName ?? username ?? l10n.common_unknown;
  static Person? fromJson(dynamic j) => j is Map
      ? Person(
          id: parseStr(j['userId']) ?? parseStr(j['id']) ?? '',
          displayName: parseStr(j['displayName']),
          username: parseStr(j['username']),
          avatarUrl: parseStr(j['avatarUrl']),
        )
      : null;
}

class WithdrawalApproval {
  const WithdrawalApproval(
      {required this.decision,
      required this.approverId,
      this.approver,
      this.note,
      this.createdAt});
  final String decision; // approved | rejected
  final String approverId;
  final Person? approver;
  final String? note;
  final DateTime? createdAt;
  factory WithdrawalApproval.fromJson(Map<String, dynamic> j) =>
      WithdrawalApproval(
        decision: parseStr(j['decision']) ?? '',
        approverId: parseStr(j['approverId']) ?? '',
        approver: Person.fromJson(j['approver']),
        note: parseStr(j['note']),
        createdAt: parseDate(j['createdAt']),
      );
}

class WithdrawalEvent {
  const WithdrawalEvent(
      {required this.type, this.actor, this.note, this.createdAt});
  final String type;
  final Person? actor;
  final String? note;
  final DateTime? createdAt;
  factory WithdrawalEvent.fromJson(Map<String, dynamic> j) => WithdrawalEvent(
        type: parseStr(j['type']) ?? '',
        actor: Person.fromJson(j['actor']),
        note: parseStr(j['note']),
        createdAt: parseDate(j['createdAt']),
      );
}

class Withdrawal {
  const Withdrawal({
    required this.id,
    required this.amount,
    required this.fees,
    required this.netAmount,
    required this.currency,
    required this.currencyExponent,
    required this.status,
    required this.reference,
    required this.requestedById,
    required this.approvals,
    required this.events,
    this.requestedBy,
    this.reason,
    this.createdAt,
    this.resolvedAt,
    this.ownerReview,
    this.ownerReviewNote,
    this.destination,
    this.cancelReason,
    this.attention,
    this.origin,
    this.supplierPayoutId,
    this.supplierPayoutReference,
  });
  final String id;
  final int amount;
  final int fees;
  final int netAmount;
  final String currency;
  final int currencyExponent;
  final String
      status; // pending_approval | approved | rejected | processing | paid | failed | cancelled
  final String reference;
  final String requestedById;
  final Person? requestedBy;
  final String? reason;
  final List<WithdrawalApproval> approvals;
  final List<WithdrawalEvent> events;
  final DateTime? createdAt;
  final DateTime? resolvedAt;

  // ── Payments Phase 1 (api.md "Payments — Phase 1"); null on older servers.

  /// SportPadi's review: `pending` | `approved` | `rejected`. Means something
  /// only while the payout can still be sent — a row the group rejected or a
  /// bank change cancelled keeps `pending` (see [sportpadiReviewing]).
  final String? ownerReview;

  /// SportPadi's note on a rejection.
  final String? ownerReviewNote;

  /// The account this payout was made for (older rows: the account now).
  final WithdrawalDestination? destination;

  /// Why a `cancelled` row was cancelled: `bank_change` | `not_processed`.
  final String? cancelReason;

  /// A `processing` row being checked with the provider: `outcome_unknown` |
  /// `otp`.
  final String? attention;

  // ── Payments Phase 2A: `request` | `schedule`. A scheduled transfer has no
  // requester ([requestedById] reads '') and nothing to approve or reject.
  final String? origin;
  final String? supplierPayoutId;
  final String? supplierPayoutReference;

  bool get scheduled => origin == 'schedule';

  bool get pendingApproval => status == 'pending_approval';

  /// Still payable — the only time [ownerReview] means anything.
  bool get live => status == 'pending_approval' || status == 'approved';

  /// Waiting for SportPadi's review before it is sent.
  bool get sportpadiReviewing => live && ownerReview == 'pending';

  /// The group's own side is done: a sole admin's auto-approval, or an
  /// approval by an admin other than the requester. SportPadi's decision is an
  /// event, never an approval.
  bool get groupApproved =>
      events.any((e) => e.type == 'auto_approved') ||
      approvals.any(
          (a) => a.decision == 'approved' && a.approverId != requestedById);

  /// Nothing left for an admin to do: it waits only for SportPadi.
  bool get waitsOnlyForSportpadi => sportpadiReviewing && groupApproved;

  factory Withdrawal.fromJson(Map<String, dynamic> j) => Withdrawal(
        id: (j['id'] ?? '') as String,
        amount: parseInt(j['amount']) ?? 0,
        fees: parseInt(j['fees']) ?? 0,
        netAmount: parseInt(j['netAmount']) ?? 0,
        currency: parseStr(j['currency']) ?? '',
        currencyExponent: parseInt(j['currencyExponent']) ?? 2,
        status: parseStr(j['status']) ?? '',
        reference: parseStr(j['reference']) ?? '',
        requestedById: parseStr(j['requestedById']) ?? '',
        requestedBy: Person.fromJson(j['requestedBy']),
        reason: parseStr(j['reason']),
        approvals: j['approvals'] is List
            ? [
                for (final a in j['approvals'] as List)
                  WithdrawalApproval.fromJson(
                      Map<String, dynamic>.from(a as Map)),
              ]
            : const [],
        events: j['events'] is List
            ? [
                for (final e in j['events'] as List)
                  WithdrawalEvent.fromJson(Map<String, dynamic>.from(e as Map)),
              ]
            : const [],
        createdAt: parseDate(j['createdAt']),
        resolvedAt: parseDate(j['resolvedAt']),
        ownerReview: parseStr(j['ownerReview']),
        ownerReviewNote: parseStr(j['ownerReviewNote']),
        destination: WithdrawalDestination.fromJson(j['destination']) ??
            WithdrawalDestination.fromJson(j['paymentAccount']),
        cancelReason: parseStr(j['cancelReason']),
        attention: parseStr(j['attention']),
        origin: parseStr(j['origin']),
        supplierPayoutId: parseStr(j['supplierPayoutId']),
        supplierPayoutReference: parseStr(j['supplierPayoutReference']),
      );
}

/// Where a payout goes: provider, bank, last 4 digits — and, since the end of
/// Phase 1, the name the bank returned for the account and whether it
/// disagrees with the name typed for it (security review M3).
class WithdrawalDestination {
  const WithdrawalDestination(
      {required this.provider,
      this.bankName,
      this.accountLast4,
      this.bankAccountName,
      this.nameMismatch = false});
  final String provider;
  final String? bankName;
  final String? accountLast4;

  /// The account's name as the bank returned it; null when the provider gave
  /// none (Stripe), or from a server / a `paymentAccount` without it.
  final String? bankAccountName;

  /// Both names are known and do not match: whoever approves looks twice.
  final bool nameMismatch;

  String get providerLabel => switch (provider) {
        'stripe' => 'Stripe',
        'paystack' => l10n.common_paystack,
        'flutterwave' => l10n.common_flutterwave,
        _ => provider,
      };

  /// "Paystack · GTBank •••• 1234"
  String get label => [
        providerLabel,
        if (bankName != null) bankName!,
        if (accountLast4 != null) '•••• $accountLast4',
      ].join(' · ');

  static WithdrawalDestination? fromJson(dynamic v) {
    if (v is! Map) return null;
    final provider = parseStr(v['provider']);
    if (provider == null) return null;
    return WithdrawalDestination(
      provider: provider,
      bankName: parseStr(v['bankName']),
      accountLast4: parseStr(v['accountLast4']),
      bankAccountName: parseStr(v['bankAccountName']),
      nameMismatch: v['nameMismatch'] == true,
    );
  }
}

class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.direction,
    required this.amount,
    this.description,
    this.type,
    this.reference,
    this.createdAt,
  });
  final String id;
  final String direction; // credit | debit
  final int amount;
  final String? description;
  final String? type;
  final String? reference;
  final DateTime? createdAt;
  bool get isCredit => direction == 'credit';

  factory LedgerEntry.fromJson(Map<String, dynamic> j) {
    final tx = j['transaction'] is Map
        ? Map<String, dynamic>.from(j['transaction'] as Map)
        : const <String, dynamic>{};
    return LedgerEntry(
      id: (j['id'] ?? '') as String,
      direction: parseStr(j['direction']) ?? 'credit',
      amount: parseInt(j['amount']) ?? 0,
      description: parseStr(tx['description']),
      type: parseStr(tx['type']),
      reference: parseStr(tx['reference']),
      createdAt: parseDate(j['createdAt']),
    );
  }
}

/// Withdrawal list + who is looking (to tell "yours" from "approvable").
class WithdrawalsPage {
  const WithdrawalsPage({required this.viewerId, required this.withdrawals});
  final String? viewerId;
  final List<Withdrawal> withdrawals;
  List<Withdrawal> get pending =>
      withdrawals.where((w) => w.pendingApproval).toList();

  /// What an admin can act on: awaiting approval, less what waits only for
  /// SportPadi (the web's tile and approvals header count the same way).
  int get awaitingAdmins => withdrawals
      .where((w) => w.pendingApproval && !w.waitsOnlyForSportpadi)
      .length;

  /// Approved by the group, waiting only for SportPadi's review.
  int get withSportpadi =>
      withdrawals.where((w) => w.waitsOnlyForSportpadi).length;

  factory WithdrawalsPage.fromJson(Map<String, dynamic> j) => WithdrawalsPage(
        viewerId: parseStr(j['viewerId']),
        withdrawals: j['withdrawals'] is List
            ? [
                for (final w in j['withdrawals'] as List)
                  Withdrawal.fromJson(Map<String, dynamic>.from(w as Map)),
              ]
            : const [],
      );
}

/// Who pays the fees on the group's tickets, fines and tournament entry fees.
/// Chosen once by the group ('buyer' until then); only support can reset it.
class FeeSetting {
  const FeeSetting({
    required this.bearer,
    required this.chosen,
    required this.currency,
    required this.currencyExponent,
    required this.examplePrice,
    required this.buyerPaysIfBuyer,
    required this.groupGetsIfBuyer,
    required this.buyerPaysIfGroup,
    required this.groupGetsIfGroup,
    required this.supportEmail,
    this.setAt,
  });
  final String bearer; // buyer | group
  final bool chosen;
  final DateTime? setAt;
  final String currency;
  final int currencyExponent;
  final int examplePrice;
  final int buyerPaysIfBuyer;
  final int groupGetsIfBuyer;
  final int buyerPaysIfGroup;
  final int groupGetsIfGroup;
  final String supportEmail;

  bool get groupPays => bearer == 'group';

  factory FeeSetting.fromJson(Map<String, dynamic> j) {
    final ex = j['example'] is Map
        ? Map<String, dynamic>.from(j['example'] as Map)
        : const <String, dynamic>{};
    Map<String, dynamic> side(String k) => ex[k] is Map
        ? Map<String, dynamic>.from(ex[k] as Map)
        : const <String, dynamic>{};
    final b = side('buyer'), g = side('group');
    return FeeSetting(
      bearer: parseStr(j['bearer']) == 'group' ? 'group' : 'buyer',
      chosen: j['chosen'] == true,
      setAt: parseDate(j['setAt']),
      currency: parseStr(j['currency']) ?? '',
      currencyExponent: parseInt(j['currencyExponent']) ?? 2,
      examplePrice: parseInt(ex['price']) ?? 0,
      buyerPaysIfBuyer: parseInt(b['buyerPays']) ?? 0,
      groupGetsIfBuyer: parseInt(b['groupReceives']) ?? 0,
      buyerPaysIfGroup: parseInt(g['buyerPays']) ?? 0,
      groupGetsIfGroup: parseInt(g['groupReceives']) ?? 0,
      supportEmail: parseStr(j['supportEmail']) ?? 'support@sportpadi.com',
    );
  }
}

/// "Buyers pay X · you receive Y" for a price, as checkout will split it.
class FeeQuote {
  const FeeQuote({
    required this.bearer,
    required this.priceMinor,
    required this.buyerPaysMinor,
    required this.groupReceivesMinor,
    required this.tooLow,
  });
  final String bearer;
  final int priceMinor;
  final int buyerPaysMinor;
  final int groupReceivesMinor;
  final bool tooLow;

  factory FeeQuote.fromJson(Map<String, dynamic> j) => FeeQuote(
        bearer: parseStr(j['bearer']) == 'group' ? 'group' : 'buyer',
        priceMinor: parseInt(j['priceMinor']) ?? 0,
        buyerPaysMinor: parseInt(j['buyerPaysMinor']) ?? 0,
        groupReceivesMinor: parseInt(j['groupReceivesMinor']) ?? 0,
        tooLow: j['tooLow'] == true,
      );
}

// ── Payments Phase 2A: SportPadi's payouts to a group it pays automatically
// (REST `…/wallet?view=payouts` / `view=payout&id=`; api.md "Payments —
// Phase 2A: supplier payouts"). Money is the server's, never computed here.

/// The bank a payout was made for — the snapshot (bank and last four only).
class PayoutDestination {
  const PayoutDestination(
      {this.bankName,
      this.accountLast4,
      this.bankAccountName,
      this.nameMismatch = false});
  final String? bankName;
  final String? accountLast4;
  final String? bankAccountName;
  final bool nameMismatch;

  static PayoutDestination fromJson(dynamic v) => v is Map
      ? PayoutDestination(
          bankName: parseStr(v['bankName']),
          accountLast4: parseStr(v['accountLast4']),
          bankAccountName: parseStr(v['bankAccountName']),
          nameMismatch: v['nameMismatch'] == true,
        )
      : const PayoutDestination();
}

/// One supplier payout (`GroupPayoutRow`).
class SupplierPayout {
  const SupplierPayout({
    required this.id,
    required this.reference,
    required this.state,
    required this.outcome,
    required this.currency,
    required this.currencyExponent,
    required this.destination,
    required this.createdAtRaw,
    this.waitingFor,
    this.amountMinor,
    this.feesMinor,
    this.netMinor,
    this.transfers,
    this.createdAt,
    this.sentAt,
    this.cancelReason,
  });
  final String id;
  final String reference;

  /// `waiting` | `sending` | `sent` | `cancelled`.
  final String state;

  /// `paid` | `sending` | `confirming` | `failed` | `partly_failed` |
  /// `cancelled` | `waiting` — "Paid" only when the server says `paid`.
  final String outcome;
  final String? waitingFor;
  final int? amountMinor;
  final int? feesMinor;

  /// Null until sent.
  final int? netMinor;
  final String currency;
  final int currencyExponent;

  /// How many transfers (null before any).
  final int? transfers;
  final DateTime? createdAt;

  /// The row's `createdAt` exactly as the server sent it: the next page's
  /// cursor (api.md: the last row's ISO time).
  final String createdAtRaw;
  final DateTime? sentAt;
  final PayoutDestination destination;

  /// `bank_change` | `nothing_due` | `below_minimum` | `owner_rejected` |
  /// `pilot_undone`, or null.
  final String? cancelReason;

  factory SupplierPayout.fromJson(Map<String, dynamic> j) => SupplierPayout(
        id: parseStr(j['id']) ?? '',
        reference: parseStr(j['reference']) ?? '',
        state: parseStr(j['state']) ?? '',
        outcome: parseStr(j['outcome']) ?? 'waiting',
        waitingFor: parseStr(j['waitingFor']),
        amountMinor: parseInt(j['amountMinor']),
        feesMinor: parseInt(j['feesMinor']),
        netMinor: parseInt(j['netMinor']),
        currency: parseStr(j['currency']) ?? '',
        currencyExponent: parseInt(j['currencyExponent']) ?? 2,
        transfers: j['transfers'] is List
            ? (j['transfers'] as List).length
            : parseInt(j['transfers']) ?? parseInt(j['transferCount']),
        createdAt: parseDate(j['createdAt']),
        createdAtRaw: parseStr(j['createdAt']) ?? '',
        sentAt: parseDate(j['sentAt']),
        destination: PayoutDestination.fromJson(j['destination']),
        cancelReason: parseStr(j['cancelReason']),
      );
}

/// One line of a payout's statement (`PayoutItemLine`): signed — plus adds,
/// minus takes off. [label] is whitelisted by the server (never a buyer's
/// name or contact).
class PayoutItem {
  const PayoutItem({
    required this.seq,
    required this.kind,
    required this.amountMinor,
    this.label,
    this.occurredAt,
  });
  final int seq;

  /// `brought_forward` | `sale` | `refund` | `returned` | `other` |
  /// `dispute_held` | `transfer_fee` | `set_off` | `retention` | `tax`.
  final String kind;
  final int amountMinor;
  final String? label;
  final DateTime? occurredAt;

  factory PayoutItem.fromJson(Map<String, dynamic> j) => PayoutItem(
        seq: parseInt(j['seq']) ?? 0,
        kind: parseStr(j['kind']) ?? 'other',
        amountMinor: parseInt(j['amountMinor']) ?? 0,
        label: parseStr(j['label']),
        occurredAt: parseDate(j['occurredAt']),
      );
}

/// One bank transfer of a payout (`group_withdrawals` status).
class PayoutTransfer {
  const PayoutTransfer({
    required this.id,
    required this.reference,
    required this.status,
    this.amountMinor,
    this.feesMinor,
    this.netMinor,
  });
  final String id;
  final String reference;
  final String status;
  final int? amountMinor;
  final int? feesMinor;
  final int? netMinor;

  factory PayoutTransfer.fromJson(Map<String, dynamic> j) => PayoutTransfer(
        id: parseStr(j['id']) ?? '',
        reference: parseStr(j['reference']) ?? '',
        status: parseStr(j['status']) ?? '',
        amountMinor: parseInt(j['amountMinor']),
        feesMinor: parseInt(j['feesMinor']),
        netMinor: parseInt(j['netMinor']),
      );
}

/// A payout with what it paid for (`view=payout&id=`).
class PayoutDetail {
  const PayoutDetail(
      {required this.payout, required this.items, required this.transfers});
  final SupplierPayout payout;
  final List<PayoutItem> items;
  final List<PayoutTransfer> transfers;

  factory PayoutDetail.fromJson(Map<String, dynamic> j) => PayoutDetail(
        payout: SupplierPayout.fromJson(j),
        items: j['items'] is List
            ? [
                for (final x in j['items'] as List)
                  PayoutItem.fromJson(Map<String, dynamic>.from(x as Map)),
              ]
            : const [],
        transfers: j['transfers'] is List
            ? [
                for (final x in j['transfers'] as List)
                  PayoutTransfer.fromJson(Map<String, dynamic>.from(x as Map)),
              ]
            : const [],
      );
}
