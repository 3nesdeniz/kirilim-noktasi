// Kullanıcıya giden bütün metinler. Kurallar: AGENTS.md "Değişmez ürün kuralları".
// Bot "güvenli" demez, IBAN'ı geri yazmaz, serbest sohbet etmez.

const HEADER = '🛡️ *Dolandırıcılık Kalkanı*'

export const WORKING = 'Kontrol ediyorum, bir dakika sürebilir.'
export const FAILED =
  'Bu mesaj kontrol edilemedi. Linke tıklamayın, para ya da kod göndermeyin; ' +
  'biraz sonra mesajı yeniden iletin.'
export const UNSUPPORTED = 'Yalnızca yazı, ekran görüntüsü ya da sesli mesaj kontrol edebilirim.'

export const STOPPED = 'Bildirim kapatıldı. Şüpheli mesajları buraya göndermeye devam edebilirsiniz.'
export const NOT_DONE = 'İşleminiz yapılamadı. Biraz sonra tekrar yazın.'
// "güvenli kelime" sabit bir hatırlatmadır, bir sonuç değildir (docs/mimari.md, bölüm 7).
export const WELCOME =
  'Kaydınız tamamlandı. Şüpheli bir mesajı, ekran görüntüsünü ya da sesli anlatımınızı buraya gönderebilirsiniz. ' +
  'Bildirimi durdurmak için KAPAT yazın.\n\n' +
  'Ailenizle aranızda bir güvenli kelime belirleyin; para isteyen yakınınıza onu sorun. Kelimeyi buraya yazmayın.'

const adminName = (account) => account || 'koruma grubunuzun yöneticisi'

export const NOT_SHARED = 'Tamam, paylaşılmadı.'
const shareText = (account) =>
  `Bu sonucun kısa bir özetini ${adminName(account)} ile paylaşalım mı? Mesajınızın kendisi paylaşılmaz.`
export const shareQuestion = (account) => `${shareText(account)}\n\nEvet ya da Hayır yazın.`
export const sharedNotice = (account) =>
  `Bu sonucun kısa özeti ${adminName(account)} ile paylaşıldı. Mesajınızın kendisi paylaşılmadı. ` +
  'Bildirimi durdurmak için KAPAT yazın.'

/** API'deki davet metniyle aynıdır (api/Kalkan.Api/Groups.cs); seçenekleri bot ekler. */
const consentText = (account) =>
  `Merhaba. ${account || 'Bir yakınınız'} sizi koruma grubuna eklemek istiyor. ` +
  'Şüpheli bir mesaj çıkarsa grubun yöneticisine kısa bir özet göndermemizi onaylıyor musunuz? ' +
  'Mesajınızın kendisi paylaşılmaz.'
export const consentQuestion = (account) => `${consentText(account)}\n\nEvet ya da Hayır yazın.`

const plain = (text) => text.trim().toLocaleLowerCase('tr').replace(/[.!)\s-]+$/, '')

export const isStop = (text) => plain(text) === 'kapat'

/** Davete cevap: "yes" | "no"; anlaşılmadıysa null. Onay gelmeden "KAPAT" yazmak da hayır demektir. */
export function parseConsent(text) {
  const answer = plain(text)
  if (answer === 'evet') return 'yes'
  return ['hayır', 'hayir', 'kapat'].includes(answer) ? 'no' : null
}

export const AI_IMAGE_NOTE = 'Bu görsel yapay zekayla üretilmiş olabilir. Bu bir tahmindir.'

/** Motorun görsel tahmini seviyeyi değiştirmez; yoksa hiçbir şey eklenmez (görsele "gerçek" denmez). */
export const withImageNote = (text, result) =>
  result.ai_image_guess === true ? `${text}\n\n${AI_IMAGE_NOTE}` : text

export const IMAGE_QUESTION =
  'Bu fotoğrafı nasıl kontrol edeyim?\n1 · Dolandırıcılık kontrolü\n2 · Yapay zekayla üretilmiş mi?\nNumarayı yazın.'
export const AI_IMAGE_NONE = 'Yapay zeka belirtisi görülmedi. Yine de dikkatli olun.'
export const AI_IMAGE_FAILED = 'Fotoğraf yapay zeka açısından incelenemedi.'
export const PHOTO_CALL = 'Fotoğrafla para ya da bilgi isteniyorsa kişiyi bildiğiniz numaradan arayın.'

