import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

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
  });

  factory ProjectFile.fromJson(Map<String, dynamic> j) => ProjectFile(
    id: _int(j['id']),
    filename: '${j['filename'] ?? 'file'}',
    size: _int(j['sizeBytes']),
    contentType: '${j['contentType'] ?? 'application/octet-stream'}',
    createdAt: DateTime.tryParse('${j['createdAt'] ?? ''}'),
  );

  final int id;
  final String filename;
  final int size;
  final String contentType;
  final DateTime? createdAt;

  bool get isImage => contentType.startsWith('image/');
  bool get isPdf => contentType == 'application/pdf';

  IconData get icon => isImage
      ? Icons.image_outlined
      : isPdf
      ? Icons.picture_as_pdf_outlined
      : contentType.startsWith('model/')
      ? Icons.view_in_ar_outlined
      : contentType.contains('zip')
      ? Icons.folder_zip_outlined
      : Icons.insert_drive_file_outlined;
}

class ProjectFileRepository {
  ProjectFileRepository(this.api);

  final ApiClient api;

  Future<List<ProjectFile>> list(int projectId) async {
    final j = await api.get<List<dynamic>>('/api/products/$projectId/files');
    return [for (final r in j.whereType<Map<String, dynamic>>()) ProjectFile.fromJson(r)];
  }

  /// Isi file lewat server (cookie sesi ikut terkirim).
  Future<Uint8List> bytes(int fileId) async {
    try {
      final res = await api.dio.get<List<int>>(
        '/api/files/$fileId',
        options: Options(responseType: ResponseType.bytes),
      );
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
      await api.dio.download('/api/files/${f.id}', file.path);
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

final _fileBytesProvider = FutureProvider.autoDispose.family<Uint8List, int>(
  (ref, id) => ref.watch(projectFileRepositoryProvider).bytes(id),
);

/// Tab File di detail proyek: galeri foto + daftar dokumen.
class ProjectFilesTab extends ConsumerWidget {
  const ProjectFilesTab({super.key, required this.projectId});

  final int projectId;

  Future<void> _open(BuildContext context, WidgetRef ref, ProjectFile f) async {
    showMessage(context, 'Membuka ${f.filename}…', info: true);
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
    final async = ref.watch(projectFilesProvider(projectId));
    return switch (async) {
      AsyncValue(:final error?) when !async.hasValue => ErrorView(
        error: error,
        onRetry: () => ref.invalidate(projectFilesProvider(projectId)),
      ),
      AsyncValue(:final value?) => () {
        final images = value.where((f) => f.isImage).toList();
        final docs = value.where((f) => !f.isImage).toList();
        if (value.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.folder_open_outlined, size: 40, color: t.textMuted),
                const SizedBox(height: 10),
                Text('Belum ada file di proyek ini.', style: AppFonts.sans(size: 14, color: t.textMuted)),
                const SizedBox(height: 4),
                Text(
                  'Unggah foto & dokumen dari versi web (tab File).',
                  style: AppFonts.sans(size: 12, color: t.textMuted),
                ),
              ],
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (images.isNotEmpty) ...[
              SmallLabel('Foto (${images.length})'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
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
              const SizedBox(height: 20),
            ],
            if (docs.isNotEmpty) ...[
              SmallLabel('Dokumen (${docs.length})'),
              const SizedBox(height: 10),
              Panel(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (i, f) in docs.indexed) ...[
                      if (i > 0) const Divider(),
                      Material(
                        type: MaterialType.transparency,
                        child: ListTile(
                          key: ValueKey('file-${f.id}'),
                          leading: Icon(f.icon, color: t.primaryText),
                          title: Text(f.filename, style: AppFonts.sans(size: 14, color: t.text)),
                          subtitle: Text(
                            [
                              formatBytes(f.size),
                              if (f.createdAt != null) formatDate(f.createdAt!.toLocal()),
                            ].join(' · '),
                            style: AppFonts.sans(size: 12, color: t.textMuted),
                          ),
                          trailing: const Icon(Icons.open_in_new, size: 18),
                          onTap: () => _open(context, ref, f),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      }(),
      _ => const LoadingView(),
    };
  }
}

class _Thumb extends ConsumerWidget {
  const _Thumb({super.key, required this.file, required this.onTap});

  final ProjectFile file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final bytes = ref.watch(_fileBytesProvider(file.id));
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(t.radiusPanel),
      child: Container(
        width: 150,
        height: 150,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: t.surfaceMuted,
          borderRadius: BorderRadius.circular(t.radiusPanel),
          border: Border.all(color: t.border),
        ),
        child: switch (bytes) {
          AsyncValue(:final value?) => Image.memory(
            value,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => Icon(Icons.broken_image_outlined, color: t.textMuted),
          ),
          AsyncValue(hasError: true) => Icon(Icons.broken_image_outlined, color: t.textMuted),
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
              builder: (context, ref, _) => switch (ref.watch(_fileBytesProvider(widget.images[i].id))) {
                AsyncValue(:final value?) => InteractiveViewer(
                  maxScale: 5,
                  child: Center(
                    child: Image.memory(
                      value,
                      errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: Colors.white54),
                    ),
                  ),
                ),
                AsyncValue(hasError: true) => const Center(
                  child: Icon(Icons.broken_image_outlined, color: Colors.white54),
                ),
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
                    '${f.filename}  ·  ${_index + 1}/${widget.images.length}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.sans(size: 14, color: Palette.white),
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: Palette.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
