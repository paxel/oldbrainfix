package io.github.paxel.oldbrainfix

import android.content.Intent
import org.json.JSONObject

/**
 * One Area, Topic or Note of the list the app hands the place widgets
 * (obf-1329), as lib/src/place_widget.dart writes it: its look while its
 * Area is not locked, only its id and kind while it is.
 */
data class WidgetPlace(
    val id: String,
    val kind: String,
    val locked: Boolean = false,
    val name: String = "",
    /** Where it lies, "Area" or "Area / Topic"; empty for an Area. */
    val within: String = "",
    val glyph: String = "",
    /** Its Area's colour and the colour of the words on it, as 0xRRGGBB; null without one. */
    val colour: Int? = null,
    val ink: Int? = null,
) {
    /**
     * The kind of link a tap opens, as lib/src/alarm_platform.dart's
     * `placeLink` reads it: "note" for a Note, "area" for an Area or Topic.
     */
    val linkKind: String get() = if (kind == NOTE) NOTE else AREA

    companion object {
        const val AREA = "area"
        const val TOPIC = "topic"
        const val NOTE = "note"

        /** The place [json] holds, or null without an id or of an unknown kind. */
        fun of(json: JSONObject): WidgetPlace? {
            val id = json.optString("id")
            val kind = json.optString("kind")
            if (id.isEmpty() || kind !in setOf(AREA, TOPIC, NOTE)) return null
            return WidgetPlace(
                id = id,
                kind = kind,
                locked = json.optBoolean("locked"),
                name = json.optString("name"),
                within = json.optString("within"),
                glyph = json.optString("glyph"),
                colour = rgb(json.optString("colour")),
                ink = rgb(json.optString("ink")),
            )
        }

        /** `RRGGBB` as 0xRRGGBB, or null when it is no such colour. */
        private fun rgb(text: String): Int? =
            if (text.length == 6) text.toIntOrNull(16) else null
    }
}

/** The app's list for the place widgets: the places, and the words for a locked and a gone one. */
data class PlaceList(val places: List<WidgetPlace>, val locked: String, val gone: String) {
    private val index = places.associateBy { it.id }

    fun byId(id: String): WidgetPlace? = index[id]

    /** What the widget's picker offers: every place not in a locked Area, in the app's order. */
    val offered: List<WidgetPlace> get() = places.filter { !it.locked }
}

/** What a place widget's tile shows. */
sealed interface PlaceTile {
    /** The place with its glyph, name and colour. */
    data class Shown(val place: WidgetPlace) : PlaceTile

    /** Only a lock and [text], "Locked": its Area is locked. */
    data class Locked(val text: String) : PlaceTile

    /** [text], "Not available here": the place is not listed, or none was picked. */
    data class Gone(val text: String) : PlaceTile
}

/**
 * The place widgets' rules free of Android (obf-1329), so the JVM tests
 * cover them: reading the app's list, what a tile shows, the picker's
 * rows and what a tap may open.
 */
object PlaceWidgetPlan {
    /** The glyph on a locked place's tile and on one that is gone. */
    const val LOCK = "🔒"
    const val GONE = "❔"

    /**
     * The list in [text]; null when there is none, it does not read, or
     * it is of a later version (ADR 0034).
     */
    fun placesOf(text: String?): PlaceList? = Stored.objectOf(text) { json ->
        val array = json.optJSONArray("places")
        val places = buildList {
            if (array != null) {
                for (i in 0 until array.length()) {
                    val place = array.optJSONObject(i)?.let(WidgetPlace::of)
                    if (place != null) add(place)
                }
            }
        }
        PlaceList(places, json.optString("locked"), json.optString("gone"))
    }

    /**
     * What the tile of the place [id] shows in [list]: the place as the
     * list has it now, so a rename or a new colour shows; only the lock
     * while it lies in a locked Area. A place no longer listed, such as
     * one deleted or a Note no longer starred, is gone, as is a tile with
     * nothing picked or before the app handed a list over. A tile keeps
     * nothing but the id, so nothing of a place shows once it is locked.
     */
    fun tile(list: PlaceList?, id: String?): PlaceTile {
        if (list == null || id == null) return PlaceTile.Gone(list?.gone ?: "")
        val place = list.byId(id) ?: return PlaceTile.Gone(list.gone)
        return if (place.locked) PlaceTile.Locked(list.locked) else PlaceTile.Shown(place)
    }

    /** A row of the picker: the glyph and name, and where it lies under them. */
    fun row(place: WidgetPlace): String = buildString {
        append(place.glyph)
        if (place.glyph.isNotEmpty()) append("  ")
        append(place.name)
        if (place.within.isNotEmpty()) append('\n').append(place.within)
    }

    /**
     * The kind of link and the id a tap on a tile asks the app to open, or
     * null: none for anything but a Note's or an Area's link with an id,
     * and none when Android reopens the app from the recent apps with the
     * intent that once started it.
     */
    fun openedOf(kind: String?, id: String?, flags: Int): Pair<String, String>? {
        if (flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        if (kind != WidgetPlace.NOTE && kind != WidgetPlace.AREA) return null
        val target = id?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        return kind to target
    }
}
