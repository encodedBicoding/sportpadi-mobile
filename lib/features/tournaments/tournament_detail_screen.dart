import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:sportpadi_mobile/core/env/app_config.dart';
import 'package:sportpadi_mobile/core/network/api_exception.dart';
import 'package:sportpadi_mobile/core/theme/app_colors.dart';
import 'package:sportpadi_mobile/data/events/events_repository.dart'
    show myFeedProvider;
import 'package:sportpadi_mobile/data/games/basketball_models.dart';
import 'package:sportpadi_mobile/data/games/volleyball_models.dart';
import 'package:sportpadi_mobile/data/manage/manage_repository.dart';
import 'package:sportpadi_mobile/data/teams/team_models.dart';
import 'package:sportpadi_mobile/data/tournaments/tournaments_repository.dart';
import 'package:sportpadi_mobile/features/leagues/group_team_leagues_tab.dart';
import 'package:sportpadi_mobile/features/games/basketball_widgets.dart';
import 'package:sportpadi_mobile/features/games/volleyball_widgets.dart';
import 'package:sportpadi_mobile/features/payments/checkout_flow.dart';
import 'package:sportpadi_mobile/features/ads/ad_anchor.dart';
import 'package:sportpadi_mobile/features/tournaments/live_scores_sync.dart';
import 'package:sportpadi_mobile/features/tournaments/officiant_picker.dart';
import 'package:sportpadi_mobile/features/tournaments/registration_card.dart';
import 'package:sportpadi_mobile/features/share/share_sheet.dart';
import 'package:sportpadi_mobile/features/venues/venues.dart';
import 'package:sportpadi_mobile/shared/format/event_time.dart';
import 'package:sportpadi_mobile/shared/format/formatters.dart';
import 'package:sportpadi_mobile/shared/format/instant.dart' show deviceTimezone;
import 'package:sportpadi_mobile/shared/format/parse.dart';
import 'package:sportpadi_mobile/shared/widgets/async_view.dart';
import 'package:sportpadi_mobile/shared/widgets/crest.dart';
import 'package:sportpadi_mobile/shared/widgets/ui.dart';
import 'package:sportpadi_mobile/shared/widgets/sp_header.dart';
import 'package:sportpadi_mobile/shared/widgets/sp_sheet.dart';
import 'package:sportpadi_mobile/shared/widgets/player_link.dart';
import 'package:sportpadi_mobile/shared/widgets/pull_refresh.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';

/// Tournament page — a card-by-card port of the web page:
/// header (badges + title + date/time/location + description), then for a
/// friendly the Matchup card (Host/Guest columns with records, entry-fee row)
/// and the Match section; for multi-team/league the Teams, Matches and Awards
/// cards; plus the admin Sell tickets / Cancel row.
class TournamentDetailScreen extends ConsumerWidget {
  const TournamentDetailScreen({super.key, required this.eventId});
  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tournamentDetailProvider(eventId));
    final p = context.palette;
    void share() {
      // Anyone viewing can share — the web URL carries its own social card
      // (title, date, venue, host, teams).
      final m = t.valueOrNull;
      final event = m?['event'] is Map
          ? Map<String, dynamic>.from(m!['event'] as Map)
          : const <String, dynamic>{};
      final groupId = event['groupId']?.toString();
      if (groupId == null || groupId.isEmpty) return;
      final base = ref.read(appConfigProvider).apiBaseUrl;
      final title = parseStr(event['title']) ?? '';
      final mode = parseStr(m?['mode']) ?? 'friendly';
      // The web's wording, word for word ("Tournament on SportPadi — …").
      final kind = mode == 'league'
          ? 'League'
          : mode == 'multi_team'
              ? 'Tournament'
              : 'Friendly';
      // The share sheet (features/share): people on SportPadi, then other apps.
      unawaited(showShareSheet(context, ref,
          url: '$base/groups/$groupId/tournaments/$eventId',
          title: title,
          text: title.isEmpty ? null : context.l10n.tournament_onSportPadi(kind, title),
          imageUrl: parseStr(event['thumbnailUrl'])));
    }

    // A pull refetches everything on the page: the tournament plus the cards
    // that load their own data (live scores / fixtures always; the match for
    // a friendly, awards otherwise) — and holds the spinner until it's back.
    Future<void> refresh() {
      final Map<String, dynamic>? m =
          t.maybeWhen(data: (v) => v, orElse: () => null);
      final friendly = (parseStr(m?['mode']) ?? 'friendly') == 'friendly';
      ref.invalidate(tournamentDetailProvider(eventId));
      ref.invalidate(tournamentMatchProvider(eventId));
      ref.invalidate(tournamentGamesProvider(eventId));
      ref.invalidate(tournamentAwardsProvider(eventId));
      return settleAll([
        ref.read(tournamentDetailProvider(eventId).future),
        // Only await the ones a card on screen is watching.
        if (m != null) ...[
          ref.read(tournamentGamesProvider(eventId).future),
          if (friendly)
            ref.read(tournamentMatchProvider(eventId).future)
          else
            ref.read(tournamentAwardsProvider(eventId).future),
        ],
      ]);
    }

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Stack(children: [
          RefreshIndicator(
            onRefresh: refresh,
            // Loading / error aren't scrollable on their own.
            child: _pullable(
                t,
                AsyncView(
                  value: t,
                  onRetry: () {
                    ref.invalidate(tournamentDetailProvider(eventId));
                    ref.invalidate(tournamentMatchProvider(eventId));
                  },
                  data: (m) {
                    final event = m['event'] is Map
                        ? Map<String, dynamic>.from(m['event'] as Map)
                        : const <String, dynamic>{};
                    final category = event['category'] is Map
                        ? Map<String, dynamic>.from(event['category'] as Map)
                        : null;
                    final mode = parseStr(m['mode']) ?? 'friendly';
                    final isFriendly = mode == 'friendly';
                    final canManage = m['canManage'] == true;
                    // An invite this viewer can answer from right here — set by the
                    // server only when they administer the invited team's group.
                    final myInvite = m['myInvite'] is Map
                        ? Map<String, dynamic>.from(m['myInvite'] as Map)
                        : null;
                    // Teams in this tournament whose squad this viewer runs.
                    final myTeams = [
                      for (final raw in (m['myTeams'] is List
                          ? m['myTeams'] as List
                          : const []))
                        if (raw is Map && parseStr(raw['status']) == 'approved')
                          Map<String, dynamic>.from(raw)
                    ];
                    final hostGroupId = parseStr(event['groupId']) ?? '';
                    final maxTeams = parseInt(m['maxTeams']) ?? 2;
                    final feeLabel = _fmtMoney(m['feeMinor'], m['feeCurrency'],
                        m['feeCurrencyExponent']);
                    final status = parseStr(event['status']) ?? 'upcoming';
                    final ended =
                        status == 'completed' || status == 'cancelled';
                    final teams =
                        m['teams'] is List ? (m['teams'] as List) : const [];
                    final rows = [
                      for (final raw in teams)
                        if (raw is Map) Map<String, dynamic>.from(raw)
                    ];
                    // Friendly pair: host vs guest — or, when this group only
                    // organises the match (no host team), the two invited
                    // teams: home = the first invited.
                    Map<String, dynamic>? hostRow;
                    final guestRows = <Map<String, dynamic>>[];
                    for (final row in rows) {
                      if (parseStr(row['role']) == 'host') {
                        hostRow = row;
                      } else {
                        guestRows.add(row);
                      }
                    }
                    final neutral = hostRow == null;
                    if (neutral && guestRows.isNotEmpty) {
                      // The organiser's pick for the home side, else the
                      // first invited.
                      final homeId = parseStr(m['homeTeamId']);
                      final k = guestRows.indexWhere((r) =>
                          r['team'] is Map &&
                          parseStr((r['team'] as Map)['id']) == homeId);
                      hostRow = guestRows.removeAt(k < 0 ? 0 : k);
                    }
                    final guestRow =
                        guestRows.isNotEmpty ? guestRows.first : null;
                    final guestApproved =
                        parseStr(guestRow?['status']) == 'approved' &&
                            (!neutral ||
                                parseStr(hostRow?['status']) == 'approved');
                    final inTeams = [
                      for (final r in rows)
                        if (parseStr(r['status']) != 'rejected') r
                    ];
                    final approvedPick = [
                      for (final r in rows)
                        if (parseStr(r['status']) == 'approved' &&
                            r['team'] is Map)
                          (
                            id: parseStr(r['id']) ?? '',
                            name:
                                parseStr((r['team'] as Map)['name']) ?? 'Team',
                          ),
                    ];

                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 36),
                      children: [
                        // Invisible: keeps every live score on this page up to date.
                        LiveScoresSync(eventId: eventId),
                        _HeaderCard(
                            event: event,
                            mode: mode,
                            status: status,
                            onShare: share,
                            onEdit: canManage && !ended
                                ? () async {
                                    final saved = await showSpSheet<bool>(
                                      context,
                                      builder: (_) => _EditTournamentSheet(
                                          eventId: eventId,
                                          isFriendly: isFriendly,
                                          event: event),
                                    );
                                    if (saved == true) {
                                      ref.invalidate(
                                          tournamentDetailProvider(eventId));
                                      ref.invalidate(
                                          tournamentMatchProvider(eventId));
                                      ref.invalidate(
                                          tournamentGamesProvider(eventId));
                                    }
                                  }
                                : null),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (myInvite != null) ...[
                                const SizedBox(height: 14),
                                _InviteBanner(
                                    eventId: eventId,
                                    groupId: hostGroupId,
                                    invite: myInvite),
                              ] else if (myTeams.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                _MySquads(
                                    eventId: eventId,
                                    groupId: hostGroupId,
                                    teams: myTeams),
                              ],
                              if (isFriendly) ...[
                                const SizedBox(height: 14),
                                _MatchupCard(
                                  eventId: eventId,
                                  hostRow: hostRow,
                                  guestRow: guestRow,
                                  neutral: neutral,
                                  feeLabel: feeLabel,
                                  canManage: canManage,
                                ),
                                // Owner-console ad spot (anchor "tournament.detail_bottom");
                                // nothing unless set.
                                AdAnchor(
                                    anchor: 'tournament.detail_bottom',
                                    padding: const EdgeInsets.fromLTRB(
                                        20, 14, 20, 0),
                                    // Page links open THIS tournament / group.
                                    context: {
                                      'tournament': {'id': eventId},
                                      'event': {'id': eventId},
                                      if (hostGroupId.isNotEmpty)
                                        'group': {'id': hostGroupId},
                                    }),
                                const SizedBox(height: 14),
                                _MatchSection(
                                  eventId: eventId,
                                  canCreate: canManage,
                                  guestApproved: guestApproved,
                                  neutral: neutral,
                                  category: category,
                                ),
                              ] else ...[
                                // Who can enter: the registration link, its
                                // settings and teams awaiting a decision
                                // (organiser only, multi-team).
                                if (canManage && m['registration'] is Map) ...[
                                  const SizedBox(height: 14),
                                  RegistrationCard(
                                    eventId: eventId,
                                    reg: Map<String, dynamic>.from(m['registration'] as Map),
                                    rows: [
                                      for (final raw in (m['teams'] is List ? m['teams'] as List : const []))
                                        if (raw is Map) Map<String, dynamic>.from(raw),
                                    ],
                                    maxTeams: maxTeams,
                                    ended: ended,
                                    categoryId: category != null ? parseStr(category['id']) : null,
                                  ),
                                ],
                                const SizedBox(height: 14),
                                _TeamsCard(
                                  eventId: eventId,
                                  rows: inTeams,
                                  maxTeams: maxTeams,
                                  canManage: canManage,
                                  ended: ended,
                                  feeLabel: feeLabel,
                                  categoryId: category != null
                                      ? parseStr(category['id'])
                                      : null,
                                  hostGroupId: parseStr(event['groupId']),
                                ),
                                // Owner-console ad spot (anchor "tournament.detail_bottom");
                                // nothing unless set.
                                AdAnchor(
                                    anchor: 'tournament.detail_bottom',
                                    padding: const EdgeInsets.fromLTRB(
                                        20, 14, 20, 0),
                                    // Page links open THIS tournament / group.
                                    context: {
                                      'tournament': {'id': eventId},
                                      'event': {'id': eventId},
                                      if (hostGroupId.isNotEmpty)
                                        'group': {'id': hostGroupId},
                                    }),
                                const SizedBox(height: 14),
                                _MatchesCard(
                                  eventId: eventId,
                                  canManage: canManage,
                                  ended: ended,
                                  approvedPick: approvedPick,
                                  category: category,
                                ),
                                if (canManage && !ended) ...[
                                  const SizedBox(height: 14),
                                  _TournamentVenuesCard(eventId: eventId),
                                ],
                                const SizedBox(height: 14),
                                _AwardsCard(eventId: eventId),
                              ],
                              if (canManage) ...[
                                if (!ended) ...[
                                  const SizedBox(height: 14),
                                  _EndTournamentCard(
                                      eventId: eventId, isFriendly: isFriendly),
                                ],
                                const SizedBox(height: 14),
                                _ManageRow(
                                    eventId: eventId,
                                    ended: ended,
                                    hostGroupId: parseStr(event['groupId'])),
                              ],
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                )),
          ),
          // While loading (or on error) there's no cover to carry the back
          // button — keep one on screen regardless.
          if (t.valueOrNull == null)
            Positioned(
              left: 16,
              top: 12,
              child: SpRoundButton(
                icon: Icons.arrow_back_ios_new_rounded,
                iconSize: 18,
                tooltip: context.l10n.tournament_back,
                onTap: () =>
                    context.canPop() ? context.pop() : context.go('/home'),
              ),
            ),
        ]),
      ),
    );
  }
}

