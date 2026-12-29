part of 'trips.dart';

class GroupPollsSnapshot {
  const GroupPollsSnapshot(this.isHost, this.polls);
  final bool isHost;
  final List<TripData> polls;
}

abstract interface class GroupPollsData {
  Future<GroupPollsSnapshot> polls(String trip);
  Future<void> create(String trip, String question, List<String> options);
  Future<void> vote(String poll, String option);
  Future<void> setClosed(String poll, bool closed);
}

class GroupPollsStore implements GroupPollsData {
  const GroupPollsStore(this.client);
  final SupabaseClient client;

  @override
  Future<GroupPollsSnapshot> polls(String trip) async {
    final data = await client.rpc<dynamic>(
      'trip_polls_feed',
      params: {'p_trip': trip},
    );
    if (data is! Map) {
      throw StateError('Unexpected polls response from Supabase.');
    }
    final row = data.cast<String, dynamic>();
    return GroupPollsSnapshot(
      row['is_host'] == true,
      (row['polls'] as List? ?? const []).cast<TripData>(),
    );
  }

  @override
  Future<void> create(String trip, String question, List<String> options) async {
    await client.rpc(
      'create_trip_poll',
      params: {
        'p_trip': trip,
        'p_question': question,
        'p_options': options,
      },
    );
  }

  @override
  Future<void> vote(String poll, String option) async {
    await client.rpc(
      'vote_trip_poll',
      params: {'p_poll': poll, 'p_option': option},
    );
  }

  @override
  Future<void> setClosed(String poll, bool closed) async {
    await client.rpc(
      'set_trip_poll_closed',
      params: {'p_poll': poll, 'p_closed': closed},
    );
  }
}

List<String> parsePollOptions(String raw) {
  final seen = <String>{};
  final options = <String>[];
  for (final line in raw.split('\n')) {
    final value = line.trim();
    if (value.isEmpty) continue;
    final key = value.toLowerCase();
    if (seen.add(key)) options.add(value);
  }
  return options.take(6).toList();
}

int pollPercent(int votes, int total) {
  if (total <= 0 || votes <= 0) return 0;
  return (votes * 100 / total).round().clamp(0, 100);
}

bool pollCanVote(TripData poll) =>
    poll['can_vote'] == true && poll['closed'] != true;

String _pollErrorMessage(Object? error, [String fallback = 'Couldn’t load polls.']) {
  if (error is PostgrestException) {
    final detail = error.message.trim();
    final code = error.code?.trim();
    if (detail.isNotEmpty) {
      return code == null || detail.contains(code)
          ? '$fallback $detail'
          : '$fallback $detail ($code)';
    }
    if (code != null && code.isNotEmpty) {
      return '$fallback $code';
    }
  }
  if (error is StateError && error.message.isNotEmpty) {
    return '$fallback ${error.message}';
  }
  return fallback;
}

class GroupPollsScreen extends StatefulWidget {
  const GroupPollsScreen({
    super.key,
    required this.store,
    required this.trip,
    required this.tripName,
  });
  final GroupPollsData store;
  final String trip;
  final String tripName;

  @override
  State<GroupPollsScreen> createState() => _GroupPollsScreenState();
}

class _GroupPollsScreenState extends State<GroupPollsScreen> {
  late Future<GroupPollsSnapshot> polls = widget.store.polls(widget.trip);
  bool busy = false;

  void refresh() {
    final next = widget.store.polls(widget.trip);
    setState(() {
      polls = next;
    });
  }

