// Kontrol API'si: POST /analyze (sözleşme: docs/mimari.md, "API ile motor arasındaki sözleşme").
export function engineClient(baseUrl, { fetch: send = fetch, timeoutMs = 120_000 } = {}) {
  return async ({ message, forwarded, extraction, senderClaim, imageCheck }) => {
    const response = await send(new URL('/analyze', baseUrl), {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      // undefined alanlar JSON'a girmez.
      body: JSON.stringify({
        message,
        forwarded,
        extraction,
        sender_claim: senderClaim,
        // Fotoğraf kontrolü yalnızca 1. çağrıda istenir; 2. çağrıda sonuç extraction içinde gelir.
        image_check: imageCheck && !extraction ? true : undefined,
      }),
      signal: AbortSignal.timeout(timeoutMs),
    })
    if (!response.ok) throw new Error(`HTTP ${response.status}`)
    return response.json()
  }
}
