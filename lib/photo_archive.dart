import 'reporting.dart';

import 'dart:math';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _pageSize = 12;
const _maxBytes = 8 * 1024 * 1024;

Future<List<XFile>> pickTripPhotos() => openFiles(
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

String photoFormat(Uint8List data) {
  bool starts(List<int> signature, [int offset = 0]) {
    if (data.length < offset + signature.length) return false;
    for (var i = 0; i < signature.length; i++) {
      if (data[offset + i] != signature[i]) return false;
    }
    return true;
  }

  if (starts([255, 216, 255])) return 'jpeg';
  if (starts([137, 80, 78, 71, 13, 10, 26, 10])) return 'png';
  if (starts('RIFF'.codeUnits) && starts('WEBP'.codeUnits, 8)) return 'webp';
  throw const FormatException('Choose a JPEG, PNG or WebP photo.');
}

typedef TripPhoto = ({String path, String url, bool mine});
typedef PhotoPage = ({List<TripPhoto> photos, bool hasMore});

abstract interface class PhotoArchiveData {
  Future<PhotoPage> list(String trip, int offset);
  Future<void> upload(String trip, XFile file);
  Future<void> remove(String path);
}

class TripPhotoStore implements PhotoArchiveData {
  const TripPhotoStore(this.client);
  final SupabaseClient client;
  StorageFileApi get bucket => client.storage.from('trip-photos');

  @override
  Future<PhotoPage> list(String trip, int offset) async {
    final files = await bucket.list(
      path: trip,
      searchOptions: SearchOptions(
        limit: _pageSize + 1,
        offset: offset,
        sortBy: const SortBy(column: 'name', order: 'desc'),
      ),
    );
    final paths = files
        .take(_pageSize)
        .map((file) => '$trip/${file.name}')
        .toList();
    if (paths.isEmpty) return (photos: <TripPhoto>[], hasMore: false);
    final signed = await bucket.createSignedUrlsResult(paths, 300);
    final urls = {
      for (final result in signed.whereType<SignedUrlSuccess>())
        result.path: result.signedUrl,
    };
    if (paths.any((path) => !urls.containsKey(path))) {
      throw StateError('Album changed. Refresh to view photos.');
    }
    var owned = <String>{};
    try {
      final data = await client.rpc<List<dynamic>>(
        'my_owned_trip_photos',
        params: {'p_paths': paths},
      );
      owned = data.cast<String>().toSet();
    } on PostgrestException catch (error) {
      // Existing albums stay viewable while the new migration is being applied.
      if (error.code != 'PGRST202' && error.code != '42883') rethrow;
    }
    return (
      photos: [
        for (final path in paths)
          (path: path, url: urls[path]!, mine: owned.contains(path)),
      ],
      hasMore: files.length > _pageSize,
    );
  }

  @override
  Future<void> remove(String path) async {
    final deleted = await bucket.remove([path]);
    if (deleted.isEmpty) {
      throw StateError('Photo unavailable or permission changed.');
    }
  }

  @override
  Future<void> upload(String trip, XFile file) async {
    if (await file.length() > _maxBytes) {
      throw const FormatException('Photo exceeds 8 MB.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > _maxBytes) {
      throw const FormatException('Photo exceeds 8 MB.');
    }
    final format = photoFormat(bytes);
    final random = Random.secure();
    final suffix = List.generate(
      12,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final stamp = DateTime.now().toUtc().microsecondsSinceEpoch;
    final path = '$trip/$stamp-$suffix.${format == 'jpeg' ? 'jpg' : format}';
    await bucket.uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(
        contentType: 'image/$format',
        cacheControl: '300',
      ),
    );
  }
}

class PhotoArchiveScreen extends StatefulWidget {
  const PhotoArchiveScreen({
    super.key,
    required this.tripName,
    required this.tripId,
    required this.store,
    this.pick = pickTripPhotos,
  });
  final String tripName, tripId;
  final PhotoArchiveData store;
  final Future<List<XFile>> Function() pick;
  @override
  State<PhotoArchiveScreen> createState() => _PhotoArchiveState();
}

class _PhotoArchiveState extends State<PhotoArchiveScreen> {
  int offset = 0;
  late Future<PhotoPage> page = widget.store.list(widget.tripId, 0);
  bool uploading = false;
  String status = '';

  void load(int next) {
    final future = widget.store.list(widget.tripId, next);
    setState(() {
      offset = next;
      page = future;
    });
  }

  Future<void> addPhotos() async {
    if (uploading) return;
    setState(() {
      uploading = true;
      status = '';
    });
    var saved = 0;
    final errors = <String>[];
    try {
      final files = await widget.pick();
      if (!mounted || files.isEmpty) return;
      for (final file in files) {
        if (!mounted) break;
        setState(
          () => status =
              'Uploading ${saved + errors.length + 1} of ${files.length}…',
        );
        try {
          await widget.store.upload(widget.tripId, file);
          saved++;
        } on FormatException catch (e) {
          errors.add('${file.name} — ${e.message}');
        } catch (_) {
          errors.add('${file.name} — upload failed. Try this photo again.');
        }
      }
      if (!mounted) return;
      status = [
        '$saved ${saved == 1 ? 'photo' : 'photos'} added.',
        ...errors,
      ].join('\n');
      if (saved > 0) load(0);
    } catch (_) {
      status = 'Couldn’t open the photo picker. Try again.';
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  Future<void> viewPhoto(TripPhoto photo) async {
    final removed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _PhotoViewer(
          photo: photo,
          title: widget.tripName,
          store: widget.store,
        ),
      ),
    );
    if (removed == true && mounted) {
      status = 'Photo removed.';
      load(0);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Photo archive'),
      actions: [
        IconButton(
          onPressed: uploading ? null : () => load(0),
          tooltip: 'Refresh archive',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                widget.tripName,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Shared with this trip’s group · JPEG, PNG or WebP · Up to 8 MB each',
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: uploading ? null : addPhotos,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('Add photos'),
                ),
              ),
              if (status.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(status),
                ),
              const SizedBox(height: 20),
              FutureBuilder<PhotoPage>(
                future: page,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (snapshot.hasError) {
                    return TextButton(
                      onPressed: () => load(offset),
                      child: const Text(
                        'Couldn’t load the photo archive. Retry',
                      ),
                    );
                  }
                  final result = snapshot.requireData;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (result.photos.isEmpty)
                        Text(
                          offset == 0
                              ? 'No photos yet. Add the first one from this trip.'
                              : 'No more photos on this page.',
                        ),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 210,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                            ),
                        itemCount: result.photos.length,
                        itemBuilder: (context, index) {
                          final photo = result.photos[index];
                          return Semantics(
                            button: true,
                            label: 'Open trip photo ${offset + index + 1}',
                            child: InkWell(
                              onTap: () => viewPhoto(photo),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  photo.url,
                                  fit: BoxFit.cover,
                                  excludeFromSemantics: true,
                                  errorBuilder: (_, _, _) => const Center(
                                    child: Text('Refresh to reload photo'),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      Wrap(
                        spacing: 12,
                        children: [
                          if (offset > 0)
                            TextButton(
                              onPressed: uploading
                                  ? null
                                  : () => load(offset - _pageSize),
                              child: const Text('Previous photos'),
                            ),
                          if (result.hasMore)
                            TextButton(
                              onPressed: uploading
                                  ? null
                                  : () => load(offset + _pageSize),
                              child: const Text('More photos'),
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

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({
    required this.photo,
    required this.title,
    required this.store,
  });
  final TripPhoto photo;
  final String title;
  final PhotoArchiveData store;
  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  bool busy = false;

  Future<void> confirmRemoval() async {
    if (busy || !widget.photo.mine) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Remove this photo?'),
        content: Text(
          'This will remove the photo from the ${widget.title} archive for everyone in the trip.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep photo'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || busy) return;
    setState(() => busy = true);
    try {
      await widget.store.remove(widget.photo.path);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() => busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Couldn’t remove this photo. Refresh the archive and try again.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (!widget.photo.mine && widget.store is TripPhotoStore)
            TextButton(
              onPressed: busy
                  ? null
                  : () => openReport(
                      context,
                      ReportingStore((widget.store as TripPhotoStore).client),
                      (
                        kind: 'photo',
                        trip: widget.photo.path.split('/').first,
                        target: widget.photo.path,
                      ),
                    ),
              child: const Text('Report photo'),
            ),
          if (widget.photo.mine)
            TextButton(
              onPressed: busy ? null : confirmRemoval,
              child: Text(busy ? 'Removing…' : 'Remove photo'),
            ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 5,
          child: Image.network(
            widget.photo.url,
            fit: BoxFit.contain,
            semanticLabel: 'Trip photo',
            errorBuilder: (_, _, _) => const Text(
              'Go back and refresh the archive to reload this photo.',
            ),
          ),
        ),
      ),
    ),
  );
}
