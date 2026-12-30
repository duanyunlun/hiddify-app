package com.hiddify.hiddify

import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.io.ObjectOutputStream
import java.util.Base64

class SettingsListDecodeTest {
    @Test
    fun `decodes shared_preferences_android JSON list format`() {
        val raw = Settings.JSON_LIST_IDENTIFIER + """["com.android.vending","com.google.android.gms"]"""
        assertEquals(
            listOf("com.android.vending", "com.google.android.gms"),
            Settings.decodeFlutterStringList(raw),
        )
    }

    @Test
    fun `decodes empty JSON list`() {
        assertEquals(emptyList<String>(), Settings.decodeFlutterStringList(Settings.JSON_LIST_IDENTIFIER + "[]"))
    }

    @Test
    fun `returns empty list for malformed JSON list`() {
        assertEquals(emptyList<String>(), Settings.decodeFlutterStringList(Settings.JSON_LIST_IDENTIFIER + "{bad"))
    }

    @Test
    fun `decodes legacy Base64 ObjectInputStream list format`() {
        val bytes = ByteArrayOutputStream().also { out ->
            ObjectOutputStream(out).use { stream ->
                stream.writeObject(listOf("com.twitter.android", "org.telegram.messenger.web"))
            }
        }.toByteArray()
        val raw = Settings.LIST_IDENTIFIER + Base64.getEncoder().encodeToString(bytes)
        assertEquals(
            listOf("com.twitter.android", "org.telegram.messenger.web"),
            Settings.decodeFlutterStringList(raw, Base64.getDecoder()::decode),
        )
    }

    @Test
    fun `decodes legacy semicolon-delimited string and empty string`() {
        assertEquals(listOf("a", "b", "c"), Settings.decodeFlutterStringList("a;b;;c"))
        assertEquals(emptyList<String>(), Settings.decodeFlutterStringList(""))
    }
}
