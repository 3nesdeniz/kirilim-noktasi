// Ağ, anahtar ve WhatsApp bağlantısı gerekmez. Numara ve mesajlar sentetiktir.
import assert from 'node:assert/strict'
import { setTimeout as sleep } from 'node:timers/promises'
import { test } from 'node:test'

import { createBot } from '../src/bot.js'
import {
  AI_IMAGE_NOTE, compose, FAILED, formatResult, parseClaim, senderQuestion, UNSUPPORTED, WHY_HINT, WORKING,
} from '../src/replies.js'

const PHONE = '+905000000001'
const photo = (content = 'QUJD') => ({ type: 'image', forwarded: 'no', content, mimeType: 'image/png' })
const text = (content, forwarded = 'no') => ({ type: 'text', content, forwarded })
const done = (level, extra = {}) => ({ status: 'done', level, explanation: 'Açıklama.', rule_ids: [], ...extra })
const ASK = { status: 'needs_sender', extraction: { text: 'x', fields: {} } }

function setup(answers, options = {}) {
  const calls = []
  const sent = []
  const bot = createBot({
    analyze: async (request) => {
      calls.push(request)
      const answer = answers.shift()
      if (answer instanceof Error) throw answer
      return answer
    },
    send: async (_, message) => sent.push(message),
    ...options,
  })
  return { bot, calls, sent }
}

test('para isteyen mesajda önce kim gönderdiği sorulur, cevapla ikinci çağrı yapılır', async () => {
  const { bot, calls, sent } = setup([ASK, done('high_risk', { rule_reason: 'Kural.', model_reason: 'Model.' })])

  await bot.handle(PHONE, text('Anne acil para gönder'))
  assert.equal(sent.at(-1), compose(senderQuestion(false)))
  await bot.handle(PHONE, text('1'))

  assert.equal(calls[1].senderClaim, 'known')
  assert.deepEqual(calls[1].extraction, ASK.extraction)
  // Sonuç kısadır; gerekçeler "?" ile ayrıca istenir.
  assert.match(sent.at(-1), /Yüksek risk/)
  assert.doesNotMatch(sent.at(-1), /Kural kontrolü|Yapay zeka değerlendirmesi/)
})

test('anlaşılmayan kısa cevapta soru yinelenir, motor çağrılmaz', async () => {
  const { bot, calls, sent } = setup([ASK])
  await bot.handle(PHONE, text('Para gönder'))
  await bot.handle(PHONE, text('ne?'))
  assert.equal(calls.length, 1)
  assert.equal(sent.at(-1), compose(senderQuestion(false)))
})

test('süre dolunca "emin değilim" sayılır', async () => {
  const { bot, calls, sent } = setup([ASK, done('suspicious')], { timeoutMs: 20 })
  await bot.handle(PHONE, text('Para gönder'))
  await sleep(60)
  assert.equal(calls[1].senderClaim, 'unsure')
  assert.match(sent.at(-1), /Şüpheli/)
})

test('cevap beklerken yeni mesaj gelirse önceki sonuçsuz kalmaz', async () => {
  const { bot, calls } = setup([ASK, done('suspicious'), done('no_known_threat')])
  await bot.handle(PHONE, text('Para gönder'))
  await bot.handle(PHONE, text('Kargonuz dağıtıma çıktı, bugün teslim edilecek.', 'yes'))
  assert.deepEqual(calls.map((c) => c.senderClaim), [undefined, 'unsure', undefined])
})

test('motor hatasında ya da tanınmayan cevapta seviye verilmez', async () => {
  for (const answer of [new Error('HTTP 503'), { status: 'done' }, { status: 'tuhaf' }]) {
    const { bot, sent } = setup([answer])
    await bot.handle(PHONE, text('merhaba'))
    assert.deepEqual(sent, [compose(WORKING), compose(FAILED)])
  }
})

test('sesli anlatımda arayanı tanıma sorulur; medya sırası gelince indirilir', async () => {
  const { bot, calls, sent } = setup([ASK, done('high_risk')])
  await bot.handle(PHONE, {
    type: 'voice',
    forwarded: 'no',
    load: async () => ({ content: 'QUJD', mimeType: 'audio/ogg' }),
  })
  assert.deepEqual(calls[0].message, { type: 'voice', content: 'QUJD', mime_type: 'audio/ogg' })
  assert.equal(sent.at(-1), compose(senderQuestion(true)))
  await bot.handle(PHONE, text('hayır'))
  assert.equal(calls[1].senderClaim, 'unknown')
})

test('seçenek cevapları', () => {
  assert.equal(parseClaim(' 2. '), 'unknown')
  assert.equal(parseClaim('Emin değilim'), 'unsure')
  assert.equal(parseClaim('TANIDIĞIM BİRİ'), 'known')
  assert.equal(parseClaim('evet'), null) // yazılı soruda evet bir seçenek değildir
})

test('IBAN maskelenir, resmî olmayan adres tıklanamaz yazılır', () => {
  const out = compose('TR12 0000 0000 0000 0000 0000 34 için ptt-kargo.example ve ptt.gov.tr')
  assert.match(out, /TR12 •••• 34/)
  assert.match(out, /ptt-kargo\[\.\]example/)
  assert.match(out, /ptt\.gov\.tr/)
})

