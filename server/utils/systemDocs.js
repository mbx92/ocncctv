import { quoteDoc, invoiceDoc, formatDocIDR, formatDocDate } from './docModel.js'

// Dokumen klien Proyek Sistem (dipakai web & PDF). Klien hanya melihat modul,
// biaya tetap, total, termin & biaya berulang — tanpa rincian peran, tarif,
// biaya internal, atau margin.

const rp = (n) => `Rp ${formatDocIDR(n)}`
const clean = (v) => {
  const s = String(v ?? '').trim()
  return s || null
}
const textLines = (v) => String(v ?? '').split('\n').map((s) => s.trim()).filter(Boolean)
const fmtPct = (p) => String(Math.round(Number(p) * 100) / 100).replace('.', ',')

function docLine(name, amount, unit, note, no) {
  return {
    no,
    name,
    service: true,
    qty: '1',
    unit,
    qtyLabel: `1 ${unit}`,
    price: formatDocIDR(amount),
    amount: formatDocIDR(amount),
    note: clean(note)
  }
}

// payload: { number, version, date, validUntil, customerName, projectName, modules[{name, description, price}],
//   fixedItems[{name, amount}], subtotal, discount, total, recurringItems[{name, amount}], recurringCycle,
//   terms[{label, trigger, percent, amount}], termsText, business, official, city }
export function systemQuoteDoc(q) {
  const base = quoteDoc({
    quoteNumber: q.version > 1 ? `${q.number} rev.${q.version - 1}` : q.number,
    date: q.date,
    customerName: q.customerName,
    title: q.projectName,
    items: [],
    total: q.total,
    official: q.official,
    city: q.city,
    business: q.business
  })
  let no = 0
  const modules = (q.modules || []).map((m) => docLine(m.name, m.price, 'modul', m.description, ++no))
  const fixed = (q.fixedItems || []).map((f) => docLine(f.name, f.amount, 'ls', null, ++no))
  const sections = [
    ...(modules.length ? [{ title: 'Modul pengembangan', items: modules }] : []),
    ...(fixed.length ? [{ title: 'Biaya lain', items: fixed }] : [])
  ]
  const totals = q.discount
    ? [
        { label: 'Subtotal', value: formatDocIDR(q.subtotal) },
        { label: 'Diskon', value: `− ${formatDocIDR(q.discount)}` }
      ]
    : []
  const cycle = q.recurringCycle === 'yearly' ? 'tahun' : 'bulan'
  const keterangan = [
    ...(q.terms || []).map((t) => `${t.label} ${fmtPct(t.percent)}%${t.trigger ? ` — ${t.trigger}` : ''}: ${rp(t.amount)}`),
    ...(q.recurringItems || []).map((r) => `${r.name}: ${rp(r.amount)} / ${cycle}, mulai serah terima (BAST)`),
    ...(q.validUntil ? [`Penawaran berlaku sampai ${formatDocDate(q.validUntil)}.`] : []),
    ...textLines(q.termsText)
  ]
  return {
    ...base,
    sections,
    rows: sections.flatMap((s) => s.items),
    totals,
    project: { label: 'PROYEK', value: clean(q.projectName) || '-' },
    right: q.validUntil ? { label: 'BERLAKU SAMPAI', value: formatDocDate(q.validUntil, true) } : null,
    left: keterangan.length ? { title: 'TERMIN & KETENTUAN', lines: keterangan } : base.left,
    official: {
      ...base.official,
      subtitle: clean(q.projectName),
      intro: 'Bersama ini kami sampaikan penawaran pengembangan sistem dengan rincian modul sebagai berikut:',
      terms: keterangan.length ? keterangan : base.official.terms
    },
    meta: [
      ...base.meta,
      ...(q.validUntil ? [{ label: 'Berlaku s/d', value: formatDocDate(q.validUntil) }] : [])
    ]
  }
}

// payload: { invoiceNumber, date, dueDate, paid, paidAt, customerName, projectName, label, trigger,
//   amount, contractValue, receiptNumber, business, official, city }
export function systemInvoiceDoc(p) {
  const item = {
    name: `${p.label}${p.percent ? ` (${fmtPct(p.percent)}%)` : ''} — ${p.projectName}`,
    lineType: 'service',
    quantity: 1,
    unit: 'termin',
    unitPrice: p.amount,
    amount: p.amount,
    note: [p.trigger, p.contractNumber ? `Kontrak ${p.contractNumber}` : null, p.contractValue ? `Nilai kontrak ${rp(p.contractValue)}` : null]
      .filter(Boolean)
      .join(' · ') || null
  }
  const doc = invoiceDoc({
    invoiceNumber: p.invoiceNumber,
    date: p.date,
    dueDate: p.dueDate,
    paidAt: p.paidAt,
    paymentStatus: p.paid ? 'paid' : 'unpaid',
    paymentMethodLabel: p.paid ? p.methodLabel : null,
    customerName: p.customerName,
    title: p.projectName,
    items: [item],
    subtotal: p.amount,
    total: p.amount,
    receipts: p.paid && p.receiptNumber ? [{ number: p.receiptNumber, kind: 'settlement', date: p.paidAt, amount: p.amount }] : [],
    official: p.official,
    city: p.city,
    business: p.business
  })
  // Kwitansi termin: tampilkan nama termin, bukan label DP/pelunasan penjualan.
  if (p.paid && p.receiptNumber && doc.left?.title === 'KWITANSI TERKAIT') {
    doc.left = { title: 'KWITANSI TERKAIT', lines: [`${p.receiptNumber} · ${p.label} · ${formatDocDate(p.paidAt, true)} · ${rp(p.amount)}`] }
  }
  return doc
}

