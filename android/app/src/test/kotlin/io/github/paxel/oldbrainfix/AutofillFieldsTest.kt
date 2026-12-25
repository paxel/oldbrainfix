package io.github.paxel.oldbrainfix

import android.view.View
import io.github.paxel.oldbrainfix.AutofillFields.Card
import io.github.paxel.oldbrainfix.AutofillFields.Field
import io.github.paxel.oldbrainfix.AutofillFields.Role
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Which field of another app's form or a web page a Login fills
 * (obf-1197): hints first, then the page's input, then the input type,
 * then the words of its id, name and hint; a payment card's fields by
 * hints and autocomplete alone (obf-1379).
 */
class AutofillFieldsTest {
    private fun role(field: Field) = AutofillFields.roleOf(field)

    @Test
    fun `the app's autofill hints name the field`() {
        assertEquals(Role.USERNAME, role(Field(hints = listOf("username"))))
        assertEquals(Role.USERNAME, role(Field(hints = listOf("emailAddress"))))
        assertEquals(Role.PASSWORD, role(Field(hints = listOf("password"))))
        assertEquals(Role.CODE, role(Field(hints = listOf("smsOTPCode"))))
        assertEquals(Role.CODE, role(Field(hints = listOf("oneTimeCode"))))
        assertEquals(Role.CODE, role(Field(hints = listOf("2faAppOTPCode"))))
    }

    @Test
    fun `a hint wins over the words of the id`() {
        assertEquals(Role.CODE, role(Field(hints = listOf("smsOTPCode"), idEntry = "password_box")))
    }

    @Test
    fun `a web page's input says it by its type and autocomplete`() {
        assertEquals(Role.PASSWORD, role(Field(html = mapOf("type" to "password"))))
        assertEquals(Role.USERNAME, role(Field(html = mapOf("type" to "email"))))
        assertEquals(Role.USERNAME, role(Field(html = mapOf("type" to "text", "autocomplete" to "username"))))
        assertEquals(Role.CODE, role(Field(html = mapOf("type" to "text", "autocomplete" to "one-time-code"))))
        assertEquals(Role.PASSWORD, role(Field(html = mapOf("autocomplete" to "section-a current-password"))))
        assertEquals(Role.USERNAME, role(Field(html = mapOf("type" to "text", "name" to "login"))))
    }

    @Test
    fun `a hidden input or a button is never filled`() {
        assertNull(role(Field(html = mapOf("type" to "hidden", "name" to "csrf_token"))))
        assertNull(role(Field(html = mapOf("type" to "submit", "name" to "login"))))
    }

    @Test
    fun `a password input type is a password`() {
        assertEquals(Role.PASSWORD, role(Field(inputType = 0x81)))
        assertEquals(Role.PASSWORD, role(Field(inputType = 0x91)))
        assertEquals(Role.PASSWORD, role(Field(inputType = 0xe1)))
        assertEquals(Role.PASSWORD, role(Field(inputType = 0x12)))
        assertEquals(Role.USERNAME, role(Field(inputType = 0x21)))
        assertNull(role(Field(inputType = 0x01)))
        assertNull(role(Field(inputType = 0x02)))
    }

    @Test
    fun `the words of its id or hint name the field`() {
        assertEquals(Role.USERNAME, role(Field(idEntry = "et_user")))
        assertEquals(Role.USERNAME, role(Field(hint = "E-Mail")))
        assertEquals(Role.PASSWORD, role(Field(idEntry = "input_pass")))
        assertEquals(Role.CODE, role(Field(idEntry = "totp_input")))
        assertEquals(Role.CODE, role(Field(hint = "2FA code")))
        // A passcode is a password, not a one-time code.
        assertEquals(Role.PASSWORD, role(Field(hint = "Passcode")))
    }

    @Test
    fun `other codes are no one-time code`() {
        assertNull(role(Field(idEntry = "zip_code")))
        assertNull(role(Field(hint = "Postcode")))
        assertNull(role(Field(idEntry = "promo_code")))
    }

    @Test
    fun `a field that says nothing is left alone`() {
        assertNull(role(Field()))
        assertNull(role(Field(idEntry = "search", hint = "Search")))
    }

    private fun card(field: Field) = AutofillFields.cardOf(field)

    @Test
    fun `a payment form's hints name the card's fields`() {
        assertEquals(Card.NUMBER, card(Field(hints = listOf(View.AUTOFILL_HINT_CREDIT_CARD_NUMBER))))
        assertEquals(Card.EXPIRY, card(Field(hints = listOf(View.AUTOFILL_HINT_CREDIT_CARD_EXPIRATION_DATE))))
        assertEquals(Card.EXPIRY_MONTH, card(Field(hints = listOf(View.AUTOFILL_HINT_CREDIT_CARD_EXPIRATION_MONTH))))
        assertEquals(Card.EXPIRY_YEAR, card(Field(hints = listOf(View.AUTOFILL_HINT_CREDIT_CARD_EXPIRATION_YEAR))))
        assertEquals(Card.CODE, card(Field(hints = listOf(View.AUTOFILL_HINT_CREDIT_CARD_SECURITY_CODE))))
        assertEquals(Card.NAME_MAYBE, card(Field(hints = listOf(View.AUTOFILL_HINT_NAME))))
    }

    @Test
    fun `a web page's autocomplete names the card's fields`() {
        assertEquals(Card.NUMBER, card(Field(html = mapOf("autocomplete" to "cc-number"))))
        assertEquals(Card.EXPIRY, card(Field(html = mapOf("autocomplete" to "cc-exp"))))
        assertEquals(Card.EXPIRY_MONTH, card(Field(html = mapOf("autocomplete" to "billing cc-exp-month"))))
        assertEquals(Card.EXPIRY_YEAR, card(Field(html = mapOf("autocomplete" to "cc-exp-year"))))
        assertEquals(Card.NAME, card(Field(html = mapOf("autocomplete" to "cc-name"))))
        assertEquals(Card.CODE, card(Field(html = mapOf("type" to "password", "autocomplete" to "cc-csc"))))
    }

