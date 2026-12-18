import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef CommunityReport = Map<String, dynamic>;
typedef ReportSubject = ({String kind, String trip, String target});
const _categories = {
  'harassment': 'Harassment',
  'spam': 'Spam or misleading content',
  'privacy': 'Privacy concern',
  'safety': 'Safety concern',
  'other': 'Other',
};

abstract interface class ReportingData {
  Future<void> submit(
    String request,
    ReportSubject subject,
    String category,
    String details,
  );
  Future<bool> canReview();
  Future<List<CommunityReport>> page(String status, int offset);
  Future<void> review(String id, String status, String note);
  Future<String?> photo(String path, {bool profile = false});
}

class ReportingStore implements ReportingData {
  const ReportingStore(this.client);
  final SupabaseClient client;
  @override
  Future<void> submit(
    String request,
    ReportSubject subject,
    String category,
    String details,
  ) async {
    await client.rpc(
      'submit_community_report',
      params: {
        'p_request': request,
        'p_trip': subject.trip,
        'p_kind': subject.kind,
        'p_target': subject.target,
        'p_category': category,
        'p_details': details,
      },
    );
  }

  @override
  Future<bool> canReview() => client.rpc<bool>('can_review_reports');
  @override
  Future<List<CommunityReport>> page(String status, int offset) async {
    final result = await client.rpc<List<dynamic>>(
      'community_report_page',
      params: {'p_status': status, 'p_offset': offset},
    );
    return result.cast<CommunityReport>();
  }

  @override
  Future<void> review(String id, String status, String note) async {
    await client.rpc(
      'review_community_report',
      params: {'p_id': id, 'p_status': status, 'p_note': note},
    );
  }

  @override
  Future<String?> photo(String path, {bool profile = false}) async {
    try {
      return await client.storage
          .from(profile ? 'traveller-photos' : 'trip-photos')
          .createSignedUrl(path, 300);
    } on StorageException {
      return null;
    }
  }
}

Future<void> openReport(
  BuildContext context,
  ReportingData store,
  ReportSubject subject,
) async {
  final sent = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ReportForm(store: store, subject: subject),
  );
  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Report submitted. A reviewer can now look into it.'),
      ),
    );
  }
}

class _ReportForm extends StatefulWidget {
  const _ReportForm({required this.store, required this.subject});
  final ReportingData store;
  final ReportSubject subject;
  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  final form = GlobalKey<FormState>(), details = TextEditingController();
  String newRequest() => List.generate(
    16,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  late String request = newRequest();
  (String, String)? lastSubmission;
  String category = 'other';
  bool busy = false;
  String? error;
  @override
  void dispose() {
    details.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (busy || !form.currentState!.validate()) return;
    final signature = (category, details.text.trim());
    if (lastSubmission != null && lastSubmission != signature) {
      request = newRequest();
    }
    lastSubmission = signature;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.store.submit(
        request,
        widget.subject,
        category,
        details.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t submit your report. Check your group access and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: Text('Report ${widget.subject.kind}'),
      scrollable: true,
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Reports and your identity are visible to designated reviewers.',
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: category,
              decoration: const InputDecoration(labelText: 'Reason'),
              items: [
                for (final entry in _categories.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: busy
                  ? null
                  : (value) => setState(() => category = value ?? 'other'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: details,
              enabled: !busy,
              minLines: 3,
              maxLines: 6,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'What happened? (optional)',
                border: OutlineInputBorder(),
              ),
              validator: (text) => (text ?? '').runes.length > 1000
                  ? 'Use 1,000 characters or fewer.'
                  : null,
            ),
            if (error != null) Text(error!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: busy ? null : send,
          child: Text(busy ? 'Submitting…' : 'Submit report'),
        ),
      ],
    ),
  );
}

class ReportInboxButton extends StatefulWidget {
  const ReportInboxButton({super.key, required this.store});
  final ReportingData store;
  @override
  State<ReportInboxButton> createState() => _ReportInboxButtonState();
}

class _ReportInboxButtonState extends State<ReportInboxButton> {
  late final access = widget.store.canReview();
  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: access,
    builder: (context, result) {
      if (result.data != true) return const SizedBox.shrink();
      return OutlinedButton.icon(
        onPressed: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ReportInboxScreen(store: widget.store),
          ),
        ),
        icon: const Icon(Icons.flag_outlined),
        label: const Text('Report inbox'),
      );
    },
  );
}

class ReportInboxScreen extends StatefulWidget {
  const ReportInboxScreen({super.key, required this.store});
  final ReportingData store;
  @override
  State<ReportInboxScreen> createState() => _ReportInboxState();
}

class _ReportInboxState extends State<ReportInboxScreen> {
  String status = 'open';
  int offset = 0;
  bool busy = false;
  late Future<List<CommunityReport>> reports = widget.store.page(
    status,
    offset,
  );
  void reload() {
    final next = widget.store.page(status, offset);
    setState(() {
      reports = next;
    });
  }

