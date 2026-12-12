import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:sportpadi_mobile/core/analytics/analytics_service.dart';
import 'package:sportpadi_mobile/features/auth/auth_controller.dart';
import 'package:sportpadi_mobile/core/analytics/usage_tracker.dart';
import 'package:sportpadi_mobile/core/watch/watch_bridge.dart';
import 'package:sportpadi_mobile/features/auth/claim_account_screen.dart';
import 'package:sportpadi_mobile/features/auth/sign_in_screen.dart';
import 'package:sportpadi_mobile/features/auth/forgot_password_screen.dart';
import 'package:sportpadi_mobile/features/auth/verify_email_screen.dart';
import 'package:sportpadi_mobile/features/browse/browse_search_screen.dart';
import 'package:sportpadi_mobile/features/discussions/discussion_composer_screen.dart';
import 'package:sportpadi_mobile/features/discussions/discussion_screen.dart';
import 'package:sportpadi_mobile/features/discussions/discussions_screen.dart';
import 'package:sportpadi_mobile/features/discussions/my_discussions_screen.dart';
import 'package:sportpadi_mobile/features/events/event_detail_screen.dart';
import 'package:sportpadi_mobile/features/groups/group_detail_screen.dart';
import 'package:sportpadi_mobile/features/groups/groups_list_screen.dart';
import 'package:sportpadi_mobile/features/highlights/highlight_create_screen.dart';
import 'package:sportpadi_mobile/features/highlights/highlight_detail_screen.dart';
import 'package:sportpadi_mobile/features/groups/pro_offer.dart' show ProOfferScreen;
import 'package:sportpadi_mobile/features/join/join_group_screen.dart';
import 'package:sportpadi_mobile/features/notifications/notifications_screen.dart';
import 'package:sportpadi_mobile/features/announcements/announcement_composer_screen.dart';
import 'package:sportpadi_mobile/features/announcements/sent_announcements_screen.dart';
import 'package:sportpadi_mobile/features/inbox/announcement_detail_screen.dart';
import 'package:sportpadi_mobile/features/inbox/conversation_screen.dart';
import 'package:sportpadi_mobile/features/inbox/inbox_screen.dart';
import 'package:sportpadi_mobile/features/groups/group_messages_screen.dart';
import 'package:sportpadi_mobile/features/join/join_team_screen.dart';
import 'package:sportpadi_mobile/features/register/register_team_screen.dart';
import 'package:sportpadi_mobile/features/groups/group_missions_screen.dart';
import 'package:sportpadi_mobile/features/manage/create_event_screen.dart';
import 'package:sportpadi_mobile/features/manage/create_team_screen.dart';
import 'package:sportpadi_mobile/features/manage/create_tournament_screen.dart';
import 'package:sportpadi_mobile/features/manage/formation_board_screen.dart';
import 'package:sportpadi_mobile/features/games/game_screen.dart';
import 'package:sportpadi_mobile/features/games/officiate_screen.dart';
import 'package:sportpadi_mobile/features/payments/my_fines_screen.dart';
import 'package:sportpadi_mobile/features/players/player_group_stats_screen.dart';
import 'package:sportpadi_mobile/features/players/player_profile_screen.dart';
import 'package:sportpadi_mobile/features/players/scout_header.dart';
import 'package:sportpadi_mobile/features/players/player_event_stats_screen.dart';
import 'package:sportpadi_mobile/features/players/player_tournament_stats_screen.dart';
import 'package:sportpadi_mobile/features/groups/group_events_screen.dart';
import 'package:sportpadi_mobile/features/groups/group_leaderboard_screen.dart';
import 'package:sportpadi_mobile/features/progression/progression_screens.dart';
import 'package:sportpadi_mobile/features/progression/xp_history_screen.dart';
import 'package:sportpadi_mobile/features/progression/profile_progress_screen.dart';
import 'package:sportpadi_mobile/features/profile/social_links.dart';
import 'package:sportpadi_mobile/features/groups/group_people_screen.dart';
import 'package:sportpadi_mobile/features/groups/membership_requests_screen.dart';
import 'package:sportpadi_mobile/features/payments/outstanding_tickets_screen.dart';
import 'package:sportpadi_mobile/features/profile/my_qr_screen.dart';
import 'package:sportpadi_mobile/features/profile/my_sports_screen.dart';
import 'package:sportpadi_mobile/features/profile/follow_requests_screen.dart';
import 'package:sportpadi_mobile/features/sports/my_records_screen.dart';
import 'package:sportpadi_mobile/features/sports/sport_record_screen.dart';
import 'package:sportpadi_mobile/features/settings/language_screen.dart';
import 'package:sportpadi_mobile/features/settings/settings_screen.dart';
import 'package:sportpadi_mobile/features/payments/my_tickets_screen.dart';
import 'package:sportpadi_mobile/features/scan/scan_screen.dart';
import 'package:sportpadi_mobile/features/manage/manage_roster_screen.dart';
import 'package:sportpadi_mobile/features/manage/tournament_invites_screen.dart';
import 'package:sportpadi_mobile/features/manage/group_fines_screen.dart';
import 'package:sportpadi_mobile/features/manage/group_tickets_screen.dart';
import 'package:sportpadi_mobile/features/manage/group_refund_requests_screen.dart';
import 'package:sportpadi_mobile/features/wallet/group_wallet_screen.dart';
import 'package:sportpadi_mobile/features/wallet/wallet_withdrawals_screen.dart';
import 'package:sportpadi_mobile/features/wallet/wallet_statement_screen.dart';
import 'package:sportpadi_mobile/features/shell/guest_shell.dart';
import 'package:sportpadi_mobile/features/shell/home_shell.dart';
import 'package:sportpadi_mobile/features/billing/group_plan_screen.dart';
import 'package:sportpadi_mobile/features/splash/splash_screen.dart';
import 'package:sportpadi_mobile/features/teams/team_detail_screen.dart';
import 'package:sportpadi_mobile/shared/widgets/route_not_found.dart';
import 'package:sportpadi_mobile/features/tournaments/tournament_invitations_screen.dart';
import 'package:sportpadi_mobile/features/tournaments/my_team_tournaments_screen.dart';
import 'package:sportpadi_mobile/features/tournaments/tournament_detail_screen.dart';
import 'package:sportpadi_mobile/features/tournaments/tournament_mode_screen.dart';
import 'package:sportpadi_mobile/features/teams/sport_teams_screen.dart';
import 'package:sportpadi_mobile/features/leagues/competition_screen.dart';
import 'package:sportpadi_mobile/features/leagues/create_league_screen.dart';
import 'package:sportpadi_mobile/features/leagues/league_manage_screen.dart';
import 'package:sportpadi_mobile/features/leagues/league_roster_screen.dart';
import 'package:sportpadi_mobile/features/leagues/league_screen.dart';
import 'package:sportpadi_mobile/features/leagues/my_leagues_screen.dart';
import 'package:sportpadi_mobile/features/tournaments/tournament_team_screen.dart';
import 'package:sportpadi_mobile/features/wards/ward_detail_screen.dart';
import 'package:sportpadi_mobile/features/wards/wards_screen.dart';
import 'package:sportpadi_mobile/features/onboarding/intent_cards.dart'
    show pendingIntentProvider;
