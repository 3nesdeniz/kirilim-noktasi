// Botun ilk mesajı attığı tek durum: davet.
//
// Dikkat: bağlanan numara bir kişinin kendi numarası olabilir ve kuyruğa uygulamadan (ya da deneme
// verisinden) herhangi bir numara girebilir. Kime gideceğini KALKAN_INVITE_TO belirler: boşsa kuyruk
// hiç okunmaz, liste verilirse yalnızca o numaralar, "*" ise uygulamadan davet edilen herkes.
import { errorCode } from './backend.js'
import { maskPhone } from './registry.js'
import { compose } from './replies.js'

// Testlerin sentetik numaraları (+90 500 000 xxxx) gerçek birine ait olabilir.
const SYNTHETIC = /^\+90500000\d{4}$/

/** KALKAN_INVITE_TO değerinden süzgeç; davet kapalıysa null. normalize: numarayı "+90..." yapar. */
export function inviteFilter(value, normalize) {
  if (value?.trim() === '*') {
    return { label: 'uygulamadan davet edilen her numara', allows: (phone) => !SYNTHETIC.test(phone) }
  }
  const listed = new Set((value ?? '').split(',').map(normalize).filter(Boolean))
  if (!listed.size) return null
  return { label: `yalnızca izin listesindeki ${listed.size} numara`, allows: (phone) => listed.has(phone) }
}

/** allows(phone): davet bu numaraya gidebilir mi. deliver(phone, text): numara WhatsApp'ta yoksa false. */
export function createInviteSender({ members, allows, deliver, log }) {
  const handled = new Set() // aynı iş bu çalıştırmada bir kez ele alınır
  let busy = false

  return async function poll() {
    if (busy) return
    busy = true
    try {
      for (const item of await members.outbox()) {
        if (handled.has(item.id) || item.kind !== 'invite') continue
        handled.add(item.id)
        if (!allows(item.phone)) {
          log(`davet gönderilmedi, izinli numara değil: ${maskPhone(item.phone)}`)
          continue
        }
        // API'deki metinde seçenek yoktur.
        if (!(await deliver(item.phone, compose(`${item.text}\n\nEvet ya da Hayır yazın.`)))) {
          log(`davet gönderilemedi, numara WhatsApp'ta yok: ${maskPhone(item.phone)}`)
          continue
        }
        await members.sent(item.id)
        log(`davet gönderildi: ${maskPhone(item.phone)}`)
      }
    } catch (error) {
      log(`davet kuyruğu işlenemedi: ${errorCode(error)}`)
    } finally {
      busy = false
    }
  }
}
