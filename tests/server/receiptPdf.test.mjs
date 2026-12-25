import { test } from 'node:test'
import assert from 'node:assert/strict'
import { PDFDocument } from 'pdf-lib'
import { renderReceiptPdf } from '../../server/utils/receiptPdf.js'

const sample = {
  id: 1,
  number: 'KWT/2611/0007',
  kind: 'dp',
  kindLabel: 'UANG MUKA',
  issuedAt: '2026-11-30',
  voided: false,
  stamp: { text: 'DP', color: '#B45309' },
  business: { name: 'OCN NETWORKS', address: 'Jl. Contoh No. 1, Denpasar', phone: '0812-0000-0000' },
  from: 'Bapak Made Sutrisna — Villa Kerobokan',
  amount: 5000000,
  amountWords: 'Lima juta rupiah',
  purpose: 'Uang muka pemasangan CCTV 8 kamera · catatan yang cukup panjang supaya baris ini harus dibungkus ke baris kedua di PDF',
  method: 'Transfer',
  summaryTitle: 'RINGKASAN PROYEK',
  summary: {
    rows: [
      { label: 'Nilai proyek', value: 10000000 },
      { label: 'Dibayar s/d kwitansi ini', value: 5000000 },
      { label: 'Sisa tagihan', value: 5000000, strong: true }
    ],
    remaining: 5000000
  },
  city: 'Denpasar',
  signer: 'Admin OCN',
  footer: 'Kwitansi ini sah sebagai bukti pembayaran → diterbitkan oleh sistem OCN.'
}

async function load(bytes) {
  assert.equal(Buffer.from(bytes.slice(0, 4)).toString('latin1'), '%PDF')
  return PDFDocument.load(bytes)
}

test('PDF kwitansi A5 mendatar, satu halaman', async () => {
  const doc = await load(await renderReceiptPdf(sample))
  assert.equal(doc.getPageCount(), 1)
  const { width, height } = doc.getPage(0).getSize()
  assert.ok(Math.abs(width - 595.28) < 0.5, `width ${width}`)
  assert.ok(Math.abs(height - 419.53) < 0.5, `height ${height}`)
})

test('PDF kwitansi batal & pelunasan tanpa alamat tidak gagal', async () => {
  const voided = { ...sample, voided: true, stamp: { text: 'BATAL', color: '#7A8592' } }
  await load(await renderReceiptPdf(voided))
  const settlement = {
    ...sample,
    kind: 'settlement',
    kindLabel: 'PELUNASAN',
    stamp: { text: 'LUNAS', color: '#B42318' },
    business: { name: 'OCN', address: null, phone: null },
    amount: 0,
    amountWords: 'Nol rupiah'
  }
  await load(await renderReceiptPdf(settlement))
})

test('PDF kwitansi: legacy bawaan, New design bila dipilih', async () => {
  const make = async (design) => Buffer.from(await renderReceiptPdf({ ...sample, business: { ...sample.business, design } }))
  const [none, legacy, next] = await Promise.all([make(undefined), make('legacy'), make('new')])
  assert.equal(none.length, legacy.length)
  assert.notEqual(next.length, legacy.length)
  assert.equal((await load(next)).getPageCount(), 1)
})