/** Fotoğraf sorusuna cevap: "scam" | "ai"; anlaşılmadıysa null. Uzun bir yazı cevap sayılmaz. */
export function parseImageChoice(text) {
  const answer = plain(text).replace(/â/g, 'a')
  if (answer === '1') return 'scam'
  if (answer === '2') return 'ai'
  if (answer.length > 30) return null
  if (answer.startsWith('dolandır') || answer.startsWith('dolandir')) return 'scam'
  return answer.includes('yapay zeka') ? 'ai' : null
}

export const SCAM_HINT =
  'Fotoğraftaki mesajı dolandırıcılık açısından da kontrol etmek için fotoğrafı yeniden gönderin ve ' +
  '"Dolandırıcılık kontrolü"nü seçin.'

/** Yalnızca yapay zeka kontrolü istendi ve fotoğrafta bir istek var: gönderen sorulmaz, karar da verilmez. */
export const imageOnlyReply = (result) => `${imageCheckNote(result)}\n\n${PHOTO_CALL}\n\n${SCAM_HINT}`

/** 2. seçenekte cevaba her zaman bir fotoğraf satırı girer. Seviyeyi değiştirmez; görsele "gerçek" denmez. */
export function imageCheckNote(result) {
  if (result.ai_image_guess === true) return AI_IMAGE_NOTE
  return result.ai_image_failed === true ? AI_IMAGE_FAILED : AI_IMAGE_NONE
}

const YES_NO = ['Evet', 'Hayır']
// Seçenek adları, yazılı cevapları çözen işlevlerce (parseClaim, parseConsent, parseImageChoice) tanınır:
// oy, yazılı cevapla aynı yoldan işlenir.
const SENDER_OPTIONS = ['Tanıdığım biri', 'Tanımadığım numara', 'Emin değilim']
const IMAGE_OPTIONS = ['Dolandırıcılık kontrolü', 'Yapay zekayla üretilmiş mi?']

/**
 * Çoktan seçmeli sorular. Anket: title ve options. Önce intro metinleri yazılır (anket başlığına sığmayan
 * açıklama). fallback: anket gönderilemezse numaralı yazılı soru.
 */
export function questionFor(kind, { narration = false, account = '', note = false } = {}) {
  switch (kind) {
    case 'sender': {
      const fallback = senderQuestion(narration)
      return {
        title: narration ? 'Sizi arayan ya da yazan kişiyi tanıyor musunuz?' : 'Bu mesajı kim gönderdi?',
        options: SENDER_OPTIONS,
        intro: note ? [AI_IMAGE_NOTE] : [],
        fallback: note ? `${fallback}\n\n${AI_IMAGE_NOTE}` : fallback,
      }
    }
    case 'image':
      return { title: 'Bu fotoğrafı nasıl kontrol edeyim?', options: IMAGE_OPTIONS, intro: [], fallback: IMAGE_QUESTION }
    case 'share':
      return { title: shareText(account).slice(0, 200), options: YES_NO, intro: [], fallback: shareQuestion(account) }
    case 'consent':
      return {
        title: 'Onaylıyor musunuz?',
        options: YES_NO,
        intro: [consentText(account)],
        fallback: consentQuestion(account),
      }
    default:
      throw new Error('bilinmeyen soru')
  }
}

const TITLES = {
  high_risk: '*Yüksek risk*',
  suspicious: '*Şüpheli*',
  no_known_threat: '*Bilinen tehdit bulunamadı*',
}

/**
 * Sonucun rengi, mesajın en üstünde tek bakışta görünen bir çubuk. Yeşil yoktur:
 * "bilinen tehdit bulunamadı" bir güvence gibi okunmasın (AGENTS.md kural 1).
 */
const BARS = { high_risk: '🟥', suspicious: '🟨', no_known_threat: '🟦' }

/** Açıklama yoksa seviyeye göre kısa bir öneri. */
const FALLBACK = {
  high_risk: 'Para, parola ya da kod vermeyin.',
  suspicious: 'Emin değilseniz kişiyi bildiğiniz numaradan arayın.',
  no_known_threat: 'Yine de dikkatli olun.',
}

const MAX_EXPLANATION = 260
const sentencesOf = (text) => (text ?? '').trim().split(/(?<=[.!?])\s+/).filter(Boolean)

/**
 * Kısa açıklama: motorun en çok 3 kısa cümlesi. Uzunsa ilk cümle (ne olduğu) ile son cümle (ne yapılacağı)
 * kalır. "Bilinen tehdit bulunamadı" başlıkta yazdığı için açıklamadan atılır.
 */
