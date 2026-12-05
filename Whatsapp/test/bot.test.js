// Ağ, anahtar ve WhatsApp bağlantısı gerekmez. Numara ve mesajlar sentetiktir.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { setTimeout as sleep } from 'node:timers/promises'
import { test } from 'node:test'

import { createBot } from '../src/bot.js'
import {
  AI_IMAGE_NOTE, compose, FAILED, formatResult, parseClaim, senderQuestion, UNSUPPORTED, WORKING,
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
  // Sonuç kısadır: kural gerekçesi yok, modelin tek satırı var.
  assert.match(sent.at(-1), /Yüksek risk/)
  assert.match(sent.at(-1), /Yapay zeka değerlendirmesi: Model\./)
  assert.doesNotMatch(sent.at(-1), /Kural kontrolü/)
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

test('sonuç kısa ve düzenli: renk çubuğu, seviye, kısa açıklama, modelin tek satırı; yeşil yoktur', () => {
  const bars = { high_risk: '🟥', suspicious: '🟨', no_known_threat: '🟦' }
  const titles = { high_risk: 'Yüksek risk', suspicious: 'Şüpheli', no_known_threat: 'Bilinen tehdit bulunamadı' }
  for (const level of Object.keys(bars)) {
    const out = formatResult(done(level, { explanation: LONG, rule_reason: 'Kural.', model_reason: 'Model. İkinci cümle.' }))
    const [bar, title, line] = out.split('\n')
    assert.equal(bar, bars[level].repeat(5))
    assert.equal(title, `*${titles[level]}*`)
    assert.equal(line, LONG)
    assert.ok(out.endsWith('\n\nYapay zeka değerlendirmesi: Model.')) // yalnızca ilk cümle
    assert.doesNotMatch(out, /Kural kontrolü|İkinci cümle/)
    // Yeşil, bilinen tehdit bulunamadı için bile kullanılmaz.
    assert.doesNotMatch(out, /[🟢🟩✅✔]/u)
    assert.doesNotMatch(out.toLocaleLowerCase('tr'), /güvenli(?![kğ])/)
  }
})

test('kart: renk görselde; altında seviye adı ve tek cümle, renk çubuğu yok', async () => {
  const cards = []
  const { bot, sent } = setup(
    [done('high_risk', { explanation: `${LONG} IBAN TR12 0000 0000 0000 0000 0000 34 ptt-kargo.example`, rule_reason: 'Kural.' })],
    { sendCard: async (phone, level, text) => cards.push({ phone, level, text }) },
  )
  await bot.handle(PHONE, text('Anne acil para gönder', 'yes'))

  assert.equal(cards.length, 1)
  assert.equal(cards[0].level, 'high_risk')
  assert.equal(cards[0].phone, PHONE)
  const caption = cards[0].text
  assert.equal(caption.split('\n')[0], '*Yüksek risk*') // görselde yazı olmadığı için ad burada
  assert.doesNotMatch(caption, /🟥|🟨|🟦/)
  assert.match(caption, /TR12 •••• 34|ptt-kargo\[\.\]example/)
  assert.equal(caption.split('\n').length, 2) // ad ve tek cümle
  // Sonuç görsel olarak gitti; yazı olarak ikinci kez gönderilmez.
  assert.equal(sent.filter((message) => message.includes('Yüksek risk')).length, 0)
})

test('kart gönderilemezse aynı sonuç yazı olarak gider', async () => {
  const logs = []
  const { bot, sent } = setup([done('suspicious', { explanation: LONG })], {
    sendCard: async () => {
      throw new Error('ağ')
    },
    log: (line) => logs.push(line),
  })
  await bot.handle(PHONE, text('Anne acil para gönder', 'yes'))
  assert.match(sent.at(-1), /🟨🟨🟨🟨🟨\n\*Şüpheli\*\nMesaj tanıdık biri gibi yazıyor/)
  assert.ok(logs.some((line) => line.startsWith('kart gönderilemedi')))
})

test('kart yalnızca karar için gider; sorular ve okunamayanlar yazıyla', async () => {
  const cards = []
  const { bot, sent } = setup([ASK, { status: 'unreadable', reply: 'Okunamadı.' }], {
    sendCard: async (...args) => cards.push(args),
  })
  await bot.handle(PHONE, text('Para gönder'))
  assert.equal(sent.at(-1), compose(senderQuestion(false)))
  await bot.handle(PHONE, text('1'))
  assert.equal(cards.length, 0)
  assert.match(sent.at(-1), /Okunamadı\./)
})

test('üç seviye kartı da var, PNG ve küçük; renkleri yeşil değil', () => {
  for (const name of ['yuksek-risk', 'supheli', 'tehdit-bulunamadi']) {
    const file = readFileSync(new URL(`../assets/${name}.png`, import.meta.url))
    assert.deepEqual([...file.subarray(0, 8)], [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a], name)
    assert.ok(file.length > 5_000 && file.length < 300_000, `${name}: ${file.length} bayt`)
  }
})

test('görselin altı kısadır: ad, açıklama, modelin tek satırı; kural gerekçesi yok; "?" sıradan mesajdır', async () => {
  const cards = []
  const { bot, calls } = setup(
    [
      done('high_risk', { explanation: LONG, rule_reason: 'Kural.', model_reason: 'Model.' }),
      { status: 'off_topic', reply: 'Tamam.' },
    ],
    { sendCard: async (_, level, text) => cards.push({ level, text }) },
  )
  await bot.handle(PHONE, text('Anne acil para gönder', 'yes'))
  assert.equal(cards[0].text, `*Yüksek risk*\n${LONG}\n\nYapay zeka değerlendirmesi: Model.`)
  assert.doesNotMatch(cards[0].text, /Kural/)

  await bot.handle(PHONE, text('?'))
  assert.equal(calls.length, 2) // açıklama beklenmez; "?" motora giden sıradan bir mesajdır
})

test('bilinen tehdit bulunamadı: başlıktaki cümle açıklamadan atılır, kalanı kısa yazılır', () => {
  const out = formatResult(
    done('no_known_threat', {
      explanation:
        'Bilinen tehdit bulunamadı, yine de şunlara dikkat edin: kişisel bilgi paylaşmayın ve gelen talepleri ' +
        'kurumun resmi kanallarından doğrulayın.',
      model_reason:
        'Mesaj sadece bir isim içeriyor, herhangi bir talep, ödeme, doğrulama veya dolandırıcılık işareti bulunmuyor.',
    }),
    { card: true },
  )
  assert.equal(
    out,
    '*Bilinen tehdit bulunamadı*\n' +
      'Yine de şunlara dikkat edin: kişisel bilgi paylaşmayın ve gelen talepleri kurumun resmi kanallarından doğrulayın.\n\n' +
      'Yapay zeka değerlendirmesi: Mesaj sadece bir isim içeriyor, herhangi bir talep, ödeme, doğrulama veya ' +
      'dolandırıcılık işareti bulunmuyor.',
  )
})

test('çok uzun açıklamada ilk ve son cümle kalır', () => {
  const long = [
    'Mesaj tanıdık biri gibi yazıyor ve acele para istiyor.',
    'Gönderen adres resmî bir kurumun adresi değil ve daha önce şikâyet edilmiş görünüyor.',
    'Mesajda ödeme için bir bağlantı var ve bağlantının nereye gittiği belli değil.',
    'Parayı göndermeyin, önce kişiyi sesli arayın.',
  ].join(' ')
  const out = formatResult(done('high_risk', { explanation: long }), { card: true })
  assert.equal(out, '*Yüksek risk*\nMesaj tanıdık biri gibi yazıyor ve acele para istiyor. Parayı göndermeyin, önce kişiyi sesli arayın.')
})

test('açıklama yoksa seviyeye göre kısa bir öneri yazılır; kart altsız kalmaz', () => {
  const caption = (level) => formatResult({ status: 'done', level, explanation: '' }, { card: true })
  assert.equal(caption('high_risk'), '*Yüksek risk*\nPara, parola ya da kod vermeyin.')
  assert.equal(caption('suspicious'), '*Şüpheli*\nEmin değilseniz kişiyi bildiğiniz numaradan arayın.')
  assert.equal(caption('no_known_threat'), '*Bilinen tehdit bulunamadı*\nYine de dikkatli olun.')
})

test('sesli anlatım ve eksik kontrol uyarıları tek kısa satırdır', () => {
  const out = formatResult(done('no_known_threat', { model_failed: true }), { voice: true, card: true })
  assert.equal(
    out,
    '*Bilinen tehdit bulunamadı*\nAçıklama.\n\nSes yanlış anlaşılmış olabilir; yazarak da kontrol edin.\n\nEksik kontrol: sonuç eksik olabilir.',
  )
})
