import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sportpadi_mobile/core/network/api_exception.dart';
import 'package:sportpadi_mobile/core/network/dio_client.dart';
import 'package:sportpadi_mobile/data/wallet/fee_terms.dart';
import 'package:sportpadi_mobile/data/wallet/wallet_models.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';

/// Group wallet management (admins): balance, withdrawals + approvals, ledger,
/// and provider onboarding. Bank onboarding itself is the provider's hosted
/// page (or our web form for Paystack/Flutterwave) opened in the browser.
class WalletRepository {
  WalletRepository(this._dio);
  final Dio _dio;

  String _path(String groupId) => '/api/mobile/groups/$groupId/wallet';

  Future<WalletOverview> overview(String groupId) async {
    try {
      final res =
          await _dio.get(_path(groupId), queryParameters: {'view': 'overview'});
      return WalletOverview.fromJson(
          Map<String, dynamic>.from(res.data as Map));
    } catch (e) {
      // The same words for both models (the Wording table: neutral).
      throw apiError(e, fallback: l10n.wallet_appCouldNotLoadThisPage);
    }
  }

  Future<WithdrawalsPage> withdrawals(String groupId) async {
    try {
      final res = await _dio
          .get(_path(groupId), queryParameters: {'view': 'withdrawals'});
      return WithdrawalsPage.fromJson(
          Map<String, dynamic>.from(res.data as Map));
    } catch (e) {
      throw apiError(e, fallback: 'Could not load withdrawals.');
    }
  }

  /// SportPadi's payouts to a group it pays automatically, newest first, 20
  /// at a time; [cursor] = the last row's `createdAt` as the server sent it
  /// (payments 2A §4.5 R6, R8). `[]` for a group with none.
  Future<List<SupplierPayout>> payouts(String groupId, {String? cursor}) async {
    try {
      final res = await _dio.get(_path(groupId), queryParameters: {
        'view': 'payouts',
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      });
      final list = res.data is List ? res.data as List : const [];
      return [
        for (final e in list)
          SupplierPayout.fromJson(Map<String, dynamic>.from(e as Map)),
      ];
    } catch (e) {
      throw apiError(e, fallback: l10n.wallet_appCouldNotLoadPayouts);
    }
  }

  /// One payout with its statement lines and its transfers.
  Future<PayoutDetail> payout(String groupId, String payoutId) async {
    try {
      final res = await _dio.get(_path(groupId),
          queryParameters: {'view': 'payout', 'id': payoutId});
      return PayoutDetail.fromJson(Map<String, dynamic>.from(res.data as Map));
    } catch (e) {
      throw apiError(e, fallback: l10n.wallet_payoutCouldNotLoad);
    }
  }

  /// A payout's statement as the server's own CSV text (`view=payout-csv`,
  /// 2A step 6): the same checks as [payout]. [filename] is the server's
  /// (`content-disposition`), else `<reference>.csv`.
  Future<({String filename, String csv})> payoutCsv(
      String groupId, String payoutId,
      {String? reference}) async {
    try {
      final res = await _dio.get<String>(_path(groupId),
          queryParameters: {'view': 'payout-csv', 'id': payoutId},
          options: Options(responseType: ResponseType.plain));
      final cd = res.headers.value('content-disposition') ?? '';
      final named = RegExp(r'filename="?([^";]+)"?').firstMatch(cd)?.group(1);
      return (
        filename: named ?? '${reference ?? payoutId}.csv',
        csv: res.data ?? '',
      );
    } on DioException catch (e) {
      // Asked for text, so a refusal (403 / 404 / 400 — JSON
      // `{ message, code }`) arrives as a string: read the server's sentence
      // out of it, as every other call does.
      final body = e.response?.data;
      if (body is String) {
        try {
          final m = jsonDecode(body);
          if (m is Map &&
              m['message'] is String &&
              (m['message'] as String).trim().isNotEmpty) {
            throw ApiException((m['message'] as String).trim(),
                statusCode: e.response?.statusCode);
          }
        } on FormatException {
          // Not JSON (a proxy page): the general mapping below.
        }
      }
      throw apiError(e, fallback: l10n.wallet_payoutCouldNotLoad);
    } catch (e) {
      throw apiError(e, fallback: l10n.wallet_payoutCouldNotLoad);
    }
  }

