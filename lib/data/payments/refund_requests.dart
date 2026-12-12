import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sportpadi_mobile/core/network/api_exception.dart';
import 'package:sportpadi_mobile/core/network/dio_client.dart';
import 'package:sportpadi_mobile/data/payments/payment_models.dart'
    show RefundRequestRef;
import 'package:sportpadi_mobile/shared/format/parse.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';

/// Asking SportPadi for a refund (payments Phase 2A, item 2.21; spec §4.8):
/// the payer's request on a ticket SportPadi sold, and the organiser's side
/// of the group's requests — `GET / POST /api/mobile/refund-requests`
/// (api.md "Payments — Phase 2A: seller refunds and refund requests").
/// SportPadi decides; the organiser only comments. Every answer and refusal
/// is the server's own, in the user's language.

/// The payer's latest request on a payment (`myRefundRequest`). `deciding`
/// is already shown as `open` by the server.
class MyRefundRequest {
  const MyRefundRequest({
    required this.id,
    required this.status,
    required this.reason,
    this.dueAt,
    this.decidedAt,
    this.decisionAmountMinor,
    this.messageToBuyer,
  });
  final String id;
  final String status;

  /// The buyer's own words, unmasked.
  final String reason;
  final DateTime? dueAt;
  final DateTime? decidedAt;
  final int? decisionAmountMinor;

  /// SportPadi's message with its decision.
  final String? messageToBuyer;

  bool get open => status == 'open' || status == 'deciding';

  static MyRefundRequest? fromJson(dynamic v) {
    if (v is! Map) return null;
    final id = parseStr(v['id']);
    if (id == null) return null;
    return MyRefundRequest(
      id: id,
      status: parseStr(v['status']) ?? 'open',
      reason: parseStr(v['reason']) ?? '',
      dueAt: parseDate(v['dueAt']),
      decidedAt: parseDate(v['decidedAt']),
      decisionAmountMinor: parseInt(v['decisionAmountMinor']),
      messageToBuyer: parseStr(v['messageToBuyer']),
    );
  }
}

/// SportPadi's decision as an organiser sees it: status, amount and date
/// only — never the message to the buyer or the owner's note.
class RefundDecision {
  const RefundDecision(
      {required this.status, this.amountMinor, this.decidedAt});
  final String status;
  final int? amountMinor;
  final DateTime? decidedAt;

  static RefundDecision? fromJson(dynamic v) {
    if (v is! Map) return null;
    final status = parseStr(v['status']);
    if (status == null) return null;
    return RefundDecision(
      status: status,
      amountMinor: parseInt(v['amountMinor']),
      decidedAt: parseDate(v['decidedAt']),
    );
  }
}

/// One of the group's refund requests (`groupRefundRequests`). [reason] is
/// masked by the server (phone numbers and e-mail addresses become `•••`).
class GroupRefundRequest {
  const GroupRefundRequest({
    required this.id,
    required this.paymentId,
    required this.buyerName,
    required this.reason,
    required this.refundableMinor,
    required this.currency,
    required this.currencyExponent,
    required this.status,
    this.ticketTitle,
    this.eventTitle,
    this.dueAt,
    this.organiserComment,
    this.organiserRecommends,
    this.decision,
  });
  final String id;
  final String paymentId;
  final String? ticketTitle;
  final String? eventTitle;
  final String buyerName;
  final String reason;
  final int refundableMinor;
  final String currency;
  final int currencyExponent;
  final DateTime? dueAt;

  /// `open` (also while SportPadi is deciding) or a decided status.
  final String status;
  final String? organiserComment;

  /// `refund` | `no_refund` | null.
  final String? organiserRecommends;
  final RefundDecision? decision;

  bool get open => status == 'open' || status == 'deciding';

  /// The server masks with `•••`; the page then says why.
  bool get masked => reason.contains('•••');

