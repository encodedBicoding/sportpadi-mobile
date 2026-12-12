import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sportpadi_mobile/core/network/api_exception.dart';
import 'package:sportpadi_mobile/core/theme/app_colors.dart';
import 'package:sportpadi_mobile/data/manage/manage_models.dart';
import 'package:sportpadi_mobile/data/manage/manage_repository.dart';
import 'package:sportpadi_mobile/features/wards/ward_widgets.dart';
import 'package:sportpadi_mobile/shared/widgets/sp_page_bits.dart';
import 'package:sportpadi_mobile/shared/widgets/sp_sheet.dart';
import 'package:sportpadi_mobile/shared/widgets/ui.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';

/// "Check someone in" (organisers) — the web event page's dialog. Mostly for
/// ANOTHER organiser, who can't scan their own event's QR, and for players
/// without a phone. Nobody checks themselves in (the server refuses), so the
/// caller's own row says who has to do it instead.
Future<void> showManualCheckInSheet(BuildContext context,
    {required String eventId, VoidCallback? onChanged}) async {
  await showSpSheet<void>(
    context,
    builder: (_) => _ManualCheckInSheet(eventId: eventId, onChanged: onChanged),
  );
}

class _ManualCheckInSheet extends ConsumerStatefulWidget {
  const _ManualCheckInSheet({required this.eventId, this.onChanged});
  final String eventId;
  // Refreshes the event page under the sheet after each check-in.
  final VoidCallback? onChanged;

  @override
  ConsumerState<_ManualCheckInSheet> createState() =>
      _ManualCheckInSheetState();
}

class _ManualCheckInSheetState extends ConsumerState<_ManualCheckInSheet> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<CheckInCandidate>? _people;
  String? _loadError;
  String? _error;
  String? _pending;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    try {
      final list = await ref
          .read(manageRepositoryProvider)
          .checkInCandidates(widget.eventId, q: _search.text);
      if (!mounted || seq != _seq) return;
      setState(() {
        _people = list;
        _loadError = null;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() => _loadError = e is ApiException ? e.message : '$e');
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _load);
    setState(() {});
  }

  Future<void> _checkIn(CheckInCandidate c, {bool override = false}) async {
    if (_pending != null) return;
    setState(() {
      _pending = c.userId;
      _error = null;
    });
    try {
      await ref.read(manageRepositoryProvider).checkIn(widget.eventId, c.userId, override: override);
      if (!mounted) return;
      widget.onChanged?.call();
      setState(() {
        _pending = null;
        _people = [
          for (final x in _people ?? const <CheckInCandidate>[])
            x.userId == c.userId ? x.copyWith(checkedIn: true) : x,
        ];
      });
    } catch (e) {
      // League fixture, player not on a registered roster: the organiser's
      // call at the gate (logged) — ask, then retry with the override.
      if (!override && e is ApiException && e.statusCode == 412 && mounted) {
        setState(() => _pending = null);
        final yes = await showDialog<bool>(
          context: context,
          builder: (c2) => AlertDialog(
            title: Text(l10n.event_notRegisteredForThisLeague),
            content: Text(e.message),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c2, false), child: Text(l10n.event_cancel)),
              TextButton(onPressed: () => Navigator.pop(c2, true), child: Text(l10n.event_checkInAnyway)),
            ],
          ),
        );
        if (yes == true && mounted) await _checkIn(c, override: true);
        return;
      }
      // e.g. an unpaid ticket or a fine — say so and stay open.
      if (mounted) {
        setState(() {
          _pending = null;
          _error = e is ApiException ? e.message : '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final people = _people;
    final q = _search.text.trim();
    final organisers = [
      for (final x in people ?? const <CheckInCandidate>[])
        if (x.isOrganiser) x
    ];
    final others = [
      for (final x in people ?? const <CheckInCandidate>[])
        if (!x.isOrganiser) x
    ];

    Widget label(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
          child: Text(text.toUpperCase(),
              style: TextStyle(
                  color: p.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6)),
        );

    return PopScope(
      // No closing mid-request: the check-in would land unconfirmed.
      canPop: _pending == null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SpSheetHeader(
            icon: Icons.how_to_reg_outlined,
            title: context.l10n.event_checkSomeoneIn,
            subtitle: context.l10n.event_forAnyoneWithoutAPhone,
            trailing: TextButton(
              onPressed: _pending == null
                  ? () => Navigator.of(context).pop()
                  : null,
              child: Text(context.l10n.event_done),
            ),
          ),
          SpTipCard(
            context.l10n.event_nobodyChecksThemselvesInHere2,
            icon: Icons.verified_user_outlined,
          ),
          const SizedBox(height: 10),
          SpSearchCard(
            controller: _search,
            hint: context.l10n.event_searchMembers,
            onChanged: _onSearch,
            onClear: () {
              _search.clear();
              _onSearch('');
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!,
                style: TextStyle(
                    color: p.danger,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 12),
          if (people == null && _loadError == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (people == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(children: [
                Text(_loadError!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.muted, fontSize: 13)),
                const SizedBox(height: 8),
                TextButton(onPressed: _load, child: Text(context.l10n.event_tryAgain)),
              ]),
            )
          else if (people.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                  q.isEmpty
                      ? context.l10n.event_noOneToCheckIn
                      : context.l10n.event_noOneMatches(q),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted, fontSize: 13.5)),
            )
          else ...[
            if (organisers.isNotEmpty) ...[
              label(context.l10n.event_organisers),
              SpListCard(children: [for (final c in organisers) _row(c)]),
              const SizedBox(height: 12),
            ],
            if (others.isNotEmpty) ...[
              label(q.isEmpty ? context.l10n.event_rSVPsMembers : context.l10n.event_members),
              SpListCard(children: [for (final c in others) _row(c)]),
            ],
          ],
        ],
      ),
    );
  }

  Widget _row(CheckInCandidate c) {
    final p = context.palette;
    final sub = c.isMe
        ? context.l10n.event_scanAnotherAdminsQrTo2
        : c.isCreator
            ? context.l10n.event_createdThisEvent
            : c.isOrganiser
            ? context.l10n.event_organiser
            : c.rsvp
                ? context.l10n.event_rSVPd
                : context.l10n.event_member;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      child: Row(children: [
        PersonAvatar(url: c.avatarUrl, name: c.displayName, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Flexible(
                  child: Text(c.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: p.ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w700)),
                ),
                if (c.isWard) ...[
                  const SizedBox(width: 6),
                  const WardBadge(),
                ],
                if (c.isMe) ...[
                  const SizedBox(width: 6),
                  Text(context.l10n.event_you,
                      style: TextStyle(
                          color: p.greenText,
                          fontSize: 12,
                          fontWeight: FontWeight.w800)),
                ],
              ]),
              Text(sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.muted, fontSize: 12)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (c.checkedIn)
          SpBadge(context.l10n.event_inLabel, icon: Icons.check_rounded, tone: p.greenText)
        else if (!c.isMe)
          _pending == c.userId
              ? const SizedBox(
                  width: 38,
                  height: 38,
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : SpPill(
                  label: context.l10n.event_checkIn,
                  onTap: _pending == null ? () => _checkIn(c) : null,
                ),
      ]),
    );
  }
}