  /// "These details are right" after the bank sent a payout back (2A §4.5
  /// R7). The server's `cleared`: false when there was no bank problem open
  /// (already cleared by someone else, or never there).
  Future<bool> confirmPayoutAccount(String groupId) async {
    try {
      final res = await _dio
          .post(_path(groupId), data: {'action': 'confirm-payout-account'});
      final d = res.data is Map ? res.data as Map : const {};
      return d['cleared'] == true;
    } catch (e) {
      throw apiError(e, fallback: l10n.common_somethingWentWrong);
    }
  }

  Future<List<LedgerEntry>> ledger(String groupId, {int limit = 50}) async {
    try {
      final res = await _dio.get(_path(groupId),
          queryParameters: {'view': 'ledger', 'limit': limit});
      final list = res.data is List ? res.data as List : const [];
      return [
        for (final e in list)
          LedgerEntry.fromJson(Map<String, dynamic>.from(e as Map)),
      ];
    } catch (e) {
      throw apiError(e, fallback: 'Could not load activity.');
    }
  }

  /// Fire-and-forget: asks the server to email the caller the web plans /
  /// billing link. The app never links out to purchases itself (app-store
  /// rules, kept uniform across platforms) — out-of-app email is allowed.
  /// Server-side throttled; failures are deliberately swallowed.
  Future<void> requestPlanEmail(String groupId,
      {String topic = 'wallet'}) async {
    try {
      await _dio
          .post(_path(groupId), data: {'action': 'plan-email', 'topic': topic});
    } catch (_) {
      // Silent by design — the app never surfaces this flow.
    }
  }

  Future<void> requestWithdrawal(String groupId,
      {required String paymentAccountId,
      required int amountMinor,
      String? reason}) async {
    try {
      await _dio.post(_path(groupId), data: {
        'action': 'withdraw',
        'paymentAccountId': paymentAccountId,
        'amount': amountMinor,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      });
    } catch (e) {
      throw apiError(e, fallback: 'Could not request the withdrawal.');
    }
  }

  /// The row as the payout path left it — still `pending_approval` with
  /// `ownerReview: "pending"` when it now waits for SportPadi's review (no
  /// error). Null when the answer has no row (an older server).
  Future<Withdrawal?> approve(String groupId, String withdrawalId,
      {String? note}) async {
    try {
      final res = await _dio.post(_path(groupId), data: {
        'action': 'approve',
        'withdrawalId': withdrawalId,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      });
      return res.data is Map
          ? Withdrawal.fromJson(Map<String, dynamic>.from(res.data as Map))
          : null;
    } catch (e) {
      throw apiError(e, fallback: 'Could not approve.');
    }
  }

  /// A second admin's word on a pending change of payout account
  /// ([decision] `confirm` | `reject`). Returns the server's `status`:
  /// `applied` | `rejected`. A change decided, lapsed or replaced meanwhile
  /// comes back as the server's own (localised) error.
  Future<String?> confirmBankChange(String groupId,
      {required String changeId, required String decision}) async {
    try {
      final res = await _dio.post(_path(groupId), data: {
        'action': 'confirm-bank-change',
        'changeId': changeId,
        'decision': decision,
      });
      final d = res.data is Map ? res.data as Map : const {};
      return d['status'] is String ? d['status'] as String : null;
    } catch (e) {
      throw apiError(e, fallback: l10n.common_somethingWentWrong);
    }
  }

  Future<void> reject(String groupId, String withdrawalId,
      {String? note}) async {
    try {
      await _dio.post(_path(groupId), data: {
        'action': 'reject',
        'withdrawalId': withdrawalId,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      });
    } catch (e) {
      throw apiError(e, fallback: 'Could not reject.');
    }
  }

  /// Reconcile with the provider. Returns fresh progress (with an onboarding
  /// URL when the provider is still waiting on the organizer).
  Future<OnboardingProgress> refreshStatus(String groupId) async {
    try {
      final res = await _dio.post(_path(groupId), data: {'action': 'refresh'});
      return OnboardingProgress.fromJson(
          Map<String, dynamic>.from(res.data as Map));
    } catch (e) {
      throw apiError(e, fallback: 'Could not refresh the status.');
    }
  }

  /// A link to continue the provider's hosted onboarding (null when done).
  Future<String?> resumeOnboarding(String groupId) async {
    try {
      final res = await _dio.post(_path(groupId), data: {'action': 'resume'});
      final d = Map<String, dynamic>.from(res.data as Map);
      return d['onboardingUrl'] as String?;
    } catch (e) {
      throw apiError(e, fallback: 'Could not continue setup.');
    }
  }

