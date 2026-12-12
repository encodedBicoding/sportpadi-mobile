import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:sportpadi_mobile/core/theme/app_colors.dart';
import 'package:sportpadi_mobile/data/progression/progression_repository.dart';
import 'package:sportpadi_mobile/features/progression/progression_screens.dart'
    show showXpVisibilitySheet;
import 'package:sportpadi_mobile/shared/widgets/ui.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';

/// "Lv 3 · Starter  🔥 4" — the compact identity on player pages and cards.
class LevelBadge extends StatelessWidget {
  const LevelBadge(
      {super.key, required this.level, required this.title, this.streak});
  final int level;
  final String title;
  final int? streak;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: p.accent.withAlpha(26),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.accent.withAlpha(90)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(context.l10n.profile_lv3(level, title),
            style: TextStyle(
                color: p.accent, fontSize: 11, fontWeight: FontWeight.w700)),
        if ((streak ?? 0) > 0) ...[
          const SizedBox(width: 6),
          Icon(Icons.local_fire_department_rounded, size: 13, color: p.amber),
          Text('${streak!}',
              style: TextStyle(
                  color: p.amber, fontSize: 11, fontWeight: FontWeight.w700)),
        ],
      ]),
    );
  }
}

/// Progress to the next level.
class XpBar extends StatelessWidget {
  const XpBar({super.key, required this.progress, this.xp, this.nextLevelXp});
  final double progress;
  final int? xp;
  final int? nextLevelXp;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: LinearProgressIndicator(
          value: progress.clamp(0, 1),
          minHeight: 7,
          backgroundColor: p.line,
          valueColor: AlwaysStoppedAnimation(p.accent),
        ),
      ),
      if (xp != null) ...[
        const SizedBox(height: 4),
        Text(
          nextLevelXp != null
              ? context.l10n.profile_xpToNextLevel(xp ?? '', nextLevelXp! - xp!)
              : context.l10n.profile_xpMaxLevel(xp ?? ''),
          style: TextStyle(color: p.muted, fontSize: 11),
        ),
      ],
    ]);
  }
}

/// Streak pill: amber when alive, muted when not.
class StreakPill extends StatelessWidget {
  const StreakPill({super.key, required this.streak, this.compact = false});
  final Streak? streak;

  /// "4 wks" instead of "4-week streak" (Home's Your week card).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final n = streak?.current ?? 0;
    final on = n > 0;
    final paused = streak?.paused ?? false;
    final text = !on
        ? (compact ? context.l10n.profile_noStreak : context.l10n.profile_noStreakYet)
        : compact
            ? '$n wk${n == 1 ? '' : 's'}${paused ? ' · paused' : ''}'
            : '$n-week streak${paused ? ' · paused' : ''}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: on ? p.orangeTint : p.surface2,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.local_fire_department_rounded,
            size: 14, color: on ? p.orange : p.muted),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
              color: on ? p.orangeInk : p.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700),
        ),
      ]),
    );
  }
}

