package io.github.paxel.oldbrainfix

import android.app.Activity
import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.TimeZone
import java.util.concurrent.CountDownLatch

class MainActivity : FlutterActivity() {
    /** The answer to "request", until the permission dialog comes back. */
    private var permissionAnswer: MethodChannel.Result? = null

    private var alarmChannel: MethodChannel? = null

    private var photoChannel: MethodChannel? = null

    /** The answers to the calendar's, the calendar mirror's and Bluetooth's "request", by request code. */
    private val contextAnswers = mutableMapOf<Int, MethodChannel.Result>()

    /** The answer to "take", until the camera app comes back. */
    private var photoAnswer: MethodChannel.Result? = null

    /** The answer to Capture's "pick", until the gallery comes back. */
    private var galleryAnswer: MethodChannel.Result? = null

    /** The answer to the file picker's "pick" (#267), until it comes back. */
    private var filesAnswer: MethodChannel.Result? = null

    /** The answer to the Profile's "pick", until the picture picker comes back. */
    private var pictureAnswer: MethodChannel.Result? = null

    private var voiceChannel: MethodChannel? = null

    private var captureChannel: MethodChannel? = null
    private var shortcutsChannel: MethodChannel? = null

    /** The microphone and the player for voice Notes. */
    private val voice by lazy { Voice(this) }

    /** The answer to the microphone's "request", until the dialog comes back. */
    private var microphoneAnswer: MethodChannel.Result? = null

    private var speechChannel: MethodChannel? = null

    /** Whisper and its model for the Transcripts of voice Notes. */
    private val speech by lazy { Speech(this) }

    /** The answer to the speech model's "pick", until the file picker comes back. */
    private var modelAnswer: MethodChannel.Result? = null

    /** RustO and its bundled models for the Photo Texts of photos. */
    private val ocr by lazy { Ocr(this) }

    private var syncChannel: MethodChannel? = null

    /** The answer to the shared folder's "pickTree", until the picker comes back. */
    private var folderAnswer: MethodChannel.Result? = null

    /** The answer to the Import's "pickZip", until the file picker comes back. */
    private var zipAnswer: MethodChannel.Result? = null

    private var bundleChannel: MethodChannel? = null

    /** The answer to the bundle's "pick", until the file picker comes back. */
    private var bundleAnswer: MethodChannel.Result? = null

    /** The answer to the alarm sound's "pickSound", until the sound picker comes back. */
    private var soundAnswer: MethodChannel.Result? = null

    /** The answer to a sound of one's own's "pick" (obf-1258), until the file picker comes back. */
    private var ringSoundAnswer: MethodChannel.Result? = null

    /** Whether the microphone records a sound of one's own (obf-1258). */
    private var ringRecording = false

    /** A recording of a sound of one's own that stopped by itself, for "stop" to take. */
    private var ringRecorded: Voice.Stopped? = null

    /** Stops the recording of a sound of one's own at [RingSounds.RECORD_MS]. */
    private val ringRecordLimit = Runnable {
        if (ringRecording) {
            ringRecorded = voice.stop()
            recordingEnded()
        }
    }

    private val ringRecordHandler by lazy { Handler(mainLooper) }

    /** The answer to the bundle's "share", until the user is back from the share chooser. */
    private var shareAnswer: MethodChannel.Result? = null

    /** Whether the app went out of sight since the share chooser was opened. */
    private var shareLeft = false

    /** Paired hosts on the network while the app shows, told to the app as they come. */
    private val discovery by lazy {
        Discovery(this) { found -> syncChannel?.invokeMethod("found", found.toMap()) }
    }

    /** This Device's own paired host on the network, while the app hosts. */
    private val advertiser by lazy { Advertiser(this) }

    /** The periodic sync the app runs for the worker, until the app says it is over. */
    private var inAppSync: CountDownLatch? = null

    /**
     * Whether the activity was stopped since it last resumed: a tap that
     * comes then came from the background (obf-1039). onNewIntent comes
     * after onStart, before onResume, so onStart cannot tell.
     */
    private var stopped = false

    override fun onCreate(savedInstanceState: Bundle?) {
        if (intent?.getBooleanExtra(EXTRA_RING, false) == true) showOverLockScreen(true)
        if (savedInstanceState == null && intent?.getBooleanExtra(EXTRA_NUDGE, false) == true) nudgeOpened = true
        if (savedInstanceState == null && intent?.getBooleanExtra(EXTRA_CHANGES, false) == true) changesOpened = true
        if (savedInstanceState == null && intent?.getBooleanExtra(EXTRA_CATCH_UP, false) == true) catchUpOpened = true
        if (savedInstanceState == null && opensUnsorted(intent)) unsortedOpened = true
        if (savedInstanceState == null) pickOf(intent)?.let { pickOpened = it }
        if (savedInstanceState == null) occurrenceOf(intent)?.let { occurrenceOpened = it }
        if (savedInstanceState == null) tapOf(intent, cold = true)?.let { tapArrived = it }
        if (savedInstanceState == null) {
            CaptureModes.of(intent?.action, intent?.flags ?: 0)?.let { captureRequested = it }
        }
        super.onCreate(savedInstanceState)
    }

