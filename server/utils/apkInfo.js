import { inflateRawSync } from 'node:zlib'

// Baca package, versionCode, dan versionName langsung dari file APK
// (zip → AndroidManifest.xml biner / AXML). Tanpa dependensi tambahan.

const ATTR_VERSION_CODE = 0x0101021b
const ATTR_VERSION_NAME = 0x0101021c

function findEntry(buf, name) {
  // End of central directory: dicari dari belakang (komentar zip maks. 64 KB).
  const min = Math.max(0, buf.length - 22 - 0xffff)
  let eocd = -1
  for (let i = buf.length - 22; i >= min; i--) {
    if (buf.readUInt32LE(i) === 0x06054b50) {
      eocd = i
      break
    }
  }
  if (eocd < 0) throw new Error('Bukan file zip/APK yang valid')
  const count = buf.readUInt16LE(eocd + 10)
  let p = buf.readUInt32LE(eocd + 16)
  for (let n = 0; n < count; n++) {
    if (buf.readUInt32LE(p) !== 0x02014b50) break
    const method = buf.readUInt16LE(p + 10)
    const compSize = buf.readUInt32LE(p + 20)
    const nameLen = buf.readUInt16LE(p + 28)
    const extraLen = buf.readUInt16LE(p + 30)
    const commentLen = buf.readUInt16LE(p + 32)
    const localOffset = buf.readUInt32LE(p + 42)
    const entryName = buf.toString('utf8', p + 46, p + 46 + nameLen)
    if (entryName === name) {
      if (buf.readUInt32LE(localOffset) !== 0x04034b50) throw new Error('Header zip rusak')
      const start = localOffset + 30 + buf.readUInt16LE(localOffset + 26) + buf.readUInt16LE(localOffset + 28)
      const data = buf.subarray(start, start + compSize)
      if (method === 0) return data
      if (method === 8) return inflateRawSync(data)
      throw new Error(`Kompresi zip ${method} tidak didukung`)
    }
    p += 46 + nameLen + extraLen + commentLen
  }
  return null
}

function readStringPool(buf, at) {
  const headerSize = buf.readUInt16LE(at + 2)
  const count = buf.readUInt32LE(at + 8)
  const flags = buf.readUInt32LE(at + 16)
  const stringsStart = buf.readUInt32LE(at + 20)
  const utf8 = (flags & 0x100) !== 0
  const strings = []
  for (let i = 0; i < count; i++) {
    let p = at + stringsStart + buf.readUInt32LE(at + headerSize + i * 4)
    if (utf8) {
      // panjang UTF-16 (1–2 byte), lalu panjang byte UTF-8 (1–2 byte)
      p += buf[p] & 0x80 ? 2 : 1
      let len = buf[p]
      if (len & 0x80) {
        len = ((len & 0x7f) << 8) | buf[p + 1]
        p += 2
      } else p += 1
      strings.push(buf.toString('utf8', p, p + len))
    } else {
      let len = buf.readUInt16LE(p)
      if (len & 0x8000) {
        len = ((len & 0x7fff) << 16) | buf.readUInt16LE(p + 2)
        p += 4
      } else p += 2
      strings.push(buf.toString('utf16le', p, p + len * 2))
    }
  }
  return strings
}

export function parseManifest(axml) {
  if (axml.readUInt16LE(0) !== 0x0003) throw new Error('AndroidManifest.xml bukan format biner')
  let strings = []
  let resIds = []
  let p = axml.readUInt16LE(2)
  while (p < axml.length) {
    const type = axml.readUInt16LE(p)
    const size = axml.readUInt32LE(p + 4)
    if (!size) break
    if (type === 0x0001) strings = readStringPool(axml, p)
    else if (type === 0x0180) {
      const n = (size - 8) / 4
      resIds = Array.from({ length: n }, (_, i) => axml.readUInt32LE(p + 8 + i * 4))
    } else if (type === 0x0102) {
      // Elemen pertama = <manifest>
      const ext = p + 16
      const attrStart = axml.readUInt16LE(ext + 8)
      const attrSize = axml.readUInt16LE(ext + 10)
      const attrCount = axml.readUInt16LE(ext + 12)
      const out = { packageName: null, versionCode: null, versionName: null }
      for (let i = 0; i < attrCount; i++) {
        const a = ext + attrStart + i * attrSize
        const nameIdx = axml.readUInt32LE(a + 4)
        const raw = axml.readInt32LE(a + 8)
        const dataType = axml[a + 15]
        const data = axml.readUInt32LE(a + 16)
        const name = strings[nameIdx] || ''
        const resId = resIds[nameIdx]
        const str = raw >= 0 ? strings[raw] : dataType === 0x03 ? strings[data] : null
        if (name === 'package') out.packageName = str
        else if (name === 'versionCode' || resId === ATTR_VERSION_CODE) {
          out.versionCode = dataType >= 0x10 && dataType <= 0x1f ? data : Number(str) || null
        } else if (name === 'versionName' || resId === ATTR_VERSION_NAME) {
          out.versionName = str ?? (dataType >= 0x10 ? String(data) : null)
        }
      }
      return out
    }
    p += size
  }
  throw new Error('Elemen <manifest> tidak ditemukan')
}

/** @returns {{ packageName: string|null, versionCode: number|null, versionName: string|null }} */
export function readApkInfo(buf) {
  const manifest = findEntry(buf, 'AndroidManifest.xml')
  if (!manifest) throw new Error('AndroidManifest.xml tidak ada di dalam APK')
  return parseManifest(manifest)
}
