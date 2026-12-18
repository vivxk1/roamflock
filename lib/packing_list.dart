part of 'trips.dart';

class PackingList extends StatefulWidget {
  const PackingList({
    super.key,
    required this.load,
    required this.add,
    required this.setPacked,
    required this.rename,
    required this.remove,
  });
  final Future<List<TripData>> Function() load;
  final Future<void> Function(String id, String name) add;
  final Future<void> Function(String id, bool packed) setPacked;
  final Future<void> Function(String id, String name) rename;
  final Future<void> Function(String id) remove;

  @override
  State<PackingList> createState() => _PackingListState();
}

class _PackingListState extends State<PackingList> {
  late Future<List<TripData>> items = widget.load();
  final name = TextEditingController();
  String draftId = _newId();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void reload() {
    final next = widget.load();
    setState(() {
      items = next;
    });
  }

  Future<void> save(Future<void> Function() operation) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await operation();
      if (mounted) reload();
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Couldn’t save the packing list. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit(TripData row) async {
    final id = row['id'] as String;
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PackingItemEditor(
        original: row['name'] as String,
        rename: (value) => widget.rename(id, value),
        remove: () => widget.remove(id),
      ),
    );
    if (mounted && changed == true) reload();
  }

  void add() {
    final value = name.text.trim();
    if (value.isEmpty) {
      setState(() => error = 'Enter an item name.');
      return;
    }
    save(() async {
      await widget.add(draftId, value);
      if (!mounted) return;
      name.clear();
      draftId = _newId();
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Packing list', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      FutureBuilder<List<TripData>>(
        future: items,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          if (snapshot.hasError) {
            final cause = snapshot.error;
            final missing =
                cause is PostgrestException &&
                (cause.code == '42P01' || cause.code == 'PGRST205');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  missing
                      ? 'Set up packing list storage in Supabase to add items.'
                      : 'Couldn’t load your packing list.',
                ),
                TextButton(onPressed: reload, child: const Text('Try again')),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final row in snapshot.requireData)
                Row(
                  children: [
                    Expanded(
                      child: CheckboxListTile(
                        controlAffinity: ListTileControlAffinity.leading,
                        value: row['packed'] as bool,
                        title: Text(row['name'] as String),
                        onChanged: busy
                            ? null
                            : (value) {
                                if (value != null) {
                                  save(
                                    () => widget.setPacked(
                                      row['id'] as String,
                                      value,
                                    ),
                                  );
                                }
                              },
                      ),
                    ),
                    IconButton(
                      tooltip: 'Edit item',
                      onPressed: busy ? null : () => edit(row),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                  ],
                ),
              TextField(
                controller: name,
                enabled: !busy,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'Item name',
                  hintText: 'Phone charger',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) {
                  draftId = _newId();
                },
                onSubmitted: (_) => add(),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: busy ? null : add,
                  icon: const Icon(Icons.add),
                  label: const Text('Add item'),
                ),
              ),
            ],
          );
        },
      ),
    ],
  );
}

class _PackingItemEditor extends StatefulWidget {
  const _PackingItemEditor({
    required this.original,
    required this.rename,
    required this.remove,
  });
  final String original;
  final Future<void> Function(String value) rename;
  final Future<void> Function() remove;
  @override
  State<_PackingItemEditor> createState() => _PackingItemEditorState();
}

class _PackingItemEditorState extends State<_PackingItemEditor> {
  late final controller = TextEditingController(text: widget.original);
  bool confirmingRemoval = false;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void confirmRemoval(bool value) => setState(() {
    confirmingRemoval = value;
    error = null;
  });

  Future<void> submit() async {
    if (busy) return;
    final value = controller.text.trim();
    if (!confirmingRemoval && value.isEmpty) {
      setState(() => error = 'Enter an item name.');
      return;
    }
    if (!confirmingRemoval && value == widget.original) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (confirmingRemoval) {
        await widget.remove();
      } else {
        await widget.rename(value);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = confirmingRemoval
              ? 'Couldn’t remove the item. Try again.'
              : 'Couldn’t rename the item. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      scrollable: true,
      title: Text(confirmingRemoval ? 'Remove item?' : 'Edit packing item'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (confirmingRemoval)
            Text('Remove “${widget.original}” from this packing list?')
          else
            TextField(
              controller: controller,
              enabled: !busy,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Item name'),
              onSubmitted: (_) => submit(),
            ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
      actions: [
        if (!confirmingRemoval)
          TextButton(
            onPressed: busy ? null : () => confirmRemoval(true),
            child: const Text('Remove item'),
          ),
        TextButton(
          onPressed: busy
              ? null
              : () {
                  if (confirmingRemoval) {
                    confirmRemoval(false);
                  } else {
                    Navigator.of(context).pop(false);
                  }
                },
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: busy ? null : submit,
          child: Text(confirmingRemoval ? 'Remove' : 'Save changes'),
        ),
      ],
    ),
  );
}
