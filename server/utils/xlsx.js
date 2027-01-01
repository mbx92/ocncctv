import { crc32, deflateRawSync } from 'node:zlib'

// Penulis berkas Excel secukupnya untuk laporan: satu lembar, gaya sel, sel gabung, dan satu gambar.

const esc = (v) =>
  String(v ?? '')
    // Karakter kontrol tidak sah di XML dan membuat Excel menolak berkasnya.
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]/g, '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')

const colName = (i) => (i >= 26 ? colName(Math.floor(i / 26) - 1) : '') + String.fromCharCode(65 + (i % 26))
const EMU = 9525
const colPx = (chars) => Math.floor(chars * 7 + 5)

function zip(files) {
  const parts = []
  const central = []
  let offset = 0
  for (const [name, content] of files) {
    const raw = Buffer.isBuffer(content) ? content : Buffer.from(content, 'utf8')
    const data = deflateRawSync(raw)
    const path = Buffer.from(name)
    const head = Buffer.alloc(26)
    head.writeUInt16LE(20, 0)
    head.writeUInt16LE(8, 4)
    head.writeUInt16LE(0x21, 8) // 1 Jan 1980, tanggal terkecil yang sah
    head.writeUInt32LE(crc32(raw), 10)
    head.writeUInt32LE(data.length, 14)
    head.writeUInt32LE(raw.length, 18)
    head.writeUInt16LE(path.length, 22)
    parts.push(Buffer.from('PK\x03\x04'), head, path, data)
    const tail = Buffer.alloc(14)
    tail.writeUInt32LE(offset, 10)
    central.push(Buffer.from('PK\x01\x02'), Buffer.from([20, 0]), head, tail, path)
    offset += 30 + path.length + data.length
  }
  const dir = Buffer.concat(central)
  const end = Buffer.alloc(18)
  end.writeUInt16LE(files.length, 4)
  end.writeUInt16LE(files.length, 6)
  end.writeUInt32LE(dir.length, 8)
  end.writeUInt32LE(offset, 12)
  return Buffer.concat([...parts, dir, Buffer.from('PK\x05\x06'), end])
}

/** Kumpulkan gaya unik: { bold, size, color, num, align, indent, top, bottom, wrap }. */
function styleSheet() {
  const fonts = ['<font><sz val="11"/><color rgb="FF181D20"/><name val="Calibri"/></font>']
  const borders = ['<border><left/><right/><top/><bottom/><diagonal/></border>']
  const xfs = ['<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>']
  const index = (list, xml) => (list.includes(xml) ? list.indexOf(xml) : list.push(xml) - 1)
  const edge = (name, kind) => (kind ? `<${name} style="${kind}"><color rgb="FFC9D1D8"/></${name}>` : `<${name}/>`)
  const formats = { number: 164, percent: 165 }
  return {
    id(s = {}) {
      const font = index(fonts, `<font>${s.bold ? '<b/>' : ''}<sz val="${s.size || 11}"/><color rgb="FF${s.color || '181D20'}"/><name val="Calibri"/></font>`)
      const border = index(borders, `<border><left/><right/>${edge('top', s.top)}${edge('bottom', s.bottom)}<diagonal/></border>`)
      const align = `<alignment vertical="center"${s.align ? ` horizontal="${s.align}"` : s.indent ? ' horizontal="left"' : ''}${s.indent ? ` indent="${s.indent}"` : ''}${s.wrap ? ' wrapText="1"' : ''}/>`
      return index(xfs, `<xf numFmtId="${formats[s.num] || 0}" fontId="${font}" fillId="0" borderId="${border}" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1">${align}</xf>`)
    },
    xml: () =>
      `<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><numFmts count="2"><numFmt numFmtId="164" formatCode="#,##0;[Red]\\(#,##0\\);0"/><numFmt numFmtId="165" formatCode="0&quot;%&quot;;[Red]\\-0&quot;%&quot;"/></numFmts><fonts count="${fonts.length}">${fonts.join('')}</fonts><fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders count="${borders.length}">${borders.join('')}</borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="${xfs.length}">${xfs.join('')}</cellXfs></styleSheet>`
  }
}

const XML = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
const REL = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'
const PKG = 'http://schemas.openxmlformats.org/package/2006'
const MAIN = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'
const rels = (list) => `${XML}<Relationships xmlns="${PKG}/relationships">${list.map(([id, type, target]) => `<Relationship Id="${id}" Type="${REL}/${type}" Target="${target}"/>`).join('')}</Relationships>`

/**
 * sheet: { name, widths: [huruf], rows: [{ height?, cells: [{ v, s?, span? } | null] }], landscape?,
 *          image?: { png, size } } — gambar diletakkan di tengah atas lembar. Angka ditulis sebagai angka,
 *          selain itu sebagai teks, jadi isi catatan tidak pernah dibaca sebagai rumus.
 */
