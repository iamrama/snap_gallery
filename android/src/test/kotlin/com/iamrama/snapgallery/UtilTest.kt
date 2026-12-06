package com.iamrama.snapgallery

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull
import kotlin.test.assertTrue

internal class UtilTest {
    @Test
    fun cursorRoundTrips() {
        val encoded = Cursors.encode(1700000000L, 42L)
        assertEquals(1700000000L to 42L, Cursors.decode(encoded))
    }

    @Test
    fun malformedCursorIsRejected() {
        assertNull(Cursors.decode("garbage"))
        assertNull(Cursors.decode("1:2:3"))
        assertNull(Cursors.decode("a:b"))
    }

    @Test
    fun fileNamesAreSanitised() {
        assertEquals("a_b_c.jpg", Names.sanitize("a/b\\c.jpg"))
        assertEquals("media", Names.sanitize(""))
        assertEquals("media", Names.sanitize(null))
        assertEquals("hidden.jpg", Names.sanitize("..hidden.jpg"))
        assertTrue(Names.sanitize("x".repeat(500)).length <= 120)
    }

    @Test
    fun wellKnownAlbumsSortFirst() {
        assertTrue(Names.albumRank("Camera") < Names.albumRank("Screenshots"))
        assertTrue(Names.albumRank("Screenshots") < Names.albumRank("WhatsApp"))
    }

    @Test
    fun cancelTokenThrowsCancelledError() {
        val token = CancelToken()
        token.throwIfCancelled()
        token.cancel()
        val e = assertFailsWith<FlutterError> { token.throwIfCancelled() }
        assertEquals("cancelled", e.code)
    }
}
