package io.github.paxel.oldbrainfix

/**
 * Which field of another app's form or a web page a Login fills
 * (obf-1197): the username, the password or the one-time code; and
 * which a payment card fills ([cardOf], obf-1379). Read from
 * plain values of the form's view, so it is decided without a Device:
 * the app's autofill hints first, then the web page's input type and
 * autocomplete, then a password input type, then the words in the
 * field's id, name and hint. A field none of them names is left alone.
 */
object AutofillFields {
    enum class Role { USERNAME, PASSWORD, CODE }

    /**
     * What a form's field says of itself: its [hints] (View's
     * AUTOFILL_HINT_* and androidx's one-time code hints), its
     * [inputType] (android.text.InputType), the [html] attributes of a
     * web page's input, its [idEntry] and its [hint] text.
     */
    class Field(
        val hints: List<String> = emptyList(),
        val inputType: Int = 0,
        val html: Map<String, String> = emptyMap(),
        val idEntry: String? = null,
        val hint: String? = null,
    )

    // android.text.InputType, kept here so this needs no Android class.
    private const val CLASS_MASK = 0x0000000f
    private const val VARIATION_MASK = 0x00000ff0
    private const val CLASS_TEXT = 0x00000001
    private const val CLASS_NUMBER = 0x00000002
    private const val TEXT_PASSWORD = 0x00000080
    private const val TEXT_VISIBLE_PASSWORD = 0x00000090
    private const val TEXT_WEB_PASSWORD = 0x000000e0
    private const val TEXT_EMAIL = 0x00000020
    private const val TEXT_WEB_EMAIL = 0x000000d0
    private const val NUMBER_PASSWORD = 0x00000010

    /** Autofill hints, lower case: View's and androidx's. */
    private val codeHints = setOf("smsotpcode", "onetimecode", "2faappotpcode")
    private val passwordHints = setOf("password", "newpassword")
    private val usernameHints = setOf("username", "emailaddress", "newusername")

    /** Words in an id, a name or a hint; "pass" is looked for before "code", so "passcode" is a password. */
    private val passwordWords = listOf("pass", "pwd", "kennwort")
    private val codeWords = listOf("otp", "2fa", "mfa", "code", "token")
    private val usernameWords = listOf("user", "mail", "login", "benutzer", "account")

    /** Codes of other kinds, which a one-time code must not go into. */
    private val notCodeWords = listOf("zip", "post", "country", "promo", "coupon", "voucher", "gift", "area", "qr")

    /** Web inputs that are no text field: nothing is typed into them. */
    private val notTextTypes = setOf("hidden", "submit", "button", "reset", "checkbox", "radio", "file", "image")

    /**
     * Which field of a payment form a card fills (obf-1379): its number,
     * its expiry as one date or as month and year, the name on it or its
     * security code. [NAME_MAYBE] is a field asking for a person's name,
     * which is the card's only on a form that has a card number too.
     */
    enum class Card { NUMBER, EXPIRY, EXPIRY_MONTH, EXPIRY_YEAR, NAME, NAME_MAYBE, CODE }

    /** View's AUTOFILL_HINT_CREDIT_CARD_* and the name hints, lower case. */
    private val cardHints = mapOf(
        "creditcardnumber" to Card.NUMBER,
        "creditcardexpirationdate" to Card.EXPIRY,
        "creditcardexpirationmonth" to Card.EXPIRY_MONTH,
        "creditcardexpirationyear" to Card.EXPIRY_YEAR,
        "creditcardsecuritycode" to Card.CODE,
        "name" to Card.NAME_MAYBE,
        "personname" to Card.NAME_MAYBE,
    )

    /** A web page's autocomplete values of a payment form. */
    private val cardAutocomplete = mapOf(
        "cc-number" to Card.NUMBER,
        "cc-exp" to Card.EXPIRY,
        "cc-exp-month" to Card.EXPIRY_MONTH,
        "cc-exp-year" to Card.EXPIRY_YEAR,
        "cc-csc" to Card.CODE,
        "cc-name" to Card.NAME,
    )

