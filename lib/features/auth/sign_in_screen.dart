import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:sportpadi_mobile/core/network/api_exception.dart';
import 'package:sportpadi_mobile/core/router/app_router.dart'
    show safeRedirectTarget;
import 'package:sportpadi_mobile/core/theme/app_colors.dart';
import 'package:sportpadi_mobile/features/auth/auth_controller.dart';
import 'package:sportpadi_mobile/features/auth/auth_scaffold.dart';
import 'package:sportpadi_mobile/features/auth/social_buttons.dart';
import 'package:sportpadi_mobile/shared/widgets/ui.dart';
import 'package:sportpadi_mobile/core/i18n/l10n.dart';

/// Sign in / create account (2026): dark pitch cover with logo, close and a
/// title that follows the mode (and names what's behind a gated link), then
/// the form card on the cover's edge — pill segmented switch, filled inputs
/// with icons, show-password, soft error box, ink pill with spinner — and a
/// "New to SportPadi? Create an account" line under it.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});
  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _isSignUp = false;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  bool _prefilled = false;

  /// Coming back from "Forgot password" by address (not by pop) carries the
  /// email in `?email=` — put it in the form.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final query = GoRouterState.of(context).uri.queryParameters;
    final email = query['email'];
    if (email != null && email.isNotEmpty) _email.text = email;
    // `?mode=signup` (the web's own parameter): a "Sign up" button that sent
    // them here — the highlights visitor sheet's — opens on the sign-up form.
    if (query['mode'] == 'signup') _isSignUp = true;
  }

  /// Forgot password: take what's typed along, and bring the address back.
  Future<void> _forgotPassword() async {
    final typed = _email.text.trim();
    final back = await context.push<String>(Uri(
      path: '/forgot-password',
      queryParameters: typed.isEmpty ? null : {'email': typed},
    ).toString());
    if (!mounted || back == null || back.isEmpty) return;
    setState(() {
      _email.text = back;
      _password.clear();
      _error = null;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ctrl = ref.read(authControllerProvider.notifier);
      if (_isSignUp) {
        await ctrl.signUp(
            _name.text.trim(), _email.text.trim(), _password.text);
      } else {
        await ctrl.signIn(_email.text.trim(), _password.text);
      }
      if (mounted) _leaveAfterSuccess();
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = l10n.auth_somethingWentWrongPleaseTry);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Where to go once signed in. The router's redirect used to be trusted to
  /// do this on its own, and it does when this page was reached with `go`
  /// (cold start on a gated link). But from the guest shell this page is
  /// PUSHED on top of Home, and go_router evaluates its redirect against
  /// the underlying location — Home — which is fine for a signed-in user, so
  /// nothing moved and the form just sat there after a successful sign-in.
  /// So: leave explicitly, and leave LATE. The session change also fires the
  /// router's refresh, which re-parses the current stack — sign-in page
  /// included — and re-applies it when that parse resolves. Navigating in
  /// the same tick as the sign-in call races that re-apply, and loses: the
  /// stale stack lands after our pop and the form is back. Waiting for the
  /// next frame puts us after every pending parse, so what we set is what
  /// stays. And `go`, not `pop`: it replaces the whole stack with Home (the
  /// gate renders it as the member shell), so nothing is left to reappear;
  /// the gated destination, if any, goes on top of that.
  ///
  /// A NEW account (or any session that still has to confirm its email)
  /// with somewhere to go: only `/verify-email?redirect=<target>`. The router
  /// would turn both the `go('/home')` and the `push(target)` into a
  /// verify-email page of their own — two pages, two codes emailed, the
  /// first one dead — and the verify page, which had no redirect, then lost
  /// the target (review highlights-visitors-app.md MED-1; every gated
  /// sign-up, not only highlights'). `VerifyEmailScreen` carries it on.
  void _leaveAfterSuccess() {
    final target = safeRedirectTarget(
        GoRouterState.of(context).uri.queryParameters['redirect']);
    final router = GoRouter.of(context);
    final verify =
        ref.read(authControllerProvider).valueOrNull?.needsEmailVerification ??
            false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (verify && target != null) {
        router.go(Uri(
            path: '/verify-email',
            queryParameters: {'redirect': target}).toString());
        return;
      }
      router.go('/home');
      if (target != null) router.push(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Arrived here because something they tapped needs an account? Say so —
    // a sign-in page that appears out of nowhere reads as a wall; one that
    // explains itself reads as a door.
    final wanted = GoRouterState.of(context).uri.queryParameters['redirect'];
    final gated = wanted != null && wanted.isNotEmpty;
    final up = _isSignUp;

    return AuthScaffold(
      eyebrow: gated ? context.l10n.auth_accountNeeded : (up ? context.l10n.auth_joinFree : context.l10n.auth_welcomeBack),
      title: up ? context.l10n.auth_createYourAccount : context.l10n.auth_signInToPlay,
      subtitle: Text(gated
          ? _gateLine(wanted, signUp: up)
          : up
              ? context.l10n.auth_oneAccountForEverySport
              : context.l10n.auth_yourGamesGroupsAndRecord),
      // Pushed from the guest shell → pop back to it; sent here by the
      // router (a gated link) → there's nothing underneath, so go Home.
      onClose: () => context.canPop() ? context.pop() : context.go('/home'),
      card: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(28),
          boxShadow: cardShadow(context),
        ),
        child: AutofillGroup(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SpSegmented(
                  options: [context.l10n.auth_signIn, context.l10n.auth_createAccount],
                  index: up ? 1 : 0,
                  onChanged: (i) => _setMode(i == 1),
                ),
                const SizedBox(height: 18),
                // Google / Apple first: one tap, no password to invent. The
                // same buttons create an account or sign into one.
                if (SocialSignInRow.hasAny) ...[
                  SocialSignInRow(
                    enabled: !_busy,
                    onSuccess: _leaveAfterSuccess,
                    onError: (m) => setState(() => _error = m),
                  ),
                  const SizedBox(height: 16),
                  const OrWithEmail(),
                  const SizedBox(height: 16),
                ],
                if (up) ...[
                  TextFormField(
                    controller: _name,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.name],
                    decoration: authInput(context,
                        label: context.l10n.auth_yourName, icon: Icons.person_outline_rounded),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? context.l10n.auth_enterYourName
                        : null,
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  autofillHints: const [AutofillHints.email],
                  decoration: authInput(context,
                      label: context.l10n.auth_email, icon: Icons.mail_outline_rounded),
                  validator: (v) => (v == null || !v.contains('@'))
                      ? context.l10n.auth_enterAValidEmail
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: !_showPassword,
                  textInputAction: TextInputAction.done,
                  autofillHints: [
                    up ? AutofillHints.newPassword : AutofillHints.password
                  ],
                  onFieldSubmitted: (_) => _submit(),
                  decoration: authInput(
                    context,
                    label: context.l10n.auth_password,
                    icon: Icons.lock_outline_rounded,
                    suffix: IconButton(
                      tooltip:
                          _showPassword ? context.l10n.auth_hidePassword : context.l10n.auth_showPassword,
                      icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 20,
                          color: p.muted),
                      onPressed: () =>
                          setState(() => _showPassword = !_showPassword),
                    ),
                  ),
                  validator: (v) => (v == null || v.length < 8)
                      ? context.l10n.auth_atLeast8CharactersShort
                      : null,
                ),
                if (up) ...[
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(context.l10n.auth_atLeast8Characters,
                        style: TextStyle(color: p.muted, fontSize: 12)),
                  ),
                ] else
                  Align(
                    alignment: Alignment.centerRight,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: _busy ? null : _forgotPassword,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 8, 4, 2),
                        child: Text(context.l10n.auth_forgotPassword2,
                            style: TextStyle(
                                color: p.greenText,
                                fontSize: 13,
                                fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  AuthError(_error!),
                ],
                const SizedBox(height: 18),
                AuthPrimaryButton(
                  label: up ? context.l10n.auth_createAccount : context.l10n.auth_signIn,
                  busy: _busy,
                  onTap: _submit,
                ),
              ],
            ),
          ),
        ),
      ),
      footer: [
        const SizedBox(height: 18),
        Center(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(up ? context.l10n.auth_alreadyHaveAnAccount2 : context.l10n.auth_newToSportPadi2,
                  style: TextStyle(color: p.muted, fontSize: 13.5)),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _setMode(!up),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Text(up ? context.l10n.auth_signIn : context.l10n.auth_createAnAccount,
                      style: TextStyle(
                          color: p.greenText,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          context.l10n.auth_byContinuingYouAgreeTo2,
          textAlign: TextAlign.center,
          style: TextStyle(color: p.muted, fontSize: 11.5),
        ),
      ],
    );
  }

  void _setMode(bool signUp) => setState(() {
        _isSignUp = signUp;
        _error = null;
      });
}

