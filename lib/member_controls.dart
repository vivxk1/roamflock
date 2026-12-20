part of 'trips.dart';

abstract interface class MemberControlsData {
  Future<List<TripData>> members(String trip);
  Future<void> setRemoved(String trip, String person, bool removed);
}

class MemberControlsStore implements MemberControlsData {
  const MemberControlsStore(this.client);
  final SupabaseClient client;

  @override
  Future<List<TripData>> members(String trip) async {
    final rows = await client.rpc<List<dynamic>>(
      'host_trip_members',
      params: {'p_trip': trip},
    );
    return rows.cast<TripData>();
  }

  @override
  Future<void> setRemoved(String trip, String person, bool removed) async {
    await client.rpc(
      'set_trip_member_removed',
      params: {'p_trip': trip, 'p_person': person, 'p_removed': removed},
    );
  }
}

class MemberControlsScreen extends StatefulWidget {
  const MemberControlsScreen({
    super.key,
    required this.store,
    required this.trip,
  });
  final MemberControlsData store;
  final String trip;

  @override
  State<MemberControlsScreen> createState() => _MemberControlsScreenState();
}

class _MemberControlsScreenState extends State<MemberControlsScreen> {
  late Future<List<TripData>> members = widget.store.members(widget.trip);
  bool saving = false;

  void refresh() {
    final next = widget.store.members(widget.trip);
    setState(() {
      members = next;
    });
  }

  Future<void> change(TripData person) async {
    if (saving) return;
    final removing = person['removed'] != true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          removing ? 'Remove ${person['name']}?' : 'Allow rejoining?',
        ),
        content: Text(
          removing
              ? 'This traveller will lose access to this trip’s group, chat and photo archive, and cannot rejoin unless you allow it. Their place will be freed. This does not mark attendance as missed.'
              : '${person['name']} will be allowed to join again if the trip is listed and has space. They will not be added automatically.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(removing ? 'Remove member' : 'Allow rejoining'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || saving) return;
    setState(() => saving = true);
    try {
      await widget.store.setRemoved(widget.trip, person['user_id'], removing);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            removing
                ? 'Member removed from this trip.'
                : 'This traveller can join again.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Couldn’t update this member. Refresh and try again.'),
        ),
      );
    } finally {
      if (mounted) {
        saving = false;
        refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Manage members'),
      actions: [
        IconButton(
          onPressed: saving ? null : refresh,
          tooltip: 'Refresh members',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: FutureBuilder<List<TripData>>(
            future: members,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: refresh,
                    child: const Text('Couldn’t load member controls. Retry'),
                  ),
                );
              }
              final rows = snapshot.requireData;
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const Text(
                    'These controls apply only to this trip. Only its host can manage members.',
                  ),
                  const SizedBox(height: 16),
                  if (rows.isEmpty) const Text('No guests to manage yet.'),
                  for (final removed in [false, true]) ...[
                    if (rows.any((row) => row['removed'] == removed))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          removed ? 'Removed from this trip' : 'Current guests',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    for (final row in rows.where(
                      (row) => row['removed'] == removed,
                    ))
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                row['name'],
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              TextButton(
                                onPressed: saving ? null : () => change(row),
                                child: Text(
                                  removed ? 'Allow rejoining' : 'Remove member',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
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