    /**
     * The [Card] field [field] is, by its autofill hints and then a web
     * page's autocomplete alone; null for a field no card fills. Asked
     * before [roleOf], so a security code is never taken for a password
     * or a one-time code.
     */
    fun cardOf(field: Field): Card? {
        val html = field.html.entries.associate { it.key.trim().lowercase() to it.value }
        if (html["type"]?.trim()?.lowercase() in notTextTypes) return null
        val hints = field.hints.mapNotNull { cardHints[it.trim().lowercase()] }
        hints.firstOrNull { it != Card.NAME_MAYBE }?.let { return it }
        val autocomplete = html["autocomplete"]?.lowercase()?.split(' ').orEmpty()
        autocomplete.firstNotNullOfOrNull { cardAutocomplete[it.trim()] }?.let { return it }
        return hints.firstOrNull()
    }

    /** The parts of a card's expiry, which a form may ask for as a list or a date (obf-1379). */
    val expiryParts = setOf(Card.EXPIRY, Card.EXPIRY_MONTH, Card.EXPIRY_YEAR)

    /**
     * How a field of a card's expiry takes its value (obf-1379): as typed
     * text, as a web page's month input (`2027-08`), as one of a list's
     * options or as a date.
     */
    enum class Shape { TEXT, MONTH, LIST, DATE }

    /** What goes into a field: a text, the option of a list by its place, or a date in milliseconds. */
    sealed interface Filled {
        data class Text(val text: String) : Filled
        data class Pick(val index: Int) : Filled
        data class Date(val millis: Long) : Filled
    }

    /**
     * What a card that expires in [month] of [year] puts into the field
     * of its expiry's [part] that takes its value as [shape], [text]
     * being what it types into a plain text field and [options] a list's
     * options in their order. Null where the card has nothing for it or
     * the list has no option for it, so the field is left alone.
     */
    fun expiryFill(part: Card, shape: Shape, month: Int?, year: Int?, text: String?, options: List<String>): Filled? {
        val typed = text?.takeIf(String::isNotEmpty)?.let(Filled::Text)
        if (shape == Shape.TEXT) return typed
        if (month == null || year == null || month !in 1..12) return null
        return when (shape) {
            Shape.MONTH -> if (part == Card.EXPIRY) Filled.Text("%04d-%02d".format(year, month)) else typed
            Shape.LIST -> expiryOption(part, month, year, options)?.let(Filled::Pick)
            Shape.DATE -> Filled.Date(expiryMillis(month, year))
            Shape.TEXT -> typed
        }
    }

    /** The first three letters of each month's name, English and German, lower case. */
    private val monthNames = listOf(
        listOf("jan"), listOf("feb"), listOf("mar", "mär", "mrz"), listOf("apr"), listOf("may", "mai"),
        listOf("jun"), listOf("jul"), listOf("aug"), listOf("sep"), listOf("oct", "okt"), listOf("nov"),
        listOf("dec", "dez"),
    )

    private val digits = Regex("\\d+")

    private fun numbers(option: String): List<Int> = digits.findAll(option).mapNotNull { it.value.toIntOrNull() }.toList()

    /** Whether [written] is [year], in four digits or in two. */
    private fun isYear(written: Int, year: Int) = written == year || written == year % 100

