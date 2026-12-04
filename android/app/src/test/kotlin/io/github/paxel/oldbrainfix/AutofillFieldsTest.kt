package io.github.paxel.oldbrainfix

import io.github.paxel.oldbrainfix.AutofillFields.Field
import io.github.paxel.oldbrainfix.AutofillFields.Role
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Which field of another app's form or a web page a Login fills
 * (obf-1197): hints first, then the page's input, then the input type,
 * then the words of its id, name and hint.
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
}