    /**
     * The full-screen alarm, the Nudge, the Changes Nudge, the Catch-up
     * Notification, an Occurrence's notification, the Agenda widget's
     * Unsorted count or a pick on it opened the running app: the app
     * shows it.
     */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getBooleanExtra(EXTRA_NUDGE, false)) {
            nudgeOpened = true
            actionsArrived()
        }
        if (intent.getBooleanExtra(EXTRA_CHANGES, false)) {
            changesOpened = true
            actionsArrived()
        }
        if (intent.getBooleanExtra(EXTRA_CATCH_UP, false)) {
            catchUpOpened = true
            actionsArrived()
        }
        if (opensUnsorted(intent)) {
            unsortedOpened = true
            actionsArrived()
        }
        pickOf(intent)?.let {
            pickOpened = it
            actionsArrived()
        }
        occurrenceOf(intent)?.let {
            occurrenceOpened = it
            actionsArrived()
        }
        tapOf(intent, cold = false)?.let {
            tapArrived = it
            actionsArrived()
        }
        // Something was shared in while the app runs: it takes it now.
        if (intent.getBooleanExtra(EXTRA_SHARED, false)) {
            photoChannel?.invokeMethod("shared", null)
        }
        // A bundle was opened with the running app: it imports it now.
        if (intent.getBooleanExtra(EXTRA_BUNDLE, false)) {
            bundleChannel?.invokeMethod("opened", null)
        }
        // A shortcut, tile or widget asked for Capture while the app runs.
        CaptureModes.of(intent.action, intent.flags)?.let {
            captureRequested = it
            captureChannel?.invokeMethod("requested", null)
        }
        // A Tally's shortcut asked for its entry page while the app runs
        // (#284); which one, TallyEntryActivity told already.
        if (intent.action == TallyShortcuts.ACTION && tallyRequested != null) {
            shortcutsChannel?.invokeMethod("requested", null)
        }
        // A place widget asked for its place while the app runs
        // (obf-1329); which one, PlaceTapActivity told already.
        if (intent.action == PlaceWidget.ACTION && placeRequested != null) actionsArrived()
        if (!intent.getBooleanExtra(EXTRA_RING, false)) return
        showOverLockScreen(true)
        actionsArrived()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        active = this
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LOCATION_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "granted" -> result.success(Location.granted(this))
                    "request" -> request(result)
                    "current" -> Location.current(this) { result.success(it) }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CONTEXT_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "granted" -> result.success(
                        when (call.arguments) {
                            "calendar" -> Calendar.granted(this)
                            "bluetooth" -> Bluetooth.granted(this)
                            else -> false
                        },
                    )
                    "request" -> requestContext(call.arguments as String?, result)
                    "calendar" -> inBackground(result) { Calendar.current(this) }
                    "bluetooth" -> Bluetooth.current(this) { result.success(it) }
                    else -> result.notImplemented()
                }
            }
        photoChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PHOTO_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> takePhoto(result)
                    "pick" -> pickPhotos(result)
                    "paste" -> paste(result)
                    "shared" -> inBackground(result) {
                        // Pages printed to the app wait in its files,
                        // also through a restart (#293).
                        Shares.keepPrinted(this@MainActivity)
                        Shares.take()
                    }
                    "save" -> {
                        val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                        inBackground(result) {
                            PhotoOut.save(
                                this@MainActivity,
                                args["path"] as? String ?: "",
                                args["name"] as? String ?: "",
                                args["type"] as? String ?: "image/jpeg",
                            )
                        }
                    }
                    "copy" -> {
                        val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                        result.success(
                            PhotoOut.copy(
                                this@MainActivity,
                                args["path"] as? String ?: "",
                                args["type"] as? String ?: "image/jpeg",
                            ),
                        )
                    }
                    "copyHtml" -> {
                        val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                        result.success(
                            Clipboards.putHtml(
                                this@MainActivity,
                                args["text"] as? String ?: "",
                                args["html"] as? String ?: "",
                            ),
                        )
                    }
                    "html" -> result.success(Clipboards.html(this@MainActivity))
                    else -> result.notImplemented()
                }
            }
        }
        voiceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, VOICE_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "granted" -> result.success(Voice.granted(this@MainActivity))
                    "request" -> requestMicrophone(result)
                    "start" -> result.success(VoiceStart.run(voice::start, ::recordingStarted))
                    "stop" -> {
                        recordingEnded()
                        val stopped = voice.stop() ?: return@setMethodCallHandler result.success(null)
                        inBackground(result) {
                            stopped.file.readBytes()
                                .takeIf { stopped.clean || Voice.complete(it) }
                                .also { stopped.file.delete() }
                        }
                    }
                    "level" -> result.success(voice.level())
                    "play" -> result.success(
                        voice.play(call.arguments as ByteArray) {
                            voiceChannel?.invokeMethod("played", null)
                        },
                    )
                    "stopPlaying" -> {
                        voice.stopPlaying()
                        result.success(true)
                    }
                    "speed" -> {
                        voice.setSpeed((call.arguments as Number).toFloat())
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // A sound of one's own for a Routine's Ring (obf-1258): a file
        // picked or a recording made, converted to what every Device
        // keeps, or refused with the reason.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, RING_SOUNDS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "allow" -> requestMicrophone(result)
                    "pick" -> pickRingSound(result)
                    "record" -> result.success(recordRingSound())
                    "stop" -> stopRingSound(result)
                    "drop" -> {
                        dropRingSound()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        speechChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SPEECH_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "supported" -> result.success(WhisperNative.loaded)
                    "modelHash" -> inBackground(result) { speech.modelHash() }
                    "onMobileData" -> result.success(speech.onMobileData())
                    "download" -> {
                        val url = call.arguments as String
                        inBackground(result) {
                            speech.download(url) { received, total ->
                                runOnUiThread {
                                    speechChannel?.invokeMethod(
                                        "progress",
                                        mapOf("received" to received, "total" to total),
                                    )
                                }
                            }
                        }
                    }
                    "pick" -> pickModel(result)
                    "cancel" -> {
                        speech.cancel()
                        result.success(null)
                    }
                    "pause" -> {
                        speech.pause()
                        result.success(null)
                    }
                    "resume" -> {
                        speech.resume()
                        result.success(null)
                    }
                    "install" -> inBackground(result) { speech.install() }
                    "discard" -> inBackground(result) {
                        speech.discard()
                        true
                    }
                    "remove" -> inBackground(result) {
                        speech.remove()
                        true
                    }
                    "transcribe" -> {
                        val request = Speech.request(call.arguments)
                        if (request == null) {
                            result.success(null)
                        } else {
                            speech.transcribe(request.bytes, request.prompts) {
                                runOnUiThread { result.success(it) }
                            }
                        }
                    }
                    "idle" -> {
                        speech.idle()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PROFILE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "deviceName" -> result.success(Profiles.defaultName(this@MainActivity))
                    "pick" -> pickPicture(result)
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PAIRING_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "readQr" -> {
                        val photo = call.arguments as? ByteArray
                            ?: return@setMethodCallHandler result.success(null)
                        inBackground(result) { Pairing.readQr(photo) }
                    }
                    "deviceName" -> result.success(Pairing.deviceName())
                    else -> result.notImplemented()
                }
            }
        syncChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SYNC_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        discovery.start()
                        result.success(null)
                    }
                    "stop" -> {
                        discovery.stop()
                        result.success(null)
                    }
                    "background" -> {
                        val args = call.arguments as? Map<*, *>
                        SyncWork.schedule(this@MainActivity, args?.get("on") == true, args?.get("folder") == true)
                        result.success(null)
                    }
                    "localNetwork" -> result.success(SyncWork.onLocalNetwork(this@MainActivity))
                    "advertise" -> {
                        val args = call.arguments as? Map<*, *>
                        val device = args?.get("device") as? String
                        val port = (args?.get("port") as? Number)?.toInt()
                        if (device != null && port != null) advertiser.start(device, port)
                        result.success(null)
                    }
                    "unadvertise" -> {
                        advertiser.stop()
                        result.success(null)
                    }
                    "finished" -> {
                        inAppSync?.countDown()
                        inAppSync = null
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FolderChannel.CHANNEL)
            .setMethodCallHandler { call, result ->
                when {
                    call.method == "pickTree" ->
                        pickFolder(result, (call.arguments as? Map<*, *>)?.get("start") as? String)
                    call.method == "pickZip" -> pickZip(result)
                    !FolderChannel.handle(this, call, result) -> result.notImplemented()
                }
            }
        bundleChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BUNDLE_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                when (call.method) {
                    "exportPath" -> result.success(
                        Bundles.exportPath(this@MainActivity, args["name"] as? String ?: ""),
                    )
                    "share" -> shareBundle(
                        result,
                        args["path"] as? String ?: "",
                        args["type"] as? String ?: "application/octet-stream",
                    )
                    "shareText" -> shareWith(
                        result,
                        Bundles.textChooser(
                            this@MainActivity,
                            args["text"] as? String ?: "",
                            args["html"] as? String,
                            (args["paths"] as? List<*>).orEmpty().map { it as? String ?: "" },
                            (args["types"] as? List<*>).orEmpty().map { it as? String ?: "" },
                            args["mailTo"] as? String,
                            args["subject"] as? String,
                        ),
                    )
                    "pick" -> pickBundle(result, Bundles.startOf(args["from"] as? String))
                    "take" -> result.success(Bundles.take())
                    "print" -> result.success(
                        Printing.print(
                            this@MainActivity,
                            args["path"] as? String ?: "",
                            args["name"] as? String ?: "",
                        ),
                    )
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILES_CHANNEL)
            .setMethodCallHandler { call, result ->
                val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                when (call.method) {
                    "pick" -> pickFiles(result)
                    "open" -> result.success(
                        Files.open(this, args["path"] as? String ?: "", args["type"] as? String ?: ""),
                    )
                    "pdfPages" -> inBackground(result) { Files.pdfPages(call.arguments as? String ?: "") }
                    "pdfPage" -> inBackground(result) {
                        Files.pdfPage(args["path"] as? String ?: "", (args["index"] as? Number)?.toInt() ?: -1)
                    }
                    "pdfLayout" -> inBackground(result) { Files.pdfLayout(call.arguments as? String ?: "") }
                    "pdfRender" -> inBackground(result) {
                        Files.pdfRender(
                            args["path"] as? String ?: "",
                            (args["index"] as? Number)?.toInt() ?: -1,
                            (args["width"] as? Number)?.toInt() ?: 0,
                        )
                    }
                    else -> result.notImplemented()
                }
            }
        // Print to Old Brain Fix (#293): whether the print service is on,
        // asked again each time Settings shows, and Android's print
        // settings, where the user turns it on.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PRINT_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "state" -> result.success(PrintIn.state(this).name.lowercase())
                    "openSettings" -> result.success(PrintIn.openSettings(this))
                    else -> result.notImplemented()
                }
            }
        // Filling Logins into other apps (obf-1197): whether the app is
        // Android's Autofill service, Android's screen to make it so, and
        // before Android 14 turning it off (obf-1215).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LoginFill.CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "state" -> result.success(LoginFill.state(this))
                    "openSettings" -> result.success(LoginFill.openSettings(this))
                    "turnOff" -> result.success(LoginFill.turnOff(this))
                    else -> result.notImplemented()
                }
            }
        // The phone as a passkey provider (obf-1198): whether Android
        // has providers, whether the app's is on (obf-1215), and its
        // screen that turns it on and off.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PasskeyProvider.CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "available" -> result.success(PasskeyProvider.usable(Build.VERSION.SDK_INT))
                    "state" -> result.success(PasskeyProvider.state(this))
                    "openSettings" -> result.success(PasskeyProvider.openSettings(this))
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, OCR_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "supported" -> result.success(OcrNative.loaded)
                    "read" -> ocr.read(call.arguments as ByteArray) {
                        runOnUiThread { result.success(it) }
                    }
                    "idle" -> {
                        ocr.idle()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CALENDAR_CHANNEL)
            .setMethodCallHandler { call, result ->
                val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                when (call.method) {
                    "mirrorGranted" -> result.success(CalendarMirror.granted(this))
                    "mirrorRequest" -> requestMirror(result)
                    "zone" -> result.success(TimeZone.getDefault().id)
                    "calendars" -> inBackground(result) { CalendarMirror.calendars(this) }
                    "readCalendars" -> inBackground(result) { Appointments.calendars(this) }
                    "appointments" -> inBackground(result) {
                        Appointments.between(
                            this,
                            from = (args["from"] as Number).toLong(),
                            until = (args["until"] as Number).toLong(),
                            calendarIds = (args["calendars"] as List<*>).map { it as String },
                        )
                    }
                    "marked" -> inBackground(result) {
                        CalendarMirror.marked(this, (args["calendar"] as String).toLong())
                    }
                    "apply" -> inBackground(result) {
                        CalendarMirror.apply(
                            this,
                            calendarId = (args["calendar"] as String).toLong(),
                            creates = (args["create"] as List<*>).map { it as Map<*, *> },
                            updates = (args["update"] as List<*>).map { it as Map<*, *> },
                            deletes = (args["delete"] as List<*>).map { it as String },
                            minutes = (args["minutes"] as Number).toInt(),
                        )
                    }
                    "insert" -> result.success(
                        CalendarInsert.open(
                            this,
                            CalendarInsert.of(
                                title = args["title"] as String,
                                description = args["description"] as String? ?: "",
                                start = args["start"] as String?,
                                rule = args["rule"] as String?,
                                minutes = (args["minutes"] as Number).toInt(),
                                zone = TimeZone.getDefault(),
                            ),
                        ),
                    )
                    "share" -> result.success(
                        FileShare.share(
                            this,
                            args["name"] as String,
                            args["bytes"] as ByteArray,
                            args["type"] as String,
                        ),
                    )
                    else -> result.notImplemented()
                }
            }
        // People in and out of the phone's contacts (obf-1242), each
        // permission asked when it is used.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CONTACTS_CHANNEL)
            .setMethodCallHandler { call, result ->
                val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                when (call.method) {
                    "allowRead" -> requestContacts(Contacts.READ, REQUEST_CONTACTS_READ, result)
                    "allowWrite" -> requestContacts(Contacts.WRITE, REQUEST_CONTACTS_WRITE, result)
                    "list" -> inBackground(result) { Contacts.list(this) }
                    "read" -> inBackground(result) {
                        Contacts.read(this, (args["ids"] as? List<*>).orEmpty().filterIsInstance<String>())
                    }
                    "write" -> inBackground(result) {
                        Contacts.write(this, (args["people"] as? List<*>).orEmpty().filterIsInstance<Map<*, *>>())
                    }
                    else -> result.notImplemented()
                }
            }
        // Why the process died last time, as Android 11+ remembers it: a
        // battery saver's kill is not a crash and gets no report.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, EXIT_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "lastExit") result.success(lastExit()) else result.notImplemented()
            }
        // What Send feedback says of this phone (#214).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DEVICE_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "facts") result.success(deviceFacts()) else result.notImplemented()
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LOCK_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "available" -> result.success(Biometrics.available(this))
                    "authenticate" -> {
                        val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                        Biometrics.authenticate(this, args["title"] as String? ?: "") { result.success(it) }
                    }
                    else -> result.notImplemented()
                }
            }
        // The API key of Ask's provider, for this phone only (obf-1192).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, Secrets.CHANNEL)
            .setMethodCallHandler { call, result ->
                val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                val name = args["name"] as? String ?: ""
                if (!Secrets.validName(name)) return@setMethodCallHandler result.success(null)
                when (call.method) {
                    "read" -> inBackground(result) { Secrets.read(this, name) }
                    "write" -> inBackground(result) { Secrets.write(this, name, args["value"] as? String) }
                    else -> result.notImplemented()
                }
            }
        captureChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CAPTURE_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> {
                        result.success(captureRequested)
                        captureRequested = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
        shortcutsChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHORTCUTS_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "pinTally" -> {
                        val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                        val note = args["note"] as? String
                        if (note.isNullOrEmpty()) {
                            result.success(false)
                        } else {
                            result.success(TallyShortcuts.pin(this@MainActivity, note, args["label"] as? String ?: ""))
                        }
                    }
                    "take" -> {
                        result.success(tallyRequested)
                        tallyRequested = null
                    }
                    // The entry page a shortcut opened closed: back to the
                    // home screen, the app kept as it was behind it.
                    "leave" -> {
                        moveTaskToBack(true)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        alarmChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ALARM_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "nudgeOpened" -> {
                        result.success(nudgeOpened)
                        nudgeOpened = false
                    }
                    "changesOpened" -> {
                        result.success(changesOpened)
                        changesOpened = false
                    }
                    "catchUpOpened" -> {
                        result.success(catchUpOpened)
                        catchUpOpened = false
                    }
                    "unsortedOpened" -> {
                        result.success(unsortedOpened)
                        unsortedOpened = false
                    }
                    "pickOpened" -> {
                        result.success(pickOpened)
                        pickOpened = null
                    }
                    "placeOpened" -> {
                        result.success(placeRequested)
                        placeRequested = null
                    }
                    "occurrenceOpened" -> {
                        result.success(occurrenceOpened)
                        occurrenceOpened = null
                    }
                    "tapArrived" -> {
                        result.success(tapArrived)
                        tapArrived = null
                    }
                    "request" -> {
                        Permissions.request(this@MainActivity, call.arguments as String)
                        result.success(null)
                    }
                    "pickSound" -> {
                        val args = call.arguments as Map<*, *>
                        pickSound(result, args["current"] as String?, args["title"] as String)
                    }
                    else -> if (!AlarmChannel.handle(this@MainActivity, call, result)) result.notImplemented()
                }
            }
        }
    }

    /**
     * Opens the share chooser for the file at [path]; the answer comes
     * once the user is back: "taken" when an app was picked, "dismissed"
     * when the chooser was left, "none" when nothing can take it.
     */
    private fun shareBundle(result: MethodChannel.Result, path: String, type: String) =
        shareWith(result, Bundles.chooser(this, path, type))

    /**
     * Opens the share [chooser], answering as [shareBundle] does; "none"
     * when there is no chooser.
     */
    private fun shareWith(result: MethodChannel.Result, chooser: Intent?) {
        if (chooser == null) return result.success("none")
        try {
            startActivity(chooser)
        } catch (_: ActivityNotFoundException) {
            return result.success("none")
        }
        shareAnswer?.success("dismissed")
        shareAnswer = result
        shareLeft = false
    }

    override fun onPause() {
        super.onPause()
        if (shareAnswer != null) shareLeft = true
    }

    override fun onStop() {
        super.onStop()
        stopped = true
    }

    override fun onResume() {
        super.onResume()
        stopped = false
        if (!shareLeft) return
        val answer = shareAnswer ?: return
        shareAnswer = null
        shareLeft = false
        // The chooser tells of the app picked by a broadcast, which may
        // come just after the app is back.
        window.decorView.postDelayed(
            { answer.success(if (Bundles.chosen) "taken" else "dismissed") },
            SHARE_SETTLE_MS,
        )
    }

    override fun onDestroy() {
        shareAnswer?.success(if (Bundles.chosen) "taken" else "dismissed")
        shareAnswer = null
        if (active === this) active = null
        recordingEnded()
        ringRecordHandler.removeCallbacks(ringRecordLimit)
        ringRecorded?.file?.delete()
        voice.release()
        speech.release()
        ocr.release()
        discovery.stop()
        advertiser.stop()
        inAppSync?.countDown()
        inAppSync = null
        super.onDestroy()
    }

    /**
     * Opens the Device's camera app to take a photo into [cameraFile]
     * through our FileProvider. Not the CAMERA permission: the camera app
     * takes the photo, and declaring it would make this intent need it.
     */
    private fun takePhoto(result: MethodChannel.Result) {
        val file = Photos.cameraFile(this).apply { delete() }
        val uri = FileProvider.getUriForFile(this, "$packageName.photos", file)
        val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE)
            .putExtra(MediaStore.EXTRA_OUTPUT, uri)
            .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        intent.clipData = ClipData.newRawUri("", uri)
        try {
            startActivityForResult(intent, REQUEST_PHOTO)
        } catch (_: ActivityNotFoundException) {
            return result.success(null)
        }
        photoAnswer?.success(null)
        photoAnswer = result
    }

    /**
     * Reads the clipboard for Paste in Capture, only when it was tapped:
     * its text and its pictures, made into photos as the gallery's are.
     * The clip is read here, while the app has the focus; its pictures
     * are read and decoded off the main thread.
     */
    private fun paste(result: MethodChannel.Result) {
        val clip = runCatching { getSystemService(ClipboardManager::class.java)?.primaryClip }
            .getOrNull()
        val items = clip?.let { (0 until it.itemCount).map(it::getItemAt) }.orEmpty()
        inBackground(result) {
            val (text, pictures) = Clipboards.taken(
                items.map { item ->
                    val type = item.uri?.let { runCatching { contentResolver.getType(it) }.getOrNull() }
                    Clipboards.Item(item.text, item.uri, type)
                },
            )
            mapOf(
                "text" to text,
                "photos" to pictures.mapNotNull { uri ->
                    Photos.normalize { contentResolver.openInputStream(uri) }
                },
            )
        }
    }

    /**
     * Opens the system's picture picker for Capture, several pictures at
     * once, which needs no storage permission; they come back as photos
     * are kept, upright and without metadata, in [onActivityResult].
     */
    private fun pickPhotos(result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_GET_CONTENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("image/*")
            .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_GALLERY)
        } catch (_: ActivityNotFoundException) {
            return result.success(emptyList<ByteArray>())
        }
        galleryAnswer?.success(emptyList<ByteArray>())
        galleryAnswer = result
    }

    /**
     * Opens the system's file picker for Attachments (#267), several files
     * of any kind at once, which needs no storage permission; they come
     * back copied with their names and types in [onActivityResult].
     */
    private fun pickFiles(result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*")
            .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_FILES)
        } catch (_: ActivityNotFoundException) {
            return result.success(emptyList<Map<String, String?>>())
        }
        filesAnswer?.success(emptyList<Map<String, String?>>())
        filesAnswer = result
    }

    /**
     * Opens the system's file picker for a sound file (obf-1258), which
     * needs no storage permission; it comes back converted in
     * [onActivityResult].
     */
    private fun pickRingSound(result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("audio/*")
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_RING_SOUND)
        } catch (_: ActivityNotFoundException) {
            return result.success(null)
        }
        ringSoundAnswer?.success(null)
        ringSoundAnswer = result
    }

    /**
     * Records a sound of one's own with the voice Notes' recorder, which
     * stops by itself at [RingSounds.RECORD_MS]; whether it records. A
     * voice Note recording keeps the microphone.
     */
    private fun recordRingSound(): Boolean {
        if (ringRecording || voice.recording) return false
        dropRingSound()
        val started = VoiceStart.run(voice::start, ::recordingStarted)
        if (!started) return false
        ringRecording = true
        ringRecordHandler.postDelayed(ringRecordLimit, RingSounds.RECORD_MS)
        return true
    }

    /** Ends the recording of a sound of one's own and answers it converted, cut at [RingSounds.RECORD_MS]. */
    private fun stopRingSound(result: MethodChannel.Result) {
        ringRecordHandler.removeCallbacks(ringRecordLimit)
        if (!ringRecording) return result.success(null)
        ringRecording = false
        val stopped = ringRecorded ?: voice.stop()
        ringRecorded = null
        recordingEnded()
        if (stopped == null) return result.success(RingSounds.answer(RingSounds.Converted.NoSound, null))
        val work = File(cacheDir, RingSounds.DIR)
        inBackground(result) {
            try {
                val whole = stopped.clean || Voice.complete(stopped.file.readBytes())
                val converted = if (whole) {
                    RingSounds.convert(work, RingSounds.RECORD_MS) { it.setDataSource(stopped.file.path) }
                } else {
                    RingSounds.Converted.NoSound
                }
                RingSounds.answer(converted, null)
            } finally {
                stopped.file.delete()
            }
        }
    }

    /** Ends the recording of a sound of one's own without keeping it. */
    private fun dropRingSound() {
        ringRecordHandler.removeCallbacks(ringRecordLimit)
        if (ringRecording) {
            ringRecording = false
            voice.stop()?.file?.delete()
            recordingEnded()
        }
        ringRecorded?.file?.delete()
        ringRecorded = null
    }

    /**
     * Lets the user pick a speech model file of their own with the
     * system's file picker, which needs no storage permission, and copies
     * it to the side; answers its SHA-256, or null when none was picked.
     */
    private fun pickModel(result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*")
        try {
            startActivityForResult(intent, REQUEST_MODEL)
        } catch (_: ActivityNotFoundException) {
            return result.success(null)
        }
        modelAnswer?.success(null)
        modelAnswer = result
    }

    /**
     * Opens the system's picture picker for the Profile picture, which
     * needs no storage permission; the picture comes back as photos are
     * kept, upright and without metadata, in [onActivityResult].
     */
    private fun pickPicture(result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_GET_CONTENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("image/*")
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_PICTURE)
        } catch (_: ActivityNotFoundException) {
            return result.success(null)
        }
        pictureAnswer?.success(null)
        pictureAnswer = result
    }

    /**
     * Opens the system's sound picker for the alarm sound (#102), with
     * ringtones, alarm and notification sounds, the app's own as its
     * default, and no silence; the answer comes in [onActivityResult].
     */
    private fun pickSound(result: MethodChannel.Result, current: String?, title: String) {
        val own = Uri.parse(SoundChannel.ownSound(this))
        val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALL)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_DEFAULT_URI, own)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, current?.let(Uri::parse) ?: own)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, title)
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_SOUND)
        } catch (_: ActivityNotFoundException) {
            return result.success(null)
        }
        soundAnswer?.success(null)
        soundAnswer = result
    }

    /**
     * Opens the system's file picker for a bundle to import, at the document
     * [start] where there is one (Android 8 and later); the answer comes in
     * [onActivityResult].
     */
    private fun pickBundle(result: MethodChannel.Result, start: String?) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*")
        if (start != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            intent.putExtra(DocumentsContract.EXTRA_INITIAL_URI, Uri.parse(start))
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_BUNDLE)
        } catch (_: ActivityNotFoundException) {
            return result.success(null)
        }
        bundleAnswer?.success(null)
        bundleAnswer = result
    }

    /**
     * Opens the system's folder picker for the shared folder or the Backup
     * folder, at the tree [start] where there is one (Android 8 and later),
     * as after a restore, whose grants Android does not bring back
     * (obf-1169); the answer comes in [onActivityResult].
     */
    private fun pickFolder(result: MethodChannel.Result, start: String?) {
        folderAnswer?.success(null)
        folderAnswer = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
        )
        if (start != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                // The picker starts at a document: the tree's own.
                val tree = Uri.parse(start)
                val document = DocumentsContract.buildDocumentUriUsingTree(
                    tree,
                    DocumentsContract.getTreeDocumentId(tree),
                )
                intent.putExtra(DocumentsContract.EXTRA_INITIAL_URI, document)
            } catch (_: IllegalArgumentException) {
                // No tree: the picker opens where it likes.
            }
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_FOLDER)
        } catch (_: ActivityNotFoundException) {
            folderAnswer = null
            result.success(null)
        }
    }

    /**
     * Opens the system's file picker for a zip to import, such as a
     * Google Takeout export; the answer comes in [onActivityResult]. Its
     * grant lasts while the app runs, none is kept.
     */
    private fun pickZip(result: MethodChannel.Result) {
        zipAnswer?.success(null)
        zipAnswer = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/zip")
            // Some providers name a zip by an older type.
            .putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf("application/zip", "application/x-zip-compressed", "application/x-zip"),
            )
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_ZIP)
        } catch (_: ActivityNotFoundException) {
            zipAnswer = null
            result.success(null)
        }
    }

    @Deprecated("The Flutter activity has no Activity Result API.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_FOLDER) {
            val answer = folderAnswer ?: return
            folderAnswer = null
            val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri != null) {
                try {
                    // Kept across restarts, for the background sync too.
                    contentResolver.takePersistableUriPermission(
                        uri,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                    )
                } catch (_: SecurityException) {
                    // A provider granting nothing persistable: the folder
                    // works while the app runs.
                }
            }
            return answer.success(uri?.toString())
        }
        if (requestCode == REQUEST_ZIP) {
            val answer = zipAnswer ?: return
            zipAnswer = null
            val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
            return answer.success(uri?.toString())
        }
        if (requestCode == REQUEST_BUNDLE) {
            val answer = bundleAnswer ?: return
            bundleAnswer = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) return answer.success(null)
            return inBackground(answer) { Bundles.copy(this, uri) }
        }
        if (requestCode == REQUEST_RING_SOUND) {
            val answer = ringSoundAnswer ?: return
            ringSoundAnswer = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) return answer.success(null)
            val work = File(cacheDir, RingSounds.DIR)
            return inBackground(answer) {
                val name = Files.nameOf(this, uri)
                val converted = RingSounds.convert(work, null) { it.setDataSource(this, uri, null) }
                RingSounds.answer(converted, name)
            }
        }
        if (requestCode == REQUEST_SOUND) {
            val answer = soundAnswer ?: return
            soundAnswer = null
            val picked = if (resultCode == Activity.RESULT_OK && data != null) {
                @Suppress("DEPRECATION")
                data.getParcelableExtra<Uri>(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)?.toString()
            } else {
                null
            }
            return answer.success(SoundChannel.picked(picked, SoundChannel.ownSound(this)))
        }
        if (requestCode == REQUEST_PICTURE) {
            val answer = pictureAnswer ?: return
            pictureAnswer = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) return answer.success(null)
            return inBackground(answer) { Photos.normalize { contentResolver.openInputStream(uri) } }
        }
        if (requestCode == REQUEST_GALLERY) {
            val answer = galleryAnswer
            galleryAnswer = null
            val clips = data?.clipData
            val uris = Photos.picked(
                resultCode == Activity.RESULT_OK,
                clips?.let { (0 until it.itemCount).mapNotNull { i -> it.getItemAt(i).uri } },
                data?.data,
            )
            if (answer == null) {
                // The app was gone while the gallery was open: the
                // pictures still reach a Note, through Capture like a share.
                if (uris.isNotEmpty()) {
                    Thread {
                        Shares.keepPicked(this, uris)
                        runOnUiThread { photoChannel?.invokeMethod("shared", null) }
                    }.start()
                }
                return
            }
            if (uris.isEmpty()) return answer.success(emptyList<ByteArray>())
            return inBackground(answer) {
                uris.mapNotNull { uri -> Photos.normalize { contentResolver.openInputStream(uri) } }
            }
        }
        if (requestCode == REQUEST_FILES) {
            val answer = filesAnswer
            filesAnswer = null
            val clips = data?.clipData
            val uris = Photos.picked(
                resultCode == Activity.RESULT_OK,
                clips?.let { (0 until it.itemCount).mapNotNull { i -> it.getItemAt(i).uri } },
                data?.data,
            )
            if (answer == null) {
                // The app was gone while the picker was open: the files
                // still reach a Note, through Capture like a share.
                if (uris.isNotEmpty()) {
                    Thread {
                        Shares.keepPickedFiles(this, uris)
                        runOnUiThread { photoChannel?.invokeMethod("shared", null) }
                    }.start()
                }
                return
            }
            if (uris.isEmpty()) return answer.success(emptyList<Map<String, String?>>())
            return inBackground(answer) { Files.handed(Files.copy(this, uris)) }
        }
        if (requestCode == REQUEST_MODEL) {
            val answer = modelAnswer ?: return
            modelAnswer = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) return answer.success(null)
            return inBackground(answer) { speech.takeIn { contentResolver.openInputStream(uri) } }
        }
        if (requestCode != REQUEST_PHOTO) return
        val file = Photos.cameraFile(this)
        val answer = photoAnswer
        photoAnswer = null
        if (answer == null) {
            // The app was gone while the camera was open: the photo
            // still reaches a Note, through Capture like a share.
            if (resultCode == Activity.RESULT_OK && file.length() > 0L) {
                Shares.keepPhoto(this, file)
                photoChannel?.invokeMethod("shared", null)
            }
            return
        }
        if (resultCode != Activity.RESULT_OK || file.length() == 0L) {
            file.delete()
            return answer.success(null)
        }
        inBackground(answer) { Photos.normalize { file.inputStream() }.also { file.delete() } }
    }

    /** Answers [result] with what [work] makes, off the main thread. */
    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        Thread {
            val value = runCatching(work).getOrNull()
            runOnUiThread { result.success(value) }
        }.start()
    }

    private fun request(result: MethodChannel.Result) {
        if (Location.granted(this)) return result.success(true)
        permissionAnswer?.success(false)
        permissionAnswer = result
        requestPermissions(Location.permissions, REQUEST_LOCATION)
    }

    /** Asks for the microphone; answers whether it is allowed now. */
    private fun requestMicrophone(result: MethodChannel.Result) {
        if (Voice.granted(this)) return result.success(true)
        microphoneAnswer?.success(false)
        microphoneAnswer = result
        requestPermissions(arrayOf(Voice.permission), REQUEST_MICROPHONE)
    }

    /** Asks for the calendar or Bluetooth [kind]; answers whether it is allowed now. */
    private fun requestContext(kind: String?, result: MethodChannel.Result) {
        val (code, permission, granted) = when (kind) {
            "calendar" -> Triple(REQUEST_CALENDAR, Calendar.permission, Calendar.granted(this))
            "bluetooth" -> Triple(REQUEST_BLUETOOTH, Bluetooth.permission, Bluetooth.granted(this))
            else -> return result.success(false)
        }
        if (granted || permission == null) return result.success(granted)
        contextAnswers.remove(code)?.success(false)
        contextAnswers[code] = result
        requestPermissions(arrayOf(permission), code)
    }

    /** Asks for the contacts [permission] (obf-1242); answers whether it is allowed now. */
    private fun requestContacts(permission: String, code: Int, result: MethodChannel.Result) {
        if (Contacts.granted(this, permission)) return result.success(true)
        contextAnswers.remove(code)?.success(false)
        contextAnswers[code] = result
        requestPermissions(arrayOf(permission), code)
    }

    /** Asks to read and write calendars for the mirror; answers whether both are allowed now. */
    private fun requestMirror(result: MethodChannel.Result) {
        if (CalendarMirror.granted(this)) return result.success(true)
        contextAnswers.remove(REQUEST_CALENDAR_MIRROR)?.success(false)
        contextAnswers[REQUEST_CALENDAR_MIRROR] = result
        requestPermissions(CalendarMirror.permissions, REQUEST_CALENDAR_MIRROR)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        when (requestCode) {
            REQUEST_CALENDAR -> contextAnswers.remove(requestCode)?.success(Calendar.granted(this))
            REQUEST_BLUETOOTH -> contextAnswers.remove(requestCode)?.success(Bluetooth.granted(this))
            REQUEST_CALENDAR_MIRROR -> contextAnswers.remove(requestCode)?.success(CalendarMirror.granted(this))
            REQUEST_CONTACTS_READ -> contextAnswers.remove(requestCode)?.success(Contacts.granted(this, Contacts.READ))
            REQUEST_CONTACTS_WRITE -> contextAnswers.remove(requestCode)?.success(Contacts.granted(this, Contacts.WRITE))
            REQUEST_MICROPHONE -> {
                microphoneAnswer?.success(Voice.granted(this))
                microphoneAnswer = null
            }
        }
        if (requestCode != REQUEST_LOCATION) return
        val answer = permissionAnswer ?: return
        permissionAnswer = null
        answer.success(Location.granted(this))
    }

    /**
     * A recording started (#350): the screen stays on while it runs. Locked
     * or left anyway, the app ends and keeps it (#368).
     */
    private fun recordingStarted() {
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    /** The recording ended or went: the screen times out again. */
    private fun recordingEnded() {
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    /**
     * Shows the app over the lock screen and wakes the screen, only while
     * a full-screen alarm rings: the Notes stay behind the lock otherwise.
     */
    private fun showOverLockScreen(on: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(on)
            setTurnScreenOn(on)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (on) window.addFlags(flags) else window.clearFlags(flags)
        }
    }

    /**
     * Whether [intent] is the Agenda widget's Unsorted count, not a
     * reopening from the recent apps with it.
     */
    /**
     * The newest exit record of this app: the reason in a word, whether
     * the app was on screen, when, and the system's own description.
     * Null before Android 11 or when the system holds no record.
     */
    private fun lastExit(): Map<String, Any?>? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        return try {
            val manager = getSystemService(ACTIVITY_SERVICE) as ActivityManager
            val info = manager.getHistoricalProcessExitReasons(packageName, 0, 1)
                .firstOrNull() ?: return null
            val reason = when (info.reason) {
                ApplicationExitInfo.REASON_CRASH -> "crash"
                ApplicationExitInfo.REASON_CRASH_NATIVE -> "native"
                ApplicationExitInfo.REASON_ANR -> "anr"
                ApplicationExitInfo.REASON_LOW_MEMORY -> "low_memory"
                else -> "other"
            }
            mapOf(
                "reason" to reason,
                "foreground" to
                    (info.importance <= ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND),
                "timestamp" to info.timestamp,
                "description" to (info.description ?: ""),
            )
        } catch (_: Exception) {
            null
        }
    }

    /**
     * The system, the device and the app that installed this one, for
     * Send feedback (#214): the installer's package name, null when none
     * is recorded, as for an APK installed by hand; `installerKnown` is
     * false when the system would not say.
     */
    private fun deviceFacts(): Map<String, Any?> {
        var known = true
        val installer = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                packageManager.getInstallSourceInfo(packageName).installingPackageName
            } else {
                @Suppress("DEPRECATION")
                packageManager.getInstallerPackageName(packageName)
            }
        } catch (_: Exception) {
            known = false
            null
        }
        return mapOf(
            "installer" to installer,
            "installerKnown" to known,
            "release" to Build.VERSION.RELEASE,
            "sdk" to Build.VERSION.SDK_INT,
            "manufacturer" to Build.MANUFACTURER,
            "model" to Build.MODEL,
        )
    }

    /**
     * The pick a tap on the Agenda widget opens the entry form of (#209),
     * as the app reads it; null for any other intent, or one brought
     * back from the recent apps.
     */
    private fun pickOf(intent: Intent?): Map<String, String>? {
        if (intent == null || intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        val session = intent.getStringExtra(EXTRA_PICK_SESSION) ?: return null
        val occurrence = intent.getStringExtra(EXTRA_PICK_OCCURRENCE) ?: return null
        val note = intent.getStringExtra(EXTRA_PICK_NOTE) ?: return null
        return mapOf("session" to session, "occurrence" to occurrence, "note" to note)
    }

    /** The Occurrence whose notification was tapped (#270), as the app reads it, or null. */
    private fun occurrenceOf(intent: Intent?): Map<String, String>? = intent?.let {
        OccurrenceOpen.of({ key -> it.getStringExtra(key) }, it.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0)
    }

    /** The notification tap behind [intent] for the trace of the taps (obf-1039), or null. */
    private fun tapOf(intent: Intent?, cold: Boolean): Map<String, Any>? {
        if (intent == null) return null
        val kind = NotificationTaps.kindOf(
            { key -> intent.getBooleanExtra(key, false) },
            { key -> intent.getStringExtra(key) },
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0,
        ) ?: return null
        return NotificationTaps.arrival(kind, NotificationTaps.from(cold, stopped), System.currentTimeMillis())
    }

    private fun opensUnsorted(intent: Intent?): Boolean =
        intent?.getBooleanExtra(EXTRA_UNSORTED, false) == true &&
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0

    companion object {
        private const val LOCATION_CHANNEL = "io.github.paxel.oldbrainfix/location"
        private const val ALARM_CHANNEL = "io.github.paxel.oldbrainfix/alarms"
        private const val PHOTO_CHANNEL = "io.github.paxel.oldbrainfix/photos"
        private const val CONTEXT_CHANNEL = "io.github.paxel.oldbrainfix/context"
        private const val VOICE_CHANNEL = "io.github.paxel.oldbrainfix/voice"
        private const val RING_SOUNDS_CHANNEL = "io.github.paxel.oldbrainfix/ringSounds"
        private const val CAPTURE_CHANNEL = "io.github.paxel.oldbrainfix/capture"
        private const val SHORTCUTS_CHANNEL = "io.github.paxel.oldbrainfix/shortcuts"
        private const val SPEECH_CHANNEL = "io.github.paxel.oldbrainfix/speech"
        private const val OCR_CHANNEL = "io.github.paxel.oldbrainfix/ocr"
        private const val FILES_CHANNEL = "io.github.paxel.oldbrainfix/files"
        private const val PRINT_CHANNEL = "io.github.paxel.oldbrainfix/print"
        private const val CALENDAR_CHANNEL = "io.github.paxel.oldbrainfix/calendar"
        private const val CONTACTS_CHANNEL = "io.github.paxel.oldbrainfix/contacts"
        private const val LOCK_CHANNEL = "io.github.paxel.oldbrainfix/lock"
        private const val EXIT_CHANNEL = "io.github.paxel.oldbrainfix/exit"
        private const val DEVICE_CHANNEL = "io.github.paxel.oldbrainfix/device"
        private const val PAIRING_CHANNEL = "io.github.paxel.oldbrainfix/pairing"
        const val SYNC_CHANNEL = "io.github.paxel.oldbrainfix/sync"
        private const val BUNDLE_CHANNEL = "io.github.paxel.oldbrainfix/bundle"
        private const val PROFILE_CHANNEL = "io.github.paxel.oldbrainfix/profile"
        private const val REQUEST_LOCATION = 1
        // Not 2: Permissions.REQUEST_NOTIFICATIONS.
        private const val REQUEST_PHOTO = 3
        private const val REQUEST_MODEL = 4
        private const val REQUEST_FOLDER = 5
        private const val REQUEST_BUNDLE = 6
        private const val REQUEST_PICTURE = 7
        private const val REQUEST_GALLERY = 8
        private const val REQUEST_FILES = 16
        private const val REQUEST_CONTACTS_READ = 17
        private const val REQUEST_CONTACTS_WRITE = 18
        private const val REQUEST_CALENDAR = 10
        private const val REQUEST_BLUETOOTH = 11
        private const val REQUEST_MICROPHONE = 12
        private const val REQUEST_CALENDAR_MIRROR = 13
        private const val REQUEST_SOUND = 14
        private const val REQUEST_ZIP = 15
        private const val REQUEST_RING_SOUND = 19
        private var active: MainActivity? = null

        /** Marks the launch from the full-screen alarm's notification. */
        const val EXTRA_RING = "oldbrainfix.ring"

        /** Marks the launch from the Nudge's notification. */
        const val EXTRA_NUDGE = "oldbrainfix.nudge"

        /** Marks the launch from the Changes Nudge's notification. */
        const val EXTRA_CHANGES = "oldbrainfix.changes"

        /** Marks the launch from the Catch-up Notification (obf-1039). */
        const val EXTRA_CATCH_UP = "oldbrainfix.catchUp"

        /** How long the app waits, back from the share chooser, for it to tell of the app picked. */
        private const val SHARE_SETTLE_MS = 500L

        /** Marks the launch from the Agenda widget's Unsorted count. */
        const val EXTRA_UNSORTED = "oldbrainfix.unsorted"

        /** The Session, Occurrence and Tally of a pick tapped on the Agenda widget (#209). */
        const val EXTRA_PICK_SESSION = "oldbrainfix.pick.session"
        const val EXTRA_PICK_OCCURRENCE = "oldbrainfix.pick.occurrence"
        const val EXTRA_PICK_NOTE = "oldbrainfix.pick.note"

        /** Marks the launch by a share from another app ([ShareActivity]). */
        const val EXTRA_SHARED = "oldbrainfix.shared"

        /** Marks the launch by a bundle another app opened with this one ([BundleActivity]). */
        const val EXTRA_BUNDLE = "oldbrainfix.bundle"

        /** The Nudge was tapped and the app has not shown the Nudge screen yet. */
        private var nudgeOpened = false

        /** The Changes Nudge was tapped and the app has not sent the changes yet. */
        private var changesOpened = false

        /** The Catch-up Notification was tapped and the app has not shown the Agenda yet. */
        private var catchUpOpened = false

        /** The Agenda widget's Unsorted count was tapped and the app has not shown the list yet. */
        private var unsortedOpened = false

        /** The pick tapped on the Agenda widget whose entry form the app has not opened yet. */
        private var pickOpened: Map<String, String>? = null

        /** The Occurrence whose notification was tapped and which the app has not shown yet. */
        private var occurrenceOpened: Map<String, String>? = null

        /** The last notification tap the app has not noted in its trace yet (obf-1039). */
        private var tapArrived: Map<String, Any>? = null

        /** The capture screen an entry point asked for and the app has not opened yet. */
        private var captureRequested: String? = null

        /** The Tally whose shortcut was tapped and whose entry page the app has not opened yet (#284). */
        private var tallyRequested: String? = null

        /**
         * A Tally's shortcut asked for the entry page of the Tally of
         * [note]: only [TallyEntryActivity] tells, in the app's own
         * process, so no other app's intent opens one.
         */
        fun tallyAsked(note: String) {
            tallyRequested = note
        }

        /** The place a place widget's tap asked for and the app has not opened yet (obf-1329). */
        private var placeRequested: Map<String, String>? = null

        /**
         * A place widget asked for the place [id], whose link is of
         * [kind], "note" or "area": only [PlaceTapActivity] tells, in the
         * app's own process, so no other app's intent opens one.
         */
        fun placeAsked(kind: String, id: String) {
            placeRequested = mapOf("kind" to kind, "id" to id)
        }

        /**
         * The full-screen alarm stopped: the app no longer shows over the
         * lock screen, and a running app closes the alarm screen.
         */
        fun ringStopped() {
            val activity = active ?: return
            activity.runOnUiThread { activity.showOverLockScreen(false) }
            actionsArrived()
        }

        /**
         * The periodic sync came due: a running app syncs itself, with
         * its own store, and out of sight hosts for a while too. The
         * latch opens when the app says it is over; null when there was
         * no app to tell.
         */
        fun syncInApp(): CountDownLatch? {
            val activity = active ?: return null
            val over = CountDownLatch(1)
            activity.runOnUiThread {
                // One at a time: an earlier one still waiting is over.
                activity.inAppSync?.countDown()
                val channel = activity.syncChannel
                if (channel == null) {
                    over.countDown()
                    return@runOnUiThread
                }
                activity.inAppSync = over
                channel.invokeMethod("wanted", null)
            }
            return over
        }

        /**
         * Tells a running app that a notification was tapped, or a
         * full-screen alarm started or stopped, so it looks again now.
         */
        fun actionsArrived() {
            val activity = active ?: return
            activity.runOnUiThread { activity.alarmChannel?.invokeMethod("actions", null) }
        }
    }
}
