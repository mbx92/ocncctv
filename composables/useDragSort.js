// Urutkan daftar dengan seret dan lepas (mouse, sentuhan, pena) atau panah atas/bawah di pegangannya.
// Setiap baris diberi atribut data-sort-item; pegangannya memakai kelas touch-none agar halaman tidak ikut bergulir.
// onSort(from, to) dipanggil sekali saat dilepas di posisi baru.
const EDGE = 72 // jarak dari tepi layar yang membuat daftar bergulir sendiri
const SCROLL_STEP = 10

export function useDragSort(onSort) {
  const drag = ref(null) // { from, to, dy, height }
  let boxes = []
  let scroller = null
  let startY = 0
  let startScroll = 0
  let pointerY = 0
  let pointerId = null
  let frame = 0

  function scrollParent(el) {
    for (let p = el.parentElement; p; p = p.parentElement) {
      if (/auto|scroll/.test(getComputedStyle(p).overflowY) && p.scrollHeight > p.clientHeight) return p
    }
    return document.scrollingElement
  }

  function update() {
    const { from } = drag.value
    const own = boxes[from]
    const dy = pointerY - startY + scroller.scrollTop - startScroll
    let to = from
    for (let i = from + 1; i < boxes.length && own.bottom + dy > boxes[i].mid; i++) to = i
    for (let i = from - 1; i >= 0 && own.top + dy < boxes[i].mid; i--) to = i
    drag.value = { ...drag.value, dy, to }
  }

  function tick() {
    // Baris yang mulai diseret di dekat tepi tidak langsung bergulir sebelum digerakkan ke arah tepi itu.
    const up = pointerY < EDGE && pointerY < startY - 8
    const down = pointerY > window.innerHeight - EDGE && pointerY > startY + 8
    const step = up ? -SCROLL_STEP : down ? SCROLL_STEP : 0
    if (step) {
      const before = scroller.scrollTop
      scroller.scrollTop += step
      if (scroller.scrollTop !== before) update()
    }
    frame = requestAnimationFrame(tick)
  }

  function onMove(e) {
    if (e.pointerId !== pointerId) return
    pointerY = e.clientY
    update()
  }
  function stop() {
    cancelAnimationFrame(frame)
    window.removeEventListener('pointermove', onMove)
    window.removeEventListener('pointerup', onUp)
    window.removeEventListener('pointercancel', onCancel)
    window.removeEventListener('keydown', onEscape)
    pointerId = null
    drag.value = null
  }
  function onUp(e) {
    if (e.pointerId !== pointerId) return
    const { from, to } = drag.value
    stop()
    if (from !== to) onSort(from, to)
  }
  function onCancel(e) {
    if (e.pointerId === pointerId) stop()
  }
  function onEscape(e) {
    if (e.key === 'Escape') stop()
  }

  function start(e, index) {
    if (drag.value || e.button !== 0) return
    const row = e.currentTarget.closest('[data-sort-item]')
    boxes = [...row.parentElement.children].filter((el) => el.matches('[data-sort-item]')).map((el) => {
      const r = el.getBoundingClientRect()
      return { top: r.top, bottom: r.bottom, mid: r.top + r.height / 2, height: r.height }
    })
    scroller = scrollParent(row)
    startScroll = scroller.scrollTop
    startY = pointerY = e.clientY
    pointerId = e.pointerId
    drag.value = { from: index, to: index, dy: 0, height: boxes[index].height }
    window.addEventListener('pointermove', onMove)
    window.addEventListener('pointerup', onUp)
    window.addEventListener('pointercancel', onCancel)
    window.addEventListener('keydown', onEscape)
    frame = requestAnimationFrame(tick)
  }

  async function onKey(e, index, count) {
    const to = index + (e.key === 'ArrowUp' ? -1 : e.key === 'ArrowDown' ? 1 : 0)
    if (to === index) return
    e.preventDefault()
    if (to < 0 || to >= count) return
    const handle = e.currentTarget
    onSort(index, to)
    await nextTick()
    handle.focus()
  }

  // Baris yang diseret mengikuti jari; baris yang dilewati bergeser memberi tempat.
  function rowStyle(index) {
    const d = drag.value
    if (!d) return undefined
    if (index === d.from) return { transform: `translateY(${d.dy}px)`, position: 'relative', zIndex: 1 }
    const shift = index > d.from && index <= d.to ? -d.height : index < d.from && index >= d.to ? d.height : 0
    return { transform: `translateY(${shift}px)`, transition: 'transform 150ms' }
  }
  const isDragging = (index) => drag.value?.from === index

  onBeforeUnmount(stop)
  return { start, onKey, rowStyle, isDragging }
}