import 'package:sportpadi_mobile/features/onboarding/start_wizard_screen.dart';

/// Declarative routes with an auth-aware redirect. Join links stay reachable
/// while signed out (the join screen prompts sign-in itself), matching the web
/// share flow.
/// Bridges Riverpod auth state into GoRouter's refreshListenable so the router
/// is created ONCE and re-evaluates its redirect when auth changes — instead
/// of being rebuilt (which wipes the navigation stack and every back button's
/// history) every time the auth provider emits.
class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(Ref ref) {
    ref.listen(authControllerProvider, (prev, next) {
      notifyListeners();
      // Signing OUT from a pushed page (Settings, a group, an event…) needs
      // an explicit move: the redirect above only re-evaluates the BASE
      // location of the stack, and /home is open to guests, so the pushed
      // page would simply stay on screen without a session. Land on the
      // guest dashboard, stack cleared, like the web's sign-out.
      final wasIn = prev?.valueOrNull?.isAuthenticated ?? false;
      final now = next.valueOrNull;
      final isIn = now?.isAuthenticated ?? false;
      // A session we could not CHECK is not a sign-out (SessionState.unknown):
      // clearing the stack onto the guest dashboard because one request timed
      // out is the bounce this guard must not cause.
      if (wasIn && !isIn && !(now?.isUnknown ?? false)) {
        WidgetsBinding.instance
            .addPostFrameCallback((_) => router?.go('/home'));
      }
    });
  }

  /// Set once the router exists (it needs this notifier first).
  GoRouter? router;
}

