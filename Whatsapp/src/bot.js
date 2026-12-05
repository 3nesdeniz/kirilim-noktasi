// Konuşma akışı. WhatsApp'tan bağımsızdır; gönderen kayıtlı olduğu doğrulandıktan sonra çağrılır.
// Ham mesaj yalnızca bellekte, "kim gönderdi?" cevabı beklenirken tutulur; diske ve loga yazılmaz.
import { compose, FAILED, formatResult, parseClaim, senderQuestion, UNSUPPORTED, WORKING } from './replies.js'

const SENDER_TIMEOUT_MS = 10 * 60_000

export function createBot({ analyze, send, timeoutMs = SENDER_TIMEOUT_MS, log = () => {} }) {
  const pending = new Map() // telefon -> { request, timer }
  const queues = new Map() // telefon -> son iş; aynı kişinin mesajları sırayla işlenir

  const inOrder = (phone, task) => {
    const next = (queues.get(phone) ?? Promise.resolve())
      .then(task)
      .catch((error) => log(`hata: ${error.name}`))
    queues.set(phone, next)
    return next
  }

  const say = (phone, text) => send(phone, compose(text))

  function hold(phone, request) {
    const timer = setTimeout(
      () =>
        inOrder(phone, async () => {
          if (pending.get(phone)?.timer !== timer) return
          pending.delete(phone)
          await check(phone, request, 'unsure') // cevap gelmedi
        }),
      timeoutMs,
    )
    timer.unref?.()
    pending.set(phone, { request, timer })
  }

  function take(phone) {
    const { request, timer } = pending.get(phone)
    clearTimeout(timer)
    pending.delete(phone)
    return request
  }

  async function check(phone, request, senderClaim) {
    let reply
    try {
      const result = await analyze({
        message: request.message,
        forwarded: request.forwarded,
        extraction: request.extraction,
        senderClaim,
      })
      if (result.status === 'needs_sender' && result.extraction && !senderClaim) {
        hold(phone, { ...request, extraction: result.extraction })
        log('cevap bekleniyor: kim gönderdi?')
        await say(phone, senderQuestion(request.narration))
        return
      }
      reply = formatResult(result, request)
      log(`sonuç: ${result.level ?? result.status} ${(result.rule_ids ?? []).join(',')}`.trim())
    } catch (error) {
      // Hata metni cevap gövdesinden parça taşıyabilir (bozuk JSON); yalnızca kod ya da tür yazılır.
      const status = error.message.startsWith('HTTP ') ? error.message : error.name
      log(`kontrol başarısız: ${error.cause?.code ?? status}`)
      reply = FAILED // arıza bir karar değildir
    }
    await say(phone, reply)
  }

  /** incoming: { type: 'text' | 'image' | 'voice', forwarded, content, mimeType?, load? } */
  async function receive(phone, incoming) {
    const waiting = pending.get(phone)
    if (waiting && incoming.type === 'text' && incoming.forwarded === 'no') {
      const claim = parseClaim(incoming.content, waiting.request.narration)
      if (claim) return check(phone, take(phone), claim)
      // Link içermeyen kısa yazı, yeni bir mesaj değil anlaşılmayan bir cevaptır.
      const short = incoming.content.trim().length <= 25 && !/\p{L}\.\p{L}{2}/u.test(incoming.content)
      if (short) return say(phone, senderQuestion(waiting.request.narration))
    }
    // Yeni mesaj geldi: önceki cevapsız kalmasın.
    if (waiting) await check(phone, take(phone), 'unsure')

    await say(phone, WORKING)
    let media
    try {
      media = incoming.load ? await incoming.load() : incoming
    } catch (error) {
      log(`medya alınamadı: ${error.name}`)
      return say(phone, FAILED)
    }
    const voice = incoming.type === 'voice'
    await check(phone, {
      message: { type: incoming.type, content: media.content, mime_type: media.mimeType },
      forwarded: incoming.forwarded,
      voice,
      // İletilmemiş sesli mesaj, kullanıcının kendi anlatımıdır.
      narration: voice && incoming.forwarded === 'no',
    })
  }

  return {
    handle: (phone, incoming) => inOrder(phone, () => receive(phone, incoming)),
    unsupported: (phone) => inOrder(phone, () => say(phone, UNSUPPORTED)),
  }
}
