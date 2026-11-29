import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'rab_data.dart';
import 'rab_detail_data.dart';

enum SaveState { saved, pending, saving, failed }

class RabEditorState {
  const RabEditorState({required this.detail, this.save = SaveState.saved, this.saveError, this.busy});

  final RabDetail detail;
  final SaveState save;
  final String? saveError;

  /// Aksi yang sedang berjalan: 'sent' | 'deal' | 'lost' | 'share'.
  final String? busy;

  RabEditorState copyWith({RabDetail? detail, SaveState? save, String? saveError, Object? busy = _keep}) =>
      RabEditorState(
        detail: detail ?? this.detail,
        save: save ?? this.save,
        saveError: saveError,
        busy: identical(busy, _keep) ? this.busy : busy as String?,
      );
}

const _keep = Object();

/// Editor T1. Perubahan disimpan otomatis (PUT header + semua baris, seperti web)
/// [autosaveDelay] setelah sentuhan terakhir; [flush] memaksa simpan sekarang.
class RabEditor extends AsyncNotifier<RabEditorState> {
  RabEditor(this.id);

  final int id;

  static Duration autosaveDelay = const Duration(milliseconds: 900);

  late RabRepository _repo;
  Timer? _timer;
  int _version = 0;
  Future<void>? _inflight;

  @override
  Future<RabEditorState> build() async {
    _repo = ref.watch(rabRepositoryProvider);
    ref.onDispose(() {
      _timer?.cancel();
      // Keluar lewat nav rail sebelum autosave jalan: tetap kirim perubahan terakhir.
      final s = _current;
      if (s != null && (s.save == SaveState.pending || s.save == SaveState.failed) && !s.detail.locked) {
        unawaited(_repo.save(s.detail).catchError((_) {}));
      }
    });
    return _current = RabEditorState(detail: await _repo.fetch(id));
  }

  /// Salinan state terakhir: `state` tidak boleh dibaca di dalam `onDispose`.
  RabEditorState? _current;

  void _set(RabEditorState s) {
    _current = s;
    state = AsyncData(s);
  }

  RabEditorState get _s => state.requireValue;

  void _edit(RabDetail Function(RabDetail d) change) {
    final s = state.value;
    if (s == null || s.detail.locked) return;
    _version++;
    _set(s.copyWith(detail: change(s.detail), save: SaveState.pending));
    _timer?.cancel();
    _timer = Timer(autosaveDelay, () => unawaited(flush()));
  }

  // --- Baris ---------------------------------------------------------------

  void addCatalog(CatalogItem item, PricingSettings pricing) =>
      _edit((d) => d.copyWith(lines: addOrBump(d.lines, indexOfCatalog(d.lines, item), catalogLine(item, pricing))));

  void addStock(StockItem item, PricingSettings pricing) =>
      _edit((d) => d.copyWith(lines: addOrBump(d.lines, indexOfStock(d.lines, item), stockLine(item, pricing))));

  void addService(ServiceItem item) =>
      _edit((d) => d.copyWith(lines: addOrBump(d.lines, indexOfService(d.lines, item), serviceLine(item))));

  void setLines(List<RabLine> lines) => _edit((d) => d.copyWith(lines: lines));

  void addLine(RabLine line) => _edit((d) => d.copyWith(lines: [...d.lines, line]));

  void setQty(int index, int qty) => _edit((d) => d.copyWith(lines: setQuantity(d.lines, index, qty)));

  void replaceLine(int index, RabLine line) =>
      _edit((d) => d.copyWith(lines: [for (final (i, l) in d.lines.indexed) i == index ? line : l]));

  void removeLine(int index) => setQty(index, 0);

  void setLot(int amount) => _edit((d) => d.copyWith(lotSale: amount < 0 ? 0 : amount));

  /// Ubah data RAB (tanggal, pelanggan, judul, tipe, catatan) lalu simpan langsung.
  Future<bool> updateHeader({
    required DateTime date,
    required String customerName,
    required String title,
    required JobType jobType,
    required String notes,
  }) {
    _edit((d) => d.copyWith(date: date, customerName: customerName, title: title, jobType: jobType, notes: notes));
    return flush();
  }

  // --- Simpan --------------------------------------------------------------

  /// Simpan semua perubahan yang tertunda. true = server sudah sama dengan layar.
  Future<bool> flush() async {
    _timer?.cancel();
    while (true) {
      if (_inflight != null) {
        await _inflight;
        continue;
      }
      if (!ref.mounted) return false;
      final s = state.value;
      if (s == null || s.save == SaveState.saved || s.detail.locked) return true;
      final version = _version;
      _set(s.copyWith(save: SaveState.saving));
      final done = Completer<void>();
      _inflight = done.future;
      try {
        await _repo.save(s.detail);
        if (!ref.mounted) return true;
        final changed = _version != version;
        _set(_s.copyWith(save: changed ? SaveState.pending : SaveState.saved));
        ref.invalidate(rabListProvider);
        if (!changed) return true;
      } catch (e) {
        if (ref.mounted) _set(_s.copyWith(save: SaveState.failed, saveError: errorText(e)));
        return false;
      } finally {
        _inflight = null;
        done.complete();
      }
    }
  }

  // --- Status --------------------------------------------------------------

  /// Mengembalikan pesan galat, atau null bila berhasil.
  Future<String?> _act(String name, Future<RabDetail> Function() call) async {
    if (!await flush()) return state.value?.saveError ?? 'Gagal menyimpan RAB';
    _set(_s.copyWith(busy: name));
    try {
      final d = await call();
      if (!ref.mounted) return null;
      _set(
        _s.copyWith(
          detail: _s.detail.copyWith(status: d.status, projectId: d.projectId, projectName: d.projectName),
          busy: null,
        ),
      );
      ref.invalidate(rabListProvider);
      return null;
    } catch (e) {
      if (ref.mounted) _set(_s.copyWith(busy: null));
      return errorText(e);
    }
  }

  Future<String?> markSent() => _act('sent', () => _repo.markSent(id));
  Future<String?> markDeal() => _act('deal', () => _repo.markDeal(id));
  Future<String?> markLost() => _act('lost', () => _repo.markLost(id));

  /// Simpan dulu, lalu buat/ambil tautan publik penawaran.
  Future<ShareLink> share() async {
    if (!await flush()) throw StateError(state.value?.saveError ?? 'Gagal menyimpan RAB');
    _set(_s.copyWith(busy: 'share'));
    try {
      return await _repo.share(id);
    } finally {
      if (ref.mounted) _set(_s.copyWith(busy: null));
    }
  }
}

final rabEditorProvider = AsyncNotifierProvider.autoDispose.family<RabEditor, RabEditorState, int>(RabEditor.new);
