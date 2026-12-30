import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'trips.dart';
import 'password_recovery.dart';
import 'reporting.dart';
import 'traveller_profile.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final resetLink = kIsWeb && isPasswordResetLink(Uri.base) ? Uri.base : null;
  final sharedTrip = kIsWeb ? sharedTripIdFrom(Uri.base) : null;
  await Supabase.initialize(
    authOptions: FlutterAuthClientOptions(
      detectSessionInUri: resetLink == null,
    ),
    url: 'https://nrxavcfiodljnslpnftn.supabase.co',
    publishableKey: 'sb_publishable_eljdl85mUOSmQEDzxWCcIg_HI0v9hbK',
  );
  runApp(
    MyApp(
      client: Supabase.instance.client,
      resetLink: resetLink,
      sharedTripId: sharedTrip,
    ),
  );
}

const forest = Color(0xFF0E3B2E);
const mist = Color(0xFFE1F4EA);

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.client, this.resetLink, this.sharedTripId});
  final Uri? resetLink;
  final String? sharedTripId;
  final SupabaseClient? client;

  @override
  Widget build(BuildContext context) => MaterialApp(
    initialRoute: '/',
    title: 'RoamFlock',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      fontFamily: 'Plus Jakarta Sans',
      colorScheme: ColorScheme.fromSeed(seedColor: forest),
      scaffoldBackgroundColor: const Color(0xFFF8F9F4),
    ),
    home: client == null
        ? const WelcomeScreen()
        : PasswordRecoveryHost(
            store: PasswordRecoveryStore(client!),
            link: resetLink,
            child: SessionGate(client: client!, sharedTripId: sharedTripId),
          ),
  );
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  void openAccount(BuildContext context, bool register) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AccountScreen(register: register),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: forest,
    body: Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/spiti.png',
          fit: BoxFit.cover,
          excludeFromSemantics: true,
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x8C0B231B),
                Color(0x050B231B),
                Color(0xC9061A15),
                Color(0xF7061A15),
              ],
              stops: [0, .35, .73, 1],
            ),
          ),
        ),
        SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 528),
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final top = (bounds.maxHeight * .076).clamp(24.0, 65.0);
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: bounds.maxHeight),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(24, top, 24, 25),
                        child: DefaultTextStyle(
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            color: Colors.white,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: forest,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const CustomPaint(painter: Emblem()),
                                  ),
                                  const SizedBox(width: 9),
                                  const Flexible(
                                    child: Text(
                                      'RoamFlock',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Padding(
                                padding: const EdgeInsets.only(top: 70),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Row(
                                      children: [
                                        Icon(
                                          Icons.location_on_outlined,
                                          size: 15,
                                          color: Colors.white,
                                        ),
                                        SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            'SPITI VALLEY, INDIA',
                                            style: TextStyle(
                                              fontSize: 10,
                                              letterSpacing: 1.5,
                                              fontWeight: FontWeight.w800,
                                              shadows: [Shadow(blurRadius: 6)],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 21),
                                    Text(
                                      'Explore\ntogether.',
                                      style: TextStyle(
                                        fontSize: bounds.maxWidth < 350
                                            ? 46
                                            : 56,
                                        height: .98,
                                        letterSpacing: -2,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    const Text(
                                      'One place for the plans, the people,\nand everything in between.',
                                      style: TextStyle(
                                        fontSize: 14,
                                        height: 1.43,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    SizedBox(
                                      height: (bounds.maxHeight * .085).clamp(
                                        30.0,
                                        72.0,
                                      ),
                                    ),
                                    SizedBox(
                                      width: double.infinity,
                                      child: FilledButton(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: mist,
                                          foregroundColor: forest,
                                          minimumSize: const Size(0, 52),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                        ),
                                        onPressed: () =>
                                            openAccount(context, true),
                                        child: const Text(
                                          'Get started',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Center(
                                      child: TextButton(
                                        onPressed: () =>
                                            openAccount(context, false),
                                        style: TextButton.styleFrom(
                                          foregroundColor: Colors.white,
                                        ),
                                        child: const Text(
                                          'I already have an account',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class Emblem extends CustomPainter {
  const Emblem();
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(14, 37)
        ..lineTo(14, 11)
        ..lineTo(26, 11)
        ..cubicTo(37, 11, 37, 26, 26, 26)
        ..lineTo(14, 26)
        ..moveTo(24, 26)
        ..lineTo(34, 37),
      pen,
    );
    canvas.drawPath(
      Path()
        ..moveTo(14, 23)
        ..lineTo(20, 17)
        ..lineTo(25, 23)
        ..lineTo(29, 20)
        ..lineTo(32, 23),
      pen..strokeWidth = 1.5,
    );
    canvas.drawCircle(
      const Offset(28, 16),
      2,
      Paint()..color = const Color(0xFFFF8A3D),
    );
  }

  @override
  bool shouldRepaint(Emblem oldDelegate) => false;
}

class SessionGate extends StatelessWidget {
  const SessionGate({super.key, required this.client, this.sharedTripId});
  final SupabaseClient client;
  final String? sharedTripId;

  @override
  Widget build(BuildContext context) {
    final auth = client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        final user = auth.currentSession?.user;
        if (user == null) return const WelcomeScreen();
        final name = user.userMetadata?['full_name']?.toString().trim() ?? '';
        final community = CommunityStore(client);
        final home = Scaffold(
          appBar: AppBar(
            title: const Text('RoamFlock'),
            actions: [
              TextButton(
                onPressed: () async {
                  try {
                    await auth.signOut(scope: SignOutScope.local);
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Couldn’t log out. Please try again.'),
                        ),
                      );
                    }
                  }
                },
                child: const Text('Log out'),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  name.isEmpty ? 'Welcome!' : 'Hey, ${name.split(' ').first}.',
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: forest,
                  ),
                ),
                const SizedBox(height: 8),
                Text(user.email ?? ''),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    for (final joined in [false, true])
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => CommunityScreen(
                              store: community,
                              joined: joined,
                            ),
                          ),
                        ),
                        icon: Icon(
                          joined
                              ? Icons.group_outlined
                              : Icons.explore_outlined,
                        ),
                        label: Text(joined ? 'Joined trips' : 'Discover trips'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => TravellerProfileScreen(
                            store: TravellerProfileStore(client),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.account_circle_outlined),
                      label: const Text('My profile'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => AttendanceScreen(store: community),
                        ),
                      ),
                      icon: const Icon(Icons.history),
                      label: const Text('My attendance'),
                    ),
                    ReportInboxButton(
                      key: ValueKey(user.id),
                      store: ReportingStore(client),
                    ),
                  ],
                ),
                const SizedBox(height: 48),
                const Text(
                  'Your trips',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: forest,
                  ),
                ),
                const SizedBox(height: 16),
                TripsSection(
                  key: ValueKey(user.id),
                  load: () => client
                      .from('trips')
                      .select()
                      .eq('owner_id', user.id)
                      .order('created_at', ascending: false),
                  tripSectionsBuilder: (trip) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: () => openTripGroup(
                            context,
                            community,
                            trip['id'] as String,
                          ),
                          icon: const Icon(Icons.group_outlined),
                          label: const Text('Trip group'),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TripItinerary(
                        key: ValueKey(trip['id']),
                        firstDay: DateTime.tryParse(trip['start_date'] ?? ''),
                        load: () => client
                            .from('trip_activities')
                            .select('id,name,activity_date')
                            .eq('trip_id', trip['id'])
                            .order('activity_date', ascending: true)
                            .order('created_at', ascending: true)
                            .order('id', ascending: true),
                        remove: (id) async {
                          final activities = client.from('trip_activities');
                          final removed = await activities
                              .delete()
                              .eq('trip_id', trip['id'])
                              .eq('id', id)
                              .select('id')
                              .maybeSingle();
                          if (removed != null) return;
                          // A retry may find that the first request already removed the activity.
                          final remaining = await activities
                              .select('id')
                              .eq('trip_id', trip['id'])
                              .eq('id', id)
                              .maybeSingle();
                          if (remaining != null) {
                            throw StateError('Activity still exists.');
                          }
                        },
                        update: (id, changes) async {
                          await client
                              .from('trip_activities')
                              .update(changes)
                              .eq('id', id)
                              .eq('trip_id', trip['id'])
                              .select('id')
                              .single();
                        },
                        save: (activity) async {
                          await client.from('trip_activities').upsert({
                            ...activity,
                            'trip_id': trip['id'],
                          }, ignoreDuplicates: true);
                        },
                      ),
                      const SizedBox(height: 24),
                      PackingList(
                        key: ValueKey('packing-${trip['id']}'),
                        load: () => client
                            .from('packing_items')
                            .select('id,name,packed')
                            .eq('trip_id', trip['id'])
                            .order('created_at', ascending: true)
                            .order('id', ascending: true),
                        add: (id, name) async {
                          await client.from('packing_items').upsert({
                            'id': id,
                            'name': name,
                            'trip_id': trip['id'],
                          }, ignoreDuplicates: true);
                        },
                        rename: (id, name) async {
                          await client
                              .from('packing_items')
                              .update({'name': name})
                              .eq('trip_id', trip['id'])
                              .eq('id', id)
                              .select('id')
                              .single();
                        },
                        remove: (id) async {
                          final table = client.from('packing_items');
                          final removed = await table
                              .delete()
                              .eq('trip_id', trip['id'])
                              .eq('id', id)
                              .select('id')
                              .maybeSingle();
                          if (removed != null) return;
                          final existing = await table
                              .select('id')
                              .eq('trip_id', trip['id'])
                              .eq('id', id)
                              .maybeSingle();
                          if (existing != null) {
                            throw StateError('Packing item still exists.');
                          }
                        },
                        setPacked: (id, packed) async {
                          await client
                              .from('packing_items')
                              .update({'packed': packed})
                              .eq('id', id)
                              .eq('trip_id', trip['id'])
                              .select('id')
                              .single();
                        },
                      ),
                      const SizedBox(height: 24),
                      TripBudget(
                        key: ValueKey('budget-${trip['id']}'),
                        load: (offset, count) async {
                          final (summary, recent) = await (
                            client
                                .from('trip_budget_summary')
                                .select('budget_paise,spent_paise')
                                .eq('trip_id', trip['id'])
                                .single(),
                            client
                                .from('trip_expenses')
                                .select('id,name,amount_paise')
                                .eq('trip_id', trip['id'])
                                .order('created_at', ascending: false)
                                .order('id', ascending: false)
                                .range(offset, offset + count - 1),
                          ).wait;
                          return (
                            limit: summary['budget_paise'] as int?,
                            spent: summary['spent_paise'] as int,
                            recent: recent,
                          );
                        },
                        setBudget: (amount) async {
                          await client
                              .from('trips')
                              .update({'budget_paise': amount})
                              .eq('id', trip['id'])
                              .eq('owner_id', user.id)
                              .select('id')
                              .single();
                        },
                        removeExpense: (expense) async {
                          final table = client.from('trip_expenses');
                          final removed = await table
                              .delete()
                              .eq('trip_id', trip['id'])
                              .eq('id', expense['id'])
                              .eq('name', expense['name'])
                              .eq('amount_paise', expense['amount_paise'])
                              .select('id')
                              .maybeSingle();
                          if (removed != null) return;
                          // A retry may arrive after the original removal completed.
                          final remaining = await table
                              .select('id')
                              .eq('trip_id', trip['id'])
                              .eq('id', expense['id'])
                              .maybeSingle();
                          if (remaining != null) {
                            throw StateError(
                              'Expense changed or could not be removed.',
                            );
                          }
                        },
                        updateExpense: (id, changes) async {
                          await client
                              .from('trip_expenses')
                              .update(changes)
                              .eq('trip_id', trip['id'])
                              .eq('id', id)
                              .select('id')
                              .single();
                        },
                        addExpense: (id, name, amount) async {
                          await client.from('trip_expenses').upsert({
                            'id': id,
                            'trip_id': trip['id'],
                            'name': name,
                            'amount_paise': amount,
                          }, ignoreDuplicates: true);
                        },
                        onSettleUp: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => ExpenseSplitsScreen(
                              store: ExpenseSplitsStore(client),
                              trip: trip['id'] as String,
                              tripName: trip['name'] as String? ?? 'Trip',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  update: (id, changes) => client
                      .from('trips')
                      .update(changes)
                      .eq('id', id)
                      .eq('owner_id', user.id)
                      .select()
                      .single(),
                  save: (trip) async {
                    await client.from('trips').insert({
                      ...trip,
                      'owner_id': user.id,
                    });
                  },
                ),
              ],
            ),
          ),
        );
        return sharedTripId == null
            ? home
            : SharedTripOpener(
                tripId: sharedTripId,
                store: community,
                child: home,
              );
      },
    );
  }
}

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.register});
  final bool register;
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  late bool register = widget.register;
  bool busy = false;
  bool hidden = true;
  String? error;
  bool confirm = false;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void changeMode() {
    form.currentState?.reset();
    password.clear();
    setState(() {
      register = !register;
      error = null;
      hidden = true;
      confirm = false;
    });
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final auth = Supabase.instance.client.auth;
      final result = register
          ? await auth.signUp(
              email: email.text.trim(),
              password: password.text,
              data: {'full_name': name.text.trim()},
              emailRedirectTo: kIsWeb ? appAuthRedirect(Uri.base) : null,
            )
          : await auth.signInWithPassword(
              email: email.text.trim(),
              password: password.text,
            );
      if (!mounted) return;
      password.clear();
      if (result.session != null) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
        setState(() => confirm = true);
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(
          () => error = switch (e.code) {
            'invalid_credentials' =>
              'Check your email and password and try again.',
            'email_not_confirmed' => 'Confirm your email before logging in.',
            'over_email_send_rate_limit' =>
              'Please wait a few minutes before requesting another email.',
            'weak_password' =>
              'Choose a stronger password with a mix of characters.',
            _ => e.message,
          },
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Couldn’t connect. Check your internet and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      foregroundColor: forest,
    ),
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
                const Text(
                  'ROAMFLOCK ACCOUNT',
                  style: TextStyle(
                    color: forest,
                    fontSize: 11,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  confirm
                      ? 'Check your inbox.'
                      : register
                      ? 'Get the flock together.'
                      : 'Welcome back.',
                  style: const TextStyle(
                    fontSize: 32,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    color: forest,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  confirm
                      ? 'Open the confirmation link sent to ${email.text.trim()}, then return here to log in.'
                      : register
                      ? 'Create an account to start planning with friends.'
                      : 'Sign in to pick up where you left off.',
                ),
                const SizedBox(height: 28),
                if (confirm)
                  FilledButton(
                    onPressed: changeMode,
                    child: const Text('Go to login'),
                  )
                else ...[
                  if (register) ...[
                    TextFormField(
                      controller: name,
                      enabled: !busy,
                      autofillHints: const [AutofillHints.name],
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Full name',
                        border: OutlineInputBorder(),
                      ),
                      validator: (s) =>
                          (s ?? '').trim().isEmpty ? 'Enter your name.' : null,
                    ),
                    const SizedBox(height: 18),
                  ],
                  TextFormField(
                    controller: email,
                    enabled: !busy,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Email address',
                      border: OutlineInputBorder(),
                    ),
                    validator: (s) =>
                        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                            .hasMatch((s ?? '').trim())
                        ? null
                        : 'Enter a valid email address.',
                  ),
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: password,
                    enabled: !busy,
                    obscureText: hidden,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: [
                      register
                          ? AutofillHints.newPassword
                          : AutofillHints.password,
                    ],
                    onFieldSubmitted: (_) => submit(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: hidden ? 'Show password' : 'Hide password',
                        icon: Icon(
                          hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(() => hidden = !hidden),
                      ),
                    ),
                    validator: (s) => (s ?? '').isEmpty
                        ? 'Enter your password.'
                        : register && s!.length < 8
                        ? 'Use at least 8 characters.'
                        : null,
                  ),
                  if (!register)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: busy
                            ? null
                            : () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => PasswordResetRequestScreen(
                                    store: PasswordRecoveryStore(
                                      Supabase.instance.client,
                                    ),
                                    email: email.text.trim(),
                                  ),
                                ),
                              ),
                        child: const Text('Forgot password?'),
                      ),
                    ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        error!,
                        style: const TextStyle(color: Color(0xFFA33A30)),
                      ),
                    ),
                  const SizedBox(height: 24),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: forest,
                      minimumSize: const Size(0, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: busy ? null : submit,
                    child: Text(
                      busy
                          ? 'Please wait…'
                          : register
                          ? 'Create account'
                          : 'Log in',
                    ),
                  ),
                  TextButton(
                    onPressed: busy ? null : changeMode,
                    child: Text(
                      register
                          ? 'Already have an account? Log in'
                          : 'New here? Create an account',
                    ),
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
