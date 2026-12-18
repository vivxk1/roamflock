part of 'trips.dart';

abstract interface class TripChatData {
  Future<List<TripData>> page(String trip, int? before);
  Future<void> send(String trip, String request, String body);
}

class TripChatStore implements TripChatData {
  const TripChatStore(this.client);
  final SupabaseClient client;
  @override
  Future<List<TripData>> page(String trip, int? before) async {
    final rows = await client.rpc<List<dynamic>>(
      'trip_chat_page',
      params: {'p_trip': trip, 'p_before': before},
    );
    return rows.cast<TripData>();
  }

  @override
  Future<void> send(String trip, String request, String body) async {
    await client.rpc(
      'send_trip_chat_message',
      params: {'p_trip': trip, 'p_request': request, 'p_body': body},
    );
  }
}

class TripChatScreen extends StatefulWidget {
  const TripChatScreen({
    super.key,
    required this.store,
    required this.trip,
    required this.name,
  });
  final TripChatData store;
  final String trip, name;
  @override
  State<TripChatScreen> createState() => _TripChatState();
}

class _TripChatState extends State<TripChatScreen> {
  static const pageSize = 40;
  final draft = TextEditingController();
  late final Timer timer;
  final cursors = <int?>[null];
  List<TripData>? rows;
  bool older = false,
      loading = false,
      sending = false,
      denied = false,
      readFailed = false;
  int version = 0;
  String? pendingKey, pendingBody;
  String? sendError;

  @override
  void initState() {
    super.initState();
    refresh();
    timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!loading && !denied && ModalRoute.of(context)?.isCurrent == true) {
        refresh();
      }
    });
  }

  @override
  void dispose() {
    timer.cancel();
    draft.dispose();
    super.dispose();
  }

  bool permissionDenied(Object error) =>
      error is PostgrestException && error.code == '42501';

  Future<void> refresh() async {
    final current = ++version;
    loading = true;
    try {
      final result = await widget.store.page(widget.trip, cursors.last);
      if (!mounted || current != version) return;
      setState(() {
        rows = result.take(pageSize).toList();
        older = result.length > pageSize;
        readFailed = false;
      });
    } catch (error) {
      if (!mounted || current != version) return;
      setState(() {
        readFailed = true;
        if (permissionDenied(error)) {
          denied = true;
          rows = null;
          older = false;
        }
      });
    } finally {
      if (current == version) loading = false;
    }
  }

  void changePage(bool previous) {
    setState(() {
      if (previous) {
        cursors.add(rows!.last['id'] as int);
      } else {
        cursors.removeLast();
      }
      rows = null;
      older = false;
      readFailed = false;
    });
    refresh();
  }

  Future<void> send() async {
    final text = draft.text.trim();
    if (sending || denied || text.isEmpty) return;
    if (text.runes.length > 1000) {
      setState(() => sendError = 'Use 1,000 characters or fewer.');
      return;
    }
    if (pendingBody != text) {
      final random = Random.secure();
      pendingKey = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      pendingBody = text;
    }
    setState(() {
      sending = true;
      sendError = null;
    });
    try {
      await widget.store.send(widget.trip, pendingKey!, text);
      if (!mounted) return;
      draft.clear();
      pendingBody = null;
      pendingKey = null;
      if (cursors.length > 1) {
        setState(() {
          cursors.removeRange(1, cursors.length);
          rows = null;
          older = false;
        });
      }
      await refresh();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (permissionDenied(error)) {
          version++;
          denied = true;
          rows = null;
        } else {
          sendError = 'Couldn’t confirm delivery. Tap Send to retry.';
        }
      });
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final messages = rows;
    final local = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('${widget.name} chat')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: denied
                ? const Text('This chat is available to current trip members.')
                : Column(
                    children: [
                      if (readFailed)
                        TextButton(
                          onPressed: refresh,
                          child: const Text('Couldn’t refresh messages. Retry'),
                        ),
                      if (older || cursors.length > 1)
                        Wrap(
                          spacing: 8,
                          children: [
                            if (older)
                              TextButton(
                                onPressed: () => changePage(true),
                                child: const Text('Older messages'),
                              ),
                            if (cursors.length > 1)
                              TextButton(
                                onPressed: () => changePage(false),
                                child: const Text('Newer messages'),
                              ),
                          ],
                        ),
                      Expanded(
                        child: messages == null
                            ? Center(
                                child: readFailed
                                    ? null
                                    : const CircularProgressIndicator(),
                              )
                            : messages.isEmpty
                            ? const Center(child: Text('No messages yet.'))
                            : ListView.builder(
                                key: ValueKey(cursors.last),
                                reverse: true,
                                padding: const EdgeInsets.all(16),
                                itemCount: messages.length,
                                itemBuilder: (context, index) {
                                  final m = messages[index];
                                  final sent = DateTime.parse(m['sent_at'])
                                      .toLocal();
                                  final sender = m['mine'] == true
                                      ? "${m['sender_name']} (you)"
                                      : m['sender_name'];
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '$sender · ${local.formatCompactDate(sent)} · ${TimeOfDay.fromDateTime(sent).format(context)}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelMedium,
                                        ),
                                        SelectableText(m['body']),
                                        if (m['mine'] != true &&
                                            widget.store is TripChatStore)
                                          Align(
                                            alignment: Alignment.centerLeft,
                                            child: PopupMenuButton<String>(
                                              tooltip: 'Message options',
                                              onSelected: (_) => openReport(
                                                context,
                                                ReportingStore(
                                                  (widget.store
                                                          as TripChatStore)
                                                      .client,
                                                ),
                                                (
                                                  kind: 'message',
                                                  trip: widget.trip,
                                                  target: m['id'].toString(),
                                                ),
                                              ),
                                              itemBuilder: (_) => [
                                                const PopupMenuItem(
                                                  value: 'report',
                                                  child: Text('Report message'),
                                                ),
                                              ],
                                              child: const Padding(
                                                padding: EdgeInsets.symmetric(
                                                  vertical: 6,
                                                ),
                                                child: Icon(
                                                  Icons.more_horiz,
                                                  size: 20,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
                      if (sendError != null) Text(sendError!),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: draft,
                                readOnly: sending,
                                minLines: 1,
                                maxLines: 4,
                                maxLength: 1000,
                                decoration: const InputDecoration(
                                  labelText: 'Message',
                                  border: OutlineInputBorder(),
                                  counterText: '',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ValueListenableBuilder<TextEditingValue>(
                              valueListenable: draft,
                              builder: (_, value, _) => FilledButton(
                                onPressed:
                                    sending ||
                                        value.text.trim().isEmpty ||
                                        messages == null
                                    ? null
                                    : send,
                                child: Text(sending ? 'Sending…' : 'Send'),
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
  }
}