/// One line naming what's behind the door, from the path they were sent from.
String _gateLine(String raw, {bool signUp = false}) {
  final t = l10n;
  final uri = Uri.tryParse(Uri.decodeComponent(raw));
  final path = uri?.path ?? '';
  // From a highlight (the visitor sheet, highlight_visitor.dart): the sheet's
  // own words where they fit — posting, or commenting — and the plain
  // "continue" otherwise (review highlights-visitors-app.md L5; no new key).
  if (path == '/highlights/new' && signUp) return t.highlights_visitorPostText;
  if (path.startsWith('/highlights/') &&
      signUp &&
      uri?.queryParameters['comments'] == '1') {
    return t.highlights_visitorCommentText;
  }
  if (path.startsWith('/events/')) {
    return signUp
        ? t.auth_createAnAccountToOpenThisEvent
        : t.auth_signInToOpenThisEvent;
  }
  if (path.startsWith('/tournaments/')) {
    return signUp
        ? t.auth_createAnAccountToOpenThisTournament
        : t.auth_signInToOpenThisTournament;
  }
  if (path.startsWith('/groups/')) {
    return signUp
        ? t.auth_createAnAccountToOpenThisGroup
        : t.auth_signInToOpenThisGroup;
  }
  if (path.startsWith('/teams/')) {
    return signUp
        ? t.auth_createAnAccountToOpenThisTeam
        : t.auth_signInToOpenThisTeam;
  }
  if (path.startsWith('/players/')) {
    return signUp
        ? t.auth_createAnAccountToViewThisPlayer
        : t.auth_signInToViewThisPlayer;
  }
  return signUp ? t.auth_createAnAccountToContinue : t.auth_signInToContinue;
}
