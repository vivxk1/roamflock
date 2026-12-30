import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart' show Clipboard, ClipboardData, SystemNavigator;
import 'photo_archive.dart';
import 'traveller_profile.dart';
import 'reporting.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

part 'itinerary.dart';
part 'packing_list.dart';
part 'budget.dart';
part 'community.dart';
part 'trip_chat.dart';
part 'attendance.dart';
part 'member_controls.dart';
part 'group_polls.dart';
part 'expense_splits.dart';

typedef TripData = Map<String, dynamic>;

const _travelStyles = {
  'relaxed': 'Relaxed',
  'adventure': 'Adventure',
  'sightseeing': 'Sightseeing',
  'mixed': 'A mix',
};

List<String> _tripPreferences(TripData trip) => [
  if (trip['starting_city'] case final String city) 'Starting from $city',
  if (_travelStyles[trip['travel_style']] case final String style)
    'Travel style · $style',
  if (trip['expected_min_paise'] case final int minimum)
    'Expected cost · ₹${_amount(minimum)}–₹${_amount(trip['expected_max_paise'] as int)} per guest',
];
typedef UpdateTrip = Future<TripData> Function(String id, TripData changes);

String _message(Object? error, String fallback) {
  if (error is PostgrestException &&
      (error.code == 'PGRST205' || error.code == '42P01')) {
    return 'Trip storage hasn’t been set up yet.';
  }
  return fallback;
}

class TripsSection extends StatefulWidget {
  const TripsSection({
    super.key,
    required this.load,
    required this.save,
    required this.update,
    required this.tripSectionsBuilder,
  });
  final Widget Function(TripData trip) tripSectionsBuilder;
  final UpdateTrip update;
  final Future<List<TripData>> Function() load;
  final Future<void> Function(TripData) save;

  @override
  State<TripsSection> createState() => _TripsSectionState();
}

class _TripsSectionState extends State<TripsSection> {
  late Future<List<TripData>> trips = widget.load();

  void refresh() {
    if (!mounted) return;
    final loading = widget.load();
    setState(() {
      trips = loading;
    });
  }

  Future<void> create() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => _TripForm(save: widget.save)),
    );
    if (!mounted || created != true) return;
    refresh();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Trip saved.')));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FilledButton.icon(
        onPressed: create,
        icon: const Icon(Icons.add),
        label: const Text('Create a trip'),
      ),
      const SizedBox(height: 16),
      FutureBuilder<List<TripData>>(
        future: trips,
        builder: (context, result) {
          if (result.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          if (result.hasError) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _message(
                    result.error,
                    'Couldn’t load your trips. Check your connection and try again.',
                  ),
                ),
                TextButton(onPressed: refresh, child: const Text('Try again')),
              ],
            );
          }
          if (result.requireData.isEmpty) {
            return const Card(
              child: ListTile(title: Text('No trips on the map yet.')),
            );
          }
          return Column(
            children: [
              for (final trip in result.requireData)
                Card(
                  child: ListTile(
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => _TripDetails(
                          trip: trip,
                          update: widget.update,
                          onSaved: refresh,
                          tripSectionsBuilder: widget.tripSectionsBuilder,
                        ),
                      ),
                    ),
                    leading: const Icon(Icons.place_outlined),
                    title: Text(trip['name'] as String),
                    subtitle: Text(
                      [
                        trip['destination'] as String,
                        ?_savedDates(context, trip),
                      ].join('\n'),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

String _newId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

String _dates(BuildContext context, DateTime first, DateTime last) {
  final format = MaterialLocalizations.of(context).formatCompactDate;
  return first == last ? format(first) : '${format(first)} – ${format(last)}';
}

DateTimeRange? _tripDateRange(TripData trip) {
  final start = DateTime.tryParse(trip['start_date'] ?? '');
  final end = DateTime.tryParse(trip['end_date'] ?? '');
  if (start == null || end == null) return null;
  return DateTimeRange(start: start, end: end);
}

String? _savedDates(BuildContext context, TripData trip) {
  final dates = _tripDateRange(trip);
  return dates == null ? null : _dates(context, dates.start, dates.end);
}

class _TripDetails extends StatefulWidget {
  const _TripDetails({
    required this.trip,
    required this.update,
    required this.tripSectionsBuilder,
    required this.onSaved,
  });
  final TripData trip;
  final Widget Function(TripData trip) tripSectionsBuilder;
  final UpdateTrip update;
  final VoidCallback onSaved;

  @override
  State<_TripDetails> createState() => _TripDetailsState();
}

class _TripDetailsState extends State<_TripDetails> {
  late TripData trip = widget.trip;

  Future<void> edit() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _TripForm(
          initial: trip,
          save: (values) async {
            final changes = Map.of(values)
              ..removeWhere((key, value) => trip[key] == value);
            if (changes.isEmpty) return;
            final saved = await widget.update(trip['id'] as String, changes);
            if (!mounted) return;
            setState(() => trip = saved);
            widget.onSaved();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Trip details'),
      actions: [
        TextButton(onPressed: edit, child: const Text('Edit trip')),
        TextButton(
          onPressed: () => showTripShareLink(
            context,
            trip['id'] as String,
            name: trip['name'] as String?,
          ),
          child: const Text('Share link'),
        ),
      ],
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                trip['name'] as String,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.place_outlined),
                      title: const Text('Destination'),
                      subtitle: Text(trip['destination'] as String),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.date_range_outlined),
                      title: const Text('Travel dates'),
                      subtitle: Text(
                        _savedDates(context, trip) ?? 'Dates to be decided',
                      ),
                    ),
                  ],
                ),
              ),
              if (trip['guest_limit'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Guest limit · ${trip['guest_limit']} guests, plus you as host',
                  ),
                ),
              const SizedBox(height: 24),
              for (final detail in _tripPreferences(trip))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(detail),
                ),
              widget.tripSectionsBuilder(trip),
            ],
          ),
        ),
      ),
    ),
  );
}

