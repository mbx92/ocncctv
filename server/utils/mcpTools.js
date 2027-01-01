import * as z from 'zod'
import { useDb, schema } from '../db/index.js'
import { getSettings } from './settings.js'
import { mapStoredCatalogItem, searchCatalogItems } from './supplierCatalog.js'
import { normalizeProductStatus } from './projectStatus.js'
import { loadRabLookup, presentCatalogItem, resolveRabLines } from './mcpRab.js'
import { CONNECTION_CHECKS, checkConnections } from './mcpConnections.js'
import { assertNewDeposit, assertNewSystemProject, assertNewTermin, contractTerms, assertNotRecorded, purchaseBody, purchaseTotal, systemCostKindOf, systemProjectBody } from './mcpRecords.js'
import { SYSTEM_PROJECT_STAGE_VALUES } from '../../utils/systemQuote.js'
import { detailOf, matchesQuery, pageOf, pickFields } from './mcpFormat.js'
import { matchesCustomer } from '../../utils/customers.js'

// Daftar tool MCP. Tiap tool memanggil endpoint /api yang sama dengan halaman OCN
// (`api`), jadi validasi, RBAC, dan log aktivitas tidak ditulis ulang di sini.
// Tool dengan write: true hanya didaftarkan bila user memberi izin "Baca dan catat".

const id = (what) => z.number().int().positive().describe(`ID ${what}`)
const date = (what) => z.iso.date().describe(`${what}, format YYYY-MM-DD`)
const rupiah = (what) => z.number().int().min(0).max(2_000_000_000).describe(`${what}, rupiah bulat tanpa titik`)
const text = (max = 200) => z.string().trim().min(1).max(max)
const tetapCatat = z.boolean().default(false).describe('Isi true hanya bila sudah dipastikan bukan transaksi yang sama dengan catatan yang ditemukan')
const period = { dari: date('Tanggal awal').optional(), sampai: date('Tanggal akhir').optional() }
const search = { cari: z.string().trim().max(100).optional().describe('Kata kunci; semua kata harus cocok') }
const paging = {
  limit: z.number().int().min(1).max(100).default(25).describe('Jumlah baris maksimum'),
  offset: z.number().int().min(0).default(0).describe('Lewati sekian baris; pakai offset_berikutnya dari jawaban sebelumnya')
}
const range = ({ dari, sampai }) => ({ dateFrom: dari, dateTo: sampai })
const inPeriod = (value, { dari, sampai }) => (!dari || value >= dari) && (!sampai || value <= sampai)
const sum = (rows, key) => rows.reduce((total, r) => total + (Number(r[key]) || 0), 0)

const PROJECT_FIELDS = ['id', 'name', 'status', 'customerName', 'jobType', 'plannedStartDate', 'startedAt', 'completedAt', 'revenue', 'profit', 'downPaymentTotal', 'payment', 'rabId']
// Nama status lama yang masih ada di data.
const RAB_STATUS = { open: 'draft', ready: 'sent', delivered: 'deal', cancelled: 'lost' }
const RAB_FIELDS = ['id', 'date', 'customerName', 'title', 'status', 'jobType', 'totalSale', 'totalCost', 'margin', 'projectId']
const SALE_FIELDS = ['id', 'date', 'invoiceNumber', 'customerName', 'productName', 'productId', 'customOrderId', 'channel', 'grossRevenue', 'discountAmount', 'netRevenue', 'downPaymentAmount', 'dueAmount', 'paymentStatus', 'paymentMethod', 'paidAt', 'dueDate', 'notes']
const EXPENSE_FIELDS = ['id', 'date', 'category', 'categoryName', 'description', 'amount', 'productName', 'technicianName', 'systemProjectName', 'fromPurchase']
const SUBSCRIPTION_FIELDS = ['id', 'name', 'customerName', 'projectName', 'cycle', 'status', 'amount', 'cost', 'nextDueDate', 'openInvoice', 'scheduledChange', 'suspendedAt']
const SUB_INVOICE_FIELDS = ['id', 'number', 'customerName', 'status', 'total', 'issueDate', 'dueDate', 'paidAt', 'periodStart', 'periodEnd', 'overdue', 'subscriptions']

const CUSTOMER_FIELDS = ['id', 'name', 'contactName', 'phone', 'address', 'payerNames', 'notes', 'archivedAt', 'work', 'ongoing', 'waitingRab', 'paid', 'unpaid', 'waiting', 'firstDate', 'lastDate']
const pelangganId = id('pelanggan dari ocn_cari_pelanggan; lebih pasti daripada nama').optional()
const customerInput = {
  kontak: z.string().trim().max(200).optional().describe('Nama orang yang dihubungi'),
  whatsapp: z.string().trim().max(50).optional(),
  alamat: z.string().trim().max(500).optional(),
  pengirim_transfer: z.array(text()).max(20).optional().describe('Nama pengirim seperti di mutasi bank; mengganti daftar lama'),
  catatan: z.string().trim().max(5000).optional()
}
const customerBody = (a) => ({ name: a.nama, contactName: a.kontak, phone: a.whatsapp, address: a.alamat, payerNames: a.pengirim_transfer, notes: a.catatan, archived: a.arsip })
const LINK_INPUT = { rab: 'RAB', proyek: 'proyek CCTV', proyek_sistem: 'proyek sistem', langganan: 'langganan', jadwal: 'jadwal kalender' }

const systemProjectInput = {
  kontak: text(500).optional().describe('Telepon atau email klien'),
  alamat: text(500).optional(),
  pic: text(500).optional().describe('Nama penanggung jawab di pihak klien'),
  jenis: text(500).optional().describe('Jenis sistem, misalnya "Sistem informasi BUMDes"'),
  deskripsi: text(5000).optional(),
  perkiraan_nilai: rupiah('Perkiraan nilai sebelum ada kontrak').optional(),
  mulai: date('Tanggal mulai').optional(),
  target_serah_terima: date('Target serah terima').optional(),
  catatan: text(5000).optional()
}
const tahapSistem = z.enum(SYSTEM_PROJECT_STAGE_VALUES).describe('prospect, quote = penawaran, deal, development = dikerjakan, uat = uji coba klien, handover = serah terima, maintenance = pemeliharaan, lost = tidak jadi, cancelled = batal')
const terminInput = {
  nama: text(120).describe('Nama termin, misalnya "DP" atau "Termin 2"'),
  nominal: rupiah('Nilai termin').min(1),
  pemicu: text(200).optional().describe('Kapan ditagih, misalnya "Selesai UAT"'),
  jatuh_tempo: date('Jatuh tempo').optional()
}

