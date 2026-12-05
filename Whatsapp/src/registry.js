// Kayıtlı numaralar. Arka uçta kayıt ucu hazır olana kadar yerel bir dosyadan okunur.
import { readFileSync } from 'node:fs'

/** Numarayı "+905XXXXXXXXX" biçimine getirir; anlaşılmıyorsa null. */
export function normalizePhone(raw) {
  const text = String(raw ?? '').trim()
  const digits = text.replace(/\D/g, '')
  if (digits.length < 8) return null
  if (text.startsWith('+')) return `+${digits}`
  if (digits.startsWith('00')) return `+${digits.slice(2)}`
  if (digits.length === 11 && digits.startsWith('0')) return `+90${digits.slice(1)}`
  if (digits.length === 10 && digits.startsWith('5')) return `+90${digits}`
  return `+${digits}`
}

export const maskPhone = (phone) => `${phone.slice(0, 3)}•••••••${phone.slice(-2)}`

/** Dosya her sorguda yeniden okunur: numara eklemek için yeniden başlatmak gerekmez. */
export function fileRegistry(path) {
  return {
    /** Kayıtlıysa {account, name, role}; değilse null. Dosya okunamazsa hata fırlatır. */
    find(phone) {
      const { accounts } = JSON.parse(readFileSync(path, 'utf8'))
      for (const account of accounts) {
        const people = [{ ...account.owner, role: 'owner' }, ...(account.people ?? [])]
        const person = people.find((p) => normalizePhone(p.phone) === phone)
        if (person) {
          return { account: account.owner.name, name: person.name, role: person.role ?? 'protected' }
        }
      }
      return null
    },
  }
}
