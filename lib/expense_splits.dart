part of 'trips.dart';

/// Integer-paise equal split; remainder goes to the first members in order.
Map<String, int> equalShares(int amountPaise, List<String> memberIds) {
  if (memberIds.isEmpty) return <String, int>{};
  final base = amountPaise ~/ memberIds.length;
  var remainder = amountPaise % memberIds.length;
  final shares = <String, int>{};
  for (final id in memberIds) {
    shares[id] = base + (remainder > 0 ? 1 : 0);
    if (remainder > 0) remainder--;
  }
  return shares;
}

typedef SplitBalance = ({String userId, String name, int netPaise});
typedef SplitTransfer = ({
  String fromId,
  String fromName,
  String toId,
  String toName,
  int amountPaise,
});

/// Net balances in integer paise: positive = owed to them, negative = they owe.
/// Expenses without explicit splits are divided equally among current members.
List<SplitBalance> splitBalances(
  List<TripData> members,
  List<TripData> expenses,
  List<TripData> settlements,
) {
  final names = <String, String>{
    for (final member in members)
      if (member['user_id'] is String)
        member['user_id'] as String: (member['name'] as String? ?? 'Traveller'),
  };
  final nets = <String, int>{for (final id in names.keys) id: 0};
  final memberIds = names.keys.toList();

  void credit(String id, int amount) => nets[id] = (nets[id] ?? 0) + amount;

  for (final expense in expenses) {
    final amount = expense['amount_paise'] as int? ?? 0;
    final payer = expense['paid_by'] as String?;
    final rawSplits = (expense['splits'] as List? ?? const []).cast<TripData>();
    final shares = rawSplits.isEmpty
        ? equalShares(amount, memberIds)
        : {
            for (final split in rawSplits)
              if (split['user_id'] is String)
                split['user_id'] as String: split['share_paise'] as int? ?? 0,
          };
    for (final split in rawSplits) {
      final id = split['user_id'] as String?;
      if (id != null) names.putIfAbsent(id, () => split['name'] as String? ?? 'Traveller');
    }
    for (final entry in shares.entries) {
      if (entry.key == payer) continue;
      if (payer != null) {
        names.putIfAbsent(payer, () => expense['paid_by_name'] as String? ?? 'Traveller');
        credit(payer, entry.value);
      }
      credit(entry.key, -entry.value);
    }
  }

  for (final settlement in settlements) {
    final amount = settlement['amount_paise'] as int? ?? 0;
    final from = settlement['from_user'] as String?;
    final to = settlement['to_user'] as String?;
    if (from == null || to == null) continue;
    names.putIfAbsent(from, () => settlement['from_name'] as String? ?? 'Traveller');
    names.putIfAbsent(to, () => settlement['to_name'] as String? ?? 'Traveller');
    credit(from, amount);
    credit(to, -amount);
  }

  return [
    for (final entry in nets.entries)
      (userId: entry.key, name: names[entry.key] ?? 'Traveller', netPaise: entry.value),
  ];
}

/// Greedy minimal transfers from debtors to creditors.
List<SplitTransfer> suggestedTransfers(List<SplitBalance> balances) {
  final debtors = balances.where((b) => b.netPaise < 0).toList()
    ..sort((a, b) => a.netPaise.compareTo(b.netPaise));
  final creditors = balances.where((b) => b.netPaise > 0).toList()
    ..sort((a, b) => b.netPaise.compareTo(a.netPaise));
  final transfers = <SplitTransfer>[];
  var i = 0;
  var j = 0;
  while (i < debtors.length && j < creditors.length) {
    final debt = -debtors[i].netPaise;
    final credit = creditors[j].netPaise;
    final amount = debt < credit ? debt : credit;
    if (amount > 0) {
      transfers.add((
        fromId: debtors[i].userId,
        fromName: debtors[i].name,
        toId: creditors[j].userId,
        toName: creditors[j].name,
        amountPaise: amount,
      ));
    }
    if (debt == credit) {
      i++;
      j++;
    } else if (debt < credit) {
      i++;
      creditors[j] = (
        userId: creditors[j].userId,
        name: creditors[j].name,
        netPaise: credit - amount,
      );
    } else {
      j++;
      debtors[i] = (
        userId: debtors[i].userId,
        name: debtors[i].name,
        netPaise: -debt + amount,
      );
    }
  }
  return transfers;
}

