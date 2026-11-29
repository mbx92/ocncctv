import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocn_tablet/core/api/api_client.dart';
import 'package:ocn_tablet/core/format.dart';
import 'package:ocn_tablet/features/rab/rab_data.dart';
import 'package:ocn_tablet/features/rab/rab_detail_data.dart';
import 'package:ocn_tablet/features/rab/rab_editor_controller.dart';
import 'package:ocn_tablet/features/rab/rab_share.dart';

import 'helpers.dart';

const pricing = PricingSettings(marginPercent: 40, rounding: 500);

final cable = CatalogItem.fromJson(const {
  'id': 201,
  'code': 'UTP-C6-OUT',
  'name': 'Kabel UTP Cat6 outdoor',
  'unit': 'roll',
  'supplierPrice': 2745000,
  'sheetLabel': 'VENTION',
  'metersPerRoll': 305,
  'pricePerMeter': 9000,
});

Future<void> wait([int ms = 80]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('aturan harga & baris (sama dengan web)', () {
    test('harga jual otomatis = modal / (1 − margin), dibulatkan ke atas', () {
      expect(pricing.salePriceFor(700000), 1167000);
      expect(pricing.salePriceFor(9000), 15000);
      expect(pricing.salePriceFor(0), 0);
      expect(const PricingSettings(marginPercent: 40, rounding: 0).salePriceFor(1000), 1667);
      expect(const PricingSettings(marginPercent: 99, rounding: 0).salePriceFor(1000), 20000); // margin dibatasi 95%
    });

    test('kabel roll masuk per meter, tambah lagi = +1 roll', () {
      final l = catalogLine(cable, pricing);
      expect((l.unit, l.quantity, l.costPrice, l.salePrice), ('meter', 305, 9000, 15000));
      var lines = addOrBump(const [], indexOfCatalog(const [], cable), l);
      lines = addOrBump(lines, indexOfCatalog(lines, cable), catalogLine(cable, pricing));
      expect(lines.single.quantity, 610);
    });

    test('item sama digabung, qty 0 menghapus baris', () {
      const svc = ServiceItem(id: 7, name: 'Jasa pasang', unit: 'titik', salePrice: 350000);
      var lines = addOrBump(const [], -1, serviceLine(svc));
      lines = addOrBump(lines, indexOfService(lines, svc), serviceLine(svc));
      expect(lines.single.quantity, 2);
      expect(setQuantity(lines, 0, 5).single.quantity, 5);
      expect(setQuantity(lines, 0, 0), isEmpty);
    });

    test('RabDetail dari JSON server, total & body simpan', () {
      final d = RabDetail.fromJson(rabDetailJson());
      expect(d.status, RabStatus.draft);
      expect(d.locked, isFalse);
      expect(d.lines.first.amount, 12600000);
      final t = d.totals;
      expect((t.goods, t.lot, t.sale, t.cost, t.margin), (16500000, 50000, 16550000, 11000000, 5550000));
      expect(formatPercent(t.marginPercent), '33,5%');
      final body = d.toSaveJson();
      expect(body['date'], '2026-11-24');
      expect(body['jobType'], 'install');
      expect(body['consumableLotSale'], 50000);
      expect((body['lines'] as List).first, containsPair('catalogItemId', 101));
      expect(RabDetail.fromJson(rabDetailJson(status: 'deal')).locked, isTrue);
      expect(RabDetail.fromJson(rabDetailJson(status: 'deal')).projectId, 9);
      expect(RabDetail.fromJson(const {'id': 3}).lotSale, lotDefault);
    });

    test('jasa tidak punya modal', () {
      const l = RabLine(
        lineType: LineType.service,
        name: 'x',
        unit: 'titik',
        quantity: 2,
        costPrice: 999,
        salePrice: 10,
      );
      expect(l.cost, 0);
      expect(l.toJson()['costPrice'], 0);
    });

    test('rupiah ringkas', () {
      expect(formatCompactIDR(8940000), 'Rp 8,9 jt');
      expect(formatCompactIDR(2000000), 'Rp 2 jt');
      expect(formatCompactIDR(1500000000), 'Rp 1,5 M');
      expect(formatCompactIDR(50000), 'Rp 50 rb');
      expect(formatCompactIDR(999), 'Rp 999');
      expect(formatCompactIDR(-8940000), '-Rp 8,9 jt');
    });

    test('tautan bagikan, PDF publik & WhatsApp', () {
      final u = ShareUrls('https://ocn.example.id', const ShareLink(path: '/q/abc', expiresAt: null));
      expect(u.page.toString(), 'https://ocn.example.id/q/abc');
      expect(u.pdf.toString(), 'https://ocn.example.id/api/public/quotes/abc/pdf');
      final wa = u.whatsapp(customer: 'Pak Budi', title: 'CCTV & Parkir', business: 'OCN');
      expect(wa.host, 'wa.me');
      expect(wa.queryParameters['text'], contains('https://ocn.example.id/q/abc'));
      expect(wa.queryParameters['text'], contains('"CCTV & Parkir"'));
    });
  });

  group('RabEditor (simpan otomatis)', () {
    late FakeRabRepository repo;
    late ProviderContainer c;

    setUp(() {
      RabEditor.autosaveDelay = const Duration(milliseconds: 20);
      repo = FakeRabRepository();
      c = ProviderContainer(retry: (_, _) => null, overrides: [rabRepositoryProvider.overrideWithValue(repo)]);
      addTearDown(c.dispose);
    });

    Future<RabEditor> open() async {
      c.listen(rabEditorProvider(1), (_, _) {});
      await c.read(rabEditorProvider(1).future);
      return c.read(rabEditorProvider(1).notifier);
    }

    RabEditorState s() => c.read(rabEditorProvider(1)).requireValue;

    test('beberapa perubahan cepat = satu kali simpan', () async {
      final ed = await open();
      ed.addCatalog(cable, pricing);
      ed.addCatalog(cable, pricing);
      ed.setLot(100000);
      expect(s().save, SaveState.pending);
      await wait();
      expect(s().save, SaveState.saved);
      expect(repo.saved, hasLength(1));
      expect(repo.saved.single.lines.last.quantity, 610);
      expect(repo.saved.single.lotSale, 100000);
    });

    test('gagal simpan → status gagal, coba lagi berhasil', () async {
      final ed = await open();
      repo.failSave = ApiException('RAB yang sudah Deal atau Tidak deal tidak bisa diubah', statusCode: 400);
      ed.setQty(0, 10);
      await wait();
      expect(s().save, SaveState.failed);
      expect(s().saveError, contains('tidak bisa diubah'));
      repo.failSave = null;
      expect(await ed.flush(), isTrue);
      expect(s().save, SaveState.saved);
      expect(repo.saved.single.lines.first.quantity, 10);
    });

    test('perubahan saat menyimpan ikut tersimpan berikutnya', () async {
      final ed = await open();
      ed.setQty(0, 3);
      final f = ed.flush();
      ed.setQty(1, 4); // terjadi saat request pertama berjalan
      expect(await f, isTrue);
      expect(s().save, SaveState.saved);
      expect(repo.saved.last.lines.map((l) => l.quantity), [3, 4]);
    });

    test('Deal: simpan dulu, lalu terkunci', () async {
      final ed = await open();
      ed.setQty(0, 2);
      expect(await ed.markDeal(), isNull);
      expect(repo.saved, hasLength(1));
      expect(repo.actions, ['deal']);
      expect(s().detail.locked, isTrue);
      expect(s().detail.projectId, 9);
      ed.setQty(0, 99);
      expect(s().detail.lines.first.quantity, 2); // baris lokal tetap, edit diabaikan
      expect(s().save, SaveState.saved);
    });

    test('ubah data RAB langsung tersimpan', () async {
      final ed = await open();
      final ok = await ed.updateHeader(
        date: DateTime(2026, 12, 1),
        customerName: 'Hotel Majapahit',
        title: 'CCTV Lobby',
        jobType: JobType.maintenance,
        notes: 'cek 4 kamera',
      );
      expect(ok, isTrue);
      expect(
        repo.saved.single.toSaveJson(),
        allOf(containsPair('customerName', 'Hotel Majapahit'), containsPair('jobType', 'maintenance')),
      );
    });

    test('keluar sebelum autosave jalan tetap mengirim perubahan', () async {
      RabEditor.autosaveDelay = const Duration(seconds: 5);
      final sub = c.listen(rabEditorProvider(1), (_, _) {});
      await c.read(rabEditorProvider(1).future);
      c.read(rabEditorProvider(1).notifier).setQty(0, 7);
      sub.close();
      await wait();
      expect(repo.saved.single.lines.first.quantity, 7);
    });
  });
}
