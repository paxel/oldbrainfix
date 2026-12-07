package io.github.paxel.oldbrainfix

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class AlarmPlanTest {
    private val berlin = TimeZone.getTimeZone("Europe/Berlin")
    private val tokyo = TimeZone.getTimeZone("Asia/Tokyo")

    private fun utc(year: Int, month: Int, day: Int, hour: Int, minute: Int = 0): Long =
        Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
            clear()
            set(year, month - 1, day, hour, minute, 0)
        }.timeInMillis

    private fun occurrence(id: String, local: List<Int>) =
        Alarm(id, "routine:r", id, local, null, "pills", "08:00")

    private fun snooze(at: Long) =
        Alarm("snooze:routine:r@2026-10-24T08:00", "routine:r", "2026-10-24T08:00", null, at, "pills", "08:00")

    @Test
    fun anOrdinaryTimeIsTheInstantTheClockShowsIt() {
        assertEquals(utc(2026, 10, 24, 6), AlarmPlan.instantOf(listOf(2026, 10, 24, 8, 0), berlin))
        assertEquals(utc(2026, 10, 26, 7), AlarmPlan.instantOf(listOf(2026, 10, 26, 8, 0), berlin))
    }

    @Test
    fun aSkippedTimeFiresWhenTheClockJumpsPastIt() {
        // On 29 March 2026 Berlin's clock jumps from 02:00 to 03:00.
        assertEquals(utc(2026, 3, 29, 1), AlarmPlan.instantOf(listOf(2026, 3, 29, 2, 30), berlin))
        assertEquals(utc(2026, 3, 29, 0, 59), AlarmPlan.instantOf(listOf(2026, 3, 29, 1, 59), berlin))
    }

    @Test
    fun aDoubledTimeFiresOnceAtTheFirst() {
        // On 25 October 2026 Berlin's clock goes from 03:00 back to 02:00.
        assertEquals(utc(2026, 10, 25, 0, 30), AlarmPlan.instantOf(listOf(2026, 10, 25, 2, 30), berlin))
    }

    @Test
    fun aNewTimeZoneKeepsTheWallClockTime() {
        val alarm = occurrence("2026-10-24T08:00", listOf(2026, 10, 24, 8, 0))
        assertEquals(utc(2026, 10, 24, 6), AlarmPlan.instantOf(alarm, berlin))
        assertEquals(utc(2026, 10, 23, 23), AlarmPlan.instantOf(alarm, tokyo))
    }

    @Test
    fun aSnoozeWaitsAFixedTimeInAnyZone() {
        val at = utc(2026, 10, 24, 7, 30)
        assertEquals(at, AlarmPlan.instantOf(snooze(at), berlin))
        assertEquals(at, AlarmPlan.instantOf(snooze(at), tokyo))
    }

    @Test
    fun theNextAlarmIsTheSoonestAhead() {
        val plan = listOf(
            occurrence("2026-10-24T20:00", listOf(2026, 10, 24, 20, 0)),
            occurrence("2026-10-24T08:00", listOf(2026, 10, 24, 8, 0)),
            occurrence("2026-10-24T12:00", listOf(2026, 10, 24, 12, 0)),
        )
        val now = utc(2026, 10, 24, 7)
        assertEquals(utc(2026, 10, 24, 10), AlarmPlan.next(plan, berlin, 0, now))
        assertNull(AlarmPlan.next(plan, berlin, 0, utc(2026, 10, 25, 0)))
    }

    @Test
    fun anAlarmJustMissedStillFiresButNothingOlder() {
        val plan = listOf(occurrence("2026-10-24T08:00", listOf(2026, 10, 24, 8, 0)))
        val due = utc(2026, 10, 24, 6)
        assertEquals(due, AlarmPlan.next(plan, berlin, 0, due + 30_000))
        assertNull(AlarmPlan.next(plan, berlin, 0, due + 5 * 60_000))
        assertNull(AlarmPlan.next(plan, berlin, due, due + 30_000))
    }

    @Test
    fun aClockSetBackStillRingsWhatIsAheadNow() {
        val plan = listOf(occurrence("2026-10-24T08:30", listOf(2026, 10, 24, 8, 30)))
        val firedAt = utc(2026, 10, 24, 8)
        val now = utc(2026, 10, 24, 6)
        assertEquals(utc(2026, 10, 24, 6, 30), AlarmPlan.next(plan, berlin, firedAt, now))
        val armed = utc(2026, 10, 24, 6, 30)
        assertEquals(
            listOf("2026-10-24T08:30"),
            AlarmPlan.due(plan, berlin, armed, firedAt, armed).map { it.id },
        )
    }

    @Test
    fun aLateFireShowsEverythingItHeldUpOnce() {
        val plan = listOf(
            occurrence("2026-10-24T08:00", listOf(2026, 10, 24, 8, 0)),
            occurrence("2026-10-24T08:10", listOf(2026, 10, 24, 8, 10)),
            occurrence("2026-10-24T09:00", listOf(2026, 10, 24, 9, 0)),
        )
        val armed = utc(2026, 10, 24, 6)
        val now = utc(2026, 10, 24, 6, 20)
        assertEquals(
            listOf("2026-10-24T08:00", "2026-10-24T08:10"),
            AlarmPlan.due(plan, berlin, armed, 0, now).map { it.id },
        )
        assertEquals(
            listOf("2026-10-24T08:10"),
            AlarmPlan.due(plan, berlin, armed, armed, now).map { it.id },
        )
    }

    @Test
    fun aDoneTappedButNotAppliedNoLongerRings() {
        val plan = listOf(
            occurrence("2026-10-24T08:00", listOf(2026, 10, 24, 8, 0)),
            occurrence("2026-10-25T08:00", listOf(2026, 10, 25, 8, 0)),
        )
        val done = Action(1, "done", "routine:r", "2026-10-24T08:00", 0, 0, "pills", "08:00")
        assertEquals(listOf("2026-10-25T08:00"), AlarmPlan.effective(plan, listOf(done)).map { it.id })
    }

    @Test
    fun aSnoozeTappedButNotAppliedRingsAgainInPlaceOfTheOld() {
        val old = snooze(utc(2026, 10, 24, 7))
        val plan = listOf(old, occurrence("2026-10-25T08:00", listOf(2026, 10, 25, 8, 0)))
        val until = utc(2026, 10, 24, 7, 30)
        val tapped = Action(1, "snooze", "routine:r", "2026-10-24T08:00", 0, until, "pills", "08:00")
        val effective = AlarmPlan.effective(plan, listOf(tapped))
        assertEquals(2, effective.size)
        assertEquals(until, effective.single { it.id == old.id }.at)
    }

    @Test
    fun aSnoozeTappedRingsWithTheSoundTheOccurrenceNamed() {
        // obf-1255: the snooze rings as its Occurrence would have.
        val bell = "content://media/internal/audio/media/42"
        val old = snooze(utc(2026, 10, 24, 7)).copy(sound = bell)
        val until = utc(2026, 10, 24, 7, 30)
        val tapped = Action(1, "snooze", "routine:r", "2026-10-24T08:00", 0, until, "pills", "08:00")
        assertEquals(bell, AlarmPlan.effective(listOf(old), listOf(tapped)).single().sound)
    }

    @Test
    fun doneAfterASnoozeSilencesIt() {
        val until = utc(2026, 10, 24, 7, 30)
        val queued = listOf(
            Action(1, "snooze", "routine:r", "2026-10-24T08:00", 0, until, "pills", "08:00"),
            Action(2, "done", "routine:r", "2026-10-24T08:00", 0, 0, "pills", "08:00"),
        )
        assertEquals(emptyList<Alarm>(), AlarmPlan.effective(listOf(snooze(until)), queued))
    }

    @Test
    fun aSkipTappedButNotAppliedNoLongerRingsNorNags() {
        val skip = Action(1, EventQueue.KIND_SKIP, "routine:r", "2026-10-24T08:00", 0, 0, "pills", "08:00")
        val effective = AlarmPlan.effective(listOf(nagging()), listOf(skip))
        assertEquals(emptyList<Alarm>(), effective)
        assertNull(AlarmPlan.next(effective, berlin, 0, utc(2026, 10, 24, 6, 5)))
        assertFalse(AlarmPlan.keepsRinging(effective, "routine:r", "2026-10-24T08:00"))
    }

    @Test
    fun aTomorrowTappedButNotAppliedRingsTheDayAfterAtTheSameTime() {
        val tomorrow = Action(1, EventQueue.KIND_TOMORROW, "routine:r", "2026-10-24T08:00", 0, 0, "pills", "08:00")
        val moved = AlarmPlan.effective(listOf(nagging()), listOf(tomorrow)).single()
        assertEquals("occurrence:routine:r@2026-10-25T08:00", moved.id)
        assertEquals("2026-10-25T08:00", moved.occurrence)
        assertEquals(listOf(2026, 10, 25, 8, 0), moved.local)
        assertEquals(listOf(2026, 10, 25, 14, 0), moved.end)
        assertEquals(10 * 60_000L, moved.renagMs)
        // Today it rings no more; tomorrow at 08:00, the clocks gone back meanwhile.
        assertEquals(utc(2026, 10, 25, 7), AlarmPlan.next(listOf(moved), berlin, 0, utc(2026, 10, 24, 6, 5)))
    }

    @Test
    fun aTomorrowOfASnoozeOrAtTheMonthsEndMovesTheOccurrence() {
        val tomorrow = Action(1, EventQueue.KIND_TOMORROW, "routine:r", "2026-10-31T21:30", 0, 0, "pills", "21:30")
        val snoozed = Alarm(
            "snooze:routine:r@2026-10-31T21:30", "routine:r", "2026-10-31T21:30",
            null, utc(2026, 10, 31, 21), "pills", "21:30",
        )
        val moved = AlarmPlan.effective(listOf(snoozed), listOf(tomorrow)).single()
        assertEquals("2026-11-01T21:30", moved.occurrence)
        assertEquals(listOf(2026, 11, 1, 21, 30), moved.local)
        assertNull(moved.at)
        assertEquals("2027-01-01", AlarmPlan.movedKey("2026-12-31"))
        assertEquals("2028-02-29T07:00", AlarmPlan.movedKey("2028-02-28T07:00"))
        assertNull(AlarmPlan.movedKey("someday"))
    }

    @Test
    fun aMovedOccurrenceIsMissedWhenTheNextOneStartsAsBefore() {
        // On Saturdays: Missed when next Saturday's starts, the moved one too.
        val weekly = nagging().copy(end = listOf(2026, 10, 31, 8, 0))
        val tomorrow = Action(1, EventQueue.KIND_TOMORROW, "routine:r", "2026-10-24T08:00", 0, 0, "pills", "08:00")
        val moved = AlarmPlan.effective(listOf(weekly), listOf(tomorrow)).single()
        assertEquals(listOf(2026, 10, 31, 8, 0), moved.end)
    }

    @Test
    fun anAllDayOccurrenceMovesWithTheTimeItRangAt() {
        val allDay = Alarm(
            "occurrence:routine:r@2026-10-24", "routine:r", "2026-10-24",
            listOf(2026, 10, 24, 9, 0), null, "pills", "",
            end = listOf(2026, 10, 25, 0, 0),
        )
        val tomorrow = Action(1, EventQueue.KIND_TOMORROW, "routine:r", "2026-10-24", 0, 0, "pills", "")
        val moved = AlarmPlan.effective(listOf(allDay), listOf(tomorrow)).single()
        assertEquals("2026-10-25", moved.occurrence)
        assertEquals(listOf(2026, 10, 25, 9, 0), moved.local)
        assertEquals(listOf(2026, 10, 26, 0, 0), moved.end)
    }

    @Test
    fun aTomorrowWhoseDayAfterIsPlannedAlreadyAddsNothing() {
        val plan = listOf(
            occurrence("2026-10-24T08:00", listOf(2026, 10, 24, 8, 0)),
            Alarm("occurrence:routine:r@2026-10-25T08:00", "routine:r", "2026-10-25T08:00", listOf(2026, 10, 25, 8, 0), null, "pills", "08:00"),
        )
        val tomorrow = Action(1, EventQueue.KIND_TOMORROW, "routine:r", "2026-10-24T08:00", 0, 0, "pills", "08:00")
        assertEquals(
            listOf("2026-10-25T08:00"),
            AlarmPlan.effective(plan, listOf(tomorrow)).map { it.occurrence },
        )
    }

    @Test
    fun notTodayOffersTomorrowOnlyForAnOccurrenceOfTodayOrLater() {
        assertTrue(AlarmPlan.offersTomorrow("2026-10-24T08:00", "2026-10-24"))
        assertTrue(AlarmPlan.offersTomorrow("2026-10-25", "2026-10-24"))
        // A Re-nag after midnight of yesterday's Occurrence.
        assertFalse(AlarmPlan.offersTomorrow("2026-10-23T22:00", "2026-10-24"))
    }

    @Test
    fun anOccurrenceAndItsSnoozeShareOneNotification() {
        assertEquals(
            AlarmPlan.notificationId("routine:r", "2026-10-24T08:00"),
            AlarmPlan.notificationId("routine:r", "2026-10-24T08:00"),
        )
        assertEquals("snooze:routine:r@2026-10-24T08:00", AlarmPlan.snoozeId("routine:r", "2026-10-24T08:00"))
    }

    /** Pills at 08:00 on the 24th, Re-nagging every 10 min until 14:00. */
    private fun nagging(occurrence: String = "2026-10-24T08:00") =
        Alarm(
            "occurrence:routine:r@$occurrence", "routine:r", occurrence,
            listOf(2026, 10, 24, 8, 0), null, "pills", "08:00",
            renagMs = 10 * 60_000L, end = listOf(2026, 10, 24, 14, 0),
        )

    @Test
    fun anIgnoredAlarmRenagsUntilItsEnd() {
        val alarm = nagging()
        // 08:00 in Berlin is 06:00 UTC.
        assertEquals(utc(2026, 10, 24, 6), AlarmPlan.firesAfter(alarm, berlin, utc(2026, 10, 24, 5)))
        assertEquals(utc(2026, 10, 24, 6, 10), AlarmPlan.firesAfter(alarm, berlin, utc(2026, 10, 24, 6)))
        assertEquals(utc(2026, 10, 24, 11, 50), AlarmPlan.firesAfter(alarm, berlin, utc(2026, 10, 24, 11, 45)))
        assertNull(AlarmPlan.firesAfter(alarm, berlin, utc(2026, 10, 24, 11, 50)))
        assertEquals(
            utc(2026, 10, 24, 6, 10),
            AlarmPlan.next(listOf(alarm), berlin, utc(2026, 10, 24, 6), utc(2026, 10, 24, 6, 1)),
        )
        assertNull(AlarmPlan.next(listOf(alarm), berlin, 0, utc(2026, 10, 24, 12)))
    }

    @Test
    fun anAlarmWithoutRenagRingsOnce() {
        val alarm = occurrence("2026-10-24T08:00", listOf(2026, 10, 24, 8, 0))
        assertNull(AlarmPlan.firesAfter(alarm, berlin, utc(2026, 10, 24, 6)))
    }

    @Test
    fun aLateFireShowsEachOccurrenceOnceHoweverManyRenagsCameDue() {
        val armed = utc(2026, 10, 24, 6, 10)
        val due = AlarmPlan.due(listOf(nagging()), berlin, armed, utc(2026, 10, 24, 6), utc(2026, 10, 24, 6, 45))
        assertEquals(listOf("occurrence:routine:r@2026-10-24T08:00"), due.map { it.id })
        assertEquals(
            emptyList<Alarm>(),
            AlarmPlan.due(listOf(nagging()), berlin, utc(2026, 10, 24, 12), 0, utc(2026, 10, 24, 12, 30)),
        )
    }

    @Test
    fun aSnoozeTakesTheOccurrencesPlaceAndRenagsFromThere() {
        val until = utc(2026, 10, 24, 6, 30)
        val tapped = Action(1, "snooze", "routine:r", "2026-10-24T08:00", 0, until, "pills", "08:00")
        val effective = AlarmPlan.effective(listOf(nagging()), listOf(tapped)).single()
        assertEquals("snooze:routine:r@2026-10-24T08:00", effective.id)
        assertEquals(utc(2026, 10, 24, 6, 40), AlarmPlan.firesAfter(effective, berlin, until))
        // Nothing rings before the snooze.
        assertEquals(until, AlarmPlan.next(listOf(effective), berlin, utc(2026, 10, 24, 6, 5), utc(2026, 10, 24, 6, 5)))
    }

    @Test
    fun aSnoozePastTheEndNeverRings() {
        val tapped = Action(1, "snooze", "routine:r", "2026-10-24T08:00", 0, utc(2026, 10, 24, 12, 30), "pills", "08:00")
        val effective = AlarmPlan.effective(listOf(nagging()), listOf(tapped))
        assertNull(AlarmPlan.next(effective, berlin, 0, utc(2026, 10, 24, 11, 59)))
    }

    @Test
    fun afterDowntimeNothingRingsLateAndWhatEndedIsCaughtUp() {
        val plan = listOf(
            nagging(),
            // Still open at boot: it goes on Re-nagging, not counted.
            Alarm(
                "occurrence:routine:s@2026-10-24T13:00", "routine:s", "2026-10-24T13:00",
                listOf(2026, 10, 24, 13, 0), null, "plants", "13:00",
                renagMs = 10 * 60_000L, end = listOf(2026, 10, 25, 0, 0),
            ),
        )
        val off = utc(2026, 10, 24, 5)
        val back = utc(2026, 10, 24, 13, 3)
        assertEquals(1, AlarmPlan.catchUp(plan, berlin, off, off, back))
        // No burst: the next ring is a Re-nag ahead of now.
        assertEquals(utc(2026, 10, 24, 13, 10), AlarmPlan.next(plan, berlin, off, back))
    }

    @Test
    fun noCatchUpWithoutDowntimeOrAfterTheClockWasSetBack() {
        val plan = listOf(nagging())
        val now = utc(2026, 10, 24, 13)
        assertEquals(0, AlarmPlan.catchUp(plan, berlin, 0, 0, now))
        assertEquals(0, AlarmPlan.catchUp(plan, berlin, utc(2026, 10, 24, 14), utc(2026, 10, 24, 14), now))
        assertEquals(0, AlarmPlan.catchUp(plan, berlin, utc(2026, 10, 24, 12), utc(2026, 10, 24, 12), now))
        assertEquals(0, AlarmPlan.catchUp(plan, berlin, utc(2026, 10, 24, 5), utc(2026, 10, 24, 5), utc(2026, 10, 24, 11)))
    }

    @Test
    fun aDoneTappedButNotAppliedIsNotCaughtUp() {
        val done = Action(1, "done", "routine:r", "2026-10-24T08:00", 0, 0, "pills", "08:00")
        val effective = AlarmPlan.effective(listOf(nagging()), listOf(done))
        assertEquals(0, AlarmPlan.catchUp(effective, berlin, utc(2026, 10, 24, 5), 0, utc(2026, 10, 24, 13)))
    }

    @Test
    fun whatWasMissedWhileThePhoneWasOnIsNotCaughtUp() {
        // The last Re-nag rang at 13:50 Berlin; it became Missed at 14:00
        // with the phone on, and nothing rang after.
        val lastTick = utc(2026, 10, 24, 11, 50)
        assertEquals(0, AlarmPlan.catchUp(listOf(nagging()), berlin, lastTick, lastTick, utc(2026, 10, 24, 15)))
        // A Reminder ignored until midnight, then a reboot in the morning.
        val reminder = Alarm(
            "occurrence:routine:m@2026-10-24T20:00", "routine:m", "2026-10-24T20:00",
            listOf(2026, 10, 24, 20, 0), null, "call mum", "20:00",
            renagMs = 10 * 60_000L, end = listOf(2026, 10, 25, 0, 0),
        )
        val lastNag = utc(2026, 10, 24, 21, 50)
        assertEquals(0, AlarmPlan.catchUp(listOf(reminder), berlin, lastNag, lastNag, utc(2026, 10, 25, 6)))
    }

    /** 08:00 in Berlin, Re-nagging every 10 min until 14:00, escalating after [after]. */
    private fun escalating(after: Int) = Alarm(
        "occurrence:routine:r@2026-10-24T08:00", "routine:r", "2026-10-24T08:00",
        listOf(2026, 10, 24, 8, 0), null, "pills", "08:00",
        renagMs = 10 * 60_000L, end = listOf(2026, 10, 24, 14, 0), escalate = after,
    )

    @Test
    fun escalatesOnceTheRingAndXReNagsWentIgnored() {
        val alarm = escalating(3)
        // Rung at 08:00 (06:00 UTC), Re-nags at 08:10, 08:20, 08:30 ignored.
        assertFalse(AlarmPlan.escalates(alarm, berlin, utc(2026, 10, 24, 6, 0)))
        assertFalse(AlarmPlan.escalates(alarm, berlin, utc(2026, 10, 24, 6, 30)))
        assertTrue(AlarmPlan.escalates(alarm, berlin, utc(2026, 10, 24, 6, 40)))
        assertTrue(
            "every later Re-nag rings again",
            AlarmPlan.escalates(alarm, berlin, utc(2026, 10, 24, 7, 50)),
        )
        assertTrue(
            "a late inexact alarm escalates by the Re-nags passed",
            AlarmPlan.escalates(alarm, berlin, utc(2026, 10, 24, 6, 47)),
        )
        assertFalse(
            "not once the Occurrence counts as Missed",
            AlarmPlan.escalates(alarm, berlin, utc(2026, 10, 24, 12, 0)),
        )
    }

    @Test
    fun withoutEscalationItNeverRingsFullScreen() {
        assertFalse(AlarmPlan.escalates(escalating(0), berlin, utc(2026, 10, 24, 11, 0)))
        val once = escalating(1).copy(renagMs = 0)
        assertFalse("rings once, so no Re-nag is ignored", AlarmPlan.escalates(once, berlin, utc(2026, 10, 24, 11, 0)))
    }

    @Test
    fun aSnoozeCountsTheReNagsFromTheSnooze() {
        val alarm = escalating(1)
        val tap = Action(1, "snooze", "routine:r", "2026-10-24T08:00", 0, utc(2026, 10, 24, 7, 0), "pills", "08:00")
        val (snoozed) = AlarmPlan.effective(listOf(alarm), listOf(tap))
        assertEquals("the snooze keeps Escalation", 1, snoozed.escalate)
        assertFalse(AlarmPlan.escalates(snoozed, berlin, utc(2026, 10, 24, 7, 10)))
        assertTrue(AlarmPlan.escalates(snoozed, berlin, utc(2026, 10, 24, 7, 20)))
    }

    @Test
    fun aRingStopsAfterItsMaximumOrWhenTheOccurrenceIsMissed() {
        val alarm = escalating(1)
        val now = utc(2026, 10, 24, 7, 0)
        assertEquals(now + AlarmPlan.RING_MAX_MS, AlarmPlan.ringUntil(alarm, berlin, now))
        assertEquals(
            utc(2026, 10, 24, 12, 0),
            AlarmPlan.ringUntil(alarm, berlin, utc(2026, 10, 24, 11, 58)),
        )
    }

    @Test
    fun aShortReNagIntervalLeavesQuietBeforeTheNextRing() {
        val alarm = escalating(1).copy(renagMs = 5 * 60_000L)
        val rings = utc(2026, 10, 24, 6, 10)
        assertTrue(AlarmPlan.escalates(alarm, berlin, rings))
        val until = AlarmPlan.ringUntil(alarm, berlin, rings)
        val next = AlarmPlan.firesAfter(alarm, berlin, rings)!!
        assertTrue("stops before the next Re-nag rings", until < next)
        assertEquals(rings + 150_000L, until)
    }

    @Test
    fun oneRingsTheOthersShowAsNotificationsAndNoneWithoutFullScreen() {
        val quiet = escalating(0)
        val loud = escalating(1).copy(id = "occurrence:routine:s@2026-10-24T08:00", routine = "routine:s")
        val now = utc(2026, 10, 24, 6, 20)
        assertEquals(loud, AlarmPlan.toRing(listOf(quiet, loud), berlin, now, fullScreen = true))
        assertNull(
            "falls back to a high-priority notification",
            AlarmPlan.toRing(listOf(quiet, loud), berlin, now, fullScreen = false),
        )
    }

    @Test
    fun aRingStopsWhenDoneGoneOrNoLongerEscalating() {
        val alarm = escalating(1)
        assertTrue(AlarmPlan.keepsRinging(listOf(alarm), "routine:r", "2026-10-24T08:00"))
        assertFalse(AlarmPlan.keepsRinging(emptyList(), "routine:r", "2026-10-24T08:00"))
        assertFalse(AlarmPlan.keepsRinging(listOf(escalating(0)), "routine:r", "2026-10-24T08:00"))
        val done = Action(1, "done", "routine:r", "2026-10-24T08:00", 0, 0, "pills", "08:00")
        assertFalse(
            AlarmPlan.keepsRinging(AlarmPlan.effective(listOf(alarm), listOf(done)), "routine:r", "2026-10-24T08:00"),
        )
    }

    @Test
    fun aFiringInTheQuietHoursShowsWithoutSound() {
        // Quiet from 08:20 to 09:00 on Berlin's clock (06:20 to 07:00 UTC).
        val alarm = nagging().copy(quiet = listOf(8, 20, 9, 0))
        assertFalse(AlarmPlan.silent(alarm, berlin, utc(2026, 10, 24, 6, 10)))
        assertTrue(AlarmPlan.silent(alarm, berlin, utc(2026, 10, 24, 6, 20)))
        assertTrue(AlarmPlan.silent(alarm, berlin, utc(2026, 10, 24, 6, 50)))
        assertFalse(AlarmPlan.silent(alarm, berlin, utc(2026, 10, 24, 7)))
        // Over midnight; and none while off or escalating.
        val night = nagging().copy(quiet = listOf(22, 0, 8, 0))
        assertTrue(AlarmPlan.silent(night, berlin, utc(2026, 10, 24, 5, 59)))
        assertFalse(AlarmPlan.silent(night, berlin, utc(2026, 10, 24, 6)))
        assertTrue(AlarmPlan.silent(night, berlin, utc(2026, 10, 24, 20)))
        assertFalse(AlarmPlan.silent(nagging(), berlin, utc(2026, 10, 24, 6, 30)))
    }

    @Test
    fun aSnoozeKeepsTheQuietHoursOfItsOccurrence() {
        val until = utc(2026, 10, 24, 6, 30)
        val tapped = Action(1, "snooze", "routine:r", "2026-10-24T08:00", 0, until, "pills", "08:00")
        val alarm = nagging().copy(quiet = listOf(8, 20, 9, 0))
        val snoozed = AlarmPlan.effective(listOf(alarm), listOf(tapped)).single()
        assertEquals(listOf(8, 20, 9, 0), snoozed.quiet)
        assertTrue(AlarmPlan.silent(snoozed, berlin, until))
    }

    /** A Heads-up of [minutes] before the 08:00 Occurrence of [routine], on the wall clock. */
    private fun headsUp(minutes: Int, local: List<Int>, routine: String = "routine:r") =
        Alarm("headsUp:$minutes:$routine@2026-10-24T08:00", routine, "2026-10-24T08:00", local, null, "pills", "in $minutes min")

    @Test
    fun aTapOnAnOccurrenceDropsItsHeadsUps() {
        val soon = headsUp(20, listOf(2026, 10, 24, 7, 40))
        val other = headsUp(20, listOf(2026, 10, 24, 7, 40), routine = "routine:s")
        for (kind in listOf("done", "snooze", EventQueue.KIND_SKIP, EventQueue.KIND_TOMORROW)) {
            val tap = Action(1, kind, "routine:r", "2026-10-24T08:00", 0, utc(2026, 10, 24, 7), "pills", "08:00")
            assertEquals(kind, listOf(other), AlarmPlan.headsUpsLeft(listOf(soon, other), listOf(tap)))
        }
        val line = Action(1, "line", "routine:r", "2026-10-24T08:00", 0, 0, "pills", "08:00", line = "l")
        assertEquals(listOf(soon, other), AlarmPlan.headsUpsLeft(listOf(soon, other), listOf(line)))
    }

    @Test
    fun aHeadsUpFiresOnceAtItsTimeAndArmsTheNextAlarm() {
        // 20 min before 08:00 on Berlin's clock: 05:40 UTC.
        val soon = headsUp(20, listOf(2026, 10, 24, 7, 40))
        val at = utc(2026, 10, 24, 5, 40)
        assertEquals(at, AlarmPlan.next(listOf(soon), berlin, 0, at - 60_000L))
        assertEquals(listOf(soon), AlarmPlan.dueHeadsUps(listOf(soon), emptyList(), berlin, at, 0, at))
        // Never again once it fired: no Re-nag.
        assertNull(AlarmPlan.next(listOf(soon), berlin, at, at + 1))
        assertEquals(emptyList<Alarm>(), AlarmPlan.dueHeadsUps(listOf(soon), emptyList(), berlin, at + 60_000L, at, at + 60_000L))
    }

    @Test
    fun aLateFiringShowsTheNearestHeadsUpAndNoneOnceTheOccurrenceRings() {
        val day = headsUp(1440, listOf(2026, 10, 23, 8, 0))
        val soon = headsUp(20, listOf(2026, 10, 24, 7, 40))
        // Armed for the day before, fired late after both.
        val armed = utc(2026, 10, 23, 6)
        val late = utc(2026, 10, 24, 5, 50)
        assertEquals(listOf(soon), AlarmPlan.dueHeadsUps(listOf(day, soon), emptyList(), berlin, armed, 0, late))
        // Later still, the Occurrence rings in that notification instead.
        val rings = utc(2026, 10, 24, 6, 5)
        assertEquals(
            emptyList<Alarm>(),
            AlarmPlan.dueHeadsUps(listOf(day, soon), listOf(nagging()), berlin, armed, 0, rings),
        )
    }

    @Test
    fun aHeadsUpInTheQuietHoursShowsWithoutSoundAndSharesItsOccurrencesNotification() {
        val soon = headsUp(20, listOf(2026, 10, 24, 7, 40)).copy(quiet = listOf(7, 0, 7, 50))
        assertTrue(AlarmPlan.silent(soon, berlin, utc(2026, 10, 24, 5, 40)))
        assertFalse(AlarmPlan.silent(soon.copy(quiet = null), berlin, utc(2026, 10, 24, 5, 40)))
        assertEquals(
            AlarmPlan.notificationId("routine:r", "2026-10-24T08:00"),
            AlarmPlan.notificationId(soon.routine, soon.occurrence),
        )
    }
}