export function explanationOf(result) {
  let text = (result.explanation ?? '').trim()
  if (result.level === 'no_known_threat') {
    text = text.replace(/^Bilinen tehdit bulunamadı,?\s*/i, '')
    text = text ? text[0].toLocaleUpperCase('tr') + text.slice(1) : text
  }
  const sentences = sentencesOf(text)
  if (!sentences.length) return FALLBACK[result.level] ?? null
  const all = sentences.join(' ')
  return all.length <= MAX_EXPLANATION || sentences.length < 3 ? all : `${sentences[0]} ${sentences.at(-1)}`
}

/** Modelin gerekçesinin ilk cümlesi; kural gerekçesi ve puanlar gösterilmez. */
export function modelLineOf(result) {
  const sentence = sentencesOf(result.model_reason)[0]
  return sentence ? `Yapay zeka değerlendirmesi: ${sentence}` : null
}

/** WhatsApp'ta kişisel numaradan düğme gönderilemediği için seçenekler numarayla sorulur. */
export function senderQuestion(narration) {
  const question = narration ? 'Sizi arayan ya da yazan kişiyi tanıyor musunuz?' : 'Bu mesajı kim gönderdi?'
  return `${question}\n\n1 - Tanıdığım biri\n2 - Tanımadığım numara\n3 - Emin değilim\n\n1, 2 ya da 3 yazın.`
}

const CLAIMS = {
  known: ['1', 'tanıdığım biri', 'tanıdık', 'tanidik', 'tanıyorum', 'taniyorum'],
  unknown: ['2', 'tanımadığım numara', 'tanımıyorum', 'tanimiyorum'],
  unsure: ['3', 'emin değilim', 'emin degilim', 'bilmiyorum'],
}

/** Cevap bir seçeneğe karşılık geliyorsa "known" | "unknown" | "unsure"; değilse null. */
export function parseClaim(text, narration = false) {
  const answer = plain(text)
  // "Tanıyor musunuz?" sorusuna evet / hayır da cevaptır.
  if (narration && answer === 'evet') return 'known'
  if (narration && (answer === 'hayır' || answer === 'hayir')) return 'unknown'
  return Object.keys(CLAIMS).find((claim) => CLAIMS[claim].includes(answer)) ?? null
}

const maskIban = (text) =>
  text.replace(/TR\d{2}(?:[ ]?\d){22}/gi, (iban) => {
    const compact = iban.replace(/ /g, '')
    return `${compact.slice(0, 4)} •••• ${compact.slice(-2)}`
  })

/** WhatsApp adresleri tıklanır yapar; resmî (.gov.tr) olmayanlar tıklanamaz yazılır. */
const defang = (text) =>
  text.replace(/(?:[\p{L}\p{N}-]+\.)+\p{L}{2,}/gu, (host) =>
    host.toLowerCase().endsWith('.gov.tr') ? host : host.replaceAll('.', '[.]'),
  )

export const compose = (text) => `${HEADER}\n${defang(maskIban(text))}`

/** Sonuç kartının altına yazılan metin: başlık yoktur, çünkü görselde yazar. */
export const caption = (text) => defang(maskIban(text))

/** Motorun cevabından kullanıcı metni. Tanınmayan cevap hatadır; asla "tehdit yok" varsayılmaz. */
export function formatResult(result, { voice = false, imageCheck = false, card = false } = {}) {
  const note = (text) => (imageCheck ? `${text}\n\n${imageCheckNote(result)}` : withImageNote(text, result))
  // Yazısız fotoğraf olağandır: "okuyamadım" yerine fotoğraf satırı ve ne yapılacağı söylenir.
  if (imageCheck && ['unreadable', 'off_topic'].includes(result.status)) {
    return `${imageCheckNote(result)}\n\n${PHOTO_CALL}`
  }
  if (['off_topic', 'needs_address', 'unreadable'].includes(result.status) && result.reply) {
    return note(result.reply)
  }
  const title = result.status === 'done' ? TITLES[result.level] : undefined
  if (!title) throw new Error('tanınmayan cevap')

  // Kart gidiyorsa renk görseldedir (üzerinde yazı yok); altına seviye adı, kısa açıklama ve modelin tek satırı yazılır.
  // Kart gönderilemezse üstte renk çubuğu da yazılır. Kural gerekçesi ve puanlar gönderilmez.
  const head = (card ? [title, explanationOf(result)] : [BARS[result.level].repeat(5), title, explanationOf(result)])
    .filter(Boolean)
    .join('\n')
  const parts = [head]
  const modelLine = modelLineOf(result)
  if (modelLine) parts.push(modelLine)
  if (result.level === 'no_known_threat' && voice) parts.push('Ses yanlış anlaşılmış olabilir; yazarak da kontrol edin.')
  if (result.model_failed) parts.push('Eksik kontrol: sonuç eksik olabilir.')
  return note(parts.join('\n\n'))
}
