import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

bool isPasswordRecoveryType(String? type) =>
    type == 'recovery' || type == AuthChangeEvent.passwordRecovery.name;

bool isPasswordResetLink(Uri uri) =>
    uri.queryParameters.containsKey('reset_password');
/// The base app URL to return to after an email confirmation, keeping any
/// platform access code needed to open the hosted web app.
String appAuthRedirect(Uri uri) {
  final query = <String, String>{};
  final shareCode = uri.queryParameters['sharecode'];
  if (shareCode != null && shareCode.isNotEmpty) {
    query['sharecode'] = shareCode;
  }
  return Uri.parse(uri.origin)
      .replace(path: '/', queryParameters: query)
      .toString();
}

String passwordResetRedirect(Uri uri) {
  final query = <String, String>{'reset_password': '1'};
  final shareCode = uri.queryParameters['sharecode'];
  if (shareCode != null && shareCode.isNotEmpty) {
    query['sharecode'] = shareCode;
  }
  return Uri.parse(uri.origin)
      .replace(path: '/', queryParameters: query)
      .toString();
}

enum PasswordRecoveryEvent { recovered, signedOut }

abstract interface class PasswordRecoveryData {
  Stream<PasswordRecoveryEvent> get changes;
  bool get hasSession;
  Future<void> request(String email);
  Future<void> exchange(Uri link);
  Future<void> update(String password);
}

class PasswordRecoveryStore implements PasswordRecoveryData {
  const PasswordRecoveryStore(this.client);
  final SupabaseClient client;
  @override
  bool get hasSession => client.auth.currentSession != null;
  @override
  Stream<PasswordRecoveryEvent> get changes => client.auth.onAuthStateChange
      .where(
        (state) =>
            state.event == AuthChangeEvent.passwordRecovery ||
            state.event == AuthChangeEvent.signedOut,
      )
      .map(
        (state) => state.event == AuthChangeEvent.passwordRecovery
            ? PasswordRecoveryEvent.recovered
            : PasswordRecoveryEvent.signedOut,
      );
  @override
  Future<void> request(String email) => client.auth.resetPasswordForEmail(
    email,
    redirectTo: kIsWeb ? passwordResetRedirect(Uri.base) : null,
  );
  @override
  Future<void> exchange(Uri link) async {
    final response = await client.auth.getSessionFromUrl(link);
    if (!isPasswordRecoveryType(response.redirectType)) {
      throw StateError('Use a password reset link.');
    }
  }

  @override
  Future<void> update(String password) async {
    if (!hasSession) throw AuthSessionMissingException();
    await client.auth.updateUser(UserAttributes(password: password));
  }
}

String _recoveryError(Object error) {
  if (error is AuthException) {
    return switch (error.code) {
      'over_email_send_rate_limit' || 'over_request_rate_limit' =>
        'Please wait a few minutes before trying again.',
      'weak_password' => 'Choose a stronger password with a mix of characters.',
      'same_password' => 'Choose a password different from your current one.',
      'session_not_found' ||
      'refresh_token_not_found' ||
      'refresh_token_already_used' =>
        'Your reset session has ended. Request a new link.',
      _ => 'Couldn’t complete this request. Try again or request a new reset link.',
    };
  }
  return 'Couldn’t connect. Check your internet and try again.';
}

class PasswordRecoveryHost extends StatefulWidget {
  const PasswordRecoveryHost({
    super.key,
    required this.store,
    required this.child,
    this.link,
  });
  final PasswordRecoveryData store;
  final Widget child;
  final Uri? link;
  @override
  State<PasswordRecoveryHost> createState() => _PasswordRecoveryHostState();
}

class _PasswordRecoveryHostState extends State<PasswordRecoveryHost> {
  late final StreamSubscription<PasswordRecoveryEvent> subscription;
  late bool active = widget.link != null;
  late bool processing = widget.link != null;
  bool unusable = false;
  @override
  void initState() {
    super.initState();
    subscription = widget.store.changes.listen(
      (event) {
        if (!mounted) return;
        if (event == PasswordRecoveryEvent.recovered) {
          setState(() {
            active = true;
            unusable = false;
          });
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Navigator.of(context).popUntil((route) => route.isFirst);
            }
          });
        } else if (active && !processing) {
          setState(() => unusable = true);
        }
      },
      onError: (Object error, StackTrace stack) {
        if (mounted && active) {
          setState(() {
            unusable = true;
            processing = false;
          });
        }
      },
    );
    if (widget.link != null) exchange(widget.link!);
  }

  Future<void> exchange(Uri link) async {
    try {
      await widget.store.exchange(link);
      if (mounted) setState(() => unusable = !widget.store.hasSession);
    } catch (_) {
      if (mounted) setState(() => unusable = true);
    } finally {
      if (mounted) {
        setState(() => processing = false);
        // Preserve the reset route on refresh, while removing the consumed code.
        if (kIsWeb) {
          await SystemNavigator.routeInformationUpdated(
            uri: Uri.parse('/?reset_password=1'),
            replace: true,
          );
        }
      }
    }
  }

  void finish() {
    if (kIsWeb) {
      unawaited(
        SystemNavigator.routeInformationUpdated(
          uri: Uri.parse('/'),
          replace: true,
        ),
      );
    }
    setState(() => active = false);
  }

  @override
  void dispose() {
    subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!active) return widget.child;
    if (processing) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (unusable || !widget.store.hasSession) {
      return Scaffold(
        appBar: AppBar(title: const Text('Reset password')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'This reset link couldn’t be used. Request a new link and open it in this browser.',
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) =>
                          PasswordResetRequestScreen(store: widget.store),
                    ),
                  ),
                  child: const Text('Request a new link'),
                ),
                TextButton(
                  onPressed: finish,
                  child: const Text('Back to RoamFlock'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return PasswordUpdateScreen(
      store: widget.store,
      onFinished: finish,
      onRequestNewLink: () => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => PasswordResetRequestScreen(store: widget.store),
        ),
      ),
    );
  }
}