  /// Who pays the fees (one-time group setting) with a worked example.
  Future<FeeSetting> feeSetting(String groupId) async {
    try {
      final res =
          await _dio.get(_path(groupId), queryParameters: {'view': 'fees'});
      return FeeSetting.fromJson(Map<String, dynamic>.from(res.data as Map));
    } catch (e) {
      throw apiError(e, fallback: 'Could not load the fee setting.');
    }
  }

  /// Choose who pays the fees — once. Support resets it.
  Future<void> setFeeBearer(String groupId, String bearer) async {
    try {
      await _dio.post(_path(groupId),
          data: {'action': 'fee-bearer', 'bearer': bearer});
    } catch (e) {
      throw apiError(e, fallback: 'Could not save the fee setting.');
    }
  }

  /// What the group pays SportPadi, in full (rate, source, processor, example, pending change).
  Future<GroupFeeTerms> feeTerms(String groupId) async {
    try {
      final res = await _dio
          .get(_path(groupId), queryParameters: {'view': 'fee-terms'});
      return GroupFeeTerms.fromJson(Map<String, dynamic>.from(res.data as Map));
    } catch (e) {
      throw apiError(e, fallback: 'Could not load your fee.');
    }
  }

  /// The month's payments with the fee on each ("YYYY-MM"; null = this month).
  Future<GroupStatement> statement(String groupId, String? month) async {
    try {
      final res = await _dio.get(_path(groupId), queryParameters: {
        'view': 'statement',
        if (month != null) 'month': month
      });
      return GroupStatement.fromJson(
          Map<String, dynamic>.from(res.data as Map));
    } catch (e) {
      throw apiError(e, fallback: 'Could not load the statement.');
    }
  }

  /// What buyers pay and the group receives for [priceMinor].
  Future<FeeQuote> feeQuote(String groupId, int priceMinor) async {
    try {
      final res = await _dio.get(_path(groupId),
          queryParameters: {'view': 'fee-quote', 'price': priceMinor});
      return FeeQuote.fromJson(Map<String, dynamic>.from(res.data as Map));
    } catch (e) {
      throw apiError(e, fallback: 'Could not work out the fees.');
    }
  }
}

final walletRepositoryProvider = Provider<WalletRepository>(
    (ref) => WalletRepository(ref.watch(dioProvider)));

final walletOverviewProvider = FutureProvider.autoDispose
    .family<WalletOverview, String>((ref, groupId) =>
        ref.watch(walletRepositoryProvider).overview(groupId));

final walletWithdrawalsProvider = FutureProvider.autoDispose
    .family<WithdrawalsPage, String>((ref, groupId) =>
        ref.watch(walletRepositoryProvider).withdrawals(groupId));

/// The first page of a group's supplier payouts (older pages are fetched by
/// the screen with [WalletRepository.payouts] and a cursor).
final walletPayoutsProvider = FutureProvider.autoDispose
    .family<List<SupplierPayout>, String>(
        (ref, groupId) => ref.watch(walletRepositoryProvider).payouts(groupId));

typedef PayoutKey = ({String groupId, String payoutId});

final walletPayoutDetailProvider = FutureProvider.autoDispose
    .family<PayoutDetail, PayoutKey>((ref, k) =>
        ref.watch(walletRepositoryProvider).payout(k.groupId, k.payoutId));

final walletLedgerProvider = FutureProvider.autoDispose
    .family<List<LedgerEntry>, String>(
        (ref, groupId) => ref.watch(walletRepositoryProvider).ledger(groupId));

final feeSettingProvider = FutureProvider.autoDispose
    .family<FeeSetting, String>((ref, groupId) =>
        ref.watch(walletRepositoryProvider).feeSetting(groupId));

final feeTermsProvider = FutureProvider.autoDispose
    .family<GroupFeeTerms, String>((ref, groupId) =>
        ref.watch(walletRepositoryProvider).feeTerms(groupId));

typedef StatementKey = ({String groupId, String? month});

final walletStatementProvider = FutureProvider.autoDispose
    .family<GroupStatement, StatementKey>((ref, k) =>
        ref.watch(walletRepositoryProvider).statement(k.groupId, k.month));
