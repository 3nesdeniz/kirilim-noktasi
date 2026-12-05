// Bağlantı kodunu tarayıcıda gösterir: terminalde çizilen kod açık temada ya da küçük pencerede okunmayabiliyor.
import { execFile } from 'node:child_process'
import { writeFile } from 'node:fs/promises'

const page = (body, refresh = '') =>
  `<!doctype html><meta charset="utf-8">${refresh}<title>TruSend WhatsApp</title>
<style>body{margin:0;min-height:100vh;display:flex;flex-direction:column;gap:16px;align-items:center;
justify-content:center;background:#fff;color:#111;font:20px sans-serif;text-align:center}
svg{width:70vmin;height:70vmin}</style>
${body}\n`

const toSvg = (text) =>
  new Promise((resolve, reject) => {
    const child = execFile('qrencode', ['-t', 'SVG', '-m', '4', '-o', '-'], (error, svg) =>
      error ? reject(error) : resolve(svg.slice(svg.indexOf('<svg'))),
    )
    child.stdin.end(text) // kod komut satırına yazılmaz
  })

/** Sayfa 3 saniyede bir yenilenir; kod değiştikçe en güncelini gösterir. */
export async function showQr(path, qr) {
  const body = `<p>WhatsApp &gt; Bağlı cihazlar &gt; Cihaz bağla</p>${await toSvg(qr)}`
  await writeFile(path, page(body, '<meta http-equiv="refresh" content="3">'), { mode: 0o600 })
}

export const showConnected = (path) =>
  writeFile(path, page('<p>Bağlandı. Bu sekmeyi kapatabilirsiniz.</p>'), { mode: 0o600 })
