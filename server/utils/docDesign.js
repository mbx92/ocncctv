// Desain kwitansi, invoice, dan penawaran, dipilih di Pengaturan > Dokumen.
// legacy = pita gelap dan cap; new = desain dari redesign Desember 2026.
export const DOC_DESIGNS = ['legacy', 'new']

export const docDesignLabel = {
  legacy: 'Legacy',
  new: 'New design'
}

export function parseDocDesign(value) {
  return value === 'new' ? 'new' : 'legacy'
}
