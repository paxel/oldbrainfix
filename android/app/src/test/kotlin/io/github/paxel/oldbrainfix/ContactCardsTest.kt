package io.github.paxel.oldbrainfix

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A contact's vCard with its numbers (obf-1320) and postal addresses
 * (obf-1321) as the contacts hold them: Android's export groups a German
 * number the American way.
 */
class ContactCardsTest {
    private val noAddress = listOf(
        StoredAddress(street = "Holbeinstraße 23", city = "Leipzig", postcode = "04229", country = "Deutschland", type = 1),
    )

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
        val card = ContactCards.asStored(
            exported,
            listOf(
                StoredPhone("0175 3232 35235", 2, null),
                StoredPhone("030 12345", 0, "Datsche"),
                StoredPhone("+49 341 1", 7, null),
            ),
            emptyList(),
        )
        assertFalse(card.contains("017 532 3235235"))
        assertFalse(card.contains("030 123 45"))
        assertTrue(card.contains("TEL;TYPE=CELL:0175 3232 35235\r\n"))
        assertTrue(card.contains("obf1.TEL:030 12345\r\nobf1.X-ABLabel:Datsche\r\n"))
        assertTrue(card.contains("TEL:+49 341 1\r\n"))
        assertTrue(card.endsWith("TEL:+49 341 1\r\nEND:VCARD\r\n"))
    }

    @Test
    fun everythingElseStaysAsExportedTheAddressAsStored() {
        val card = ContactCards.asStored(exported, listOf(StoredPhone("0175", 2, null)), noAddress)
        assertTrue(card.startsWith("BEGIN:VCARD\r\nVERSION:2.1\r\nN:Muster;Erika;;;\r\nFN:Erika Muster\r\n"))
        assertTrue(card.contains("ADR;TYPE=HOME:;;Holbeinstraße 23;Leipzig;;04229;Deutschland\r\n"))
    }

    @Test
    fun aNumberHeldTwiceIsWrittenOnce() {
        val card = ContactCards.asStored(
            exported,
            listOf(StoredPhone("0175 1", 2, null), StoredPhone(" 0175 1 ", 1, null)),
            emptyList(),
        )
        assertEquals(1, Regex("0175 1").findAll(card).count())
    }

    @Test
    fun aCardWithoutItsEndStaysAsItIs() {
        val cut = "BEGIN:VCARD\r\nTEL:1 2 3\r\n"
        assertEquals(cut, ContactCards.asStored(cut, listOf(StoredPhone("123", 2, null)), noAddress))
    }

    @Test
    fun theAddressesAreTheStoredOnesFieldByField() {
        // obf-1321: the Quoted-Printable ADR broken over two lines goes whole.
        val card = ContactCards.asStored(
            exported,
            emptyList(),
            listOf(
                StoredAddress(street = "Holbeinstr. 23", city = "Leipzig", postcode = "04229", type = 1),
                StoredAddress(formatted = "Am Hang 1\n01099 Dresden", type = 0, label = "Datsche"),
                StoredAddress(type = 2),
            ),
        )
        assertFalse(card.contains("Holbeinstra=C3=9Fe"))
        assertFalse(card.contains("\r\nLeipzig;;04229;\r\n"))
        assertTrue(card.contains("ADR;TYPE=HOME:;;Holbeinstr. 23;Leipzig;;04229;\r\n"))
        assertTrue(card.contains("obf1.ADR:;;Am Hang 1\\n01099 Dresden;;;;\r\nobf1.X-ABLabel:Datsche\r\n"))
        assertEquals(2, Regex("ADR").findAll(card).count())
    }
}