    /**
     * The place of the option among [options] that says [month], [year]
     * or both, as [part] asks: a month by its number (`8`, `08`,
     * `08 - August`), else by its name in English or German; a year in
     * four digits, else in two; a whole expiry by both numbers, the month
     * first (`08/27`, `08 / 2027`). Null when no option says it.
     */
    fun expiryOption(part: Card, month: Int, year: Int, options: List<String>): Int? {
        fun first(test: (String) -> Boolean) = options.indexOfFirst(test).takeIf { it >= 0 }
        return when (part) {
            Card.EXPIRY_MONTH -> first { numbers(it).firstOrNull() == month }
                ?: first { option ->
                    val words = option.trim().lowercase()
                    numbers(option).isEmpty() && monthNames.getOrNull(month - 1).orEmpty().any(words::startsWith)
                }
            Card.EXPIRY_YEAR -> first { numbers(it).singleOrNull() == year }
                ?: first { numbers(it).singleOrNull() == year % 100 }
            Card.EXPIRY -> first { option ->
                val found = numbers(option)
                found.size == 2 && found[0] == month && isYear(found[1], year)
            }
            else -> null
        }
    }

    /** Noon, in UTC, of the first day of [month] in [year]: a day of that month in every time zone. */
    fun expiryMillis(month: Int, year: Int): Long =
        java.util.Calendar.getInstance(java.util.TimeZone.getTimeZone("UTC")).apply {
            clear()
            set(year, month - 1, 1, 12, 0, 0)
        }.timeInMillis

    /** What a form asks for: a Login alone, a card alone or both (obf-1379). */
    enum class Offer { LOGIN, CARD, BOTH }

    /** What the fill offers a form that has fields of a Login ([login]) and of a card ([card]). */
    fun offerOf(login: Boolean, card: Boolean): Offer = when {
        card && login -> Offer.BOTH
        card -> Offer.CARD
        else -> Offer.LOGIN
    }

    /** The [Role] of [field]; null for a field no Login fills. */
    fun roleOf(field: Field): Role? {
        val html = field.html.entries.associate { it.key.trim().lowercase() to it.value }
        if (html["type"]?.trim()?.lowercase() in notTextTypes) return null
        return byHints(field.hints) ?: byHtml(html) ?: byInputType(field.inputType) ?: byWords(field, html)
    }

    private fun byHints(hints: List<String>): Role? {
        val lower = hints.map { it.trim().lowercase() }
        return when {
            lower.any { it in codeHints } -> Role.CODE
            lower.any { it in passwordHints } -> Role.PASSWORD
            lower.any { it in usernameHints } -> Role.USERNAME
            else -> null
        }
    }

    private fun byHtml(html: Map<String, String>): Role? {
        val autocomplete = html["autocomplete"]?.lowercase()?.split(' ').orEmpty()
        val type = html["type"]?.trim()?.lowercase()
        return when {
            "one-time-code" in autocomplete -> Role.CODE
            "current-password" in autocomplete || "new-password" in autocomplete -> Role.PASSWORD
            type == "password" -> Role.PASSWORD
            "username" in autocomplete || "email" in autocomplete -> Role.USERNAME
            type == "email" -> Role.USERNAME
            else -> null
        }
    }

    private fun byInputType(inputType: Int): Role? {
        val variation = inputType and VARIATION_MASK
        return when (inputType and CLASS_MASK) {
            CLASS_TEXT -> when (variation) {
                TEXT_PASSWORD, TEXT_VISIBLE_PASSWORD, TEXT_WEB_PASSWORD -> Role.PASSWORD
                TEXT_EMAIL, TEXT_WEB_EMAIL -> Role.USERNAME
                else -> null
            }
            CLASS_NUMBER -> if (variation == NUMBER_PASSWORD) Role.PASSWORD else null
            else -> null
        }
    }

    private fun byWords(field: Field, html: Map<String, String>): Role? {
        val words = listOfNotNull(field.idEntry, field.hint, html["name"], html["id"])
            .joinToString(" ")
            .lowercase()
        if (words.isBlank()) return null
        return when {
            passwordWords.any { it in words } -> Role.PASSWORD
            codeWords.any { it in words } && notCodeWords.none { it in words } -> Role.CODE
            usernameWords.any { it in words } -> Role.USERNAME
            else -> null
        }
    }
}
