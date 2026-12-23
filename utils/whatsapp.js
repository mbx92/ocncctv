/** Tautan WhatsApp; nomor 08… ditulis 628…. Tanpa nomor, pengirim memilih kontak sendiri. */
export function whatsappUrl(phone, text) {
  let digits = String(phone || '').split(/[,/;]/)[0].replace(/\D/g, '')
  if (digits.startsWith('0')) digits = `62${digits.slice(1)}`
  return `https://wa.me/${digits.length >= 9 ? digits : ''}${text ? `?text=${encodeURIComponent(text)}` : ''}`
}
