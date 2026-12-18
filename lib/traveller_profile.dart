import 'reporting.dart';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'photo_archive.dart';

typedef TravellerProfile = Map<String, dynamic>;

abstract interface class TravellerProfileData {
  Future<TravellerProfile?> load(String? person, String? trip);
  Future<void> save(String bio, String city, String interests);
  Future<void> photo(XFile file);
}

class TravellerProfileStore implements TravellerProfileData {
  const TravellerProfileStore(this.client);
  final SupabaseClient client;

  @override
  Future<TravellerProfile?> load(String? person, String? trip) async {
    final result = await client.rpc<TravellerProfile?>(
      'get_traveller_profile',
      params: {'p_person': person, 'p_trip': trip},
    );
    if (result == null) return null;
    String? photo;
    try {
      photo = await client.storage
          .from('traveller-photos')
          .createSignedUrl(
            '${result['id']}/profile',
            300,
            cacheNonce: DateTime.now().microsecondsSinceEpoch.toString(),
          );
    } on StorageException {
      // Accounts can have a profile before they upload their first photo.
    }
    return {...result, 'photo': photo};
  }

  @override
  Future<void> save(String bio, String city, String interests) async {
    await client.rpc(
      'save_traveller_profile',
      params: {'p_bio': bio, 'p_city': city, 'p_interests': interests},
    );
  }

  @override
  Future<void> photo(XFile file) async {
    final user = client.auth.currentUser;
    if (user == null) throw StateError('Sign in to change your photo.');
    if (await file.length() > 8 * 1024 * 1024) {
      throw const FormatException('Choose a photo up to 8 MB.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > 8 * 1024 * 1024) {
      throw const FormatException('Choose a photo up to 8 MB.');
    }
    final format = photoFormat(bytes);
    await client.storage
        .from('traveller-photos')
        .uploadBinary(
          '${user.id}/profile',
          bytes,
          fileOptions: FileOptions(
            contentType: 'image/$format',
            upsert: true,
            cacheControl: '60',
          ),
        );
  }
}

Future<XFile?> pickProfilePhoto() => openFile(
  acceptedTypeGroups: const [
    XTypeGroup(
      label: 'Photos',
      extensions: ['jpg', 'jpeg', 'png', 'webp'],
      mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
      uniformTypeIdentifiers: [
        'public.jpeg',
        'public.png',
        'org.webmproject.webp',
      ],
    ),
  ],
);

class TravellerProfileScreen extends StatefulWidget {
  const TravellerProfileScreen({
    super.key,
    required this.store,
    this.person,
    this.trip,
    this.pick = pickProfilePhoto,
  });
  final TravellerProfileData store;
  final String? person, trip;
  final Future<XFile?> Function() pick;
  @override
  State<TravellerProfileScreen> createState() => _TravellerProfileState();
}

class _TravellerProfileState extends State<TravellerProfileScreen> {
  final bio = TextEditingController(),
      city = TextEditingController(),
      interests = TextEditingController();
  final form = GlobalKey<FormState>();
  bool initialized = false, busy = false;
  late Future<TravellerProfile?> profile = fetch();
  String? feedback;

  Future<TravellerProfile?> fetch() async {
    final result = await widget.store.load(widget.person, widget.trip);
    if (result != null && !initialized && mounted) {
      bio.text = result['bio'];
      city.text = result['city'];
      interests.text = result['interests'];
      initialized = true;
    }
    return result;
  }

  @override
  void dispose() {
    bio.dispose();
    city.dispose();
    interests.dispose();
    super.dispose();
  }