/// [child] as is when [value] renders its (scrollable) data branch, else
/// wrapped so the loader / error can still be pulled.
Widget _pullable(AsyncValue<Object?> value, Widget child) => value.maybeWhen(
      data: (_) => child,
      orElse: () => PullableState(child: child),
    );

String? _fmtMoney(dynamic minor, dynamic currency, dynamic exponent) {
  final v = parseInt(minor);
  final cur = parseStr(currency);
  final exp = parseInt(exponent);
  if (v == null || cur == null || exp == null) return null;
  final major = v / _pow10(exp);
  return '$cur ${major.toStringAsFixed(exp)}';
}

/// 'yyyy-MM-dd' schedule strings render as-is (no timezone round trip).
String _fmtSchedDate(String ymd) {
  final parts = ymd.split('-');
  if (parts.length != 3) return ymd;
  final y = int.tryParse(parts[0]);
  final mo = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || mo == null || d == null) return ymd;
  return formatDayLong(DateTime.utc(y, mo, d));
}

int _pow10(int e) {
  var r = 1;
  for (var i = 0; i < e; i++) {
    r *= 10;
  }
  return r;
}

/// Hand-rolled outline button (the *Button.icon constructors crash this
/// Flutter build's semantics compiler).
/// "Your team has been invited" — the accept/decline decision, shown on the
/// tournament's own page. It used to live only on the guest group's
/// Tournaments tab, so the one screen you'd go to in order to size a
/// tournament up was the one screen where you couldn't answer it.
class _InviteBanner extends ConsumerStatefulWidget {
  const _InviteBanner(
      {required this.eventId, required this.groupId, required this.invite});
  final String eventId;

  /// The HOST group — the first segment of the tournament's own address.
  final String groupId;
  final Map<String, dynamic> invite;

  @override
  ConsumerState<_InviteBanner> createState() => _InviteBannerState();
}

class _InviteBannerState extends ConsumerState<_InviteBanner> {
  bool _busy = false;

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _respond(bool accept) async {
    if (_busy) return;
    if (!accept) {
      // Irreversible: the host would have to invite the team again.
      final sure = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.tournament_declineThisInvitation),
          content: Text(
              l10n.tournament_theHostWillBeTold),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.tournament_keepIt)),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l10n.tournament_decline)),
          ],
        ),
      );
      if (sure != true) return;
      if (!mounted) return;
    }
    setState(() => _busy = true);
    try {
      final id = parseStr(widget.invite['id']) ?? '';
      final repo = ref.read(manageRepositoryProvider);
      final status =
          await repo.respondInvite(id, accept ? 'approve' : 'reject');
      if (status == 'payment_required') {
        final url = await repo.payInvite(id);
        if (!mounted) return;
        final paid = await runHostedCheckout(context, url);
        if (!paid) return;
      } else if (mounted) {
        _snack(status == 'approved'
            ? l10n.tournament_invitationAccepted
            : l10n.tournament_invitationDeclined);
      }
      ref.invalidate(tournamentDetailProvider(widget.eventId));
      ref.invalidate(myTournamentInvitesProvider);
      ref.invalidate(myTournamentsProvider);
      ref.invalidate(myTeamCardsProvider);
      // Accepting is the start of the work: go straight to calling the squad.
      final teamId = parseStr(widget.invite['teamId']);
      if (accept && teamId != null && mounted) {
        context.push(
            '/groups/${widget.groupId}/tournaments/${widget.eventId}/teams/$teamId');
      }
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } catch (e) {
      if (mounted) _snack('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final teamName = parseStr(widget.invite['teamName']) ?? context.l10n.tournament_yourTeam2;
    final fee = _fmtMoney(widget.invite['feeMinor'],
        widget.invite['feeCurrency'], widget.invite['feeCurrencyExponent']);
    final owes = fee != null && parseStr(widget.invite['feeStatus']) != 'paid';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.hero,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const SpIconTile(Icons.mail_outline_rounded,
              bg: Color(0x29FFB57D),
              fg: Color(0xFFFFB57D),
              size: 40,
              iconSize: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(context.l10n.tournament_isInvited(teamName),
                style: TextStyle(
                    color: p.onHero,
                    fontSize: 16,
                    fontWeight: FontWeight.w800)),
          ),
        ]),
        const SizedBox(height: 8),
        Text(
          owes
              ? context.l10n.tournament_itWontAppearOnAnyones2(fee)
              : context.l10n.tournament_itWontAppearOnAnyones,
          style: TextStyle(color: p.heroMuted, fontSize: 12.5, height: 1.4),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: Material(
              color: _busy ? p.onHero.withAlpha(30) : Colors.white,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: _busy ? null : () => _respond(true),
                child: SizedBox(
                  height: 48,
                  child: Center(
                    child: Text(
                        _busy
                            ? context.l10n.tournament_sending
                            : owes
                                ? context.l10n.tournament_payAccept(fee)
                                : context.l10n.tournament_accept,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color:
                                _busy ? p.heroMuted : const Color(0xFF0E1411),
                            fontSize: 14,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Material(
              color: p.onHero.withAlpha(24),
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: _busy ? null : () => _respond(false),
                child: SizedBox(
                  height: 48,
                  child: Center(
                    child: Text(context.l10n.tournament_decline,
                        style: TextStyle(
                            color: p.onHero,
                            fontSize: 14,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// "Your squad" — the way into the tournament-scoped team page.
///
/// That page is where players get called and the formation for THIS event gets
/// set, but the only route to it used to be knowing that a team crest
/// elsewhere on the page was tappable. Anyone who runs a team here (group
/// admin or coach) now gets it as an explicit card.
class _MySquads extends StatelessWidget {
  const _MySquads(
      {required this.eventId, required this.groupId, required this.teams});
  final String eventId;
  final String groupId;
  final List<Map<String, dynamic>> teams;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(children: [
      for (final t in teams)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.accentTint,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    SpIconTile(Icons.shield_outlined,
                        bg: p.surface, fg: p.greenText, size: 40, iconSize: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(parseStr(t['name']) ?? context.l10n.tournament_yourTeam2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: p.ink,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700)),
                            Text(context.l10n.tournament_yourSquadInThisTournament,
                                style: TextStyle(
                                    color: p.greenText, fontSize: 12)),
                          ]),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: SpButton(
                        label: context.l10n.tournament_callPlayersButton,
                        icon: Icons.campaign_rounded,
                        expand: true,
                        onTap: () => context.push(
                            '/groups/$groupId/tournaments/$eventId/teams/${parseStr(t['teamId']) ?? ''}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _OutlineBtn(
                        label: context.l10n.tournament_formation,
                        icon: Icons.grid_view_rounded,
                        expand: true,
                        onTap: () => context.push(
                            '/groups/$groupId/tournaments/$eventId/teams/${parseStr(t['teamId']) ?? ''}/formation'),
                      ),
                    ),
                  ]),
                ]),
          ),
        ),
    ]);
  }
}

class _OutlineBtn extends StatelessWidget {
  const _OutlineBtn({
    required this.label,
    required this.onTap,
    this.icon,
    this.tone,
    this.expand = false,
    this.small = false,
  });
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color? tone;
  final bool expand;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = tone ?? p.ink;
    return Material(
      color: tone != null && tone == p.danger ? p.liveTint : p.surface,
      shape: StadiumBorder(
          side: tone != null && tone == p.danger
              ? BorderSide.none
              : BorderSide(color: p.line)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(
              horizontal: small ? 12 : 16, vertical: small ? 8 : 13),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: small ? 14 : 16, color: c),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: c,
                        fontSize: small ? 12.5 : 14,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Header card — badges, title, date · time · location, description.
// ---------------------------------------------------------------------------

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.event,
    required this.mode,
    required this.status,
    required this.onShare,
    this.onEdit,
  });
  final Map<String, dynamic> event;
  final String mode;
  final String status;
  final VoidCallback onShare;

  /// Organiser's edit, in the cover beside Share — same spot as the event page.
  final VoidCallback? onEdit;

  static const double _coverH = 190;
  static const double _overlap = 50;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final category = event['category'] is Map
        ? Map<String, dynamic>.from(event['category'] as Map)
        : null;
    final modeLabel = mode == 'league'
        ? context.l10n.tournament_league
        : mode == 'multi_team'
            ? context.l10n.tournament_multiTeam
            : context.l10n.tournament_friendly;
    // Same as the event page: the long date, the venue clock with its zone,
    // and the viewer's own time when they're elsewhere ("9:30 AM your time").
    final when = formatEventTimeJson(event);
    final time = when.venueTime == null
        ? ''
        : '${when.venueTime}${when.venueZone != null ? ' ${when.venueZone}' : ''}';
    final location = parseStr(event['locationName']);
    final description = parseStr(event['description']);
    final canPop = context.canPop() || Navigator.of(context).canPop();

    Widget pill(String label, Color bg, Color fg, {bool dot = false}) =>
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
              color: bg, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (dot) ...[
              Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
              const SizedBox(width: 5),
            ],
            Text(label,
                style: TextStyle(
                    color: fg, fontSize: 11.5, fontWeight: FontWeight.w700)),
          ]),
        );

    final statusPill = switch (status) {
      'live' || 'kicked_off' => pill(context.l10n.tournament_live, p.liveTint, p.danger, dot: true),
      'completed' => pill(context.l10n.tournament_finished, p.surface2, p.muted),
      'cancelled' => pill(context.l10n.tournament_cancelled, p.liveTint, p.danger),
      _ => pill(
          status.isEmpty
              ? context.l10n.tournament_upcoming
              : '${status[0].toUpperCase()}${status.substring(1)}',
          p.accentTint,
          p.greenText,
          dot: true),
    };

    final card = GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          pill(modeLabel, p.orangeTint, p.orangeInk),
          if (category != null)
            pill(
                '${parseStr(category['emoji']) ?? ''} ${parseStr(category['name']) ?? ''}'
                    .trim(),
                p.accentTint,
                p.greenText),
          statusPill,
        ]),
        const SizedBox(height: 12),
        Text(parseStr(event['title']) ?? context.l10n.tournament_tournament2,
            style: TextStyle(
                color: p.ink,
                fontSize: 22,
                height: 1.25,
                letterSpacing: -0.3,
                fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        InfoRow(
            Icons.calendar_today_rounded, formatDayLong(event['eventDate'])),
        if (time.isNotEmpty)
          InfoRow(
              Icons.schedule_rounded,
              when.viewerTime != null
                  ? '$time\n${when.viewerTime} your time'
                  : time),
        if (location != null) InfoRow(Icons.place_outlined, location),
        if (description != null) ...[
          const SizedBox(height: 8),
          Text(description,
              style: TextStyle(color: p.muted, fontSize: 13.5, height: 1.5)),
        ],
      ]),
    );

    return Stack(children: [
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: ClipRRect(
          borderRadius:
              const BorderRadius.vertical(bottom: Radius.circular(32)),
          child: Container(
            height: _coverH,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0E1411), Color(0xFF7A3E12)],
              ),
            ),
            child: const Align(
              alignment: Alignment(0.85, -0.2),
              child: Icon(Icons.emoji_events_rounded,
                  size: 120, color: Color(0x1FFFFFFF)),
            ),
          ),
        ),
      ),
      Positioned(
        left: 16,
        top: 12,
        child: SpRoundButton(
          icon: canPop ? Icons.arrow_back_ios_new_rounded : Icons.home_outlined,
          iconSize: canPop ? 18 : 21,
          tooltip: canPop ? context.l10n.tournament_back : context.l10n.tournament_home,
          onTap: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
      ),
      Positioned(
        right: 16,
        top: 12,
        child: Row(children: [
          if (onEdit != null) ...[
            SpRoundButton(
                icon: Icons.edit_outlined, tooltip: context.l10n.tournament_edit2, onTap: onEdit!),
            const SizedBox(width: 8),
          ],
          SpRoundButton(
              icon: Icons.ios_share_rounded, tooltip: context.l10n.tournament_share, onTap: onShare),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, _coverH - _overlap, 16, 0),
        child: card,
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Friendly: Matchup card — Host | ⚔ VS | Guest columns with all-time records,
// then the guest-status / entry-fee / refund row.
// ---------------------------------------------------------------------------

class _MatchupCard extends ConsumerWidget {
  const _MatchupCard({
    required this.eventId,
    required this.hostRow,
    required this.guestRow,
    required this.feeLabel,
    required this.canManage,
    this.neutral = false,
  });
  final String eventId;
  final Map<String, dynamic>? hostRow;
  final Map<String, dynamic>? guestRow;

  /// The group only organises this match: both rows are invited teams
  /// (home / away), so the labels and the status pills say so.
  final bool neutral;
  final String? feeLabel;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final guestStatus = parseStr(guestRow?['status']);
    final homeStatus = neutral ? parseStr(hostRow?['status']) : null;
    final guestFeeStatus = parseStr(guestRow?['feeStatus']);
    final guestRowId = parseStr(guestRow?['id']);

    final feeSuffix = guestFeeStatus == 'paid'
        ? ' · paid'
        : guestFeeStatus == 'refunded'
            ? ' · refunded'
            // `none` with a fee set = owed too (a fee checkout that failed
            // to start goes back to `none`; payments step 3).
            : guestFeeStatus == 'pending' || guestFeeStatus == 'none'
                ? ' · unpaid'
                : '';

    return GlassCard(
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: _TeamCol(
                  label: neutral ? context.l10n.tournament_home : context.l10n.tournament_host,
                  row: hostRow,
                  eventId: eventId)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(children: [
              const SizedBox(height: 40),
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration:
                    BoxDecoration(color: p.hero, shape: BoxShape.circle),
                child: Text('VS',
                    style: TextStyle(
                        color: p.onHero,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
          Expanded(
              child: _TeamCol(
                  label: neutral ? context.l10n.tournament_away : context.l10n.tournament_guest,
                  row: guestRow,
                  eventId: eventId)),
        ]),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.only(top: 12),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: p.surface2)),
          ),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (homeStatus != null)
                SpBadge(
                  context.l10n.tournament_home3(homeStatus),
                  tone: homeStatus == 'approved'
                      ? p.accent
                      : homeStatus == 'rejected'
                          ? p.danger
                          : p.amber,
                ),
              if (guestStatus != null)
                SpBadge(
                  '${neutral ? 'Away' : 'Guest'}: $guestStatus',
                  tone: guestStatus == 'approved'
                      ? p.accent
                      : guestStatus == 'rejected'
                          ? p.danger
                          : p.amber,
                ),
              if (feeLabel != null)
                SpBadge(context.l10n.tournament_entryFee2(feeLabel ?? '', feeSuffix),
                    icon: Icons.confirmation_num_outlined),
              if (canManage && guestFeeStatus == 'paid' && guestRowId != null)
                _OutlineBtn(
                  label: context.l10n.tournament_refundFee,
                  icon: Icons.replay_rounded,
                  tone: p.danger,
                  small: true,
                  onTap: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(l10n.tournament_refundThisEntryFee),
                        content: Text(
                            l10n.tournament_theTeamGetsItsEntry2),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: Text(l10n.tournament_keepIt)),
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: Text(l10n.tournament_refund)),
                        ],
                      ),
                    );
                    if (ok != true) return;
                    try {
                      await ref
                          .read(tournamentsRepositoryProvider)
                          .refundFee(eventId, guestRowId);
                      ref.invalidate(tournamentDetailProvider(eventId));
                      messenger.showSnackBar(SnackBar(
                          content: Text(
                              l10n.tournament_entryFeeRefundedSportPadisProcessing)));
                    } catch (e) {
                      messenger.showSnackBar(SnackBar(content: Text('$e')));
                    }
                  },
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

