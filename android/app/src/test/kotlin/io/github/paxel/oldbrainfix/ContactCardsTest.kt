package io.github.paxel.oldbrainfix

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A contact's vCard with its numbers as the contacts hold them
 * (obf-1320): Android's export groups a German number the American way.
 */
class ContactCardsTest {
    private val exported = listOf(
        "BEGIN:VCARD",
        "VERSION:2.1",
        "N:Muster;Erika;;;",
        "FN:Erika Muster",
        "TEL;CELL:017 532 3235235",
        "item1.TEL:030 123 45",
        "ADR;HOME;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:;;Holbeinstra=C3=9Fe 23;=",
        "Leipzig;;04229;",
        "END:VCARD",
    ).joinToString("\r\n") + "\r\n"

    @Test
    fun theNumbersAreTheStoredOnesWithTheirTypes() {
        val card = ContactCards.withPhones(
            exported,
            listOf(
                StoredPhone("0175 3232 35235", 2, null),
                StoredPhone("030 12345", 0, "Datsche"),
                StoredPhone("+49 341 1", 7, null),
            ),
        )
        assertFalse(card.contains("017 532 3235235"))
        assertFalse(card.contains("030 123 45"))
        assertTrue(card.contains("TEL;TYPE=CELL:0175 3232 35235\r\n"))
        assertTrue(card.contains("obf1.TEL:030 12345\r\nobf1.X-ABLabel:Datsche\r\n"))
        assertTrue(card.contains("TEL:+49 341 1\r\n"))
        assertTrue(card.endsWith("TEL:+49 341 1\r\nEND:VCARD\r\n"))
    }

    @Test
    fun everythingElseStaysAsExported() {
        val card = ContactCards.withPhones(exported, listOf(StoredPhone("0175", 2, null)))
        assertTrue(card.startsWith("BEGIN:VCARD\r\nVERSION:2.1\r\nN:Muster;Erika;;;\r\nFN:Erika Muster\r\n"))
        // A Quoted-Printable value broken over two lines stays whole.
        assertTrue(card.contains(";;Holbeinstra=C3=9Fe 23;=\r\nLeipzig;;04229;\r\n"))
    }

    @Test
    fun aNumberHeldTwiceIsWrittenOnce() {
        val card = ContactCards.withPhones(
            exported,
            listOf(StoredPhone("0175 1", 2, null), StoredPhone(" 0175 1 ", 1, null)),
        )
        assertEquals(1, Regex("0175 1").findAll(card).count())
    }

    @Test
    fun aCardWithoutItsEndStaysAsItIs() {
        val cut = "BEGIN:VCARD\r\nTEL:1 2 3\r\n"
        assertEquals(cut, ContactCards.withPhones(cut, listOf(StoredPhone("123", 2, null))))
    }
}
