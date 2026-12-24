import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http_mock_adapter/http_mock_adapter.dart';
import 'package:ocn_tablet/app.dart';
import 'package:ocn_tablet/core/api/api_client.dart';
import 'package:ocn_tablet/core/config.dart';
import 'package:ocn_tablet/core/format.dart';
import 'package:ocn_tablet/features/auth/auth.dart';
import 'package:ocn_tablet/features/dashboard/dashboard_data.dart';
import 'package:ocn_tablet/features/rab/rab_data.dart';
import 'package:ocn_tablet/features/shell/app_shell.dart';

const admin = AppUser(id: 1, username: 'wayan', role: 'admin');
const tech = AppUser(id: 2, username: 'pande', role: 'technician', technicianId: 3);

void main() {
  group('filter tanggal RAB', () {
    test('tanpa rentang = semua tanggal (seperti web), dengan rentang = dateFrom/dateTo', () {
      expect(rabListQuery(null), isEmpty);
      expect(rabListQuery(DateTimeRange(start: DateTime(2026, 11, 1), end: DateTime(2026, 11, 30))), {
        'dateFrom': '2026-11-01',
        'dateTo': '2026-11-30',
      });
    });
  });

  group('format', () {
    test('angka & rupiah', () {
      expect(formatNumber(26420000), '26.420.000');
      expect(formatNumber(999), '999');
      expect(formatNumber(1000), '1.000');
      expect(formatNumber(-1500), '-1.500');
      expect(formatIDR(84250000), 'Rp 84.250.000');
      expect(formatIDR(-5000), '-Rp 5.000');
      expect(formatIDR(null), 'Rp 0');
    });

    test('persen pakai koma', () {
      expect(formatPercent(25.94), '25,9%');
      expect(formatPercent(44), '44,0%');
    });

    test('tanggal', () {
      expect(parseYmd('2026-11-24'), DateTime(2026, 11, 24));
      expect(parseYmd('2026-11-24T10:00:00.000Z'), DateTime(2026, 11, 24));
      expect(parseYmd(null), isNull);
      expect(toYmd(DateTime(2026, 3, 5)), '2026-03-05');
      expect(formatDayMonth(DateTime(2026, 11, 24)), '24 Nov');
      expect(formatDate(DateTime(2026, 8, 1)), '1 Agu 2026');
      expect(formatRange(DateTime(2026, 11, 1), DateTime(2026, 11, 28)), '1 sampai 28 Nov 2026');
      expect(formatRange(DateTime(2026, 10, 28), DateTime(2026, 11, 3)), '28 Okt sampai 3 Nov 2026');
      expect(formatRange(DateTime(2025, 12, 20), DateTime(2026, 1, 5)), '20 Des 2025 sampai 5 Jan 2026');
    });

    test('alamat server dirapikan', () {
      expect(normalizeServerUrl(' ocn.example.id/ '), 'https://ocn.example.id');
      expect(normalizeServerUrl('http://192.168.1.5:3000//'), 'http://192.168.1.5:3000');
      expect(normalizeServerUrl(''), defaultServerUrl);
    });
  });

  group('ApiClient', () {
    late Dio dio;
    late DioAdapter adapter;
    late ApiClient api;

    setUp(() {
      dio = Dio(BaseOptions(baseUrl: 'http://ocn.test'));
      adapter = DioAdapter(dio: dio);
      api = ApiClient(dio);
    });

    test('memakai statusMessage dari Nuxt sebagai pesan', () async {
      adapter.onPost(
        '/api/auth/login',
        (s) => s.reply(401, {'statusCode': 401, 'statusMessage': 'Username atau password salah'}),
        data: Matchers.any,
      );
      await expectLater(
        api.post<Map<String, dynamic>>('/api/auth/login', body: {'username': 'x', 'password': 'y'}),
        throwsA(
          isA<ApiException>()
              .having((e) => e.message, 'message', 'Username atau password salah')
              .having((e) => e.isUnauthorized, 'isUnauthorized', true),
        ),
      );
    });

    test('pesan bawaan bila server tidak memberi pesan', () async {
      adapter.onGet('/api/dashboard', (s) => s.reply(403, null));
      await expectLater(
        api.get<Map<String, dynamic>>('/api/dashboard'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Anda tidak punya akses ke data ini.')),
      );
    });

    test('query kosong dibuang', () async {
      adapter.onGet('/api/custom-orders', (s) => s.reply(200, []), queryParameters: {'dateFrom': '2026-11-01'});
      final res = await api.get<List<dynamic>>(
        '/api/custom-orders',
        query: {'dateFrom': '2026-11-01', 'status': '', 'x': null},
      );
      expect(res, isEmpty);
    });

    test('ApiClient.create memanggil onUnauthorized untuk 401 di luar /api/auth', () async {
      var calls = 0;
      final real = ApiClient.create(baseUrl: 'http://ocn.test', cookieJar: CookieJar(), onUnauthorized: () => calls++);
      final a = DioAdapter(dio: real.dio);
      a.onGet('/api/dashboard', (s) => s.reply(401, {'statusMessage': 'Belum login'}));
      a.onGet('/api/auth/me', (s) => s.reply(401, {'statusMessage': 'Belum login'}));
      await expectLater(real.get<Object?>('/api/dashboard'), throwsA(isA<ApiException>()));
      await expectLater(real.get<Object?>('/api/auth/me'), throwsA(isA<ApiException>()));
      expect(calls, 1);
    });
  });

  group('model', () {
    test('DashboardData dari JSON server', () {
      final d = DashboardData.fromJson({
        'range': {'from': '2026-11-01', 'to': '2026-11-28'},
        'pl': {'netRevenue': 84250000, 'netProfit': 21430000, 'netProfitPercent': 25.4, 'totalCashOut': 31780000},
        'vsPrev': {'netRevenue': 12, 'netProfit': 4, 'totalCashOut': -6},
        'capital': {'estimatedCash': 46900000},
        'inventory': {'productsActive': 6, 'productsWaiting': 3, 'productsDone': 14},
        'topProducts': [
          {'productName': 'Klinik Sehat Waru', 'netRevenue': 3250000, 'margin': 1430000},
        ],
        'expensesByCategory': [
          {'name': 'Material', 'amount': 12400000, 'percent': 100, 'color': '#0f766e'},
        ],
        'lowMaterials': [
          {'name': 'Kabel UTP Cat6 outdoor', 'stockQuantity': 40, 'unit': 'm', 'stockStatus': 'low'},
          {'name': 'Konektor RJ45', 'stockQuantity': 0, 'unit': 'pcs', 'stockStatus': 'empty'},
        ],
        'lowPackaging': [
          {'name': 'Adaptor 12V 2A', 'stockQuantity': 3, 'unit': 'pcs'},
        ],
      });
      expect(d.from, DateTime(2026, 11, 1));
      expect(d.netRevenue, 84250000);
      expect(d.vsCashOut, -6);
      expect(d.projectsDone, 14);
      expect(d.topProjects.single.marginPercent, closeTo(44.0, 0.01));
      expect(d.expenseCategories.single.color, const Color(0xFF0F766E));
      expect(d.restock.map((r) => r.name), ['Konektor RJ45', 'Adaptor 12V 2A', 'Kabel UTP Cat6 outdoor']);
      expect(d.restock.first.empty, isTrue);
      expect(d.restock[1].detail, 'sisa 3 pcs');
    });

    test('DashboardData tahan field kosong', () {
      final d = DashboardData.fromJson(const {});
      expect(d.netRevenue, 0);
      expect(d.vsNetRevenue, isNull);
      expect(d.topProjects, isEmpty);
    });

    test('RabOrder & status lama dipetakan', () {
      final o = RabOrder.fromJson({
        'id': 7,
        'date': '2026-11-24',
        'title': 'Lobby & Parkir',
        'customerName': 'Hotel Tunjungan',
        'status': 'ready',
        'jobType': 'install',
        'totalSale': 26420000,
        'lines': [
          {'lineType': 'catalog', 'name': 'Kamera IP 4MP', 'quantity': 12},
          {'lineType': 'service', 'name': 'Jasa pasang', 'quantity': 12},
          {'lineType': 'catalog', 'name': 'NVR 16ch', 'quantity': 1},
          {'lineType': 'catalog', 'name': 'HDD 4TB', 'quantity': 2},
        ],
      });
      expect(o.status, RabStatus.sent);
      expect(o.jobType, JobType.install);
      expect(o.summary, '12 Kamera IP 4MP, 1 NVR 16ch, 2 item lain');
      expect(o.matches('tunjungan'), isTrue);
      expect(o.matches('parkir'), isTrue);
      expect(o.matches('gudang'), isFalse);
      expect(RabStatus.parse('cancelled'), RabStatus.lost);
      expect(RabStatus.parse(null), RabStatus.draft);
      expect(summarizeLines(const []), 'Belum ada item');
    });

    test('AppUser', () {
      final u = AppUser.fromJson({'id': 1, 'username': 'wayan', 'role': 'admin', 'technicianId': null});
      expect(u.isAdmin, isTrue);
      expect(u.initials, 'WA');
      expect(tech.roleLabel, 'Teknisi');
    });
  });

  group('navigasi', () {
    test('authRedirect', () {
      expect(authRedirect(const AsyncLoading(), '/'), '/splash');
      expect(authRedirect(const AsyncLoading(), '/splash'), isNull);
      expect(authRedirect(const AsyncData(null), '/rab'), '/login');
      expect(authRedirect(const AsyncData(null), '/login'), isNull);
      expect(authRedirect(AsyncError(ApiException('offline'), StackTrace.empty), '/splash'), '/login');
      expect(authRedirect(const AsyncData(admin), '/login'), '/');
      expect(authRedirect(const AsyncData(admin), '/rab'), isNull);
      expect(authRedirect(const AsyncData(tech), '/rab'), '/');
      expect(authRedirect(const AsyncData(tech), '/projects'), isNull);
      expect(authRedirect(const AsyncData(tech), '/projects/5'), isNull);
    });

    test('rail per peran & tujuan aktif', () {
      final menu = navMenuFor(admin);
      expect(menu.rail.map((d) => d.label), [
        'Beranda',
        'Kalender',
        'RAB',
        'Proyek',
        'Penjualan',
        'Stok',
        'Keuangan',
      ]);
      expect(
        {for (final g in menu.more) g.label: g.items.map((d) => d.label).toList()},
        {
          'Penawaran': ['Paket', 'Katalog'],
          'Teknis': ['Akses', 'Sistem', 'Server'],
          'Aplikasi': ['Pengaturan'],
        },
      );
      final tukang = navMenuFor(tech);
      expect(tukang.rail.map((d) => d.label), ['Beranda', 'Proyek saya', 'Upah', 'Pengaturan']);
      expect(tukang.more, isEmpty);
      final dests = menu.all;
      expect(activeDestination('/catalog', dests), '/catalog');
      expect(activeDestination('/subscriptions/3', dests), '/system-projects');
      expect(activeDestination('/', dests), '/');
      expect(activeDestination('/rab/12', dests), '/rab');
      expect(activeDestination('/settings', dests), '/settings');
    });
  });
}