/// A small progress ring with a label in the middle (Your week, avatars).
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    this.size = 52,
    this.stroke = 6,
    this.label,
    this.child,
  });
  final double value;
  final double size;
  final double stroke;
  final String? label;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox(
          width: size,
          height: size,
          child: CircularProgressIndicator(
            value: value.clamp(0.0, 1.0),
            strokeWidth: stroke,
            strokeCap: StrokeCap.round,
            color: p.accent,
            backgroundColor: p.accentTint,
          ),
        ),
        if (child != null)
          child!
        else if (label != null)
          Text(label!,
              style: TextStyle(
                  color: p.ink,
                  fontSize: size * 0.27,
                  fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

/// Home: this week's challenges (3 of 4 pays the bonus) as a ring + chips,
/// the streak, missions and the next achievement within reach. The level
/// itself lives on the avatar in the Home header. Invisible until the server
/// has it.
class YourWeekCard extends ConsumerWidget {
  const YourWeekCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final d = ref.watch(yourWeekProvider).valueOrNull;
    if (d == null) return const SizedBox.shrink();
    final q = d.quests;
    final daysLeft = q?.endsAt == null
        ? null
        : (q!.endsAt!.difference(DateTime.now()).inHours / 24)
            .ceil()
            .clamp(0, 7);
    final done = q?.completed ?? 0;
    final needed = q?.needed ?? 3;
    final left = (needed - done).clamp(0, needed);
    final subtitle = q == null
        ? context.l10n.profile_level4(d.level, d.title)
        : q.rewarded
            ? context.l10n.profile_doneXpEarned(q.rewardXp)
            : '$left more for +${q.rewardXp} XP${daysLeft != null ? ' · ${daysLeft}d left' : ''}';
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: GlassCard(
        onTap: () => context.push('/progress'),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ProgressRing(
              value: q == null ? d.progress : (needed == 0 ? 0 : done / needed),
              label: q == null ? context.l10n.profile_l2(d.level) : '$done/$needed',
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.l10n.profile_yourWeek,
                        style: TextStyle(
                            color: p.ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.muted, fontSize: 12.5)),
                  ]),
            ),
            const SizedBox(width: 8),
            StreakPill(streak: d.streak, compact: true),
          ]),
          // Level, XP and the week's movement — spelled out.
          const SizedBox(height: 12),
          PointsStrip(week: d),
          if (q != null && q.quests.isNotEmpty) ...[
            const SizedBox(height: 12),
            LayoutBuilder(builder: (context, c) {
              final w = (c.maxWidth - 8) / 2;
              return Wrap(spacing: 8, runSpacing: 8, children: [
                for (final qq in q.quests)
                  Container(
                    width: w,
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: qq.done ? p.accentTint : p.surface2,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(children: [
                      if (qq.done) ...[
                        Icon(Icons.check_rounded,
                            size: 15, color: p.accentDeep),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Text(qq.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: qq.done ? p.accentDeep : p.ink,
                                fontSize: 12,
                                fontWeight: FontWeight.w600)),
                      ),
                      if (!qq.done)
                        Text('${qq.progress}/${qq.target}',
                            style: TextStyle(
                                color: p.muted,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600)),
                    ]),
                  ),
              ]);
            }),
          ],
          if (q != null && q.missions.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final m in q.missions)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: p.orangeTint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(children: [
                  Icon(
                      m.done
                          ? Icons.check_circle_rounded
                          : Icons.rocket_launch_outlined,
                      size: 16,
                      color: m.done ? p.accentDeep : p.orangeInk),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: p.ink,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                          Text(
                            '${m.progress}/${m.target}'
                            '${m.endsAt != null ? ' · ends ${m.endsAt!.day}/${m.endsAt!.month}' : ''}',
                            style: TextStyle(color: p.muted, fontSize: 11.5),
                          ),
                        ]),
                  ),
                  Text(context.l10n.profile_xp2(m.xp),
                      style: TextStyle(
                          color: p.orangeInk,
                          fontSize: 12,
                          fontWeight: FontWeight.w800)),
                ]),
              ),
          ],
          if (d.next != null) ...[
            const SizedBox(height: 8),
            Row(children: [
              Icon(Icons.auto_awesome_rounded, size: 15, color: p.orange),
              const SizedBox(width: 8),
              Expanded(
                child: Text(context.l10n.profile_nextUnlock2(d.next!.title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: p.ink,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600)),
              ),
              Text('${d.next!.current}/${d.next!.target}',
                  style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// The player's own progression block on Profile: level, XP bar, streak,
/// per-sport levels, "Your game" for the selected sport, and the top three
/// achievements with a way into the full grid.
class ProfileProgressionSection extends ConsumerWidget {
  const ProfileProgressionSection(
      {super.key, this.userId, this.categoryId, this.categoryNames = const {}});
  final String? userId;
  final String? categoryId;
  final Map<String, String> categoryNames;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final d = ref.watch(myProgressionProvider).valueOrNull;
    if (d == null) return const SizedBox.shrink();
    final strengths = (userId != null && categoryId != null)
        ? ref
                .watch(strengthsProvider(
                    (userId: userId!, categoryId: categoryId!)))
                .valueOrNull ??
            const <Strength>[]
        : const <Strength>[];
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Eyebrow(context.l10n.profile_progress),
          const Spacer(),
          // Who can see the XP number and streaks (web parity: "XP private").
          InkWell(
            onTap: () => showXpVisibilitySheet(context),
            borderRadius: BorderRadius.circular(999),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(
                    d.isPublic
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 13,
                    color: p.muted),
                const SizedBox(width: 4),
                Text(d.isPublic ? context.l10n.profile_xpPublic : context.l10n.profile_xpPrivate,
                    style: TextStyle(
                        color: p.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500)),
              ]),
            ),
          ),
          const SizedBox(width: 12),
          InkWell(
            onTap: () => context.push('/leaderboards'),
            child: Text(context.l10n.profile_leaderboards,
                style: TextStyle(
                    color: p.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 8),
        GlassCard(
          onTap: () => context.push('/progress'),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: d.title,
                      style: TextStyle(
                          color: p.ink,
                          fontSize: 20,
                          fontWeight: FontWeight.w800)),
                  TextSpan(
                      text: context.l10n.profile_level3(d.level),
                      style: TextStyle(
                          color: p.muted,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ])),
              ),
              StreakPill(streak: d.weekly),
            ]),
            const SizedBox(height: 10),
            XpBar(progress: d.progress, xp: d.xp, nextLevelXp: d.nextLevelXp),
            if (d.categories.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final c in d.categories)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: p.line)),
                    child: Text(
                        '${categoryNames[c.categoryId] ?? 'Sport'}: ${c.title}',
                        style: TextStyle(color: p.ink, fontSize: 11)),
                  ),
              ]),
            ],
          ]),
        ),
        if (strengths.isNotEmpty) ...[
          const SizedBox(height: 10),
          GlassCard(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(context.l10n.profile_yourGame,
                      style: TextStyle(
                          color: p.ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  for (final s in strengths)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(children: [
                              Expanded(
                                child: Text(
                                    '${s.icon != null ? '${s.icon} ' : ''}${s.label}',
                                    style: TextStyle(
                                        color: p.ink,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600)),
                              ),
                              Text(
                                  context.l10n.profile_top(s.value, (100 - s.percentile).clamp(1, 100)),
                                  style: TextStyle(
                                      color: p.muted, fontSize: 11.5)),
                            ]),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: (s.percentile.clamp(4, 100)) / 100,
                                minHeight: 5,
                                backgroundColor: p.line,
                                valueColor: AlwaysStoppedAnimation(p.accent),
                              ),
                            ),
                          ]),
                    ),
                  const SizedBox(height: 4),
                  Text(
                      context.l10n.profile_comparedWithEveryoneWhoPlays,
                      style: TextStyle(color: p.muted, fontSize: 10.5)),
                ]),
          ),
        ],
        const SizedBox(height: 10),
        GlassCard(
          onTap: () => context.push('/progress'),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Text(
                    context.l10n.profile_achievements2(d.unlocked.length, d.catalogue.length),
                    style: TextStyle(
                        color: p.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w700)),
              ),
              Icon(Icons.chevron_right_rounded, color: p.muted),
            ]),
            const SizedBox(height: 6),
            if (d.unlocked.isEmpty)
              Text(context.l10n.profile_checkInToYourFirst2,
                  style: TextStyle(color: p.muted, fontSize: 12.5))
            else
              for (final a in d.unlocked.take(3))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Icon(Icons.emoji_events_rounded, size: 16, color: p.amber),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(a.title,
                          style: TextStyle(
                              color: p.ink,
                              fontSize: 13,
                              fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
            // Kudos from teammates — the work no stat records.
            if (d.kudos.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(context.l10n.profile_kudosFromTeammates,
                  style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final k in d.kudos)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: p.orange.withAlpha(38), borderRadius: BorderRadius.circular(99)),
                    child: Text('${k.icon} ${k.label}${k.count > 1 ? ' ×${k.count}' : ''}',
                        style: TextStyle(color: p.ink, fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ),
              ]),
            ],
          ]),
        ),
      ]),
    );
  }
}