abstract interface class ExpenseSplitsData {
  Future<TripData> load(String trip);
  Future<void> setSplits(
    String expense,
    String? paidBy,
    Map<String, int> splits,
  );
  Future<void> settleUp(
    String trip,
    String toUser,
    int amountPaise,
    String? note,
  );
}

class ExpenseSplitsStore implements ExpenseSplitsData {
  const ExpenseSplitsStore(this.client);
  final SupabaseClient client;

  @override
  Future<TripData> load(String trip) async {
    final data = await client.rpc<TripData>(
      'expense_splits_feed',
      params: {'p_trip': trip},
    );
    if (data.containsKey('expenses')) return data;
    throw StateError('Unexpected expense splits response from Supabase');
  }

  @override
  Future<void> setSplits(
    String expense,
    String? paidBy,
    Map<String, int> splits,
  ) async {
    await client.rpc<void>(
      'set_expense_splits',
      params: {
        'p_expense': expense,
        'p_paid_by': paidBy,
        'p_splits': [
          for (final entry in splits.entries)
            {'user_id': entry.key, 'share_paise': entry.value},
        ],
      },
    );
  }

  @override
  Future<void> settleUp(
    String trip,
    String toUser,
    int amountPaise,
    String? note,
  ) async {
    await client.rpc<void>(
      'record_trip_settlement',
      params: {
        'p_trip': trip,
        'p_to_user': toUser,
        'p_amount_paise': amountPaise,
        'p_note': note,
      },
    );
  }
}

String _splitsMessage(Object? error, [String fallback = 'Couldn’t load splits.']) {
  if (error is PostgrestException) {
    final detail = error.message.trim();
    final code = error.code?.trim();
    if (detail.isNotEmpty) {
      return code == null || detail.contains(code)
          ? '$fallback $detail'
          : '$fallback $detail ($code)';
    }
    if (code != null && code.isNotEmpty) return '$fallback $code';
  }
  if (error is StateError) return '$fallback ${error.message}';
  return fallback;
}

class ExpenseSplitsScreen extends StatefulWidget {
  const ExpenseSplitsScreen({
    super.key,
    required this.store,
    required this.trip,
    required this.tripName,
  });
  final ExpenseSplitsData store;
  final String trip;
  final String tripName;

  @override
  State<ExpenseSplitsScreen> createState() => _ExpenseSplitsScreenState();
}

class _ExpenseSplitsScreenState extends State<ExpenseSplitsScreen> {
  late Future<TripData> data = widget.store.load(widget.trip);
  bool busy = false;

  void refresh() {
    final next = widget.store.load(widget.trip);
    setState(() {
      data = next;
    });
  }

