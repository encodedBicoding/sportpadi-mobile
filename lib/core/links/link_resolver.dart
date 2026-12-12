/// Turning a sportpadi.com URL into somewhere in the app.
///
/// One resolver, two callers: a tapped push notification (whose payload carries
/// a web path) and a Universal Link / App Link opened from outside the app.
/// Keeping them on the same function is the point — every time these drifted
/// apart, one of them started dropping people on the wrong screen.
///
/// Three kinds of answer, because the app has three kinds of destination:
///   • `route`  — a pushable go_router path.
///   • `tab`    — a bottom-tab index, for the handful of URLs whose home is a
///                tab rather than a page (Browse, Groups, My tournaments…).
///   • `web`    — this URL must be handed BACK to a browser. Android App Links
///                can't express path exclusions, so the OS will hand us
///                /groups/x/wallet/activate whether we want it or not; the
///                handler re-opens those externally instead of swallowing them.
/// All three empty means "no native equivalent" — the caller decides whether
/// that's the Home screen (a deep link) or the notification inbox (a push).
library;

/// Bottom-tab indices, as HomeShell switches on them. Always use these names
/// for anything past Browse: Highlights joined the dock between Browse and
/// Tournaments, which moved the two after it.
class HomeTab {
  static const home = 0;
  static const browse = 1;
  static const highlights = 2;
  static const tournaments = 3;
  static const profile = 4;
}

typedef LinkTarget = ({String? route, int? tab, bool web});

/// A uuid, the way the screens and the web read a match origin.
final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false);

/// A player reel's origin as the web writes it (`?from=player:<uuid>`), and
/// nothing looser.
final _fromPlayer = RegExp(
    r'^player:([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$',
    caseSensitive: false);

const LinkTarget _none = (route: null, tab: null, web: false);
const LinkTarget _web = (route: null, tab: null, web: true);
LinkTarget _route(String r) => (route: r, tab: null, web: false);
LinkTarget _tab(int t) => (route: null, tab: t, web: false);

/// Paths that must NEVER be taken over by the app.
///
/// A hosted checkout, an OAuth redirect or a Stripe onboarding step has to
/// finish in a real browser; opening it in a WebView-less app means the user
/// stares at a dead end and, in the payment case, loses the transaction. The
/// AASA and the Android intent-filters exclude these too — this is the
/// belt-and-braces copy, for a link that reaches us some other way (a push
/// payload, a pasted URL).
bool _mustStayOnWeb(String path) {
  if (path.startsWith('/t/')) return true; // hosted ticket payment
  if (path.startsWith('/api/')) return true;
  if (path.startsWith('/auth')) return true;
  if (path.startsWith('/reset')) return true;
  if (path.startsWith('/forgot')) return true;
  if (path.startsWith('/verify-email')) return true;
  if (path.startsWith('/.well-known/')) return true;
  // Group pages that exist ONLY on the web, and must not be swallowed:
  //
  //   wallet/activate  Stripe Connect onboarding, a hosted web flow.
  //   upgrade, billing plan purchase and invoices. On Android these are the
  //                    ONLY way to upgrade — there's no Play Billing yet — and
  //                    they're exactly what the plan-nudge email links to. An
  //                    app that ate that link would kill the upgrade path.
  if (RegExp(r'^/groups/[^/]+/(wallet/activate|upgrade|billing)')
      .hasMatch(path)) {
    return true;
  }
  return false;
}

