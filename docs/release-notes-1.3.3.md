# Release notes 1.3.3

Paste source for the Google Play Console and App Store Connect: the release's What's new (the tag pipeline reads the `play_notes_en` and `play_notes_de` blocks, and the apps bundle them as the in-app "What's new in 1.3.3" Note), tester notes and both store listings. The changes themselves are in [CHANGELOG.md](../CHANGELOG.md) and, for 1.3.2, [OLDER_CHANGES.md](../OLDER_CHANGES.md).

## Summary

Version 1.3.3. Live: 1.3.1 on Google Play and on the App Store; 1.3.2 was tagged but is live on neither. So every text here describes the `## [1.3.2]` section of `OLDER_CHANGES.md` and the `## [1.3.3]` section of the changelog against 1.3.1. From 1.3.2: app names explained in plain words in the guide (obf-1411); the site's start pages (obf-1410) and the Linux tray fix (obf-1414) are in no store text. From 1.3.3: a way back in after a forgotten App Lock PIN (obf-1427); one emoji as a symbol (obf-1426), about 200 symbols (obf-1424) and 36 colours (obf-1425) for Areas; Pictograms (obf-1422) and one meaning per symbol (obf-1423); a wide Note or PDF turned sideways (obf-1420); two versions side by side (obf-1421); Ask's changes accepted or rejected under its answer (obf-1418) and its two named choices (obf-1419). The D-Bus fix for Linux (obf-1428) is in no store text. The website's guide (obf-1415, obf-1416) is in none either; what it explains in the app's own guide is.

