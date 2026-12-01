import { test } from 'node:test'
import assert from 'node:assert/strict'
import { formatDocDate, formatDocIDR, invoiceDoc, quoteDoc } from '../../utils/docModel.js'

const business = { name: 'OCN Networks', address: 'Jl. Contoh 12\nDenpasar', phone: '0812', footer: 'Terima kasih.' }

function invoice(over = {}) {
  return {
    invoiceNumber: 'INV-202612-0004',
    date: '2026-12-01',
    title: 'Pemasangan CCTV Villa',
    customerName: 'Bapak Made',
    paymentStatus: 'unpaid',
    paymentStatusLabel: 'Belum lunas',
    paymentMethodLabel: null,
    paidAt: null,
    dueDate: '2026-12-08',
    notes: null,
    sections: [
      {
        key: 'rab',
        title: 'Item RAB',
        items: [
          { name: 'Kamera', lineType: 'catalog', quantity: 4, unit: 'unit', unitPrice: 1050000, amount: 4200000 },
          { name: 'Pasang', lineType: 'service', quantity: 4, unit: '', unitPrice: 250000, amount: 1000000 }
        ]
      },
      { key: 'extra', title: 'Item tambahan', items: [] },
      { key: 'lot', title: null, items: [{ name: 'Bahan habis pakai', lineType: 'catalog', quantity: 1, unit: 'lot', unitPrice: 50000, amount: 50000, note: 'Lot' }] }
    ],
    subtotal: 5250000,
    discount: 0,
    discountLabel: null,
    downPayment: 0,
    total: 5250000,
    city: 'Denpasar',
    receipts: [],
    official: { title: 'INVOICE', greeting: 'Dengan hormat,', intro: 'Bersama ini…', terms: ['Transfer BCA 123'], closing: 'Demikian.', signOff: 'Hormat kami,', signer: 'Wayan', signHint: '(ttd)' },
    business,
    ...over
  }
}

test('format angka & tanggal dokumen', () => {
  assert.equal(formatDocIDR(1050000), '1.050.000')
  assert.equal(formatDocIDR(0), '0')
  assert.equal(formatDocIDR(-5000), '-5.000')
  assert.equal(formatDocDate('2026-12-01'), '1 Desember 2026')
  assert.equal(formatDocDate('2026-12-01', true), '1 Des 2026')
  assert.equal(formatDocDate(null), '-')
})

test('invoice belum lunas: label, jatuh tempo, blok pembayaran, tanpa cap', () => {
  const d = invoiceDoc(invoice())
  assert.equal(d.bandWord, 'INVOICE')
  assert.equal(d.kindLabel, 'TAGIHAN')
  assert.deepEqual(d.badge, { text: 'BELUM LUNAS', tone: 'unpaid' })
  assert.equal(d.stamp, null)
  assert.deepEqual(d.right, { label: 'JATUH TEMPO', value: '8 Des 2026' })
  assert.deepEqual(d.project, { label: 'PROYEK', value: 'Pemasangan CCTV Villa' })
  assert.deepEqual(d.left, { title: 'PEMBAYARAN', lines: ['Transfer BCA 123'] })
  // tanpa diskon & DP: tidak ada baris di atas kotak
  assert.deepEqual(d.totals, [])
  assert.deepEqual(d.box, { label: 'TOTAL TAGIHAN', amount: '5.250.000' })
  assert.deepEqual(d.grand, { label: 'Total tagihan', value: 'Rp 5.250.000' })
  assert.equal(d.terbilang, 'Lima juta dua ratus lima puluh ribu rupiah')
  assert.equal(d.business.address, 'Jl. Contoh 12, Denpasar')
})

