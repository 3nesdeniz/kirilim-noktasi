package com.kalkan.kalkanmobile

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class CallNumberTest {
    @Test
    fun `her yazilis ayni numaraya cikar`() {
        listOf(
            "+905376020518", "+90 537 602 05 18", "+90 (537) 602-05-18", "00905376020518",
            "905376020518", "05376020518", "0 537 602 05 18", "5376020518", "tel:+905376020518".removePrefix("tel:"),
        ).forEach { assertEquals("'$it'", "+905376020518", CallCheck.normalize(it)) }
    }

    @Test
    fun `rakam yoksa numara yoktur`() {
        assertNull(CallCheck.normalize(""))
        assertNull(CallCheck.normalize("Gizli numara"))
    }

    @Test
    fun `ozet sunucudakiyle ayni sha256 onaltilik kucuk harf`() {
        // Sunucu listesine yazılan "+905376020518" için hesaplanan özet (python hashlib).
        assertEquals("eabde8785036e03b331d49b3bb52d51b7f41ffb2db711f86c1ac4c5cbe0af2bc", CallCheck.hashOf("+905376020518"))
    }
}