  Future<void> run(Future<void> Function() action, String errorText) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      if (mounted) refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_splitsMessage(e, errorText))),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openSettleUp(TripData snapshot) async {
    final members = (snapshot['members'] as List? ?? const []).cast<TripData>();
    final me = snapshot['me'] as String?;
    final recipients = members.where((m) => m['user_id'] != me).toList();
    if (recipients.isEmpty) return;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SettleUpDialog(
        recipients: recipients,
        busy: busy,
        submit: (toUser, amount, note) => run(
          () => widget.store.settleUp(widget.trip, toUser, amount, note),
          'Couldn’t record the settlement. Try again.',
        ),
      ),
    );
    if (mounted && saved == true && !busy) refresh();
  }

  Future<void> openSplitEditor(TripData snapshot, TripData expense) async {
    final members = (snapshot['members'] as List? ?? const []).cast<TripData>();
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SplitEditor(
        expense: expense,
        members: members,
        busy: busy,
        save: (paidBy, splits) => run(
          () => widget.store.setSplits(expense['id'] as String, paidBy, splits),
          'Couldn’t save the split. Try again.',
        ),
      ),
    );
    if (mounted && saved == true && !busy) refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Settle up · ${widget.tripName}')),
    floatingActionButton: FutureBuilder<TripData>(
      future: data,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done ||
            snapshot.hasError ||
            busy) {
          return const SizedBox.shrink();
        }
        final members = (snapshot.requireData['members'] as List? ?? const []).cast<TripData>();
        if (members.length < 2) return const SizedBox.shrink();
        return FloatingActionButton.extended(
          onPressed: () => openSettleUp(snapshot.requireData),
          icon: const Icon(Icons.payments_outlined),
          label: const Text('Settle up'),
        );
      },
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: FutureBuilder<TripData>(
            future: data,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _splitsMessage(
                            snapshot.error,
                            'Couldn’t load expense splits.',
                          ),
                          textAlign: TextAlign.center,
                        ),
                        TextButton(
                          onPressed: refresh,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              final payload = snapshot.requireData;
              final members = (payload['members'] as List? ?? const []).cast<TripData>();
              final expenses = (payload['expenses'] as List? ?? const []).cast<TripData>();
              final settlements =
                  (payload['settlements'] as List? ?? const []).cast<TripData>();
              final isHost = payload['is_host'] == true;
              final me = payload['me'] as String?;
              final balances = splitBalances(members, expenses, settlements);
              final mine = balances.where((b) => b.userId == me).toList();
              final transfers = suggestedTransfers(balances);

              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text('Balances', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  if (mine.isNotEmpty && mine.first.netPaise != 0)
                    Card(
                      child: ListTile(
                        title: Text(
                          mine.first.netPaise > 0
                              ? 'You are owed ₹${_amount(mine.first.netPaise)}'
                              : 'You owe ₹${_amount(-mine.first.netPaise)}',
                        ),
                        subtitle: const Text('Based on recorded expenses and settlements'),
                      ),
                    ),
                  for (final balance in balances)
                    if (balance.netPaise != 0)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(balance.name),
                        trailing: Text(
                          balance.netPaise > 0
                              ? 'owed ₹${_amount(balance.netPaise)}'
                              : 'owes ₹${_amount(-balance.netPaise)}',
                        ),
                      ),
                  if (balances.every((b) => b.netPaise == 0))
                    const Text('Everyone is settled up.'),
                  if (transfers.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text('Suggested payments',
                        style: Theme.of(context).textTheme.titleMedium),
                    for (final transfer in transfers)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${transfer.fromName} → ${transfer.toName}',
                        ),
                        trailing: Text('₹${_amount(transfer.amountPaise)}'),
                      ),
                  ],
                  const SizedBox(height: 24),
                  Text('Expenses', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  if (expenses.isEmpty) const Text('No expenses recorded yet.'),
                  for (final expense in expenses) ...[
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text(expense['name'] as String)),
                                Text('₹${_amount(expense['amount_paise'] as int)}'),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Paid by ${expense['paid_by_name']} · '
                              '${_splitDescription(expense, members)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (isHost)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => openSplitEditor(snapshot.requireData, expense),
                                  child: const Text('Custom split'),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Text('Settlements', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  if (settlements.isEmpty) const Text('No settlements recorded yet.'),
                  for (final item in settlements)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${item['from_name']} → ${item['to_name']} · ₹${_amount(item['amount_paise'] as int)}',
                      ),
                      subtitle: (item['note'] as String? ?? '').isEmpty
                          ? null
                          : Text(item['note'] as String),
                    ),
                  const SizedBox(height: 80),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

String _splitDescription(TripData expense, List<TripData> members) {
  final splits = (expense['splits'] as List? ?? const []).cast<TripData>();
  if (splits.isEmpty) return 'Split equally';
  final names = {
    for (final member in members)
      member['user_id'] as String?: member['name'] as String? ?? 'Traveller',
  };
  return splits
      .map(
        (s) =>
            '${names[s['user_id']] ?? s['name']} ₹${_amount(s['share_paise'] as int)}',
      )
      .join(' · ');
}

class _SettleUpDialog extends StatefulWidget {
  const _SettleUpDialog({
    required this.recipients,
    required this.busy,
    required this.submit,
  });
  final List<TripData> recipients;
  final bool busy;
  final Future<void> Function(String toUser, int amount, String? note) submit;

  @override
  State<_SettleUpDialog> createState() => _SettleUpDialogState();
}

