import {
  pgTable,
  pgEnum,
  serial,
  text,
  integer,
  real,
  date,
  timestamp,
  uniqueIndex,
  index as pgIndex,
  foreignKey,
  boolean,
  jsonb
} from 'drizzle-orm/pg-core'
import { sql } from 'drizzle-orm'

// Catatan sinkron skema ↔ database:
// Sebagian migrasi ditulis manual, jadi beberapa nama foreign key mengikuti nama
// bawaan Postgres (`<tabel>_<kolom>_fkey`) atau terpotong 63 karakter. FK seperti
// itu ditulis eksplisit dengan foreignKey({ name }) agar drizzle-kit tidak
// menganggapnya berubah. Urutan nilai enum mengikuti urutan di database
// (ALTER TYPE ... ADD VALUE selalu menambah di belakang).

export const userRoleEnum = pgEnum('user_role', ['admin', 'staff', 'technician'])
export const materialTypeEnum = pgEnum('material_type', ['filament', 'resin', 'part', 'consumable'])
export const productStatusEnum = pgEnum('product_status', [
  'rnd',
  'active',
  'discontinued',
  'draft',
  'waiting',
  'in_progress',
  'done',
  'pending'
])
export const salesChannelEnum = pgEnum('sales_channel', [
  'tokopedia',
  'shopee',
  'tiktok_shop',
  'instagram',
  'whatsapp',
  'direct',
  'other'
])
export const salePaymentStatusEnum = pgEnum('sale_payment_status', ['unpaid', 'paid'])
export const capitalTypeEnum = pgEnum('capital_type', ['deposit', 'withdrawal'])
export const productionStatusEnum = pgEnum('production_status', [
  'queued',
  'in_progress',
  'done',
  'cancelled'
])
export const customOrderStatusEnum = pgEnum('custom_order_status', [
  'open',
  'ready',
  'delivered',
  'cancelled',
  'draft',
  'sent',
  'deal',
  'lost'
])
export const customOrderLineTypeEnum = pgEnum('custom_order_line_type', [
  'catalog',
  'service',
  'product'
])
export const jobTypeEnum = pgEnum('job_type', ['install', 'maintenance'])