test('sabit metinlerde ve sonuçlarda "güvenli" geçmez', () => {
  const texts = [WORKING, FAILED, UNSUPPORTED, senderQuestion(true), senderQuestion(false)]
  for (const level of ['high_risk', 'suspicious', 'no_known_threat']) {
    texts.push(formatResult(done(level, { model_failed: true }), { voice: true }))
  }
  for (const value of texts) assert.doesNotMatch(value.toLocaleLowerCase('tr'), /güvenli(?![kğ])/)
})

test('yapay zeka görseli tahmini her durumda eklenir; yoksa hiçbir şey eklenmez', async () => {
  const results = [
    done('high_risk'), done('suspicious'), done('no_known_threat'),
    { status: 'off_topic', reply: 'Yalnızca şüpheli mesajları kontrol ederim.' },
    { status: 'unreadable', reply: 'Okunamadı.' },
    { status: 'needs_address', reply: 'Adresi gönderin.' },
  ]
  for (const result of results) {
    assert.ok(formatResult({ ...result, ai_image_guess: true }).endsWith(AI_IMAGE_NOTE))
    for (const guess of [false, undefined, 'true']) {
      assert.ok(!formatResult({ ...result, ai_image_guess: guess }).includes(AI_IMAGE_NOTE))
    }
  }
  const { bot, sent } = setup([{ ...ASK, ai_image_guess: true }])
  await bot.handle(PHONE, photo())
  await bot.handle(PHONE, text('1'))
  assert.equal(sent.at(-1), compose(`${senderQuestion(false)}\n\n${AI_IMAGE_NOTE}`))
})

const LONG = 'Mesaj tanıdık biri gibi yazıyor. Acele para istiyor. Parayı göndermeyin, önce kişiyi sesli arayın.'

test('sonuç tek bakışta okunur: renk çubuğu, seviye ve ne yapılacağı; yeşil yoktur', () => {
  const bars = { high_risk: '🟥', suspicious: '🟨', no_known_threat: '🟦' }
  const titles = { high_risk: 'Yüksek risk', suspicious: 'Şüpheli', no_known_threat: 'Bilinen tehdit bulunamadı' }
  for (const level of Object.keys(bars)) {
    const out = formatResult(done(level, { explanation: LONG, rule_reason: 'Kural.', model_reason: 'Model.' }))
    const [bar, title, line] = out.split('\n')
    assert.equal(bar, bars[level].repeat(5))
    assert.equal(title, `*${titles[level]}*`)
    assert.equal(line, level === 'no_known_threat' ? 'Yine de dikkatli olun.' : 'Parayı göndermeyin, önce kişiyi sesli arayın.')
    assert.ok(out.endsWith(WHY_HINT))
    assert.doesNotMatch(out, /Mesaj tanıdık biri|Kural kontrolü|Yapay zeka değerlendirmesi/)
    // Yeşil, bilinen tehdit bulunamadı için bile kullanılmaz.
    assert.doesNotMatch(out, /[🟢🟩✅✔]/u)
    assert.doesNotMatch(out.toLocaleLowerCase('tr'), /güvenli(?![kğ])/)
  }
})

test('gösterilecek açıklama yoksa "?" ipucu da yoktur; eksik kontrol görünür kalır', () => {
  const out = formatResult({ status: 'done', level: 'suspicious', model_failed: true })
  assert.ok(!out.includes(WHY_HINT))
  assert.match(out, /Eksik kontrol/)
})

test('"?" yazınca uzun açıklama gelir, motor çağrılmaz; başka mesaj gelince bırakılır', async () => {
  const { bot, calls, sent } = setup([
    done('high_risk', { explanation: LONG, rule_reason: 'Kural.', model_reason: 'Model.' }),
    done('suspicious', { explanation: '' }), // gösterilecek açıklaması yok
    { status: 'off_topic', reply: 'Yalnızca şüpheli mesajları kontrol ederim.' },
  ])
  await bot.handle(PHONE, text('Anne acil para gönder', 'yes'))
  assert.ok(sent.at(-1).endsWith(WHY_HINT))

  await bot.handle(PHONE, text('?'))
  assert.equal(calls.length, 1)
  assert.equal(sent.at(-1), compose(`${LONG}\n\nKural kontrolü: Kural.\n\nYapay zeka değerlendirmesi: Model.`))

  // Tekrar sorulabilir.
  await bot.handle(PHONE, text('neden'))
  assert.match(sent.at(-1), /Kural kontrolü: Kural\./)
  assert.equal(calls.length, 1)

  // Yeni bir mesaj eski açıklamayı bırakır; "?" artık sıradan bir mesajdır ve motora gider.
  await bot.handle(PHONE, text('Başka bir mesaj', 'yes'))
  await bot.handle(PHONE, text('?'))
  assert.equal(calls.length, 3)
  assert.ok(!sent.at(-1).includes('Kural kontrolü'))
})

test('önceki sonuç yokken "?" sıradan bir mesajdır', async () => {
  const { bot, calls } = setup([{ status: 'off_topic', reply: 'Yalnızca şüpheli mesajları kontrol ederim.' }])
  await bot.handle(PHONE, text('?'))
  assert.equal(calls.length, 1)
})

test('açıklama süresi dolunca "?" bir şey getirmez', async () => {
  const { bot, calls, sent } = setup(
    [done('high_risk', { explanation: LONG }), { status: 'off_topic', reply: 'Tamam.' }],
    { detailsTtlMs: 20 },
  )
  await bot.handle(PHONE, text('Anne acil para gönder', 'yes'))
  await sleep(60)
  await bot.handle(PHONE, text('?'))
  assert.equal(calls.length, 2)
  assert.ok(!sent.at(-1).includes(LONG))
})