  Future<void> resolve(CommunityReport report, String outcome) async {
    if (busy) return;
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _ReviewNote(outcome: outcome),
    );
    if (note == null || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.store.review(report['id'], outcome, note);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Couldn’t save the review. Check the refreshed inbox.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        busy = false;
        offset = 0;
        reload();
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Report inbox'),
      actions: [
        IconButton(
          onPressed: busy ? null : reload,
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh reports',
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              DropdownButtonFormField<String>(
                initialValue: status,
                decoration: const InputDecoration(labelText: 'Report status'),
                items: [
                  for (final value in ['open', 'resolved', 'dismissed'])
                    DropdownMenuItem(value: value, child: Text(value)),
                ],
                onChanged: busy
                    ? null
                    : (value) {
                        status = value!;
                        offset = 0;
                        reload();
                      },
              ),
              const SizedBox(height: 16),
              FutureBuilder<List<CommunityReport>>(
                future: reports,
                builder: (context, result) {
                  if (result.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (result.hasError) {
                    return TextButton(
                      onPressed: reload,
                      child: const Text(
                        'Couldn’t load reports. Reviewer access is required. Retry',
                      ),
                    );
                  }
                  final data = result.requireData;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (data.isEmpty) const Text('No reports in this list.'),
                      for (final report in data.take(20))
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${report['snapshot']['trip_name']} · ${report['kind']}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                Text(
                                  _categories[report['category']] ??
                                      report['category'],
                                ),
                                Text(
                                  'Reported by ${report['reporter_name']} · ${report['created_at']}',
                                ),
                                if (report['reporter_id'] != null)
                                  SelectableText(
                                    'Reporter account: ${report['reporter_id']}',
                                  ),
                                if (report['subject_user'] != null)
                                  SelectableText(
                                    'Reported account: ${report['subject_user']}',
                                  ),
                                if (report['details'].isNotEmpty)
                                  Text(report['details']),
                                if (report['kind'] == 'message')
                                  Text(
                                    'Message: ${report['snapshot']['body']}',
                                  ),
                                if (report['kind'] == 'traveller')
                                  Text(
                                    'Profile: ${report['snapshot']['name']}\n${report['snapshot']['bio']}',
                                  ),
                                if (report['kind'] == 'traveller')
                                  _ReportedPhoto(
                                    store: widget.store,
                                    path: report['snapshot']['profile_photo'],
                                    profile: true,
                                  ),
                                if (report['kind'] == 'photo')
                                  _ReportedPhoto(
                                    store: widget.store,
                                    path: report['snapshot']['path'],
                                  ),
                                if (report['review_note'].isNotEmpty)
                                  Text('Review note: ${report['review_note']}'),
                                if (status == 'open')
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      TextButton(
                                        onPressed: busy
                                            ? null
                                            : () => resolve(report, 'resolved'),
                                        child: const Text('Mark resolved'),
                                      ),
                                      TextButton(
                                        onPressed: busy
                                            ? null
                                            : () =>
                                                  resolve(report, 'dismissed'),
                                        child: const Text('Dismiss report'),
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
                                      offset -= 20;
                                      reload();
                                    },
                              child: const Text('Previous reports'),
                            ),
                          if (data.length > 20)
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () {
                                      offset += 20;
                                      reload();
                                    },
                              child: const Text('More reports'),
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

class _ReportedPhoto extends StatefulWidget {
  const _ReportedPhoto({
    required this.store,
    required this.path,
    this.profile = false,
  });
  final bool profile;
  final ReportingData store;
  final String path;
  @override
  State<_ReportedPhoto> createState() => _ReportedPhotoState();
}

class _ReportedPhotoState extends State<_ReportedPhoto> {
  late final photo = widget.store.photo(widget.path, profile: widget.profile);
  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: photo,
    builder: (context, result) {
      if (result.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      if (result.data == null) {
        return const Text('Photo unavailable. It may have been removed.');
      }
      return SizedBox(
        height: 240,
        child: Image.network(
          result.data!,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) =>
              const Text('Photo unavailable. Refresh to retry.'),
        ),
      );
    },
  );
}

class _ReviewNote extends StatefulWidget {
  const _ReviewNote({required this.outcome});
  final String outcome;
  @override
  State<_ReviewNote> createState() => _ReviewNoteState();
}

class _ReviewNoteState extends State<_ReviewNote> {
  final note = TextEditingController();
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.outcome == 'resolved' ? 'Resolve report' : 'Dismiss report',
    ),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Record what you reviewed and any action you took.'),
        TextField(
          controller: note,
          minLines: 3,
          maxLines: 6,
          maxLength: 1000,
          decoration: const InputDecoration(labelText: 'Review note'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, note.text.trim()),
        child: const Text('Save review'),
      ),
    ],
  );
}