    @Test
    fun `a security code is the card's, though it looks like a password`() {
        val code = Field(inputType = 0x12, idEntry = "security_code", html = mapOf("autocomplete" to "cc-csc"))
        assertEquals(Card.CODE, card(code))
        // As a Login reads it, which the walk no longer asks for a card's field.
        assertEquals(Role.PASSWORD, role(code))
    }

    @Test
    fun `a field of no card is left to the Login`() {
        assertNull(card(Field(hints = listOf("password"))))
        assertNull(card(Field(idEntry = "card_number")))
        assertNull(card(Field(html = mapOf("type" to "hidden", "autocomplete" to "cc-number"))))
        assertNull(card(Field()))
    }

    private val months = listOf("Month", "01", "02", "03", "04", "05", "06", "07", "08", "09", "10", "11", "12")

    @Test
    fun `a list of months takes the card's month by number or by name`() {
        assertEquals(8, AutofillFields.expiryOption(Card.EXPIRY_MONTH, 8, 2027, months))
        assertEquals(7, AutofillFields.expiryOption(Card.EXPIRY_MONTH, 8, 2027, (1..12).map { "$it" }))
        assertEquals(2, AutofillFields.expiryOption(Card.EXPIRY_MONTH, 3, 2027, listOf("01 - January", "02 - February", "03 - March")))
        val named = listOf("Monat", "Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August")
        assertEquals(3, AutofillFields.expiryOption(Card.EXPIRY_MONTH, 3, 2027, named))
        assertEquals(8, AutofillFields.expiryOption(Card.EXPIRY_MONTH, 8, 2027, named))
        assertNull(AutofillFields.expiryOption(Card.EXPIRY_MONTH, 12, 2027, named))
    }

    @Test
    fun `a list of years takes the card's year in four digits or in two`() {
        assertEquals(2, AutofillFields.expiryOption(Card.EXPIRY_YEAR, 8, 2027, listOf("Year", "2026", "2027", "2028")))
        assertEquals(1, AutofillFields.expiryOption(Card.EXPIRY_YEAR, 8, 2027, listOf("26", "27", "28")))
        assertNull(AutofillFields.expiryOption(Card.EXPIRY_YEAR, 8, 2031, listOf("2026", "2027")))
    }

    @Test
    fun `a list of whole expiries takes the one of the card's month and year`() {
        val options = listOf("MM/YY", "07/27", "08/27", "08/28")
        assertEquals(2, AutofillFields.expiryOption(Card.EXPIRY, 8, 2027, options))
        assertEquals(1, AutofillFields.expiryOption(Card.EXPIRY, 8, 2027, listOf("07 / 2027", "08 / 2027")))
        assertNull(AutofillFields.expiryOption(Card.EXPIRY, 9, 2027, options))
        assertNull(AutofillFields.expiryOption(Card.NUMBER, 8, 2027, options))
    }

    @Test
    fun `an expiry goes into its field as the field takes it`() {
        val text = AutofillFields.Filled.Text("08/27")
        assertEquals(text, AutofillFields.expiryFill(Card.EXPIRY, AutofillFields.Shape.TEXT, 8, 2027, "08/27", emptyList()))
        // A web page's month input takes the year first.
        assertEquals(
            AutofillFields.Filled.Text("2027-08"),
            AutofillFields.expiryFill(Card.EXPIRY, AutofillFields.Shape.MONTH, 8, 2027, "08/27", emptyList()),
        )
        assertEquals(
            AutofillFields.Filled.Pick(8),
            AutofillFields.expiryFill(Card.EXPIRY_MONTH, AutofillFields.Shape.LIST, 8, 2027, "08", months),
        )
        // A list without the card's year, or a card without an expiry, leaves the field alone.
        assertNull(AutofillFields.expiryFill(Card.EXPIRY_YEAR, AutofillFields.Shape.LIST, 8, 2027, "2027", listOf("2030")))
        assertNull(AutofillFields.expiryFill(Card.EXPIRY, AutofillFields.Shape.DATE, null, null, null, emptyList()))
        assertNull(AutofillFields.expiryFill(Card.EXPIRY, AutofillFields.Shape.TEXT, null, null, null, emptyList()))
    }

    @Test
    fun `a date field takes a day of the expiry's month in every time zone`() {
        val filled = AutofillFields.expiryFill(Card.EXPIRY, AutofillFields.Shape.DATE, 8, 2027, "08/27", emptyList())
        val millis = (filled as AutofillFields.Filled.Date).millis
        for (zone in listOf("UTC", "Pacific/Kiritimati", "Pacific/Pago_Pago", "Europe/Berlin")) {
            val day = java.util.Calendar.getInstance(java.util.TimeZone.getTimeZone(zone)).apply { timeInMillis = millis }
            assertEquals(zone, 2027, day.get(java.util.Calendar.YEAR))
            assertEquals(zone, java.util.Calendar.AUGUST, day.get(java.util.Calendar.MONTH))
        }
    }

    @Test
    fun `the fill names what the form asks for`() {
        assertEquals(AutofillFields.Offer.LOGIN, AutofillFields.offerOf(login = true, card = false))
        assertEquals(AutofillFields.Offer.CARD, AutofillFields.offerOf(login = false, card = true))
        assertEquals(AutofillFields.Offer.BOTH, AutofillFields.offerOf(login = true, card = true))
        assertEquals(AutofillFields.Offer.LOGIN, AutofillFields.offerOf(login = false, card = false))
    }
}