class _SettleUpDialogState extends State<_SettleUpDialog> {
  final form = GlobalKey<FormState>();
  late String selected = widget.recipients.first['user_id'] as String;
  final amount = TextEditingController();
  final note = TextEditingController();
  bool saving = false;
  String? error;

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.submit(selected, _parsePaise(amount.text)!, note.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = _splitsMessage(e, 'Couldn’t record the settlement.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Settle up'),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: selected,
              decoration: const InputDecoration(labelText: 'Pay to'),
              items: [
                for (final member in widget.recipients)
                  DropdownMenuItem<String>(
                    value: member['user_id'] as String,
                    child: Text(member['name'] as String),
                  ),
              ],
              onChanged: saving ? null : (value) => setState(() => selected = value!),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: amount,
              enabled: !saving,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount in rupees',
                prefixText: '₹ ',
              ),
              validator: (value) {
                final parsed = _parsePaise(value ?? '');
                if (parsed == null || parsed <= 0) {
                  return 'Enter an amount above zero.';
                }
                return null;
              },
              onFieldSubmitted: (_) => submit(),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: note,
              enabled: !saving,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
            if (error != null)
              Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: saving ? null : submit,
          child: Text(saving ? 'Please wait…' : 'Record payment'),
        ),
      ],
    ),
  );
}

class _SplitEditor extends StatefulWidget {
  const _SplitEditor({
    required this.expense,
    required this.members,
    required this.busy,
    required this.save,
  });
  final TripData expense;
  final List<TripData> members;
  final bool busy;
  final Future<void> Function(String? paidBy, Map<String, int> splits) save;

  @override
  State<_SplitEditor> createState() => _SplitEditorState();
}

class _SplitEditorState extends State<_SplitEditor> {
  final form = GlobalKey<FormState>();
  late final int total = widget.expense['amount_paise'] as int;
  late final String paidBy;
  late final Map<String, TextEditingController> controllers;
  String? error;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    final memberIds = widget.members.map((m) => m['user_id'] as String).toList();
    final rawPayer = widget.expense['paid_by'] as String?;
    paidBy = rawPayer != null && memberIds.contains(rawPayer)
        ? rawPayer
        : (memberIds.isNotEmpty ? memberIds.first : '');
    final existing = (widget.expense['splits'] as List? ?? const []).cast<TripData>();
    final shares = existing.isEmpty
        ? equalShares(total, memberIds)
        : {
            for (final item in existing)
              if (item['user_id'] is String)
                item['user_id'] as String: item['share_paise'] as int? ?? 0,
          };
    controllers = {
      for (final member in widget.members)
        member['user_id'] as String: TextEditingController(
          text: _amount(shares[member['user_id']] ?? 0),
        ),
    };
  }

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  int? get splitTotal {
    var sum = 0;
    for (final controller in controllers.values) {
      final parsed = _parsePaise(controller.text);
      if (parsed == null) return null;
      sum += parsed;
    }
    return sum;
  }

  Future<void> submit() async {
    final sum = splitTotal;
    if (sum != total) {
      setState(() => error = 'Split amounts must add up to ₹${_amount(total)}.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.save(
        paidBy,
        {
          for (final entry in controllers.entries)
            entry.key: _parsePaise(entry.value.text)!,
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = _splitsMessage(e, 'Couldn’t save the split.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sum = splitTotal;
    return PopScope(
      canPop: !saving,
      child: AlertDialog(
        scrollable: true,
        title: Text('Custom split · ${widget.expense['name']}'),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Total  ₹${_amount(total)}'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: paidBy,
                decoration: const InputDecoration(labelText: 'Paid by'),
                items: [
                  for (final member in widget.members)
                    DropdownMenuItem<String>(
                      value: member['user_id'] as String,
                      child: Text(member['name'] as String),
                    ),
                ],
                onChanged: saving
                    ? null
                    : (value) => setState(() => paidBy = value ?? paidBy),
              ),
              const SizedBox(height: 12),
              for (final member in widget.members) ...[
                TextFormField(
                  controller: controllers[member['user_id']],
                  enabled: !saving,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: '${member['name']}’s share',
                    prefixText: '₹ ',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                sum == null
                    ? 'Enter valid amounts for every member.'
                    : sum == total
                    ? 'Split adds up  ₹${_amount(sum)}'
                    : sum < total
                    ? 'Remaining  ₹${_amount(total - sum)}'
                    : 'Over by  ₹${_amount(sum - total)}',
                style: TextStyle(
                  color: sum == total
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.error,
                ),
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
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: saving ? null : submit,
            child: Text(saving ? 'Please wait…' : 'Save split'),
          ),
        ],
      ),
    );
  }
}