/// Resolve a full URL, or a bare path, to somewhere in the app.
LinkTarget resolveLink(String? url) {
  if (url == null || url.trim().isEmpty) return _none;
  final raw = url.trim();

  final uri = Uri.tryParse(raw);
  // https://sportpadi.com/<path> and our own sportpadi://sportpadi.com/<path>
  // (the web's "Open in the app" hand-off) read the same way.
  final isUrl = raw.startsWith('http') || raw.startsWith('sportpadi:');
  final path = (isUrl ? uri?.path : null) ?? _pathOf(raw);
  if (path.isEmpty) return _none;
  final query = uri?.queryParameters ?? const <String, String>{};
  final hashAt = raw.indexOf('#');
  final fragment = (uri?.fragment.isNotEmpty ?? false)
      ? uri!.fragment
      : (hashAt >= 0 ? raw.substring(hashAt + 1) : '');

  // The free Pro features offer, natively — before the web-only rule below
  // catches /upgrade: the web's /groups/x/upgrade#pro-offer (the group
  // page's ad, offer emails) or /groups/x/pro-offer.
  final offer = RegExp(r'^/groups/([^/]+)/(upgrade|pro-offer)/?$').firstMatch(path);
  if (offer != null && (offer[2] == 'pro-offer' || fragment == 'pro-offer')) {
    return _route('/groups/${offer[1]}/pro-offer');
  }

  if (_mustStayOnWeb(path)) return _web;

  RegExpMatch? m;

  // ── Handing a ward's account over (Wards 3) ──────────────────────────────
  // The emailed link; the screen is public (the token is the credential).
  m = RegExp(r'^/claim/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/claim/${m[1]}');

  // ── Leagues ───────────────────────────────────────────────────────────────
  // Organiser console (with ?tab=fixtures|mvps|…), a team's league roster,
  // the public league page and the player's leagues / pass.
  m = RegExp(r'^/groups/([^/]+)/leagues/([^/]+)/roster/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/groups/${m[1]}/leagues/${m[2]}/roster/${m[3]}');
  m = RegExp(r'^/groups/([^/]+)/leagues/([^/]+)/?$').firstMatch(path);
  if (m != null) {
    final tab = query['tab'];
    return _route('/groups/${m[1]}/leagues/${m[2]}${tab != null ? '?tab=$tab' : ''}');
  }
  m = RegExp(r'^/competitions/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/competitions/${m[1]}');
  m = RegExp(r'^/leagues/mine/?$').firstMatch(path);
  if (m != null) return _route('/leagues/mine');
  m = RegExp(r'^/leagues/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/leagues/${m[1]}');

  // ── Tournaments inside a group ────────────────────────────────────────────
  // Squad pages carry ?respond= from a call-up, and the web page addresses its
  // formation editor with ?tab=formation where the app has a real route.
  m = RegExp(r'^/groups/([^/]+)/tournaments/([^/]+)/teams/([^/]+)/formation/?$')
      .firstMatch(path);
  if (m != null) {
    return _route(
        '/groups/${m[1]}/tournaments/${m[2]}/teams/${m[3]}/formation');
  }
  m = RegExp(r'^/groups/([^/]+)/tournaments/([^/]+)/teams/([^/]+)/?$')
      .firstMatch(path);
  if (m != null) {
    final base = '/groups/${m[1]}/tournaments/${m[2]}/teams/${m[3]}';
    if (query['tab'] == 'formation') return _route('$base/formation');
    return _route(query.containsKey('respond') ? '$base?respond=1' : base);
  }
  // The team LIST has no native screen — the tournament itself is the nearest
  // honest destination.
  m = RegExp(r'^/groups/([^/]+)/tournaments/([^/]+)/teams/?$').firstMatch(path);
  if (m != null) return _route('/groups/${m[1]}/tournaments/${m[2]}');

  m = RegExp(r'^/groups/([^/]+)/tournaments/mode/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/groups/${m[1]}/tournaments/mode/${m[2]}');
  m = RegExp(r'^/groups/([^/]+)/tournaments/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/groups/${m[1]}/tournaments/${m[2]}');

  // ── Group money + admin pages ─────────────────────────────────────────────
  m = RegExp(r'^/groups/([^/]+)/wallet/(approvals|withdrawals)')
      .firstMatch(path);
  if (m != null) return _route('/groups/${m[1]}/wallet/withdrawals');
  m = RegExp(r'^/groups/([^/]+)/wallet').firstMatch(path);
  if (m != null) return _route('/groups/${m[1]}/wallet');

  // Buyers' refund requests to SportPadi (payments 2A): the organiser's
  // notice carries `/groups/<id>/refund-requests`, the web page is
  // `/groups/<id>/tickets/refund-requests`; one app screen for both.
  m = RegExp(r'^/groups/([^/]+)/(tickets/)?refund-requests/?$').firstMatch(path);
  if (m != null) return _route('/groups/${m[1]}/refund-requests');

  // Everything the app has a dedicated group sub-screen for, one to one
  // (`requests`: the owner's membership requests — "X asked to join").
  m = RegExp(
    r'^/groups/([^/]+)/(tickets|leaderboard|members|followers|events|outstanding|invites|plan|fines|requests|missions)/?$',
  ).firstMatch(path);
  if (m != null) return _route('/groups/${m[1]}/${m[2]}');

  // Announcements (Messaging 1): the staff composer and sent list.
  m = RegExp(r'^/groups/([^/]+)/announcements/new/?$').firstMatch(path);
  if (m != null) return _route('/groups/${m[1]}/announcements/new');
  m = RegExp(r'^/groups/([^/]+)/announcements/?$').firstMatch(path);
  if (m != null) return _route('/groups/${m[1]}/announcements');
  // Messages oversight (admins): every conversation, and reports.
  m = RegExp(r'^/groups/([^/]+)/(messages|reports)/?$').firstMatch(path);
  if (m != null) {
    return _route(m[2] == 'reports' || query['tab'] == 'reports'
        ? '/groups/${m[1]}/messages?tab=reports'
        : '/groups/${m[1]}/messages');
  }

  // Discussions: a group's list (optionally one space) and the composer.
  m = RegExp(r'^/groups/([^/]+)/discussions/new/?$').firstMatch(path);
  if (m != null) {
    final team = query['team'];
    return _route(team != null && team.isNotEmpty
        ? '/groups/${m[1]}/discussions/new?team=${Uri.encodeQueryComponent(team)}'
        : '/groups/${m[1]}/discussions/new');
  }
  m = RegExp(r'^/groups/([^/]+)/discussions/?$').firstMatch(path);
  if (m != null) {
    final team = query['team'];
    return _route(team != null && team.isNotEmpty
        ? '/groups/${m[1]}/discussions?team=${Uri.encodeQueryComponent(team)}'
        : '/groups/${m[1]}/discussions');
  }

  // A team addressed through its group (announcement links use this shape).
  m = RegExp(r'^/groups/([^/]+)/teams/sport/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/groups/${m[1]}/teams/sport/${m[2]}');
  m = RegExp(r'^/groups/([^/]+)/teams/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/teams/${m[2]}');

  // The group itself, on a tab (?tab=teams|tournaments). The old Leagues
  // tab is Tournaments → League now (its own screen).
  m = RegExp(r'^/groups/([^/]+)/?$').firstMatch(path);
  if (m != null) {
    final tab = query['tab'];
    if (tab == 'leagues') return _route('/groups/${m[1]}/tournaments/mode/league');
    return _route('/groups/${m[1]}${tab == 'teams' || tab == 'tournaments' ? '?tab=$tab' : ''}');
  }

  // Anything else group-scoped (billing, upgrade, edit…) → the group.
  m = RegExp(r'^/groups/([^/]+)').firstMatch(path);
  if (m != null) return _route('/groups/${m[1]}');

  // ── Discussions ───────────────────────────────────────────────────────────
  // Every discussion I can see (the side menu's Discussions).
  if (RegExp(r'^/discussions/?$').hasMatch(path)) return _route('/discussions');
  // The canonical thread link; comment and reply notifications carry it.
  m = RegExp(r'^/discussions/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/discussions/${m[1]}');

  // ── Highlights ────────────────────────────────────────────────────────────
  // The feed is a tab; the composer and one post are pages. `/highlights/<id>`
  // is what like / comment / "added a highlight to your assist"
  // notifications carry, and what Share copies.
  if (RegExp(r'^/highlights/?$').hasMatch(path)) {
    return _tab(HomeTab.highlights);
  }
  // The composer keeps `?gameId=&activityId=` (the web's `newHighlightHref`,
  // a match row's "+"): it starts with that stat picked. Passed on as given;
  // the screen takes them only as uuids.
  if (RegExp(r'^/highlights/new/?$').hasMatch(path)) {
    final game = query['gameId'];
    final stat = query['activityId'];
    if (game != null && game.isNotEmpty && stat != null && stat.isNotEmpty) {
      return _route(Uri(
          path: '/highlights/new',
          queryParameters: {'gameId': game, 'activityId': stat}).toString());
    }
    return _route('/highlights/new');
  }
  // A reel address (`?gameId=&activityId=` — the web's `highlightReelHref`)
  // and `?comments=1` are KEPT (2026-11-19, the visitor fix round; until then
  // the query was dropped by design): a visitor who is sent a reel lands in
  // it, and a comment link opens on the comments. The screen reads each id
  // as a uuid or nothing, so anything else is still one post. So is a
  // player reel's `?from=player:<id>` (the web's `playerReelHref`) — but
  // only in exactly that shape, a player's uuid and nothing else, and only
  // without a match origin (which wins, as on the web): `from` can never
  // carry a link anywhere but a player's highlights.
  m = RegExp(r'^/highlights/([A-Za-z0-9_-]+)/?$').firstMatch(path);
  if (m != null) {
    final game = query['gameId'];
    final stat = query['activityId'];
    final player = _fromPlayer.firstMatch(query['from'] ?? '')?.group(1);
    final keep = <String, String>{
      if (game != null && game.isNotEmpty) 'gameId': game,
      if (game != null && game.isNotEmpty && stat != null && stat.isNotEmpty)
        'activityId': stat,
      // A match origin wins only when it IS one (a uuid), as on the web and
      // in the screen: `?gameId=junk&from=player:<id>` is a player reel
      // there, so it is one here (review context-reels-app.md LOW-4).
      if ((game == null || !_uuid.hasMatch(game)) && player != null)
        'from': 'player:${player.toLowerCase()}',
      if (query['comments'] == '1') 'comments': '1',
    };
    return _route(Uri(
            path: '/highlights/${m[1]}',
            queryParameters: keep.isEmpty ? null : keep)
        .toString());
  }

  // ── Players ───────────────────────────────────────────────────────────────
  m = RegExp(r'^/players/([^/]+)/groups/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/players/${m[1]}/groups/${m[2]}');
  m = RegExp(r'^/players/([^/]+)/tournaments/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/players/${m[1]}/tournaments/${m[2]}');
  m = RegExp(r'^/players/([^/]+)/events/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/players/${m[1]}/events/${m[2]}');
  // One sport's record (sport records, 2026).
  m = RegExp(r'^/players/([^/]+)/records/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/players/${m[1]}/records/${m[2]}');
  m = RegExp(r'^/players/([^/]+)/?$').firstMatch(path);
  if (m != null) {
    // ?sport=<categoryId> (older web links) named one sport on the profile;
    // that sport now has its own record page.
    final sport = query['sport'];
    if (sport != null && RegExp(r'^[A-Za-z0-9-]+$').hasMatch(sport)) {
      return _route('/players/${m[1]}/records/$sport');
    }
    return _route('/players/${m[1]}');
  }

  // ── Teams ─────────────────────────────────────────────────────────────────
  m = RegExp(r'^/teams/([^/]+)/(formation|manage)/?$').firstMatch(path);
  if (m != null) return _route('/teams/${m[1]}/${m[2]}');
  m = RegExp(r'^/teams/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/teams/${m[1]}');
  // A team's join link carries a secret code; an old link with the team's id
  // in it joins nobody any more (review H2) — it is just the team.
  m = RegExp(r'^/join-team/([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})/?$')
      .firstMatch(path);
  if (m != null) return _route('/teams/${m[1]!.toLowerCase()}');
  m = RegExp(r'^/join-team/([^/]+)').firstMatch(path);
  if (m != null) return _route('/join-team/${m[1]}');
  // Tournament registration link (/register/<token>) — the call-for-teams post.
  m = RegExp(r'^/register/([A-Za-z0-9]{8,40})/?$').firstMatch(path);
  if (m != null) return _route('/register/${m[1]}');

  // ── Events, games, invites ────────────────────────────────────────────────
  // The public event page — what every Share sends (/e/<slug>) — and the
  // legacy /share/event/<slug> redirect: the same event screen as /events/.
  m = RegExp(r'^/(?:e|share/event)/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/events/${m[1]}');
  // The public group page: by id it is the group; by slug the app has no
  // screen (its group route takes an id), so the web page opens instead.
  m = RegExp(r'^/g/([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})/?$')
      .firstMatch(path);
  if (m != null) return _route('/groups/${m[1]}');
  if (RegExp(r'^/(?:g|share/group)/[^/]+/?$').hasMatch(path)) return _web;
  // Bare /events: the event-reminder digest ("3 events coming up"). The web
  // folds it into Discover, but the reader's own upcoming events are Home.
  if (RegExp(r'^/events/?$').hasMatch(path)) return _tab(HomeTab.home);
  m = RegExp(r'^/events/([^/]+)').firstMatch(path);
  if (m != null) return _route('/events/${m[1]}');
  // The live scoresheet — the most shared screen in the app, and the one this
  // resolver used to miss entirely.
  m = RegExp(r'^/games/([^/]+)/summary/?$').firstMatch(path);
  if (m != null) return _route('/games/${m[1]}/summary');
  m = RegExp(r'^/games/([^/]+)/officiate/?$').firstMatch(path);
  if (m != null) return _route('/games/${m[1]}/officiate');
  m = RegExp(r'^/games/([^/]+)').firstMatch(path);
  if (m != null) return _route('/games/${m[1]}');
  // The membership link carries a secret code; an old link with the group's
  // id in it is the group's page, where people ask to join (review H2).
  m = RegExp(r'^/join/([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})/?$')
      .firstMatch(path);
  if (m != null) return _route('/groups/${m[1]!.toLowerCase()}');
  m = RegExp(r'^/join/([^/]+)').firstMatch(path);
  if (m != null) return _route('/join/${m[1]}');

  // ── Tournaments (top level) ───────────────────────────────────────────────
  if (RegExp(r'^/tournaments/invitations/?$').hasMatch(path)) {
    return _route('/tournaments/invitations');
  }
  m = RegExp(r'^/tournaments/teams/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/tournaments/teams/${m[1]}');
  m = RegExp(r'^/tournaments/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/tournaments/${m[1]}');
  if (RegExp(r'^/tournaments/?$').hasMatch(path)) {
    return _tab(HomeTab.tournaments);
  }

  // ── The player's own pages ────────────────────────────────────────────────
  // One receipt (`/tickets/<code>`, from "ticket paid" notifications).
  m = RegExp(r'^/tickets/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/tickets/${m[1]}');
  if (path.startsWith('/tickets')) return _route('/tickets');
  if (path.startsWith('/fines')) return _route('/fines');
  if (path.startsWith('/my-qr')) return _route('/my-qr');
  if (path.startsWith('/notifications')) return _route('/notifications');
  // Inbox. Pushes carry /inbox/announcements/<id> or /inbox/messages/<id>;
  // /inbox?tab=messages (or /inbox/messages) opens the Messages tab.
  m = RegExp(r'^/inbox/announcements/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/inbox/announcements/${m[1]}');
  m = RegExp(r'^/inbox/messages/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/inbox/messages/${m[1]}');
  if (RegExp(r'^/inbox/messages/?$').hasMatch(path) ||
      (RegExp(r'^/inbox/?$').hasMatch(path) && query['tab'] == 'messages')) {
    return _route('/inbox?tab=messages');
  }
  if (RegExp(r'^/inbox(/.*)?$').hasMatch(path)) return _route('/inbox');
  if (path.startsWith('/scan')) return _route('/scan');
  if (path.startsWith('/settings')) return _route('/settings');
  if (path.startsWith('/leaderboards')) return _route('/leaderboards');
  // Wards: the list (co-guardian invite notifications land here) and one ward.
  m = RegExp(r'^/profile/wards/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/profile/wards/${m[1]}');
  if (RegExp(r'^/profile/wards/?$').hasMatch(path)) {
    return _route('/profile/wards');
  }
  // Follow requests (the "{name} wants to follow you" notification's url).
  if (RegExp(r'^/profile/follow-requests/?$').hasMatch(path)) {
    return _route('/profile/follow-requests');
  }
  // My sports and My records — their own pages since the records redesign.
  if (RegExp(r'^/profile/sports/?$').hasMatch(path)) {
    return _route('/profile/sports');
  }
  m = RegExp(r'^/profile/records/([^/]+)/?$').firstMatch(path);
  if (m != null) return _route('/profile/records/${m[1]}');
  if (RegExp(r'^/profile/records/?$').hasMatch(path)) {
    return _route('/profile/records');
  }
  // Profile anchors that name the progress block open the full progress page.
  if (path.startsWith('/profile') && (uri?.fragment ?? '') == 'achievements') {
    return _route('/progress');
  }

  // ── URLs whose home is a tab, not a page ──────────────────────────────────
  if (path.startsWith('/profile')) return _tab(HomeTab.profile);
  // A search link (/discover/search?q=…, or the older /discover?q=…) opens
  // the search page with that query.
  if (path.startsWith('/discover') || path.startsWith('/browse')) {
    final q = query['q']?.trim() ?? '';
    if (path.startsWith('/discover/search') || q.isNotEmpty) {
      return _route(
          q.isEmpty ? '/search' : '/search?q=${Uri.encodeQueryComponent(q)}');
    }
    return _tab(HomeTab.browse);
  }
  // /groups is a page now (Groups left the dock); ?tab=invites opens Invites.
  if (RegExp(r'^/groups/?$').hasMatch(path)) {
    if (query['create'] == '1') return _route('/groups?create=1');
    return _route(query['tab'] == 'invites' ? '/groups?tab=invites' : '/groups');
  }
  if (path == '/' ||
      path.startsWith('/dashboard') ||
      path.startsWith('/home')) {
    return _tab(HomeTab.home);
  }

  // Marketing pages and anything unknown: no native equivalent. The caller
  // decides where that lands.
  return _none;
}

/// A bare path, tolerating one that arrived without its leading slash.
String _pathOf(String raw) {
  final q = raw.indexOf(RegExp(r'[?#]'));
  final justPath = q >= 0 ? raw.substring(0, q) : raw;
  if (justPath.isEmpty) return '';
  return justPath.startsWith('/') ? justPath : '/$justPath';
}

/// Back-compatible helper for callers that only want a route.
String? resolveLinkRoute(String? url) => resolveLink(url).route;