const rabLine = z
  .strictObject({
    jenis: z.enum(['barang', 'jasa']).default('barang').describe('Untuk baris manual tanpa id: barang atau jasa'),
    katalog_id: id('barang dari ocn_cari_katalog').optional(),
    jasa_id: id('jasa dari ocn_daftar_jasa').optional(),
    produk_id: id('produk stok dari ocn_cek_stok (jenis produk)').optional(),
    nama: text().optional().describe('Wajib untuk baris manual tanpa id'),
    qty: z.number().int().positive().max(1_000_000).describe('Bilangan bulat. Kabel roll dari katalog dihitung per METER'),
    satuan: text(20).optional(),
    harga_modal: rupiah('Harga modal per satuan. Kosong = dari katalog/stok').optional(),
    harga_jual: rupiah('Harga jual per satuan. Kosong = dihitung dari margin di Pengaturan, atau tarif daftar jasa').optional()
  })
  .refine((l) => l.nama || l.katalog_id || l.jasa_id || l.produk_id, { message: 'Isi salah satu id, atau nama untuk baris manual' })

async function buildRabLines(input, api) {
  const lookup = await loadRabLookup(input, { db: useDb(), schema, api, mapCatalogItem: mapStoredCatalogItem })
  return resolveRabLines(input, lookup, await getSettings())
}

const REPORTS = {
  laba_rugi: (api, a) => api('/api/reports/summary', { query: range(a) }),
  neraca: (api, a) => api('/api/reports/balance', { query: { date: a.sampai } }),
  bulanan: (api, a) => api('/api/reports/monthly', { query: { months: a.jumlah_bulan } }),
  proyek: (api, a) => api('/api/reports/products', { query: range(a) }),
  channel: (api, a) => api('/api/reports/channels', { query: range(a) }),
  async pengeluaran(api, a) {
    const { entries: _entries, ...report } = await api('/api/reports/expenses', { query: range(a) })
    return report
  }
}

