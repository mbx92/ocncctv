// Yang tercetak hanya lembar dokumennya, tanpa menu dan panel samping.
// Lewat useHead: aturan @page di blok gaya komponen ikut terbawa ke halaman lain.
export function usePrintSheet(size = 'A4') {
  useHead({
    style: [{
      innerHTML: `@media print {
      @page { size: ${size} !important; margin: 0 !important; }
      body { background: #fff !important; }
      .app-topbar, .app-sidebar, .no-print { display: none !important; }
      .app-shell, .sheet-grid { display: block !important; margin: 0 !important; }
      .app-main { padding: 0 !important; }
    }`
    }]
  })
}