/// Ring colour for an earned avatar frame (null = no frame).
Color? frameColor(String frame) => switch (frame) {
      'bronze' => const Color(0xFFB0712F),
      'silver' => const Color(0xFFC9CED6),
      'gold' => const Color(0xFFF5B82E),
      'legend' => const Color(0xFFD946EF),
      _ => null,
    };

/// Wraps an avatar in the player's earned frame (nothing below Regular).
class FramedAvatar extends ConsumerWidget {
  const FramedAvatar({super.key, required this.userId, required this.child});
  final String? userId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = userId == null
        ? null
        : ref.watch(identityProvider(userId!)).valueOrNull;
    final c = id == null ? null : frameColor(id.frame);
    if (c == null) return child;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
            color: c,
            width: id!.frame == 'gold' || id.frame == 'legend' ? 3 : 2),
        boxShadow: id.frame == 'legend'
            ? [BoxShadow(color: c.withAlpha(110), blurRadius: 14)]
            : null,
      ),
      child: child,
    );
  }
}

/// A group's own level, streak, numbers and achievements (group page).
class GroupReputationCard extends ConsumerWidget {
  const GroupReputationCard({super.key, required this.groupId, this.isAdmin = false});
  final String groupId;

  /// Admins also get the way into missions (web parity).
  final bool isAdmin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final d = ref.watch(groupProgressionProvider(groupId)).valueOrNull;
    if (d == null || d.xp == 0) return const SizedBox.shrink();
    Widget stat(IconData icon, String n, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: p.line)),
            child: Column(children: [
              Icon(icon, size: 15, color: p.accent),
              const SizedBox(height: 2),
              Text('$n $label', style: TextStyle(color: p.ink, fontSize: 11.5)),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GlassCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.l10n.profile_groupLevel2,
                        style: TextStyle(
                            color: p.muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1)),
                    Text(context.l10n.profile_level(d.level),
                        style: TextStyle(
                            color: p.ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w800)),
                  ]),
            ),
            if (d.weeklyStreak > 0)
              StreakPill(
                  streak: Streak(
                      current: d.weeklyStreak,
                      best: d.weeklyStreak,
                      paused: false)),
          ]),
          const SizedBox(height: 8),
          XpBar(progress: d.progress),
          const SizedBox(height: 10),
          Row(children: [
            stat(Icons.emoji_events_outlined, '${d.games}', 'games'),
            const SizedBox(width: 6),
            stat(Icons.groups_outlined, '${d.players}', 'players'),
            const SizedBox(width: 6),
            stat(Icons.place_outlined, '${d.venues}', 'venues'),
          ]),
          if (d.achievements.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in d.achievements)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: p.accent.withAlpha(20),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: p.accent.withAlpha(80)),
                  ),
                  child: Text('✓ $a',
                      style: TextStyle(color: p.ink, fontSize: 11)),
                ),
            ]),
          ],
          if (isAdmin) ...[
            const SizedBox(height: 10),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => context.push('/groups/$groupId/missions'),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.rocket_launch_outlined, size: 14, color: p.greenText),
                const SizedBox(width: 6),
                Text(context.l10n.profile_missionsForYourPlayers,
                    style: TextStyle(color: p.greenText, fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}


String _fmtPts(int n) {
  final s = n.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '${n < 0 ? '-' : ''}$b';
}

/// "1,240 XP · ▲ 85 in 7d" — the Home header's one-liner. Tapping opens
/// Progress. Loss shows in amber ("▼ 12"), nothing moved shows "no change".
class PointsLine extends StatelessWidget {
  const PointsLine({super.key, required this.week, this.onTap});
  final YourWeek week;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = week.recent;
    final net = r?.net ?? 0;
    final Color tone = net > 0 ? p.accentDeep : net < 0 ? p.amber : p.muted;
    final move = r == null
        ? ''
        : net == 0
            ? 'no change in ${r.days}d'
            : '${net > 0 ? '▲' : '▼'} ${_fmtPts(net.abs())} in ${r.days}d';
    return Semantics(
      button: onTap != null,
      label: context.l10n.profile_xpLevel(_fmtPts(week.xp), week.level, move),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.stars_rounded, size: 14, color: p.orange),
            const SizedBox(width: 4),
            Text('${_fmtPts(week.xp)} XP',
                style: TextStyle(color: p.ink, fontSize: 12.5, fontWeight: FontWeight.w700)),
            if (move.isNotEmpty) ...[
              Text(' · ', style: TextStyle(color: p.muted, fontSize: 12.5)),
              Text(move, style: TextStyle(color: tone, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Three tiles — Level · XP · Last N days (gained / lost) — for the
/// "Your week" card and the Progress screen.
class PointsStrip extends StatelessWidget {
  const PointsStrip({super.key, required this.week});
  final YourWeek week;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = week.recent;
    Widget tile(String label, String value, {Color? valueColor, String? sub}) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label.toUpperCase(),
                  style: TextStyle(color: p.muted, fontSize: 9.5, letterSpacing: 0.8, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: valueColor ?? p.ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()])),
              if (sub != null)
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 10.5)),
            ]),
          ),
        );
    final toNext = week.nextLevelXp == null ? null : week.nextLevelXp! - week.xp;
    final net = r?.net ?? 0;
    return Row(children: [
      tile(context.l10n.profile_level2, '${week.level} · ${week.title}', sub: toNext == null ? context.l10n.profile_topLevel : context.l10n.profile_toNext(_fmtPts(toNext))),
      const SizedBox(width: 8),
      tile('XP', _fmtPts(week.xp), sub: context.l10n.profile_allTime),
      const SizedBox(width: 8),
      tile(
        context.l10n.profile_lastDays(r?.days ?? 7),
        r == null ? '—' : net == 0 ? '0' : '${net > 0 ? '+' : ''}${_fmtPts(net)}',
        valueColor: net > 0 ? p.accentDeep : net < 0 ? p.amber : null,
        sub: r == null || (r.gained == 0 && r.lost == 0)
            ? 'nothing yet'
            : r.lost == 0
                ? 'earned ${_fmtPts(r.gained)} XP'
                : '+${_fmtPts(r.gained)} / ${_fmtPts(r.lost)} XP',
      ),
    ]);
  }
}
