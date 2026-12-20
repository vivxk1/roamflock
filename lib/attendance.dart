part of 'trips.dart';

abstract interface class AttendanceData {
  Future<TripData?> roster(String trip);
  Future<void> commit(String trip, bool attending);
  Future<List<TripData>> history();
  Future<void> report(String id, String outcome);
}

class AttendanceStore implements AttendanceData {
  const AttendanceStore(this.client);
  final SupabaseClient client;

  @override
  Future<TripData?> roster(String trip) =>
      client.rpc<TripData?>('group_trip_attendance', params: {'p_trip': trip});

  @override
  Future<void> commit(String trip, bool attending) async {
    await client.rpc(
      'set_trip_commitment',
      params: {'p_trip': trip, 'p_commit': attending},
    );
  }

  @override
  Future<List<TripData>> history() async {
    final rows = await client.rpc<List<dynamic>>('my_trip_attendance');
    return rows.cast<TripData>();
  }

  @override
  Future<void> report(String id, String outcome) async {
    await client.rpc(
      'report_trip_attendance',
      params: {'p_id': id, 'p_report': outcome},
    );
  }
}

String _attendanceRating(int attended, int missed) {
  final count = attended + missed;
  if (count == 0) return 'No confirmed attendance yet';
  return '${(attended * 100 / count).round()}% attendance · $attended attended · $missed missed';
}

class GroupAttendance extends StatefulWidget {
  const GroupAttendance({
    super.key,
    required this.store,
    required this.tripId,
    required this.originalPeople,
    this.memberControls,
    this.onMembershipChanged,
  });
  final AttendanceData store;
  final MemberControlsData? memberControls;
  final VoidCallback? onMembershipChanged;
  final String tripId;
  final List<TripData> originalPeople;
  @override
  State<GroupAttendance> createState() => _GroupAttendanceState();
}

class _GroupAttendanceState extends State<GroupAttendance> {
  late Future<TripData?> roster = widget.store.roster(widget.tripId);
  bool saving = false;

  void refresh() {
    final next = widget.store.roster(widget.tripId);
    setState(() {
      roster = next;
    });
  }

  Future<void> change(bool attending) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await widget.store.commit(widget.tripId, attending);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Couldn’t change your commitment. Check the trip dates and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        saving = false;
        refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<TripData?>(
    future: roster,
    builder: (context, snapshot) {
      final data = snapshot.data;
      final people = data == null
          ? widget.originalPeople
          : (data['people'] as List).cast<TripData>();
      final committed = data?['committed'] == true;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (data?['committed_count'] case final int confirmed) ...[
            Text(
              '${people.where((person) => person['host'] != true).length} joined · $confirmed committed',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text('Guest count excludes the host.'),
            const SizedBox(height: 8),
          ],
          if (data?['is_host'] == true &&
              (widget.memberControls != null ||
                  widget.store is AttendanceStore))
            OutlinedButton.icon(
              icon: const Icon(Icons.manage_accounts_outlined),
              label: const Text('Manage members'),
              onPressed: saving
                  ? null
                  : () async {
                      await Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => MemberControlsScreen(
                            store:
                                widget.memberControls ??
                                MemberControlsStore(
                                  (widget.store as AttendanceStore).client,
                                ),
                            trip: widget.tripId,
                          ),
                        ),
                      );
                      if (!mounted) return;
                      refresh();
                      widget.onMembershipChanged?.call();
                    },
            ),
          for (final person in people)
            ListTile(
              onTap: person['id'] is String && widget.store is AttendanceStore
                  ? () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => TravellerProfileScreen(
                          store: TravellerProfileStore(
                            (widget.store as AttendanceStore).client,
                          ),
                          person: person['id'],
                          trip: widget.tripId,
                        ),
                      ),
                    )
                  : null,
              leading: const Icon(Icons.person_outline),
              title: Text(person['name']),
              trailing: person['id'] is String
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (person['host'] == true) const Text('Host'),
                        const Icon(Icons.chevron_right),
                      ],
                    )
                  : person['host'] == true
                  ? const Text('Host')
                  : null,
              subtitle: data == null
                  ? null
                  : Text(
                      _attendanceRating(person['attended'], person['missed']),
                    ),
            ),
          if (snapshot.connectionState != ConnectionState.done)
            const LinearProgressIndicator()
          else if (snapshot.hasError)
            TextButton(
              onPressed: refresh,
              child: const Text('Couldn’t load attendance. Retry'),
            )
          else if (data != null && data['is_host'] != true) ...[
            if (committed) const Text('You’re committed to this trip.'),
            if (data['can_change'] == true) ...[
              const Text(
                'Commit if you plan to go. You can withdraw before the start date (India time). After the trip, you and the host confirm attendance.',
              ),
              OutlinedButton(
                onPressed: saving ? null : () => change(!committed),
                child: Text(
                  committed ? 'Withdraw commitment' : 'Commit to this trip',
                ),
              ),
            ] else if (!committed)
              const Text(
                'Commitments open when a trip has future start and end dates.',
              ),
          ],
        ],
      );
    },
  );
}