class _TeamCol extends StatelessWidget {
  const _TeamCol(
      {required this.label, required this.row, required this.eventId});
  final String label;
  final Map<String, dynamic>? row;
  final String eventId;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final team = row?['team'] is Map
        ? Map<String, dynamic>.from(row!['team'] as Map)
        : null;
    final record = row?['record'] is Map
        ? Map<String, dynamic>.from(row!['record'] as Map)
        : null;
    final played = parseInt(record?['played']) ?? 0;
    final teamId = team != null ? parseStr(team['id']) : null;

    final col = Column(children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: label == 'Host' ? p.orangeTint : p.surface2,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(label,
            style: TextStyle(
                color: label == 'Host' ? p.orangeInk : p.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700)),
      ),
      const SizedBox(height: 10),
      Crest(
        logoUrl: team != null ? parseStr(team['logoUrl']) : null,
        kitPrimary: team != null ? parseStr(team['kitPrimary']) : null,
        kitSecondary: team != null ? parseStr(team['kitSecondary']) : null,
        label: team != null ? (parseStr(team['name']) ?? label) : label,
        size: 64,
      ),
      const SizedBox(height: 6),
      Text(
        team != null ? (parseStr(team['name']) ?? context.l10n.tournament_tbd) : context.l10n.tournament_tbd,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            color: p.ink,
            fontSize: 14,
            height: 1.25,
            fontWeight: FontWeight.w700),
      ),
      if (team != null && parseStr(team['username']) != null)
        Text('@${parseStr(team['username'])}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.muted, fontSize: 11)),
      if (team != null && parseStr(team['groupName']) != null)
        Text(parseStr(team['groupName'])!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.muted, fontSize: 11)),
      // The league this team is playing in right now, if any.
      if (team != null) TeamLeagueLineFor(teamId: parseStr(team['id'])),
      if (played > 0)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            context.l10n.tournament_pWDL2(played, parseInt(record?['won']) ?? 0, parseInt(record?['drawn']) ?? 0, parseInt(record?['lost']) ?? 0, parseInt(record?['goalsFor']) ?? 0, parseInt(record?['goalsAgainst']) ?? 0),
            style: TextStyle(
                color: p.muted, fontSize: 10, fontWeight: FontWeight.w600),
          ),
        ),
    ]);

    if (teamId == null) return col;
    // Open the team AS IT IS IN THIS TOURNAMENT (squad, event formation,
    // games) — not its general profile.
    final groupId = team != null ? parseStr(team['groupId']) : null;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context
          .push('/groups/${groupId ?? '-'}/tournaments/$eventId/teams/$teamId'),
      child: Padding(padding: const EdgeInsets.all(4), child: col),
    );
  }
}

// ---------------------------------------------------------------------------
// Friendly: Match section — heading + create button, empty states, and the
// match card (status/schedule/edit time, line-up clash, officiant,
// accept/decline, open/view, reset).
// ---------------------------------------------------------------------------

class _MatchSection extends ConsumerWidget {
  const _MatchSection({
    required this.eventId,
    required this.canCreate,
    required this.guestApproved,
    required this.category,
    this.neutral = false,
  });
  final String eventId;
  final bool canCreate;
  final bool guestApproved;
  final Map<String, dynamic>? category;