// ---------- Langganan ----------

const cycleWord = (c) => (c === 'yearly' ? 'tahun' : 'bulan')

// payload: subInvoicePayload — sections per langganan & periode.
export function subscriptionInvoiceDoc(p) {
  const sections = (p.sections || []).map((s) => ({
    title: `${s.subscription || 'Langganan'} · ${formatDocDate(s.periodStart, true)} – ${formatDocDate(s.periodEnd, true)}`,
    items: s.items.map((it) => ({ name: it.name, lineType: 'service', quantity: 1, unit: 'periode', unitPrice: it.amount, amount: it.amount }))
  }))
  const names = [...new Set((p.sections || []).map((s) => s.subscription).filter(Boolean))]
  const doc = invoiceDoc({
    invoiceNumber: p.invoiceNumber,
    date: p.date,
    dueDate: p.dueDate,
    paidAt: p.paidAt,
    paymentStatus: p.paid ? 'paid' : 'unpaid',
    paymentMethodLabel: p.paid ? p.methodLabel : null,
    customerName: p.customerName,
    title: names.join(', ') || 'Layanan berlangganan',
    sections,
    subtotal: p.total,
    total: p.total,
    receipts: p.paid && p.receiptNumber ? [{ number: p.receiptNumber, kind: 'settlement', date: p.paidAt, amount: p.total }] : [],
    official: p.official,
    city: p.city,
    business: p.business
  })
  doc.project = { label: 'LAYANAN', value: names.join(', ') || 'Layanan berlangganan' }
  if (p.paid && p.receiptNumber) {
    doc.left = { title: 'KWITANSI TERKAIT', lines: [`${p.receiptNumber} · ${formatDocDate(p.paidAt, true)} · ${rp(p.total)}`] }
  } else if (!p.paid) {
    doc.left = { title: 'PEMBAYARAN', lines: [`Mohon dibayar paling lambat ${formatDocDate(p.dueDate)}.`, 'Tagihan dibayar di muka untuk periode yang tercantum.'] }
  }
  return doc
}

// payload: noticePayload — surat pemberitahuan perubahan tarif.
export function rateNoticeDoc(n) {
  const per = cycleWord(n.cycle)
  let no = 0
  const base = quoteDoc({
    quoteNumber: n.number,
    date: n.date,
    customerName: n.customerName,
    title: n.subscriptionName,
    items: [],
    total: n.newAmount,
    official: n.official,
    city: n.city,
    business: n.business
  })
  const oldRows = (n.oldItems || []).map((it) => docLine(it.name, it.amount, per, null, ++no))
  const newRows = (n.newItems || []).map((it) => docLine(it.name, it.amount, per, null, ++no))
  const sections = [
    { title: `Tarif saat ini (sampai sebelum ${formatDocDate(n.effectiveFrom, true)})`, items: oldRows },
    { title: `Tarif baru (mulai ${formatDocDate(n.effectiveFrom, true)})`, items: newRows }
  ]
  const diff = n.newAmount - n.oldAmount
  const lines = [
    `Tarif baru berlaku mulai tagihan periode ${formatDocDate(n.effectiveFrom)}.`,
    'Tagihan yang sudah terbit sebelum tanggal tersebut tidak berubah.',
    ...(n.reason ? [`Alasan: ${n.reason}`] : [])
  ]
  return {
    ...base,
    kind: 'notice',
    signInRingkas: true,
    grand: { label: `Tarif baru / ${per}`, value: rp(n.newAmount) },
    bandWord: 'PEMBERITAHUAN',
    kindLabel: 'PERUBAHAN TARIF',
    sections,
    rows: [...oldRows, ...newRows],
    totals: [
      { label: `Tarif saat ini / ${per}`, value: formatDocIDR(n.oldAmount) },
      { label: 'Perubahan', value: `${diff >= 0 ? '+' : '−'} ${formatDocIDR(Math.abs(diff))}` }
    ],
    box: { ...base.box, label: `TARIF BARU / ${per.toUpperCase()}` },
    project: { label: 'LAYANAN', value: n.subscriptionName },
    right: { label: 'BERLAKU MULAI', value: formatDocDate(n.effectiveFrom, true) },
    badge: null,
    left: { title: 'KETERANGAN', lines },
    official: {
      ...base.official,
      title: 'PEMBERITAHUAN PERUBAHAN TARIF',
      subtitle: n.subscriptionName,
      intro: `Bersama ini kami sampaikan penyesuaian tarif layanan berlangganan per ${per} dengan rincian sebagai berikut:`,
      terms: lines
    },
    meta: [
      { label: 'Nomor', value: n.number },
      { label: 'Tanggal', value: formatDocDate(n.date) },
      { label: 'Berlaku', value: formatDocDate(n.effectiveFrom) }
    ]
  }
}
