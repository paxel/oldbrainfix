package io.github.paxel.oldbrainfix

/**
 * A phone number of a contact as the phone's contacts hold it: the
 * number as typed, Android's type and, for type 0, its own label.
 */
data class StoredPhone(val number: String, val type: Int, val label: String?)

/**
 * A postal address of a contact as the phone's contacts hold it, field
 * by field (obf-1321), Android's type and, for type 0, its own label;
 * [formatted] for the address the contacts hold only as one text.
 */
data class StoredAddress(
    val poBox: String? = null,
    val neighborhood: String? = null,
    val street: String? = null,
    val city: String? = null,
    val region: String? = null,
    val postcode: String? = null,
    val country: String? = null,
    val formatted: String? = null,
    val type: Int = 0,
    val label: String? = null,
)

/**
 * The vCard of one contact as Android writes it, with what Android
 * changes on the way put back as the contacts hold it: the export groups
 * every number the American way (obf-1320), so its `TEL` lines are
 * replaced by the numbers as stored, and its `ADR` lines by the postal
 * addresses field by field (obf-1321).
 */
object ContactCards {
    /**
     * [vcard] with its `TEL` lines replaced by [phones] and its `ADR`
     * lines by [addresses], written before its `END:VCARD`; [vcard]
     * itself when it has no `END:VCARD`.
     */
    fun asStored(vcard: String, phones: List<StoredPhone>, addresses: List<StoredAddress>): String {
        val lines = logicalLines(vcard)
        val end = lines.indexOfLast { it.joinToString("").trim().equals("END:VCARD", ignoreCase = true) }
        if (end < 0) return vcard
        val out = StringBuilder()
        var group = 0
        lines.forEachIndexed { i, pieces ->
            if (i == end) {
                for (phone in phones.distinctBy { it.number.trim() }) {
                    val number = phone.number.trim()
                    if (number.isEmpty()) continue
                    val label = phone.label?.trim().orEmpty()
                    val types = phoneTypes[phone.type]
                    when {
                        phone.type == 0 && label.isNotEmpty() -> {
                            group++
                            out.append("obf$group.TEL:").append(escape(number)).append("\r\n")
                            out.append("obf$group.X-ABLabel:").append(escape(label)).append("\r\n")
                        }
                        types != null -> out.append("TEL;TYPE=$types:").append(escape(number)).append("\r\n")
                        else -> out.append("TEL:").append(escape(number)).append("\r\n")
                    }
                }
                for (address in addresses.distinct()) {
                    val parts = address.parts() ?: continue
                    val value = parts.joinToString(";") { escape(it) }
                    val label = address.label?.trim().orEmpty()
                    val types = placeTypes[address.type]
                    when {
                        address.type == 0 && label.isNotEmpty() -> {
                            group++
                            out.append("obf$group.ADR:").append(value).append("\r\n")
                            out.append("obf$group.X-ABLabel:").append(escape(label)).append("\r\n")
                        }
                        types != null -> out.append("ADR;TYPE=$types:").append(value).append("\r\n")
                        else -> out.append("ADR:").append(value).append("\r\n")
                    }
                }
            }
            if (name(pieces.first()) !in replaced) {
                for (piece in pieces) out.append(piece).append("\r\n")
            }
        }
        return out.toString()
    }

    /** The properties written anew from the contacts' own rows. */
    private val replaced = setOf("TEL", "ADR")

    /**
     * The address's seven `ADR` parts, post office box, extended address,
     * street, city, region, postal code and country; its text alone as the
     * street when it has no field; null when it holds nothing.
     */
    private fun StoredAddress.parts(): List<String>? {
        fun t(s: String?) = s?.trim().orEmpty()
        val fields = listOf(t(poBox), t(neighborhood), t(street), t(city), t(region), t(postcode), t(country))
        if (fields.any { it.isNotEmpty() }) return fields
        val whole = t(formatted)
        return if (whole.isEmpty()) null else listOf("", "", whole, "", "", "", "")
    }

    /** Android's postal types as vCard types; the rest is written without one. */
    private val placeTypes = mapOf(1 to "HOME", 2 to "WORK")

    /** Android's phone types as vCard types; the rest is written without one. */
    private val phoneTypes = mapOf(
        1 to "HOME",
        2 to "CELL",
        3 to "WORK",
        4 to "WORK,FAX",
        5 to "HOME,FAX",
        6 to "PAGER",
    )

    /** [text] escaped as a vCard 3.0 value. */
    private fun escape(text: String): String =
        text.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,").replace("\n", "\\n")

    /**
     * The property name of a line, upper case, its group left out; empty
     * for a line without a `:`.
     */
    private fun name(line: String): String {
        val head = line.substringBefore(':', "")
        return head.substringBefore(';').substringAfterLast('.').uppercase()
    }

    /**
     * The lines of [text] as logical lines, each its physical lines: a
     * line starting with a space or a tab goes with the one before, as
     * does the line after one of a Quoted-Printable value ending in `=`.
     * Empty lines are left out.
     */
    private fun logicalLines(text: String): List<List<String>> {
        val out = mutableListOf<MutableList<String>>()
        var softBreak = false
        for (line in text.split(Regex("\r\n|\r|\n"))) {
            if (line.isEmpty()) {
                softBreak = false
                continue
            }
            val goesOn = out.isNotEmpty() && (softBreak || line[0] == ' ' || line[0] == '\t')
            if (goesOn) out.last().add(line) else out.add(mutableListOf(line))
            val head = out.last().first().substringBefore(':')
            softBreak = head.uppercase().contains("QUOTED-PRINTABLE") && line.endsWith("=")
        }
        return out
    }
}