- [Play Kit](https://claude.ai/artifact/Ds5iewxVwTLoPwAWFbpWiJ)
- [App Store Kit](https://claude.ai/artifact/PvZUte3cRrwyoHg2feLj1T)

<!-- store-kit
live_play: 1.3.1
live_appstore: 1.3.1
head: 1.3.3
sections: 1.3.2, 1.3.3
frames: 1, 3, 4, 5 and 8 drawn anew for both stores, 6 for the App Store too; 2 and 7 (and 6 on Play) reused
-->

## Play: release notes

The same text is the in-app What's new Note on every platform.

<!-- block id=play_notes_en limit=500 lang=en title="Release notes, en-US" where="Internal testing release" -->
```
Added
• Forgot the app's PIN? If you have set up backups, you can choose a new one.
• Use any emoji as the symbol of an Area.
• Large symbols with small text on every button, if you like.
• Turn a wide table or PDF sideways.
Changed
• Accept or reject each change the AI suggests, right under its answer.
• Compare old and new text side by side.
• 200 symbols and 36 colours for Areas.
• Clearer symbols on buttons.
• The guide uses plain words.
• PIN asked before your Notes go to a new device.
```

<!-- block id=play_notes_de limit=500 lang=de title="Versionshinweise, de-DE" where="Internal testing release" -->
```
Neu
• PIN vergessen? Hast du Sicherungen eingerichtet, kannst du eine neue festlegen.
• Jedes Emoji als Symbol eines Bereichs.
• Auf Wunsch große Symbole mit kleinem Text.
• Breite Tabellen und PDFs quer ansehen.
Geändert
• Im KI-Chat Vorschläge für deine Notizen annehmen oder ablehnen.
• Alten und neuen Text nebeneinander sehen.
• 200 Symbole und 36 Farben für Bereiche.
• Klarere Symbole auf Knöpfen.
• Einfachere Anleitung.
• Mit PIN fragt die App danach, bevor du ein neues Gerät verbindest.
```

## App Store: What's New

<!-- block id=appstore_whatsnew_en limit=4000 lang=en title="What's New, English" where="Version information" -->
```
If you forget the PIN that locks the app, you are no longer locked out. If you have set up backups, encrypted copies of your Notes, you can choose a new PIN, and your Notes stay as they are. You need the password you gave your backups, or the recovery sheet: a page with a long code that the app lets you print or save for emergencies. The app reminds you to set up backups when you choose a PIN.

If you use a PIN, the app now also asks for it before all your Notes go to a new phone or computer, and before you choose someone who can open your backups after your death.

Your Areas, the groups you sort your Notes into, are easier to tell apart. Choose from about 200 symbols and 36 colours, or type any emoji and use it as the symbol.

If you find pictures easier than words, you can switch the whole app to large symbols with small text underneath. The symbols themselves are clearer too: each one now means the same thing everywhere.

When you ask the AI to change something in your Notes, you see each suggested change right under its answer and accept or reject it. You also choose whether it may suggest changes at all or only read your Notes. Old and new text can stand side by side, also for earlier versions of a Note.

A wide table, a piece of code or a PDF can be turned sideways with one tap, however you hold the phone.

The guide inside the app is rewritten in plain words for people who are new to it.
```

<!-- block id=appstore_whatsnew_de limit=4000 lang=de title="Neue Funktionen, Deutsch" where="Version information" -->
```
Eine vergessene PIN sperrt dich nicht mehr für immer aus. Hast du Sicherungen eingerichtet, also verschlüsselte Kopien deiner Notizen, kannst du eine neue PIN festlegen, und deine Notizen bleiben unverändert. Dafür brauchst du das Passwort deiner Sicherungen oder das Wiederherstellungsblatt: eine Seite mit einem langen Code, die du in der App für den Notfall ausdrucken oder speichern kannst. Wenn du eine PIN festlegst, erinnert dich die App daran, Sicherungen einzurichten.

Wenn du eine PIN benutzt, fragt die App jetzt auch danach, bevor alle deine Notizen auf ein neues Handy oder einen Computer übertragen werden und bevor du jemanden einträgst, der nach deinem Tod auf deine Sicherungen zugreifen darf.

Deine Bereiche, also die Gruppen, in die du deine Notizen einsortierst, lassen sich leichter unterscheiden. Wähle aus etwa 200 Symbolen und 36 Farben oder gib ein beliebiges Emoji ein und verwende es als Symbol.

Wenn dir Bilder leichter fallen als Wörter, stellst du die ganze App auf große Symbole mit kleinem Text darunter um. Auch die Symbole selbst sind klarer: Jedes bedeutet jetzt überall dasselbe.

Wenn du die KI bittest, etwas an deinen Notizen zu ändern, siehst du jeden Änderungsvorschlag direkt unter ihrer Antwort und nimmst ihn an oder lehnst ihn ab. Du legst auch fest, ob sie überhaupt Änderungen vorschlagen oder deine Notizen nur lesen darf. Die alte und die neue Fassung kannst du nebeneinander ansehen, auch bei früheren Fassungen einer Notiz.

Breite Tabellen, Programmcode und PDFs drehst du mit einem Tipp quer, egal wie du das Handy hältst.

Die Anleitung in der App ist neu geschrieben, in einfachen Worten, auch für alle, die die App gerade erst kennenlernen.
```

## Tester notes

<!-- block id=tester_notes limit=4000 lang=en title="What to test" where="TestFlight test information · Play internal track" -->
```
What to test
• Forgotten PIN: set up Backups and App Lock, lock the app, tap Forgot PIN?. The passphrase, the typed recovery key and a photo of the Recovery Sheet each lead to a new PIN. A wrong one says so. Without Backups the page only explains.
• Warning: with a PIN and no Backups, Settings, Privacy shows a line under App Lock with Set up Backups.
• Guard: with a PIN set, printing or sharing the Recovery Sheet, naming a Legacy Contact, syncing with a code and sending a bundle ask for the PIN first.
• Emoji: open the ⋮ of an Area, pick its look, type one emoji in Your own emoji. It shows wherever the Area shows. Two emoji or a letter are refused.
• Pictograms: Settings, Look, Pictograms. Look through every page for cut-off text, also with Fat fingers.
• Sideways: open a Note with a table, and a PDF; the button at the top turns the page and back.
• Ask: choose May change Notes, ask for a change. Inspect, Accept and Reject stand under the answer; Side by side shows both versions.
Known
• With Pictograms and Fat fingers both on, a small phone held sideways leaves little room for Ask's answers; they scroll.
```

## Play: listing

The text in `fastlane/metadata/android/`, verbatim. Changed only through an accepted edit below.

<!-- block id=play_title limit=30 lang=en title="Title" where="Main store listing" -->
```
Old Brain Fix
```

<!-- block id=play_short_en limit=80 lang=en title="Short description, en-US" where="Main store listing" -->
```
Notes, reminders and routines for things you do every day. No account needed.
```

<!-- block id=play_short_de limit=80 lang=de title="Kurzbeschreibung, de-DE" where="Main store listing" -->
```
Notizen, Erinnerungen und Routinen für alles, was du täglich tust. Ohne Konto.
```

<!-- block id=play_full_en limit=4000 lang=en title="Full description, en-US" where="Main store listing · b i u br count" -->
```
Old Brain Fix: notes, reminders and routines for Android, iPhone, Linux, Windows and macOS. Your data, the same everywhere. No account. Everything stays on your devices.

<b>Capture</b>
• Text, photo and voice Notes, kept in seconds
• Always at hand: from the Dashboard, widgets, Quick Settings tiles, app shortcuts or a hardware button
• Can be added as a printer, to free data from apps that will not share it
• Mail as Notes: set up an email account just for the app, enter it in the app and forward important mail to it. The app fetches it and turns each mail into a Note.
• Stores meta information with each Note: date, source, place and connected Bluetooth devices
• Speech to text on the device: downloads the Whisper speech model from a trusted source onto your device. Your audio stays on the device.
• Text in photos is recognised automatically, on the device
• All text is searchable
• Supports many file formats for text recognition

<b>Organising</b>
• Everything lands in Unsorted first and speaks up at intervals until it is filed. Nothing gets forgotten.
• Sort your Notes into Areas and Topics. Mark them with tags.
• Notes can be edited, merged, deleted and moved
• A Note can be more: a Checklist, a Shopping List whose items come back by themselves after a while, a Tally for counting, with charts, a Person with contact details, or an Account, a household book for the money you spend and receive
• Sessions for sport or practice: at each set time, the app picks a few exercises from your list
• Format text as in a document: headings, lists, tables, boxes to tick and links that open other Notes
• A home-screen widget opens an Area, a Topic or a Note with one tap

<b>Routines and Reminders</b>
• Reminders for once, Routines for everything that comes back: daily, weekly or several times a day. With a heads-up beforehand if you like.
• Alarms to the minute, also on the lock screen and after a restart
• Persistent: an alarm comes back every 10 minutes until you tap Done or Snooze; optionally as a full-screen alarm with sound
• The Agenda shows what is due today, what you missed and what is still unsorted. It is also a widget.
• Each Routine shows how often you did it and how long your streak runs
• Put Routines and Reminders into your calendar, or export them as an ICS file

<b>Sync and sharing</b>
• Phone and computer sync directly over your own Wi-Fi, encrypted and without a cloud. You pair them once by QR code.
• Or end-to-end encrypted through a folder such as Syncthing or Nextcloud, or as a file sent with any app
• Share a single Area, such as "Family", with another person. All other Areas stay private.
• Your Profile: your name and picture on what you share
• Send someone a Note with its Reminders. They decide whether to accept it.
• Hand on copies of Notes or whole Areas as a Pack; AXT files, an open format, for other apps

<b>Privacy and security</b>
• No account, no server, no analytics, no advertising
• Online only for sync, the speech model, your mailbox and Ask, questions to an AI; your question and the Notes it reads go to the provider you enter
• App Lock (PIN, fingerprint) and Area Locks; capture and alarms still work
• Logins: the app keeps passwords, one-time codes and, from Android 14, passkeys, and fills them in apps and the browser.
• Encrypted Backups into a folder of your choice, weekly if you like, with a Recovery Sheet to print for emergencies. Android's backup to Google can store only the encrypted file.
• Legacy Contacts: people you trust open your Backups with their printed Legacy Sheet, should something happen to you
• Free and open source (Apache-2.0 or MIT): anyone can check what the app does

<b>Other</b>
• English and German; light and dark theme; text in three sizes; large symbols if you like
```

<!-- block id=play_full_de limit=4000 lang=de title="Vollständige Beschreibung, de-DE" where="Main store listing · b i u br count" -->
```
Old Brain Fix: Notizen, Erinnerungen und Routinen für Android, iPhone, Linux, Windows und macOS. Deine Daten überall gleich. Ohne Konto. Alles bleibt auf deinen Geräten.

<b>Erfassen</b>
• Text-, Foto- und Sprachnotizen, in Sekunden festgehalten
• Schnell zur Hand: über die Startseite, Widgets, Schnelleinstellungen, App-Verknüpfungen oder eine Hardwaretaste
• Kann als Drucker registriert werden, um Daten aus Apps zu befreien, die nichts teilen wollen
• Mails als Notizen: Lege ein E-Mail-Konto nur für die App an, trage es in der App ein und leite wichtige Mails dorthin weiter. Die App holt sie ab und macht aus jeder Mail eine Notiz.
• Speichert Metainformationen zur Notiz: Datum, Quelle, Ort und verbundene Bluetooth-Geräte
• Sprache zu Text auf dem Gerät: Lädt das Whisper-Sprachmodell aus einer verlässlichen Quelle auf dein Gerät. Dein Audio bleibt auf dem Gerät.
• Text aus Fotos wird automatisch auf dem Gerät erkannt
• Alle Texte sind durchsuchbar
• Unterstützt viele Dateiformate für die Texterkennung

<b>Ordnen</b>
• Alles landet zuerst in „Unsortiert“ und meldet sich regelmäßig, bis es eingeordnet ist. Nichts wird vergessen.
• Sortiere deine Notizen in Bereiche und Themen. Markiere sie mit #Wörtern.
• Notizen lassen sich bearbeiten, zusammenführen, löschen und verschieben
• Eine Notiz kann mehr sein: Checkliste, Einkaufsliste mit wiederkehrenden Einträgen, Strichliste zum Zählen mit Diagrammen, Person mit Kontaktdaten oder Konto als Haushaltsbuch
• Einheiten fürs Training: Jedes Mal wählt die App ein paar Übungen aus deiner Liste aus
• Formatiere wie in einem Dokument: Überschriften, Listen, Tabellen, Kästchen zum Abhaken und Links auf andere Notizen
• Ein Widget auf dem Startbildschirm öffnet einen Bereich, ein Thema oder eine Notiz mit einem Tipp

<b>Routinen und Erinnerungen</b>
• Erinnerungen für einmal, Routinen für alles, was wiederkehrt: täglich, wöchentlich oder mehrmals am Tag. Auf Wunsch mit einer Vorwarnung.
• Minutengenaue Alarme, auch auf dem Sperrbildschirm und nach einem Neustart
• Hartnäckig: Ein Alarm kommt alle 10 Minuten wieder, bis du Erledigt oder Später tippst; auf Wunsch als Vollbild-Alarm mit Ton
• Die Agenda zeigt, was heute ansteht, was du verpasst hast und was noch unsortiert ist, auch als Widget
• Jede Routine zeigt, wie oft du sie geschafft hast und wie lange deine Serie läuft
• Routinen und Erinnerungen in deinen Kalender oder als ICS-Datei

<b>Abgleich und Teilen</b>
• Telefon und Computer gleichen sich direkt im eigenen WLAN ab, verschlüsselt und ohne Cloud. Gekoppelt wird einmal per QR-Code.
• Oder Ende-zu-Ende-verschlüsselt über einen Ordner wie Syncthing oder Nextcloud, oder als Datei über jede App
• Teile einen einzelnen Bereich, etwa „Familie“, mit einer anderen Person. Alle anderen Bereiche bleiben privat.
• Dein Profil: Name und Bild an dem, was du teilst
• Schick einer Person eine Notiz samt ihren Erinnerungen. Sie entscheidet, ob sie sie annimmt.
• Kopien von Notizen oder ganzen Bereichen als Paket weitergeben; AXT-Dateien, ein offenes Format, für andere Apps

<b>Datenschutz und Sicherheit</b>
• Kein Konto, kein Server, keine Analyse, keine Werbung
• Online nur für Abgleich, Sprachmodell, dein Mail-Postfach und Fragen an eine KI; dabei gehen Frage und gelesene Notizen an den Anbieter, den du einträgst
• App-Sperre (PIN, Fingerabdruck) und Bereichssperren; Notieren und Alarme gehen trotzdem
• Zugänge: Passwörter, Einmalcodes und ab Android 14 Passkeys, mit Autofill in Apps und Browser
• Verschlüsselte Sicherungen in einen Ordner deiner Wahl, auf Wunsch wöchentlich, mit Wiederherstellungsblatt zum Ausdrucken; bei Google auf Wunsch nur die verschlüsselte Datei
• Nachlasskontakte öffnen deine Sicherungen mit ihrem gedruckten Nachlassblatt, falls dir etwas zustößt
• Kostenlos und quelloffen (Apache-2.0 oder MIT): Jeder kann nachprüfen, was die App tut

<b>Sonstiges</b>
• Deutsch und Englisch; helles und dunkles Design; Text in drei Größen; auf Wunsch große Symbole
```

<!-- block id=play_privacy_url limit=255 lang=en title="Privacy policy URL" where="Policy and programs · App content · Privacy policy" -->
```
https://paxel.github.io/oldbrainfix/en/reference/privacy-policy.html
```

## App Store: listing

The text in `fastlane/metadata/ios/`, verbatim; the submitting dispatch's `fastlane deliver` uploads the files. Changed only through an accepted edit below.

<!-- block id=appstore_name limit=30 lang=en title="Name" where="App information" -->
```
Old Brain Fix
```

<!-- block id=appstore_subtitle_en limit=30 lang=en title="Subtitle, English" where="App information" -->
```
Notes and persistent reminders
```

<!-- block id=appstore_subtitle_de limit=30 lang=de title="Untertitel, Deutsch" where="App information" -->
```
Notizen und Erinnerungen
```

<!-- block id=appstore_promo_en limit=170 lang=en title="Promotional text, English" where="Changeable without a build" -->
```
Text, photo and voice Notes, with Routines and Reminders that come back until they are Done. No account and no server: the data stays on your own Devices.
```

<!-- block id=appstore_promo_de limit=170 lang=de title="Werbetext, Deutsch" where="Changeable without a build" -->
```
Notizen als Text, Foto oder Sprache. Erinnerungen und Routinen für Tägliches kommen wieder, bis sie erledigt sind. Ohne Konto: Die Daten bleiben auf deinen Geräten.
```

<!-- block id=appstore_keywords_en limit=100 lang=en title="Keywords, English" where="Comma separated, no spaces" -->
```
notes,reminder,routine,alarm,habit,checklist,shopping list,voice note,transcribe,offline,sync,todo
```

<!-- block id=appstore_keywords_de limit=100 lang=de title="Schlüsselwörter, Deutsch" where="Comma separated, no spaces" -->
```
notizen,erinnerung,routine,alarm,wecker,gewohnheit,checkliste,einkaufsliste,sprachnotiz,offline,todo
```

<!-- block id=appstore_desc_en limit=4000 lang=en title="Description, English" where="Plain text" -->
```
Old Brain Fix: notes, reminders and routines for iPhone, iPad, Linux, Windows and macOS. Your data, the same everywhere. No account. Everything stays on your devices.

Capture
• Text, photo and voice Notes, kept in seconds
• Always at hand: from the Dashboard, the Capture widget on the home screen and the lock screen, or the Control Center controls
• Text, links and pictures shared from other apps open in Capture the next time the app opens
• Mail as Notes: set up an email account just for the app, enter it in the app and forward important mail to it. When you open the app, it fetches the mail and turns each one into a Note.
• Stores meta information with each Note: date, source, place and the car or headphones the sound plays through
• Speech to text on the device: downloads the Whisper speech model from a trusted source onto your device. Your audio stays on the device.
• Text in photos is recognised automatically, on the device
• All text is searchable
• Supports many file formats for text recognition

Organising
• Everything lands in Unsorted first and speaks up at intervals until it is filed. Nothing gets forgotten.
• Sort your Notes into Areas and Topics. Mark them with tags.
• Notes can be edited, merged, deleted and moved
• A Note can be more: a Checklist, a Shopping List whose items come back by themselves after a while, a Tally for counting, a Person with contact details, or an Account, a household book for the money you spend and receive
• Sessions for sport or practice: at each set time, the app picks a few exercises from your list
• Format text as in a document: headings, lists, tables, boxes to tick and links that open other Notes
• A home-screen widget opens an Area, a Topic or a Note with one tap

Routines and Reminders
• Reminders for once, Routines for everything that comes back: daily, weekly or several times a day. With a heads-up beforehand if you like.
• They come as time-sensitive notifications with Done and Snooze
• Persistent: a reminder comes back every 10 minutes until you tap Done or Snooze; optionally as an iPhone alarm, through silent mode
• The Agenda shows what is due today, what you missed and what is still unsorted. As a widget, you tick things off there without opening the app.
• Each Routine shows how often you did it and how long your streak runs
• The Agenda can show the appointments of your calendars. Put Routines and Reminders into a calendar, or export them as an ICS file.

Sync and sharing
• Your Devices sync directly over your own Wi-Fi while the app is open, encrypted and without a cloud. You pair them once by QR code.
• Or end-to-end encrypted through a folder in iCloud Drive or Möbius Sync, or as a file sent with any app
• Share a single Area, such as "Family", with another person. All other Areas stay private.
• Send someone a Note with its Reminders. They decide whether to accept it.
• Hand on copies of Notes or whole Areas as a Pack; AXT files, an open format, for other apps

Privacy and security
• No account, no server, no analytics, no advertising
• Online only for sync, the speech model, your mailbox and Ask, questions to an AI; your question and the Notes it reads go to the provider you enter
• App Lock (PIN, Face ID, Touch ID) and Area Locks; capture and alarms still work
• Logins: the app keeps passwords and one-time codes and takes in the password exports of other apps.
• Encrypted Backups into a folder of your choice, weekly if you like, with a Recovery Sheet to print for emergencies. The iPhone's own backup leaves the app's data out.
• Legacy Contacts: people you trust open your Backups with their printed Legacy Sheet, should something happen to you
• Free and open source (Apache-2.0 or MIT): anyone can check what the app does

Other
• English and German; light and dark theme; text in three sizes; large symbols if you like; iOS 26 or newer
```

<!-- block id=appstore_desc_de limit=4000 lang=de title="Beschreibung, Deutsch" where="Plain text" -->
```
Old Brain Fix: Notizen, Erinnerungen und Routinen für iPhone, iPad, Linux, Windows und macOS. Deine Daten überall gleich. Ohne Konto. Alles bleibt auf deinen Geräten.

Erfassen
• Text-, Foto- und Sprachnotizen, in Sekunden festgehalten
• Schnell zur Hand: Startseite, Widget „Erfassen“ auf Start- und Sperrbildschirm, Kontrollzentrum
• Aus anderen Apps geteilte Texte, Links und Bilder öffnen sich beim nächsten App-Start im Erfassen
• Mails als Notizen: Lege ein E-Mail-Konto nur für die App an, trage es in der App ein und leite wichtige Mails dorthin weiter. Beim Öffnen holt die App sie ab und macht aus jeder Mail eine Notiz.
• Speichert Metainformationen zur Notiz: Datum, Quelle, Ort und das Auto oder die Kopfhörer, über die der Ton läuft
• Sprache zu Text auf dem Gerät: Lädt das Whisper-Sprachmodell aus einer verlässlichen Quelle auf dein Gerät. Dein Audio bleibt auf dem Gerät.
• Text aus Fotos wird automatisch auf dem Gerät erkannt
• Alle Texte sind durchsuchbar
• Unterstützt viele Dateiformate für die Texterkennung

Ordnen
• Alles landet zuerst in „Unsortiert“ und meldet sich regelmäßig, bis es eingeordnet ist. Nichts wird vergessen.
• Sortiere deine Notizen in Bereiche und Themen. Markiere sie mit #Wörtern.
• Notizen lassen sich bearbeiten, zusammenführen, löschen und verschieben
• Eine Notiz kann mehr sein: Checkliste, Einkaufsliste mit wiederkehrenden Einträgen, Strichliste zum Zählen, Person mit Kontaktdaten oder Konto als Haushaltsbuch
• Einheiten fürs Training: Jedes Mal wählt die App ein paar Übungen aus deiner Liste aus
• Formatiere wie in einem Dokument: Überschriften, Listen, Tabellen, Kästchen zum Abhaken und Links auf andere Notizen
• Ein Widget auf dem Startbildschirm öffnet einen Bereich, ein Thema oder eine Notiz mit einem Tipp

Routinen und Erinnerungen
• Erinnerungen für einmal, Routinen für alles, was wiederkehrt: täglich, wöchentlich oder mehrmals am Tag. Auf Wunsch mit einer Vorwarnung.
• Sie kommen als zeitkritische Benachrichtigungen mit Erledigt und Später
• Hartnäckig: Eine Erinnerung kommt alle 10 Minuten wieder, bis du Erledigt oder Später tippst; auf Wunsch als iPhone-Alarm, auch im Stummmodus
• Die Agenda zeigt, was heute ansteht, was du verpasst hast und was noch unsortiert ist. Als Widget hakst du dort ab, ohne die App zu öffnen.
• Jede Routine zeigt, wie oft du sie geschafft hast und wie lange deine Serie läuft
• Termine deiner Kalender in der Agenda; Routinen und Erinnerungen in einen Kalender oder als ICS-Datei

Abgleich und Teilen
• Deine Geräte gleichen sich direkt im eigenen WLAN ab, solange die App offen ist, verschlüsselt und ohne Cloud. Gekoppelt wird einmal per QR-Code.
• Oder Ende-zu-Ende-verschlüsselt über einen Ordner in iCloud Drive oder Möbius Sync, oder als Datei über jede App
• Teile einen einzelnen Bereich, etwa „Familie“, mit einer anderen Person. Alle anderen Bereiche bleiben privat.
• Schick einer Person eine Notiz samt ihren Erinnerungen. Sie entscheidet, ob sie sie annimmt.
• Kopien von Notizen oder ganzen Bereichen als Paket weitergeben; AXT-Dateien, ein offenes Format, für andere Apps

Datenschutz und Sicherheit
• Kein Konto, kein Server, keine Analyse, keine Werbung
• Online nur für Abgleich, Sprachmodell, dein Mail-Postfach und Fragen an eine KI; dabei gehen Frage und gelesene Notizen an den Anbieter, den du einträgst
• App-Sperre (PIN, Face ID, Touch ID) und Bereichssperren; Notieren und Alarme gehen trotzdem
• Zugänge: Passwörter und Einmalcodes, auch aus Passwort-Exporten anderer Apps
• Verschlüsselte Sicherungen in einen Ordner deiner Wahl, auf Wunsch wöchentlich, mit Wiederherstellungsblatt zum Ausdrucken; die iPhone-Datensicherung lässt die Daten der App aus
• Nachlasskontakte öffnen deine Sicherungen mit ihrem gedruckten Nachlassblatt, falls dir etwas zustößt
• Kostenlos und quelloffen (Apache-2.0 oder MIT): Jeder kann nachprüfen, was die App tut

Sonstiges
• Deutsch und Englisch; helles und dunkles Design; Text in drei Größen; auf Wunsch große Symbole; ab iOS 26
```

<!-- block id=appstore_privacy_url_en limit=255 lang=en title="Privacy Policy URL, English" where="App Privacy · per localization" -->
```
https://paxel.github.io/oldbrainfix/en/reference/privacy-policy.html
```

<!-- block id=appstore_privacy_url_de limit=255 lang=de title="Datenschutz-URL, Deutsch" where="App Privacy · German localization" -->
```
https://paxel.github.io/oldbrainfix/de/reference/privacy-policy.html
```

## Edits

Every listing block above is the one accepted for 1.3.2 (see `docs/release-notes-1.3.2.md`), which Google Play and the App Store do not show yet, with one addition the user accepted: the last line names the large symbols. No change in 1.3.2 or 1.3.3 makes a line untrue.

<!-- edit block=play_full_en status=accepted -->
Changelog 1.3.3, Added: Pictograms, every button as a large symbol with small text (obf-1422).
```
• English and German; light and dark theme; text in three sizes
```
```
• English and German; light and dark theme; text in three sizes; large symbols if you like
```

<!-- edit block=play_full_de status=accepted -->
Changelog 1.3.3, Added: Pictograms, every button as a large symbol with small text (obf-1422).
```
• Deutsch und Englisch; helles und dunkles Design; Text in drei Größen
```
```
• Deutsch und Englisch; helles und dunkles Design; Text in drei Größen; auf Wunsch große Symbole
```

<!-- edit block=appstore_desc_en status=accepted -->
Changelog 1.3.3, Added: Pictograms, every button as a large symbol with small text (obf-1422).
```
• English and German; light and dark theme; text in three sizes; iOS 26 or newer
```
```
• English and German; light and dark theme; text in three sizes; large symbols if you like; iOS 26 or newer
```

<!-- edit block=appstore_desc_de status=accepted -->
Changelog 1.3.3, Added: Pictograms, every button as a large symbol with small text (obf-1422).
```
• Deutsch und Englisch; helles und dunkles Design; Text in drei Größen; ab iOS 26
```
```
• Deutsch und Englisch; helles und dunkles Design; Text in drei Größen; auf Wunsch große Symbole; ab iOS 26
```

## Screenshots: Play

Phone 1080 × 1920 and 10-inch tablet 1440 × 2560 per locale. Frames 1, 3, 4, 5 and 8 are drawn anew for 1.3.3 on the phone and the tablet: their buttons carry the clearer symbols (obf-1423). Frames 2, 6 and 7 are the ones drawn for 1.2.1. Feature graphic 1024 × 500, unchanged.

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `play/en-US/images/phoneScreenshots/1-agenda.png · play/de-DE/images/phoneScreenshots/1-agenda.png` | 1080 × 1920 | Agenda: its back arrow and title, the bar's icons All Routines, Month calendar, Quiet today, the Unsorted banner, today's Routines, two Frogs, the folding day headings, the "+" |
| 2 | `play/en-US/images/phoneScreenshots/2-capture.png · play/de-DE/images/phoneScreenshots/2-capture.png` | 1080 × 1920 | The quick note: its text at the top, "Remind me to sort it in" 10 min, 30 min, 1 h, and Open in the editor |
| 3 | `play/en-US/images/phoneScreenshots/3-diary.png · play/de-DE/images/phoneScreenshots/3-diary.png` | 1080 × 1920 | An Area's diary: its Topics under Topics, then its Note cards in full under Notes, the search field on its own band, added parts under tear lines |
| 4 | `play/en-US/images/phoneScreenshots/4-editor.png · play/de-DE/images/phoneScreenshots/4-editor.png` | 1080 × 1920 | Note editor: its title beside the back arrow, Undo, Redo and Find in the top bar, dated parts under tear lines, the groups at the bottom |
| 5 | `play/en-US/images/phoneScreenshots/5-fan.png · play/de-DE/images/phoneScreenshots/5-fan.png` | 1080 × 1920 | The Dashboard: the brain and Old Brain Fix in its bar, Profile at its right end, Quick (Text, Voice, Photo, Gallery, Paste, File, Editor, Reminder), Favourites, then Go to with Agenda, Areas, People, Finances, Logins, Tallies |
| 6 | `play/en-US/images/phoneScreenshots/6-alarm.png · play/de-DE/images/phoneScreenshots/6-alarm.png` | 1080 × 1920 | Alarm ring screen with Done and Snooze |
| 7 | `play/en-US/images/phoneScreenshots/7-history.png · play/de-DE/images/phoneScreenshots/7-history.png` | 1080 × 1920 | Routine history with Streak and Adherence, its title beside the back arrow |
| 8 | `play/en-US/images/phoneScreenshots/8-dark.png · play/de-DE/images/phoneScreenshots/8-dark.png` | 1080 × 1920 | Agenda in the dark theme, scrolled to tomorrow, the days after it folded with their counts |

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `play/en-US/images/tenInchScreenshots/1-agenda.png · play/de-DE/images/tenInchScreenshots/1-agenda.png` | 1440 × 2560 | The sidebar (Dashboard, Agenda, Unsorted, All Notes, Frogs, the Areas, Tags, Trash) beside the Agenda, its days after tomorrow folded, and the "+" |
| 2 | `play/en-US/images/tenInchScreenshots/2-capture.png · play/de-DE/images/tenInchScreenshots/2-capture.png` | 1440 × 2560 | The quick note over the sidebar layout |
| 3 | `play/en-US/images/tenInchScreenshots/3-diary.png · play/de-DE/images/tenInchScreenshots/3-diary.png` | 1440 × 2560 | An Area's diary, its Topics above its Notes, beside the sidebar |
| 4 | `play/en-US/images/tenInchScreenshots/4-editor.png · play/de-DE/images/tenInchScreenshots/4-editor.png` | 1440 × 2560 | The Note editor as a dialog over the list, its groups as tabs at the bottom |
| 5 | `play/en-US/images/tenInchScreenshots/5-fan.png · play/de-DE/images/tenInchScreenshots/5-fan.png` | 1440 × 2560 | The Dashboard, Old Brain Fix and Profile in its bar, Quick first, beside the sidebar |
| 6 | `play/en-US/images/tenInchScreenshots/6-alarm.png · play/de-DE/images/tenInchScreenshots/6-alarm.png` | 1440 × 2560 | Alarm ring screen with Done and Snooze |
| 7 | `play/en-US/images/tenInchScreenshots/7-history.png · play/de-DE/images/tenInchScreenshots/7-history.png` | 1440 × 2560 | Routine history beside the sidebar |
| 8 | `play/en-US/images/tenInchScreenshots/8-dark.png · play/de-DE/images/tenInchScreenshots/8-dark.png` | 1440 × 2560 | The sidebar layout in the dark theme, the Agenda's later days folded |

## Screenshots: App Store

iPhone 6.9″ 1320 × 2868 and iPad 13″ 2064 × 2752 per locale. Frames 1, 3, 4, 5, 6 and 8 are drawn anew for 1.3.3 on the iPhone and the iPad: their buttons carry the clearer symbols (obf-1423). Frames 2 and 7 are unchanged.

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/1-agenda.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/1-agenda.png` | 1320 × 2868 | Agenda: its back arrow and title, the bar's icons All Routines, Month calendar, Quiet today, the Unsorted banner, today's Routines, two Frogs, the folding day headings, the "+" |
| 2 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/2-capture.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/2-capture.png` | 1320 × 2868 | The quick note: its text at the top, "Remind me to sort it in" 10 min, 30 min, 1 h, and Open in the editor |
| 3 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/3-diary.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/3-diary.png` | 1320 × 2868 | An Area's diary: its Topics under Topics, then its Note cards in full under Notes, the search field on its own band, added parts under tear lines |
| 4 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/4-editor.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/4-editor.png` | 1320 × 2868 | Note editor: its title beside the back arrow, Undo, Redo and Find in the top bar, dated parts under tear lines, the groups folded on the bar at the bottom |
| 5 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/5-fan.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/5-fan.png` | 1320 × 2868 | The Dashboard: the brain and Old Brain Fix in its bar, Profile at its right end, Quick (Text, Voice, Photo, Gallery, Paste, File, Editor, Reminder), Favourites, then Go to with Agenda, Areas, People, Finances, Logins, Tallies |
| 6 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/6-routines.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/6-routines.png` | 1320 × 2868 | All Routines and Reminders with New Routine or Reminder and New Session in the bar, the Cupertino back arrow |
| 7 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/7-history.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/7-history.png` | 1320 × 2868 | Routine history with Streak and Adherence, its title beside the back arrow |
| 8 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/8-dark.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/8-dark.png` | 1320 × 2868 | Agenda in the dark theme, scrolled to tomorrow, the days after it folded with their counts |

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/1-agenda.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/1-agenda.png` | 2064 × 2752 | The sidebar (Dashboard, Agenda, Unsorted, All Notes, Frogs, the Areas, Tags, Trash) beside the Agenda, its days after tomorrow folded, and the "+" |
| 2 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/2-capture.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/2-capture.png` | 2064 × 2752 | The quick note over the sidebar layout |
| 3 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/3-diary.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/3-diary.png` | 2064 × 2752 | An Area's diary, its Topics above its Notes, beside the sidebar |
| 4 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/4-editor.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/4-editor.png` | 2064 × 2752 | The Note editor as a dialog over the list, its groups This Note, Add, Share, Tidy as tabs at the bottom |
| 5 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/5-fan.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/5-fan.png` | 2064 × 2752 | The Dashboard, Old Brain Fix and Profile in its bar, Quick first, beside the sidebar |
| 6 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/6-routines.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/6-routines.png` | 2064 × 2752 | All Routines and Reminders beside the sidebar |
| 7 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/7-history.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/7-history.png` | 2064 × 2752 | Routine history beside the sidebar |
| 8 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/8-dark.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/8-dark.png` | 2064 × 2752 | The sidebar layout in the dark theme, the Agenda's later days folded |

## Play Console, in order

1. Testing, Internal testing: the tag pipeline uploads the AAB; open the new release.
2. Release notes: en-US and de-DE from above, inside the language tags the console shows.
3. Next, then review, then Start rollout to Internal testing, then promote.
4. Store listing: paste the full descriptions en-US and de-DE from above where the console still shows an older text, with the accepted edits; nothing uploads them.
5. Store listing: replace phone screenshots 1, 3, 4, 5 and 8 and replace tablet screenshots 1, 3, 4, 5 and 8 with the ones above. Where the console still shows frames older than 1.2.1, also 7.

## App Store Connect, in order

1. The tag pipeline uploads the build to TestFlight; try it on an iPhone and an iPad, and the tester notes above go into Test Information.
2. The What's New above is in `fastlane/metadata/ios/en-US/release_notes.txt` and `fastlane/metadata/ios/de-DE/release_notes.txt` (written by `tool/store_release.py appstore`).
3. Replace frames 1, 3, 4, 5, 6 and 8 (iPhone 6.9″) and Replace iPad frames 1, 3, 4, 5, 6 and 8 (iPad 13″) with the ones above, as `deliver` skips the screenshots. Where App Store Connect still shows frames older than 1.2.1, also 7.
4. Submit with Actions, Release, Run workflow: the tag, publish on, submit_app_store on. `fastlane deliver` uploads the listing and What's New from `fastlane/metadata/ios/`, and submits the build that run uploads.
5. After approval, release the version by hand.
