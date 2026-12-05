// Koruma grubu API'si (api/README.md, "Bot uçları"): kayıtlı numara, davet, KAPAT ve kontrol sonucu.
import { createHash } from 'node:crypto'

// API'ye numaranın kendisi değil özeti gider. Özet numarayı anonim yapmaz.
const phoneHash = (phone) => createHash('sha256').update(phone).digest('hex')

export function backendClient(baseUrl, key, { fetch: send = fetch, timeoutMs = 10_000 } = {}) {
  const raw = (method, path, body, headers) =>
    send(new URL(path, baseUrl), {
      method,
      headers: { 'content-type': 'application/json', 'x-kalkan-key': key, ...headers },
      body: body && JSON.stringify(body),
      signal: AbortSignal.timeout(timeoutMs),
    })

  async function call(method, path, body) {
    const response = await raw(method, path, body)
    if (!response.ok) throw new Error(`HTTP ${response.status}`)
    return response.status === 204 ? null : response.json()
  }
  const member = (id, action) => `/members/${encodeURIComponent(id)}/${action}`

  return {
    /** Kayıtlıysa {memberId, name, account, role, consent, notify}; değilse null. */
    async find(phone) {
      const found = await call('POST', '/members/lookup', { phone_sha256: phoneHash(phone) })
      if (found.registered === false) return null
      // Tanınmayan cevap "kayıtlı" sayılmaz.
      if (found.registered !== true || !found.member_id || !['pending', 'approved'].includes(found.consent)) {
        throw new Error('tanınmayan cevap')
      }
      const { member_id: memberId, name, account, role, consent, notify } = found
      return { memberId, name, account, role, consent, notify }
    },
    consent: (id, answer) => call('POST', member(id, 'consent'), { answer }),
    notify: (id, on) => call('POST', member(id, 'notify'), { on }),
    event: (event) => call('POST', '/events', event),
    outbox: () => call('GET', '/whatsapp/outbox'),
    sent: (id) => call('POST', `/whatsapp/outbox/${encodeURIComponent(id)}/sent`),
    /** Mobil uygulamanın uçları; bakan kişi başlıktaki numaradır. Yalnızca add-person.js kullanır. */
    appRequest: (method, path, viewer, body) => raw(method, path, body, { 'x-kalkan-phone': viewer }),
  }
}

/** Loga yazılabilecek kısa neden. Hata metni cevaptan ya da dosyadan parça taşıyabilir. */
export const errorCode = (error) =>
  error.cause?.code ?? (error.message.startsWith('HTTP ') ? error.message : error.name)