export const MCP_TOOLS = [
  {
    name: 'ocn_ringkasan',
    title: 'Ringkasan usaha',
    description: 'Kondisi usaha bulan berjalan: laba rugi, perbandingan dengan bulan lalu, pengeluaran per kategori, transaksi terbaru, stok menipis, dan estimasi kas. Mulai dari sini untuk pertanyaan umum. Untuk periode lain pakai ocn_laporan.',
    input: {},
    async run(_a, { api }) {
      const data = await api('/api/dashboard')
      // percent di sini hanya lebar batang grafik (relatif ke kategori terbesar), bukan porsi.
      return detailOf({ ...data, expensesByCategory: data.expensesByCategory.map(({ percent: _p, ...c }) => c) })
    }
  },
  {
    name: 'ocn_pengingat',
    title: 'Pengingat hari ini',
    description: 'Hal yang perlu diperhatikan sekarang: jadwal kemarin sampai besok, proyek yang akan mulai, invoice jatuh tempo, dan tagihan langganan.',
    input: {},
    run: async (_a, { api }) => detailOf(await api('/api/reminders'))
  },
  {
    name: 'ocn_laporan',
    title: 'Laporan keuangan',
    description: 'Laporan keuangan. laba_rugi: total pendapatan, HPP, biaya, laba. bulanan: tren per bulan. pengeluaran: total per kategori. proyek: pendapatan dan margin per proyek. channel: per saluran penjualan. neraca: aset, kewajiban, dan modal per tanggal sampai (default hari ini). Tanpa dari/sampai berarti sepanjang waktu.',
    input: {
      jenis: z.enum(Object.keys(REPORTS)),
      ...period,
      jumlah_bulan: z.number().int().min(1).max(36).default(12).describe('Hanya untuk jenis bulanan')
    },
    run: async (a, { api }) => detailOf(await REPORTS[a.jenis](api, a))
  },
  {
    name: 'ocn_posisi_modal',
    title: 'Posisi modal dan kas',
    description: 'Setoran dan penarikan modal, estimasi kas, piutang, dan nilai aset peralatan.',
    input: {},
    run: async (_a, { api }) => detailOf(await api('/api/capital'))
  },
  {
    name: 'ocn_cari_pelanggan',
    title: 'Cari pelanggan',
    description: 'Daftar pelanggan dengan kontak, pekerjaan, uang yang sudah dan belum dibayar. Kata kunci juga dicocokkan ke nomor WhatsApp dan nama pengirim transfer, jadi pakai ini untuk mengenali uang masuk di mutasi bank. Satu nama pengirim bisa milik lebih dari satu pelanggan: tanyakan ke user bila hasilnya lebih dari satu.',
    input: { ...search, ...paging },
    async run(a, { api }) {
      const { customers } = await api('/api/customers')
      return pageOf(customers.filter((c) => matchesCustomer(c, a.cari)).map((c) => pickFields(c, CUSTOMER_FIELDS)), a)
    }
  },
  {
    name: 'ocn_detail_pelanggan',
    title: 'Detail pelanggan',
    description: 'Data satu pelanggan dan riwayatnya: RAB, proyek, tagihan, langganan, dan akses perangkat (tanpa password).',
    input: { id: id('pelanggan dari ocn_cari_pelanggan') },
    async run(a, { api }) {
      const { history, ...c } = await api(`/api/customers/${a.id}`)
      return detailOf({ ...pickFields(c, CUSTOMER_FIELDS), history: history.map(({ type, date: tanggal, title, tag, amount, to }) => ({ type, date: tanggal, title, status: tag, amount, halaman: to })) })
    }
  },
  {
    name: 'ocn_cari_proyek',
    title: 'Cari proyek',
    description: 'Daftar proyek CCTV dan jaringan dengan nilai, laba, DP, dan status pembayaran. Untuk proyek aplikasi/software pakai ocn_cari_proyek_sistem.',
    input: {
      ...search,
      status: z.enum(['waiting', 'pending', 'in_progress', 'done']).optional().describe('waiting = menunggu, in_progress = berjalan, done = selesai'),
      pembayaran: z.enum(['none', 'dp', 'unpaid', 'overdue', 'paid']).optional().describe('none = belum ditagih, unpaid = belum lunas, overdue = lewat jatuh tempo'),
      ...paging
    },
    async run(a, { api }) {
      const rows = (await api('/api/products'))
        .map((p) => ({ ...pickFields(p, PROJECT_FIELDS), status: normalizeProductStatus(p.status) }))
        .filter((p) => (!a.status || p.status === a.status) && (!a.pembayaran || p.payment.status === a.pembayaran) && matchesQuery(p, a.cari, ['name', 'customerName']))
        .sort((x, y) => y.id - x.id)
      return pageOf(rows, a)
    }
  },
  {
    name: 'ocn_detail_proyek',
    title: 'Detail proyek',
    description: 'Rincian satu proyek CCTV/jaringan: baris RAB, item tambahan, upah teknisi, pemakaian perlengkapan, pengeluaran, DP, dan ringkasan laba.',
    input: { id: id('proyek dari ocn_cari_proyek') },
    async run(a, { api }) {
      const { images: _i, recipes: _r, packaging: _p, breakdown: _b, materialLines: _m, packagingLines: _l, hpp: _h, ...project } = await api(`/api/products/${a.id}`)
      return detailOf({ ...project, status: normalizeProductStatus(project.status) })
    }
  },
  {
    name: 'ocn_cari_rab',
    title: 'Cari RAB',
    description: 'Daftar RAB / penawaran CCTV dan jaringan beserta total jual, modal, dan margin.',
    input: {
      ...search,
      status: z.enum(['draft', 'sent', 'deal', 'lost']).optional().describe('sent = sudah dikirim, lost = tidak jadi'),
      ...period,
      ...paging
    },
    async run(a, { api }) {
      const rows = (await api('/api/custom-orders', { query: range(a) })).map((r) => ({ ...pickFields(r, RAB_FIELDS), status: RAB_STATUS[r.status] || r.status }))
      return pageOf(rows.filter((r) => (!a.status || r.status === a.status) && matchesQuery(r, a.cari, ['title', 'customerName'])), a)
    }
  },
  {
    name: 'ocn_detail_rab',
    title: 'Detail RAB',
    description: 'Isi satu RAB lengkap dengan semua baris barang dan jasa, harga modal, dan harga jual.',
    input: { id: id('RAB dari ocn_cari_rab') },
    run: async (a, { api }) => detailOf(await api(`/api/custom-orders/${a.id}`))
  },
  {
    name: 'ocn_cari_katalog',
    title: 'Cari barang di katalog supplier',
    description: 'Cari barang CCTV/jaringan di katalog supplier. Memberi harga modal dan harga jual saran per satuan RAB (kabel roll per meter). Kata kunci dicocokkan apa adanya, jadi pakai kata pendek seperti "dome 2mp" atau kode barang. Pakai katalog_id untuk ocn_buat_rab.',
    input: { cari: z.string().trim().min(2).max(100).describe('Bagian dari nama, kode, atau kategori'), ...paging },
    async run(a) {
      const [res, settings] = await Promise.all([
        searchCatalogItems(useDb(), { q: a.cari, limit: a.limit, offset: a.offset }),
        getSettings()
      ])
      return pageOf(res.items.map((i) => presentCatalogItem(i, settings)), { ...a, total: res.total, sliced: true })
    }
  },
  {
    name: 'ocn_daftar_jasa',
    title: 'Daftar tarif jasa',
    description: 'Tarif jasa baku (pasang kamera, tarik kabel, dll.) untuk baris jasa di RAB.',
    input: { ...search, ...paging },
    run: async (a, { api }) => pageOf((await api('/api/services')).filter((s) => matchesQuery(s, a.cari, ['name', 'notes'])), a)
  },
  {
    name: 'ocn_cek_stok',
    title: 'Cek stok',
    description: 'Stok gudang. perlengkapan: bahan habis pakai dan alat bantu. produk: barang untuk dijual / dipasang.',
    input: {
      jenis: z.enum(['perlengkapan', 'produk']),
      ...search,
      hanya_menipis: z.boolean().default(false).describe('Hanya untuk perlengkapan: tampilkan yang menipis atau habis'),
      ...paging
    },
    async run(a, { api }) {
      const supplies = a.jenis === 'perlengkapan'
      const rows = (await api(supplies ? '/api/materials' : '/api/packaging')).filter(
        (r) => matchesQuery(r, a.cari, ['name', 'supplier']) && (!supplies || !a.hanya_menipis || r.stockStatus !== 'ok')
      )
      return pageOf(rows, a)
    }
  },
  {
    name: 'ocn_cari_penjualan',
    title: 'Cari penjualan dan invoice',
    description: 'Daftar penjualan/invoice proyek CCTV: nilai bersih, sisa tagihan (dueAmount), dan jatuh tempo. Pakai status unpaid untuk melihat piutang.',
    input: { ...search, status: z.enum(['paid', 'unpaid']).optional(), ...period, ...paging },
    async run(a, { api }) {
      const rows = (await api('/api/sales', { query: { ...range(a), paymentStatus: a.status } }))
        .map((r) => ({ ...pickFields(r, SALE_FIELDS), dueAmount: r.paymentStatus === 'paid' ? 0 : r.dueAmount }))
        .filter((r) => matchesQuery(r, a.cari, ['productName', 'customerName', 'invoiceNumber']))
      const unpaid = rows.filter((r) => r.paymentStatus === 'unpaid')
      return pageOf(rows, { ...a, extra: { total_bersih: sum(rows, 'netRevenue'), total_belum_dibayar: sum(unpaid, 'dueAmount') } })
    }
  },
  {
    name: 'ocn_cari_pengeluaran',
    title: 'Cari pengeluaran',
    description: 'Daftar pengeluaran beserta jumlah totalnya. fromPurchase = dibuat otomatis dari pembelian supplier.',
    input: {
      ...search,
      kategori: text(60).optional().describe('key kategori dari ocn_kategori_pengeluaran'),
      proyek_id: id('proyek CCTV').optional(),
      proyek_sistem_id: id('proyek sistem').optional(),
      ...period,
      ...paging
    },
    async run(a, { api }) {
      const query = { ...range(a), category: a.kategori, productId: a.proyek_id, systemProjectId: a.proyek_sistem_id }
      const rows = (await api('/api/expenses', { query }))
        .map((r) => pickFields(r, EXPENSE_FIELDS))
        .filter((r) => matchesQuery(r, a.cari, ['description', 'categoryName', 'productName', 'technicianName']))
      return pageOf(rows, { ...a, extra: { total_nominal: sum(rows, 'amount') } })
    }
  },
  {
    name: 'ocn_kategori_pengeluaran',
    title: 'Kategori pengeluaran',
    description: 'Daftar kategori pengeluaran. Kolom key dipakai saat mencatat atau mencari pengeluaran.',
    input: {},
    run: async (_a, { api }) => (await api('/api/expense-categories')).map((c) => pickFields(c, ['key', 'name']))
  },
  {
    name: 'ocn_cari_pembelian',
    title: 'Cari pembelian supplier',
    description: 'Riwayat pembelian ke supplier beserta barang yang dibeli. baris_id dipakai di ocn_koreksi_harga_pembelian.',
    input: { ...search, ...period, ...paging },
    async run(a, { api }) {
      const rows = (await api('/api/purchases'))
        .map(({ lines, ...p }) => ({
          ...pickFields(p, ['id', 'date', 'supplier', 'totalAmount', 'shippingFee', 'platformFee', 'projectName', 'notes']),
          barang: lines.map((l) => ({ baris_id: l.id, nama: l.itemName, qty: l.quantity, satuan: l.unit, harga: l.unitPrice }))
        }))
        .filter((p) => inPeriod(p.date, a) && matchesQuery({ ...p, isi: p.barang.map((b) => b.nama).join(' ') }, a.cari, ['supplier', 'projectName', 'notes', 'isi']))
      return pageOf(rows, { ...a, extra: { total_nominal: sum(rows, 'totalAmount') } })
    }
  },
  {
    name: 'ocn_lihat_jadwal',
    title: 'Lihat jadwal',
    description: 'Jadwal kalender: cek lokasi (survey), meeting, follow-up. Proyek yang dijadwalkan mulai ada di ocn_cari_proyek (plannedStartDate).',
    input: { ...search, ...period, ...paging },
    run: async (a, { api }) =>
      pageOf((await api('/api/calendar-events', { query: range(a) })).filter((e) => matchesQuery(e, a.cari, ['title', 'customerName', 'notes'])), a)
  },
  {
    name: 'ocn_daftar_teknisi',
    title: 'Daftar teknisi',
    description: 'Nama dan ID teknisi, untuk mencatat pengeluaran upah.',
    input: {},
    run: async (_a, { api }) => detailOf(await api('/api/technicians'))
  },
  {
    name: 'ocn_cari_langganan',
    title: 'Cari langganan',
    description: 'Langganan berulang klien (hosting, maintenance): tarif, jatuh tempo berikutnya, dan invoice yang belum dibayar.',
    input: { ...search, status: text(20).optional().describe('Misalnya active atau ended'), ...paging },
    async run(a, { api }) {
      const rows = (await api('/api/subscriptions'))
        .map((s) => pickFields(s, SUBSCRIPTION_FIELDS))
        .filter((s) => (!a.status || s.status === a.status) && matchesQuery(s, a.cari, ['name', 'customerName', 'projectName']))
      return pageOf(rows, a)
    }
  },
  {
    name: 'ocn_tagihan_langganan',
    title: 'Tagihan langganan',
    description: 'Invoice langganan beserta status bayar dan keterlambatan.',
    input: { ...search, status: z.enum(['unpaid', 'paid', 'void']).optional(), ...paging },
    async run(a, { api }) {
      const rows = (await api('/api/subscription-invoices', { query: { status: a.status } }))
        .map((r) => pickFields(r, SUB_INVOICE_FIELDS))
        .filter((r) => matchesQuery(r, a.cari, ['number', 'customerName']))
      return pageOf(rows, a)
    }
  },
  {
    name: 'ocn_cari_proyek_sistem',
    title: 'Cari proyek sistem',
    description: 'Daftar proyek pembuatan aplikasi/software: tahap, penawaran terakhir, nilai kontrak, pembayaran termin, dan langkah berikutnya.',
    input: {
      ...search,
      tahap: z.enum(schema.systemProjectStageEnum.enumValues).optional(),
      ...paging
    },
    async run(a, { api }) {
      const rows = (await api('/api/system-projects')).filter((p) => (!a.tahap || p.stage === a.tahap) && matchesQuery(p, a.cari, ['name', 'customerName', 'kind']))
      return pageOf(rows, a)
    }
  },
  {
    name: 'ocn_detail_proyek_sistem',
    title: 'Detail proyek sistem',
    description: 'Rincian satu proyek sistem: termin pembayaran, modul dan progres, change request, pengeluaran, penawaran, langganan, dan aktivitas terakhir.',
    input: { id: id('proyek sistem dari ocn_cari_proyek_sistem') },
    run: async (a, { api }) => detailOf(await api(`/api/system-projects/${a.id}`))
  },
  {
    name: 'ocn_periksa_koneksi',
    title: 'Periksa koneksi layanan',
    description: 'Tes koneksi OCN ke layanan lain: coolify (panel dan token), traefik (server klien yang mengambil daftar blokir), minio (penyimpanan file), erp (sinkron proyek), katalog (waktu sinkron terakhir). Hanya membaca. Coolify, traefik, dan erp khusus admin.',
    external: true,
    input: {
      layanan: z.array(z.enum(Object.keys(CONNECTION_CHECKS))).min(1).optional().describe('Kosong = periksa semua')
    },
    run: async (a, { api }) => detailOf(await checkConnections(api, [...new Set(a.layanan || Object.keys(CONNECTION_CHECKS))]))
  },
  {
    name: 'ocn_aplikasi_coolify',
    title: 'Status aplikasi di Coolify',
    description: 'Daftar aplikasi di Coolify dengan status langsung (mis. running:healthy, exited) dan domainnya. linked = terhubung ke langganan OCN. Khusus admin.',
    external: true,
    input: { ...search, hanya_bermasalah: z.boolean().default(false).describe('Hanya yang statusnya bukan running atau unhealthy'), ...paging },
    async run(a, { api }) {
      const healthy = (s) => /^running/.test(s || '') && !/unhealthy/.test(s)
      const rows = (await api('/api/coolify/applications'))
        .map((r) => pickFields(r, ['uuid', 'name', 'domain', 'status', 'linked']))
        .filter((r) => (!a.hanya_bermasalah || !healthy(r.status)) && matchesQuery(r, a.cari, ['name', 'domain']))
      return pageOf(rows, a)
    }
  },
  {
    name: 'ocn_layanan_langganan',
    title: 'Layanan satu langganan',
    description: 'Status blokir dan aplikasi milik satu langganan, termasuk status langsung dari Coolify, server Traefik, dan riwayat penangguhan.',
    external: true,
    input: { id: id('langganan dari ocn_cari_langganan') },
    run: async (a, { api }) => detailOf(await api(`/api/subscriptions/${a.id}/service`, { query: { live: 1 } }))
  },

  // ---------- Mencatat ----------
  {
    name: 'ocn_catat_pengeluaran',
    title: 'Catat pengeluaran',
    description: 'Catat satu pengeluaran. Langsung mengurangi estimasi kas dan masuk laporan. Cek dulu key kategori lewat ocn_kategori_pengeluaran. Untuk barang stok dari supplier pakai ocn_catat_pembelian. Ditolak bila nominal yang sama sudah tercatat dalam 3 hari sebelum atau sesudahnya.',
    write: true,
    input: {
      tanggal: date('Tanggal pengeluaran'),
      kategori: text(60).describe('key kategori'),
      keterangan: text(500),
      nominal: rupiah('Jumlah').min(1),
      proyek_id: id('proyek CCTV terkait').optional(),
      proyek_sistem_id: id('proyek sistem terkait').optional(),
      teknisi_id: id('teknisi, untuk upah').optional(),
      tetap_catat: tetapCatat
    },
    async run(a, { api }) {
      // Tanpa cek ini, id yang salah hanya memunculkan galat database.
      if (a.proyek_id) await api(`/api/products/${a.proyek_id}`)
      if (a.proyek_sistem_id) await api(`/api/system-projects/${a.proyek_sistem_id}`)
      await assertNotRecorded(api, a)
      const row = await api('/api/expenses', {
        method: 'POST',
        body: {
          date: a.tanggal,
          category: a.kategori,
          description: a.keterangan,
          amount: a.nominal,
          relatedProductId: a.proyek_id,
          systemProjectId: a.proyek_sistem_id,
          systemCostKind: systemCostKindOf(a.kategori, a.proyek_sistem_id),
          technicianId: a.teknisi_id
        }
      })
      return detailOf(row)
    }
  },
  {
    name: 'ocn_ubah_pengeluaran',
    title: 'Ubah pengeluaran',
    description: 'Betulkan pengeluaran yang salah catat. Hanya kolom yang diisi yang berubah. Pengeluaran dari pembelian (fromPurchase) dikoreksi lewat ocn_koreksi_harga_pembelian.',
    write: true,
    overwrites: true,
    input: {
      id: id('pengeluaran dari ocn_cari_pengeluaran'),
      tanggal: date('Tanggal pengeluaran').optional(),
      kategori: text(60).optional().describe('key kategori'),
      keterangan: text(500).optional(),
      nominal: rupiah('Jumlah').min(1).optional(),
      proyek_id: id('proyek CCTV terkait').nullable().optional().describe('ID proyek CCTV terkait; null = lepas dari proyek'),
      proyek_sistem_id: id('proyek sistem terkait').nullable().optional().describe('ID proyek sistem terkait; null = lepas dari proyek'),
      teknisi_id: id('teknisi').nullable().optional().describe('ID teknisi, untuk upah; null = kosongkan')
    },
    async run({ id: expenseId, ...a }, { api }) {
      const old = (await api('/api/expenses')).find((r) => r.id === expenseId)
      if (!old) throw createError({ statusCode: 404, statusMessage: 'Pengeluaran tidak ditemukan' })
      if (old.fromPurchase) {
        throw createError({ statusCode: 409, statusMessage: 'Pengeluaran ini dari pembelian supplier. Koreksi lewat ocn_koreksi_harga_pembelian atau halaman Pembelian.' })
      }
      if (a.proyek_id) await api(`/api/products/${a.proyek_id}`)
      if (a.proyek_sistem_id) await api(`/api/system-projects/${a.proyek_sistem_id}`)
      const pick = (value, current) => (value === undefined ? current : value)
      const body = {
        date: pick(a.tanggal, old.date),
        category: pick(a.kategori, old.category),
        description: pick(a.keterangan, old.description),
        amount: pick(a.nominal, old.amount),
        relatedProductId: pick(a.proyek_id, old.relatedProductId),
        systemProjectId: pick(a.proyek_sistem_id, old.systemProjectId),
        technicianId: pick(a.teknisi_id, old.technicianId)
      }
      // Jenis biaya lama (mis. pemeliharaan) dipertahankan kecuali kategori atau proyeknya berubah.
      if (body.category !== old.category || body.systemProjectId !== old.systemProjectId) {
        body.systemCostKind = systemCostKindOf(body.category, body.systemProjectId)
      }
      return detailOf(await api(`/api/expenses/${expenseId}`, { method: 'PUT', body }))
    }
  },
  {
    name: 'ocn_catat_setoran_modal',
    title: 'Catat setoran modal',
    description: 'Catat uang pribadi pemilik yang masuk ke usaha. Menambah modal dan estimasi kas, tidak dihitung sebagai omzet atau laba. Bukan untuk pembayaran dari pelanggan. Penarikan pribadi dicatat sebagai pengeluaran pribadi, bukan di sini. Ditolak bila setoran bernominal sama sudah tercatat dalam 3 hari sebelum atau sesudahnya.',
    write: true,
    input: {
      tanggal: date('Tanggal uang masuk'),
      nominal: rupiah('Jumlah setoran').min(1),
      catatan: text(500).describe('Asal uang, misalnya "Dari rekening sendiri"'),
      tetap_catat: tetapCatat
    },
    async run(a, { api }) {
      await assertNewDeposit(api, a)
      return detailOf(await api('/api/capital', { method: 'POST', body: { type: 'deposit', date: a.tanggal, amount: a.nominal, notes: a.catatan } }))
    }
  },
  {
    name: 'ocn_catat_pembelian',
    title: 'Catat pembelian supplier',
    description: 'Catat pembelian barang ke supplier: masuk riwayat Pembelian, menambah stok, dan otomatis membuat pengeluarannya (jangan dicatat lagi lewat ocn_catat_pengeluaran). Barang harus sudah ada di ocn_cek_stok. qty dan harga per satuan BELI (mis. per roll atau pack), bukan per meter/pcs. Pakai harga yang benar-benar dibayar. Ditolak bila total yang sama sudah tercatat dalam 3 hari sebelum atau sesudahnya.',
    write: true,
    input: {
      tanggal: date('Tanggal pembelian'),
      supplier: text(),
      barang: z
        .array(
          z.strictObject({
            produk_id: id('dari ocn_cek_stok jenis produk').optional(),
            perlengkapan_id: id('dari ocn_cek_stok jenis perlengkapan').optional(),
            qty: z.number().int().positive().max(1_000_000).describe('Jumlah dalam satuan beli (purchaseUnit bila ada)'),
            harga: rupiah('Harga per satuan beli'),
            qty_masuk_stok: z.number().int().min(0).max(1_000_000).optional().describe('Bagian qty yang masuk gudang. Kosong = semua, atau 0 untuk barang satuan bila proyek_id diisi (langsung terpakai di proyek)')
          })
        )
        .min(1)
        .max(100),
      ongkir: rupiah('Ongkos kirim').default(0),
      biaya_platform: rupiah('Biaya layanan marketplace').default(0),
      proyek_id: id('proyek CCTV yang memakai barang ini').optional(),
      kategori: text(60).optional().describe('key kategori pengeluaran. Kosong = mengikuti jenis barang'),
      catatan: text(500).optional(),
      tetap_catat: tetapCatat
    },
    async run(a, { api }) {
      const [packaging, materials] = await Promise.all([api('/api/packaging'), api('/api/materials')])
      const body = purchaseBody(a, { packaging, materials })
      await assertNotRecorded(api, { ...a, nominal: purchaseTotal(body) })
      return detailOf(await api('/api/purchases', { method: 'POST', body }))
    }
  },
  {
    name: 'ocn_koreksi_harga_pembelian',
    title: 'Koreksi harga pembelian',
    description: 'Betulkan harga, ongkir, atau biaya platform pembelian yang berbeda dari yang dibayar. Total dan pengeluarannya ikut berubah; qty dan stok tidak disentuh. Hanya yang diisi yang berubah.',
    write: true,
    overwrites: true,
    input: {
      id: id('pembelian dari ocn_cari_pembelian'),
      baris: z.array(z.strictObject({ baris_id: id('baris dari ocn_cari_pembelian'), harga: rupiah('Harga per satuan beli yang benar') })).max(100).default([]),
      ongkir: rupiah('Ongkos kirim').optional(),
      biaya_platform: rupiah('Biaya layanan marketplace').optional()
    },
    async run(a, { api }) {
      const body = { lines: a.baris.map((l) => ({ lineId: l.baris_id, unitPrice: l.harga })), shippingFee: a.ongkir, platformFee: a.biaya_platform }
      return detailOf(await api(`/api/purchases/${a.id}/prices`, { method: 'PUT', body }))
    }
  },
  {
    name: 'ocn_buat_proyek_sistem',
    title: 'Buat proyek sistem',
    description: 'Tambah proyek sistem (software). Setelah itu isi nilai kontrak dan terminnya dengan ocn_buat_kontrak_sistem, atau ocn_buat_termin bila nilai kontrak belum ada. Nama dan klien yang sama dengan proyek lain ditolak. Untuk proyek CCTV/jaringan pakai ocn_buat_rab.',
    write: true,
    input: { nama: text(), klien: text(), tahap: tahapSistem.default('prospect'), ...systemProjectInput },
    async run(a, { api }) {
      assertNewSystemProject(await api('/api/system-projects'), a)
      return detailOf(await api('/api/system-projects', { method: 'POST', body: systemProjectBody(a) }))
    }
  },
  {
    name: 'ocn_ubah_proyek_sistem',
    title: 'Ubah proyek sistem',
    description: 'Ubah data atau pindahkan tahap proyek sistem. Hanya yang diisi yang berubah.',
    write: true,
    overwrites: true,
    input: {
      id: id('proyek sistem dari ocn_cari_proyek_sistem'),
      nama: text().optional(),
      klien: text().optional(),
      tahap: tahapSistem.optional(),
      ...systemProjectInput,
      tanggal_serah_terima: date('Tanggal serah terima sebenarnya').optional()
    },
    run: async (a, { api }) => detailOf(await api(`/api/system-projects/${a.id}`, { method: 'PUT', body: systemProjectBody(a) }))
  },
  {
    name: 'ocn_buat_kontrak_sistem',
    title: 'Buat kontrak proyek sistem',
    description: 'Isi nilai kontrak proyek sistem yang sudah disepakati beserta semua terminnya, supaya nilai, sisa tagihan, dan persen terbayar tampil. Membuat penawaran satu baris berstatus disetujui lalu kontraknya; proyek pindah ke tahap dikerjakan bila belum. Jumlah termin harus sama dengan nilai kontrak. Hanya untuk proyek yang belum punya penawaran dan termin; selain itu buat kontrak di aplikasi.',
    write: true,
    input: {
      proyek_sistem_id: id('proyek sistem'),
      nilai_kontrak: rupiah('Nilai kontrak').min(1),
      termin: z.array(z.strictObject(terminInput)).min(1).max(24),
      uraian: text().optional().describe('Nama pekerjaan di penawaran; kosong = nama proyek'),
      nomor_kontrak: text(500).optional().describe('Kosong = dibuat otomatis'),
      mulai: date('Tanggal mulai. Kosong = tanggal mulai proyek, atau hari ini').optional(),
      target_serah_terima: date('Target serah terima').optional()
    },
    async run(a, { api }) {
      const path = `/api/system-projects/${a.proyek_sistem_id}`
      const project = await api(path)
      const terms = contractTerms(project, a)
      const quote = await api(`${path}/quotes`, { method: 'POST', body: {} })
      const quotePath = `/api/system-quotes/${quote.id}`
      await api(quotePath, { method: 'PUT', body: { validUntil: quote.validUntil, fixedItems: [{ name: a.uraian || project.name, amount: a.nilai_kontrak }], terms } })
      await api(`${quotePath}/status`, { method: 'POST', body: { status: 'sent' } })
      await api(`${quotePath}/status`, { method: 'POST', body: { status: 'approved' } })
      await api(`${path}/contract`, { method: 'POST', body: { contractNumber: a.nomor_kontrak, startedAt: a.mulai, targetHandoverAt: a.target_serah_terima } })
      // Termin kontrak dihitung dari persen (2 desimal); samakan dengan nominal yang diminta.
      const { execution } = await api(path)
      for (const [i, payment] of execution.payments.entries()) {
        const { label, trigger, amount, dueDate } = terms[i]
        if (payment.amount !== amount || dueDate) await api(`/api/system-payments/${payment.id}`, { method: 'PUT', body: { label, trigger, amount, dueDate } })
      }
      const done = await api(path)
      return detailOf({ id: done.id, name: done.name, stage: done.stage, contractNumber: done.contractNumber, startedAt: done.startedAt, summary: done.execution.summary, payments: done.execution.payments })
    }
  },
  {
    name: 'ocn_buat_termin',
    title: 'Buat termin proyek sistem',
    description: 'Tambah satu termin ke proyek sistem, misalnya uang yang masuk sebelum nilai kontrak dicatat atau tagihan di luar kontrak. Tidak mengubah nilai kontrak. Nama termin harus berbeda dari yang sudah ada. Setelah uangnya masuk, catat dengan ocn_catat_bayar_termin.',
    write: true,
    input: { proyek_sistem_id: id('proyek sistem'), ...terminInput },
    async run(a, { api }) {
      const path = `/api/system-projects/${a.proyek_sistem_id}`
      assertNewTermin((await api(path)).execution.payments, a.nama)
      return detailOf(await api(`${path}/payments`, { method: 'POST', body: { label: a.nama, amount: a.nominal, trigger: a.pemicu, dueDate: a.jatuh_tempo } }))
    }
  },
  {
    name: 'ocn_catat_bayar_termin',
    title: 'Catat pembayaran termin proyek sistem',
    description: 'Tandai satu termin proyek sistem lunas saat uangnya masuk. Menerbitkan kwitansi, dan invoice bila belum ada. Nominal harus sama dengan nilai termin; bila berbeda, termin perlu disesuaikan dulu di aplikasi.',
    write: true,
    overwrites: true,
    input: {
      proyek_sistem_id: id('proyek sistem'),
      termin_id: id('termin, dari payments di ocn_detail_proyek_sistem'),
      nominal: rupiah('Uang yang diterima').min(1),
      tanggal_bayar: date('Tanggal uang diterima'),
      metode: z.enum(['cash', 'transfer', 'other']).default('transfer')
    },
    async run(a, { api }) {
      const project = await api(`/api/system-projects/${a.proyek_sistem_id}`)
      const payment = project.execution.payments.find((p) => p.id === a.termin_id)
      if (!payment) throw createError({ statusCode: 404, statusMessage: 'Termin tidak ditemukan di proyek ini' })
      if (payment.amount !== a.nominal) {
        throw createError({ statusCode: 409, statusMessage: `Nilai termin "${payment.label}" Rp ${payment.amount.toLocaleString('id-ID')}, bukan Rp ${a.nominal.toLocaleString('id-ID')}` })
      }
      return detailOf(await api(`/api/system-payments/${a.termin_id}/pay`, { method: 'POST', body: { date: a.tanggal_bayar, method: a.metode } }))
    }
  },
  {
    name: 'ocn_tambah_pelanggan',
    title: 'Tambah pelanggan',
    description: 'Tambah pelanggan baru. Cari dulu di ocn_cari_pelanggan; nama yang sama ditolak. Pekerjaan lama yang namanya sama persis langsung terhubung, sisanya lewat ocn_hubungkan_pelanggan.',
    write: true,
    input: { nama: text().describe('Nama orang atau usaha'), ...customerInput },
    run: async (a, { api }) => detailOf(pickFields(await api('/api/customers', { method: 'POST', body: customerBody(a) }), CUSTOMER_FIELDS))
  },
  {
    name: 'ocn_ubah_pelanggan',
    title: 'Ubah pelanggan',
    description: 'Ubah data pelanggan. Hanya kolom yang diisi yang berubah; teks kosong mengosongkan. Nama di RAB, invoice, dan kwitansi yang sudah ada tidak ikut berubah.',
    write: true,
    overwrites: true,
    input: { id: id('pelanggan'), nama: text().optional(), ...customerInput, arsip: z.boolean().optional().describe('true = arsipkan, false = aktifkan lagi') },
    run: async (a, { api }) => detailOf(pickFields(await api(`/api/customers/${a.id}`, { method: 'PUT', body: customerBody(a) }), CUSTOMER_FIELDS))
  },
  {
    name: 'ocn_hubungkan_pelanggan',
    title: 'Hubungkan pekerjaan ke pelanggan',
    description: 'Hubungkan pekerjaan lama ke satu pelanggan. RAB dan proyeknya, langganan proyek sistem, serta jadwalnya ikut terhubung. Invoice, kwitansi, dan akses mengikuti proyeknya. Nama di dokumen tidak berubah. Khusus admin.',
    write: true,
    overwrites: true,
    input: {
      id: id('pelanggan'),
      ...Object.fromEntries(Object.entries(LINK_INPUT).map(([key, what]) => [key, z.array(z.number().int().positive()).max(200).optional().describe(`ID ${what}`)]))
    },
    async run(a, { api }) {
      const records = Object.keys(LINK_INPUT).flatMap((type) => (a[type] || []).map((recordId) => ({ type, id: recordId })))
      return detailOf(await api(`/api/customers/${a.id}/link`, { method: 'POST', body: { records } }))
    }
  },
  {
    name: 'ocn_buat_jadwal',
    title: 'Buat jadwal',
    description: 'Tambah jadwal ke kalender OCN. Pengingat dikirim ke perangkat yang mengaktifkan notifikasi.',
    write: true,
    input: {
      tanggal: date('Tanggal'),
      jam: z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/).optional().describe('HH:mm, waktu setempat'),
      jenis: z.enum(['survey', 'meeting', 'followup', 'other']).default('survey').describe('survey = cek lokasi'),
      judul: text(),
      pelanggan: text().optional().describe('Nama yang belum ada di daftar dibuatkan pelanggan baru'),
      pelanggan_id: pelangganId,
      catatan: text(2000).optional()
    },
    run: async (a, { api }) =>
      detailOf(
        await api('/api/calendar-events', {
          method: 'POST',
          body: { date: a.tanggal, time: a.jam, kind: a.jenis, title: a.judul, customerId: a.pelanggan_id, customerName: a.pelanggan, notes: a.catatan }
        })
      )
  },
  {
    name: 'ocn_jadwalkan_proyek',
    title: 'Jadwalkan mulai proyek',
    description: 'Atur tanggal rencana mulai proyek CCTV yang berstatus menunggu atau pending.',
    write: true,
    overwrites: true,
    input: { id: id('proyek'), tanggal: date('Rencana mulai') },
    run: async (a, { api }) =>
      detailOf(pickFields(await api(`/api/products/${a.id}/schedule`, { method: 'PUT', body: { plannedStartDate: a.tanggal } }), ['id', 'name', 'status', 'plannedStartDate']))
  },
  {
    name: 'ocn_buat_rab',
    title: 'Buat RAB',
    description: 'Buat RAB baru berstatus draft. Cari dulu barang di ocn_cari_katalog dan jasa di ocn_daftar_jasa supaya harga mengikuti data OCN. Total otomatis ditambah biaya lot perlengkapan kecil (lot_perlengkapan). Panggilan ulang membuat RAB ganda.',
    write: true,
    input: {
      tanggal: date('Tanggal RAB'),
      pelanggan: text().optional().describe('Wajib bila pelanggan_id kosong. Nama yang belum ada di daftar dibuatkan pelanggan baru, jadi cari dulu di ocn_cari_pelanggan'),
      pelanggan_id: pelangganId,
      judul: text().describe('Nama pekerjaan, misalnya "Pasang 4 CCTV rumah"'),
      tipe: z.enum(['install', 'maintenance']).describe('install = pasang baru'),
      catatan: text(2000).optional(),
      lot_perlengkapan: rupiah('Harga jual lot perlengkapan kecil (bawaan 50000, isi 0 bila tidak ada)').optional(),
      baris: z.array(rabLine).max(100).default([])
    },
    async run(a, { api }) {
      const body = { date: a.tanggal, customerId: a.pelanggan_id, customerName: a.pelanggan, title: a.judul, jobType: a.tipe, notes: a.catatan, lines: await buildRabLines(a.baris, api) }
      if (a.lot_perlengkapan != null) body.consumableLotSale = a.lot_perlengkapan
      const { id: rabId } = await api('/api/custom-orders', { method: 'POST', body })
      return { ...detailOf(await api(`/api/custom-orders/${rabId}`)), halaman: `/rab/${rabId}` }
    }
  },
  {
    name: 'ocn_ubah_rab',
    title: 'Ubah RAB',
    description: 'Ubah RAB yang masih draft atau terkirim. Hanya kolom yang diisi yang berubah. tambah_baris menambah di belakang; ganti_semua_baris menghapus baris lama, jadi baca ocn_detail_rab dulu. RAB deal / tidak deal terkunci.',
    write: true,
    overwrites: true,
    input: {
      id: id('RAB'),
      tanggal: date('Tanggal RAB').optional(),
      pelanggan: text().optional(),
      pelanggan_id: pelangganId,
      judul: text().optional(),
      tipe: z.enum(['install', 'maintenance']).optional(),
      catatan: text(2000).optional(),
      lot_perlengkapan: rupiah('Harga jual lot perlengkapan kecil').optional(),
      tambah_baris: z.array(rabLine).min(1).max(100).optional(),
      ganti_semua_baris: z.array(rabLine).min(1).max(100).optional()
    },
    async run(a, { api }) {
      if (a.tambah_baris && a.ganti_semua_baris) {
        throw createError({ statusCode: 400, statusMessage: 'Pilih salah satu: tambah_baris atau ganti_semua_baris' })
      }
      const { lines, ...old } = await api(`/api/custom-orders/${a.id}`)
      const body = {
        ...old,
        date: a.tanggal ?? old.date,
        // Tanpa pelanggan baru, hubungan yang ada tidak disentuh.
        customerId: a.pelanggan_id,
        customerName: a.pelanggan ?? old.customerName,
        title: a.judul ?? old.title,
        jobType: a.tipe ?? old.jobType,
        notes: a.catatan ?? old.notes,
        consumableLotSale: a.lot_perlengkapan ?? old.consumableLotSale
      }
      if (a.ganti_semua_baris) body.lines = await buildRabLines(a.ganti_semua_baris, api)
      else if (a.tambah_baris) body.lines = [...lines, ...(await buildRabLines(a.tambah_baris, api))]
      else if (a.lot_perlengkapan != null && lines.length) body.lines = lines
      await api(`/api/custom-orders/${a.id}`, { method: 'PUT', body })
      return detailOf(await api(`/api/custom-orders/${a.id}`))
    }
  },
  {
    name: 'ocn_tautan_penawaran',
    title: 'Buat tautan penawaran',
    description: 'Buat (atau ambil yang masih aktif) tautan publik penawaran RAB untuk dikirim ke pelanggan. Siapa pun yang punya tautan bisa membukanya sampai kedaluwarsa.',
    write: true,
    input: { id: id('RAB') },
    async run(a, { api, baseUrl }) {
      const share = await api(`/api/custom-orders/${a.id}/share`, { method: 'POST', body: {} })
      return { tautan: `${baseUrl}${share.path}`, berlaku_sampai: share.expiresAt }
    }
  },
  {
    name: 'ocn_ubah_stok_perlengkapan',
    title: 'Ubah stok perlengkapan',
    description: 'Tambah atau kurangi stok perlengkapan sebagai koreksi, tanpa mencatat pembelian. Panggilan ulang mengubah stok lagi.',
    write: true,
    overwrites: true,
    input: {
      id: id('perlengkapan dari ocn_cek_stok'),
      perubahan: z.number().int().min(-1_000_000).max(1_000_000).refine((n) => n !== 0, 'Tidak boleh 0').describe('Selisih stok: positif = masuk, negatif = dipakai')
    },
    run: async (a, { api }) => detailOf(await api(`/api/materials/${a.id}/adjust-stock`, { method: 'POST', body: { delta: a.perubahan } }))
  },
  {
    name: 'ocn_stok_opname',
    title: 'Stok opname',
    description: 'Jadikan hitungan fisik sebagai stok baru untuk produk dan perlengkapan, lengkap dengan riwayat dan sisa per pembelian. Panggil dulu tanpa simpan untuk melihat selisihnya, tunjukkan ke user, lalu panggil lagi dengan simpan: true setelah user setuju. Barang yang tidak disebut tidak berubah. Khusus admin.',
    write: true,
    overwrites: true,
    input: {
      tanggal: date('Tanggal hitung'),
      hitungan: z.array(z.strictObject({
        jenis: z.enum(['produk', 'perlengkapan']),
        id: id('barang dari ocn_cek_stok').optional(),
        jumlah: z.number().int().min(0).max(10_000_000).describe('Jumlah fisik dalam satuan stok'),
        stok_tercatat: z.number().int().optional().describe('Stok di OCN saat dihitung. Bila sudah berubah, opname ditolak'),
        nama_baru: text().optional().describe('Hanya untuk barang yang belum terdaftar, pengganti id'),
        satuan: text(20).optional().describe('Untuk barang baru, bawaan pcs'),
        harga_modal: rupiah('Untuk barang baru: harga modal per satuan').optional()
      })).min(1).max(500),
      catatan: text(500).optional(),
      simpan: z.boolean().default(false).describe('false = hanya pratinjau selisih, true = ubah stok')
    },
    run: async (a, { api }) => detailOf(await api('/api/stock/counts', {
      method: 'POST',
      body: {
        date: a.tanggal,
        note: a.catatan,
        preview: !a.simpan,
        lines: a.hitungan.map((h) => ({
          itemType: h.jenis === 'produk' ? 'packaging' : 'material',
          itemId: h.id, counted: h.jumlah, expected: h.stok_tercatat,
          name: h.nama_baru, unit: h.satuan, pricePerUnit: h.harga_modal
        }))
      }
    }))
  },
  {
    name: 'ocn_ubah_pembayaran_penjualan',
    title: 'Tandai penjualan lunas / belum lunas',
    description: 'Ubah status bayar invoice penjualan CCTV. Lunas menerbitkan kwitansi pelunasan; dikembalikan ke belum lunas membatalkan kwitansinya. Pastikan dulu invoice yang dimaksud ke user.',
    write: true,
    overwrites: true,
    input: {
      id: id('penjualan dari ocn_cari_penjualan'),
      lunas: z.boolean(),
      tanggal_bayar: date('Tanggal uang diterima').optional().describe('Wajib bila lunas, format YYYY-MM-DD'),
      metode: z.enum(['cash', 'transfer', 'other']).optional().describe('Wajib bila lunas')
    },
    async run(a, { api }) {
      if (a.lunas && (!a.tanggal_bayar || !a.metode)) {
        throw createError({ statusCode: 400, statusMessage: 'tanggal_bayar dan metode wajib diisi bila lunas' })
      }
      const row = await api(`/api/sales/${a.id}/payment`, {
        method: 'PUT',
        body: { paymentStatus: a.lunas ? 'paid' : 'unpaid', paidAt: a.tanggal_bayar, paymentMethod: a.metode }
      })
      return detailOf(row)
    }
  }
]