test('invoice: seksi kosong dibuang, nomor berlanjut, satuan bawaan', () => {
  const d = invoiceDoc(invoice())
  assert.deepEqual(d.sections.map((s) => s.title), ['Item RAB', null])
  assert.deepEqual(d.rows.map((r) => r.no), [1, 2, 3])
  const jasa = d.sections[0].items[1]
  assert.equal(jasa.service, true)
  assert.equal(jasa.unit, 'ls')
  assert.equal(jasa.qtyLabel, '4 ls')
  assert.equal(jasa.price, '250.000')
  assert.equal(d.sections[1].items[0].note, 'Lot')
})

test('invoice: diskon & satu kwitansi DP di label uang muka', () => {
  const d = invoiceDoc(
    invoice({
      discount: 250000,
      discountLabel: 'Diskon 5%',
      downPayment: 2000000,
      total: 3000000,
      receipts: [{ number: 'KWT/2611/0007', kind: 'dp', date: '2026-11-20', amount: 2000000 }]
    })
  )
  assert.deepEqual(d.totals, [
    { label: 'Subtotal', value: '5.250.000' },
    { label: 'Diskon 5%', value: '− 250.000' },
    { label: 'Uang muka · KWT/2611/0007', value: '− 2.000.000' }
  ])
  assert.deepEqual(d.box, { label: 'SISA TAGIHAN', amount: '3.000.000' })
})

test('invoice: label uang muka untuk 0 dan 2 kwitansi', () => {
  assert.equal(invoiceDoc(invoice({ downPayment: 1, total: 1 })).totals[1].label, 'Uang muka (DP)')
  const two = [
    { number: 'KWT/1', kind: 'dp', date: '2026-11-01', amount: 1 },
    { number: 'KWT/2', kind: 'dp', date: '2026-11-02', amount: 1 }
  ]
  assert.equal(invoiceDoc(invoice({ downPayment: 2, total: 1, receipts: two })).totals[1].label, 'Uang muka · 2 kwitansi')
})

test('invoice lunas: cap, tanggal lunas, kwitansi terkait, tanda tangan tanggal lunas', () => {
  const d = invoiceDoc(
    invoice({
      paymentStatus: 'paid',
      paymentStatusLabel: 'Lunas',
      paymentMethodLabel: 'Transfer',
      paidAt: '2026-12-14',
      downPayment: 2000000,
      total: 3250000,
      receipts: [
        { number: 'KWT/2611/0007', kind: 'dp', date: '2026-11-20', amount: 2000000 },
        { number: 'KWT/2612/0002', kind: 'settlement', date: '2026-12-14', amount: 3250000 }
      ]
    })
  )
  assert.equal(d.kindLabel, 'LUNAS')
  assert.deepEqual(d.badge, { text: 'LUNAS', tone: 'paid' })
  assert.deepEqual(d.stamp, { text: 'LUNAS' })
  assert.deepEqual(d.right, { label: 'TANGGAL LUNAS', value: '14 Des 2026' })
  assert.deepEqual(d.box, { label: 'TOTAL DIBAYAR', amount: '3.250.000' })
  assert.deepEqual(d.left, {
    title: 'KWITANSI TERKAIT',
    lines: [
      'KWT/2611/0007 · Uang muka · 20 Nov 2026 · Rp 2.000.000',
      'KWT/2612/0002 · Pelunasan · 14 Des 2026 · Rp 3.250.000'
    ]
  })
  assert.equal(d.sign.date, '14 Desember 2026')
  assert.equal(d.sign.place, 'Denpasar')
  assert.equal(d.sign.name, 'Wayan')
  assert.deepEqual(d.meta, [
    { label: 'No.', value: 'INV-202612-0004', mono: true },
    { label: 'Tanggal', value: '1 Desember 2026' },
    { label: 'Status', value: 'Lunas · Transfer' },
    { label: 'Dibayar', value: '14 Desember 2026' }
  ])
  assert.match(d.official.terms[0], /^Telah dibayar lunas\. Bukti pembayaran: kwitansi KWT\/2611\/0007, KWT\/2612\/0002\.$/)
})

