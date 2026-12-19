package io.github.paxel.oldbrainfix

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element

/**
 * The manifest's "open with" filters: a Profile card file (#144) and a
 * Pack (#164) come in as a bundle or a Sent Item does, and no card link
 * opens the app. Clear-text traffic is off, the one exported receiver
 * hears only the system's broadcasts (#235), and a Tally's shortcut lands
 * where no other app reaches (#284). The print service only the system
 * binds, in the app's own process (#293). A recording runs under no
 * microphone foreground service, which Google Play would ask to declare
 * (#368). The Autofill service only the system binds, and its unlock no
 * other app starts (obf-1197). The passkey provider only the system
 * binds, from Android 14 on, and its Activity no other app starts
 * (obf-1198).
 */
class ManifestTest {
    private val android = "http://schemas.android.com/apk/res/android"

    private val manifest = DocumentBuilderFactory.newInstance()
        .apply { isNamespaceAware = true }
        .newDocumentBuilder()
        .parse(File("src/main/AndroidManifest.xml"))

    private fun elements(parent: Element, name: String): List<Element> {
        val nodes = parent.getElementsByTagName(name)
        return (0 until nodes.length).map { nodes.item(it) as Element }
    }

    private fun activity(name: String): Element =
        elements(manifest.documentElement, "activity").single { it.getAttributeNS(android, "name") == name }

    private fun dataOf(parent: Element, attribute: String): List<String> =
        elements(parent, "data").map { it.getAttributeNS(android, attribute) }.filter { it.isNotEmpty() }

    @Test
    fun aCardFileOpensWithTheAppAsBundlesAndSentItemsDo() {
        val types = dataOf(activity(".BundleActivity"), "mimeType")
        assertTrue(types.contains("application/vnd.oldbrainfix.card"))
        assertTrue(types.contains("application/vnd.oldbrainfix.item"))
        assertTrue(types.contains("application/vnd.oldbrainfix.sync"))
        // Messengers often hand a file over without its own type.
        assertTrue(types.contains("application/octet-stream"))
    }

    @Test
    fun anyFileCanBeSharedToTheAppForAnAttachment() {
        val share = activity(".ShareActivity")
        val filters = elements(share, "intent-filter")
        for (action in listOf("android.intent.action.SEND", "android.intent.action.SEND_MULTIPLE")) {
            val filter = filters.single { f ->
                elements(f, "action").any { it.getAttributeNS(android, "name") == action }
            }
            assertEquals(listOf("*/*"), dataOf(filter, "mimeType"))
        }
    }

    @Test
    fun aPackOpensWithTheAppAsACardFileDoes() {
        val types = dataOf(activity(".BundleActivity"), "mimeType")
        assertTrue(types.contains("application/vnd.oldbrainfix.pack"))
    }

    @Test
    fun anAxtFileOpensWithTheAppAsAPackDoes() {
        val types = dataOf(activity(".BundleActivity"), "mimeType")
        assertTrue(types.contains("application/vnd.axt"))
        // Messengers that keep no type hand it over as some file.
        assertTrue(types.contains("application/octet-stream"))
    }

    @Test
    fun theAgendaWidgetsTapsLandOnAnActivityNoOtherAppStarts() {
        val tap = activity(".AgendaTapActivity")
        assertEquals("false", tap.getAttributeNS(android, "exported"))
        assertEquals("true", tap.getAttributeNS(android, "excludeFromRecents"))
        assertEquals("true", tap.getAttributeNS(android, "noHistory"))
        assertEquals("@android:style/Theme.NoDisplay", tap.getAttributeNS(android, "theme"))
        assertTrue(elements(tap, "intent-filter").isEmpty())
        val service = elements(manifest.documentElement, "service")
            .single { it.getAttributeNS(android, "name") == ".AgendaWidgetService" }
        assertEquals("false", service.getAttributeNS(android, "exported"))
        assertEquals("android.permission.BIND_REMOTEVIEWS", service.getAttributeNS(android, "permission"))
    }

