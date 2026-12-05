// Demo yardımcısı: mobil uygulama API'ye bağlanana kadar kayıt eklemek için.
//   npm run add-person -- <kurucu numarası>                      yalnızca grubu kurar (kurucu da kayıtlı olur)
//   npm run add-person -- <kurucu numarası> <kişi numarası> "Ad"  kişi ekler; "Evet" diyene kadar onay bekler
// Kişi eklemek, "numaranın sahibi WhatsApp mesajı almayı kabul etti" beyanıdır; kabul etmeyeni eklemeyin.
// Kurucu adı için KALKAN_OWNER_NAME. Numaralar loga yazılmaz.
import { BACKEND_URL, openRegistry } from './config.js'
import { normalizePhone } from './registry.js'

const [owner, person] = [process.argv[2], process.argv[3]].map(normalizePhone)
const name = process.argv[4] ?? ''
if (!owner || (process.argv[3] && !person)) {
  console.error('Kullanım: npm run add-person -- +905000000000 [+905000000001 "Ayşe Teyze"]')
  process.exit(1)
}

const { appRequest } = await openRegistry()
if (!appRequest) {
  console.error('Dosya kipinde (KALKAN_REGISTRY) numaralar dosyaya elle yazılır.')
  process.exit(1)
}

async function call(method, path, body) {
  const response = await appRequest(method, path, owner, body)
  const answer = await response.json().catch(() => ({}))
  if (!response.ok) throw new Error(`${method} ${path}: ${response.status} ${answer.error ?? ''}`)
  return answer
}

try {
  const group = await appRequest('GET', '/app/group', owner)
  if (group.status === 404) {
    await call('PUT', '/app/group', { name: process.env.KALKAN_OWNER_NAME ?? '' })
    console.log('Grup kuruldu; kurucu numarası kayıtlı.')
  }
  if (person) {
    await call('POST', '/app/people', { phone: person, name, declared: true })
    console.log('Kişi eklendi, onay bekliyor. Bot ilk mesajında davet sorusunu soracak.')
  }
} catch (error) {
  console.error(`Eklenemedi (${BACKEND_URL}): ${error.message}`)
  process.exit(1)
}
