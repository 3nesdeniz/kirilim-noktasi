package com.kalkan.kalkanmobile

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class UrlBarTest {
    @Test
    fun `alan adini adres cubugundan cikarir`() {
        assertEquals("ornek.example", UrlBar.hostOf("ornek.example"))
        assertEquals("ornek.example", UrlBar.hostOf("https://www.ornek.example/yol?a=1#b"))
        assertEquals("ornek.example", UrlBar.hostOf("HTTP://Ornek.Example:8080/x"))
        assertEquals("alt.ornek.example", UrlBar.hostOf("  alt.ornek.example/  "))
        assertEquals("xn--bcher-kva.example", UrlBar.hostOf("bücher.example"))
    }

    @Test
    fun `www on eki atilir ama alt alan adlari kalir`() {
        assertEquals("ornek.example", UrlBar.hostOf("www.ornek.example"))
        assertEquals("wwwx.ornek.example", UrlBar.hostOf("wwwx.ornek.example"))
    }

    @Test
    fun `alan adi olmayan yazilar null doner`() {
        listOf(
            null, "", "   ", "pizza tarifi", "ornek.example tarifi", "chrome://newtab",
            "about:blank", "localhost", "localhost:8080", "192.168.1.10", "10.0.2.2:5080",
            "a@ornek.example", "tek", "-ornek.example", "ornek-.example", "ornek..example",
            "file:///sdcard/x.html", "Arama yapın ya da web adresi yazın",
        ).forEach { assertNull("'$it' alan adi sayilmamali", UrlBar.hostOf(it)) }
    }

    @Test
    fun `cok bilinen siteler sunucuya sorulmaz`() {
        assertNull(UrlBar.hostOf("google.com"))
        assertNull(UrlBar.hostOf("https://www.youtube.com/watch?v=x"))
        assertNull(UrlBar.hostOf("mail.google.com"))
        assertEquals("google.com.ornek.example", UrlBar.hostOf("google.com.ornek.example"))
        assertEquals("notgoogle.com", UrlBar.hostOf("notgoogle.com"))
    }

    @Test
    fun `sayfa degisimi icin bilinen siteler de okunur`() {
        assertEquals("google.com", UrlBar.hostOf("google.com", skipCommon = false))
        assertEquals("mail.google.com", UrlBar.hostOf("https://mail.google.com/", skipCommon = false))
        assertNull(UrlBar.hostOf("Arama yapın ya da web adresi yazın", skipCommon = false))
    }

    @Test
    fun `uyarida adres tiklanamaz yazilir`() {
        assertEquals("ornek[.]example", UrlBar.defang("ornek.example"))
    }
}
