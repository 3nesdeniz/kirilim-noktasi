package com.kalkan.kalkanmobile

import java.net.IDN

/**
 * Chrome'un adres çubuğundaki yazıdan kontrol edilecek alan adını çıkarır.
 * Yol, parametre ve kişiye özel hiçbir şey alınmaz: yalnızca alan adı.
 */
object UrlBar {
    private const val LABEL = "[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?"
    private val pattern = Regex("^$LABEL(?:\\.$LABEL)+$")

    /** Çok bilinen siteler sunucuya hiç sorulmaz; gezinti geçmişi gereksiz yere gitmesin. */
    private val common = setOf(
        "google.com", "youtube.com", "whatsapp.com", "instagram.com",
        "facebook.com", "wikipedia.org", "gmail.com",
    )

    /**
     * Alan adı değilse (arama yazısı, chrome://, IP, tek kelime) null.
     * [skipCommon]: çok bilinen siteler de null döner; yalnızca sunucuya sorulacak
     * adres seçilirken kullanılır, "hangi sayfadayız" sorusunda kapatılır.
     */
    fun hostOf(text: String?, skipCommon: Boolean = true): String? {
        val raw = text?.trim()?.lowercase() ?: return null
        if (raw.isEmpty() || raw.any { it.isWhitespace() }) return null

        val withoutScheme = raw.removePrefix("https://").removePrefix("http://")
        val authority = withoutScheme.takeWhile { it != '/' && it != '?' && it != '#' }
        val host = authority.substringBefore(':').trimEnd('.').removePrefix("www.")
        val ascii = runCatching { IDN.toASCII(host) }.getOrNull() ?: return null

        if (ascii.length > 253 || !pattern.matches(ascii)) return null
        // IP adresleri ve rakamla biten adlar alan adı değildir.
        if (ascii.substringAfterLast('.').none { it.isLetter() }) return null
        if (skipCommon && common.any { ascii == it || ascii.endsWith(".$it") }) return null
        return ascii
    }

    /** Uyarıda tıklanamaz yazım: `ornek[.]com`. */
    fun defang(host: String) = host.replace(".", "[.]")
}
