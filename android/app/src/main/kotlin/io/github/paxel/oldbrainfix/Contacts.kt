package io.github.paxel.oldbrainfix

import android.Manifest
import android.content.ContentProviderOperation
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.ContactsContract
import android.provider.ContactsContract.CommonDataKinds.Email
import android.provider.ContactsContract.CommonDataKinds.Event
import android.provider.ContactsContract.CommonDataKinds.Note
import android.provider.ContactsContract.CommonDataKinds.Organization
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.ContactsContract.CommonDataKinds.StructuredName
import android.provider.ContactsContract.CommonDataKinds.StructuredPostal
import android.provider.ContactsContract.CommonDataKinds.Website
import java.io.ByteArrayOutputStream

/**
 * The phone's contacts for People in and out (obf-1242, ADR 0077):
 * listed and read once as vCards, which the app's core reads, or
 * Persons added as new contacts on the phone alone, in no account.
 * Nothing stays linked. Each permission is asked when it is used.
 */
object Contacts {
    const val READ = Manifest.permission.READ_CONTACTS
    const val WRITE = Manifest.permission.WRITE_CONTACTS

    fun granted(context: Context, permission: String): Boolean =
        context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    /** Every contact as `{"id": lookup key, "name": shown name}`, by name. */
    fun list(context: Context): List<Map<String, String>> {
        val out = mutableListOf<Map<String, String>>()
        context.contentResolver.query(
            ContactsContract.Contacts.CONTENT_URI,
            arrayOf(ContactsContract.Contacts.LOOKUP_KEY, ContactsContract.Contacts.DISPLAY_NAME_PRIMARY),
            null,
            null,
            ContactsContract.Contacts.DISPLAY_NAME_PRIMARY + " COLLATE LOCALIZED ASC",
        )?.use { rows ->
            while (rows.moveToNext()) {
                val key = rows.getString(0) ?: continue
                out.add(mapOf("id" to key, "name" to (rows.getString(1) ?: "")))
            }
        }
        return out
    }

    /**
     * The vCards of the contacts [ids], one after the other, as the phone
     * writes them, each with its phone numbers as the contacts hold them
     * rather than as the export groups them (obf-1320), and its postal
     * addresses field by field (obf-1321).
     */
    fun read(context: Context, ids: List<String>): ByteArray {
        val out = ByteArrayOutputStream()
        for (id in ids) {
            val uri = Uri.withAppendedPath(ContactsContract.Contacts.CONTENT_VCARD_URI, Uri.encode(id))
            runCatching {
                val bytes = context.contentResolver.openAssetFileDescriptor(uri, "r")?.use { file ->
                    file.createInputStream().use { it.readBytes() }
                } ?: return@runCatching
                val card = ContactCards.asStored(
                    String(bytes, Charsets.UTF_8),
                    phones(context, id),
                    addresses(context, id),
                )
                out.write(card.toByteArray(Charsets.UTF_8))
                out.write("\r\n".toByteArray())
            }
        }
        return out.toByteArray()
    }

    /** The postal addresses of the contact [id] as its rows hold them, the primary first. */
    private fun addresses(context: Context, id: String): List<StoredAddress> {
        val out = mutableListOf<StoredAddress>()
        context.contentResolver.query(
            ContactsContract.Data.CONTENT_URI,
            arrayOf(
                StructuredPostal.POBOX,
                StructuredPostal.NEIGHBORHOOD,
                StructuredPostal.STREET,
                StructuredPostal.CITY,
                StructuredPostal.REGION,
                StructuredPostal.POSTCODE,
                StructuredPostal.COUNTRY,
                StructuredPostal.FORMATTED_ADDRESS,
                StructuredPostal.TYPE,
                StructuredPostal.LABEL,
            ),
            "${ContactsContract.Data.LOOKUP_KEY} = ? AND ${ContactsContract.Data.MIMETYPE} = ?",
            arrayOf(id, StructuredPostal.CONTENT_ITEM_TYPE),
            "${ContactsContract.Data.IS_SUPER_PRIMARY} DESC, ${ContactsContract.Data._ID} ASC",
        )?.use { rows ->
            while (rows.moveToNext()) {
                out.add(
                    StoredAddress(
                        poBox = rows.getString(0),
                        neighborhood = rows.getString(1),
                        street = rows.getString(2),
                        city = rows.getString(3),
                        region = rows.getString(4),
                        postcode = rows.getString(5),
                        country = rows.getString(6),
                        formatted = rows.getString(7),
                        type = rows.getInt(8),
                        label = rows.getString(9),
                    ),
                )
            }
        }
        return out
    }

