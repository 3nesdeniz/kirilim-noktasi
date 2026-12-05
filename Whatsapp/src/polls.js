// WhatsApp anketleri: çoktan seçmeli sorular tek seçimli anket olarak sorulur; oy gelince anket
// herkesten silinir ve oy, yazılı cevapla aynı yoldan işlenir.
//
// Baileys bu sürümde gelen oyları kendiliğinden çözmüyor. Çözmek için anketin gizli anahtarı gerekir:
// anahtar anket gönderilirken yalnızca bellekte tutulur, diske ve loga yazılmaz. Bot yeniden başlarsa
// eski anketlerin oyları yok sayılır.
import { createHash } from 'node:crypto'
import { decryptPollVote, jidNormalizedUser, normalizeMessageContent } from 'baileys'

import { errorCode } from './backend.js'

const MAX_POLLS = 200
const sha256 = (text) => createHash('sha256').update(text).digest('hex')
const unique = (list) => [...new Set(list.filter(Boolean))]

/**
 * send(jid, içerik): sendMessage gibi, gönderilen mesajı döner.
 * meJids(): bağlı hesabın kendi kimlikleri (numara ve gizli kimlik).
 * voterJids({phone}): oy verenin olası kimlikleri.
 */
export function createPolls({ send, meJids, voterJids, log = () => {} }) {
  const book = new Map() // anket kimliği -> { phone, jid, kind, options, secret, key, used }

  async function open(phone, jid, { kind, title, options }) {
    const sent = await send(jid, { poll: { name: title, values: options, selectableCount: 1 } })
    const secret = sent?.message?.messageContextInfo?.messageSecret
    if (!sent?.key?.id || !secret) {
      // Oyu çözemeyeceğimiz bir anket bırakılmaz.
      if (sent?.key) await send(jid, { delete: sent.key }).catch(() => {})
      throw new Error('anket anahtarı yok')
    }
    book.set(sent.key.id, {
      phone, jid, kind, secret, key: sent.key, used: false,
      options: options.map((name) => ({ name, hash: sha256(name) })),
    })
    if (book.size > MAX_POLLS) book.delete(book.keys().next().value)
  }

  async function decrypt(vote, entry, key, id) {
    if (!vote?.encPayload || !vote?.encIv) return null
    const creators = unique(meJids().map((jid) => jidNormalizedUser(jid)))
    const voters = unique(
      [...(await voterJids(entry)), key.remoteJid, key.remoteJidAlt, key.participant, entry.jid]
        .filter(Boolean)
        .flatMap((jid) => [jid, jidNormalizedUser(jid)]),
    )
    // Şifre yalnızca doğru oy veren kimliğiyle açılır: başka birinin oyu bu ankete yazılamaz.
    for (const pollCreatorJid of creators) {
      for (const voterJid of voters) {
        try {
          return decryptPollVote(vote, { pollCreatorJid, pollMsgId: id, pollEncKey: entry.secret, voterJid })
        } catch {
          // Bu kimlik çiftiyle açılmadı; sıradaki denenir.
        }
      }
    }
    return null
  }

  /**
   * Gelen mesaj bizim sorduğumuz bir anketin oyuysa {id, phone, kind, option}; değilse null.
   * option: seçilen seçenek; oy geri çekildiyse ya da tek seçim değilse null.
   */
  async function read(message) {
    const update = normalizeMessageContent(message.message)?.pollUpdateMessage
    if (!update || message.key.fromMe) return null // bağlı hesabın kendi telefonundan verilen oy sayılmaz
    const id = update.pollCreationMessageKey?.id
    const entry = id && book.get(id)
    if (!entry || entry.used) return null
    const vote = await decrypt(update.vote, entry, message.key, id)
    if (!vote) {
      log('anket oyu çözülemedi: yok sayıldı')
      return null
    }
    const chosen = (vote.selectedOptions ?? []).map((hash) => Buffer.from(hash).toString('hex'))
    const option = chosen.length === 1 ? entry.options.find((o) => o.hash === chosen[0]) : null
    return { id, phone: entry.phone, kind: entry.kind, option: option?.name ?? null }
  }

  /** Oyu işleyecek tek taraf olmak için: ikinci oy ya da yarış durumunda false. */
  function claim(id) {
    const entry = book.get(id)
    if (!entry || entry.used) return false
    entry.used = true
    return true
  }

  /** Anketi herkesten siler. */
  async function discard(id) {
    const entry = book.get(id)
    book.delete(id)
    if (entry) await send(entry.jid, { delete: entry.key })
  }

  /** Bu kişiye sorulmuş, hâlâ açık bütün anketleri siler (soru başka yoldan cevaplandı ya da yenilendi). */
  async function closeFor(phone) {
    const open = [...book].filter(([, entry]) => entry.phone === phone)
    for (const [id, entry] of open) {
      entry.used = true
      book.delete(id)
    }
    for (const [, entry] of open) await send(entry.jid, { delete: entry.key })
  }

  return { open, read, claim, discard, closeFor }
}

/**
 * Oy gelince: kayıt hâlâ var mı, oyu bir kez al, anketi sil, cevabı işle.
 * Kayıt kontrol edilemezse anket silinmez; kişi yeniden oy verebilir.
 */
export function createVoteHandler({ polls, registry, bot, log }) {
  return async function onVote(vote) {
    if (!vote.option) return log('anket oyu boş ya da anlaşılamadı: anket duruyor')
    let member
    try {
      member = await registry.find(vote.phone)
    } catch (error) {
      return log(`kayıt kontrol edilemedi, oy işlenmedi: ${errorCode(error)}`)
    }
    if (!member) return log('kaydı olmayan kişinin anket oyu: yok sayıldı')
    if (!polls.claim(vote.id)) return
    await polls.discard(vote.id).catch((error) => log(`anket silinemedi: ${errorCode(error)}`))
    const handled = await bot.vote(vote.phone, vote.kind, vote.option, member)
    log(handled === true ? `anket oyu işlendi (${vote.kind})` : `eski anketin oyu yok sayıldı (${vote.kind})`)
  }
}