    @Test
    fun aTallysShortcutLandsOnAnActivityNoOtherAppStarts() {
        val entry = activity(".TallyEntryActivity")
        assertEquals("false", entry.getAttributeNS(android, "exported"))
        assertEquals("true", entry.getAttributeNS(android, "excludeFromRecents"))
        assertEquals("true", entry.getAttributeNS(android, "noHistory"))
        assertEquals("@android:style/Theme.NoDisplay", entry.getAttributeNS(android, "theme"))
        assertTrue(elements(entry, "intent-filter").isEmpty())
    }

    @Test
    fun noCardLinkOpensTheApp() {
        val paths = dataOf(manifest.documentElement, "path") +
            dataOf(manifest.documentElement, "pathPrefix") +
            dataOf(manifest.documentElement, "pathPattern")
        assertFalse(paths.any { it.startsWith("/oldbrainfix/p") })
        assertFalse(dataOf(manifest.documentElement, "host").contains("paxel.github.io"))
        assertTrue(elements(manifest.documentElement, "activity").none { it.getAttributeNS(android, "name") == ".CardActivity" })
    }

    @Test
    fun clearTextTrafficIsOffOnEveryAndroidVersion() {
        val application = elements(manifest.documentElement, "application").single()
        assertEquals("false", application.getAttributeNS(android, "usesCleartextTraffic"))
    }

    @Test
    fun aPlaceWidgetsTapLandsOnAnActivityNoOtherAppStartsAndItsPickerOnlyTheLauncher() {
        // obf-1329: the tap tells MainActivity in the app's own process.
        val tap = activity(".PlaceTapActivity")
        assertEquals("false", tap.getAttributeNS(android, "exported"))
        assertEquals("true", tap.getAttributeNS(android, "noHistory"))
        assertEquals("@android:style/Theme.NoDisplay", tap.getAttributeNS(android, "theme"))
        assertTrue(elements(tap, "intent-filter").isEmpty())
        // The launcher starts the picker as the widget is placed.
        val pick = activity(".PlaceWidgetConfigure")
        val actions = elements(pick, "action").map { it.getAttributeNS(android, "name") }
        assertEquals(listOf("android.appwidget.action.APPWIDGET_CONFIGURE"), actions)
        val widget = File("src/main/res/xml/widget_place.xml").readText()
        assertTrue(widget.contains("android:configure=\"io.github.paxel.oldbrainfix.PlaceWidgetConfigure\""))
    }

    @Test
    fun theOnlyExportedReceiverListensForTheRearmBroadcasts() {
        val exported = elements(manifest.documentElement, "receiver")
            .filter { it.getAttributeNS(android, "exported") != "false" }
        assertEquals(listOf(".RearmReceiver"), exported.map { it.getAttributeNS(android, "name") })
        val actions = elements(exported.single(), "action").map { it.getAttributeNS(android, "name") }.toSet()
        assertEquals(RearmActions.all, actions)
    }

    @Test
    fun thePrintServiceIsBoundOnlyByTheSystemInTheAppsOwnProcess() {
        val service = elements(manifest.documentElement, "service")
            .single { it.getAttributeNS(android, "name") == ".PrintInService" }
        assertEquals("android.permission.BIND_PRINT_SERVICE", service.getAttributeNS(android, "permission"))
        // The shares wait in MainActivity's process.
        assertEquals("", service.getAttributeNS(android, "process"))
        val actions = elements(service, "action").map { it.getAttributeNS(android, "name") }
        assertEquals(listOf("android.printservice.PrintService"), actions)
        val meta = elements(service, "meta-data").single()
        assertEquals("android.printservice", meta.getAttributeNS(android, "name"))
        assertEquals("@xml/print_service", meta.getAttributeNS(android, "resource"))
        assertTrue(File("src/main/res/xml/print_service.xml").isFile)
    }

