part of 'trips.dart';

bool _tripIsFull(TripData trip) =>
    trip['guest_limit'] != null &&
    (trip['guest_count'] as int? ?? 0) >= (trip['guest_limit'] as int);

DateTime _calendarDay(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

DateTime? _tripDay(String? value) {
  final parsed = DateTime.tryParse(value ?? '');
  return parsed == null ? null : _calendarDay(parsed);
}

bool _tripMatchesFilters(
  TripData trip, {
  required String city,
  required String? style,
  required bool availableOnly,
  required int? maxPaise,
  required DateTime? from,
  required DateTime? to,
}) {
  if (city.isNotEmpty &&
      !(trip['starting_city'] as String? ?? '').toLowerCase().contains(city)) {
    return false;
  }
  if (style != null && trip['travel_style'] != style) return false;
  if (availableOnly && _tripIsFull(trip)) return false;
  if (maxPaise != null && (trip['expected_max_paise'] as num?) == null) {
    return false;
  }
  if (maxPaise != null && (trip['expected_max_paise'] as num) > maxPaise) {
    return false;
  }
  final start = _tripDay(trip['start_date'] as String?);
  final end = _tripDay(trip['end_date'] as String?);
  if (from != null && (start == null || start.isBefore(_calendarDay(from)))) {
    return false;
  }
  if (to != null && (end == null || end.isAfter(_calendarDay(to)))) {
    return false;
  }
  return true;
}

String _guestPlaces(TripData trip) {
  final limit = trip['guest_limit'] as int?;
  if (limit == null) return 'No guest limit';
  final joined = trip['guest_count'] as int? ?? 0;
  final remaining = max(0, limit - joined);
  return remaining == 0
      ? 'Full · $joined / $limit guests'
      : '$remaining ${remaining == 1 ? 'place' : 'places'} left · $joined / $limit guests';
}

/// Builds the shareable link for one trip. Opening it previews the trip.
String tripShareLink(String tripId, {Uri? base}) {
  final origin = base ?? Uri.base;
  final query = <String, String>{'trip': tripId};
  final shareCode = origin.queryParameters['sharecode'];
  if (shareCode != null && shareCode.isNotEmpty) {
    query['sharecode'] = shareCode;
  }
  return origin.replace(path: '/', queryParameters: query).toString();
}

/// Reads the trip id carried by a shared link, when there is one.
String? sharedTripIdFrom(Uri uri) {
  final id = uri.queryParameters['trip']?.trim();
  return id == null || id.isEmpty ? null : id;
}

class TripPreviewOutcome {
  const TripPreviewOutcome({required this.trip, required this.joinRequested});
  final TripData? trip;
  final bool joinRequested;
}

/// Shows the read-only preview of a trip and reports whether the traveller
/// asked to join it.
Future<TripPreviewOutcome> showTripPreview(
  BuildContext context,
  CommunityData store,
  String tripId,
) async {
  var preview = store.preview(tripId);
  TripData? loaded;
  final join = await showDialog<bool>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, update) => FutureBuilder<TripData?>(
        future: preview,
        builder: (context, result) {
          final ready = result.connectionState == ConnectionState.done;
          final details = ready ? result.data : null;
          if (ready) loaded = details;
          return AlertDialog(
            title: Text(details?['name'] ?? 'Trip preview'),
            scrollable: true,
            content: !ready
                ? const LinearProgressIndicator()
                : result.hasError
                ? TextButton(
                    onPressed: () {
                      final next = store.preview(tripId);
                      update(() {
                        preview = next;
                      });
                    },
                    child: const Text('Couldn’t load the preview. Retry'),
                  )
                : details == null
                ? const Text('This trip is no longer listed in Discover.')
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(details['destination']),
                      Text(
                        _savedDates(context, details) ??
                            'Dates to be decided',
                      ),
                      Text('Hosted by ${details['host_name']}'),
                      Text(_guestPlaces(details)),
                      for (final detail in _tripPreferences(details))
                        Text(detail),
                      const SizedBox(height: 16),
                      Text(
                        'Itinerary',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if ((details['activities'] as List).isEmpty)
                        const Text('No activities planned yet.'),
                      for (final activity in details['activities'])
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(activity['name']),
                          subtitle: Text(
                            MaterialLocalizations.of(context).formatFullDate(
                              DateTime.parse(activity['activity_date']),
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      const Text(
                        'Join to meet the group and see its photos. You can commit to going separately from the group screen.',
                      ),
                    ],
                  ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Close'),
              ),
              if (details != null)
                FilledButton(
                  onPressed: _tripIsFull(details)
                      ? null
                      : () => Navigator.pop(dialog, true),
                  child: Text(
                    _tripIsFull(details) ? 'Trip full' : 'Join group',
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
  return TripPreviewOutcome(trip: loaded, joinRequested: join == true);
}

/// Shows the shareable link for one trip so it can be copied or sent on.
Future<void> showTripShareLink(
  BuildContext context,
  String tripId, {
  String? name,
}) {
  final link = tripShareLink(tripId);
  return showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Share this trip'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (name != null) ...[
            Text(name),
            const SizedBox(height: 8),
          ],
          SelectableText(link),
          const SizedBox(height: 12),
          const Text(
            'Anyone with this link opens the trip preview and can join from there.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.pop(dialog);
            unawaited(_copyLink(context, link));
          },
          child: const Text('Copy link'),
        ),
      ],
    ),
  );
}

Future<void> _copyLink(BuildContext context, String link) async {
  var copied = false;
  try {
    await Clipboard.setData(ClipboardData(text: link));
    copied = true;
  } catch (_) {
    // Copying is a convenience; the link stays visible either way.
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        copied ? 'Link copied.' : 'Copy the link from the message.',
      ),
    ),
  );
}