export function writeXlsx(sheet) {
  const styles = styleSheet()
  const merges = []
  const rows = sheet.rows.map((row, r) => {
    const cells = (row.cells || []).map((c, i) => {
      if (!c) return ''
      const ref = `${colName(i)}${r + 1}`
      if (c.span > 1) merges.push(`${ref}:${colName(i + c.span - 1)}${r + 1}`)
      const s = ` s="${styles.id(c.s)}"`
      if (typeof c.v === 'number' && Number.isFinite(c.v)) return `<c r="${ref}"${s}><v>${c.v}</v></c>`
      return c.v === undefined || c.v === null || c.v === '' ? `<c r="${ref}"${s}/>` : `<c r="${ref}"${s} t="inlineStr"><is><t xml:space="preserve">${esc(c.v)}</t></is></c>`
    })
    return `<row r="${r + 1}"${row.height ? ` ht="${row.height}" customHeight="1"` : ''}>${cells.join('')}</row>`
  })
  const cols = sheet.widths.map((w, i) => `<col min="${i + 1}" max="${i + 1}" width="${w}" customWidth="1"/>`).join('')
  const name = esc(sheet.name.replace(/[\\/?*[\]:]/g, ' ').slice(0, 31))
  const files = [
    [
      '[Content_Types].xml',
      `${XML}<Types xmlns="${PKG}/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Default Extension="png" ContentType="image/png"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>${sheet.image ? '<Override PartName="/xl/drawings/drawing1.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/>' : ''}</Types>`
    ],
    ['_rels/.rels', rels([['rId1', 'officeDocument', 'xl/workbook.xml']])],
    ['xl/workbook.xml', `${XML}<workbook xmlns="${MAIN}" xmlns:r="${REL}"><sheets><sheet name="${name}" sheetId="1" r:id="rId1"/></sheets></workbook>`],
    ['xl/_rels/workbook.xml.rels', rels([['rId1', 'worksheet', 'worksheets/sheet1.xml'], ['rId2', 'styles', 'styles.xml']])],
    [
      'xl/worksheets/sheet1.xml',
      `${XML}<worksheet xmlns="${MAIN}" xmlns:r="${REL}"><sheetPr><pageSetUpPr fitToPage="1"/></sheetPr><sheetViews><sheetView showGridLines="0" workbookViewId="0"/></sheetViews><sheetFormatPr defaultRowHeight="19"/><cols>${cols}</cols><sheetData>${rows.join('')}</sheetData>${merges.length ? `<mergeCells count="${merges.length}">${merges.map((m) => `<mergeCell ref="${m}"/>`).join('')}</mergeCells>` : ''}<printOptions horizontalCentered="1"/><pageMargins left="0.5" right="0.5" top="0.5" bottom="0.5" header="0.3" footer="0.3"/><pageSetup paperSize="9" orientation="${sheet.landscape ? 'landscape' : 'portrait'}" fitToWidth="1" fitToHeight="0"/>${sheet.image ? '<drawing r:id="rId1"/>' : ''}</worksheet>`
    ],
    ['xl/styles.xml', XML + styles.xml()]
  ]
  if (sheet.image) {
    const { png, size } = sheet.image
    let left = (sheet.widths.reduce((a, w) => a + colPx(w), 0) - size) / 2
    let col = 0
    while (left > colPx(sheet.widths[col])) left -= colPx(sheet.widths[col++])
    files.push(
      ['xl/worksheets/_rels/sheet1.xml.rels', rels([['rId1', 'drawing', '../drawings/drawing1.xml']])],
      ['xl/drawings/_rels/drawing1.xml.rels', rels([['rId1', 'image', '../media/logo.png']])],
      [
        'xl/drawings/drawing1.xml',
        `${XML}<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><xdr:oneCellAnchor><xdr:from><xdr:col>${col}</xdr:col><xdr:colOff>${Math.round(left) * EMU}</xdr:colOff><xdr:row>0</xdr:row><xdr:rowOff>${6 * EMU}</xdr:rowOff></xdr:from><xdr:ext cx="${size * EMU}" cy="${size * EMU}"/><xdr:pic><xdr:nvPicPr><xdr:cNvPr id="1" name="Logo OCN" descr="Logo OCN"/><xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr><xdr:blipFill><a:blip xmlns:r="${REL}" r:embed="rId1"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill><xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="${size * EMU}" cy="${size * EMU}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/></xdr:oneCellAnchor></xdr:wsDr>`
      ],
      ['xl/media/logo.png', png]
    )
  }
  return zip(files)
}
