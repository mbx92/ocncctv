import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';

import '../../core/api/api_client.dart';
import '../../core/app_update.dart' show formatBytes, platformBridgeProvider;
import '../../core/format.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/common.dart';
import '../rab/rab_detail_data.dart' show errorText;

int _int(Object? v) => (v is num) ? v.round() : (num.tryParse('${v ?? ''}')?.round() ?? 0);

/// Satu file proyek (`GET /api/products/:id/files`).
class ProjectFile {
  const ProjectFile({
    required this.id,
    required this.filename,
    required this.size,
    required this.contentType,
    this.createdAt,
    this.base = '/api/files',
  });

  factory ProjectFile.fromJson(Map<String, dynamic> j, {String base = '/api/files'}) => ProjectFile(
    id: _int(j['id']),
    filename: '${j['filename'] ?? 'file'}',
    size: _int(j['sizeBytes']),
    contentType: '${j['contentType'] ?? 'application/octet-stream'}',
    createdAt: DateTime.tryParse('${j['createdAt'] ?? ''}'),
    base: base,
  );

  final int id;
  final String filename;
  final int size;
  final String contentType;
  final DateTime? createdAt;

  /// Alamat API isi file; teknisi memakai jalur miliknya sendiri.
  final String base;

  String get url => '$base/$id';

  bool get isImage => contentType.startsWith('image/');
  bool get isPdf => contentType == 'application/pdf';

  IconData get icon => isImage
      ? HeroiconsOutline.photo
      : isPdf
      ? HeroiconsOutline.documentText
      : contentType.startsWith('model/')
      ? HeroiconsOutline.cubeTransparent
      : contentType.contains('zip')
      ? HeroiconsOutline.archiveBoxArrowDown
      : HeroiconsOutline.document;
}

class ProjectFileRepository {
  ProjectFileRepository(this.api);

  final ApiClient api;

  Future<List<ProjectFile>> list(int projectId) async {
    final j = await api.get<List<dynamic>>('/api/products/$projectId/files');
    return [for (final r in j.whereType<Map<String, dynamic>>()) ProjectFile.fromJson(r)];
  }

  /// Isi file lewat server (cookie sesi ikut terkirim).
  Future<Uint8List> bytes(String url) async {
    try {
      final res = await api.dio.get<List<int>>(url, options: Options(responseType: ResponseType.bytes));
      return Uint8List.fromList(res.data ?? const []);
    } on DioException catch (e) {
      throw ApiClient.toApiException(e);
    }
  }

  /// Unduh ke cache lalu kembalikan path-nya (untuk dibuka aplikasi lain).
  Future<String> download(ProjectFile f) async {
    final dir = await getTemporaryDirectory();
    final safe = f.filename.replaceAll(RegExp(r'[^\w.\- ]'), '_');
    final file = File('${dir.path}/project-files/${f.id}-$safe');
    await file.parent.create(recursive: true);
    if (await file.exists() && await file.length() == f.size) return file.path;
    try {
      await api.dio.download(f.url, file.path);
    } on DioException catch (e) {
      throw ApiClient.toApiException(e);
    }
    return file.path;
  }
}

final projectFileRepositoryProvider = Provider<ProjectFileRepository>(
  (ref) => ProjectFileRepository(ref.watch(apiClientProvider)),
);

final projectFilesProvider = FutureProvider.autoDispose.family<List<ProjectFile>, int>(
  (ref, id) => ref.watch(projectFileRepositoryProvider).list(id),
);

final _fileBytesProvider = FutureProvider.autoDispose.family<Uint8List, String>(
  (ref, url) => ref.watch(projectFileRepositoryProvider).bytes(url),
);

/// Tab File di detail proyek: galeri foto + daftar dokumen.
class ProjectFilesTab extends ConsumerWidget {
  const ProjectFilesTab({super.key, required this.projectId});

