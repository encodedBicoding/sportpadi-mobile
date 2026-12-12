import 'package:intl/intl.dart';

import 'package:sportpadi_mobile/core/i18n/date_locale.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';
import 'package:sportpadi_mobile/data/payments/payment_models.dart'
    show formatMoney;
import 'package:sportpadi_mobile/data/wallet/wallet_models.dart';
import 'package:sportpadi_mobile/shared/format/instant.dart' show inZone;

/// Payments Phase 2A (D31 "Earnings"; spec §4.5, §4.6, §7.3): what the app
/// shows a group SportPadi pays automatically — the Dart twin of the web's
/// `apps/web/src/lib/earnings.ts`. Pure: no widgets, no requests.
///
/// The one Earnings rule lives on the server (`walletWording`). Nothing here
/// decides it: every function takes `wording` / `payoutState` exactly as the
/// server returned them, and every amount is the server's.

/// Payout days and refund deadlines are on the Lagos clock, as the server's
/// own messages are (`SERVER_DATE_ZONE`) — whatever zone the phone is in.
const payoutZone = 'Africa/Lagos';

/// [t] on the Lagos wall clock, ready for a `DateFormat`. Lagos keeps UTC+1
/// all year, so the fallback (zone table not loaded) is exact too.
DateTime _lagos(DateTime t) =>
    inZone(payoutZone, t) ?? t.toUtc().add(const Duration(hours: 1));

/// "Tue, Dec 8" on the Lagos calendar (the web's `::EEEdMMM`).
String lagosDay(DateTime t) => DateFormat.MMMEd(spDateLocale).format(_lagos(t));

/// "Tuesday, December 8" on the Lagos calendar (the web's `::EEEEdMMMM`).
String lagosDayLong(DateTime t) =>
    DateFormat.MMMMEEEEd(spDateLocale).format(_lagos(t));

/// "10:00 AM" on the Lagos clock (the web's `::jmm`).
String lagosTime(DateTime t) => DateFormat.jm(spDateLocale).format(_lagos(t));

/// "Tue, Dec 8, 10:00 AM Lagos time" — a payout's moment.
String payoutWhen(DateTime t) =>
    l10n.wallet_appPayoutWhen(lagosDay(t), lagosTime(t));

/// What the Earnings action slot shows, in the place of Withdraw (§7.2).
enum SlotKind {
  next,
  sentence,
  carried,
  bankProblem,
  noAccount,
  bankChangePause
}

class EarningsSlotLine {
  const EarningsSlotLine(this.kind, {this.text = '', this.warn = false});
  final SlotKind kind;
  final String text;

  /// Something stands in the way (a hold, a pause, a delay) — the warm tone.
  final bool warn;
}

/// The slot for an Earnings group, from the server's `payoutState` alone (its
/// precedence — paused › bank problem › on hold › no account › bank-change
/// pause › in review › delayed › in debt › carried › scheduled — is the
/// server's). Null = not an Earnings group, or a state this build does not
/// know: the slot then shows nothing rather than guess.
EarningsSlotLine? earningsSlot(
    WithdrawalPolicy? p, String currency, int exponent) {
  if (p == null || !p.earnings) return null;
  String money(int m) => formatMoney(m, currency, exponent);
  switch (p.payoutState) {
    case 'paused':
      return EarningsSlotLine(SlotKind.sentence,
          text: l10n.wallet_earningsRunPaused, warn: true);
    case 'bank_problem':
      return EarningsSlotLine(SlotKind.bankProblem,
          text: l10n.wallet_earningsBankProblem, warn: true);
    case 'on_hold':
      final reason = p.payoutStateReason;
      return EarningsSlotLine(SlotKind.sentence,
          text: reason != null
              ? l10n.wallet_earningsOnHold(reason)
              : l10n.wallet_earningsOnHoldBySportPadi,
          warn: true);
    case 'no_account':
      return EarningsSlotLine(SlotKind.noAccount,
          text: l10n.wallet_connectAPayoutEnabledBankEarnings, warn: true);
    case 'bank_change_pause':
      // The end of the pause is `blockedUntil` (api.md: no `pausedUntil`).
      final until = p.blockedUntil;
      return EarningsSlotLine(SlotKind.bankChangePause,
          text: l10n.wallet_payoutsPausedUntil(
              until != null ? payoutWhen(until) : '—'),
          warn: true);
    case 'in_review':
      return EarningsSlotLine(SlotKind.sentence,
          text: l10n.wallet_earningsInReview);
    case 'delayed':
      return EarningsSlotLine(SlotKind.sentence,
          text: l10n.wallet_earningsDelayed, warn: true);
    case 'in_debt':
      return EarningsSlotLine(SlotKind.sentence,
          text: l10n.wallet_earningsInDebt, warn: true);
    case 'carried':
      // The minimum is the server's (`payoutMinimumMinor`). Without one there
      // is no true "once it reaches…" to say, so no carried line at all.
      final minimum = p.payoutMinimumMinor;
      if (minimum == null) return null;
      final due = p.payableNowMinor ?? 0;
      return EarningsSlotLine(SlotKind.carried,
          text: l10n.wallet_earningsCarried(money(due), money(minimum)));
    case 'scheduled':
      // The server answers `scheduled` only with a next slot; without one
      // there is nothing true to say.
      final at = p.nextPayoutAt;
      if (at == null) return null;
      final amount = p.nextPayoutMinor ?? 0;
      return EarningsSlotLine(SlotKind.next,
          text: amount > 0
              ? l10n.wallet_earningsNextPayout(payoutWhen(at), money(amount))
              : l10n.wallet_earningsNextPayoutNothingDue(payoutWhen(at)));
    default:
      return null;
  }
}