  /// The group only organises this match — both sides are invited teams.
  final bool neutral;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final matchAsync = ref.watch(tournamentMatchProvider(eventId));
    final match = matchAsync.valueOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SpSectionTitle(context.l10n.tournament_match),
        const SizedBox(height: 10),
        if (matchAsync.isLoading && match == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (match == null)
          GlassCard(
            padding: const EdgeInsets.all(22),
            child: Column(children: [
              const SpIconTile(Icons.sports_soccer_rounded,
                  size: 52, iconSize: 24),
              const SizedBox(height: 10),
              Text(
                guestApproved
                    ? canCreate
                        ? context.l10n.tournament_noMatchGameYetCreate
                        : context.l10n.tournament_theMatchGameHasntBeen
                    : neutral
                        ? context.l10n.tournament_theMatchGameUnlocksOnce
                        : context.l10n.tournament_theMatchGameUnlocksOnce2,
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted, fontSize: 13, height: 1.4),
              ),
              if (canCreate && guestApproved) ...[
                const SizedBox(height: 14),
                SpButton(
                  label: context.l10n.tournament_createMatchGame,
                  icon: Icons.flag_outlined,
                  onTap: () => _CreateMatchSheet.show(context,
                      eventId: eventId, category: category),
                ),
              ],
            ]),
          )
        else
          _matchCard(context, ref, match),
      ],
    );
  }

  Widget _matchCard(
      BuildContext context, WidgetRef ref, Map<String, dynamic> m) {
    final p = context.palette;
    final status = parseStr(m['status']) ?? 'scheduled';
    final gameId = parseStr(m['gameId']);
    final officiant = m['officiant'] is Map
        ? Map<String, dynamic>.from(m['officiant'] as Map)
        : null;
    final officiants = m['officiants'] is List
        ? [
            for (final o in m['officiants'] as List)
              if (o is Map) Map<String, dynamic>.from(o)
          ]
        : const <Map<String, dynamic>>[];
    final confirmed =
        officiants.where((o) => parseStr(o['status']) == 'approved').length;
    final matchTeams = m['teams'] is List
        ? [
            for (final t in m['teams'] as List)
              if (t is Map) Map<String, dynamic>.from(t)
          ]
        : const <Map<String, dynamic>>[];
    final canRespond = m['viewerCanRespond'] == true;
    final canOfficiate = m['viewerCanOfficiate'] == true;
    final canAddOfficiants = m['canAddOfficiants'] == true;
    final isHostAdmin = m['isHostAdmin'] == true;
    final schedule = [
      if (parseStr(m['scheduledDate']) != null)
        _fmtSchedDate(parseStr(m['scheduledDate'])!),
      if (parseStr(m['scheduledTime']) != null)
        formatTime12(parseStr(m['scheduledTime'])!),
    ].join(' · ');
    final conflicts = m['starterConflicts'] is List
        ? [
            for (final c in m['starterConflicts'] as List)
              if (c is Map) Map<String, dynamic>.from(c)
          ]
        : const <Map<String, dynamic>>[];

    Future<void> act(Future<void> Function() op) async {
      try {
        await op();
        ref.invalidate(tournamentMatchProvider(eventId));
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$e')));
        }
      }
    }

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Score first — on a live match it's the only thing most people
          // open this page for.
          if (matchTeams.isNotEmpty) ...[
            _Scoreboard(
              teams: matchTeams,
              status: status,
              clock: m['clock'],
              scheduled: schedule.isEmpty ? 'TBD' : schedule,
            ),
            const SizedBox(height: 10),
          ],
          Row(children: [
            SpIconTile(Icons.calendar_today_rounded,
                size: 34, iconSize: 16, fg: p.greenText),
            const SizedBox(width: 10),
            Expanded(
              child: Text(schedule.isEmpty ? context.l10n.tournament_timeToBeSet : schedule,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: p.ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600)),
            ),
            if (isHostAdmin && status == 'scheduled' && gameId != null)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _ScheduleSheet.show(context,
                    eventId: eventId,
                    gameId: gameId,
                    initialDate: parseStr(m['scheduledDate']),
                    initialTime: parseStr(m['scheduledTime'])),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text(context.l10n.tournament_editTime,
                      style: TextStyle(
                          color: p.greenText,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700)),
                ),
              ),
          ]),
          if (conflicts.isNotEmpty && gameId != null) ...[
            const SizedBox(height: 10),
            _ConflictsBlock(
              eventId: eventId,
              gameId: gameId,
              conflicts: conflicts,
              benchByTeam: m['benchByTeam'] is Map
                  ? Map<String, dynamic>.from(m['benchByTeam'] as Map)
                  : const {},
              canResolve: m['viewerCanResolveLineup'] == true,
            ),
          ],
          Divider(height: 26, color: p.surface2),
          Row(children: [
            Expanded(
              child: Text(
                officiants.isEmpty
                    ? context.l10n.tournament_officiants
                    : context.l10n.tournament_officiantsConfirmed(confirmed, officiants.length),
                style: TextStyle(
                    color: p.ink, fontSize: 14.5, fontWeight: FontWeight.w700),
              ),
            ),
            if (canAddOfficiants && gameId != null)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () async {
                  final sent = await AddOfficiantsSheet.show(context,
                      eventId: eventId,
                      gameId: gameId,
                      exclude: [
                        for (final o in officiants)
                          if (parseStr(o['userId']) != null)
                            parseStr(o['userId'])!
                      ]);
                  if (sent) ref.invalidate(tournamentMatchProvider(eventId));
                },
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.add_rounded, size: 16, color: p.greenText),
                    const SizedBox(width: 2),
                    Text(context.l10n.tournament_add,
                        style: TextStyle(
                            color: p.greenText,
                            fontSize: 13,
                            fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
          ]),
          const SizedBox(height: 6),
          if (officiants.isEmpty)
            Text(
              officiant != null
                  ? parseStr(officiant['label']) ?? '—'
                  : canAddOfficiants
                      ? context.l10n.tournament_noOneAskedYetAnyone
                      : context.l10n.tournament_noOfficiantAssigned,
              style: TextStyle(color: p.muted, fontSize: 12.5),
            )
          else
            Column(children: [
              for (final o in officiants)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: p.surface2,
                  ),
                  child: Row(children: [
                    Icon(Icons.sports_rounded, size: 16, color: p.muted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(parseStr(o['label']) ?? context.l10n.tournament_officiant,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: p.ink,
                              fontSize: 13,
                              fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 6),
                    SpBadge(
                      parseStr(o['status']) == 'approved'
                          ? context.l10n.tournament_confirmed
                          : parseStr(o['status']) == 'rejected'
                              ? context.l10n.tournament_declined2
                              : context.l10n.tournament_pending,
                      tone: parseStr(o['status']) == 'approved'
                          ? p.accent
                          : parseStr(o['status']) == 'rejected'
                              ? p.danger
                              : p.amber,
                    ),
                  ]),
                ),
            ]),
          if (canRespond && gameId != null) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: SpButton(
                  label: context.l10n.tournament_acceptOfficiating,
                  icon: Icons.check_rounded,
                  expand: true,
                  onTap: () => act(() => ref
                      .read(tournamentsRepositoryProvider)
                      .respondOfficiant(eventId, gameId, true)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _OutlineBtn(
                  label: context.l10n.tournament_decline,
                  expand: true,
                  onTap: () => act(() => ref
                      .read(tournamentsRepositoryProvider)
                      .respondOfficiant(eventId, gameId, false)),
                ),
              ),
            ]),
          ],
          if (gameId != null) ...[
            const SizedBox(height: 12),
            SpButton(
              label: canOfficiate ? context.l10n.tournament_openManageMatch : context.l10n.tournament_viewMatch,
              icon: Icons.north_east_rounded,
              expand: true,
              onTap: () => context.push('/games/$gameId'),
            ),
          ],
          if (isHostAdmin) ...[
            const SizedBox(height: 6),
            Center(
              child: InkWell(
                onTap: () => _confirmReset(context, ref),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Text(context.l10n.tournament_resetMatch,
                      style: TextStyle(
                          color: p.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tournament_resetThisMatch),
        content: Text(
            l10n.tournament_thisDeletesTheCurrentMatch2),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.tournament_keepIt)),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.tournament_resetMatch)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(tournamentsRepositoryProvider).resetMatch(eventId);
      ref.invalidate(tournamentMatchProvider(eventId));
      messenger.showSnackBar(SnackBar(
          content: Text(
              l10n.tournament_matchResetCreateItAgain)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

/// The web line-up clash block: a starter on both teams must be benched (or
/// substituted) on one side before kickoff.
/// Big centred scoreboard for one match — crest, name, score, state.
/// Used at the top of the friendly match card; a live game shows the pulsing
/// pip and the board clock instead of the kickoff time.
class _Scoreboard extends StatelessWidget {
  const _Scoreboard({
    required this.teams,
    required this.status,
    required this.clock,
    required this.scheduled,
  });

  final List<Map<String, dynamic>> teams;
  final String status;
  final dynamic clock;
  final String scheduled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Map<String, dynamic>? home;
    Map<String, dynamic>? away;
    for (final t in teams) {
      if (t['isHome'] == true && home == null) {
        home = t;
      } else {
        away ??= t;
      }
    }
    home ??= teams.isNotEmpty ? teams[0] : null;
    away ??= teams.length > 1 ? teams[1] : null;
    final live = status == 'live';
    final showScore = live || status == 'completed';

    Map<String, dynamic>? teamOf(Map<String, dynamic>? row) =>
        row?['team'] is Map
            ? Map<String, dynamic>.from(row!['team'] as Map)
            : null;

    Widget side(Map<String, dynamic>? row) {
      final t = teamOf(row);
      final name = t != null ? (parseStr(t['name']) ?? 'TBD') : 'TBD';
      return Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Crest(
            logoUrl: t != null ? parseStr(t['logoUrl']) : null,
            kitPrimary: t != null ? parseStr(t['kitPrimary']) : null,
            kitSecondary: t != null ? parseStr(t['kitSecondary']) : null,
            label: name,
            size: 52,
          ),
          const SizedBox(height: 8),
          Text(name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: p.onHero,
                  fontSize: 13,
                  height: 1.25,
                  fontWeight: FontWeight.w700)),
        ]),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: p.hero,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        side(home),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              showScore
                  ? '${parseInt(home?['score']) ?? 0}–${parseInt(away?['score']) ?? 0}'
                  : 'vs',
              style: TextStyle(
                  color: showScore ? p.onHero : p.heroMuted,
                  fontSize: showScore ? 38 : 16,
                  height: 1.1,
                  letterSpacing: showScore ? -1 : 0,
                  fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 3),
            if (live)
              Row(mainAxisSize: MainAxisSize.min, children: [
                const LivePip(color: Color(0xFFFF8A84)),
                const SizedBox(width: 4),
                Text(matchClockText(clock) ?? context.l10n.tournament_live4,
                    style: const TextStyle(
                        color: Color(0xFFFF8A84),
                        fontSize: 11,
                        fontWeight: FontWeight.w800)),
              ])
            else if (status == 'completed' || status == 'abandoned')
              Text(
                status == 'completed' ? context.l10n.tournament_fullTime2 : context.l10n.tournament_abandoned2,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Color(0xFF6EDC9E),
                    fontSize: 11,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w700),
              ),
          ]),
        ),
        side(away),
      ]),
        // The kickoff on its own line under team-vs-team: a long date in the
        // middle column squeezed the away crest against the card edge.
        if (!live) ...[
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.calendar_today_rounded, size: 12, color: p.heroMuted),
            const SizedBox(width: 5),
            Flexible(
              child: Text(scheduled,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: TextStyle(
                      color: status == 'scheduled'
                          ? const Color(0xFF6EDC9E)
                          : p.heroMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ),
          ]),
        ],
      ]),
    );
  }
}

class _ConflictsBlock extends ConsumerWidget {
  const _ConflictsBlock({
    required this.eventId,
    required this.gameId,
    required this.conflicts,
    required this.benchByTeam,
    required this.canResolve,
  });
  final String eventId;
  final String gameId;
  final List<Map<String, dynamic>> conflicts;
  final Map<String, dynamic> benchByTeam;
  final bool canResolve;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;

    Future<void> subOff(String teamId, String playerId,
        {String? swapInPlayerId}) async {
      final messenger = ScaffoldMessenger.of(context);
      try {
        await ref.read(tournamentsRepositoryProvider).subOffStarter(eventId,
            gameId: gameId,
            teamId: teamId,
            playerId: playerId,
            swapInPlayerId: swapInPlayerId);
        ref.invalidate(tournamentMatchProvider(eventId));
        messenger
            .showSnackBar(SnackBar(content: Text(l10n.tournament_lineUpUpdated)));
      } catch (e) {
        messenger.showSnackBar(SnackBar(content: Text('$e')));
      }
    }