// Master jasa RAB. Tidak ada stok. Nama & harga jual disalin ke baris penawaran.
export const services = pgTable('services', {
  id: serial('id').primaryKey(),
  name: text('name').notNull(),
  unit: text('unit').notNull().default('titik'),
  salePrice: integer('sale_price').notNull().default(0),
  notes: text('notes'),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

export const suppliers = pgTable('suppliers', {
  id: serial('id').primaryKey(),
  name: text('name').notNull().unique(),
  notes: text('notes'),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

// Daftar teknisi (seperti supplier): pilih dari dropdown, kelola tanpa menu sendiri.
export const technicians = pgTable('technicians', {
  id: serial('id').primaryKey(),
  name: text('name').notNull().unique(),
  notes: text('notes'),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

// Daftar harga distributor (satu baris = satu SKU di tab Google Sheet).
// Harga disimpan integer rupiah. Dipakai halaman Katalog; nanti juga picker RAB.
export const supplierCatalogItems = pgTable(
  'supplier_catalog_items',
  {
    id: serial('id').primaryKey(),
    ref: text('ref').notNull(),
    sheetKey: text('sheet_key').notNull(),
    sheetLabel: text('sheet_label').notNull(),
    supplierName: text('supplier_name').notNull(),
    code: text('code').notNull(),
    name: text('name').notNull(),
    category: text('category'),
    unit: text('unit').notNull().default('pcs'),
    // Panjang isi roll (meter). null = bukan kabel roll / belum diketahui.
    contentQty: integer('content_qty'),
    supplierPrice: integer('supplier_price').notNull().default(0),
    lastPrice: integer('last_price'),
    lastSyncedAt: timestamp('last_synced_at'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    refUniq: uniqueIndex('supplier_catalog_items_ref_uidx').on(t.ref),
    sheetKeyIdx: pgIndex('supplier_catalog_items_sheet_key_idx').on(t.sheetKey),
    sheetCodeIdx: pgIndex('supplier_catalog_items_sheet_code_idx').on(t.sheetKey, t.code)
  })
)

// Series produk 3D: pengelompokan opsional di halaman Produk.
// Satu produk hanya bisa masuk satu series (series_id).
export const productSeries = pgTable('product_series', {
  id: serial('id').primaryKey(),
  name: text('name').notNull(),
  description: text('description'),
  // Object key gambar sampul series di MinIO. null = tanpa sampul.
  imageKey: text('image_key'),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

// Pengguna sistem. Admin: akses penuh. Staff: operasional. Teknisi: hanya
// proyek dan upah sendiri (users.technician_id mengikat ke master teknisi).
export const users = pgTable(
  'users',
  {
    id: serial('id').primaryKey(),
    username: text('username').notNull().unique(),
    passwordHash: text('password_hash').notNull(),
    role: userRoleEnum('role').notNull().default('staff'),
    technicianId: integer('technician_id').references(() => technicians.id, { onDelete: 'set null' }),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    technicianUniq: uniqueIndex('users_technician_id_uidx').on(t.technicianId)
  })
)

// Semua nilai uang disimpan sebagai integer rupiah (tanpa desimal).
export const materials = pgTable('materials', {
  id: serial('id').primaryKey(),
  name: text('name').notNull(),
  type: materialTypeEnum('type').notNull().default('consumable'),
  unit: text('unit').notNull().default('pcs'),
  purchaseUnit: text('purchase_unit'),
  unitsPerPurchase: integer('units_per_purchase').notNull().default(1),
  pricePerUnit: integer('price_per_unit').notNull().default(0),
  stockQuantity: integer('stock_quantity').notNull().default(0),
  // ok = ada, low = menipis, empty = habis. Dihitung dari stockQuantity vs lowStockQuantity.
  stockStatus: text('stock_status').notNull().default('ok'),
  lowStockQuantity: integer('low_stock_quantity').notNull().default(2),
  supplier: text('supplier'),
  // Object key gambar di MinIO (bucket sama dengan file 3D). null = tanpa gambar.
  imageKey: text('image_key'),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

export const machines = pgTable('machines', {
  id: serial('id').primaryKey(),
  name: text('name').notNull(),
  powerWatt: integer('power_watt').notNull().default(0),
  purchasePrice: integer('purchase_price').notNull().default(0),
  quantity: integer('quantity').notNull().default(1),
  purchaseDate: date('purchase_date'),
  depreciationMonths: integer('depreciation_months').notNull().default(36),
  notes: text('notes'),
  // Pengeluaran otomatis dari harga beli. Kas keluar sekali di sini, bukan dipotong lagi di modal.
  expenseId: integer('expense_id').references(() => expenses.id, { onDelete: 'set null' }),
  // Object key gambar di MinIO (bucket sama dengan file 3D). null = tanpa gambar.
  imageKey: text('image_key'),
  // owned = sudah dimiliki (aset/modal, tanpa pengeluaran).
  // purchased = beli baru (kas keluar, tercatat di pengeluaran).
  acquisition: text('acquisition').notNull().default('owned')
})

// Satu pelanggan untuk RAB, proyek, langganan, dan proyek sistem. Dokumen tetap menyimpan nama
// saat dibuat (customer_name); kolom customer_id hanya menghubungkannya ke pelanggan ini.
export const customers = pgTable(
  'customers',
  {
    id: serial('id').primaryKey(),
    name: text('name').notNull(),
    // Nama tanpa beda huruf besar dan spasi, supaya nama yang sama tidak tercatat dua kali.
    nameKey: text('name_key').notNull(),
    contactName: text('contact_name'),
    phone: text('phone'),
    address: text('address'),
    // Nama pengirim di mutasi bank. Hanya petunjuk: dua pelanggan boleh punya nama yang sama.
    payerNames: jsonb('payer_names').notNull().default([]),
    notes: text('notes'),
    archivedAt: timestamp('archived_at', { withTimezone: true }),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow()
  },
  (t) => ({
    nameKeyUniq: uniqueIndex('customers_name_key_uidx').on(t.nameKey)
  })
)

// Pasangan nama mirip yang sudah dipastikan dua pelanggan berbeda (a_id < b_id).
export const customerDistinct = pgTable(
  'customer_distinct',
  {
    aId: integer('a_id').notNull().references(() => customers.id, { onDelete: 'cascade' }),
    bId: integer('b_id').notNull().references(() => customers.id, { onDelete: 'cascade' })
  },
  (t) => ({
    pairUniq: uniqueIndex('customer_distinct_pair_uidx').on(t.aId, t.bId)
  })
)

export const products = pgTable('products', {
  id: serial('id').primaryKey(),
  name: text('name').notNull(),
  description: text('description'),
  status: productStatusEnum('status').notNull().default('waiting'),
  // Object key gambar di MinIO — dipakai sebagai foto utama di katalog.
  imageKey: text('image_key'),
  // Series tempat produk ini bernaung (boleh null = belum punya series).
  seriesId: integer('series_id').references(() => productSeries.id, {
    onDelete: 'set null'
  }),
  // Stok barang jadi. Bertambah saat produksi selesai, berkurang saat penjualan.
  stockQuantity: integer('stock_quantity').notNull().default(0),
  plannedStartDate: date('planned_start_date'),
  startedAt: date('started_at'),
  completedAt: date('completed_at'),
  customerName: text('customer_name'),
  customerId: integer('customer_id').references(() => customers.id, { onDelete: 'set null' }),
  erpProjectId: text('erp_project_id'),
  erpTotalValue: integer('erp_total_value'),
  jobType: jobTypeEnum('job_type'),
  // Harga jual 1 lot Consumable & Material ke pelanggan (50rb / 100rb / 150rb / custom).
  consumableLotSale: integer('consumable_lot_sale').notNull().default(50000),
  createdAt: timestamp('created_at').notNull().defaultNow()
}, (t) => ({
  erpProjectUniq: uniqueIndex('products_erp_project_id_uidx').on(t.erpProjectId)
}))

// Pemakaian stok perlengkapan pada proyek. Harga disalin saat dipakai
// agar perubahan harga beli berikutnya tidak mengubah revenue lama.
export const materialUsages = pgTable(
  'material_usages',
  {
    id: serial('id').primaryKey(),
    date: date('date').notNull(),
    materialId: integer('material_id')
      .notNull()
      .references(() => materials.id),
    productId: integer('product_id')
      .notNull()
      .references(() => products.id, { onDelete: 'cascade' }),
    quantity: integer('quantity').notNull().default(0),
    unitPrice: integer('unit_price').notNull().default(0),
    amount: integer('amount').notNull().default(0),
    notes: text('notes'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    productIdx: pgIndex('material_usages_product_id_idx').on(t.productId),
    materialIdx: pgIndex('material_usages_material_id_idx').on(t.materialId)
  })
)

// Stok produk (gudang) yang terpakai di proyek. Dipakai untuk mengurangi stok awal.
export const packagingUsages = pgTable(
  'packaging_usages',
  {
    id: serial('id').primaryKey(),
    packagingId: integer('packaging_id')
      .notNull()
      .references(() => packaging.id),
    productId: integer('product_id')
      .notNull()
      .references(() => products.id, { onDelete: 'cascade' }),
    quantity: integer('quantity').notNull().default(0)
  },
  (t) => ({
    productPackagingUniq: uniqueIndex('packaging_usages_product_packaging_uidx').on(t.productId, t.packagingId)
  })
)

export const productImages = pgTable('product_images', {
  id: serial('id').primaryKey(),
  productId: integer('product_id')
    .notNull()
    .references(() => products.id, { onDelete: 'cascade' }),
  objectKey: text('object_key').notNull(),
  sortOrder: integer('sort_order').notNull().default(0),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

export const expenseCategories = pgTable('expense_categories', {
  id: serial('id').primaryKey(),
  key: text('key').notNull().unique(),
  name: text('name').notNull(),
  color: text('color'),
  isSystem: boolean('is_system').notNull().default(false),
  sortOrder: integer('sort_order').notNull().default(100),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

export const expenses = pgTable(
  'expenses',
  {
    id: serial('id').primaryKey(),
    date: date('date').notNull(),
    category: text('category')
      .notNull()
      .default('other')
      .references(() => expenseCategories.key),
    description: text('description').notNull(),
    amount: integer('amount').notNull().default(0),
    relatedProductId: integer('related_product_id').references(() => products.id, {
      onDelete: 'set null'
    }),
    technicianId: integer('technician_id').references(() => technicians.id, {
      onDelete: 'set null'
    }),
    // Biaya Proyek Sistem (mis. server, lisensi, freelancer).
    systemProjectId: integer('system_project_id').references(() => systemProjects.id, {
      onDelete: 'set null'
    }),
    // Jenis biaya proyek sistem: null = biaya proyek biasa, 'partner_payout' = bayar
    // bagian rekan, 'maintenance' = dipakai dari cadangan maintenance.
    systemCostKind: text('system_cost_kind'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    technicianIdx: pgIndex('expenses_technician_id_idx').on(t.technicianId),
    systemProjectIdx: pgIndex('expenses_system_project_id_idx').on(t.systemProjectId)
  })
)

// Satu pengeluaran bisa terkait banyak produk (mis. beli PLA yang dipakai
// beberapa recipe). related_product_id tetap diisi produk pertama agar
// filter lama tetap jalan.
export const expenseProducts = pgTable(
  'expense_products',
  {
    id: serial('id').primaryKey(),
    expenseId: integer('expense_id')
      .notNull()
      .references(() => expenses.id, { onDelete: 'cascade' }),
    productId: integer('product_id')
      .notNull()
      .references(() => products.id, { onDelete: 'cascade' })
  },
  (t) => ({
    expenseProductUniq: uniqueIndex('expense_products_expense_id_product_id_idx').on(t.expenseId, t.productId)
  })
)

export const productRecipes = pgTable('product_recipes', {
  id: serial('id').primaryKey(),
  productId: integer('product_id')
    .notNull()
    .references(() => products.id, { onDelete: 'cascade' }),
  materialId: integer('material_id')
    .notNull()
    .references(() => materials.id),
  quantityUsed: real('quantity_used').notNull().default(0),
  printTimeMinutes: integer('print_time_minutes').notNull().default(0),
  machineId: integer('machine_id').references(() => machines.id),
  failureRatePercent: real('failure_rate_percent').notNull().default(5),
  laborMinutes: integer('labor_minutes').notNull().default(0),
  laborRatePerHour: integer('labor_rate_per_hour').notNull().default(0)
})

export const packaging = pgTable('packaging', {
  id: serial('id').primaryKey(),
  name: text('name').notNull(),
  unit: text('unit').notNull().default('pcs'),
  // Satuan beli ke supplier (mis. roll) jika beda dengan satuan stok (meter).
  purchaseUnit: text('purchase_unit'),
  // Isi 1 satuan beli dalam satuan stok. 305 = 1 roll berisi 305 meter.
  unitsPerPurchase: integer('units_per_purchase').notNull().default(1),
  pricePerUnit: integer('price_per_unit').notNull().default(0),
  stockQuantity: integer('stock_quantity').notNull().default(0),
  supplier: text('supplier'),
  // Object key gambar di MinIO (bucket sama dengan file 3D). null = tanpa gambar.
  imageKey: text('image_key'),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

export const productPackaging = pgTable('product_packaging', {
  id: serial('id').primaryKey(),
  productId: integer('product_id')
    .notNull()
    .references(() => products.id, { onDelete: 'cascade' }),
  packagingId: integer('packaging_id')
    .notNull()
    .references(() => packaging.id),
  quantityUsed: real('quantity_used').notNull().default(1)
})

// Pembagian upah teknisi per proyek. Mengurangi laba di tab Revenue; tidak otomatis jadi pengeluaran kas.
export const projectTechnicianWages = pgTable(
  'project_technician_wages',
  {
    id: serial('id').primaryKey(),
    productId: integer('product_id')
      .notNull()
      .references(() => products.id, { onDelete: 'cascade' }),
    technicianId: integer('technician_id').references(() => technicians.id, {
      onDelete: 'set null'
    }),
    name: text('name').notNull(),
    amount: integer('amount').notNull().default(0),
    sortOrder: integer('sort_order').notNull().default(0),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    productIdx: pgIndex('project_technician_wages_product_id_idx').on(t.productId),
    technicianIdx: pgIndex('project_technician_wages_technician_id_idx').on(t.technicianId)
  })
)

// Uang muka pelanggan per proyek. Dicopy ke penjualan saat invoice dibuat.
export const projectDownPayments = pgTable(
  'project_down_payments',
  {
    id: serial('id').primaryKey(),
    productId: integer('product_id')
      .notNull()
      .references(() => products.id, { onDelete: 'cascade' }),
    date: date('date').notNull(),
    amount: integer('amount').notNull().default(0),
    method: text('method').notNull().default('transfer'),
    notes: text('notes'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    productIdx: pgIndex('project_down_payments_product_id_idx').on(t.productId)
  })
)

// Register kwitansi DP & pelunasan. Nomor tidak pernah dipakai ulang; batal = voided_at.
export const paymentReceipts = pgTable(
  'payment_receipts',
  {
    id: serial('id').primaryKey(),
    number: text('number').notNull(),
    kind: text('kind').notNull(), // dp | settlement
    productId: integer('product_id').notNull(),
    downPaymentId: integer('down_payment_id'),
    saleId: integer('sale_id'),
    issuedAt: date('issued_at').notNull(),
    voidedAt: timestamp('voided_at'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    numberUniq: uniqueIndex('payment_receipts_number_uidx').on(t.number),
    productIdx: pgIndex('payment_receipts_product_id_idx').on(t.productId),
    // Satu kwitansi aktif (belum dibatalkan) per DP dan per penjualan.
    dpActiveUniq: uniqueIndex('payment_receipts_dp_active_uidx')
      .on(t.downPaymentId)
      .where(sql`${t.voidedAt} IS NULL AND ${t.downPaymentId} IS NOT NULL`),
    saleActiveUniq: uniqueIndex('payment_receipts_sale_active_uidx')
      .on(t.saleId)
      .where(sql`${t.voidedAt} IS NULL AND ${t.saleId} IS NOT NULL`),
    productFk: foreignKey({
      name: 'payment_receipts_product_id_fkey',
      columns: [t.productId],
      foreignColumns: [products.id]
    }).onDelete('cascade'),
    downPaymentFk: foreignKey({
      name: 'payment_receipts_down_payment_id_fkey',
      columns: [t.downPaymentId],
      foreignColumns: [projectDownPayments.id]
    }).onDelete('set null'),
    saleFk: foreignKey({
      name: 'payment_receipts_sale_id_fkey',
      columns: [t.saleId],
      foreignColumns: [sales.id]
    }).onDelete('set null')
  })
)

export const receiptShareLinks = pgTable(
  'receipt_share_links',
  {
    id: serial('id').primaryKey(),
    receiptId: integer('receipt_id').notNull(),
    token: text('token').notNull(),
    expiresAt: timestamp('expires_at').notNull(),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    tokenUniq: uniqueIndex('receipt_share_links_token_uidx').on(t.token),
    receiptIdx: pgIndex('receipt_share_links_receipt_id_idx').on(t.receiptId),
    receiptFk: foreignKey({
      name: 'receipt_share_links_receipt_id_fkey',
      columns: [t.receiptId],
      foreignColumns: [paymentReceipts.id]
    }).onDelete('cascade')
  })
)

// Item/jasa tambahan di proyek, di luar baris RAB. Penawaran RAB tetap utuh.
export const projectExtraLines = pgTable(
  'project_extra_lines',
  {
    id: serial('id').primaryKey(),
    productId: integer('product_id')
      .notNull()
      .references(() => products.id, { onDelete: 'cascade' }),
    lineType: customOrderLineTypeEnum('line_type').notNull().default('catalog'),
    catalogItemId: integer('catalog_item_id'),
    serviceId: integer('service_id').references(() => services.id, { onDelete: 'set null' }),
    packagingId: integer('packaging_id').references(() => packaging.id, { onDelete: 'set null' }),
    name: text('name').notNull(),
    code: text('code'),
    unit: text('unit'),
    quantity: real('quantity').notNull().default(1),
    costPrice: integer('cost_price').notNull().default(0),
    salePrice: integer('sale_price').notNull().default(0),
    sortOrder: integer('sort_order').notNull().default(0)
  },
  (t) => ({
    productIdx: pgIndex('project_extra_lines_product_id_idx').on(t.productId),
    // Nama terpotong 63 karakter oleh Postgres.
    catalogItemFk: foreignKey({
      name: 'project_extra_lines_catalog_item_id_supplier_catalog_items_id_f',
      columns: [t.catalogItemId],
      foreignColumns: [supplierCatalogItems.id]
    }).onDelete('set null')
  })
)

export const customOrders = pgTable(
  'custom_orders',
  {
    id: serial('id').primaryKey(),
    date: date('date').notNull(),
    customerName: text('customer_name').notNull(),
    customerId: integer('customer_id').references(() => customers.id, { onDelete: 'set null' }),
    title: text('title').notNull(),
    channel: salesChannelEnum('channel').notNull().default('direct'),
    quantity: integer('quantity').notNull().default(1),
    pricePerUnit: integer('price_per_unit').notNull().default(0),
    materialId: integer('material_id').references(() => materials.id),
    materialQuantityUsed: real('material_quantity_used').notNull().default(0),
    packagingId: integer('packaging_id').references(() => packaging.id, { onDelete: 'set null' }),
    packagingQuantityUsed: real('packaging_quantity_used').notNull().default(0),
    machineId: integer('machine_id').references(() => machines.id, { onDelete: 'set null' }),
    printTimeMinutes: integer('print_time_minutes').notNull().default(0),
    notes: text('notes'),
    status: customOrderStatusEnum('status').notNull().default('draft'),
    jobType: jobTypeEnum('job_type'),
    projectId: integer('project_id').references(() => products.id, { onDelete: 'set null' }),
    consumableLotSale: integer('consumable_lot_sale').notNull().default(50000),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    projectUniq: uniqueIndex('custom_orders_project_id_uidx').on(t.projectId)
  })
)

export const customOrderLines = pgTable(
  'custom_order_lines',
  {
    id: serial('id').primaryKey(),
    customOrderId: integer('custom_order_id')
      .notNull()
      .references(() => customOrders.id, { onDelete: 'cascade' }),
    lineType: customOrderLineTypeEnum('line_type').notNull().default('catalog'),
    catalogItemId: integer('catalog_item_id').references(() => supplierCatalogItems.id, {
      onDelete: 'set null'
    }),
    serviceId: integer('service_id').references(() => services.id, { onDelete: 'set null' }),
    packagingId: integer('packaging_id').references(() => packaging.id, { onDelete: 'set null' }),
    name: text('name').notNull(),
    code: text('code'),
    unit: text('unit'),
    quantity: real('quantity').notNull().default(1),
    costPrice: integer('cost_price').notNull().default(0),
    salePrice: integer('sale_price').notNull().default(0),
    sortOrder: integer('sort_order').notNull().default(0)
  },
  (t) => ({
    orderIdx: pgIndex('custom_order_lines_custom_order_id_idx').on(t.customOrderId),
    packagingIdx: pgIndex('custom_order_lines_packaging_id_idx').on(t.packagingId)
  })
)

// Jadwal mandiri di kalender (cek lokasi, meeting, dll.) sebelum RAB/proyek ada.
export const calendarEvents = pgTable(
  'calendar_events',
  {
    id: serial('id').primaryKey(),
    date: date('date').notNull(),
    // Jam mulai opsional, format 'HH:mm' (zona waktu lokal bengkel).
    time: text('time'),
    kind: text('kind').notNull().default('survey'),
    title: text('title').notNull(),
    customerName: text('customer_name'),
    customerId: integer('customer_id').references(() => customers.id, { onDelete: 'set null' }),
    notes: text('notes'),
    customOrderId: integer('custom_order_id').references(() => customOrders.id, { onDelete: 'set null' }),
    productId: integer('product_id').references(() => products.id, { onDelete: 'set null' }),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    dateIdx: pgIndex('calendar_events_date_idx').on(t.date)
  })
)

// Qty aktual baris RAB di proyek (boleh lebih kecil / 0). Penawaran RAB tidak diubah.
export const projectRabAdjustments = pgTable(
  'project_rab_adjustments',
  {
    id: serial('id').primaryKey(),
    productId: integer('product_id')
      .notNull()
      .references(() => products.id, { onDelete: 'cascade' }),
    customOrderLineId: integer('custom_order_line_id').notNull(),
    quantity: real('quantity').notNull().default(0)
  },
  (t) => ({
    productLineUniq: uniqueIndex('project_rab_adjustments_product_line_uidx').on(
      t.productId,
      t.customOrderLineId
    ),
    // Nama terpotong 63 karakter oleh Postgres.
    customOrderLineFk: foreignKey({
      name: 'project_rab_adjustments_custom_order_line_id_custom_order_lines',
      columns: [t.customOrderLineId],
      foreignColumns: [customOrderLines.id]
    }).onDelete('cascade')
  })
)

export const customOrderFiles = pgTable('custom_order_files', {
  id: serial('id').primaryKey(),
  customOrderId: integer('custom_order_id')
    .notNull()
    .references(() => customOrders.id, { onDelete: 'cascade' }),
  filename: text('filename').notNull(),
  objectKey: text('object_key').notNull(),
  sizeBytes: integer('size_bytes').notNull().default(0),
  contentType: text('content_type'),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

export const sales = pgTable(
  'sales',
  {
    id: serial('id').primaryKey(),
    date: date('date').notNull(),
    productId: integer('product_id').references(() => products.id),
    customOrderId: integer('custom_order_id').references(() => customOrders.id, { onDelete: 'set null' }),
    quantity: integer('quantity').notNull().default(1),
    salePricePerUnit: integer('sale_price_per_unit').notNull().default(0),
    channel: salesChannelEnum('channel').notNull().default('direct'),
    marketplaceFeePercent: real('marketplace_fee_percent'),
    notes: text('notes'),
    invoiceNumber: text('invoice_number'),
    customerName: text('customer_name'),
    paymentStatus: salePaymentStatusEnum('payment_status').notNull().default('paid'),
    paymentMethod: text('payment_method'),
    paidAt: date('paid_at'),
    discountAmount: integer('discount_amount').notNull().default(0),
    discountKind: text('discount_kind').notNull().default('amount'),
    discountPercent: real('discount_percent').notNull().default(0),
    paymentNotes: text('payment_notes'),
    // Snapshot uang muka proyek saat penjualan dicatat. Invoice: total − DP.
    downPaymentAmount: integer('down_payment_amount').notNull().default(0),
    // Invoice sudah diterbitkan/dibayar di nilai penjualan ini; jangan hitung ulang otomatis.
    invoiceLocked: boolean('invoice_locked').notNull().default(false),
    dueDate: date('due_date'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    customOrderSaleUniq: uniqueIndex('sales_custom_order_id_uidx').on(t.customOrderId),
    invoiceNumberUniq: uniqueIndex('sales_invoice_number_uidx').on(t.invoiceNumber)
  })
)

// File 3D milik produk (STL/OBJ/3MF/GLB). Isi file disimpan di MinIO,
// tabel ini hanya menyimpan metadata + object key di bucket.
export const productFiles = pgTable('product_files', {
  id: serial('id').primaryKey(),
  productId: integer('product_id')
    .notNull()
    .references(() => products.id, { onDelete: 'cascade' }),
  filename: text('filename').notNull(),
  objectKey: text('object_key').notNull(),
  sizeBytes: integer('size_bytes').notNull().default(0),
  contentType: text('content_type'),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

// File 3D lepas (bukan milik produk). Sama seperti product_files: isi di MinIO.
export const libraryFiles = pgTable('library_files', {
  id: serial('id').primaryKey(),
  filename: text('filename').notNull(),
  objectKey: text('object_key').notNull(),
  sizeBytes: integer('size_bytes').notNull().default(0),
  contentType: text('content_type'),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

// Jejak audit untuk aksi mutasi (siapa mengubah apa). username didenormalisasi
// agar tetap terbaca meski user penulisnya kemudian dihapus.
export const auditLogs = pgTable('audit_logs', {
  id: serial('id').primaryKey(),
  userId: integer('user_id').references(() => users.id, { onDelete: 'set null' }),
  username: text('username').notNull(),
  action: text('action').notNull(), // create | update | delete
  entity: text('entity').notNull(), // material | machine | packaging | product | product_recipe | product_file | settings | user | expense | sale
  entityId: integer('entity_id'),
  summary: text('summary').notNull(),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

// Pengaturan global satu baris: tarif listrik & asumsi jam pakai mesin per bulan
// (dibutuhkan untuk komponen listrik dan depresiasi per jam pada HPP).
export const appSettings = pgTable('app_settings', {
  id: serial('id').primaryKey(),
  electricityRatePerKwh: integer('electricity_rate_per_kwh').notNull().default(1445),
  machineUsageHoursPerMonth: integer('machine_usage_hours_per_month').notNull().default(100),
  defaultMarginPercent: real('default_margin_percent').notNull().default(40),
  salePriceRounding: integer('sale_price_rounding').notNull().default(500),
  invoiceBusinessName: text('invoice_business_name').notNull().default('OCN'),
  invoiceAddress: text('invoice_address'),
  invoicePhone: text('invoice_phone'),
  invoiceFooter: text('invoice_footer'),
  rabFooter: text('rab_footer'),
  quoteOfficialTitle: text('quote_official_title'),
  quoteOfficialGreeting: text('quote_official_greeting'),
  quoteOfficialIntro: text('quote_official_intro'),
  quoteOfficialTerms: text('quote_official_terms'),
  quoteOfficialClosing: text('quote_official_closing'),
  quoteOfficialSignOff: text('quote_official_sign_off'),
  quoteOfficialSigner: text('quote_official_signer'),
  quoteOfficialSignHint: text('quote_official_sign_hint'),
  invoiceShareTtlDays: integer('invoice_share_ttl_days').notNull().default(7),
  // Tampilan bawaan invoice dan penawaran: ringkas | resmi.
  docStyle: text('doc_style').notNull().default('ringkas'),
  // Desain kwitansi, invoice, dan penawaran: legacy | new.
  docDesign: text('doc_design').notNull().default('legacy'),
  // Serah terima akses perangkat: satu baris = satu pernyataan; kosong = teks bawaan.
  accessStatements: text('access_statements'),
  accessLinkDays: integer('access_link_days').notNull().default(7),
  accessHideSeconds: integer('access_hide_seconds').notNull().default(30),
  erpSyncBaseUrl: text('erp_sync_base_url'),
  erpSyncApiKey: text('erp_sync_api_key'),
  erpSyncLastAt: timestamp('erp_sync_last_at'),
  // Coolify: blokir otomatis aplikasi klien. Token disimpan terenkripsi (server/utils/secretBox.js).
  coolifyBaseUrl: text('coolify_base_url'),
  coolifyTokenEnc: text('coolify_token_enc'),
  coolifyTokenHint: text('coolify_token_hint'),
  coolifyWarnDays: integer('coolify_warn_days').notNull().default(3),
  coolifySuspendDays: integer('coolify_suspend_days').notNull().default(7),
  coolifyMode: text('coolify_mode').notNull().default('traefik'),
  // Alamat OCN yang bisa dibuka server klien, dan isi halaman pemberitahuan ({ title, message, provider, wa, button }).
  coolifyPublicUrl: text('coolify_public_url'),
  coolifyNotice: jsonb('coolify_notice'),
  coolifyAutoResume: boolean('coolify_auto_resume').notNull().default(true),
  coolifyDryRun: boolean('coolify_dry_run').notNull().default(true),
  catalogSyncLastAt: timestamp('catalog_sync_last_at'),
  catalogSyncLastSource: text('catalog_sync_last_source'),
  catalogSyncLastMessage: text('catalog_sync_last_message'),
  catalogSyncCreated: integer('catalog_sync_created').notNull().default(0),
  catalogSyncUpdated: integer('catalog_sync_updated').notNull().default(0),
  catalogSyncRemoved: integer('catalog_sync_removed').notNull().default(0),
  vapidPublicKey: text('vapid_public_key'),
  vapidPrivateKey: text('vapid_private_key'),
  // Kota pada tanda tangan kwitansi (bawaan "Denpasar").
  receiptCity: text('receipt_city'),
  // Proyek Sistem: peran bawaan untuk modul baru & pembulatan subtotal modul.
  systemDefaultRoleId: integer('system_default_role_id'),
  systemSubtotalRounding: integer('system_subtotal_rounding').notNull().default(0),
  systemHoursPerDay: integer('system_hours_per_day').notNull().default(8)
})

export const pushSubscriptions = pgTable(
  'push_subscriptions',
  {
    id: serial('id').primaryKey(),
    userId: integer('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    endpoint: text('endpoint').notNull(),
    p256dh: text('p256dh').notNull(),
    auth: text('auth').notNull(),
    userAgent: text('user_agent'),
    createdAt: timestamp('created_at').notNull().defaultNow(),
    updatedAt: timestamp('updated_at').notNull().defaultNow()
  },
  (t) => ({
    endpointUniq: uniqueIndex('push_subscriptions_endpoint_uidx').on(t.endpoint),
    userIdx: pgIndex('push_subscriptions_user_id_idx').on(t.userId)
  })
)

export const reminderDispatches = pgTable(
  'reminder_dispatches',
  {
    id: serial('id').primaryKey(),
    kind: text('kind').notNull(),
    entityId: integer('entity_id').notNull(),
    day: date('day').notNull(),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    kindEntityDayUniq: uniqueIndex('reminder_dispatches_kind_entity_day_uidx').on(t.kind, t.entityId, t.day)
  })
)

// Tautan publik invoice: token acak, kadaluarsa sesuai pengaturan saat dibuat.
export const invoiceShareLinks = pgTable(
  'invoice_share_links',
  {
    id: serial('id').primaryKey(),
    saleId: integer('sale_id')
      .notNull()
      .references(() => sales.id, { onDelete: 'cascade' }),
    token: text('token').notNull(),
    expiresAt: timestamp('expires_at').notNull(),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    tokenUniq: uniqueIndex('invoice_share_links_token_uidx').on(t.token)
  })
)

// Tautan publik penawaran RAB. Umur tautan memakai invoice_share_ttl_days.
export const rabShareLinks = pgTable(
  'rab_share_links',
  {
    id: serial('id').primaryKey(),
    customOrderId: integer('custom_order_id')
      .notNull()
      .references(() => customOrders.id, { onDelete: 'cascade' }),
    token: text('token').notNull(),
    expiresAt: timestamp('expires_at').notNull(),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    tokenUniq: uniqueIndex('rab_share_links_token_uidx').on(t.token),
    orderIdx: pgIndex('rab_share_links_custom_order_id_idx').on(t.customOrderId)
  })
)

// Paket siap-share: campuran katalog, produk stok, dan jasa. Harga di-sync dari sumber.
export const packages = pgTable('packages', {
  id: serial('id').primaryKey(),
  name: text('name').notNull(),
  description: text('description'),
  notes: text('notes'),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

export const packageLines = pgTable(
  'package_lines',
  {
    id: serial('id').primaryKey(),
    packageId: integer('package_id')
      .notNull()
      .references(() => packages.id, { onDelete: 'cascade' }),
    lineType: customOrderLineTypeEnum('line_type').notNull().default('catalog'),
    catalogItemId: integer('catalog_item_id').references(() => supplierCatalogItems.id, {
      onDelete: 'set null'
    }),
    serviceId: integer('service_id').references(() => services.id, { onDelete: 'set null' }),
    packagingId: integer('packaging_id').references(() => packaging.id, { onDelete: 'set null' }),
    name: text('name').notNull(),
    code: text('code'),
    unit: text('unit'),
    quantity: real('quantity').notNull().default(1),
    costPrice: integer('cost_price').notNull().default(0),
    salePrice: integer('sale_price').notNull().default(0),
    sortOrder: integer('sort_order').notNull().default(0)
  },
  (t) => ({
    packageIdx: pgIndex('package_lines_package_id_idx').on(t.packageId)
  })
)

export const packageShareLinks = pgTable(
  'package_share_links',
  {
    id: serial('id').primaryKey(),
    packageId: integer('package_id')
      .notNull()
      .references(() => packages.id, { onDelete: 'cascade' }),
    token: text('token').notNull(),
    expiresAt: timestamp('expires_at').notNull(),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    tokenUniq: uniqueIndex('package_share_links_token_uidx').on(t.token),
    packageIdx: pgIndex('package_share_links_package_id_idx').on(t.packageId)
  })
)

// Mutasi modal awal usaha: setoran (deposit) & penarikan (withdrawal).
// Posisi modal = total setoran − total penarikan. Ekuitas pemilik, bukan laba rugi;
// tidak dicampur dengan beli mesin.
export const capitalTransactions = pgTable(
  'capital_transactions',
  {
    id: serial('id').primaryKey(),
    date: date('date').notNull(),
    type: capitalTypeEnum('type').notNull().default('deposit'),
    amount: integer('amount').notNull().default(0),
    notes: text('notes'),
    expenseId: integer('expense_id').references(() => expenses.id, { onDelete: 'cascade' }),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    expenseIdUidx: uniqueIndex('capital_transactions_expense_id_uidx').on(t.expenseId)
  })
)

export const purchaseItemTypeEnum = pgEnum('purchase_item_type', ['material', 'packaging'])

// Pembelian ke supplier: satu dokumen = beberapa baris barang.
// Qty beli selalu jadi pengeluaran. Hanya stockQuantity yang masuk gudang
// (Produk / Perlengkapan). Sisa qty = langsung dipakai proyek, tidak stok.
export const supplierPurchases = pgTable('supplier_purchases', {
  id: serial('id').primaryKey(),
  date: date('date').notNull(),
  supplier: text('supplier').notNull(),
  notes: text('notes'),
  totalAmount: integer('total_amount').notNull().default(0),
  shippingFee: integer('shipping_fee').notNull().default(0),
  platformFee: integer('platform_fee').notNull().default(0),
  expenseId: integer('expense_id').references(() => expenses.id, { onDelete: 'set null' }),
  projectId: integer('project_id').references(() => products.id, { onDelete: 'set null' }),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

// Batch produksi: pantau proses cetak. Saat status done, stok produk bertambah
// dan stok material/packaging terpotong sesuai recipe (gagal cetak tetap makan material).
export const productions = pgTable(
  'productions',
  {
  id: serial('id').primaryKey(),
  date: date('date').notNull(),
  productId: integer('product_id').references(() => products.id),
  customOrderId: integer('custom_order_id').references(() => customOrders.id, { onDelete: 'cascade' }),
  machineId: integer('machine_id').references(() => machines.id, { onDelete: 'set null' }),
  quantityPlanned: integer('quantity_planned').notNull().default(1),
  quantityGood: integer('quantity_good').notNull().default(0),
  quantityFailed: integer('quantity_failed').notNull().default(0),
  status: productionStatusEnum('status').notNull().default('queued'),
  notes: text('notes'),
  stockApplied: boolean('stock_applied').notNull().default(false),
  startedAt: timestamp('started_at'),
  durationMinutes: integer('duration_minutes').notNull().default(0),
  retryOfId: integer('retry_of_id'),
  createdAt: timestamp('created_at').notNull().defaultNow()
},
  (t) => ({
    retryOfUniq: uniqueIndex('productions_retry_of_id_uidx').on(t.retryOfId)
  })
)

export const supplierPurchaseLines = pgTable('supplier_purchase_lines', {
  id: serial('id').primaryKey(),
  purchaseId: integer('purchase_id')
    .notNull()
    .references(() => supplierPurchases.id, { onDelete: 'cascade' }),
  itemType: purchaseItemTypeEnum('item_type').notNull(),
  materialId: integer('material_id').references(() => materials.id),
  packagingId: integer('packaging_id').references(() => packaging.id),
  quantity: integer('quantity').notNull().default(0),
  stockQuantity: integer('stock_quantity').notNull().default(0),
  unitPrice: integer('unit_price').notNull().default(0),
  amount: integer('amount').notNull().default(0)
})

// Stok opname: hitungan fisik yang menjadi stok baru. Baris menyimpan nama dan angka
// saat itu supaya riwayat tetap terbaca meski barangnya diubah atau dihapus.
export const stockCounts = pgTable('stock_counts', {
  id: serial('id').primaryKey(),
  date: date('date').notNull(),
  note: text('note'),
  username: text('username'),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

export const stockCountLines = pgTable(
  'stock_count_lines',
  {
    id: serial('id').primaryKey(),
    countId: integer('count_id')
      .notNull()
      .references(() => stockCounts.id, { onDelete: 'cascade' }),
    itemType: text('item_type').notNull(), // packaging | material
    itemId: integer('item_id').notNull(),
    name: text('name').notNull(),
    unit: text('unit').notNull(),
    pricePerUnit: integer('price_per_unit').notNull().default(0),
    before: integer('before').notNull(),
    counted: integer('counted').notNull(),
    isNew: boolean('is_new').notNull().default(false)
  },
  (t) => ({
    countIdx: pgIndex('stock_count_lines_count_id_idx').on(t.countId)
  })
)

// Satu lot = satu kedatangan stok produk. origin_project_id adalah proyek pertama
// dan tidak berubah meskipun sisa dipakai proyek lain.
export const packagingLots = pgTable(
  'packaging_lots',
  {
    id: serial('id').primaryKey(),
    packagingId: integer('packaging_id')
      .notNull()
      .references(() => packaging.id),
    originProjectId: integer('origin_project_id').references(() => products.id, { onDelete: 'set null' }),
    purchaseLineId: integer('purchase_line_id').references(() => supplierPurchaseLines.id, { onDelete: 'cascade' }),
    source: text('source').notNull().default('purchase'),
    quantityIn: integer('quantity_in').notNull().default(0),
    // Modal per satuan stok untuk lot tanpa pembelian. null = pakai harga barang saat ini.
    unitCost: integer('unit_cost'),
    receivedDate: date('received_date').notNull(),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    purchaseLineUniq: uniqueIndex('packaging_lots_purchase_line_uidx').on(t.purchaseLineId),
    packagingIdx: pgIndex('packaging_lots_packaging_id_idx').on(t.packagingId)
  })
)

// Barang RAB/katalog yang namanya beda dengan barang stok, dicocokkan sekali lalu diingat.
// packaging_id null = memang tidak ada yang sama, selalu dibeli baru.
export const packagingLinks = pgTable('packaging_links', {
  matchKey: text('match_key').primaryKey(),
  packagingId: integer('packaging_id').references(() => packaging.id, { onDelete: 'cascade' }),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

export const packagingLotMoves = pgTable(
  'packaging_lot_moves',
  {
    id: serial('id').primaryKey(),
    lotId: integer('lot_id')
      .notNull()
      .references(() => packagingLots.id, { onDelete: 'cascade' }),
    projectId: integer('project_id').references(() => products.id, { onDelete: 'set null' }),
    quantity: integer('quantity').notNull().default(0),
    date: date('date').notNull(),
    affectsStock: boolean('affects_stock').notNull().default(true),
    // Terisi = koreksi stok opname, bukan pemakaian proyek.
    stockCountId: integer('stock_count_id').references(() => stockCounts.id, { onDelete: 'set null' }),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    lotIdx: pgIndex('packaging_lot_moves_lot_id_idx').on(t.lotId)
  })
)

// Rilis APK aplikasi tablet. Tablet membandingkan version_code terbaru dengan versinya sendiri.
export const appReleases = pgTable(
  'app_releases',
  {
    id: serial('id').primaryKey(),
    platform: text('platform').notNull().default('android-tablet'),
    versionName: text('version_name').notNull(),
    versionCode: integer('version_code').notNull(),
    packageName: text('package_name'),
    notes: text('notes'),
    mandatory: boolean('mandatory').notNull().default(false),
    objectKey: text('object_key').notNull(),
    filename: text('filename').notNull(),
    sizeBytes: integer('size_bytes').notNull(),
    sha256: text('sha256').notNull(),
    uploadedBy: integer('uploaded_by'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    platformCodeIdx: pgIndex('app_releases_platform_code_idx').on(t.platform, t.versionCode),
    uploadedByFk: foreignKey({
      name: 'app_releases_uploaded_by_fkey',
      columns: [t.uploadedBy],
      foreignColumns: [users.id]
    }).onDelete('set null')
  })
)

// ── Proyek Sistem (penjualan & pengembangan sistem/aplikasi) ───────────────
// Tarif peran = harga jual per hari kerja; biaya internal opsional untuk
// perkiraan margin (tidak pernah tampil di dokumen klien).
export const systemProjectStageEnum = pgEnum('system_project_stage', [
  'prospect',
  'quote',
  'deal',
  'development',
  'uat',
  'handover',
  'maintenance',
  'lost',
  'cancelled'
])
export const systemQuoteStatusEnum = pgEnum('system_quote_status', [
  'draft',
  'sent',
  'approved',
  'replaced',
  'rejected'
])
export const recurringCycleEnum = pgEnum('recurring_cycle', ['monthly', 'yearly'])

export const systemRoles = pgTable('system_roles', {
  id: serial('id').primaryKey(),
  name: text('name').notNull(),
  description: text('description'),
  dayRate: integer('day_rate').notNull().default(0),
  dayCost: integer('day_cost'),
  active: boolean('active').notNull().default(true),
  sortOrder: integer('sort_order').notNull().default(0),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

export const systemModuleTemplates = pgTable('system_module_templates', {
  id: serial('id').primaryKey(),
  name: text('name').notNull(),
  category: text('category'),
  description: text('description'),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

export const systemModuleTemplateRoles = pgTable(
  'system_module_template_roles',
  {
    id: serial('id').primaryKey(),
    templateId: integer('template_id')
      .notNull()
      .references(() => systemModuleTemplates.id, { onDelete: 'cascade' }),
    roleId: integer('role_id')
      .notNull()
      .references(() => systemRoles.id, { onDelete: 'restrict' }),
    days: real('days').notNull().default(1),
    sortOrder: integer('sort_order').notNull().default(0)
  },
  (t) => ({
    templateIdx: pgIndex('system_module_template_roles_template_id_idx').on(t.templateId)
  })
)

export const systemProjects = pgTable(
  'system_projects',
  {
    id: serial('id').primaryKey(),
    name: text('name').notNull(),
    customerName: text('customer_name').notNull(),
    customerId: integer('customer_id').references(() => customers.id, { onDelete: 'set null' }),
    customerContact: text('customer_contact'),
    customerAddress: text('customer_address'),
    picName: text('pic_name'),
    kind: text('kind'),
    description: text('description'),
    stage: systemProjectStageEnum('stage').notNull().default('prospect'),
    estimatedValue: integer('estimated_value'),
    nextAction: text('next_action'),
    nextActionDate: date('next_action_date'),
    contractNumber: text('contract_number'),
    startedAt: date('started_at'),
    targetHandoverAt: date('target_handover_at'),
    handoverAt: date('handover_at'),
    team: text('team'),
    notes: text('notes'),
    // 'sale' = dijual ke klien (penawaran → kontrak → termin);
    // 'investment' = dibangun dengan modal sendiri lalu diserahkan ke partner.
    businessModel: text('business_model').notNull().default('sale'),
    // Skema kesepakatan dengan partner (bagi hasil, setoran tetap, dll.) — teks bebas.
    partnerTerms: text('partner_terms'),
    // Isian template skema (setoran minimum, % bagi hasil, beli putus, …) — lihat utils/systemInvestment.js.
    partnerScheme: jsonb('partner_scheme'),
    // Nilai kerja tim sendiri (non-kas) yang ikut ditanam, untuk hitung balik modal.
    laborValue: integer('labor_value'),
    // Bagi hasil dengan rekan kerja (proyek dijual): { partnerName, sharePercent,
    // reserve, reserveUntil, reserveClosedAt, notes } — lihat utils/revenueShare.js.
    revenueShare: jsonb('revenue_share'),
    createdAt: timestamp('created_at').notNull().defaultNow(),
    updatedAt: timestamp('updated_at').notNull().defaultNow()
  },
  (t) => ({
    stageIdx: pgIndex('system_projects_stage_idx').on(t.stage)
  })
)

// Hasil yang diterima dari sistem investasi (bagi hasil, setoran tetap, dividen,
// beli putus, …). Dihitung sebagai pendapatan & kas masuk pada tanggalnya.
export const systemInvestmentReturns = pgTable(
  'system_investment_returns',
  {
    id: serial('id').primaryKey(),
    projectId: integer('project_id')
      .notNull()
      .references(() => systemProjects.id, { onDelete: 'cascade' }),
    date: date('date').notNull(),
    amount: integer('amount').notNull().default(0),
    kind: text('kind').notNull().default('profit_share'),
    period: text('period'),
    notes: text('notes'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    projectIdx: pgIndex('system_investment_returns_project_id_idx').on(t.projectId),
    dateIdx: pgIndex('system_investment_returns_date_idx').on(t.date)
  })
)

export const systemQuotes = pgTable(
  'system_quotes',
  {
    id: serial('id').primaryKey(),
    projectId: integer('project_id')
      .notNull()
      .references(() => systemProjects.id, { onDelete: 'cascade' }),
    number: text('number').notNull(),
    version: integer('version').notNull().default(1),
    status: systemQuoteStatusEnum('status').notNull().default('draft'),
    validUntil: date('valid_until'),
    recurringCycle: recurringCycleEnum('recurring_cycle').notNull().default('monthly'),
    discount: integer('discount').notNull().default(0),
    changeNote: text('change_note'),
    terms: text('terms'),
    sentAt: timestamp('sent_at'),
    approvedAt: timestamp('approved_at'),
    createdAt: timestamp('created_at').notNull().defaultNow(),
    updatedAt: timestamp('updated_at').notNull().defaultNow()
  },
  (t) => ({
    projectIdx: pgIndex('system_quotes_project_id_idx').on(t.projectId),
    numberVersionUniq: uniqueIndex('system_quotes_number_version_uidx').on(t.number, t.version)
  })
)

export const systemQuoteModules = pgTable(
  'system_quote_modules',
  {
    id: serial('id').primaryKey(),
    quoteId: integer('quote_id')
      .notNull()
      .references(() => systemQuotes.id, { onDelete: 'cascade' }),
    templateId: integer('template_id').references(() => systemModuleTemplates.id, { onDelete: 'set null' }),
    name: text('name').notNull(),
    description: text('description'),
    sortOrder: integer('sort_order').notNull().default(0)
  },
  (t) => ({
    quoteIdx: pgIndex('system_quote_modules_quote_id_idx').on(t.quoteId)
  })
)

// Tarif & biaya disalin dari peran saat ditambahkan: penawaran menyimpan
// angkanya sendiri, perubahan di Pengaturan tidak mengubah penawaran lama.
export const systemQuoteModuleRoles = pgTable(
  'system_quote_module_roles',
  {
    id: serial('id').primaryKey(),
    moduleId: integer('module_id')
      .notNull()
      .references(() => systemQuoteModules.id, { onDelete: 'cascade' }),
    roleId: integer('role_id').references(() => systemRoles.id, { onDelete: 'set null' }),
    roleName: text('role_name').notNull(),
    days: real('days').notNull().default(1),
    dayRate: integer('day_rate').notNull().default(0),
    dayCost: integer('day_cost'),
    sortOrder: integer('sort_order').notNull().default(0)
  },
  (t) => ({
    moduleIdx: pgIndex('system_quote_module_roles_module_id_idx').on(t.moduleId)
  })
)

export const systemQuoteFixedItems = pgTable(
  'system_quote_fixed_items',
  {
    id: serial('id').primaryKey(),
    quoteId: integer('quote_id')
      .notNull()
      .references(() => systemQuotes.id, { onDelete: 'cascade' }),
    name: text('name').notNull(),
    amount: integer('amount').notNull().default(0),
    sortOrder: integer('sort_order').notNull().default(0)
  },
  (t) => ({
    quoteIdx: pgIndex('system_quote_fixed_items_quote_id_idx').on(t.quoteId)
  })
)

export const systemQuoteRecurringItems = pgTable(
  'system_quote_recurring_items',
  {
    id: serial('id').primaryKey(),
    quoteId: integer('quote_id')
      .notNull()
      .references(() => systemQuotes.id, { onDelete: 'cascade' }),
    name: text('name').notNull(),
    description: text('description'),
    amount: integer('amount').notNull().default(0),
    costAmount: integer('cost_amount'),
    sortOrder: integer('sort_order').notNull().default(0)
  },
  (t) => ({
    quoteIdx: pgIndex('system_quote_recurring_items_quote_id_idx').on(t.quoteId)
  })
)

export const systemQuoteTerms = pgTable(
  'system_quote_terms',
  {
    id: serial('id').primaryKey(),
    quoteId: integer('quote_id')
      .notNull()
      .references(() => systemQuotes.id, { onDelete: 'cascade' }),
    label: text('label').notNull(),
    trigger: text('trigger'),
    percent: real('percent').notNull().default(0),
    sortOrder: integer('sort_order').notNull().default(0)
  },
  (t) => ({
    quoteIdx: pgIndex('system_quote_terms_quote_id_idx').on(t.quoteId)
  })
)

// ---------- Proyek Sistem: pelaksanaan (tahap 2) ----------

// Termin pembayaran proyek. Dibuat dari usulan termin penawaran yang disetujui
// saat kontrak dibuat, atau dari change request yang disetujui.
// Alur: planned → invoiced (nomor invoice) → paid (nomor kwitansi, urutan KWT bersama).
export const systemProjectPayments = pgTable(
  'system_project_payments',
  {
    id: serial('id').primaryKey(),
    projectId: integer('project_id')
      .notNull()
      .references(() => systemProjects.id, { onDelete: 'cascade' }),
    quoteId: integer('quote_id').references(() => systemQuotes.id, { onDelete: 'set null' }),
    changeRequestId: integer('change_request_id'),
    label: text('label').notNull(),
    trigger: text('trigger'),
    percent: real('percent'),
    amount: integer('amount').notNull().default(0),
    status: text('status').notNull().default('planned'),
    dueDate: date('due_date'),
    invoiceNumber: text('invoice_number'),
    invoicedAt: date('invoiced_at'),
    paidAt: date('paid_at'),
    paidMethod: text('paid_method'),
    receiptNumber: text('receipt_number'),
    notes: text('notes'),
    sortOrder: integer('sort_order').notNull().default(0),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    projectIdx: pgIndex('system_project_payments_project_id_idx').on(t.projectId),
    invoiceUniq: uniqueIndex('system_project_payments_invoice_uidx').on(t.invoiceNumber),
    receiptUniq: uniqueIndex('system_project_payments_receipt_uidx').on(t.receiptNumber)
  })
)

// Invoice termin yang dibatalkan. Tanpa foreign key: barisnya tetap ada walau termin atau
// proyeknya dihapus, supaya nomor INVS dan KWT yang pernah keluar tidak dipakai dokumen lain.
export const systemVoidedInvoices = pgTable(
  'system_voided_invoices',
  {
    id: serial('id').primaryKey(),
    projectId: integer('project_id').notNull(),
    paymentId: integer('payment_id').notNull(),
    invoiceNumber: text('invoice_number').notNull(),
    receiptNumber: text('receipt_number'),
    label: text('label').notNull(),
    amount: integer('amount').notNull(),
    invoicedAt: date('invoiced_at'),
    voidedAt: timestamp('voided_at').notNull().defaultNow()
  },
  (t) => ({
    invoiceUniq: uniqueIndex('system_voided_invoices_invoice_uidx').on(t.invoiceNumber)
  })
)

// Perubahan lingkup setelah kontrak. Disetujui → tambah modul & termin.
export const systemChangeRequests = pgTable(
  'system_change_requests',
  {
    id: serial('id').primaryKey(),
    projectId: integer('project_id')
      .notNull()
      .references(() => systemProjects.id, { onDelete: 'cascade' }),
    seq: integer('seq').notNull().default(1),
    title: text('title').notNull(),
    description: text('description'),
    days: real('days'),
    amount: integer('amount').notNull().default(0),
    status: text('status').notNull().default('proposed'),
    requestedBy: text('requested_by'),
    decidedAt: date('decided_at'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    projectIdx: pgIndex('system_change_requests_project_id_idx').on(t.projectId)
  })
)

// Modul yang dikerjakan (salinan dari penawaran disetujui + CR) dengan progres.
export const systemProjectModules = pgTable(
  'system_project_modules',
  {
    id: serial('id').primaryKey(),
    projectId: integer('project_id')
      .notNull()
      .references(() => systemProjects.id, { onDelete: 'cascade' }),
    changeRequestId: integer('change_request_id').references(() => systemChangeRequests.id, { onDelete: 'set null' }),
    name: text('name').notNull(),
    description: text('description'),
    price: integer('price').notNull().default(0),
    days: real('days').notNull().default(0),
    progress: integer('progress').notNull().default(0),
    assignee: text('assignee'),
    sortOrder: integer('sort_order').notNull().default(0),
    updatedAt: timestamp('updated_at').notNull().defaultNow()
  },
  (t) => ({
    projectIdx: pgIndex('system_project_modules_project_id_idx').on(t.projectId)
  })
)

// Dokumen proyek: file (MinIO) atau tautan (Drive, Figma, repo…).
export const systemProjectDocuments = pgTable(
  'system_project_documents',
  {
    id: serial('id').primaryKey(),
    projectId: integer('project_id')
      .notNull()
      .references(() => systemProjects.id, { onDelete: 'cascade' }),
    title: text('title').notNull(),
    kind: text('kind').notNull().default('other'),
    url: text('url'),
    filename: text('filename'),
    objectKey: text('object_key'),
    sizeBytes: integer('size_bytes'),
    contentType: text('content_type'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    projectIdx: pgIndex('system_project_documents_project_id_idx').on(t.projectId)
  })
)

// Tautan publik dokumen klien Proyek Sistem. kind: quote | invoice | receipt;
// refId = id penawaran (quote) atau id termin (invoice/receipt).
export const systemShareLinks = pgTable(
  'system_share_links',
  {
    id: serial('id').primaryKey(),
    kind: text('kind').notNull(),
    refId: integer('ref_id').notNull(),
    token: text('token').notNull(),
    expiresAt: timestamp('expires_at').notNull(),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    tokenUniq: uniqueIndex('system_share_links_token_uidx').on(t.token),
    refIdx: pgIndex('system_share_links_kind_ref_idx').on(t.kind, t.refId)
  })
)

// ---------- Langganan (tahap 3) ----------

// Biaya berulang setelah serah terima. Jatuh tempo = tanggal jangkar (BAST) tiap bulan/tahun.
// periodsBilled = jumlah periode yang sudah dibuatkan invoice; periode berikutnya
// jatuh tempo pada jangkar + periodsBilled × siklus.
export const subscriptions = pgTable(
  'subscriptions',
  {
    id: serial('id').primaryKey(),
    projectId: integer('project_id').references(() => systemProjects.id, { onDelete: 'set null' }),
    name: text('name').notNull(),
    customerName: text('customer_name').notNull(),
    customerId: integer('customer_id').references(() => customers.id, { onDelete: 'set null' }),
    customerContact: text('customer_contact'),
    cycle: recurringCycleEnum('cycle').notNull().default('monthly'),
    anchorDate: date('anchor_date').notNull(),
    periodsBilled: integer('periods_billed').notNull().default(0),
    status: text('status').notNull().default('active'),
    endDate: date('end_date'),
    notes: text('notes'),
    // Blokir otomatis (Coolify). Diisi dari default Pengaturan saat aplikasi pertama dihubungkan.
    blockEnabled: boolean('block_enabled').notNull().default(true),
    blockWarnDays: integer('block_warn_days'),
    blockSuspendDays: integer('block_suspend_days'),
    blockMode: text('block_mode'),
    blockExemptUntil: date('block_exempt_until'),
    // Tampilkan halaman masa tenggang ke pengunjung situs klien (lewat Traefik).
    graceNotice: boolean('grace_notice').notNull().default(false),
    // Invoice terlama yang sudah diperingatkan; penangguhan wajib didahului peringatan.
    warnedInvoiceId: integer('warned_invoice_id'),
    warnedOn: date('warned_on'),
    suspendedAt: timestamp('suspended_at'),
    suspendedBy: text('suspended_by'),
    createdAt: timestamp('created_at').notNull().defaultNow(),
    updatedAt: timestamp('updated_at').notNull().defaultNow()
  },
  (t) => ({
    projectIdx: pgIndex('subscriptions_project_id_idx').on(t.projectId),
    statusIdx: pgIndex('subscriptions_status_idx').on(t.status)
  })
)

// Server Coolify yang Traefik-nya mengambil daftar domain ditangguhkan dari OCN
// (GET /api/public/traefik/<token>). Token: hash untuk mencari, versi terenkripsi untuk disalin admin.
export const coolifyServers = pgTable(
  'coolify_servers',
  {
    id: serial('id').primaryKey(),
    uuid: text('uuid').notNull(),
    name: text('name').notNull(),
    tokenHash: text('token_hash').notNull(),
    tokenEnc: text('token_enc').notNull(),
    // Kosong = tanpa certResolver (server memakai sertifikat sendiri / DNS challenge).
    certResolver: text('cert_resolver').notNull().default('letsencrypt'),
    lastFetchAt: timestamp('last_fetch_at'),
    // Uji sementara: domain ini dibelokkan sampai testUntil.
    testDomains: jsonb('test_domains'),
    testUntil: timestamp('test_until'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    uuidUniq: uniqueIndex('coolify_servers_uuid_uidx').on(t.uuid),
    tokenUniq: uniqueIndex('coolify_servers_token_hash_uidx').on(t.tokenHash)
  })
)

// Aplikasi Coolify milik sendiri (OCN, demo): tidak dihitung "belum ditagih".
export const coolifyOwnApps = pgTable('coolify_own_apps', {
  uuid: text('uuid').primaryKey(),
  createdAt: timestamp('created_at').notNull().defaultNow()
})

// Tindakan manual dari halaman Server Coolify. action: start | stop | restart
export const coolifyAppLogs = pgTable(
  'coolify_app_logs',
  {
    id: serial('id').primaryKey(),
    uuid: text('uuid').notNull(),
    action: text('action').notNull(),
    actor: text('actor').notNull(),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({ uuidIdx: pgIndex('coolify_app_logs_uuid_idx').on(t.uuid, t.id) })
)

// Aplikasi Coolify milik langganan. Satu aplikasi hanya boleh milik satu langganan.
// suspendedMode: null = berjalan, 'traefik' | 'env' | 'stop' = cara saat ditangguhkan.
export const subscriptionApps = pgTable(
  'subscription_apps',
  {
    id: serial('id').primaryKey(),
    subscriptionId: integer('subscription_id')
      .notNull()
      .references(() => subscriptions.id, { onDelete: 'cascade' }),
    uuid: text('uuid').notNull(),
    name: text('name').notNull(),
    domain: text('domain'),
    // Semua alamat aplikasi, mis. ["https://a.com", "https://www.a.com"].
    domains: jsonb('domains'),
    serverId: integer('server_id').references(() => coolifyServers.id, { onDelete: 'set null' }),
    suspendedMode: text('suspended_mode'),
    // Cara Traefik: kapan daftar berubah, dan kapan server mengambil perubahan itu.
    routeChangedAt: timestamp('route_changed_at'),
    routeAppliedAt: timestamp('route_applied_at'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    uuidUniq: uniqueIndex('subscription_apps_uuid_uidx').on(t.uuid),
    subIdx: pgIndex('subscription_apps_subscription_id_idx').on(t.subscriptionId)
  })
)

// action: warn | suspend | resume | simulate | error
export const subscriptionServiceLogs = pgTable(
  'subscription_service_logs',
  {
    id: serial('id').primaryKey(),
    subscriptionId: integer('subscription_id')
      .notNull()
      .references(() => subscriptions.id, { onDelete: 'cascade' }),
    action: text('action').notNull(),
    detail: text('detail').notNull(),
    actor: text('actor').notNull().default('Sistem'),
    // Cara Traefik: detik sampai server mengambil perubahan ini.
    appliedSeconds: integer('applied_seconds'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    subIdx: pgIndex('subscription_service_logs_sub_idx').on(t.subscriptionId, t.createdAt)
  })
)

// Tarif saat ini (dipakai untuk periode berikutnya yang belum ditagih).
export const subscriptionItems = pgTable(
  'subscription_items',
  {
    id: serial('id').primaryKey(),
    subscriptionId: integer('subscription_id')
      .notNull()
      .references(() => subscriptions.id, { onDelete: 'cascade' }),
    name: text('name').notNull(),
    description: text('description'),
    amount: integer('amount').notNull().default(0),
    costAmount: integer('cost_amount').notNull().default(0),
    sortOrder: integer('sort_order').notNull().default(0)
  },
  (t) => ({
    subIdx: pgIndex('subscription_items_subscription_id_idx').on(t.subscriptionId)
  })
)

// Riwayat & jadwal perubahan tarif (manual). scheduled → applied saat periode
// effectiveFrom ditagih; invoice yang sudah terbit tidak berubah.
export const subscriptionRateChanges = pgTable(
  'subscription_rate_changes',
  {
    id: serial('id').primaryKey(),
    subscriptionId: integer('subscription_id')
      .notNull()
      .references(() => subscriptions.id, { onDelete: 'cascade' }),
    effectiveFrom: date('effective_from').notNull(),
    noticeDate: date('notice_date').notNull(),
    oldAmount: integer('old_amount').notNull().default(0),
    newAmount: integer('new_amount').notNull().default(0),
    oldItems: jsonb('old_items').notNull(),
    newItems: jsonb('new_items').notNull(),
    reason: text('reason'),
    status: text('status').notNull().default('scheduled'),
    appliedAt: timestamp('applied_at'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    subIdx: pgIndex('subscription_rate_changes_subscription_id_idx').on(t.subscriptionId)
  })
)

// Invoice langganan: satu per klien per tanggal jatuh tempo (gabungan beberapa langganan).
export const subscriptionInvoices = pgTable(
  'subscription_invoices',
  {
    id: serial('id').primaryKey(),
    number: text('number').notNull(),
    customerKey: text('customer_key').notNull(),
    customerName: text('customer_name').notNull(),
    issueDate: date('issue_date').notNull(),
    dueDate: date('due_date').notNull(),
    total: integer('total').notNull().default(0),
    status: text('status').notNull().default('unpaid'),
    paidAt: date('paid_at'),
    paidMethod: text('paid_method'),
    receiptNumber: text('receipt_number'),
    voidedAt: timestamp('voided_at'),
    createdAt: timestamp('created_at').notNull().defaultNow()
  },
  (t) => ({
    numberUniq: uniqueIndex('subscription_invoices_number_uidx').on(t.number),
    receiptUniq: uniqueIndex('subscription_invoices_receipt_uidx').on(t.receiptNumber),
    dueIdx: pgIndex('subscription_invoices_due_idx').on(t.dueDate),
    customerDueIdx: pgIndex('subscription_invoices_customer_due_idx').on(t.customerKey, t.dueDate)
  })
)

export const subscriptionInvoiceLines = pgTable(
  'subscription_invoice_lines',
  {
    id: serial('id').primaryKey(),
    invoiceId: integer('invoice_id')
      .notNull()
      .references(() => subscriptionInvoices.id, { onDelete: 'cascade' }),
    subscriptionId: integer('subscription_id').references(() => subscriptions.id, { onDelete: 'set null' }),
    periodIndex: integer('period_index').notNull(),
    periodStart: date('period_start').notNull(),
    periodEnd: date('period_end').notNull(),
    name: text('name').notNull(),
    description: text('description'),
    amount: integer('amount').notNull().default(0),
    sortOrder: integer('sort_order').notNull().default(0)
  },
  (t) => ({
    invoiceIdx: pgIndex('subscription_invoice_lines_invoice_id_idx').on(t.invoiceId),
    subPeriodIdx: pgIndex('subscription_invoice_lines_sub_period_idx').on(t.subscriptionId, t.periodIndex)
  })
)

// Sambungan Claude (MCP). Satu baris = satu izin yang diberikan user lewat halaman
// /oauth/authorize. Kode & token hanya disimpan sebagai hash SHA-256.
export const mcpGrants = pgTable(
  'mcp_grants',
  {
    id: serial('id').primaryKey(),
    userId: integer('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    clientName: text('client_name').notNull(),
    clientHash: text('client_hash').notNull(),
    canWrite: boolean('can_write').notNull().default(false),
    // Terisi hanya di antara persetujuan dan penukaran kode.
    codeHash: text('code_hash'),
    codeChallenge: text('code_challenge'),
    redirectUri: text('redirect_uri'),
    codeExpiresAt: timestamp('code_expires_at', { withTimezone: true }),
    accessHash: text('access_hash'),
    accessExpiresAt: timestamp('access_expires_at', { withTimezone: true }),
    refreshHash: text('refresh_hash'),
    // Refresh token sebelumnya: dipakai ulang = kemungkinan bocor, izin dicabut.
    previousRefreshHash: text('previous_refresh_hash'),
    refreshedAt: timestamp('refreshed_at', { withTimezone: true }),
    refreshExpiresAt: timestamp('refresh_expires_at', { withTimezone: true }),
    lastUsedAt: timestamp('last_used_at', { withTimezone: true }),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow()
  },
  (t) => ({
    userIdx: pgIndex('mcp_grants_user_id_idx').on(t.userId),
    codeUniq: uniqueIndex('mcp_grants_code_hash_uidx').on(t.codeHash),
    accessUniq: uniqueIndex('mcp_grants_access_hash_uidx').on(t.accessHash),
    refreshUniq: uniqueIndex('mcp_grants_refresh_hash_uidx').on(t.refreshHash),
    previousRefreshIdx: pgIndex('mcp_grants_previous_refresh_hash_idx').on(t.previousRefreshHash)
  })
)

// Akses perangkat yang dipasang di proyek CCTV. Password hanya disimpan terenkripsi (utils/secretBox.js).
export const projectAccesses = pgTable(
  'project_accesses',
  {
    id: serial('id').primaryKey(),
    productId: integer('product_id')
      .notNull()
      .references(() => products.id, { onDelete: 'cascade' }),
    kind: text('kind').notNull(), // recorder | camera | wifi | app | server | technician | other
    name: text('name').notNull(),
    address: text('address'),
    port: text('port'),
    username: text('username'),
    // Null bila tidak ada password, atau sudah dihapus karena OCN tidak menyimpan salinan.
    passwordEnc: text('password_enc'),
    // Password bawaan pabrik atau terlalu umum; dihitung saat disimpan.
    passwordWeak: boolean('password_weak').notNull().default(false),
    passwordClearedAt: timestamp('password_cleared_at', { withTimezone: true }),
    serialNumber: text('serial_number'),
    location: text('location'),
    notes: text('notes'),
    // false = khusus OCN, tidak ikut diserahkan ke pelanggan.
    handover: boolean('handover').notNull().default(true),
    // Perubahan alamat, username, atau password membuat pelanggan perlu menerima ulang.
    changedAt: timestamp('changed_at', { withTimezone: true }).notNull().defaultNow(),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow()
  },
  (t) => ({
    productIdx: pgIndex('project_accesses_product_id_idx').on(t.productId)
  })
)

// Password lama tetap tersimpan supaya perangkat yang belum sempat diganti masih bisa dibuka.
export const projectAccessPasswords = pgTable(
  'project_access_passwords',
  {
    id: serial('id').primaryKey(),
    accessId: integer('access_id')
      .notNull()
      .references(() => projectAccesses.id, { onDelete: 'cascade' }),
    username: text('username'),
    passwordEnc: text('password_enc').notNull(),
    replacedBy: text('replaced_by').notNull(),
    replacedAt: timestamp('replaced_at', { withTimezone: true }).notNull().defaultNow()
  },
  (t) => ({
    accessIdx: pgIndex('project_access_passwords_access_id_idx').on(t.accessId)
  })
)

// Serah terima akses ke pelanggan. Tautan dan kodenya hanya disimpan sebagai hash.
export const projectHandovers = pgTable(
  'project_handovers',
  {
    id: serial('id').primaryKey(),
    productId: integer('product_id')
      .notNull()
      .references(() => products.id, { onDelete: 'cascade' }),
    number: text('number'), // STA-2612-004, terisi saat ditandatangani
    recipientName: text('recipient_name').notNull(),
    recipientRole: text('recipient_role'),
    recipientPhone: text('recipient_phone'),
    // Salinan daftar akses tanpa password: [{ accessId, kind, name, address, port, username, serialNumber }]
    items: jsonb('items').notNull(),
    statements: jsonb('statements').notNull(),
    keepCopy: boolean('keep_copy').notNull().default(true),
    // Hanya bila keepCopy=false: password untuk halaman pelanggan sampai tautan tertutup.
    revealEnc: text('reveal_enc'),
    revealUntil: timestamp('reveal_until', { withTimezone: true }),
    tokenHash: text('token_hash'),
    codeHash: text('code_hash'),
    codeAttempts: integer('code_attempts').notNull().default(0),
    linkExpiresAt: timestamp('link_expires_at', { withTimezone: true }),
    sentAt: timestamp('sent_at', { withTimezone: true }),
    // Berapa kali pelanggan meminta ulang setelah menerima.
    resendCount: integer('resend_count').notNull().default(0),
    signerName: text('signer_name'),
    // Jalur SVG tanda tangan pada bidang 320 x 120.
    signature: text('signature'),
    signedVia: text('signed_via'), // link | onsite
    signedAt: timestamp('signed_at', { withTimezone: true }),
    createdBy: text('created_by').notNull(),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow()
  },
  (t) => ({
    productIdx: pgIndex('project_handovers_product_id_idx').on(t.productId),
    numberUniq: uniqueIndex('project_handovers_number_uidx').on(t.number),
    tokenUniq: uniqueIndex('project_handovers_token_hash_uidx').on(t.tokenHash)
  })
)

export const projectAccessLogs = pgTable(
  'project_access_logs',
  {
    id: serial('id').primaryKey(),
    productId: integer('product_id')
      .notNull()
      .references(() => products.id, { onDelete: 'cascade' }),
    accessId: integer('access_id'),
    summary: text('summary').notNull(),
    actor: text('actor').notNull(),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow()
  },
  (t) => ({
    productIdx: pgIndex('project_access_logs_product_id_idx').on(t.productId, t.id)
  })
)

// Nilai stok di akhir tiap hari. Jumlah stok hanya disimpan keadaan terakhirnya,
// jadi neraca tanggal lampau memakai catatan ini. Ditulis server/plugins/stock-value-schedule.js.
export const stockValues = pgTable('stock_values', {
  date: date('date').primaryKey(),
  goods: integer('goods').notNull().default(0),
  supplies: integer('supplies').notNull().default(0),
  updatedAt: timestamp('updated_at', { withTimezone: true }).notNull().defaultNow()
})