class PasswordResetRequestScreen extends StatefulWidget {
  const PasswordResetRequestScreen({
    super.key,
    required this.store,
    this.email = '',
  });
  final PasswordRecoveryData store;
  final String email;
  @override
  State<PasswordResetRequestScreen> createState() =>
      _PasswordResetRequestState();
}

class _PasswordResetRequestState extends State<PasswordResetRequestScreen> {
  final form = GlobalKey<FormState>();
  late final email = TextEditingController(text: widget.email);
  bool busy = false, sent = false;
  String? error;
  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (busy || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.store.request(email.text.trim());
      if (mounted) setState(() => sent = true);
    } catch (e) {
      if (mounted) setState(() => error = _recoveryError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Forgot password')),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Form(
            key: form,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  sent ? 'Check your inbox' : 'Reset your password',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  sent
                      ? 'If an account uses this email, you’ll receive a reset link. Open the latest link in the same browser where you requested it.'
                      : 'Enter the email address you use for RoamFlock.',
                ),
                const SizedBox(height: 24),
                if (!sent) ...[
                  TextFormField(
                    controller: email,
                    enabled: !busy,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    autocorrect: false,
                    onFieldSubmitted: (_) => send(),
                    decoration: const InputDecoration(
                      labelText: 'Email address',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                            .hasMatch((value ?? '').trim())
                        ? null
                        : 'Enter a valid email address.',
                  ),
                  const SizedBox(height: 16),
                  if (error != null) Text(error!),
                  FilledButton(
                    onPressed: busy ? null : send,
                    child: Text(busy ? 'Sending…' : 'Send reset link'),
                  ),
                ] else
                  TextButton(
                    onPressed: () => setState(() => sent = false),
                    child: const Text('Request another link'),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class PasswordUpdateScreen extends StatefulWidget {
  const PasswordUpdateScreen({
    super.key,
    required this.store,
    required this.onFinished,
    required this.onRequestNewLink,
  });
  final PasswordRecoveryData store;
  final VoidCallback onFinished, onRequestNewLink;
  @override
  State<PasswordUpdateScreen> createState() => _PasswordUpdateState();
}

class _PasswordUpdateState extends State<PasswordUpdateScreen> {
  final form = GlobalKey<FormState>();
  final password = TextEditingController(),
      confirmation = TextEditingController();
  bool busy = false, hidden = true, updated = false;
  String? error;
  @override
  void dispose() {
    password.dispose();
    confirmation.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.store.update(password.text);
      if (mounted) {
        password.clear();
        confirmation.clear();
        setState(() => updated = true);
      }
    } catch (e) {
      if (mounted) setState(() => error = _recoveryError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Set a new password')),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Form(
            key: form,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  updated ? 'Password updated' : 'Choose a new password',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 20),
                if (updated) ...[
                  const Text(
                    'Your new password is ready to use for your next login.',
                  ),
                  FilledButton(
                    onPressed: widget.onFinished,
                    child: const Text('Continue to RoamFlock'),
                  ),
                ] else ...[
                  TextFormField(
                    controller: password,
                    enabled: !busy,
                    obscureText: hidden,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: const [AutofillHints.newPassword],
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: 'New password',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        onPressed: busy
                            ? null
                            : () => setState(() => hidden = !hidden),
                        tooltip: hidden ? 'Show password' : 'Hide password',
                        icon: Icon(
                          hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    validator: (value) => (value ?? '').runes.length < 8
                        ? 'Use at least 8 characters.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: confirmation,
                    enabled: !busy,
                    obscureText: hidden,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: const [AutofillHints.newPassword],
                    onFieldSubmitted: (_) => save(),
                    decoration: const InputDecoration(
                      labelText: 'Confirm new password',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        value != password.text ? 'Passwords must match.' : null,
                  ),
                  const SizedBox(height: 16),
                  if (error != null) Text(error!),
                  FilledButton(
                    onPressed: busy ? null : save,
                    child: Text(busy ? 'Saving…' : 'Save new password'),
                  ),
                  TextButton(
                    onPressed: busy ? null : widget.onRequestNewLink,
                    child: const Text('Request a new link'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