const _outcomeLabels = {
  'attended': 'Attended',
  'missed': 'Missed',
  'cancelled': 'Trip cancelled',
  'withdrawn': 'Commitment withdrawn',
  'disputed': 'Reports differ',
  'pending': 'Awaiting confirmation',
};

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key, required this.store});
  final AttendanceData store;
  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  late Future<List<TripData>> history = widget.store.history();
  bool saving = false;

  void refresh() {
    final next = widget.store.history();
    setState(() {
      history = next;
    });
  }

  Future<void> report(TripData row, String outcome) async {
    if (saving) return;
    final person = row['as_host'] == true ? row['person'] : 'you';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm attendance report'),
        content: Text(
          'Report “${_outcomeLabels[outcome]}” for $person on ${row['name']}? Once you and the other person agree, the result is final.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || saving) return;
    setState(() => saving = true);
    try {
      await widget.store.report(row['id'], outcome);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Couldn’t save that report. Check the latest outcome and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        saving = false;
        refresh();
      }
    }
  }

  Widget record(TripData row) {
    final asHost = row['as_host'] == true;
    final canReport = row['can_report'] == true;
    final mine = row[asHost ? 'host_report' : 'traveller_report'];
    final theirs = row[asHost ? 'traveller_report' : 'host_report'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(row['name'], style: Theme.of(context).textTheme.titleMedium),
            if (asHost) Text('Traveller: ${row['person']}'),
            Text('${row['start']} – ${row['end']}'),
            Text(
              row['outcome'] == 'pending' && !canReport
                  ? 'Committed'
                  : _outcomeLabels[row['outcome']]!,
            ),
            if (canReport) ...[
              Text('Your report: ${_outcomeLabels[mine] ?? 'Awaiting report'}'),
              Text(
                '${asHost ? 'Traveller' : 'Host'} report: ${_outcomeLabels[theirs] ?? 'Awaiting report'}',
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final choice in ['attended', 'missed', 'cancelled'])
                    OutlinedButton(
                      onPressed: saving || mine == choice
                          ? null
                          : () => report(row, choice),
                      child: Text(_outcomeLabels[choice]!),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('My attendance'),
      actions: [
        IconButton(
          onPressed: saving ? null : refresh,
          tooltip: 'Refresh attendance',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: FutureBuilder<List<TripData>>(
            future: history,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: refresh,
                    child: const Text('Couldn’t load attendance. Retry'),
                  ),
                );
              }
              final all = snapshot.requireData;
              final personal = all.where((row) => row['as_host'] != true);
              final hosted = all.where((row) => row['as_host'] == true);
              int count(String outcome) =>
                  personal.where((row) => row['outcome'] == outcome).length;
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(
                    _attendanceRating(count('attended'), count('missed')),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Your rating counts trips you committed to as a traveller where you and the host agreed you attended or missed the trip. Group members see only your totals and percentage.',
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'My commitments',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (personal.isEmpty)
                    const Text(
                      'Join a trip with future dates, open its group, and choose “Commit to this trip”.',
                    ),
                  for (final row in personal) record(row),
                  if (hosted.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Text(
                      'Trips I host',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    for (final row in hosted) record(row),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
