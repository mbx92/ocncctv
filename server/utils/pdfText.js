import { rgb } from 'pdf-lib'

export const hex = (h) => {
  const n = parseInt(String(h || '#000000').slice(1), 16)
  return rgb(((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255)
}

const REPLACE = { '→': '->', '←': '<-', '−': '-', '≈': '~', '✓': 'v' }

const DROP = /[\r​-‍︀-️]|\p{Extended_Pictographic}|\p{Emoji_Modifier}/u

// Font standar PDF hanya WinAnsi: emoji & karakter tak terlihat dibuang, baris baru/tab jadi spasi,
// sisanya yang tidak bisa dikodekan jadi '?'.
export function safe(font, text) {
  let out = ''
  for (const ch of String(text ?? '')) {
    if (DROP.test(ch)) continue
    const sub = ch === '\n' || ch === '\t' ? ' ' : (REPLACE[ch] ?? ch)
    try {
      font.encodeText(sub)
      out += sub
    } catch {
      out += '?'
    }
  }
  return out
}

export function fit(font, text, size, maxWidth, minSize) {
  let s = size
  while (s > minSize && font.widthOfTextAtSize(text, s) > maxWidth) s -= 0.5
  if (font.widthOfTextAtSize(text, s) <= maxWidth) return { text, size: s }
  let t = text
  while (t.length > 1 && font.widthOfTextAtSize(`${t}…`, s) > maxWidth) t = t.slice(0, -1)
  return { text: `${t.trimEnd()}…`, size: s }
}
