// Botun ilk mesajı attığı tek durum: davet.
//
// Dikkat: bağlanan numara bir kişinin kendi numarası olabilir ve kuyruğa uygulamadan (ya da deneme
// verisinden) herhangi bir numara girebilir. Bu yüzden davet yalnızca elle yazılan izin listesindeki
// numaralara gider (KALKAN_INVITE_TO). Liste boşsa kuyruk hiç okunmaz.
import { errorCode } from './backend.js'
import { maskPhone } from './registry.js'
import { compose } from './replies.js'

/** allowed: "+90..." numaraları. deliver(phone, text): numara WhatsApp'ta yoksa false. */
export function createInviteSender({ members, allowed, deliver, log }) {
  const handled = new Set() // aynı iş bu çalıştırmada bir kez ele alınır
  let busy = false

  return async function poll() {
    if (busy) return
    busy = true
    try {
      for (const item of await members.outbox()) {
        if (handled.has(item.id) || item.kind !== 'invite') continue
        handled.add(item.id)
        if (!allowed.has(item.phone)) {
          log(`davet gönderilmedi, izin listesinde değil: ${maskPhone(item.phone)}`)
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
