import { test } from 'node:test'
import assert from 'node:assert/strict'
import { PDFDocument, StandardFonts } from 'pdf-lib'
import { footerLines } from '../../server/utils/docPdfLegacy.js'
import { safe } from '../../server/utils/pdfText.js'
import { buildInvoicePdf } from '../../server/utils/invoicePdf.js'
import { buildRabQuotePdf } from '../../server/utils/rabQuotePdf.js'

const business = { name: 'OCN Networks', address: 'Jl. Contoh 12, Denpasar', phone: '0812', footer: 'Terima kasih.' }
const item = (i, over = {}) => ({
  name: `Kamera IP 4MP ColorVu titik ${i}`,
  lineType: i % 4 === 0 ? 'service' : 'catalog',
  quantity: 2,
  unit: 'unit',
  unitPrice: 1050000,
  amount: 2100000,
  ...over
})

function invoice(n, over = {}) {
  const items = Array.from({ length: n }, (_, i) => item(i + 1))
  return {
    invoiceNumber: 'INV-202612-0004',
    date: '2026-12-01',
    title: 'Pemasangan CCTV Villa Kerobokan',
    customerName: 'Bapak Made Sutrisna',
    paymentStatus: 'paid',
    paymentStatusLabel: 'Lunas',
    paymentMethodLabel: 'Transfer',
    paidAt: '2026-12-14',
    dueDate: null,
    notes: 'Garansi 1 tahun.',
    sections: [{ key: 'rab', title: 'Item RAB', items }],
    subtotal: n * 2100000,
    discount: 100000,
    discountLabel: 'Diskon',
    downPayment: 1000000,
    total: n * 2100000 - 1100000,
    city: 'Denpasar',
    receipts: [
      { number: 'KWT/2611/0007', kind: 'dp', date: '2026-11-20', amount: 1000000 },
      { number: 'KWT/2612/0002', kind: 'settlement', date: '2026-12-14', amount: n * 2100000 - 1100000 }
    ],
    official: {
      title: 'INVOICE',
      greeting: 'Dengan hormat,',
      intro: 'Bersama ini kami sampaikan tagihan untuk Pemasangan CCTV Villa Kerobokan sebagai berikut:',
      terms: ['Transfer ke BCA 123-456-7890 a.n. OCN Networks.'],
      closing: 'Demikian invoice ini kami sampaikan. Atas perhatian dan kerjasamanya, kami ucapkan terima kasih.',
      signOff: 'Hormat kami,',
      signer: 'Wayan Sudarma',
      signHint: '(tanda tangan / stempel)'
    },
    business,
    ...over
  }
}

function quote(n, over = {}) {
  const items = Array.from({ length: n }, (_, i) => item(i + 1))
  return {
    quoteNumber: 'RAB-0012',
    date: '2026-11-18',
    customerName: 'Bapak Made',
    title: 'Pemasangan CCTV Villa',
    notes: 'Survei 17 Nov',
    jobTypeLabel: 'Pasang baru',
    items,
    total: n * 2100000,
    city: 'Denpasar',
    official: { title: 'SURAT PENAWARAN HARGA', terms: ['Bukan invoice.'], closing: 'Demikian.', signer: 'Wayan' },
    business,
    ...over
  }
}

async function pages(bytes) {
  const pdf = await PDFDocument.load(bytes)
  return pdf.getPages().map((p) => {
    const { width, height } = p.getSize()
    return [Math.round(width), Math.round(height)]
  })
}

for (const style of ['ringkas', 'resmi']) {
  test(`invoice ${style}: A4 satu halaman untuk item sedikit`, async () => {
    assert.deepEqual(await pages(await buildInvoicePdf(invoice(6), { style })), [[595, 842]])
  })

  test(`invoice ${style}: 50 item berlanjut ke halaman berikut`, async () => {
    const p = await pages(await buildInvoicePdf(invoice(50), { style }))
    assert.ok(p.length >= 2, `halaman: ${p.length}`)
  })

  test(`penawaran ${style}: 50 item berlanjut, belum lunas & paket tidak crash`, async () => {
    assert.ok((await pages(await buildRabQuotePdf(quote(50), { style }))).length >= 2)
    await buildRabQuotePdf(quote(3, { docLabel: 'Paket', customerName: '', jobTypeLabel: null, official: undefined }), { style })
    await buildInvoicePdf(invoice(3, { paymentStatus: 'unpaid', paidAt: null, dueDate: '2026-12-08', receipts: [] }), { style })
  })

  test(`${style}: teks di luar WinAnsi tidak membuat PDF gagal`, async () => {
    const bytes = await buildInvoicePdf(
      invoice(2, { customerName: 'Bu Sinta 😀', sections: [{ title: 'Item ≈', items: [item(1, { name: 'Kamera → 4MP ✓ 📷' })] }] }),
      { style }
    )
    assert.equal((await pages(bytes)).length, 1)
  })
}

test('kaki dokumen multi-baris: dipecah per baris, tanpa tanda tanya', async () => {
  const font = await (await PDFDocument.create()).embedFont(StandardFonts.Helvetica)
  assert.equal(safe(font, 'Terima kasih 🙏\r\nBCA 123\tOCN'), 'Terima kasih  BCA 123 OCN')
  assert.equal(safe(font, '❤️ OK'), ' OK')
  assert.deepEqual(footerLines('Terima kasih.\n\nBCA 123 a.n. OCN\nWA 0812\nIG @ocn'), [
    'Terima kasih.',
    'BCA 123 a.n. OCN',
    'WA 0812 · IG @ocn'
  ])
  const bytes = await buildInvoicePdf(invoice(2, { business: { ...business, footer: 'Baris satu\nBaris dua 🙏' } }))
  assert.equal((await pages(bytes)).length, 1)
})

test('nama-nama gaya lama tetap diterima (official/compact)', async () => {
  assert.equal((await pages(await buildInvoicePdf(invoice(2), { style: 'official' }))).length, 1)
  assert.equal((await pages(await buildRabQuotePdf(quote(2)))).length, 1)
})

test('desain dokumen: legacy bawaan, new dipakai bila dipilih', async () => {
  const base = invoice(3)
  const pdf = async (design, style) => Buffer.from(await buildInvoicePdf({ ...base, business: { ...business, design } }, { style }))
  for (const style of ['ringkas', 'resmi']) {
    const [none, legacy, next, odd] = await Promise.all([undefined, 'legacy', 'new', 'aneh'].map((d) => pdf(d, style)))
    assert.equal(none.length, legacy.length)
    assert.equal(odd.length, legacy.length)
    assert.notEqual(next.length, legacy.length)
    assert.deepEqual(await pages(next), [[595, 842]])
  }
})
