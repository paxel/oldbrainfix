package io.github.paxel.oldbrainfix

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * What an Occurrence's notification actions carry (obf-1256): the alarm
 * with its sound, so the snooze choices and Not today's, posted again
 * from a tap, stay on that sound's channel.
 */
class AlarmExtrasTest {
    private val pills = Alarm(
        id = "a", routine = "routine:pills", occurrence = "2026-10-24T08:00",
        local = null, at = null, title = "Pills", body = "08:00", sound = "shipped:bell",
    )

    @Test
    fun theAlarmComesBackWithItsSound() {
        val extras = AlarmReceiver.extras(pills)
        assertEquals("shipped:bell", extras[AlarmReceiver.EXTRA_SOUND])
        assertEquals(pills, AlarmReceiver.alarmOf { extras[it] })
    }

    @Test
    fun aSoundOfOnesOwnComesBackByItsHash() {
        // obf-1258: a repost from a tap rings it still.
        val own = pills.copy(sound = "own:" + "a".repeat(64))
        val extras = AlarmReceiver.extras(own)
        assertEquals(own.sound, extras[AlarmReceiver.EXTRA_SOUND])
        assertEquals(own, AlarmReceiver.alarmOf { extras[it] })
    }

    @Test
    fun theDevicesOwnSoundTravelsAsNone() {
        val own = pills.copy(sound = null)
        val extras = AlarmReceiver.extras(own)
        assertFalse(extras.containsKey(AlarmReceiver.EXTRA_SOUND))
        assertNull(AlarmReceiver.alarmOf { extras[it] }.sound)
        assertEquals(own, AlarmReceiver.alarmOf { extras[it] })
    }
}