class _TripForm extends StatefulWidget {
  const _TripForm({required this.save, this.initial});
  final TripData? initial;
  final Future<void> Function(TripData) save;
  @override
  State<_TripForm> createState() => _TripFormState();
}

class _TripFormState extends State<_TripForm> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.initial?['name']);
  late final destination = TextEditingController(
    text: widget.initial?['destination'],
  );
  // PostgreSQL accepts a UUID as 32 hex digits. Reuse it if the connection drops.
  late final String tripId = _newId();
  late DateTimeRange? dates = widget.initial == null
      ? null
      : _tripDateRange(widget.initial!);
  late final guestLimit = TextEditingController(
    text: widget.initial?['guest_limit']?.toString() ?? '',
  );
  late final startingCity = TextEditingController(
    text: widget.initial?['starting_city'] ?? '',
  );
  late final expectedMin = TextEditingController(
    text: widget.initial?['expected_min_paise'] == null
        ? ''
        : _amount(widget.initial!['expected_min_paise']),
  );
  late final expectedMax = TextEditingController(
    text: widget.initial?['expected_max_paise'] == null
        ? ''
        : _amount(widget.initial!['expected_max_paise']),
  );
  late String travelStyle = widget.initial?['travel_style'] ?? '';
  late bool listed = widget.initial?['is_public'] == true;
  bool saving = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    destination.dispose();
    guestLimit.dispose();
    startingCity.dispose();
    expectedMin.dispose();
    expectedMax.dispose();
    super.dispose();
  }

  String? costError(String? value) {
    if (expectedMin.text.trim().isEmpty && expectedMax.text.trim().isEmpty) {
      return null;
    }
    if ((value ?? '').trim().isEmpty) return 'Enter both minimum and maximum.';
    if (_parsePaise(value!) == null) {
      return 'Enter a rupee amount with up to 2 decimal places.';
    }
    return null;
  }

  Widget preferencesEditor() => ExpansionTile(
    title: const Text('Trip preferences (optional)'),
    initiallyExpanded:
        widget.initial?['starting_city'] != null ||
        widget.initial?['travel_style'] != null ||
        widget.initial?['expected_min_paise'] != null,
    maintainState: true,
    children: [
      const Text(
        'These details are shared in Discover when you list the trip.',
      ),
      const SizedBox(height: 12),
      TextFormField(
        key: const ValueKey('starting-city'),
        controller: startingCity,
        enabled: !saving,
        maxLength: 100,
        decoration: const InputDecoration(
          labelText: 'Starting city',
          hintText: 'Varanasi',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        initialValue: travelStyle,
        decoration: const InputDecoration(
          labelText: 'Travel style',
          border: OutlineInputBorder(),
        ),
        items: [
          const DropdownMenuItem(value: '', child: Text('Not set')),
          for (final entry in _travelStyles.entries)
            DropdownMenuItem(value: entry.key, child: Text(entry.value)),
        ],
        onChanged: saving
            ? null
            : (value) => setState(() => travelStyle = value ?? ''),
      ),
      const SizedBox(height: 16),
      const Text('Expected total cost per guest (INR)'),
      const Text('An estimate to help guests plan their spending.'),
      const SizedBox(height: 12),
      TextFormField(
        key: const ValueKey('expected-min'),
        controller: expectedMin,
        enabled: !saving,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: costError,
        decoration: const InputDecoration(
          labelText: 'Minimum (₹)',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      TextFormField(
        key: const ValueKey('expected-max'),
        controller: expectedMax,
        enabled: !saving,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (value) {
          final error = costError(value);
          if (error != null) return error;
          final low = _parsePaise(expectedMin.text),
              high = _parsePaise(expectedMax.text);
          return low != null && high != null && high < low
              ? 'Maximum must be at least the minimum.'
              : null;
        },
        decoration: const InputDecoration(
          labelText: 'Maximum (₹)',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
    ],
  );

  Future<void> pickDates() async {
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: dates,
      firstDate: DateTime(1900),
      lastDate: DateTime(2150, 12, 31),
    );
    if (picked != null && mounted) setState(() => dates = picked);
  }

  Future<void> submit() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.save({
        if (widget.initial == null) 'id': tripId,
        if (listed || widget.initial?['is_public'] == true) 'is_public': listed,
        if (startingCity.text.trim().isNotEmpty ||
            widget.initial?['starting_city'] != null)
          'starting_city': startingCity.text.trim().isEmpty
              ? null
              : startingCity.text.trim(),
        if (travelStyle.isNotEmpty || widget.initial?['travel_style'] != null)
          'travel_style': travelStyle.isEmpty ? null : travelStyle,
        if (expectedMin.text.trim().isNotEmpty ||
            expectedMax.text.trim().isNotEmpty ||
            widget.initial?['expected_min_paise'] != null) ...{
          'expected_min_paise': _parsePaise(expectedMin.text),
          'expected_max_paise': _parsePaise(expectedMax.text),
        },
        'name': name.text.trim(),
        'destination': destination.text.trim(),
        if (guestLimit.text.trim().isNotEmpty ||
            widget.initial?['guest_limit'] != null)
          'guest_limit': int.tryParse(guestLimit.text.trim()),
        'start_date': dates?.start.toIso8601String().split('T').first,
        'end_date': dates?.end.toIso8601String().split('T').first,
      });
    } catch (e) {
      if (!mounted) return;
      // A retry can find the same trip if the first insert succeeded.
      if (widget.initial != null ||
          e is! PostgrestException ||
          e.code != '23505') {
        setState(() {
          saving = false;
          if (widget.initial != null &&
              e is PostgrestException &&
              e.code == '42501') {
            error = 'Editing is not enabled for this account. Check the trip editing permissions in Supabase.';
          } else if (e is PostgrestException && e.code == 'P0001') {
            error = e.message;
          } else {
            error = _message(e, 'Couldn’t save this trip. Please try again.');
          }
        });
        return;
      }
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.initial == null ? 'Create a trip' : 'Edit trip'),
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Form(
            key: form,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                TextFormField(
                  controller: name,
                  enabled: !saving,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Trip name',
                    hintText: 'Weekend in Goa',
                    border: OutlineInputBorder(),
                  ),
                  validator: (s) => (s ?? '').trim().isEmpty
                      ? 'Give your trip a name.'
                      : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const ValueKey('guest-limit'),
                  controller: guestLimit,
                  enabled: !saving,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Guest limit (optional)',
                    helperText: 'Excludes you as host. Leave blank for unlimited guests.',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final text = (value ?? '').trim();
                    if (text.isEmpty) return null;
                    final count = int.tryParse(text);
                    return count == null || count < 1 || count > 2147483647
                        ? 'Enter a positive whole number.'
                        : null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: destination,
                  enabled: !saving,
                  maxLength: 160,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Destination',
                    hintText: 'Goa, India',
                    border: OutlineInputBorder(),
                  ),
                  validator: (s) =>
                      (s ?? '').trim().isEmpty ? 'Enter a destination.' : null,
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: saving ? null : pickDates,
                  icon: const Icon(Icons.date_range_outlined),
                  label: Text(
                    dates == null
                        ? 'Add dates (optional)'
                        : _dates(context, dates!.start, dates!.end),
                  ),
                ),
                if (dates != null)
                  TextButton(
                    onPressed: saving
                        ? null
                        : () => setState(() => dates = null),
                    child: const Text('Clear dates'),
                  ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('List in Discover'),
                  subtitle: Text(
                    listed
                        ? 'Anyone signed in can preview the dates and activities, then join. Group photos and the member list are shared within the group.'
                        : widget.initial == null
                        ? 'Only you can see this trip until you share it.'
                        : 'Closed to new members. Anyone who already joined keeps group access.',
                  ),
                  value: listed,
                  onChanged: saving
                      ? null
                      : (value) => setState(() => listed = value),
                ),
                preferencesEditor(),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: saving ? null : submit,
                  child: Text(
                    saving
                        ? 'Saving…'
                        : widget.initial == null
                        ? 'Save trip'
                        : 'Save changes',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
