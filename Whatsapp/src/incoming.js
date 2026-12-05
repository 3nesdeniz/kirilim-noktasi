// Gelen WhatsApp mesajının süzülmesi.
//
// Bağlanan numara bir kişinin kendi numarası olabilir ve o numaraya gelen HER mesaj buraya düşer.
// Bu yüzden sıra önemlidir: önce gönderen kayıtlı mı bakılır; kayıtlı değilse içerik işlenmez,
// medya indirilmez, cevap yazılmaz ve numarası loga girmez.
import { jidDecode, normalizeMessageContent } from 'baileys'
import { errorCode } from './backend.js'
import { maskPhone } from './registry.js'

const MAX_MEDIA_BYTES = 10 * 1024 * 1024
const KIND_TR = { text: 'yazı', image: 'görsel', voice: 'ses', unsupported: 'desteklenmeyen tür' }

const isPhoneJid = (jid) => jid?.endsWith('@s.whatsapp.net')
const isLidJid = (jid) => jid?.endsWith('@lid')

/** Yalnızca başkasından gelen, yeni, birebir sohbet mesajı. Grup, durum ve kanal mesajları elenir. */
export function isNewDirectMessage({ key, message, messageTimestamp }, since) {
  if (!message || key.fromMe) return false
  if (!isPhoneJid(key.remoteJid) && !isLidJid(key.remoteJid)) return false
  // Araç kapalıyken gelen eski mesajlara cevap verilmez.
  return Number(messageTimestamp) >= since
}

/** Gönderenin "+90..." numarası. WhatsApp numara yerine gizli kimlik (LID) gönderebilir. */
export async function senderPhone(key, getPNForLID) {
  const jids = [key.remoteJid, key.remoteJidAlt]
  let jid = jids.find(isPhoneJid)
  if (!jid) {
    const lid = jids.find(isLidJid)
    if (lid) jid = await getPNForLID(lid)
  }
  const user = jid && jidDecode(jid)?.user
  return user ? `+${user}` : null
}

/** { type, forwarded, content?, mimeType?, size? }; tepki, çıkartma gibi cevapsız kalacaklarda null. */
export function readContent(message) {
  const content = normalizeMessageContent(message)
  if (!content) return null
  const forwardedOf = (node) => {
    const context = node?.contextInfo
    if (!context?.isForwarded) return 'no'
    return context.forwardingScore >= 5 ? 'frequently' : 'yes' // WhatsApp'ın "çok kez iletildi" eşiği
  }
  const text = content.conversation || content.extendedTextMessage?.text
  if (text) return { type: 'text', content: text, forwarded: forwardedOf(content.extendedTextMessage) }
  for (const [key, type] of [['imageMessage', 'image'], ['audioMessage', 'voice']]) {
    const node = content[key]
    if (node) {
      return { type, mimeType: node.mimetype, size: Number(node.fileLength ?? 0), forwarded: forwardedOf(node) }
    }
  }
  const unsupported = ['videoMessage', 'documentMessage', 'locationMessage', 'contactMessage']
  return unsupported.some((key) => content[key]) ? { type: 'unsupported' } : null
}

export function createInboundHandler({ registry, bot, getPNForLID, download, since, onChat, log }) {
  const seen = new Set()
  return async (msg) => {
    if (!isNewDirectMessage(msg, since) || seen.has(msg.key.id)) return
    seen.add(msg.key.id)

    const phone = await senderPhone(msg.key, getPNForLID)
    if (!phone) return log('gönderenin numarası çözülemedi: yok sayıldı')
    let member
    try {
      member = await registry.find(phone)
    } catch (error) {
      // Kayıtlı olduğu bilinmeyene cevap verilmez.
      return log(`kayıt kontrol edilemedi, cevap verilmedi: ${errorCode(error)}`)
    }
    if (!member) return log('kayıtlı olmayan gönderen: yok sayıldı')

    const read = readContent(msg.message)
    if (!read) return
    log(`kayıtlı: ${member.name || 'adsız'} (${member.account || 'adsız'} hesabı) ${maskPhone(phone)} · ${KIND_TR[read.type]}`)
    onChat(phone, msg.key.remoteJid)

    if (read.type === 'unsupported' || read.size > MAX_MEDIA_BYTES) return bot.unsupported(phone, member)
    if (read.type === 'text') return bot.handle(phone, read, member)
    return bot.handle(phone, {
      type: read.type,
      forwarded: read.forwarded,
      load: async () => ({ content: (await download(msg)).toString('base64'), mimeType: read.mimeType }),
    }, member)
  }
}