final _uuidRe = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

/// An id where an invite link's code belongs (an old /join/<groupId> link).
bool _isUuid(String s) => _uuidRe.hasMatch(s);

/// Where sign-in should drop the user afterwards, if the `redirect` query
/// parameter names somewhere sane: an in-app path, never an absolute URL
/// (open-redirect hygiene, even inside an app) and never sign-in itself.
String? safeRedirectTarget(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final v = Uri.decodeComponent(raw);
  if (!v.startsWith('/') || v.startsWith('//')) return null;
  final path = Uri.tryParse(v)?.path ?? v;
  if (path == '/' ||
      path == '/sign-in' ||
      path == '/forgot-password' ||
      path == '/verify-email') {
    return null;
  }
  return v;
}

/// `/home` is the same address whether or not you're signed in; which shell
/// renders there is decided here, live, so signing in (or out) swaps the
/// shell in place without a route change.
class _HomeGate extends ConsumerWidget {
  const _HomeGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn =
        ref.watch(authControllerProvider).valueOrNull?.isAuthenticated ?? false;
    return signedIn ? const HomeShell() : const GuestShell();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRefresh(ref);
  ref.onDispose(refresh.dispose);

  // Google Analytics: fire-and-forget init, then log every navigation as a
  // screen view (quiet no-op until Firebase is configured).
  final analytics = ref.watch(analyticsServiceProvider);
  // ignore: discarded_futures
  analytics.init();

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    // A path no route matches: the app's own honest page (back / Home),
    // never go_router's bare exception screen.
    errorBuilder: (_, __) => const RouteNotFoundScreen(),
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;
      if (auth.isLoading || !auth.hasValue) return loc == '/' ? null : '/';
      final session = auth.value;
      // The session could not be CHECKED — the request asking for it timed
      // out, or there was no network (SessionState.unknown,
      // features/auth/auth_controller.dart). That is not a sign-out, so it
      // moves nobody: the user stays on the page they asked for and that
      // page's OWN request decides, carrying the bearer token a timeout left
      // untouched. It unlocks nothing — `isAuthenticated` is false for an
      // unknown session, so every screen that asks still reads it as signed
      // out — and a token the server rejects comes back 401, which clears it
      // (core/network/auth_interceptor.dart).
      if (session?.isUnknown ?? false) {
        // `/` is the splash and has nothing to stay on, so that one still has
        // to go somewhere: the guest dashboard, the only honest place while
        // we cannot prove a session. The controller's background re-check
        // swaps the member shell in underneath them if one turns up
        // (_HomeGate), with no route change.
        return loc == '/' ? '/home' : null;
      }
      final signedIn = session?.isAuthenticated ?? false;
      if (!signedIn) {
        // Signed out is not a wall any more. Home (the guest dashboard),
        // Browse (a tab inside it) and join links are open; the app lands
        // there so a newcomer sees what's on before they're asked for
        // anything. Everything else — an event, a group, a profile — needs
        // an account, and we remember where they were headed so sign-in
        // drops them there rather than back on Home.
        // `/claim/<token>`: a ward taking over their account (Wards 3) has
        // no session yet — the link's token is the credential.
        if (loc == '/sign-in' ||
            loc == '/forgot-password' ||
            loc == '/home' ||
            // Browse's search page (a guest can search; opening a result
            // asks for an account like everything else).
            loc == '/search' ||
            loc.startsWith('/join') ||
            // A tournament's registration link reads signed out, like a
            // join link — it asks for an account only to register.
            loc.startsWith('/register/') ||
            loc.startsWith('/claim/') ||
            // One highlight — a shared link, a notification, the match reel
            // (its `?gameId=&activityId=` ride along) — opens signed out
            // (owner, 2026-11-19: a visitor watches public players'
            // highlights; the server decides which, and every action on it
            // asks them to sign up — features/highlights/highlight_visitor.dart).
            // The composer still needs an account: /highlights/new falls
            // through to sign-in, with the redirect back.
            (loc.startsWith('/highlights/') && loc != '/highlights/new')) {
          return null;
        }
        if (loc == '/') return '/home';
        return '/sign-in?redirect=${Uri.encodeComponent(state.uri.toString())}';
      }
      // Every account confirms its email before it can use the app (the same
      // rule the web enforces, and the server now refuses create/join/buy
      // calls until it's done).
      if (session?.needsEmailVerification ?? false) {
        return loc == '/verify-email' ? null : '/verify-email';
      }
      if (loc == '/sign-in' ||
          loc == '/forgot-password' ||
          loc == '/' ||
          loc == '/verify-email') {
        // An intent card picked before sign-up: its start wizard comes
        // first (verify-email replaces the stack, so the redirect query
        // alone wouldn't survive).
        final pending = ref.read(pendingIntentProvider);
        final target =
            safeRedirectTarget(state.uri.queryParameters['redirect']);
        // Just verified, with a target: Home only — VerifyEmailScreen pushes
        // the target on top of it, so it is built once, with Home underneath
        // (re-review R-LOW-2). Everywhere else the redirect goes as before.
        if (loc == '/verify-email' && target != null) return '/home';
        return target ??
            (pending != null ? '/start/$pending' : null) ??
            '/home';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/sign-in', builder: (_, __) => const SignInScreen()),
      GoRoute(
        path: '/forgot-password',
        builder: (_, st) =>
            ForgotPasswordScreen(email: st.uri.queryParameters['email']),
      ),
      GoRoute(
          path: '/verify-email', builder: (_, __) => const VerifyEmailScreen()),
      // A guardian handed this account over: choose a password (public).
      GoRoute(
        path: '/claim/:token',
        builder: (_, st) =>
            ClaimAccountScreen(token: st.pathParameters['token']!),
      ),
      GoRoute(path: '/home', builder: (_, __) => const _HomeGate()),
      // After sign-in with an intent: the steps, then the first relevant page.
      GoRoute(
          path: '/start/:intent',
          builder: (_, st) =>
              StartWizardScreen(intentKey: st.pathParameters['intent']!)),
      // Browse search: its own page with a back button and recent searches.
      GoRoute(
        path: '/search',
        builder: (_, st) =>
            BrowseSearchScreen(initialQuery: st.uri.queryParameters['q']),
      ),
      GoRoute(
          path: '/notifications',
          builder: (_, __) => const NotificationsScreen()),
      // Inbox: announcements (Messaging 1) and messages (Messaging 2).
      // Announcement pushes deep-link to /inbox/announcements/<id>, message
      // pushes to /inbox/messages/<id>; /inbox?tab=messages opens Messages.
      GoRoute(
        path: '/inbox',
        builder: (_, st) =>
            InboxScreen(initialTab: st.uri.queryParameters['tab']),
      ),
      GoRoute(
        path: '/inbox/announcements/:id',
        builder: (_, st) =>
            AnnouncementDetailScreen(id: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/inbox/messages/:id',
        builder: (_, st) => ConversationScreen(id: st.pathParameters['id']!),
      ),
      // Highlights (reels). The feed is a dock tab; these are its pages: the
      // composer (declared first so "new" isn't read as an id) and one post
      // — where notifications, shared links, the match page's play badges
      // (Timeline and Key moments) and profile tiles land.
      // `?gameId=&activityId=` is a match row's "+" (game_screen.dart): the
      // composer starts with that stat picked, as the web's does from
      // `newHighlightHref`. The Highlights tab opens it with no query.
      GoRoute(
        path: '/highlights/new',
        builder: (_, st) => HighlightCreateScreen(
          fromGameId: st.uri.queryParameters['gameId'],
          fromActivityId: st.uri.queryParameters['activityId'],
        ),
      ),
      // Where the post was opened from decides what scrolling on shows
      // (workspace docs/wiki/highlights.md, "Where a highlight was opened
      // from"). `?gameId=` and `?activityId=` — the web's reel address — are
      // added by a play badge on the match page (a Timeline or a Key moments
      // row): the match reel, which ends back on that match, onto the stat's
      // row. `?from=player:<id>` is a profile's Highlights tile (the web's
      // `playerReelHref`): that player's reel, which ends back on the
      // profile. No query — a notification, a shared link, a chat card — is
      // the post and then the other highlights of the player it is ABOUT.
      // The screen reads each as a uuid or nothing (`link_resolver` keeps
      // the same three, validated, from a web link).
      GoRoute(
        path: '/highlights/:id',
        builder: (_, st) => HighlightDetailScreen(
          id: st.pathParameters['id']!,
          fromGameId: st.uri.queryParameters['gameId'],
          fromActivityId: st.uri.queryParameters['activityId'],
          from: st.uri.queryParameters['from'],
          // `?comments=1` (the web's own): opens on the comments — where a
          // visitor who signed up to comment is brought back to.
          openComments: st.uri.queryParameters['comments'] == '1',
        ),
      ),
      // Gamification (docs/gamification/phase-2.md).
      GoRoute(path: '/progress', builder: (_, __) => const ProgressScreen()),
      // XP history — where the Home header's XP line lands.
      GoRoute(path: '/xp', builder: (_, __) => const XpHistoryScreen()),
      GoRoute(
          path: '/leaderboards',
          builder: (_, __) => const LeaderboardsScreen()),
      GoRoute(
        path: '/games/:id/summary',
        builder: (_, st) =>
            MatchSummaryScreen(gameId: st.pathParameters['id']!),
      ),
      // Officiant mode: the timekeeper's locked-in, full-screen clock.
      GoRoute(
        path: '/games/:id/officiate',
        builder: (_, st) => OfficiateScreen(gameId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/tournaments/invitations',
        builder: (_, __) => const TournamentInvitationsScreen(),
      ),
      // Declared before /players/:id's own route so the literal segment wins.
      // One sport's record (docs/design/sport-records.md §3).
      GoRoute(
        path: '/players/:id/records/:categoryId',
        builder: (_, st) => SportRecordScreen(
          userId: st.pathParameters['id']!,
          categoryId: st.pathParameters['categoryId']!,
        ),
      ),
      GoRoute(
        path: '/players/:id/tournaments/:eventId',
        builder: (_, st) => PlayerTournamentStatsScreen(
          userId: st.pathParameters['id']!,
          eventId: st.pathParameters['eventId']!,
        ),
      ),
      GoRoute(
        path: '/players/:id/events/:eventId',
        builder: (_, st) => PlayerEventStatsScreen(
          userId: st.pathParameters['id']!,
          eventId: st.pathParameters['eventId']!,
        ),
      ),
      GoRoute(
        path: '/players/:id/groups/:groupId',
        builder: (_, st) => PlayerGroupStatsScreen(
          userId: st.pathParameters['id']!,
          groupId: st.pathParameters['groupId']!,
        ),
      ),
      GoRoute(
        path: '/players/:id',
        builder: (_, st) =>
            PlayerProfileScreen(userId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/players/:id/followers',
        builder: (_, st) => FollowersScreen(
            userId: st.pathParameters['id']!,
            which: st.uri.queryParameters['which'] ?? 'followers'),
      ),
      // Groups left the dock: /groups is a page (all your groups, Discover,
      // Invites); the menu lists the first few.
      GoRoute(
        path: '/groups',
        builder: (_, st) => GroupsListScreen(
            initialTab: st.uri.queryParameters['tab'] == 'invites'
                ? 2
                : st.uri.queryParameters['tab'] == 'discover'
                    ? 1
                    : null,
            openCreate: st.uri.queryParameters['create'] == '1'),
      ),
      GoRoute(
        path: '/groups/:id',
        builder: (_, s) => GroupDetailScreen(
            groupId: s.pathParameters['id']!,
            initialTab: s.uri.queryParameters['tab']),
      ),
      // The free Pro features offer (the group page's ad, offer emails).
      GoRoute(
        path: '/groups/:id/pro-offer',
        builder: (_, s) => ProOfferScreen(groupId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/teams/:id',
        builder: (_, s) => TeamDetailScreen(teamId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/teams/:id/manage',
        builder: (_, s) => ManageRosterScreen(teamId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/teams/:id/formation',
        builder: (_, s) =>
            FormationBoardScreen(teamId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/:id/new-event',
        // ?team=<id>[,<id>] opens it as a team event for those teams.
        builder: (_, s) => CreateEventScreen(
            groupId: s.pathParameters['id']!,
            initialTeamIds: [
              for (final id in (s.uri.queryParameters['team'] ?? '').split(','))
                if (id.trim().isNotEmpty) id.trim()
            ]),
      ),
      // One sport's teams in a group (the Teams tab's sport cards).
      GoRoute(
        path: '/groups/:id/teams/sport/:sport',
        builder: (_, s) => SportTeamsScreen(
            groupId: s.pathParameters['id']!, sport: s.pathParameters['sport']!),
      ),
      // The web's address for a group team (/groups/<group>/teams/<team> —
      // the profile's team chips, shares, pasted links): the app's team page
      // is /teams/<team>, as link_resolver already maps it. Kept as a route
      // too, so a tap that pushes the web's shape lands on the team instead
      // of "page not found". After `teams/sport/:sport` (five segments; this
      // is four, so the two never compete).
      GoRoute(
        path: '/groups/:id/teams/:teamId',
        redirect: (_, s) => '/teams/${s.pathParameters['teamId']}',
      ),
      GoRoute(
        path: '/groups/:id/new-team',
        builder: (_, s) => CreateTeamScreen(
            groupId: s.pathParameters['id']!,
            categoryId: s.uri.queryParameters['category']),
      ),
      GoRoute(
        path: '/groups/:id/new-tournament',
        builder: (_, s) => CreateTournamentScreen(
            groupId: s.pathParameters['id']!,
            initialMode: s.uri.queryParameters['mode']),
      ),
      // Leagues (a tournament format): create, the organiser console, a
      // team's league roster, the public page and the player's leagues.
      GoRoute(
        path: '/groups/:id/new-league',
        builder: (_, s) => CreateLeagueScreen(groupId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/:id/leagues/:leagueId',
        builder: (_, s) => LeagueManageScreen(
          groupId: s.pathParameters['id']!,
          leagueId: s.pathParameters['leagueId']!,
          initialTab: s.uri.queryParameters['tab'],
        ),
      ),
      GoRoute(
        path: '/groups/:id/leagues/:leagueId/roster/:teamId',
        builder: (_, s) => LeagueRosterScreen(
          groupId: s.pathParameters['id'],
          leagueId: s.pathParameters['leagueId']!,
          teamId: s.pathParameters['teamId']!,
        ),
      ),
      // A team's season formation in one league (starters / subs for every
      // fixture not yet kicked off).
      GoRoute(
        path: '/groups/:id/leagues/:leagueId/roster/:teamId/formation',
        builder: (_, s) => FormationBoardScreen(
          teamId: s.pathParameters['teamId']!,
          leagueId: s.pathParameters['leagueId'],
        ),
      ),
      GoRoute(path: '/leagues/mine', builder: (_, __) => const MyLeaguesScreen()),
      GoRoute(
        path: '/competitions/:slug',
        builder: (_, s) => CompetitionScreen(slug: s.pathParameters['slug']!),
      ),
      GoRoute(
        path: '/leagues/:slug',
        builder: (_, s) => LeagueScreen(slug: s.pathParameters['slug']!),
      ),
      // Announcements for staff: compose (optionally aimed at a team or an
      // event) and the sent list with seen counts.
      GoRoute(
        path: '/groups/:id/announcements/new',
        builder: (_, s) => AnnouncementComposerScreen(
          groupId: s.pathParameters['id']!,
          teamId: s.uri.queryParameters['team'],
          eventId: s.uri.queryParameters['event'],
        ),
      ),
      GoRoute(
        path: '/groups/:id/announcements',
        builder: (_, s) =>
            SentAnnouncementsScreen(groupId: s.pathParameters['id']!),
      ),
      // Admins: every conversation in the group (read-only) and reports.
      GoRoute(
        path: '/groups/:id/messages',
        builder: (_, s) => GroupMessagesScreen(
          groupId: s.pathParameters['id']!,
          initialTab: s.uri.queryParameters['tab'],
        ),
      ),
      // Discussions: a group's list (?team=<teamId|group> opens one space),
      // the composer (?team= preselects where), and one thread — the
      // canonical /discussions/<id> that comment notifications link to.
      GoRoute(
        path: '/groups/:id/discussions',
        builder: (_, s) => DiscussionsScreen(
          groupId: s.pathParameters['id']!,
          initialSpace: s.uri.queryParameters['team'],
        ),
      ),
      GoRoute(
        path: '/groups/:id/discussions/new',
        builder: (_, s) => DiscussionComposerScreen(
          groupId: s.pathParameters['id']!,
          initialSpace: s.uri.queryParameters['team'],
        ),
      ),
      // Every discussion I can see, across all my groups (the side menu).
      GoRoute(
        path: '/discussions',
        builder: (_, __) => const MyDiscussionsScreen(),
      ),
      GoRoute(
        path: '/discussions/:id',
        builder: (_, s) => DiscussionScreen(id: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/:id/invites',
        builder: (_, s) =>
            TournamentInvitesScreen(groupId: s.pathParameters['id']!),
      ),
      GoRoute(path: '/scan', builder: (_, __) => const ScanScreen()),
      GoRoute(path: '/tickets', builder: (_, __) => const MyTicketsScreen()),
      // One receipt (the "ticket paid" notification and receipt emails link
      // to /tickets/<code>): the list, with that ticket open.
      GoRoute(
        path: '/tickets/:code',
        builder: (_, st) =>
            MyTicketsScreen(openCode: st.pathParameters['code']),
      ),
      GoRoute(path: '/fines', builder: (_, __) => const MyFinesScreen()),
      GoRoute(path: '/my-qr', builder: (_, __) => const MyQrScreen()),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
      GoRoute(
          path: '/settings/language',
          builder: (_, __) => const LanguageScreen()),
      // Activity & stats (profile menu): the sports I play, and my records
      // sport by sport. The own record page is the public one plus the
      // owner's actions.
      GoRoute(
          path: '/profile/sports', builder: (_, __) => const MySportsScreen()),
      GoRoute(
          path: '/profile/records',
          builder: (_, __) => const MyRecordsScreen()),
      GoRoute(
          path: '/profile/progress',
          builder: (_, __) => const ProfileProgressScreen()),
      GoRoute(
          path: '/profile/links',
          builder: (_, __) => const SocialLinksScreen()),
      // Follow requests to my private profile, and mine still waiting —
      // the "{name} wants to follow you" notification opens it.
      GoRoute(
          path: '/profile/follow-requests',
          builder: (_, __) => const FollowRequestsScreen()),
      GoRoute(
        path: '/profile/records/:categoryId',
        builder: (_, st) => SportRecordScreen(
          userId: ref.read(authControllerProvider).valueOrNull?.user?.id ?? '',
          categoryId: st.pathParameters['categoryId']!,
          isMe: true,
        ),
      ),
      // Wards (players a guardian manages). Co-guardian invite notifications
      // link to /profile/wards.
      GoRoute(path: '/profile/wards', builder: (_, __) => const WardsScreen()),
      GoRoute(
        path: '/profile/wards/:id',
        builder: (_, st) => WardDetailScreen(wardId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/:id/events',
        builder: (_, st) =>
            GroupEventsScreen(groupId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/:id/plan',
        builder: (_, st) => GroupPlanScreen(groupId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/:id/leaderboard',
        builder: (_, st) =>
            GroupLeaderboardScreen(groupId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/:id/wallet',
        builder: (_, st) =>
            GroupWalletScreen(groupId: st.pathParameters['id']!),
      ),
      // Admins: missions for the group's players (web: /groups/:id/missions).
      GoRoute(
        path: '/groups/:id/missions',
        builder: (_, st) => GroupMissionsScreen(groupId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/:id/wallet/withdrawals',
        builder: (_, st) =>
            WalletWithdrawalsScreen(groupId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/:id/wallet/statement',
        builder: (_, st) =>
            WalletStatementScreen(groupId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/:id/tickets',
        builder: (_, st) =>
            GroupTicketsScreen(groupId: st.pathParameters['id']!),
      ),
      // Buyers' refund requests to SportPadi (payments 2A, §4.8 R6): the
      // notices link `/groups/<id>/refund-requests`, the web page lives at
      // `…/tickets/refund-requests` — both land here (link_resolver.dart).
      GoRoute(
        path: '/groups/:id/refund-requests',
        builder: (_, st) =>
            GroupRefundRequestsScreen(groupId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/:id/fines',
        builder: (_, st) => GroupFinesScreen(groupId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/:id/outstanding',
        builder: (_, st) =>
            OutstandingTicketsScreen(groupId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/groups/:id/members',
        builder: (_, st) => GroupPeopleScreen(
            groupId: st.pathParameters['id']!, kind: 'members'),
      ),
      GoRoute(
        path: '/groups/:id/followers',
        builder: (_, st) => GroupPeopleScreen(
            groupId: st.pathParameters['id']!, kind: 'followers'),
      ),
      // The owner's membership requests (the "asked to join" notification).
      GoRoute(
        path: '/groups/:id/requests',
        builder: (_, st) =>
            MembershipRequestsScreen(groupId: st.pathParameters['id']!),
      ),
      GoRoute(
        path: '/games/:id',
        builder: (_, st) => GameScreen(
          gameId: st.pathParameters['id']!,
          // `?stat=<activityId>`: the timeline row to land on. A match reel
          // with nothing to pop sends the viewer here with it, and the web
          // writes the same parameter on the same path (`gameStatHref`), so
          // one grammar covers both clients.
          stat: st.uri.queryParameters['stat'],
        ),
      ),
      GoRoute(
        path: '/events/:slug',
        builder: (_, s) => EventDetailScreen(slug: s.pathParameters['slug']!),
      ),
      // A team's tournaments (from a team card on the Tournaments tab).
      GoRoute(
        path: '/tournaments/teams/:teamId',
        builder: (_, s) =>
            MyTeamTournamentsScreen(teamId: s.pathParameters['teamId']!),
      ),
      GoRoute(
        path: '/tournaments/:id',
        builder: (_, s) =>
            TournamentDetailScreen(eventId: s.pathParameters['id']!),
      ),
      // Web-shaped tournament URLs (notification deep links + shares).
      // A tournament mode's list (1v1 | multi-team | league) — before
      // :eventId so "mode" isn't read as an event id.
      GoRoute(
        path: '/groups/:id/tournaments/mode/:mode',
        builder: (_, s) => TournamentModeScreen(
            groupId: s.pathParameters['id']!, mode: s.pathParameters['mode']!),
      ),
      GoRoute(
        path: '/groups/:id/tournaments/:eventId',
        builder: (_, s) =>
            TournamentDetailScreen(eventId: s.pathParameters['eventId']!),
      ),
      // The team AS IT IS in one tournament: squad, event formation, games.
      GoRoute(
        path: '/groups/:id/tournaments/:eventId/teams/:teamId',
        builder: (_, s) => TournamentTeamScreen(
          groupId: s.pathParameters['id']!,
          eventId: s.pathParameters['eventId']!,
          teamId: s.pathParameters['teamId']!,
          respond: s.uri.queryParameters['respond'] != null,
        ),
      ),
      GoRoute(
        path: '/groups/:id/tournaments/:eventId/teams/:teamId/formation',
        builder: (_, s) => FormationBoardScreen(
          teamId: s.pathParameters['teamId']!,
          eventId: s.pathParameters['eventId'],
        ),
      ),
      // Deep-link share targets (match the web URLs).
      // `:code` is the link's secret code. An id there (an old link) joins
      // nobody any more (review H2): it opens the group / team instead.
      GoRoute(
        path: '/join/:code',
        redirect: (_, s) {
          final c = s.pathParameters['code'] ?? '';
          return _isUuid(c) ? '/groups/${c.toLowerCase()}' : null;
        },
        builder: (_, s) => JoinGroupScreen(code: s.pathParameters['code']!),
      ),
      GoRoute(
        path: '/join-team/:code',
        redirect: (_, s) {
          final c = s.pathParameters['code'] ?? '';
          return _isUuid(c) ? '/teams/${c.toLowerCase()}' : null;
        },
        builder: (_, s) => JoinTeamScreen(code: s.pathParameters['code']!),
      ),
      // A tournament's registration link (the "call for teams" post).
      GoRoute(
        path: '/register/:token',
        builder: (_, s) => RegisterTeamScreen(token: s.pathParameters['token']!),
      ),
    ],
  );
  // Owner-console usage analytics (core/analytics/usage_tracker.dart):
  // sessions, foreground time and the path through the app's screens.
  final usage = ref.watch(usageTrackerProvider)..start();
  router.routerDelegate.addListener(() {
    // Invite codes are secrets: never into analytics (redactInviteCodes).
    final loc = redactInviteCodes(router.routerDelegate.currentConfiguration.uri.toString());
    analytics.logScreen(loc);
    usage.onRoute(loc);
  });
  usage.onRoute('/');
  // Smartwatch pairing (core/watch/watch_bridge.dart): hands the session to
  // a paired watch; a match tapped on the watch opens here too.
  ref.watch(watchBridgeProvider)
    ..onOpenGame = ((gameId) => router.push('/games/$gameId'))
    ..start();
  refresh.router = router;
  return router;
});