  factory GroupRefundRequest.fromJson(Map<String, dynamic> j) {
    final ev = j['event'];
    final buyer = j['buyer'];
    return GroupRefundRequest(
      id: parseStr(j['id']) ?? '',
      paymentId: parseStr(j['paymentId']) ?? '',
      ticketTitle: parseStr(j['ticketTitle']),
      eventTitle: ev is Map ? parseStr(ev['title']) : null,
      buyerName: (buyer is Map ? parseStr(buyer['displayName']) : null) ??
          l10n.common_unknown,
      reason: parseStr(j['reason']) ?? '',
      refundableMinor: parseInt(j['refundableMinor']) ?? 0,
      currency: parseStr(j['currency']) ?? '',
      currencyExponent: parseInt(j['currencyExponent']) ?? 2,
      dueAt: parseDate(j['dueAt']),
      status: parseStr(j['status']) ?? 'open',
      organiserComment: parseStr(j['organiserComment']),
      organiserRecommends: parseStr(j['organiserRecommends']),
      decision: RefundDecision.fromJson(j['decision']),
    );
  }
}

class RefundRequestsRepository {
  RefundRequestsRepository(this._dio);
  final Dio _dio;

  static const _path = '/api/mobile/refund-requests';

  /// My latest request on [paymentId], or null.
  Future<MyRefundRequest?> mine(String paymentId) async {
    try {
      final res =
          await _dio.get(_path, queryParameters: {'paymentId': paymentId});
      return MyRefundRequest.fromJson(res.data);
    } catch (e) {
      throw apiError(e, fallback: l10n.common_somethingWentWrong);
    }
  }

  /// Ask SportPadi for a refund. Returns the request as the server created
  /// it, with the reply-by date it set (the end of the 3rd working day,
  /// Lagos); null when the answer had no id. E37 / E38 / E39 come back as
  /// the server's sentence.
  Future<RefundRequestRef?> ask(String paymentId, String reason) async {
    try {
      final res = await _dio.post(_path,
          data: {'action': 'ask', 'paymentId': paymentId, 'reason': reason});
      return RefundRequestRef.fromJson(res.data);
    } catch (e) {
      throw apiError(e, fallback: l10n.common_somethingWentWrong);
    }
  }

  /// Cancel my open request ("being decided" and E40 are the server's words).
  Future<void> withdraw(String requestId) async {
    try {
      await _dio
          .post(_path, data: {'action': 'withdraw', 'requestId': requestId});
    } catch (e) {
      throw apiError(e, fallback: l10n.common_somethingWentWrong);
    }
  }

  /// The group's requests (admins): [status] `open` | `decided` (30 days).
  Future<List<GroupRefundRequest>> forGroup(String groupId,
      {String status = 'open'}) async {
    try {
      final res = await _dio
          .get(_path, queryParameters: {'groupId': groupId, 'status': status});
      final list = res.data is List ? res.data as List : const [];
      return [
        for (final e in list)
          GroupRefundRequest.fromJson(Map<String, dynamic>.from(e as Map)),
      ];
    } catch (e) {
      throw apiError(e, fallback: l10n.common_somethingWentWrong);
    }
  }

  /// An admin's comment for SportPadi (the buyer never reads it).
  /// [recommends] `refund` | `no_refund` | null.
  Future<void> comment(String requestId, String comment,
      {String? recommends}) async {
    try {
      await _dio.post(_path, data: {
        'action': 'comment',
        'requestId': requestId,
        'comment': comment,
        'recommends': recommends,
      });
    } catch (e) {
      throw apiError(e, fallback: l10n.common_somethingWentWrong);
    }
  }
}

final refundRequestsRepositoryProvider = Provider<RefundRequestsRepository>(
    (ref) => RefundRequestsRepository(ref.watch(dioProvider)));

final myRefundRequestProvider = FutureProvider.autoDispose
    .family<MyRefundRequest?, String>((ref, paymentId) =>
        ref.watch(refundRequestsRepositoryProvider).mine(paymentId));

typedef GroupRefundKey = ({String groupId, String status});

final groupRefundRequestsProvider = FutureProvider.autoDispose
    .family<List<GroupRefundRequest>, GroupRefundKey>((ref, k) => ref
        .watch(refundRequestsRepositoryProvider)
        .forGroup(k.groupId, status: k.status));
