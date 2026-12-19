package io.github.paxel.oldbrainfix

import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The place widget's rules (obf-1329): the app's list, what a tile shows, the picker's rows and a tap. */
class PlaceWidgetPlanTest {
    /** As lib/src/place_widget.dart writes it. */
    private val handed = """
        {"locked": "Locked", "gone": "Not available here", "places": [
          {"id": "area:home", "kind": "area", "name": "Home", "glyph": "H", "colour": "C62828", "ink": "FFFFFF"},
          {"id": "topic:repairs", "kind": "topic", "name": "Repairs", "within": "Home",
           "glyph": "R", "colour": "C62828", "ink": "FFFFFF"},
          {"id": "area:vault", "kind": "area", "locked": true},
          {"id": "topic:bank", "kind": "topic", "locked": true},
          {"id": "note:roof", "kind": "note", "name": "Fix the roof", "within": "Home / Repairs",
           "glyph": "N", "colour": "C62828", "ink": "FFFFFF"},
          {"id": "note:pin", "kind": "note", "locked": true},
          {"id": "", "kind": "area", "name": "No id"},
          {"id": "x:1", "kind": "folder", "name": "Unknown kind"}
        ]}
    """.trimIndent()

    private val list = PlaceWidgetPlan.placesOf(handed)!!

    @Test
    fun readsTheListAsTheAppWritesIt() {
        assertEquals(
            listOf("area:home", "topic:repairs", "area:vault", "topic:bank", "note:roof", "note:pin"),
            list.places.map { it.id },
        )
        val repairs = list.byId("topic:repairs")!!
        assertEquals("Repairs", repairs.name)
        assertEquals("Home", repairs.within)
        assertEquals("R", repairs.glyph)
        assertEquals(0xC62828, repairs.colour)
        assertEquals(0xFFFFFF, repairs.ink)
        assertEquals(WidgetPlace(id = "area:vault", kind = "area", locked = true), list.byId("area:vault"))
        assertEquals("Locked", list.locked)
        assertEquals("Not available here", list.gone)
    }

    @Test
    fun readsNothingThatIsNoListOrOfALaterVersion() {
        assertNull(PlaceWidgetPlan.placesOf(null))
        assertNull(PlaceWidgetPlan.placesOf("not json"))
        assertNull(PlaceWidgetPlan.placesOf("""{"v": 2, "places": []}"""))
        assertEquals(emptyList<WidgetPlace>(), PlaceWidgetPlan.placesOf("{}")!!.places)
    }

    @Test
    fun thePickerOffersNothingOfALockedArea() {
        assertEquals(listOf("area:home", "topic:repairs", "note:roof"), list.offered.map { it.id })
    }

    @Test
    fun aTileShowsItsPlaceAsTheListHasItNow() {
        assertEquals(PlaceTile.Shown(list.byId("topic:repairs")!!), PlaceWidgetPlan.tile(list, "topic:repairs"))
    }

    @Test
    fun aPlaceInALockedAreaShowsOnlyTheLock() {
        assertEquals(PlaceTile.Locked("Locked"), PlaceWidgetPlan.tile(list, "area:vault"))
        assertEquals(PlaceTile.Locked("Locked"), PlaceWidgetPlan.tile(list, "topic:bank"))
        assertEquals(PlaceTile.Locked("Locked"), PlaceWidgetPlan.tile(list, "note:pin"))
    }

    @Test
    fun aPlaceNoLongerListedIsGoneAsIsATileWithNothingPicked() {
        assertEquals(PlaceTile.Gone("Not available here"), PlaceWidgetPlan.tile(list, "topic:gone"))
        assertEquals(PlaceTile.Gone("Not available here"), PlaceWidgetPlan.tile(list, "note:unstarred"))
        assertEquals(PlaceTile.Gone("Not available here"), PlaceWidgetPlan.tile(list, null))
        assertEquals(PlaceTile.Gone(""), PlaceWidgetPlan.tile(null, "area:home"))
    }

    @Test
    fun aPickerRowNamesWhereThePlaceLies() {
        assertEquals("H  Home", PlaceWidgetPlan.row(list.byId("area:home")!!))
        assertEquals("N  Fix the roof\nHome / Repairs", PlaceWidgetPlan.row(list.byId("note:roof")!!))
    }

    @Test
    fun aTapOpensANoteOrAnAreaOrTopicByItsLink() {
        assertEquals("note", list.byId("note:roof")!!.linkKind)
        assertEquals("area", list.byId("topic:repairs")!!.linkKind)
        assertEquals("area", list.byId("area:home")!!.linkKind)
        assertEquals("note" to "note:roof", PlaceWidgetPlan.openedOf("note", "note:roof", 0))
        assertEquals("area" to "topic:a", PlaceWidgetPlan.openedOf("area", " topic:a ", 0))
        assertNull(PlaceWidgetPlan.openedOf("settings", "x", 0))
        assertNull(PlaceWidgetPlan.openedOf("note", " ", 0))
        assertNull(PlaceWidgetPlan.openedOf(null, "note:roof", 0))
        // Brought back from the recent apps: the tap was long ago.
        assertNull(PlaceWidgetPlan.openedOf("note", "note:roof", Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY))
    }
}