    Future<void> pickSub(String teamId, String playerId,
        List<Map<String, dynamic>> bench) async {
      final chosen = await showSpSheet<String>(
        context,
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.tournament_subOn,
                style: TextStyle(
                    color: p.ink, fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (final b in bench)
              ListTile(
                dense: true,
                title: Text(parseStr(b['name']) ?? l10n.tournament_player2,
                    style: TextStyle(color: p.ink, fontSize: 14)),
                onTap: () => Navigator.pop(ctx, parseStr(b['playerId'])),
              ),
          ],
        ),
      );
      if (chosen != null && context.mounted) {
        await subOff(teamId, playerId, swapInPlayerId: chosen);
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.danger.withAlpha(102)),
        color: p.danger.withAlpha(13),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: p.danger),
          const SizedBox(width: 6),
          Expanded(
            child: Text(context.l10n.tournament_lineUpClashCantStart,
                style: TextStyle(
                    color: p.danger,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 4),
        Text(
          context.l10n.tournament_aPlayerCantStartFor2,
          style: TextStyle(color: p.muted, fontSize: 12),
        ),
        for (final c in conflicts) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: p.surface,
            ),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(parseStr(c['name']) ?? context.l10n.tournament_player2,
                  style: TextStyle(
                      color: p.ink,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600)),
              if (canResolve) ...[
                const SizedBox(height: 4),
                Text(
                  context.l10n.tournament_pickTheTeamTheyShould2,
                  style: TextStyle(color: p.muted, fontSize: 11),
                ),
                for (final t in (c['teams'] is List
                    ? [
                        for (final x in c['teams'] as List)
                          if (x is Map) Map<String, dynamic>.from(x)
                      ]
                    : const <Map<String, dynamic>>[])) ...[
                  const SizedBox(height: 6),
                  Builder(builder: (context) {
                    final teamId = parseStr(t['teamId']) ?? '';
                    final playerId = parseStr(c['playerId']) ?? '';
                    final bench = benchByTeam[teamId] is List
                        ? [
                            for (final b in benchByTeam[teamId] as List)
                              if (b is Map) Map<String, dynamic>.from(b)
                          ]
                        : const <Map<String, dynamic>>[];
                    return Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: p.line),
                      ),
                      child: Row(children: [
                        Expanded(
                          child: Text(parseStr(t['name']) ?? context.l10n.tournament_team,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: p.ink,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600)),
                        ),
                        _OutlineBtn(
                          label: context.l10n.tournament_bench,
                          icon: Icons.person_remove_outlined,
                          small: true,
                          onTap: () => subOff(teamId, playerId),
                        ),
                        if (bench.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          _OutlineBtn(
                            label: context.l10n.tournament_subOn,
                            small: true,
                            onTap: () => pickSub(teamId, playerId, bench),
                          ),
                        ],
                      ]),
                    );
                  }),
                ],
              ] else ...[
                const SizedBox(height: 4),
                Text(
                  context.l10n.tournament_startingForAnAdminOr((c['teams'] is List ? [
                      for (final x in c['teams'] as List)
                        if (x is Map) parseStr((x)['name']) ?? ''
                    ] : const <String>[]).join(' & ')),
                  style: TextStyle(color: p.muted, fontSize: 11),
                ),
              ],
            ]),
          ),
        ],
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Multi-team / league: Teams card — "Teams n/max" + Invite team, then rows.
// ---------------------------------------------------------------------------

class _TeamsCard extends ConsumerWidget {
  const _TeamsCard({
    required this.eventId,
    required this.rows,
    required this.maxTeams,
    required this.canManage,
    required this.ended,
    required this.feeLabel,
    required this.categoryId,
    required this.hostGroupId,
  });
  final String eventId;
  final List<Map<String, dynamic>> rows;
  final int maxTeams;
  final bool canManage;
  final bool ended;
  final String? feeLabel;
  final String? categoryId;
  final String? hostGroupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text(context.l10n.tournament_teams,
            style: TextStyle(
                color: p.ink, fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
              color: p.surface2, borderRadius: BorderRadius.circular(999)),
          child: Text('${rows.length}/$maxTeams',
              style: TextStyle(
                  color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w700)),
        ),
        const Spacer(),
        if (canManage && !ended && rows.length < maxTeams)
          _OutlineBtn(
            label: context.l10n.tournament_inviteTeam,
            icon: Icons.add,
            small: true,
            onTap: () => _InviteTeamSheet.show(context,
                eventId: eventId,
                categoryId: categoryId,
                hostGroupId: hostGroupId,
                existingTeamIds: [
                  for (final r in rows)
                    if (r['team'] is Map)
                      parseStr((r['team'] as Map)['id']) ?? ''
                ]),
          ),
      ]),
      const SizedBox(height: 10),
      if (rows.isEmpty)
        GlassCard(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: Text(context.l10n.tournament_noTeamsYet,
                style: TextStyle(color: p.muted, fontSize: 13)),
          ),
        )
      else
        SpListCard(children: [
          for (final r in rows) _teamRow(context, r),
        ]),
    ]);
  }

  Widget _teamRow(BuildContext context, Map<String, dynamic> r) {
    final p = context.palette;
    final team =
        r['team'] is Map ? Map<String, dynamic>.from(r['team'] as Map) : null;
    final role = parseStr(r['role']);
    final status = parseStr(r['status']) ?? 'pending';
    final feeStatus = parseStr(r['feeStatus']);
    final teamId = team != null ? parseStr(team['id']) : null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: teamId != null
            ? () => context.push(
                '/groups/${parseStr(team?['groupId']) ?? hostGroupId ?? '-'}/tournaments/$eventId/teams/$teamId')
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(children: [
            Crest(
              logoUrl: team != null ? parseStr(team['logoUrl']) : null,
              kitPrimary: team != null ? parseStr(team['kitPrimary']) : null,
              kitSecondary:
                  team != null ? parseStr(team['kitSecondary']) : null,
              label: team != null ? (parseStr(team['name']) ?? context.l10n.tournament_team) : context.l10n.tournament_team,
              size: 44,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      team != null
                          ? (parseStr(team['name']) ?? context.l10n.tournament_team)
                          : context.l10n.tournament_team,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: p.ink,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700),
                    ),
                    Text(
                      [
                        if (team != null && parseStr(team['username']) != null)
                          '@${parseStr(team['username'])}',
                        if (team != null && parseStr(team['groupName']) != null)
                          parseStr(team['groupName'])!,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted, fontSize: 12),
                    ),
                    TeamLeagueLineFor(teamId: teamId),
                  ]),
            ),
            const SizedBox(width: 6),
            role == 'host'
                ? SpBadge(context.l10n.tournament_host, tone: p.orange)
                : SpBadge(
                    status == 'pending' && r['source'] == 'registration' ? 'awaiting approval' : status,
                    tone: status == 'approved'
                        ? p.accent
                        : status == 'rejected'
                            ? p.danger
                            : p.amber,
                  ),
            if (feeLabel != null && role != 'host') ...[
              const SizedBox(width: 6),
              Text(
                feeStatus == 'paid'
                    ? context.l10n.tournament_paid2
                    : feeStatus == 'refunded'
                        ? context.l10n.tournament_refunded2
                        // `none` with a fee set = owed too (a failed fee
                        // checkout goes back to `none`; payments step 3).
                        : feeStatus == 'pending' || feeStatus == 'none'
                            ? context.l10n.tournament_unpaid2
                            : '',
                style: TextStyle(color: p.muted, fontSize: 10.5),
              ),
            ],
            Icon(Icons.chevron_right_rounded, size: 20, color: p.muted),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Multi-team / league: Matches card — create button + home vs away rows.
// ---------------------------------------------------------------------------