test('invoice lunas tanpa kwitansi: blok kiri kembali ke pembayaran; penanda tangan bawaan nama usaha', () => {
  const d = invoiceDoc(invoice({ paymentStatus: 'paid', paidAt: '2026-12-14', official: {} }))
  assert.equal(d.left, null) // tanpa kwitansi & tanpa teks keterangan
  assert.equal(d.sign.name, 'OCN Networks')
  assert.equal(d.official.title, 'INVOICE')
})

function quote(over = {}) {
  return {
    quoteNumber: 'RAB-0012',
    date: '2026-11-18',
    customerName: 'Bapak Made',
    title: 'Pemasangan CCTV Villa',
    notes: 'Survei 17 Nov',
    jobTypeLabel: 'Pasang baru',
    items: [
      { name: 'Kamera', lineType: 'catalog', quantity: 4, unit: 'unit', unitPrice: 1050000, amount: 4200000 },
      { name: 'Pasang', lineType: 'service', quantity: 4, unit: 'titik', unitPrice: 250000, amount: 1000000 },
      { name: 'Kabel', lineType: 'catalog', quantity: 10, unit: 'meter', unitPrice: 9000, amount: 90000 }
    ],
    total: 5290000,
    city: 'Denpasar',
    official: { title: 'SURAT PENAWARAN HARGA', terms: ['Bukan invoice.'], signer: '' },
    business,
    ...over
  }
}

test('penawaran: barang & jasa dikelompokkan untuk ringkas, daftar datar untuk resmi', () => {
  const d = quoteDoc(quote())
  assert.equal(d.bandWord, 'PENAWARAN')
  assert.deepEqual(d.to, { label: 'KEPADA', name: 'Bapak Made' })
  assert.deepEqual(d.project, { label: 'PEKERJAAN', value: 'Pemasangan CCTV Villa' })
  assert.deepEqual(d.right, { label: 'JENIS PEKERJAAN', value: 'Pasang baru' })
  assert.deepEqual(d.sections.map((s) => [s.title, s.items.map((i) => i.name)]), [
    ['Barang', ['Kamera', 'Kabel']],
    ['Jasa', ['Pasang']]
  ])
  assert.deepEqual(d.rows.map((r) => `${r.no}:${r.name}`), ['1:Kamera', '2:Pasang', '3:Kabel'])
  assert.deepEqual(d.box, { label: 'TOTAL PENAWARAN', amount: '5.290.000' })
  assert.deepEqual(d.grand, { label: 'Total', value: 'Rp 5.290.000' })
  assert.deepEqual(d.left, { title: 'KETERANGAN', lines: ['Bukan invoice.'] })
  assert.equal(d.official.subtitle, 'Jenis pekerjaan: Pasang baru')
  assert.equal(d.badge, null)
  assert.equal(d.stamp, null)
  assert.equal(d.signInRingkas, false)
  assert.equal(d.sign.name, 'OCN Networks')
})

test('penawaran hanya jasa: satu seksi tanpa judul', () => {
  const d = quoteDoc(quote({ items: [quote().items[1]] }))
  assert.deepEqual(d.sections.map((s) => s.title), [null])
})

test('paket tanpa pelanggan', () => {
  const d = quoteDoc(quote({ docLabel: 'Paket', customerName: '', jobTypeLabel: null, official: undefined, quoteNumber: 'PKT-0003' }))
  assert.equal(d.bandWord, 'PAKET')
  assert.deepEqual(d.to, { label: 'PAKET', name: 'Pemasangan CCTV Villa' })
  assert.equal(d.project, null)
  assert.equal(d.right, null)
  assert.deepEqual(d.box, { label: 'HARGA PAKET', amount: '5.290.000' })
  assert.deepEqual(d.left.lines, ['Dokumen ini adalah daftar harga paket, bukan invoice.'])
  assert.equal(d.official.title, 'DAFTAR HARGA PAKET')
})