    @Test
    fun theAutofillServiceIsBoundOnlyByTheSystemAndItsUnlockStartsFromNoOtherApp() {
        val service = elements(manifest.documentElement, "service")
            .single { it.getAttributeNS(android, "name") == ".LoginFillService" }
        assertEquals("android.permission.BIND_AUTOFILL_SERVICE", service.getAttributeNS(android, "permission"))
        val actions = elements(service, "action").map { it.getAttributeNS(android, "name") }
        assertEquals(listOf("android.service.autofill.AutofillService"), actions)
        val meta = elements(service, "meta-data").single()
        assertEquals("android.autofill", meta.getAttributeNS(android, "name"))
        assertEquals("@xml/autofill_service", meta.getAttributeNS(android, "resource"))
        assertTrue(File("src/main/res/xml/autofill_service.xml").isFile)
        val unlock = activity(".LoginFillActivity")
        assertEquals("false", unlock.getAttributeNS(android, "exported"))
        assertEquals("true", unlock.getAttributeNS(android, "excludeFromRecents"))
        // The PIN screen stops it a while; it must still be there to answer.
        assertEquals("", unlock.getAttributeNS(android, "noHistory"))
        assertTrue(elements(unlock, "intent-filter").isEmpty())
        // Android's Save leads here (obf-1263): started by the service alone.
        val save = activity(".LoginSaveActivity")
        assertEquals("false", save.getAttributeNS(android, "exported"))
        assertEquals("true", save.getAttributeNS(android, "excludeFromRecents"))
        assertTrue(elements(save, "intent-filter").isEmpty())
    }

    @Test
    fun thePasskeyProviderIsBoundOnlyByTheSystemFromAndroid14AndItsActivityStartsFromNoOtherApp() {
        val service = elements(manifest.documentElement, "service")
            .single { it.getAttributeNS(android, "name") == ".PasskeyProviderService" }
        assertEquals("android.permission.BIND_CREDENTIAL_PROVIDER_SERVICE", service.getAttributeNS(android, "permission"))
        assertEquals("@bool/passkey_provider", service.getAttributeNS(android, "enabled"))
        val actions = elements(service, "action").map { it.getAttributeNS(android, "name") }
        assertEquals(listOf("android.service.credentials.CredentialProviderService"), actions)
        val meta = elements(service, "meta-data").single()
        assertEquals("android.credentials.provider", meta.getAttributeNS(android, "name"))
        assertEquals("@xml/provider", meta.getAttributeNS(android, "resource"))
        val provider = File("src/main/res/xml/provider.xml").readText()
        assertTrue(provider.contains("\"androidx.credentials.TYPE_PUBLIC_KEY_CREDENTIAL\""))
        // Off before Android 14, on from it.
        assertTrue(File("src/main/res/values/bools.xml").readText().contains(">false</bool>"))
        assertTrue(File("src/main/res/values-v34/bools.xml").readText().contains(">true</bool>"))
        val unlock = activity(".PasskeyActivity")
        assertEquals("false", unlock.getAttributeNS(android, "exported"))
        assertEquals("true", unlock.getAttributeNS(android, "excludeFromRecents"))
        assertEquals("@android:style/Theme.Translucent.NoTitleBar", unlock.getAttributeNS(android, "theme"))
        // The PIN screen stops it a while; it must still be there to answer.
        assertEquals("", unlock.getAttributeNS(android, "noHistory"))
        assertTrue(elements(unlock, "intent-filter").isEmpty())
    }

    @Test
    fun aRecordingRunsUnderNoMicrophoneService() {
        val services = elements(manifest.documentElement, "service")
        assertTrue(services.none { it.getAttributeNS(android, "foregroundServiceType").contains("microphone") })
        assertTrue(services.none { it.getAttributeNS(android, "name") == ".RecordingService" })
        val permissions = elements(manifest.documentElement, "uses-permission")
            .map { it.getAttributeNS(android, "name") }
        assertFalse(permissions.contains("android.permission.FOREGROUND_SERVICE_MICROPHONE"))
        assertTrue(permissions.contains("android.permission.RECORD_AUDIO"))
    }
}