class _MatchesCard extends ConsumerWidget {
  const _MatchesCard({
    required this.eventId,
    required this.canManage,
    required this.ended,
    required this.approvedPick,
    required this.category,
  });
  final String eventId;
  final bool canManage;
  final bool ended;
  final List<({String id, String name})> approvedPick;
  final Map<String, dynamic>? category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final gamesAsync = ref.watch(tournamentGamesProvider(eventId));
    final games = gamesAsync.valueOrNull ?? const <Map<String, dynamic>>[];
    final venues = canManage
        ? VenuesData.fromJson(ref.watch(tournamentVenuesProvider(eventId)).valueOrNull ?? const {}).venues
        : const <VenueItem>[];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text(context.l10n.tournament_matches,
            style: TextStyle(
                color: p.ink, fontSize: 17, fontWeight: FontWeight.w700)),
        const Spacer(),
        if (canManage && !ended && approvedPick.length >= 2)
          _OutlineBtn(
            label: context.l10n.tournament_createMatch,
            icon: Icons.add,
            small: true,
            onTap: () => _CreateMatchSheet.show(context,
                eventId: eventId, category: category, teams: approvedPick, venues: venues),
          ),
      ]),
      const SizedBox(height: 10),
      if (gamesAsync.isLoading && games.isEmpty)
        const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (games.isEmpty)
        GlassCard(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: Text(
              approvedPick.length >= 2
                  ? context.l10n.tournament_noMatchesYetCreateOne
                  : context.l10n.tournament_onceAtLeastTwoTeams,
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, fontSize: 13, height: 1.4),
            ),
          ),
        )
      else
        SpListCard(children: [
          for (final g in games) _gameRow(context, g, venues),
        ]),
    ]);
  }

  Widget _gameRow(BuildContext context, Map<String, dynamic> g, List<VenueItem> venues) {
    final p = context.palette;
    final venue = g['venue'] is Map ? Map<String, dynamic>.from(g['venue'] as Map) : null;
    final status = parseStr(g['status']) ?? 'scheduled';
    final gameId = parseStr(g['gameId']);
    final teams = g['teams'] is List
        ? [
            for (final t in g['teams'] as List)
              if (t is Map) Map<String, dynamic>.from(t)
          ]
        : const <Map<String, dynamic>>[];
    Map<String, dynamic>? home;
    Map<String, dynamic>? away;
    for (final t in teams) {
      if (t['isHome'] == true && home == null) {
        home = t;
      } else {
        away ??= t;
      }
    }
    home ??= teams.isNotEmpty ? teams[0] : null;
    away ??= teams.length > 1 ? teams[1] : null;
    final showScore = status == 'live' || status == 'completed';
    final schedule = [
      if (parseStr(g['scheduledDate']) != null)
        _fmtSchedDate(parseStr(g['scheduledDate'])!),
      if (parseStr(g['scheduledTime']) != null)
        formatTime12(parseStr(g['scheduledTime'])!),
    ].join(' · ');

    Map<String, dynamic>? teamOf(Map<String, dynamic>? row) =>
        row?['team'] is Map
            ? Map<String, dynamic>.from(row!['team'] as Map)
            : null;
    final ht = teamOf(home);
    final at = teamOf(away);

    Widget crest(Map<String, dynamic>? t) => Crest(
          logoUrl: t != null ? parseStr(t['logoUrl']) : null,
          kitPrimary: t != null ? parseStr(t['kitPrimary']) : null,
          kitSecondary: t != null ? parseStr(t['kitSecondary']) : null,
          label: t != null ? (parseStr(t['name']) ?? context.l10n.tournament_tbd) : context.l10n.tournament_tbd,
          size: 32,
        );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: gameId != null ? () => context.push('/games/$gameId') : null,
        onLongPress: canManage && !ended && status == 'scheduled' && gameId != null
            ? () => _ScheduleSheet.show(context,
                eventId: eventId,
                gameId: gameId,
                initialDate: parseStr(g['scheduledDate']),
                initialTime: parseStr(g['scheduledTime']),
                venues: venues,
                initialVenueId: parseStr(venue?['id']))
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          child: Column(children: [
          Row(children: [
            Expanded(
              child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                Flexible(
                  child: Text(
                    ht != null ? (parseStr(ht['name']) ?? context.l10n.tournament_tbd) : context.l10n.tournament_tbd,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: p.ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 6),
                crest(ht),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(children: [
                Text(
                  showScore
                      ? '${parseInt(home?['score']) ?? 0}–${parseInt(away?['score']) ?? 0}'
                      : 'vs',
                  style: TextStyle(
                      color: status == 'live'
                          ? p.danger
                          : showScore
                              ? p.ink
                              : p.muted,
                      fontSize: showScore ? 17 : 12,
                      fontWeight: FontWeight.w800),
                ),
                if (status == 'live')
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    LivePip(color: p.danger),
                    const SizedBox(width: 3),
                    Text(matchClockText(g['clock']) ?? context.l10n.tournament_live4,
                        style: TextStyle(
                            color: p.danger,
                            fontSize: 9,
                            fontWeight: FontWeight.w800)),
                  ])
                else if (status == 'completed')
                  Text(context.l10n.tournament_ft, style: TextStyle(color: p.muted, fontSize: 9)),
              ]),
            ),
            Expanded(
              child: Row(children: [
                crest(at),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    at != null ? (parseStr(at['name']) ?? context.l10n.tournament_tbd) : context.l10n.tournament_tbd,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: p.ink,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600),
                  ),
                ),
              ]),
            ),
            if (canManage && !ended && status == 'scheduled' && gameId != null)
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: context.l10n.tournament_kickOffVenue,
                icon: Icon(Icons.edit_outlined, size: 17, color: p.muted),
                onPressed: () => _ScheduleSheet.show(context,
                    eventId: eventId,
                    gameId: gameId,
                    initialDate: parseStr(g['scheduledDate']),
                    initialTime: parseStr(g['scheduledTime']),
                    venues: venues,
                    initialVenueId: parseStr(venue?['id'])),
              ),
          ]),
          if (status != 'live')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.schedule_rounded, size: 12, color: p.muted),
                const SizedBox(width: 3),
                Flexible(
                  child: Text(schedule.isEmpty ? context.l10n.tournament_kickoffTbd : schedule,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          if (venue != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.place_outlined, size: 12, color: p.muted),
                const SizedBox(width: 3),
                Flexible(
                  child: Text(parseStr(venue['name']) ?? context.l10n.tournament_venue,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 11)),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Host: the tournament's venues (web tournament page → Venues).
class _TournamentVenuesCard extends ConsumerWidget {
  const _TournamentVenuesCard({required this.eventId});
  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = ref.watch(tournamentVenuesProvider(eventId));
    final data = VenuesData.fromJson(q.valueOrNull ?? const {});
    if (q.valueOrNull == null || !data.ready) return const SizedBox.shrink();
    final repo = ref.read(tournamentsRepositoryProvider);
    int n(Map<String, dynamic> r, String k) => r[k] is num ? (r[k] as num).toInt() : 0;
    Future<String?> run(Map<String, dynamic> body, String Function(Map<String, dynamic> r) msg) async {
      final r = await repo.act(eventId, body);
      ref.invalidate(tournamentVenuesProvider(eventId));
      ref.invalidate(tournamentGamesProvider(eventId));
      ref.invalidate(tournamentDetailProvider(eventId));
      return msg(r);
    }

    return VenuesPanel(
      data: data,
      noun: 'match',
      actions: VenueActions(
        add: (b) => run({'action': 'addVenue', ...b}, (r) {
          final c = n(r, 'placed');
          return c > 0 ? l10n.tournament_venueAddedMatchesPlaced(c) : l10n.tournament_venueAdded;
        }),
        update: (id, b) => run({'action': 'updateVenue', 'venueId': id, ...b}, (r) {
          final c = n(r, 'updated');
          return c > 0 ? l10n.tournament_savedMatchesUpdated(c) : l10n.tournament_saved;
        }),
        archive: (id, to) => run({'action': 'archiveVenue', 'venueId': id, 'moveToVenueId': to}, (r) {
          final c = n(r, 'moved');
          return c > 0 ? l10n.tournament_movedMatchesAndArchived(c) : l10n.tournament_venueArchived;
        }),
        restore: (id) => run({'action': 'restoreVenue', 'venueId': id}, (_) => l10n.tournament_venueRestored),
        placeUnplaced: (venueId) => run({'action': 'placeMatches', 'gameIds': data.unplacedIds, 'venueId': venueId}, (r) {
          final c = n(r, 'placed');
          return l10n.tournament_matchesPlaced(c);
        }),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Awards card — provisional/final award tiles.
// ---------------------------------------------------------------------------

class _AwardsCard extends ConsumerWidget {
  const _AwardsCard({required this.eventId});
  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final data = ref.watch(tournamentAwardsProvider(eventId)).valueOrNull;
    if (data == null) return const SizedBox.shrink();
    final isFinal = parseStr(data['eventStatus']) == 'completed';
    final gamesCounted = parseInt(data['gamesCounted']) ?? 0;
    final awards = data['awards'] is List
        ? [
            for (final a in data['awards'] as List)
              if (a is Map) Map<String, dynamic>.from(a)
          ]
        : const <Map<String, dynamic>>[];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text(context.l10n.tournament_awards,
            style: TextStyle(
                color: p.ink, fontSize: 17, fontWeight: FontWeight.w700)),
        const Spacer(),
        SpBadge(isFinal ? context.l10n.tournament_finalLabel : context.l10n.tournament_provisional,
            tone: isFinal ? p.accent : p.orange),
      ]),
      if (gamesCounted == 0) ...[
        const SizedBox(height: 10),
        GlassCard(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            SpIconTile(Icons.emoji_events_outlined,
                bg: p.orangeTint, fg: p.orangeInk, size: 50, iconSize: 24),
            const SizedBox(height: 10),
            Text(context.l10n.tournament_awardsAppearHereAsMatch,
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted, fontSize: 13)),
          ]),
        ),
      ] else ...[
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.15,
          children: [for (final a in awards) _awardTile(context, ref, a)],
        ),
        if (!isFinal)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              context.l10n.tournament_theseUpdateAsMatchesFinish2,
              style: TextStyle(color: p.muted, fontSize: 12, height: 1.4),
            ),
          ),
      ],
    ]);
  }

  Widget _awardTile(
      BuildContext context, WidgetRef ref, Map<String, dynamic> a) {
    final p = context.palette;
    final winner = a['winner'] is Map
        ? Map<String, dynamic>.from(a['winner'] as Map)
        : null;
    // The winner's user id — tap the tile to open their profile.
    final winnerId = winner == null
        ? null
        : parseStr(winner['playerId']) ?? parseStr(winner['userId']);
    return GlassCard(
      padding: const EdgeInsets.all(14),
      onTap: winnerId == null
          ? null
          : () => openPlayerProfile(context, ref, winnerId),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: p.orangeTint,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Text(parseStr(a['icon']) ?? '🏅',
              style: const TextStyle(fontSize: 18)),
        ),
        const SizedBox(height: 8),
        Text(parseStr(a['label']) ?? context.l10n.tournament_award,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
        const Spacer(),
        if (winner != null) ...[
          Text(parseStr(winner['name']) ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: p.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
          if (parseStr(winner['teamName']) != null)
            Text(parseStr(winner['teamName'])!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.muted, fontSize: 11)),
          if (parseStr(winner['detail']) != null)
            Text(parseStr(winner['detail'])!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.muted, fontSize: 11)),
        ] else
          Text(context.l10n.tournament_notEnoughDataYet,
              style: TextStyle(color: p.muted, fontSize: 12)),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Admin row — Sell tickets (web-managed) + Cancel tournament.
// ---------------------------------------------------------------------------

class _ManageRow extends ConsumerWidget {
  const _ManageRow(
      {required this.eventId, required this.ended, this.hostGroupId});
  final String eventId;
  final String? hostGroupId;
  final bool ended;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return Row(children: [
      if (!ended) ...[
        Expanded(
          child: _OutlineBtn(
            label: context.l10n.tournament_sellTickets,
            icon: Icons.confirmation_number_outlined,
            expand: true,
            onTap: hostGroupId == null
                ? null
                : () => context.push('/groups/$hostGroupId/tickets'),
          ),
        ),
        const SizedBox(width: 8),
      ],
      Expanded(
        child: _OutlineBtn(
          label: context.l10n.tournament_cancel,
          icon: Icons.delete_outline,
          tone: p.danger,
          expand: true,
          onTap: () => _confirmCancel(context, ref),
        ),
      ),
    ]);
  }

  Future<void> _confirmCancel(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tournament_cancelThisTournament),
        content: Text(
            l10n.tournament_thisCancelsTheTournamentAnd2),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.tournament_keepIt)),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.tournament_cancelRefund)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      await ref.read(tournamentsRepositoryProvider).cancelTournament(eventId);
      messenger
          .showSnackBar(SnackBar(content: Text(l10n.tournament_tournamentCancelled)));
      router.pop();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

// ---------------------------------------------------------------------------
// End the tournament — the TOURNAMENT entity, not a match. A live tournament
// never closes on the clock (by design), so once the games are played the host
// has to end it; otherwise it sits on everyone's calendar as "live"
// indefinitely. Distinct from Cancel: results stand, nothing is refunded.
// ---------------------------------------------------------------------------

class _EndTournamentCard extends ConsumerWidget {
  const _EndTournamentCard({required this.eventId, required this.isFriendly});
  final String eventId;
  final bool isFriendly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final kind = isFriendly ? 'friendly' : 'tournament';
    final games = ref.watch(tournamentGamesProvider(eventId)).valueOrNull ??
        const <Map<String, dynamic>>[];
    final open = [
      for (final g in games)
        if (parseStr(g['status']) != 'completed' &&
            parseStr(g['status']) != 'abandoned')
          g
    ];
    final allDone = games.isNotEmpty && open.isEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: allDone ? p.orangeTint : p.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: allDone ? null : cardShadow(context),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          allDone
              ? context.l10n.tournament_countPluralOneAllGame2(games.length, kind)
              : context.l10n.tournament_thisIsStillOpen2(kind),
          style: TextStyle(
              color: p.ink, fontSize: 15, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          allDone
              ? context.l10n.tournament_untilYouDoItStays
              : open.isNotEmpty
                  ? context.l10n.tournament_gamesStillToPlayEnding(open.length)
                  : context.l10n.tournament_endingItMarksItFinished,
          style: TextStyle(
              color: allDone ? p.orangeInk : p.muted,
              fontSize: 12.5,
              height: 1.4),
        ),
        const SizedBox(height: 12),
        SpButton(
          label: context.l10n.tournament_end2(kind),
          icon: Icons.flag_outlined,
          expand: true,
          onTap: () => _confirmEnd(context, ref),
        ),
      ]),
    );
  }

  Future<void> _confirmEnd(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tournament_endThisTournament),
        content: Text(
            l10n.tournament_itWillBeMarkedAs2),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.tournament_keepItOpen)),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.tournament_endIt)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(tournamentsRepositoryProvider).completeTournament(eventId);
      messenger.showSnackBar(SnackBar(content: Text(l10n.tournament_tournamentEnded2)));
      ref.invalidate(tournamentDetailProvider(eventId));
      ref.invalidate(tournamentMatchProvider(eventId));
      ref.invalidate(tournamentGamesProvider(eventId));
      ref.invalidate(myTournamentsProvider);
      ref.invalidate(myTeamCardsProvider);
      // The Home calendar is fed by myFeed — refresh it so the tournament
      // leaves the "live" list right away rather than on the next open.
      ref.invalidate(myFeedProvider);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