  final int projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(projectFilesProvider(projectId));
    return switch (async) {
      AsyncValue(:final error?) when !async.hasValue => ErrorView(
        error: error,
        onRetry: () => ref.invalidate(projectFilesProvider(projectId)),
      ),
      AsyncValue(:final value?) =>
        value.isEmpty
            ? const Panel(
                child: EmptyState(
                  icon: HeroiconsOutline.folderOpen,
                  title: 'Belum ada file di proyek ini',
                  text: 'Unggah foto dan dokumen dari versi web, di tab File proyek ini.',
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Panel(
                    title: 'File proyek',
                    child: ProjectFileList(files: value),
                  ),
                  const SizedBox(height: 16),
                  const NoteBox('Foto dan dokumen diunggah dari versi web, di tab File.'),
                ],
              ),
      _ => const LoadingView(),
    };
  }
}

/// Foto dalam galeri, dokumen dalam daftar.
class ProjectFileList extends ConsumerWidget {
  const ProjectFileList({super.key, required this.files});

  final List<ProjectFile> files;

  Future<void> _open(BuildContext context, WidgetRef ref, ProjectFile f) async {
    showMessage(context, 'Membuka ${f.filename}', info: true);
    try {
      final path = await ref.read(projectFileRepositoryProvider).download(f);
      await ref.read(platformBridgeProvider).openFile(path, f.contentType);
    } catch (e) {
      if (context.mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final images = files.where((f) => f.isImage).toList();
    final docs = files.where((f) => !f.isImage).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (images.isNotEmpty) ...[
          Text('${images.length} foto', style: AppFonts.sans(color: t.textMuted)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final (i, f) in images.indexed)
                _Thumb(
                  key: ValueKey('file-${f.id}'),
                  file: f,
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => _ImageViewer(images: images, initial: i),
                  ),
                ),
            ],
          ),
          if (docs.isNotEmpty) const SizedBox(height: 20),
        ],
        if (docs.isNotEmpty) ...[
          Text('${docs.length} dokumen', style: AppFonts.sans(color: t.textMuted)),
          for (final (i, f) in docs.indexed)
            ListLine(
              key: ValueKey('file-${f.id}'),
              leading: Icon(f.icon, color: t.primaryText),
              title: f.filename,
              subtitle: [formatBytes(f.size), if (f.createdAt != null) formatDate(f.createdAt!.toLocal())].join(', '),
              trailing: LinkAction('Buka', onTap: () => _open(context, ref, f)),
              last: i == docs.length - 1,
            ),
        ],
      ],
    );
  }
}

class _Thumb extends ConsumerWidget {
  const _Thumb({super.key, required this.file, required this.onTap});

  final ProjectFile file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final bytes = ref.watch(_fileBytesProvider(file.url));
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(t.radiusPanel),
      child: Container(
        width: 150,
        height: 150,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: t.surfaceMuted, borderRadius: BorderRadius.circular(t.radiusPanel)),
        child: switch (bytes) {
          AsyncValue(:final value?) => Image.memory(
            value,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => Icon(HeroiconsOutline.photo, color: t.textMuted),
          ),
          AsyncValue(hasError: true) => Icon(HeroiconsOutline.photo, color: t.textMuted),
          _ => const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
        },
      ),
    );
  }
}

class _ImageViewer extends ConsumerStatefulWidget {
  const _ImageViewer({required this.images, required this.initial});

  final List<ProjectFile> images;
  final int initial;

  @override
  ConsumerState<_ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends ConsumerState<_ImageViewer> {
  late final _page = PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.images[_index];
    return Dialog.fullscreen(
      backgroundColor: const Color(0xF2000000),
      child: Stack(
        children: [
          PageView.builder(
            controller: _page,
            itemCount: widget.images.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => Consumer(
              builder: (context, ref, _) => switch (ref.watch(_fileBytesProvider(widget.images[i].url))) {
                AsyncValue(:final value?) => InteractiveViewer(
                  maxScale: 5,
                  child: Center(
                    child: Image.memory(
                      value,
                      errorBuilder: (_, _, _) => const Icon(HeroiconsOutline.photo, color: Colors.white54),
                    ),
                  ),
                ),
                AsyncValue(hasError: true) => const Center(child: Icon(HeroiconsOutline.photo, color: Colors.white54)),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            top: 12,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${f.filename}, ${_index + 1} dari ${widget.images.length}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.sans(size: 14, color: Palette.white),
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(HeroiconsOutline.xMark, color: Palette.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