    /** The phone numbers of the contact [id] as its rows hold them, the primary first. */
    private fun phones(context: Context, id: String): List<StoredPhone> {
        val out = mutableListOf<StoredPhone>()
        context.contentResolver.query(
            ContactsContract.Data.CONTENT_URI,
            arrayOf(Phone.NUMBER, Phone.TYPE, Phone.LABEL),
            "${ContactsContract.Data.LOOKUP_KEY} = ? AND ${ContactsContract.Data.MIMETYPE} = ?",
            arrayOf(id, Phone.CONTENT_ITEM_TYPE),
            "${ContactsContract.Data.IS_SUPER_PRIMARY} DESC, ${ContactsContract.Data._ID} ASC",
        )?.use { rows ->
            while (rows.moveToNext()) {
                val number = rows.getString(0) ?: continue
                out.add(StoredPhone(number, rows.getInt(1), rows.getString(2)))
            }
        }
        return out
    }

    /**
     * Adds each of [people] as a new contact on the phone alone, in no
     * account; how many were added. A person is the map the app's
     * `androidContact` makes: names, birthday, company, role, website,
     * notes, and phones, emails and addresses each with Android's type
     * and, for type 0, its own label.
     */
    fun write(context: Context, people: List<Map<*, *>>): Int {
        var written = 0
        for (person in people) {
            val ops = ArrayList<ContentProviderOperation>()
            ops.add(
                ContentProviderOperation.newInsert(ContactsContract.RawContacts.CONTENT_URI)
                    .withValue(ContactsContract.RawContacts.ACCOUNT_TYPE, null)
                    .withValue(ContactsContract.RawContacts.ACCOUNT_NAME, null)
                    .build(),
            )
            fun data(mime: String, values: List<Pair<String, Any?>>) {
                val op = ContentProviderOperation.newInsert(ContactsContract.Data.CONTENT_URI)
                    .withValueBackReference(ContactsContract.Data.RAW_CONTACT_ID, 0)
                    .withValue(ContactsContract.Data.MIMETYPE, mime)
                for ((key, value) in values) {
                    if (value != null) op.withValue(key, value)
                }
                ops.add(op.build())
            }
            fun text(key: String): String? = (person[key] as? String)?.takeIf { it.isNotEmpty() }
            fun items(key: String): List<Map<*, *>> = (person[key] as? List<*>).orEmpty().filterIsInstance<Map<*, *>>()
            fun type(item: Map<*, *>): Int = (item["type"] as? Number)?.toInt() ?: 0
            data(
                StructuredName.CONTENT_ITEM_TYPE,
                listOf(
                    StructuredName.DISPLAY_NAME to text("name"),
                    StructuredName.PREFIX to text("prefix"),
                    StructuredName.GIVEN_NAME to text("given"),
                    StructuredName.MIDDLE_NAME to text("middle"),
                    StructuredName.FAMILY_NAME to text("family"),
                    StructuredName.SUFFIX to text("suffix"),
                ),
            )
            for (p in items("phones")) {
                data(
                    Phone.CONTENT_ITEM_TYPE,
                    listOf(Phone.NUMBER to p["number"], Phone.TYPE to type(p), Phone.LABEL to p["label"]),
                )
            }
            for (e in items("emails")) {
                data(
                    Email.CONTENT_ITEM_TYPE,
                    listOf(Email.ADDRESS to e["address"], Email.TYPE to type(e), Email.LABEL to e["label"]),
                )
            }
            for (a in items("addresses")) {
                data(
                    StructuredPostal.CONTENT_ITEM_TYPE,
                    listOf(
                        StructuredPostal.STREET to a["street"],
                        StructuredPostal.CITY to a["locality"],
                        StructuredPostal.REGION to a["region"],
                        StructuredPostal.POSTCODE to a["postalCode"],
                        StructuredPostal.COUNTRY to a["country"],
                        StructuredPostal.TYPE to type(a),
                        StructuredPostal.LABEL to a["label"],
                    ),
                )
            }
            if (text("company") != null || text("role") != null) {
                data(
                    Organization.CONTENT_ITEM_TYPE,
                    listOf(
                        Organization.COMPANY to text("company"),
                        Organization.TITLE to text("role"),
                        Organization.TYPE to Organization.TYPE_WORK,
                    ),
                )
            }
            text("website")?.let {
                data(Website.CONTENT_ITEM_TYPE, listOf(Website.URL to it, Website.TYPE to Website.TYPE_HOMEPAGE))
            }
            text("birthday")?.let {
                data(Event.CONTENT_ITEM_TYPE, listOf(Event.START_DATE to it, Event.TYPE to Event.TYPE_BIRTHDAY))
            }
            text("notes")?.let { data(Note.CONTENT_ITEM_TYPE, listOf(Note.NOTE to it)) }
            if (runCatching { context.contentResolver.applyBatch(ContactsContract.AUTHORITY, ops) }.isSuccess) {
                written++
            }
        }
        return written
    }
}