/// Opens the trip carried by a shared link once the app is ready, then cleans
/// the link out of the address bar.
class SharedTripOpener extends StatefulWidget {
  const SharedTripOpener({
    super.key,
    required this.tripId,
    required this.store,
    required this.child,
  });
  final String? tripId;
  final CommunityData store;
  final Widget child;

  @override
  State<SharedTripOpener> createState() => _SharedTripOpenerState();
}

class _SharedTripOpenerState extends State<SharedTripOpener> {
  bool opened = false;

  @override
  void initState() {
    super.initState();
    if (widget.tripId != null) _open();
  }

  Future<void> _open() async {
    if (opened || widget.tripId == null) return;
    opened = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final outcome = await showTripPreview(
        context,
        widget.store,
        widget.tripId!,
      );
      if (!mounted) return;
      if (outcome.joinRequested && outcome.trip != null) {
        await _join();
      }
      await _clearLink();
    });
  }

  Future<void> _join() async {
    try {
      await widget.store.membership(widget.tripId!, true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You joined the trip.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is PostgrestException && error.code == 'P0001'
                ? error.message
                : 'Couldn’t join the trip. Try again.',
          ),
        ),
      );
    }
  }

  Future<void> _clearLink() async {
    try {
      final base = Uri.base;
      if (base.scheme != 'http' && base.scheme != 'https') return;
      final query = Map<String, String>.of(base.queryParameters)..remove('trip');
      await SystemNavigator.routeInformationUpdated(
        uri: base.replace(queryParameters: query),
        replace: true,
      );
    } catch (_) {
      // Leaving the link in the address bar is harmless.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

abstract interface class CommunityData {
  Future<List<TripData>> feed(bool joined, String search, int offset);
  Future<void> membership(String tripId, bool join);
  Future<TripData?> group(String tripId);
  Future<TripData?> preview(String tripId);
}

class CommunityStore extends AttendanceStore implements CommunityData {
  const CommunityStore(super.client);

  @override
  Future<List<TripData>> feed(bool joined, String search, int offset) async {
    final data = await client.rpc<List<dynamic>>(
      'community_trip_feed',
      params: {'p_joined': joined, 'p_search': search, 'p_offset': offset},
    );
    return data.cast<TripData>();
  }

  @override
  Future<void> membership(String tripId, bool join) async {
    await client.rpc(
      'set_trip_membership',
      params: {'p_trip': tripId, 'p_join': join},
    );
  }

  @override
  Future<TripData?> preview(String tripId) => client.rpc<TripData?>(
    'community_trip_preview',
    params: {'p_trip': tripId},
  );

  @override
  Future<TripData?> group(String tripId) =>
      client.rpc<TripData?>('community_trip_group', params: {'p_trip': tripId});
}

Future<void> openTripGroup(
  BuildContext context,
  CommunityData store,
  String tripId,
) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => _GroupScreen(
      load: () => store.group(tripId),
      tripId: tripId,
      chat: store is CommunityStore ? TripChatStore(store.client) : null,
      photos: store is CommunityStore ? TripPhotoStore(store.client) : null,
      polls: store is CommunityStore ? GroupPollsStore(store.client) : null,
      attendance: store is AttendanceData ? store as AttendanceData : null,
    ),
  ),
);

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key, required this.store, required this.joined});
  final CommunityData store;
  final bool joined;
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  static const pageSize = 20;
  late bool joined = widget.joined;
  final search = TextEditingController();
  String query = '';
  final city = TextEditingController();
  final budget = TextEditingController();
  String? style;
  bool availableOnly = false;
  DateTime? dateFrom;
  DateTime? dateTo;
  int offset = 0;
  bool busy = false;
  late Future<List<TripData>> trips = widget.store.feed(joined, query, offset);

  @override
  void dispose() {
    search.dispose();
    city.dispose();
    budget.dispose();
    super.dispose();
  }

  void reload() {
    final next = loadTrips();
    setState(() {
      trips = next;
    });
  }

  String appliedCity = '';
  int? appliedBudget;
  String? appliedStyle;
  bool appliedAvailable = false;
  DateTime? appliedFrom;
  DateTime? appliedTo;
  bool get hasFilters =>
      appliedCity.isNotEmpty ||
      appliedStyle != null ||
      appliedAvailable ||
      appliedBudget != null ||
      appliedFrom != null ||
      appliedTo != null;

  void applyFilters() {
    final value = budget.text.trim();
    final maxPaise = value.isEmpty ? null : _parsePaise(value);
    if (value.isNotEmpty && maxPaise == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a rupee amount with up to 2 decimal places.'),
        ),
      );
      return;
    }
    appliedCity = city.text.trim().toLowerCase();
    appliedBudget = maxPaise;
    appliedStyle = style;
    appliedAvailable = availableOnly;
    appliedFrom = dateFrom;
    appliedTo = dateTo;
    offset = 0;
    reload();
  }

  Future<List<TripData>> loadTrips() async {
    if (!hasFilters) return widget.store.feed(joined, query, offset);
    final matches = <TripData>[];
    var sourceOffset = 0;
    final target = offset;
    while (true) {
      final rows = await widget.store.feed(joined, query, sourceOffset);
      for (final trip in rows.take(pageSize)) {
        if (!_tripMatchesFilters(
          trip,
          city: appliedCity,
          style: appliedStyle,
          availableOnly: appliedAvailable,
          maxPaise: appliedBudget,
          from: appliedFrom,
          to: appliedTo,
        )) {
          continue;
        }
        matches.add(trip);
        if (matches.length >= target + pageSize + 1) break;
      }
      if (matches.length >= target + pageSize + 1 || rows.length <= pageSize) {
        break;
      }
      sourceOffset += pageSize;
    }
    return matches.skip(target).take(pageSize + 1).toList();
  }

  void clearFilters() {
    city.clear();
    budget.clear();
    style = null;
    availableOnly = false;
    dateFrom = null;
    dateTo = null;
    applyFilters();
  }

  Future<void> pickDate(bool from) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: (from ? dateFrom : dateTo) ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (!mounted || selected == null) return;
    if (from) {
      dateFrom = selected;
      if (dateTo != null && dateTo!.isBefore(selected)) dateTo = null;
    } else {
      dateTo = selected;
      if (dateFrom != null && dateFrom!.isAfter(selected)) dateFrom = null;
    }
    applyFilters();
  }

  void submitSearch() {
    query = search.text.trim();
    offset = 0;
    reload();
  }

  Future<void> previewTrip(TripData trip) async {
    final outcome = await showTripPreview(
      context,
      widget.store,
      trip['id'] as String,
    );
    if (!mounted) return;
    if (outcome.joinRequested) {
      await changeMembership(trip);
    }
  }

  Future<void> changeMembership(TripData trip) async {
    if (busy) return;
    final joining = trip['joined'] != true;
    setState(() => busy = true);
    try {
      await widget.store.membership(trip['id'], joining);
      if (!mounted) return;
      if (joined && !joining) offset = 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            joining
                ? 'You joined ${trip['name']}.'
                : 'You left ${trip['name']}.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is PostgrestException && error.code == 'P0001'
                ? error.message
                : 'Couldn’t update your membership. Check the refreshed list and try again.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        busy = false;
        reload();
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(joined ? 'Joined trips' : 'Discover trips')),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Discover')),
                  ButtonSegment(value: true, label: Text('Joined')),
                ],
                selected: {joined},
                onSelectionChanged: busy
                    ? null
                    : (selection) {
                        joined = selection.single;
                        offset = 0;
                        query = '';
                        search.clear();
                        clearFilters();
                      },
              ),
              const SizedBox(height: 16),
              TextField(
                controller: search,
                enabled: !busy,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => submitSearch(),
                decoration: InputDecoration(
                  labelText: 'Trip name or destination',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: 'Search trips',
                    icon: const Icon(Icons.search),
                    onPressed: busy ? null : submitSearch,
                  ),
                ),
              ),
              if (!joined)
                ExpansionTile(
                  title: const Text('Filter trips'),
                  children: [
                    TextField(
                      controller: city,
                      decoration: const InputDecoration(
                        labelText: 'Starting city',
                      ),
                    ),
                    DropdownButtonFormField<String>(
                      key: ValueKey(style),
                      initialValue: style ?? '',
                      decoration: const InputDecoration(
                        labelText: 'Travel style',
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: '',
                          child: Text('Any style'),
                        ),
                        for (final entry in _travelStyles.entries)
                          DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => style = value == '' ? null : value),
                    ),
                    SwitchListTile(
                      title: const Text('Available places only'),
                      value: availableOnly,
                      onChanged: (value) =>
                          setState(() => availableOnly = value),
                    ),
                    TextField(
                      controller: budget,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Maximum budget per guest (₹)',
                      ),
                    ),
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: () => pickDate(true),
                          child: Text(
                            dateFrom == null
                                ? 'Start on or after'
                                : 'From ${MaterialLocalizations.of(context).formatCompactDate(dateFrom!)}',
                          ),
                        ),
                        TextButton(
                          onPressed: () => pickDate(false),
                          child: Text(
                            dateTo == null
                                ? 'End on or before'
                                : 'Until ${MaterialLocalizations.of(context).formatCompactDate(dateTo!)}',
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      children: [
                        FilledButton(
                          onPressed: applyFilters,
                          child: const Text('Apply filters'),
                        ),
                        TextButton(
                          onPressed: clearFilters,
                          child: const Text('Clear filters'),
                        ),
                      ],
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              if (!joined)
                const Text(
                  'Group members can see your first name and confirmed attendance totals.',
                ),
              const SizedBox(height: 12),
              FutureBuilder<List<TripData>>(
                future: trips,
                builder: (context, result) {
                  if (result.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (result.hasError) {
                    return Column(
                      children: [
                        const Text(
                          'Couldn’t load community trips. Check the Supabase community setup and try again.',
                        ),
                        TextButton(
                          onPressed: reload,
                          child: const Text('Try again'),
                        ),
                      ],
                    );
                  }
                  final rows = result.requireData;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (rows.isEmpty)
                        Text(
                          hasFilters
                              ? 'No trips match your filters. Try clearing them.'
                              : query.isNotEmpty
                              ? 'No trips match your search.'
                              : joined
                              ? 'You haven’t joined any trips yet.'
                              : 'No public trips yet. List a trip in Discover to share it.',
                        ),
                      for (final trip in rows.take(pageSize))
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  trip['name'],
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 4),
                                Text(trip['destination']),
                                Text(
                                  _savedDates(context, trip) ??
                                      'Dates to be decided',
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Hosted by ${trip['is_host'] == true ? 'you' : trip['host_name']} · ${trip['people']} ${trip['people'] == 1 ? 'traveller' : 'travellers'}',
                                ),
                                Text(_guestPlaces(trip)),
                                for (final detail in _tripPreferences(trip))
                                  Text(detail),
                                if (trip['is_public'] != true)
                                  const Text('Closed to new members'),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    if (!joined &&
                                        trip['joined'] != true &&
                                        trip['is_host'] != true)
                                      OutlinedButton(
                                        onPressed: busy
                                            ? null
                                            : () => previewTrip(trip),
                                        child: const Text('Preview trip'),
                                      ),
                                    if (trip['is_host'] == true ||
                                        trip['joined'] == true)
                                      OutlinedButton(
                                        onPressed: busy
                                            ? null
                                            : () => openTripGroup(
                                                context,
                                                widget.store,
                                                trip['id'],
                                              ),
                                        child: const Text('View group'),
                                      ),
                                    if (trip['is_host'] != true)
                                      TextButton(
                                        onPressed:
                                            busy ||
                                                (trip['joined'] != true &&
                                                    _tripIsFull(trip))
                                            ? null
                                            : () => changeMembership(trip),
                                        child: Text(
                                          trip['joined'] == true
                                              ? 'Leave trip'
                                              : _tripIsFull(trip)
                                              ? 'Trip full'
                                              : 'Join trip',
                                        ),
                                      ),
                                    TextButton(
                                      onPressed: busy
                                          ? null
                                          : () => showTripShareLink(
                                              context,
                                              trip['id'] as String,
                                              name: trip['name'] as String?,
                                            ),
                                      child: const Text('Share link'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (offset > 0)
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () {
                                      offset -= pageSize;
                                      reload();
                                    },
                              child: const Text('Previous'),
                            ),
                          if (rows.length > pageSize)
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () {
                                      offset += pageSize;
                                      reload();
                                    },
                              child: const Text('Next'),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _GroupScreen extends StatefulWidget {
  const _GroupScreen({
    required this.load,
    required this.tripId,
    required this.attendance,
    required this.photos,
    required this.chat,
    required this.polls,
  });
  final String tripId;
  final AttendanceData? attendance;
  final TripPhotoStore? photos;
  final TripChatData? chat;
  final GroupPollsData? polls;
  final Future<TripData?> Function() load;
  @override
  State<_GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<_GroupScreen> {
  late Future<TripData?> data = widget.load();
  void reload() {
    final next = widget.load();
    setState(() {
      data = next;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Trip group'),
      actions: [
        IconButton(
          tooltip: 'Refresh group',
          icon: const Icon(Icons.refresh),
          onPressed: reload,
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: FutureBuilder<TripData?>(
            future: data,
            builder: (context, result) {
              if (result.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (result.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: reload,
                    child: const Text('Couldn’t load group. Try again'),
                  ),
                );
              }
              final trip = result.data;
              if (trip == null) {
                return const Center(child: Text('This group is unavailable.'));
              }
              final activities = (trip['activities'] as List).cast<TripData>();
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(
                    trip['name'],
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  Text(trip['destination']),
                  Text(_savedDates(context, trip) ?? 'Dates to be decided'),
                  Text(_guestPlaces(trip)),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => showTripShareLink(
                        context,
                        widget.tripId,
                        name: trip['name'] as String?,
                      ),
                      icon: const Icon(Icons.link),
                      label: const Text('Share link'),
                    ),
                  ),
                  for (final detail in _tripPreferences(trip)) Text(detail),
                  if (widget.chat case final chat?)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => TripChatScreen(
                              store: chat,
                              trip: widget.tripId,
                              name: trip['name'],
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.chat_bubble_outline),
                        label: const Text('Chat'),
                      ),
                    ),
                  if (widget.photos case final photos?)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Photo archive'),
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => PhotoArchiveScreen(
                              tripName: trip['name'],
                              tripId: widget.tripId,
                              store: photos,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (widget.polls case final polls?)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.poll_outlined),
                        label: const Text('Group polls'),
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => GroupPollsScreen(
                              store: polls,
                              trip: widget.tripId,
                              tripName: trip['name'],
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  Text(
                    'Travellers',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (widget.attendance case final store?)
                    GroupAttendance(
                      store: store,
                      tripId: widget.tripId,
                      originalPeople: (trip['people'] as List).cast<TripData>(),
                      onMembershipChanged: reload,
                    )
                  else
                    for (final person
                        in (trip['people'] as List).cast<TripData>())
                      ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: Text(person['name']),
                        trailing: person['host'] == true
                            ? const Text('Host')
                            : null,
                      ),
                  const SizedBox(height: 20),
                  Text(
                    'Itinerary',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (activities.isEmpty)
                    const Text('No activities planned yet.'),
                  for (final activity in activities)
                    ListTile(
                      title: Text(activity['name']),
                      subtitle: Text(
                        MaterialLocalizations.of(context).formatFullDate(
                          DateTime.parse(activity['activity_date']),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
