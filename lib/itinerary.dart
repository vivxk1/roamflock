part of 'trips.dart';

class TripItinerary extends StatefulWidget {
  const TripItinerary({
    super.key,
    required this.firstDay,
    required this.load,
    required this.save,
    required this.update,
    required this.remove,
  });

  final Future<void> Function(String id, TripData changes) update;
  final Future<void> Function(String id) remove;
  final DateTime? firstDay;
  final Future<List<TripData>> Function() load;
  final Future<void> Function(TripData) save;

  @override
  State<TripItinerary> createState() => _TripItineraryState();
}

class _TripItineraryState extends State<TripItinerary> {
  late Future<List<TripData>> activities = widget.load();

  void reload() {
    final next = widget.load();
    setState(() {
      activities = next;
    });
  }

  Future<void> openForm([TripData? activity]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _ActivityForm(
          initial: activity,
          remove: activity == null
              ? null
              : () => widget.remove(activity['id'] as String),
          firstDay: widget.firstDay,
          save: activity == null
              ? widget.save
              : (values) async {
                  final changes = Map.of(values)
                    ..removeWhere((key, value) => activity[key] == value);
                  if (changes.isNotEmpty) {
                    await widget.update(activity['id'] as String, changes);
                  }
                },
        ),
      ),
    );
    if (mounted && saved == true) reload();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Itinerary', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      FutureBuilder<List<TripData>>(
        future: activities,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            final missing =
                error is PostgrestException &&
                (error.code == 'PGRST205' || error.code == '42P01');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  missing
                      ? 'Set up itinerary storage in Supabase to add activities.'
                      : 'Couldn’t load the itinerary.',
                ),
                TextButton(onPressed: reload, child: const Text('Try again')),
              ],
            );
          }
          final rows = snapshot.requireData;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (rows.isEmpty) const Text('No activities planned yet.'),
              for (final row in rows)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.event_outlined),
                    trailing: IconButton(
                      tooltip: 'Edit activity',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => openForm(row),
                    ),
                    title: Text(row['name'] as String),
                    subtitle: Text(
                      MaterialLocalizations.of(context)
                          .formatFullDate(DateTime.parse(row['activity_date'])),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: () => openForm(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add activity'),
                ),
              ),
            ],
          );
        },
      ),
    ],
  );
}

class _ActivityForm extends StatefulWidget {
  const _ActivityForm({
    this.initial,
    this.remove,
    required this.firstDay,
    required this.save,
  });
  final TripData? initial;
  final Future<void> Function()? remove;
  final DateTime? firstDay;
  final Future<void> Function(TripData) save;

  @override
  State<_ActivityForm> createState() => _ActivityFormState();
}

class _ActivityFormState extends State<_ActivityForm> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.initial?['name']);
  late final id = _newId();
  late DateTime day =
      DateTime.tryParse(widget.initial?['activity_date'] ?? '') ??
      widget.firstDay ??
      DateTime.now();
  bool saving = false;
  bool removing = false;
  bool get busy => saving || removing;
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> pickDay() async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(min(day.year, 1900)),
      lastDate: DateTime(max(day.year, 2150), 12, 31),
    );
    if (mounted && chosen != null) setState(() => day = chosen);
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.save({
        if (widget.initial == null) 'id': id,
        'name': name.text.trim(),
        'activity_date': day.toIso8601String().split('T').first,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Couldn’t save the activity. Please try again.';
        });
      }
    }
  }

  Future<void> confirmRemoval() async {
    final remove = widget.remove;
    if (busy || remove == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove activity?'),
        content: Text(
          'Remove “${widget.initial!['name']}” from this itinerary?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || busy) return;
    setState(() {
      removing = true;
      error = null;
    });
    try {
      await remove();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          removing = false;
          error = 'Couldn’t remove the activity. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.initial == null ? 'Add activity' : 'Edit activity'),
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
                  maxLength: 160,
                  enabled: !busy,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Activity name',
                    hintText: 'Beach walk',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? 'Enter an activity name.'
                      : null,
                ),
                const SizedBox(height: 12),
                ListTile(
                  title: const Text('Activity date'),
                  subtitle: Text(
                    MaterialLocalizations.of(context).formatFullDate(day),
                  ),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: busy ? null : pickDay,
                ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: busy ? null : save,
                  child: Text(
                    saving
                        ? 'Saving…'
                        : widget.initial == null
                        ? 'Save activity'
                        : 'Save changes',
                  ),
                ),
                if (widget.remove != null)
                  TextButton.icon(
                    onPressed: busy ? null : confirmRemoval,
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    icon: const Icon(Icons.delete_outline),
                    label: Text(removing ? 'Removing…' : 'Remove activity'),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