// ---------------------------------------------------------------------------
// Create match game sheet — the web dialog: (multi) home/away pick, optional
// date/time, soccer match format, optional officiant search.
// ---------------------------------------------------------------------------

class _CreateMatchSheet extends ConsumerStatefulWidget {
  const _CreateMatchSheet({
    required this.eventId,
    required this.category,
    this.teams,
    this.venues = const [],
  });
  final String eventId;
  final Map<String, dynamic>? category;
  final List<({String id, String name})>? teams;

  /// Multi-team: the tournament's venues (the match is placed in one).
  final List<VenueItem> venues;

  static void show(BuildContext context,
      {required String eventId,
      required Map<String, dynamic>? category,
      List<({String id, String name})>? teams,
      List<VenueItem> venues = const []}) {
    showSpSheet<void>(
      context,
      builder: (_) =>
          _CreateMatchSheet(eventId: eventId, category: category, teams: teams, venues: venues),
    );
  }

  @override
  ConsumerState<_CreateMatchSheet> createState() => _CreateMatchSheetState();
}

class _CreateMatchSheetState extends ConsumerState<_CreateMatchSheet> {
  String? _homeId;
  String? _awayId;
  String? _date; // yyyy-MM-dd
  String? _time; // HH:mm
  String? _venueId;
  bool _usesHalves = true;
  final _halfMinutes = TextEditingController(text: '45');
  bool _allowExtraTime = true;
  final _extraHalf = TextEditingController(text: '15');
  bool _allowPenalties = true;
  List<PickedOfficiant> _officiants = const [];
  bool _saving = false;
  // Basketball: quarters or first-to-N, and the foul rules.
  BasketballRules _bb = const BasketballRules();
  // Volleyball: one set, best of 3 or best of 5.
  VolleyballRules _vb = const VolleyballRules();

  bool get _isVb {
    final c = widget.category;
    if (c == null) return false;
    return isVolleyballSport(parseStr(c['name']), parseStr(c['emoji']));
  }

  bool get _isBb {
    final c = widget.category;
    if (c == null) return false;
    return isBasketballSport(parseStr(c['name']), parseStr(c['emoji']));
  }

  bool get _isSoccer {
    final c = widget.category;
    if (c == null || _isBb) return false;
    final emoji = parseStr(c['emoji']);
    final name = parseStr(c['name']) ?? '';
    return emoji == '⚽' ||
        RegExp('soccer|football', caseSensitive: false).hasMatch(name);
  }

  @override
  void dispose() {
    _halfMinutes.dispose();
    _extraHalf.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (d != null) {
      setState(() => _date =
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
    }
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
        context: context, initialTime: const TimeOfDay(hour: 16, minute: 0));
    if (t != null) {
      setState(() => _time =
          '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
    }
  }

  Future<void> _submit() async {
    final isMulti = widget.teams != null;
    final messenger = ScaffoldMessenger.of(context);
    if (isMulti) {
      if (_homeId == null || _awayId == null) {
        messenger
            .showSnackBar(SnackBar(content: Text(l10n.tournament_pickBothTeams)));
        return;
      }
      if (_homeId == _awayId) {
        messenger.showSnackBar(
            SnackBar(content: Text(l10n.tournament_aTeamCantPlayItself)));
        return;
      }
    }
    setState(() => _saving = true);
    final body = <String, dynamic>{
      if (isMulti) 'homeTournamentTeamId': _homeId,
      if (isMulti) 'awayTournamentTeamId': _awayId,
      'officiantUserIds': [for (final o in _officiants) o.userId],
      'scheduledDate': _date,
      'scheduledTime': _time,
      if (isMulti && (_venueId ?? widget.venues.where((v) => v.active).firstOrNull?.id) != null)
        'venueId': _venueId ?? widget.venues.where((v) => v.active).first.id,
      if (_isSoccer)
        'lifecycle': {
          'usesHalves': _usesHalves,
          'halfMinutes': (int.tryParse(_halfMinutes.text) ?? 45).clamp(1, 180),
          'drawResolutions': [
            if (_allowExtraTime) 'extra_time',
            if (_allowPenalties) 'penalties',
          ],
          'extraTimeHalfMinutes': _allowExtraTime
              ? (int.tryParse(_extraHalf.text) ?? 15).clamp(1, 60)
              : null,
        },
      if (_isBb) 'basketball': _bb.toJson(),
      if (_isVb) 'volleyball': _vb.toJson(),
    };
    try {
      await ref
          .read(tournamentsRepositoryProvider)
          .createMatch(widget.eventId, body);
      ref.invalidate(tournamentMatchProvider(widget.eventId));
      ref.invalidate(tournamentGamesProvider(widget.eventId));
      ref.invalidate(tournamentAwardsProvider(widget.eventId));
      if (mounted) Navigator.pop(context);
      messenger
          .showSnackBar(SnackBar(content: Text(l10n.tournament_matchGameCreated)));
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Widget _check(String label, bool value, void Function(bool) onChanged) {
    final p = context.palette;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Icon(
            value
                ? Icons.check_box_rounded
                : Icons.check_box_outline_blank_rounded,
            size: 20,
            color: value ? p.accent : p.muted,
          ),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(color: p.ink, fontSize: 13.5)),
        ]),
      ),
    );
  }

  Widget _numField(String label, TextEditingController c) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(left: 28, top: 2, bottom: 6),
      child: Row(children: [
        Expanded(
          child: Text(label, style: TextStyle(color: p.muted, fontSize: 12.5)),
        ),
        SizedBox(
          width: 72,
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            style: TextStyle(color: p.ink, fontSize: 13.5),
            decoration: InputDecoration(
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: p.line)),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _teamPicker(String label, String? value,
      void Function(String?) onChanged, String? exclude) {
    final p = context.palette;
    final opts = [
      for (final t in widget.teams!)
        if (t.id != exclude) t
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label,
          style: TextStyle(
              color: p.muted, fontSize: 12, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.line),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            hint: Text(context.l10n.tournament_chooseTeam,
                style: TextStyle(color: p.muted, fontSize: 13)),
            items: [
              for (final t in opts)
                DropdownMenuItem(
                  value: t.id,
                  child: Text(t.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.ink, fontSize: 13.5)),
                ),
            ],
            onChanged: onChanged,
          ),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isMulti = widget.teams != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SpSheetHeader(
        icon: Icons.sports_soccer_rounded,
        title: context.l10n.tournament_createMatchGame,
      ),
      if (isMulti) ...[
        _teamPicker(
            context.l10n.tournament_homeTeam, _homeId, (v) => setState(() => _homeId = v), _awayId),
        const SizedBox(height: 10),
        _teamPicker(
            context.l10n.tournament_awayTeam, _awayId, (v) => setState(() => _awayId = v), _homeId),
        const SizedBox(height: 12),
      ],
      Row(children: [
        Expanded(
          child: _OutlineBtn(
            label: _date ?? context.l10n.tournament_dateOptional,
            icon: Icons.calendar_today_outlined,
            expand: true,
            onTap: _pickDate,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _OutlineBtn(
            label: _time ?? context.l10n.tournament_timeOptional,
            icon: Icons.schedule,
            expand: true,
            onTap: _pickTime,
          ),
        ),
      ]),
      const SizedBox(height: 6),
      Text(context.l10n.tournament_leaveBlankToShowTbd2,
          style: TextStyle(color: p.muted, fontSize: 11)),
      if (isMulti && widget.venues.any((v) => v.active)) ...[
        const SizedBox(height: 12),
        Text(context.l10n.tournament_venue, style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        VenueDropdown(venues: widget.venues, value: _venueId, onChanged: (v) => setState(() => _venueId = v)),
        const SizedBox(height: 4),
        Text(context.l10n.tournament_kickOffIsLocalTime2, style: TextStyle(color: p.muted, fontSize: 11)),
      ],
      if (_isBb) ...[
        const SizedBox(height: 12),
        BasketballFormatFields(
          value: _bb,
          onChanged: (v) => setState(() => _bb = v),
        ),
      ],
      if (_isVb) ...[
        const SizedBox(height: 12),
        VolleyballFormatFields(
          value: _vb,
          onChanged: (v) => setState(() => _vb = v),
        ),
      ],
      if (_isSoccer) ...[
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.line),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.l10n.tournament_matchFormat,
                style: TextStyle(
                    color: p.ink, fontSize: 13.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            _check(context.l10n.tournament_playInHalves, _usesHalves,
                (v) => setState(() => _usesHalves = v)),
            if (_usesHalves) _numField(context.l10n.tournament_minutesPerHalf, _halfMinutes),
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.only(top: 8),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.line)),
              ),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.l10n.tournament_ifTheMatchIsLevel,
                        style: TextStyle(
                            color: p.muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600)),
                    _check(context.l10n.tournament_allowExtraTime, _allowExtraTime,
                        (v) => setState(() => _allowExtraTime = v)),
                    if (_allowExtraTime)
                      _numField(context.l10n.tournament_minutesPerExtraTimeHalf, _extraHalf),
                    _check(context.l10n.tournament_allowPenalties, _allowPenalties,
                        (v) => setState(() => _allowPenalties = v)),
                    Text(
                      context.l10n.tournament_theOfficiantChoosesAtThe2,
                      style: TextStyle(color: p.muted, fontSize: 11),
                    ),
                  ]),
            ),
          ]),
        ),
      ],
      const SizedBox(height: 12),
      Text(context.l10n.tournament_officiantsOptionalAsManyAs,
          style: TextStyle(
              color: p.muted, fontSize: 12, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      OfficiantPicker(
        eventId: widget.eventId,
        selected: _officiants,
        onChanged: (v) => setState(() => _officiants = v),
      ),
      const SizedBox(height: 4),
      Text(
          context.l10n.tournament_anyoneOnSportPadiEachPerson2,
          style: TextStyle(color: p.muted, fontSize: 11)),
      const SizedBox(height: 16),
      SpButton(
        label: _saving ? context.l10n.tournament_creating : context.l10n.tournament_create,
        expand: true,
        onTap: _saving ? null : _submit,
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Kickoff time sheet — edit the match's scheduled date / time.
// ---------------------------------------------------------------------------

class _ScheduleSheet extends ConsumerStatefulWidget {
  const _ScheduleSheet({
    required this.eventId,
    required this.gameId,
    this.initialDate,
    this.initialTime,
    this.venues = const [],
    this.initialVenueId,
  });
  final String eventId;
  final String gameId;
  final String? initialDate;
  final String? initialTime;

  /// Multi-team: move the match between the tournament's venues.
  final List<VenueItem> venues;
  final String? initialVenueId;

  static void show(BuildContext context,
      {required String eventId,
      required String gameId,
      String? initialDate,
      String? initialTime,
      List<VenueItem> venues = const [],
      String? initialVenueId}) {
    showSpSheet<void>(
      context,
      builder: (_) => _ScheduleSheet(
          eventId: eventId,
          gameId: gameId,
          initialDate: initialDate,
          initialTime: initialTime,
          venues: venues,
          initialVenueId: initialVenueId),
    );
  }

  @override
  ConsumerState<_ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends ConsumerState<_ScheduleSheet> {
  String? _date;
  String? _time;
  String? _venueId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _date = widget.initialDate;
    _time = widget.initialTime;
    _venueId = widget.initialVenueId;
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref
          .read(tournamentsRepositoryProvider)
          .schedule(widget.eventId, widget.gameId,
              date: _date, time: _time, venueId: _venueId != widget.initialVenueId ? _venueId : null);
      ref.invalidate(tournamentMatchProvider(widget.eventId));
      ref.invalidate(tournamentGamesProvider(widget.eventId));
      ref.invalidate(tournamentVenuesProvider(widget.eventId));
      if (mounted) Navigator.pop(context);
      messenger.showSnackBar(SnackBar(
          content: Text(_venueId != null && _venueId != widget.initialVenueId
              ? l10n.tournament_matchMovedEveryoneInIt
              : l10n.tournament_kickoffUpdated)));
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SpSheetHeader(
            icon: Icons.schedule_rounded,
            title: widget.venues.any((v) => v.active) ? context.l10n.tournament_kickOffVenue : context.l10n.tournament_kickoffTime,
          ),
          Row(children: [
            Expanded(
              child: _OutlineBtn(
                label: _date ?? context.l10n.tournament_date,
                icon: Icons.calendar_today_outlined,
                expand: true,
                onTap: () async {
                  final now = DateTime.now();
                  final d = await showDatePicker(
                    context: context,
                    initialDate: DateTime.tryParse(_date ?? '') ?? now,
                    firstDate: now.subtract(const Duration(days: 1)),
                    lastDate: now.add(const Duration(days: 365)),
                  );
                  if (d != null) {
                    setState(() => _date =
                        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _OutlineBtn(
                label: _time ?? context.l10n.tournament_time,
                icon: Icons.schedule,
                expand: true,
                onTap: () async {
                  final t = await showTimePicker(
                      context: context,
                      initialTime: const TimeOfDay(hour: 16, minute: 0));
                  if (t != null) {
                    setState(() => _time =
                        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
                  }
                },
              ),
            ),
          ]),
          if (widget.venues.any((v) => v.active)) ...[
            const SizedBox(height: 12),
            VenueDropdown(
                venues: widget.venues,
                value: _venueId,
                none: widget.initialVenueId == null ? context.l10n.tournament_noVenueYet : null,
                onChanged: (v) => setState(() => _venueId = v)),
          ],
          const SizedBox(height: 16),
          SpButton(
            label: _saving ? context.l10n.tournament_saving : context.l10n.tournament_save,
            expand: true,
            onTap: _saving ? null : _save,
          ),
        ]);
  }
}

// ---------------------------------------------------------------------------
// Invite team sheet (multi-team / league) — search by @handle or name.
// ---------------------------------------------------------------------------

class _InviteTeamSheet extends ConsumerStatefulWidget {
  const _InviteTeamSheet({
    required this.eventId,
    required this.categoryId,
    required this.hostGroupId,
    required this.existingTeamIds,
  });
  final String eventId;
  final String? categoryId;
  final String? hostGroupId;
  final List<String> existingTeamIds;

  static void show(BuildContext context,
      {required String eventId,
      required String? categoryId,
      required String? hostGroupId,
      required List<String> existingTeamIds}) {
    showSpSheet<void>(
      context,
      builder: (_) => _InviteTeamSheet(
          eventId: eventId,
          categoryId: categoryId,
          hostGroupId: hostGroupId,
          existingTeamIds: existingTeamIds),
    );
  }

  @override
  ConsumerState<_InviteTeamSheet> createState() => _InviteTeamSheetState();
}

class _InviteTeamSheetState extends ConsumerState<_InviteTeamSheet> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<TeamSummary> _results = const [];
  bool _searching = false;
  bool _inviting = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      if (q.trim().length < 2) {
        if (mounted) setState(() => _results = const []);
        return;
      }
      setState(() => _searching = true);
      try {
        final r = await ref.read(manageRepositoryProvider).searchTeams(q.trim(),
            categoryId: widget.categoryId, excludeGroupId: widget.hostGroupId);
        if (mounted) {
          setState(() => _results = [
                for (final t in r)
                  if (!widget.existingTeamIds.contains(t.id)) t
              ]);
        }
      } catch (_) {
        if (mounted) setState(() => _results = const []);
      } finally {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  Future<void> _invite(TeamSummary t) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _inviting = true);
    try {
      await ref
          .read(tournamentsRepositoryProvider)
          .inviteTeam(widget.eventId, t.id);
      ref.invalidate(tournamentDetailProvider(widget.eventId));
      if (mounted) Navigator.pop(context);
      messenger.showSnackBar(SnackBar(content: Text(l10n.tournament_inviteSent)));
    } catch (e) {
      if (mounted) setState(() => _inviting = false);
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SpSheetHeader(
            icon: Icons.group_add_outlined,
            title: context.l10n.tournament_inviteATeam,
          ),
          TextField(
            controller: _search,
            onChanged: _onSearch,
            style: TextStyle(color: p.ink, fontSize: 13.5),
            decoration: InputDecoration(
              isDense: true,
              hintText: context.l10n.tournament_searchTeamHandleOrName,
              hintStyle: TextStyle(color: p.muted, fontSize: 13),
              prefixIcon: Icon(Icons.search, size: 18, color: p.muted),
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(10),
                      child: SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : null,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: p.line)),
            ),
          ),
          if (_search.text.trim().length >= 2) ...[
            const SizedBox(height: 8),
            Container(
              constraints: const BoxConstraints(maxHeight: 260),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: p.line),
              ),
              child: _results.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text(context.l10n.tournament_noTeamsFound,
                          style: TextStyle(color: p.muted, fontSize: 12)),
                    )
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final t in _results)
                          ListTile(
                            dense: true,
                            leading: Crest(
                              logoUrl: t.logoUrl,
                              kitPrimary: t.kitPrimary,
                              kitSecondary: t.kitSecondary,
                              label: t.name,
                              size: 36,
                            ),
                            title: Text(t.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: p.ink, fontSize: 13.5)),
                            subtitle: t.username != null
                                ? Text('@${t.username}',
                                    style:
                                        TextStyle(color: p.muted, fontSize: 11))
                                : null,
                            trailing: Icon(Icons.add, size: 18, color: p.muted),
                            onTap: _inviting ? null : () => _invite(t),
                          ),
                      ],
                    ),
            ),
          ],
        ]);
  }
}