  Future<void> run(Future<void> Function() operation, String errorText) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await operation();
      if (!mounted) return;
      refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_pollErrorMessage(error, errorText))));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> createPoll() => showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PollEditor(
      create: (question, options) => run(
        () => widget.store.create(widget.trip, question, options),
        'Couldn’t create the poll. Check the options and try again.',
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Group polls'),
      actions: [
        IconButton(
          tooltip: 'Refresh polls',
          icon: const Icon(Icons.refresh),
          onPressed: busy ? null : refresh,
        ),
      ],
    ),
    floatingActionButton: FutureBuilder<GroupPollsSnapshot>(
      future: polls,
      builder: (context, snapshot) {
        if (snapshot.data?.isHost != true) {
          return const SizedBox.shrink();
        }
        return FloatingActionButton.extended(
          onPressed: busy ? null : createPoll,
          icon: const Icon(Icons.add),
          label: const Text('New poll'),
        );
      },
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: FutureBuilder<GroupPollsSnapshot>(
            future: polls,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _pollErrorMessage(snapshot.error),
                        textAlign: TextAlign.center,
                      ),
                      TextButton(
                        onPressed: refresh,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                );
              }
              final rows = snapshot.requireData.polls;
              return ListView(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
                children: [
                  Text(
                    widget.tripName,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Vote on activities and dates together. One vote per traveller, changeable until the poll is closed.',
                  ),
                  const SizedBox(height: 16),
                  if (rows.isEmpty) const Text('No polls yet.'),
                  for (final poll in rows)
                    _PollCard(
                      poll: poll,
                      busy: busy,
                      onVote: (option) => run(
                        () => widget.store.vote(poll['id'] as String, option),
                        'Couldn’t record your vote.',
                      ),
                      onClose: (closed) => run(
                        () => widget.store.setClosed(
                          poll['id'] as String,
                          closed,
                        ),
                        'Couldn’t update the poll. Try again.',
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

class _PollCard extends StatelessWidget {
  const _PollCard({
    required this.poll,
    required this.busy,
    required this.onVote,
    required this.onClose,
  });
  final TripData poll;
  final bool busy;
  final Future<void> Function(String option) onVote;
  final Future<void> Function(bool closed) onClose;

  @override
  Widget build(BuildContext context) {
    final options = (poll['options'] as List).cast<TripData>();
    final total = poll['total_votes'] as int? ?? 0;
    final closed = poll['closed'] == true;
    final myVote = poll['my_vote'];
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    poll['question'] as String,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (closed)
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Text('Closed'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text('$total ${total == 1 ? 'vote' : 'votes'}'),
            if (poll['is_host'] == true)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: busy ? null : () => onClose(!closed),
                  child: Text(closed ? 'Reopen poll' : 'Close poll'),
                ),
              ),
            const SizedBox(height: 12),
            for (final option in options) ...[
              _PollOption(
                option: option,
                total: total,
                selected: myVote == option['id'],
                canVote: !busy && pollCanVote(poll),
                onVote: () => onVote(option['id'] as String),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}

class _PollOption extends StatelessWidget {
  const _PollOption({
    required this.option,
    required this.total,
    required this.selected,
    required this.canVote,
    required this.onVote,
  });
  final TripData option;
  final int total;
  final bool selected;
  final bool canVote;
  final Future<void> Function() onVote;

  @override
  Widget build(BuildContext context) {
    final votes = option['votes'] as int? ?? 0;
    final percent = pollPercent(votes, total);
    final voters = (option['voters'] as List? ?? const [])
        .cast<String>()
        .join(', ');
    final canTap = canVote && !selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: canTap ? onVote : null,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${option['label']}${selected ? ' · Your vote' : ''}',
                    style: selected
                        ? const TextStyle(fontWeight: FontWeight.w700)
                        : null,
                  ),
                ),
                Text('$votes ($percent%)'),
                if (canVote)
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Text(
                      selected ? 'Voted' : 'Vote',
                      style: TextStyle(
                        color: canTap
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).disabledColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        LinearProgressIndicator(value: percent / 100),
        if (voters.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              voters,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

class _PollEditor extends StatefulWidget {
  const _PollEditor({required this.create});
  final Future<void> Function(String question, List<String> options) create;

  @override
  State<_PollEditor> createState() => _PollEditorState();
}

class _PollEditorState extends State<_PollEditor> {
  final question = TextEditingController();
  final options = TextEditingController();
  String? error;
  bool saving = false;

  @override
  void dispose() {
    question.dispose();
    options.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (saving) return;
    final text = question.text.trim();
    final choices = parsePollOptions(options.text);
    if (text.isEmpty) {
      setState(() => error = 'Enter a question.');
      return;
    }
    if (choices.length < 2) {
      setState(() => error = 'Enter at least 2 different options.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.create(text, choices);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Couldn’t save the poll. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      scrollable: true,
      title: const Text('New group poll'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: question,
            enabled: !saving,
            maxLength: 160,
            decoration: const InputDecoration(
              labelText: 'Question',
              hintText: 'Which activity should we do first?',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: options,
            enabled: !saving,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Options (one per line)',
              hintText: 'Snorkelling\nSunset hike\nBeach dinner',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Text(
            '${parsePollOptions(options.text).length}/6 options',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: saving ? null : submit,
          child: const Text('Create poll'),
        ),
      ],
    ),
  );
}
