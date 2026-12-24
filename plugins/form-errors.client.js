// Pesan wajib isi di bawah isian, menggantikan balon bawaan browser. Berlaku untuk semua form.
export default defineNuxtPlugin(() => {
  // DateInput dan AppSelect memakai input tersembunyi untuk validasi; tandai kotak yang terlihat.
  const boxOf = (el) => (el.getAttribute('aria-hidden') === 'true' ? el.parentElement?.querySelector('button') : el.closest('.unit-input') || el) || el
  const hostOf = (el) => (el.getAttribute('aria-hidden') === 'true' ? el.parentElement : el.closest('.unit-input, .money-input') || el)

  function labelOf(el) {
    const host = hostOf(el)
    const label = el.labels?.[0] || host.parentElement?.querySelector('.label')
    const text = (label?.textContent || el.getAttribute('aria-label') || '').replace(/\*/g, '').trim()
    return text ? text[0].toLowerCase() + text.slice(1) : 'bagian ini'
  }
  function messageOf(el) {
    const v = el.validity
    const pick = el.getAttribute('aria-hidden') === 'true' || el.type === 'radio'
    if (v.valueMissing) return el.type === 'checkbox' ? 'Centang dulu.' : `${pick ? 'Pilih' : 'Isi'} ${labelOf(el)}.`
    if (v.rangeUnderflow) return `Paling sedikit ${el.min}.`
    if (v.rangeOverflow) return `Paling banyak ${el.max}.`
    if (v.tooShort) return `Minimal ${el.minLength} huruf.`
    if (v.typeMismatch && el.type === 'email') return 'Alamat email belum benar.'
    if (v.typeMismatch && el.type === 'url') return 'Alamat harus diawali https://.'
    return el.validationMessage
  }

  const shown = new Map() // el -> { box, note }
  function clear(el) {
    const s = shown.get(el)
    if (!s) return
    s.box.classList.remove('field-invalid')
    s.box.removeAttribute('aria-invalid')
    s.note.remove()
    shown.delete(el)
  }

  let focused = false
  document.addEventListener('invalid', (e) => {
    const el = e.target
    if (!el?.validity) return
    e.preventDefault()
    clear(el)
    const box = boxOf(el)
    const note = document.createElement('p')
    note.className = 'field-error'
    note.setAttribute('role', 'alert')
    note.textContent = messageOf(el)
    box.classList.add('field-invalid')
    box.setAttribute('aria-invalid', 'true')
    hostOf(el).after(note)
    shown.set(el, { box, note })
    if (!focused) {
      focused = true
      if (el.getAttribute('aria-hidden') !== 'true') el.focus()
      requestAnimationFrame(() => { focused = false })
    }
  }, true)

  // Nilai bisa berubah lewat ketikan maupun lewat pemilih tanggal/pilihan.
  const recheck = () => setTimeout(() => {
    for (const el of [...shown.keys()]) if (!el.isConnected || el.validity.valid) clear(el)
  })
  for (const type of ['input', 'change', 'click']) document.addEventListener(type, recheck, true)
})
