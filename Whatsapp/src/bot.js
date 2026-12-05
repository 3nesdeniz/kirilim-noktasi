// Konuşma akışı. WhatsApp'tan bağımsızdır; gönderen kayıtlı olduğu doğrulandıktan sonra çağrılır.
// Ham mesaj yalnızca bellekte, "kim gönderdi?" cevabı beklenirken tutulur; diske ve loga yazılmaz.
import { errorCode } from './backend.js'
import {
  compose, consentQuestion, FAILED, formatResult, isStop, NOT_DONE, NOT_SHARED, parseClaim, parseConsent,
  senderQuestion, sharedNotice, shareQuestion, STOPPED, UNSUPPORTED, WELCOME, withImageNote, WORKING,
} from './replies.js'

const ANSWER_TIMEOUT_MS = 10 * 60_000

/** members: koruma grubu API'si (backend.js). Dosya kipinde null: davet, KAPAT ve olay kaydı yoktur. */
export function createBot({ analyze, send, members = null, timeoutMs = ANSWER_TIMEOUT_MS, log = () => {} }) {
  // telefon -> beklenen cevap: { request } "kim gönderdi?", { report, member } "özet paylaşılsın mı?"
  const pending = new Map()
  const queues = new Map() // telefon -> son iş; aynı kişinin mesajları sırayla işlenir

  const inOrder = (phone, task) => {
    const next = (queues.get(phone) ?? Promise.resolve())
      .then(task)
      .catch((error) => log(`hata: ${error.name}`))
    queues.set(phone, next)
    return next
  }

  const say = (phone, text) => send(phone, compose(text))

  function hold(phone, entry) {
    const timer = setTimeout(
      () =>
        inOrder(phone, async () => {
          if (pending.get(phone)?.timer !== timer) return
          await expire(phone) // cevap gelmedi
        }),
      timeoutMs,
    )
    timer.unref?.()
    pending.set(phone, { ...entry, timer })
  }

  function take(phone) {
    const entry = pending.get(phone)
    clearTimeout(entry.timer)
    pending.delete(phone)
    return entry
  }

  /** Cevapsız kalan soru: gönderen "emin değilim" sayılır, özet paylaşılmaz. */
  function expire(phone) {
    const { request, report, member } = take(phone)
    return report ? save(phone, member, report, false) : check(phone, request, 'unsure')
  }

  async function check(phone, request, senderClaim) {
    let result
    let reply
    try {
      result = await analyze({
        message: request.message,
        forwarded: request.forwarded,
        extraction: request.extraction,
        senderClaim,
      })
      if (result.status === 'needs_sender' && result.extraction && !senderClaim) {
        hold(phone, { request: { ...request, extraction: result.extraction } })
        log('cevap bekleniyor: kim gönderdi?')
        await say(phone, withImageNote(senderQuestion(request.narration), result))
        return
      }
      reply = formatResult(result, request)
      log(`sonuç: ${result.level ?? result.status} ${(result.rule_ids ?? []).join(',')}`.trim())
    } catch (error) {
      log(`kontrol başarısız: ${errorCode(error)}`)
      return say(phone, FAILED) // arıza bir karar değildir
    }
    await say(phone, reply)
    await report(phone, request.member, result)
  }

  /** Sonucun özetini API'ye yazar. Yüksek risk kendiliğinden, şüpheli kişiye sorularak paylaşılır. */
  async function report(phone, member, result) {
    if (!members || !member?.memberId || !['high_risk', 'suspicious'].includes(result.level)) return
    const event = {
      member_id: member.memberId,
      channel: 'whatsapp',
      level: result.level,
      rule_ids: result.rule_ids ?? [],
      indicators: result.indicators, // API yalnızca anahtarlı özetlerini saklar
    }
    // Kurucu yöneticinin kendisidir; "KAPAT" demiş kişiye de sorulmaz.
    if (result.level === 'suspicious' && member.notify && member.role !== 'owner') {
      hold(phone, { report: event, member })
      return say(phone, shareQuestion(member.account))
    }
    await save(phone, member, event, result.level === 'high_risk')
  }

  /** Olayı bir kez yazar (API yinelenen kaydı ayırmaz). Yazılamadıysa false. */
  async function save(phone, member, event, share) {
    let shared
    try {
      ;({ shared } = await members.event({ ...event, share_with_admin: share }))
    } catch (error) {
      log(`olay kaydedilemedi: ${errorCode(error)}`)
      return false
    }
    log(`olay kaydedildi (${event.level}), yöneticiyle ${shared ? 'paylaşıldı' : 'paylaşılmadı'}`)
    if (shared && member.role !== 'owner') await say(phone, sharedNotice(member.account))
    return true
  }

  async function answerShare(phone, share) {
    const { report: event, member } = take(phone)
    const saved = await save(phone, member, event, share)
    if (!share) return say(phone, NOT_SHARED)
    if (!saved) return say(phone, NOT_DONE)
  }

  /** Onay gelmeden içerik kontrol edilmez ve medya indirilmez; yalnızca davet sorulur. */
  async function consent(phone, member, typed) {
    const answer = typed && parseConsent(typed)
    if (!answer) return say(phone, consentQuestion(member.account))
    try {
      await members.consent(member.memberId, answer)
    } catch (error) {
      log(`davet cevabı kaydedilemedi: ${errorCode(error)}`)
      return say(phone, NOT_DONE)
    }
    log(`davet cevabı: ${answer === 'yes' ? 'evet' : 'hayır, numara silindi'}`)
    // "Hayır"da numara silinir ve başka mesaj gönderilmez.
    if (answer === 'yes') await say(phone, WELCOME)
  }

  async function stop(phone, member) {
    try {
      await members.notify(member.memberId, false)
    } catch (error) {
      log(`bildirim kapatılamadı: ${errorCode(error)}`)
      return say(phone, NOT_DONE)
    }
    log('bildirim kapatıldı')
    const waiting = pending.get(phone)
    if (waiting?.report) await save(phone, member, take(phone).report, false)
    else if (waiting?.request.member) waiting.request.member = { ...waiting.request.member, notify: false }
    return say(phone, STOPPED)
  }

  /**
   * incoming: { type: 'text' | 'image' | 'voice', forwarded, content, mimeType?, load? }
   * member: kayıt bilgisi; dosya kipinde consent ve memberId yoktur.
   */
  async function receive(phone, incoming, member) {
    // Cevaplar ve KAPAT kişinin kendi yazdığıdır; iletilen mesaj komut sayılmaz.
    const typed = incoming.type === 'text' && incoming.forwarded === 'no' ? incoming.content : null
    if (member?.consent === 'pending') return consent(phone, member, typed)
    if (members && member?.memberId && typed && isStop(typed)) return stop(phone, member)

    const waiting = pending.get(phone)
    if (waiting && typed !== null) {
      if (waiting.report) {
        const answer = parseConsent(typed)
        if (answer) return answerShare(phone, answer === 'yes')
      } else {
        const claim = parseClaim(typed, waiting.request.narration)
        if (claim) return check(phone, take(phone).request, claim)
      }
      // Link içermeyen kısa yazı, yeni bir mesaj değil anlaşılmayan bir cevaptır.
      if (typed.trim().length <= 25 && !/\p{L}\.\p{L}{2}/u.test(typed)) {
        return say(
          phone,
          waiting.report ? shareQuestion(waiting.member.account) : senderQuestion(waiting.request.narration),
        )
      }
    }
    // Yeni mesaj geldi: önceki cevapsız kalmasın.
    if (waiting) await expire(phone)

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
      member,
    })
  }

  return {
    handle: (phone, incoming, member) => inOrder(phone, () => receive(phone, incoming, member)),
    unsupported: (phone, member) =>
      inOrder(phone, () =>
        say(phone, member?.consent === 'pending' ? consentQuestion(member.account) : UNSUPPORTED),
      ),
  }
}