/// The Earnings hero's label (the lead's ruling 7 of "2A step 5 reviews in";
/// the web's `earningsHeroLabel`), from the server's `payoutState` alone.
/// "Due — in your next payout" only when the next run sends it; carried money
/// is "Earned — paid once it reaches ₦1,000" (the server's minimum; with none,
/// plain "Due"); money waiting on a hold, a bank
/// problem, a bank-change pause, a missing account or a paused run is "On
/// hold"; in review, delayed, in debt (or a state this build does not know):
/// plain "Due" — SportPadi still has a step before it is sent.
String earningsHeroLabel(WithdrawalPolicy? p, String currency, int exponent) {
  switch (p?.payoutState) {
    case 'scheduled':
      return l10n.wallet_availableToWithdrawEarnings;
    case 'carried':
      final minimum = p?.payoutMinimumMinor;
      return minimum != null
          ? l10n.wallet_earningsHeroCarried(
              formatMoney(minimum, currency, exponent))
          : l10n.wallet_earningsHeroDue;
    case 'on_hold':
    case 'bank_problem':
    case 'bank_change_pause':
    case 'no_account':
    case 'paused':
      return l10n.wallet_earningsHeroOnHold;
    default:
      return l10n.wallet_earningsHeroDue;
  }
}

/// A payout's `outcome` → its words. "Paid" only when the server says every
/// transfer was paid (its `outcomeOf`) — never ahead of it.
String payoutOutcomeLabel(String outcome) => switch (outcome) {
      'paid' => l10n.wallet_payoutOutcomePaid,
      'sending' => l10n.wallet_payoutOutcomeSending,
      'confirming' => l10n.wallet_payoutOutcomeConfirming,
      'failed' => l10n.wallet_payoutOutcomeFailed,
      'partly_failed' => l10n.wallet_payoutOutcomePartlyFailed,
      'cancelled' => l10n.wallet_payoutOutcomeCancelled,
      _ => l10n.wallet_payoutOutcomeWaiting,
    };

/// A waiting payout's `waitingFor` → what it waits for. "Being prepared for
/// sending" only when the server gave no wait reason (the next tick sends
/// it); a reason this build does not know says nothing — never a send the
/// server has not scheduled (mobile review MED-2), as [payoutCancelLabel].
String? payoutWaitLabel(String? waitingFor) => switch (waitingFor) {
      null => l10n.wallet_payoutWaitNone,
      'review' => l10n.wallet_earningsInReview,
      'freeze' => l10n.wallet_payoutWaitFreeze,
      'funding' => l10n.wallet_earningsDelayed,
      'owner_hold' => l10n.wallet_payoutWaitOwnerHold,
      'bank_problem' => l10n.wallet_earningsBankProblem,
      'account' => l10n.wallet_payoutWaitAccount,
      _ => null,
    };

/// A cancelled payout's `cancelReason` → why; null for a reason this build
/// does not know (nothing is said then).
String? payoutCancelLabel(String? reason) => switch (reason) {
      'bank_change' => l10n.wallet_payoutCancelBankChange,
      'nothing_due' => l10n.wallet_payoutCancelNothingDue,
      'below_minimum' => l10n.wallet_payoutCancelBelowMinimum,
      'owner_rejected' => l10n.wallet_payoutCancelOwnerRejected,
      'pilot_undone' => l10n.wallet_payoutCancelPilotUndone,
      _ => null,
    };

/// A statement line's `kind` → its label.
String payoutItemLabel(String kind) => switch (kind) {
      'brought_forward' => l10n.wallet_payoutItemBroughtForward,
      'sale' => l10n.wallet_payoutItemSale,
      'refund' => l10n.wallet_payoutItemRefund,
      'returned' => l10n.wallet_payoutItemReturned,
      'dispute_held' => l10n.wallet_payoutItemDisputeHeld,
      'transfer_fee' => l10n.wallet_payoutItemTransferFee,
      'set_off' => l10n.wallet_payoutItemSetOff,
      'retention' => l10n.wallet_payoutItemRetention,
      'tax' => l10n.wallet_payoutItemTax,
      _ => l10n.wallet_payoutItemOther,
    };

/// One transfer's status → the outcome words: never "Paid" before the bank's
/// answer.
String transferLabel(String status) => switch (status) {
      'paid' => l10n.wallet_payoutOutcomePaid,
      'failed' => l10n.wallet_payoutOutcomeFailed,
      'cancelled' || 'rejected' => l10n.wallet_payoutOutcomeCancelled,
      _ => l10n.wallet_payoutOutcomeConfirming,
    };
