part of 'trips.dart';

typedef BudgetSnapshot = ({int? limit, int spent, List<TripData> recent});

int? _parsePaise(String text) {
  final match = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$').firstMatch(text.trim());
  if (match == null) return null;
  return int.parse(match[1]!) * 100 +
      int.parse((match[2] ?? '').padRight(2, '0'));
}

String _amount(int paise) {
  final fraction = paise % 100;
  return '${paise ~/ 100}${fraction == 0 ? '' : '.${fraction.toString().padLeft(2, '0')}'}';
}

class TripBudget extends StatefulWidget {
  const TripBudget({
    super.key,
    required this.load,
    required this.setBudget,
    required this.addExpense,
    required this.updateExpense,
    required this.removeExpense,
    this.onSettleUp,
  });
  final Future<BudgetSnapshot> Function(int offset, int count) load;
  final Future<void> Function(int amount) setBudget;
  final Future<void> Function(String id, String name, int amount) addExpense;

  final Future<void> Function(String id, TripData changes) updateExpense;
  final Future<void> Function(TripData expense) removeExpense;
  final VoidCallback? onSettleUp;

  @override
  State<TripBudget> createState() => _TripBudgetState();
}

class _TripBudgetState extends State<TripBudget> {
  static const pageSize = 5;
  int offset = 0;
  late Future<BudgetSnapshot> data = widget.load(offset, pageSize + 1);

  void reload([int? nextOffset]) {
    offset = nextOffset ?? offset;
    final next = widget.load(offset, pageSize + 1);
    setState(() {
      data = next;
    });
  }

  Future<void> openForm(
    BudgetSnapshot snapshot, {
    required bool expense,
    TripData? existing,
  }) async {
    late final id = _newId();
    var nextOffset = expense && existing == null ? 0 : offset;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _BudgetForm(
        expense: expense,
        initial: expense ? (existing?['amount_paise'] as int?) : snapshot.limit,
        initialName: existing?['name'] as String?,
        remove: existing == null
            ? null
            : () async {
                await widget.removeExpense(existing);
                if (offset > 0 && snapshot.recent.length == 1) {
                  nextOffset = offset - pageSize;
                }
              },
        save: (name, amount) async {
          if (!expense) {
            await widget.setBudget(amount);
          } else if (existing == null) {
            await widget.addExpense(id, name, amount);
          } else {
            final changes = <String, dynamic>{
              if (name != existing['name']) 'name': name,
              if (amount != existing['amount_paise']) 'amount_paise': amount,
            };
            if (changes.isNotEmpty) {
              await widget.updateExpense(existing['id'] as String, changes);
            }
          }
        },
      ),
    );
    if (mounted && saved == true) {
      reload(nextOffset);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Trip budget', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      FutureBuilder<BudgetSnapshot>(
        future: data,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          if (snapshot.hasError) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Couldn’t load this trip’s budget. Check your connection and budget setup.',
                ),
                TextButton(onPressed: reload, child: const Text('Try again')),
              ],
            );
          }
          final budget = snapshot.requireData;
          final limit = budget.limit;
          final left = limit == null ? null : limit - budget.spent;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (limit != null) Text('Budget  ₹${_amount(limit)}'),
              Text('Spent  ₹${_amount(budget.spent)}'),
              if (left != null)
                Text(
                  left < 0
                      ? 'Over budget  ₹${_amount(-left)}'
                      : 'Left  ₹${_amount(left)}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              Wrap(
                spacing: 10,
                children: [
                  TextButton(
                    onPressed: () => openForm(budget, expense: false),
                    child: Text(limit == null ? 'Set budget' : 'Edit budget'),
                  ),
                  FilledButton.icon(
                    onPressed: () => openForm(budget, expense: true),
                    icon: const Icon(Icons.add),
                    label: const Text('Add expense'),
                  ),
                  if (widget.onSettleUp != null)
                    OutlinedButton.icon(
                      onPressed: widget.onSettleUp,
                      icon: const Icon(Icons.payments_outlined),
                      label: const Text('Settle up'),
                    ),
                ],
              ),
              if (budget.recent.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(offset == 0 ? 'Recent expenses' : 'Earlier expenses'),
                for (final row in budget.recent.take(pageSize))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(row['name'] as String),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('₹${_amount(row['amount_paise'] as int)}'),
                        IconButton(
                          tooltip: 'Edit expense',
                          onPressed: () =>
                              openForm(budget, expense: true, existing: row),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                      ],
                    ),
                  ),
              ],
              if (offset > 0 || budget.recent.length > pageSize)
                Wrap(
                  children: [
                    if (offset > 0)
                      TextButton(
                        onPressed: () => reload(offset - pageSize),
                        child: const Text('Newer expenses'),
                      ),
                    if (budget.recent.length > pageSize)
                      TextButton(
                        onPressed: () => reload(offset + pageSize),
                        child: const Text('Older expenses'),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _BudgetForm extends StatefulWidget {
  const _BudgetForm({
    required this.expense,
    required this.initial,
    this.initialName,
    this.remove,
    required this.save,
  });
  final bool expense;
  final int? initial;
  final String? initialName;
  final Future<void> Function()? remove;
  final Future<void> Function(String name, int amount) save;
  @override
  State<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<_BudgetForm> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.initialName);
  late final amount = TextEditingController(
    text: widget.initial == null ? '' : _amount(widget.initial!),
  );
  bool busy = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.save(name.text.trim(), _parsePaise(amount.text)!);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t save. Please try again.';
        });
      }
    }
  }

  Future<void> confirmRemoval() async {
    final remove = widget.remove;
    if (remove == null || busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove expense?'),
        content: Text(
          'Remove “${widget.initialName}” (₹${_amount(widget.initial!)}) from this trip?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await remove();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is StateError
              ? 'The expense may have changed. Refresh this trip and try again.'
              : 'Couldn’t remove the expense. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      scrollable: true,
      title: Text(
        widget.initialName != null
            ? 'Edit expense'
            : widget.expense
            ? 'Add expense'
            : 'Trip budget',
      ),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.expense)
              TextFormField(
                controller: name,
                enabled: !busy,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'Expense name',
                  hintText: 'Lunch',
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Enter an expense name.'
                    : null,
              ),
            TextFormField(
              controller: amount,
              enabled: !busy,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount in rupees',
                prefixText: '₹ ',
              ),
              validator: (value) {
                final parsed = _parsePaise(value ?? '');
                if (parsed == null) {
                  return 'Use up to 9 digits and 2 decimal places.';
                }
                if (widget.expense && parsed == 0) {
                  return 'Enter an amount above zero.';
                }
                return null;
              },
              onFieldSubmitted: (_) => submit(),
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        if (widget.remove != null)
          TextButton(
            onPressed: busy ? null : confirmRemoval,
            child: const Text('Remove expense'),
          ),
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: busy ? null : submit,
          child: Text(
            busy
                ? 'Please wait…'
                : widget.initialName != null
                ? 'Save changes'
                : 'Save',
          ),
        ),
      ],
    ),
  );
}