// ---------------------------------------------------------------------------
// Edit details — title, description, date & times, location. The organiser
// who skipped the venue at creation fixes it here (web: "Edit details").
// ---------------------------------------------------------------------------

class _EditTournamentSheet extends ConsumerStatefulWidget {
  const _EditTournamentSheet(
      {required this.eventId, required this.isFriendly, required this.event});
  final String eventId;
  final bool isFriendly;
  final Map<String, dynamic> event;

  @override
  ConsumerState<_EditTournamentSheet> createState() =>
      _EditTournamentSheetState();
}

class _EditTournamentSheetState extends ConsumerState<_EditTournamentSheet> {
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _location;
  DateTime? _date;
  TimeOfDay? _start;
  TimeOfDay? _end;
  bool _busy = false;

  /// A stored time-of-day (1970-01-01THH:MM:00Z) → TimeOfDay.
  static TimeOfDay? _tod(Object? v) {
    if (v is! String || v.isEmpty) return null;
    final d = DateTime.tryParse(v)?.toUtc();
    return d == null ? null : TimeOfDay(hour: d.hour, minute: d.minute);
  }

  static String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    final e = widget.event;
    _title = TextEditingController(text: (e['title'] ?? '') as String);
    _description =
        TextEditingController(text: (e['description'] ?? '') as String);
    _location =
        TextEditingController(text: (e['locationName'] ?? '') as String);
    // Shown the way the app shows event dates (UTC calendar day).
    final ed = parseDate(e['eventDate'])?.toUtc();
    _date = ed == null ? null : DateTime(ed.year, ed.month, ed.day);
    _start = _tod(e['startTime']);
    _end = _tod(e['endTime']);
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _location.dispose();
    super.dispose();
  }

  InputDecoration _deco(AppPalette p, String label, String hint) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: p.surface2,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none),
      );

  Future<void> _save() async {
    final d = _date;
    if (_title.text.trim().isEmpty || d == null) return;
    setState(() => _busy = true);
    try {
      final notified =
          await ref.read(tournamentsRepositoryProvider).updateTournament(
            widget.eventId,
            title: _title.text.trim(),
            description: _description.text.trim().isEmpty
                ? null
                : _description.text.trim(),
            eventDate:
                '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
            startTime: _start == null ? null : _hhmm(_start!),
            endTime: _end == null ? null : _hhmm(_end!),
            locationName:
                _location.text.trim().isEmpty ? null : _location.text.trim(),
            timezone: deviceTimezone,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(notified > 0
              ? l10n.tournament_detailsSavedPeopleTold(notified)
              : l10n.tournament_detailsSaved2)));
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final kind = widget.isFriendly ? 'friendly' : 'tournament';
    Widget pick(String label, String value, VoidCallback onTap) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: _busy ? null : onTap,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                  color: p.surface2,
                  borderRadius: BorderRadius.circular(16)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: TextStyle(color: p.muted, fontSize: 11)),
                    const SizedBox(height: 2),
                    Text(value,
                        style: TextStyle(
                            color: p.ink,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600)),
                  ]),
            ),
          ),
        );
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SpSheetHeader(
            title: context.l10n.tournament_edit3(kind),
            subtitle:
                context.l10n.tournament_titleWhenAndWhereTeams,
            icon: Icons.edit_outlined,
          ),
          TextField(
              controller: _title,
              maxLength: 120,
              onChanged: (_) => setState(() {}),
              decoration: _deco(p, context.l10n.tournament_title, context.l10n.tournament_sundayFriendly)),
          const SizedBox(height: 4),
          TextField(
              controller: _description,
              maxLength: 1000,
              maxLines: 3,
              decoration:
                  _deco(p, context.l10n.tournament_description, context.l10n.tournament_formatRulesWhatToBring)),
          const SizedBox(height: 8),
          Row(children: [
            pick(
                context.l10n.tournament_date,
                _date == null
                    ? context.l10n.tournament_pickADay
                    : formatDay(DateTime.utc(_date!.year, _date!.month, _date!.day)),
                () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _date ?? DateTime.now(),
                firstDate: DateTime.now().subtract(const Duration(days: 365)),
                lastDate: DateTime.now().add(const Duration(days: 730)),
              );
              if (picked != null) setState(() => _date = picked);
            }),
            const SizedBox(width: 8),
            pick(context.l10n.tournament_starts, _start == null ? '—' : _start!.format(context),
                () async {
              final t = await showTimePicker(
                  context: context,
                  initialTime: _start ?? const TimeOfDay(hour: 10, minute: 0));
              if (t != null) setState(() => _start = t);
            }),
            const SizedBox(width: 8),
            pick(context.l10n.tournament_ends, _end == null ? '—' : _end!.format(context), () async {
              final t = await showTimePicker(
                  context: context,
                  initialTime: _end ?? const TimeOfDay(hour: 12, minute: 0));
              if (t != null) setState(() => _end = t);
            }),
          ]),
          const SizedBox(height: 12),
          TextField(
              controller: _location,
              maxLength: 200,
              decoration: _deco(p, context.l10n.tournament_location, context.l10n.tournament_ikejaGraPitch)),
          Text(
              context.l10n.tournament_wePinItOnThe,
              style: TextStyle(color: p.muted, fontSize: 11.5, height: 1.35)),
          const SizedBox(height: 12),
          SpButton(
            label: _busy ? context.l10n.tournament_saving : context.l10n.tournament_save,
            icon: Icons.check_rounded,
            expand: true,
            onTap: _busy || _title.text.trim().isEmpty || _date == null
                ? null
                : _save,
          ),
        ]);
  }
}
