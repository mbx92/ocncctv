import { test } from 'node:test'
import assert from 'node:assert/strict'
import { PDFDocument } from 'pdf-lib'
import { renderHandoverPdf } from '../../server/utils/handoverPdf.js'
import { DEFAULT_STATEMENTS } from '../../utils/deviceAccess.js'

const item = (n, o = {}) => ({ accessId: n, kind: 'camera', name: `Kamera ${n}`, address: `192.168.1.${n}`, port: '80', username: 'admin', serialNumber: `F${n}`, password: 'Contoh#123', ...o })
const doc = (items, o = {}) => ({
  number: 'STA-2612-001', signedAt: '2026-12-23T05:42:00Z', signedVia: 'link', projectName: 'Pasang 16 kamera → gedung B', customerName: 'Sekolah Cendana',
  recipientName: 'Ratna Dewi', recipientRole: 'Kepala sarana', signerName: 'Ratna Dewi', businessName: 'OCN', statements: DEFAULT_STATEMENTS,
  signature: 'M20 60L40 30L70 90L100 30L140 80L200 50', items, ...o
})
const pages = async (bytes) => (await PDFDocument.load(bytes)).getPageCount()

test('bukti serah terima satu halaman A4', async () => {
  const pdf = await PDFDocument.load(await renderHandoverPdf(doc([item(1), item(2)])))
  assert.equal(pdf.getPageCount(), 1)
  assert.equal(Math.round(pdf.getPage(0).getHeight()), 842)
})

test('banyak perangkat pindah halaman', async () => {
  const many = Array.from({ length: 40 }, (_, i) => item(i + 1))
  assert.ok((await pages(await renderHandoverPdf(doc(many)))) >= 2)
  assert.ok((await pages(await renderHandoverPdf(doc(many), { passwords: true }))) >= 2)
})

test('password dengan tanda di luar huruf PDF tidak menggagalkan dokumen', async () => {
  assert.equal(await pages(await renderHandoverPdf(doc([item(1, { password: 'kunci→日本' }), item(2, { password: null, stale: true }), item(3, { address: '', port: '', username: '', serialNumber: null })]), { passwords: true })), 1)
})
