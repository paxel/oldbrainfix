package io.github.paxel.oldbrainfix

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SoundChannelTest {
    private val own = "android.resource://io.github.paxel.oldbrainfix/raw/obf_alarm"
    private val bell = "content://media/internal/audio/media/42"

    @Test
    fun theFirstChannelReplacesTheOneOf011WithTheOwnSound() {
        val first = SoundChannel.next(null, own)
        assertEquals(SoundChannel.Made(1, own), first)
        assertEquals("occurrences-1", first?.id)
        assertEquals("occurrences", SoundChannel.replaced(null))
    }

    @Test
    fun theSameSoundKeepsItsChannel() {
        val made = SoundChannel.Made(3, bell)
        assertNull(SoundChannel.next(made, bell))
        assertEquals("occurrences-3", SoundChannel.replaced(made))
    }

    @Test
    fun anotherSoundGetsAChannelNeverUsedBefore() {
        val first = SoundChannel.Made(1, own)
        val second = SoundChannel.next(first, bell)!!
        assertEquals(SoundChannel.Made(2, bell), second)
        assertEquals("occurrences-1", SoundChannel.replaced(first))
        // Back to the own sound: not channel 1 again, which would come
        // back with its old settings.
        val third = SoundChannel.next(second, own)!!
        assertEquals("occurrences-3", third.id)
        assertEquals("occurrences-2", SoundChannel.replaced(second))
    }

    private val pkg = "io.github.paxel.oldbrainfix"

    @Test
    fun anAlarmRingsTheSoundItNamesElseTheDevicesOwn() {
        // obf-1255.
        assertEquals(bell, SoundChannel.ringing(bell, own, pkg))
        assertEquals(own, SoundChannel.ringing(null, own, pkg))
    }

    @Test
    fun aShippedSoundRingsFromTheAppsOwnResources() {
        // obf-1256: the chime is the app's own sound, the others ring_<name>.
        assertEquals(own, SoundChannel.ringing("shipped:chime", bell, pkg))
        for (name in listOf("bell", "marimba", "pulse", "rising", "urgent")) {
            assertEquals(
                "android.resource://$pkg/raw/ring_$name",
                SoundChannel.ringing("shipped:$name", own, pkg),
            )
        }
        assertEquals(listOf("chime", "bell", "marimba", "pulse", "rising", "urgent"), SoundChannel.SHIPPED_SOUNDS)
    }

    @Test
    fun aShippedSoundNotKnownHereRingsTheDevicesOwn() {
        // Never a resource that is not there.
        assertEquals(bell, SoundChannel.ringing("shipped:cowbell", bell, pkg))
        assertEquals(bell, SoundChannel.ringing("shipped:", bell, pkg))
        assertEquals(bell, SoundChannel.ringing("shipped:../raw/obf_alarm", bell, pkg))
        assertNull(SoundChannel.shippedName("shipped:cowbell"))
        assertNull(SoundChannel.shippedName(bell))
        assertNull(SoundChannel.shippedName(null))
        assertEquals("bell", SoundChannel.shippedName("shipped:bell"))
    }

    @Test
    fun aShippedSoundsChannelIsNamedAfterIt() {
        assertEquals("Routines and Reminders: Bell", SoundChannel.channelName("Routines and Reminders", "Bell"))
        assertEquals("Routines and Reminders", SoundChannel.channelName("Routines and Reminders", null))
        // Each shipped sound gets a channel of its own.
        assertNotEquals(
            SoundChannel.otherId(SoundChannel.ringing("shipped:bell", own, pkg)),
            SoundChannel.otherId(SoundChannel.ringing("shipped:urgent", own, pkg)),
        )
    }

    @Test
    fun anotherSoundAlwaysComesOnTheSameChannelOfItsOwn() {
        assertEquals(SoundChannel.otherId(bell), SoundChannel.otherId(bell))
        assertTrue(SoundChannel.otherId(bell).startsWith("occurrences-sound-"))
        assertNotEquals(SoundChannel.otherId(bell), SoundChannel.otherId(own))
        assertNotEquals(SoundChannel.Made(1, bell).id, SoundChannel.otherId(bell))
    }

    @Test
    fun thePickerLeftChoosesNothing() {
        assertNull(SoundChannel.picked(null, own))
    }

    @Test
    fun theDefaultEntryIsTheOwnSound() {
        assertEquals(mapOf("sound" to null), SoundChannel.picked(own, own))
    }

    @Test
    fun anotherSoundIsKeptByItsUri() {
        assertEquals(mapOf("sound" to bell), SoundChannel.picked(bell, own))
    }
}