  void refresh() {
    final next = fetch();
    setState(() {
      profile = next;
    });
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      await widget.store.save(
        bio.text.trim(),
        city.text.trim(),
        interests.text.trim(),
      );
      if (mounted) setState(() => feedback = 'Profile saved.');
    } catch (_) {
      if (mounted) {
        setState(
          () => feedback = 'Couldn’t save your profile. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> changePhoto() async {
    if (busy) return;
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      final file = await widget.pick();
      if (file == null || !mounted) return;
      await widget.store.photo(file);
      if (!mounted) return;
      feedback = 'Profile photo updated.';
      refresh();
    } on FormatException catch (error) {
      if (mounted) feedback = error.message;
    } catch (_) {
      if (mounted) feedback = 'Couldn’t update your photo. Please try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String? validate(String? text, int max) =>
      (text ?? '').runes.length > max ? 'Use $max characters or fewer.' : null;

  Widget editor() => Form(
    key: form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Shared with people in your current trip groups.'),
        const SizedBox(height: 16),
        TextFormField(
          controller: city,
          enabled: !busy,
          maxLength: 100,
          validator: (text) => validate(text, 100),
          decoration: const InputDecoration(
            labelText: 'Home city',
            hintText: 'Varanasi',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: bio,
          enabled: !busy,
          maxLength: 500,
          minLines: 3,
          maxLines: 6,
          validator: (text) => validate(text, 500),
          decoration: const InputDecoration(
            labelText: 'About me',
            hintText: 'Tell your travel group a little about yourself.',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: interests,
          enabled: !busy,
          maxLength: 200,
          validator: (text) => validate(text, 200),
          decoration: const InputDecoration(
            labelText: 'Travel interests',
            hintText: 'Scuba diving, trekking, food',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: busy ? null : save,
            child: Text(busy ? 'Please wait…' : 'Save profile'),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.person == null ? 'My profile' : 'Traveller profile'),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: FutureBuilder<TravellerProfile?>(
            future: profile,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: refresh,
                    child: const Text(
                      'Couldn’t load this profile. Check your group access and retry.',
                    ),
                  ),
                );
              }
              final data = snapshot.data;
              if (data == null) {
                return const Center(child: Text('Profile unavailable.'));
              }
              final attended = data['attended'] as int,
                  missed = data['missed'] as int;
              final total = attended + missed;
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ClipOval(
                      child: SizedBox(
                        width: 120,
                        height: 120,
                        child: data['photo'] is String
                            ? Image.network(
                                data['photo'],
                                fit: BoxFit.cover,
                                cacheWidth: 240,
                                errorBuilder: (_, _, _) =>
                                    const Icon(Icons.person_outline, size: 72),
                              )
                            : const Icon(Icons.person_outline, size: 72),
                      ),
                    ),
                  ),
                  if (data['editable'] == true)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: busy ? null : changePhoto,
                        child: const Text('Change profile photo'),
                      ),
                    ),
                  Text(
                    data['name'],
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  if (data['editable'] != true &&
                      widget.trip != null &&
                      widget.store is TravellerProfileStore)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        icon: const Icon(Icons.flag_outlined),
                        label: const Text('Report traveller'),
                        onPressed: () => openReport(
                          context,
                          ReportingStore(
                            (widget.store as TravellerProfileStore).client,
                          ),
                          (
                            kind: 'traveller',
                            trip: widget.trip!,
                            target: data['id'],
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    total == 0
                        ? 'No confirmed attendance yet'
                        : '${(attended * 100 / total).round()}% attendance · $attended attended · $missed missed',
                  ),
                  const Text(
                    'Counts guest trips with outcomes agreed by the host and traveller.',
                  ),
                  const SizedBox(height: 24),
                  if (feedback != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(feedback!),
                    ),
                  if (data['editable'] == true)
                    editor()
                  else ...[
                    Text(
                      data['city'].isEmpty
                          ? 'Home city hasn’t been added.'
                          : 'From ${data['city']}',
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'About me',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      data['bio'].isEmpty
                          ? 'This traveller hasn’t added a bio yet.'
                          : data['bio'],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Travel interests',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      data['interests'].isEmpty
                          ? 'Interests haven’t been added yet.'
                          : data['interests'],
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
