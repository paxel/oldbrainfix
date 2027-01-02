# Glossar auf Deutsch

Die deutschen Einträge zum Glossar in CONTEXT.md, einer je Begriff, mit dem englischen Begriff in Klammern; die Seite "Glossar" wird daraus gebaut, und der Bau schlägt fehl, wenn ein Begriff fehlt.

## Erfassen

**Notiz** [Note]:
Alles, was du in der App festhältst: getippter Text, eine Sprachaufnahme, ein Foto oder etwas, das du aus einer anderen App teilst. Alles, was du erfasst hast: Text, eine Sprachaufnahme, ein Foto oder etwas, das aus einer anderen App geteilt wurde, zusammen mit seinem Erfassungskontext. Der Tagebucheintrag, an dem alles andere hängt. Jede Notiz hat eine Art.
_Avoid_: Eintrag, Memo, Element, Karte (eine Karte ist nur, wie eine Notiz gezeichnet wird)

**Art** [Kind]:
Was für eine Notiz es ist, etwa einfacher Text, eine Checkliste, eine Einkaufsliste oder ein gespeichertes Passwort. Was eine Notiz ist, und mit ihr ihre Seite: eine einfache Notiz, eine Checkliste, eine Einkaufsliste, eine Strichliste, eine Einheit, ein Zugang, eine Person oder ein Konto. Eine einfache Notiz ist ihr Text; jede andere Art zeigt zuerst ihren Inhalt, ihren Text nur als ihren Namen und ihre Beschreibung darüber. Das Erfassen macht eine einfache Notiz (#352). Die Art wechselt am Abzeichen „Art“ im Notiz-Editor, dem ersten Abzeichen, das sie nennt: Eine einfache Notiz wird eine Checkliste, eine Einkaufsliste, eine Strichliste, eine Einheit, ein Zugang, eine Person oder ein Konto, eine Liste wird die andere Liste und behält ihre Zeilen, oder wieder eine einfache Notiz, so wie eine Einheit, ein Zugang und eine Person; eine Strichliste bleibt eine Strichliste und ein Konto ein Konto. Was zur alten Art gehörte, bleibt im Protokoll und wird nicht mehr gezeigt. Ein Frosch ist keine Art, sondern ein Zeichen, das jede Notiz tragen kann.
_Avoid_: Typ, Vorlage, Modus

**Einfache Notiz** [Plain Note]:
Eine Notiz, die nur aus Text besteht, ohne Liste und ohne sonst etwas. Eine Notiz der Art, die nur ihr Text ist, ohne Zeilen und ohne Felder einer Strichliste.
_Avoid_: Textnotiz, normale Notiz

**Person** [Person]:
Eine Notiz mit allem, was du über jemanden weißt: Name, Geburtstag, Telefonnummern, Adressen und deine eigenen Anmerkungen. Eine Notiz, die festhält, was du über jemanden weißt (obf-1241): ihr Name ist der angezeigte Name, ihre Beschreibung deine Notizen zu ihr, und ihr Inhalt die Namensteile (Titel, Vorname, weitere Vornamen, Nachname, Namenszusatz), der Geburtstag mit oder ohne Jahr, die Telefonnummern, E-Mail-Adressen und Adressen, jede mit einer Bezeichnung wie „mobil“, die Firma, die Position, die Webseite und ein Bild, eines der Fotos der Notiz; die Felder der Person von AXT. Eine einfache Notiz wird eine am Abzeichen „Art“, ihr Text bleibt; wieder eine einfache Notiz, bleiben ihre Felder ungesehen, bis sie wieder eine Person ist. Die Suche findet sie an ihren Namen, ihrer Firma, ihren E-Mail-Adressen und Telefonnummern; Fragen und die KI lesen ihre Felder. Ihr Geburtstag erinnert jedes Jahr (obf-1243): eingetragen, bekommt die Person eine jährliche ganztägige Routine, ein 29. Februar am 28. Februar; geändert, zieht er diese Routine mit; herausgenommen, legt er sie in den Papierkorb; eine gelöschte Geburtstagsroutine bleibt gelöscht, bis sich der Geburtstag ändert. Eine Strichliste, die „Getroffen“ zu ihr hält, wie „Treffen mit …“ eine anlegt, zeigt die Person unter „Zusammenhänge“ mit dem Tag, an dem ihr Abhakfeld zuletzt abgehakt wurde, und wie oft diese Woche, diesen Monat und dieses Jahr (obf-1244). Sie wird nie zusammengeführt, aber zwei Personen, die eine sind, werden vereint (Vereinen, obf-1281), und das Aufräumen lässt sie in Ruhe. Wird die erste Person angelegt, bietet die App einen Bereich „Personen“ an, weder gesperrt noch vor KI verborgen. Personen kommen aus den Kontakten des Telefons, einmal gelesen, aus vCard-Dateien und aus einem Kontakt, den die Kontakte-App teilt, in den Bereich für Personen, und gehen als eine vCard-Datei oder als neue Kontakte in die Kontakte des Telefons hinaus; nichts bleibt verbunden (obf-1242). Ein Paket, eine gesendete Notiz und die anderen Exporte tragen nur ihren Namen und ihre Beschreibung.
_Avoid_: Kontakt (ein Nachlasskontakt ist etwas anderes), Profil (die eigene Karte einer Person zum Teilen)

**Name** [Name]:
Die Überschrift einer Liste und jeder anderen Notiz, die mehr ist als einfacher Text. Die erste Zeile des Textes einer Notiz jeder Art außer der einfachen Notiz, als Überschrift ihrer Seite und Karte gezeigt. Im Editor ist er ein einzeiliges Feld; der Text wird dafür nicht umgeschrieben. Getippter Text, der zur Checkliste oder Einkaufsliste wird, behält seine erste Zeile nur als Namen, wenn sie wie eine Überschrift aussieht, als Markdown-Überschrift (der Name ohne ihr „#“) oder als Zeile, die mit „:“ endet; sonst wird jede Zeile eine Zeile der Liste, und die Liste hat keinen Namen, bis einer getippt wird, ihre Art an seiner Stelle gezeigt.
_Avoid_: Titel, Überschrift, Bezeichnung

**Beschreibung** [Description]:
Der kleinere Text unter der Überschrift einer Liste; zunächst ist nur eine Zeile zu sehen, bis du ihn antippst. Der Rest des Textes einer Notiz jeder Art außer der einfachen Notiz, nach ihrem Namen: klein direkt unter dem Namen gezeigt, auf eine Zeile eingeklappt, bis ein Tippen sie aufklappt. Im Editor ist sie ein eigenes Feld; gespeichert sind Name und Beschreibung wieder ein Text.
_Avoid_: Inhalt, Notizen, Details

**Kompaktansicht** [Compact view]:
Die kurze Form einer Notiz in einer Liste: nur so viel, dass du sie auf einen Blick erkennst. Wie die Karte einer Notiz sie in einer Liste auf einen Blick zeigt, so wie ihre Art es festlegt: eine einfache Notiz ihre erste Zeile und die zwei Zeilen danach, eine Checkliste ihren Namen und wie viele ihrer Zeilen offen sind („3 von 7 offen“), eine Einkaufsliste ihren Namen und wie viele offen sind („4 offen“), eine Strichliste ihren Namen und je Feld die Summe des aktuellen Balkens gegen ihr Ziel, bei einer Strichliste von Tagen die von heute („Schritte 7000 / 10000 Schritte“), in einem geteilten Bereich aus den eigenen Einträgen, eine Einheit ihren Namen, den nächsten Lauf einer ihrer Routinen und die Läufe dieser Woche aller ihrer Routinen, erledigt und ausgelassen. Sie hat keinen Erfassungskontext und keine der Schaltflächen unten an der Karte; ihr ⋮ sitzt oben rechts und bietet Ablegen in …, Erinnere mich …, in Erweitert Frosch und Einheit …, und Zusammenführen mit … an. Der Schalter der Liste zeigt alle Karten kompakt oder ausführlich; ein Tippen auf eine Karte (am Desktop ihr Ansichtsknopf) wechselt diese Karte, und dieses Gerät behält das, bis der Schalter der Liste wieder wechselt.
_Avoid_: eingeklappte Karte, Kurzansicht, Zusammenfassung

**Detailansicht** [Detailed view]:
Eine Notiz, vollständig angezeigt in der Notizliste: ihr ganzer Text, ihre Fotos und Aufnahmen und jede Zeile, wenn sie eine Liste ist. Wie die Karte einer Notiz sie in einer Liste ganz zeigt, so wie ihre Art es festlegt: eine einfache Notiz ihren ganzen Text, am Handy eine lange in Leseseiten, ihre Ergänzungen, Fotos und Aufnahmen, eine Checkliste alle Zeilen mit ihren Kästchen, abhakbar, in ihren Gruppen, eine Einkaufsliste ihre offenen Zeilen, abhakbar, die durchgestrichenen darunter eingeklappt, eine Strichliste „Eintrag hinzufügen“, ihre Diagramme und ihre Einträge, die älteren unter den letzten fünf eingeklappt, eine Einheit ihren Vorrat, die heutige Auswahl jeder ihrer Routinen, dort eingetragen wie in der Agenda, wie oft sie in jeder der letzten vier Wochen erledigt und ausgelassen wurde und ihre letzten bisherigen Läufe; jeder Teil mit seinem Erfassungskontext als eine Zeile unter seinem Text, die Schaltflächen unten an der Karte. Die Voreinstellung jeder Liste.
_Avoid_: volle Karte, aufgeklappte Ansicht, Langansicht

**Leseseite** [Reading page]:
Ein Bildschirm voll mit einem langen Text; die App zeigt eine lange Notiz Seite für Seite statt als einen langen Streifen. Ein Teil des eigenen Texts einer langen einfachen Notiz, der auf einmal gezeigt wird (obf-1240, ADR 0074): am Handy in ihrer Detailansicht, am Desktop, wo der Notiz-Dialog ihren Text so zeigt, wie er sich liest, einen formatierten, der nicht bearbeitet wird, oder einen, den dieses Gerät nicht ändern darf, und in der Leseansicht eines Notizfensters; die Karten am Desktop zeigen ihn ganz. Etwa 25 Zeilen, eine Zeile zählt einmal je angefangene 70 Zeichen; sie endet, wo ein Absatz endet, nie in einem Codeblock oder einer Tabelle; ein Text von bis zu 30 Zeilen ist eine, wie bisher gezeigt. Zurück und Weiter darunter blättern, dazwischen „Seite 2 von 5“; Ganze Notiz zeigt stattdessen den ganzen Text jeder langen Notiz, bis In Seiten lesen, eine Einstellung jedes Geräts. Beim Bearbeiten steht immer der ganze Text, geöffnet an der zuletzt gelesenen Leseseite; eine Suche und die Suchleiste blättern zur Seite der gefundenen Stelle. Beide Kerne teilen einen Text in dieselben Seiten.
_Avoid_: Seite (ein Bildschirm), Blatt

**Erfassen** [Capture]:
Einen Gedanken schnell festhalten, mit einem Tipp am Handy oder einer Taste am Computer, bevor du ihn einsortierst. Eine Notiz über einen der schnellen Einstiege anlegen: den "+"-Knopf, ein Widget, eine Kachel, eine Verknüpfung (die auch die Tasten- oder Gesteneinstellungen des Handys oder eine Tastenbelegungs-App starten können; die App selbst liest keine Taste), das Tastenkürzel am Computer. Erfassen fragt nie nach Sortieren oder Entsperren.
_Avoid_: Schnell hinzufügen, Aufnehmen

**Schnellnotiz** [Quick note]:
Der Bildschirm zum schnellen Tippen eines Gedankens: ein Textfeld und drei Knöpfe, mit denen du einstellst, wann die App dich an die neue Notiz erinnert. Der Bildschirm zum Erfassen von Text, auf dem Desktop der Schnellnotiz-Dialog des Fensters (Datei ▸ Neue Notiz, Strg+N, „+“) und das Fenster „Notiz erfassen“: oben der Text, darunter die drei Stupser-Knöpfe (10 Min., 30 Min., 1 Std.) und darunter „Im Editor öffnen“, sonst nichts, in Einfach wie in Erweitert (#352, obf-1080). „Im Editor öffnen“ speichert die Notiz unsortiert, mit einem Stupser in 1 Std., und öffnet sie an ihrer Stelle im Notiz-Editor, auf dem Desktop im Notiz-Dialog; Zurück auf Android, der Zurück-Pfeil des iPhones und Esc am Desktop speichern sie ebenso, und ein leerer Text speichert nichts. Foto, Sprache, Galerie, Einfügen, Datei, die Art, Zu einer Notiz hinzufügen … (dort Zusammenführen mit …), Erinnere mich …, Ablegen in …, der Frosch, die Wichtigkeit und die Formatleiste gehören dem vollen Editor. Ein Einstieg, der mit einer Aufnahme, einem Foto, Bildern, der Zwischenablage, Dateien, etwas Geteiltem oder dem Ort einer Liste beginnt, öffnet sie mit dem über dem Text gezeigt. Die Stupser-Knöpfe lassen sich für ein einziges Speichern ausschalten, das auch eine vom „+“ einer Liste abgelegte Notiz bekommt.
_Avoid_: Schnell hinzufügen

**Erfassungskontext** [Capture Context]:
Was die App von selbst festhält, wenn du etwas speicherst: die Zeit, den Ort und zum Beispiel, aus welcher App es kam. Was beim Erfassen einer Notiz galt und ihr Tage später Sinn gibt: die Zeit, der benannte Ort oder die Koordinaten, die App, aus der geteilt wurde, der laufende Kalendertermin, das verbundene Bluetooth-Gerät. Jede dieser Angaben außer der Zeit lässt sich einzeln entfernen; die Zeit bleibt.
_Avoid_: Metadaten (in der App), Schlagwörter (ein #Wort ist ein Wort des Textes)

**Benannter Ort** [Named Place]:
Ein Ort, dem du einen Namen gegeben hast, etwa „Zuhause“ oder „Arbeit“. Eine Notiz, die in seiner Nähe erfasst wird, trägt diesen Namen in ihrem Erfassungskontext.
_Avoid_: Standort, Geofence, Favorit

**Transkript** [Transcript]:
Der Text, den die App aus einer Sprachaufnahme mitschreibt. Der aus der Sprachaufnahme einer Notiz erkannte Text. Sobald er entsteht, kommt er ganz in den eigenen Text der Notiz, als eigener Block unter den Zeilen `-----8<--------` und `# Extracted text`, und wird wie getippter Text bearbeitet; neben der Aufnahme bleibt nichts. Eine Aufnahme, in der keine Wörter erkannt wurden, fügt nichts hinzu. Solange die Aufnahme da ist, lässt sie sich erneut mitschreiben; das fügt einen weiteren Block hinzu. Die Aufnahme zu entfernen betrifft nur die Aufnahme.

**Fototext** [Photo Text]:
Der Text, den die App aus einem Foto oder einem Bildschirmfoto liest. Der in einem Foto oder Bildschirmfoto einer Notiz erkannte Text. Er kommt wie ein Transkript in den eigenen Text der Notiz, und neben dem Foto bleibt nichts. Solange das Foto da ist, lässt sich der Text erneut lesen. Das Foto zu entfernen betrifft nur das Foto.
_Avoid_: OCR (in der App), Bildunterschrift

**Anhang** [Attachment]:
Eine Datei, die an einer Notiz hängt, etwa ein Brief als PDF, ein Dokument oder eine Tabelle. Eine Datei jeder Art an einer Notiz, etwa ein Brief als PDF, ein Word-Dokument, eine Tabelle oder ein `.zip`, mit ihrem Namen, ihrer Art und ihrer Größe aufbewahrt und auf alle Geräte synchronisiert. Eine Notiz, die nur aus einer Datei gemacht wurde, zeigt die Datei als ihre Karte.
_Avoid_: Dokument, Upload, Datei (in der App, wo die Datei einer Notiz gemeint ist)

**Anhangtext** [Attachment Text]:
Der Text, den die App aus einer angehängten Datei liest, etwa aus einem PDF oder einem Word-Dokument. Der aus einem Anhang gelesene Text, wo sein Format es erlaubt, neben dem Anhang aufbewahrt, nie an seiner Stelle. Kommt er vom Computer, zeigt das Handy bis dahin, dass der Text vom Computer folgt.
_Avoid_: OCR, extrahierter Text, Vorschau

**Abschnitt** [Section]:
Ein späterer Zusatz zu einer Notiz, gezeigt mit dem Datum, an dem er dazukam. Ein datierter Teil einer Notiz, angelegt durch Ergänzen oder Zusammenführen, mit seinem eigenen Erfassungskontext. Sein Text wird an Ort und Stelle verbessert wie der Text der Notiz, von denselben Personen; er behält sein Datum und seinen Platz und zeigt, wann er zuletzt geändert wurde und wer ihn bearbeitet hat. Sein Text hat sein eigenes Textformat und seine eigene Code-Sprache, gesetzt mit seinem eigenen Formatknopf daneben, der nur auf seinen Text wirkt (obf-1236).
_Avoid_: Kommentar, Aktualisierung, Revision

**Ergänzen** [Amend]:
Einer Notiz einen neuen Teil mit Datum hinzufügen, statt ihren Text zu ändern. Einer Notiz einen neuen Abschnitt hinzufügen. Den Text einer Notiz an Ort und Stelle zu verbessern ist Bearbeiten, kein Ergänzen.
_Avoid_: Anhängen, Antworten

**Zusammenführen** [Merge]:
Eine Notiz in eine andere legen: Ihr Text und ihr Datum gehen in die andere Notiz, und sie erscheint nicht mehr einzeln. Eine Notiz in eine andere falten, wo ihre Arten passen (obf-1236): die zusammengeführte Notiz wird ein Abschnitt der anderen und verschwindet aus jeder Liste. Eine einfache Notiz geht in eine einfache Notiz. Eine Checkliste geht in eine Checkliste und eine Einkaufsliste in eine Einkaufsliste, ihre Zeilen ans Ende der anderen, wenn beide im selben Bereich liegen oder keine in einem geteilten Bereich; eine Zeile, deren Namen die Einkaufsliste schon hat, kommt nicht doppelt, eine offene öffnet die andere. Ein Zugang geht nur in einen Zugang mit gleichem Benutzernamen und einer Webadresse desselben Hosts, sein Passwort, Einmalcode und seine Passkeys bleiben ungesehen bei ihm. Eine Strichliste, eine Einheit und eine Person werden nie zusammengeführt, zwei verschiedene Arten auch nicht. „Zusammenführen mit …“ bietet nur die Notizen an, in die eine Notiz darf, und fehlt bei einer Art, die nie zusammengeführt wird. Rückgängig holt die Notiz zurück, die Zeilen einer Liste mit ihr. Früher Zusammengeführtes bleibt, wie es war.
_Avoid_: Kombinieren, Verbinden, Verknüpfen

**Vereinen** [Join]:
Zwei Einträge zur selben Person zusammenlegen; der zweite kommt in den Papierkorb. Aus zwei Personen, die derselbe Mensch sind, eine machen (obf-1281, ADR 0087), auf der Seite Personen mit beiden ausgewählt: Die erste nach Namen bleibt, die andere kommt in den Papierkorb. Wo beide ein Feld verschieden halten, den Namen, die Beschreibung, einen Namensteil, den Geburtstag, die Firma, die Position oder die Webseite, wählt man Links, das der bleibenden, Rechts, das der anderen, oder beim Namen und der Beschreibung Beide: den anderen Namen als erste Zeile der Beschreibung, oder beide Texte. Ein Feld, das nur eine hält, wird übernommen. Telefonnummern, E-Mail-Adressen und Anschriften beider bleiben, jede einmal, und die Schlagwörter beider Texte. Routinen und Erinnerungen der anderen außer ihren Geburtstagsroutinen, ihre Zusammenhänge und die App-Links auf sie gehen auf die bleibende über. Zwei Personen, die sich sonst in nichts unterscheiden, werden ohne die Seite vereint. Rückgängig nimmt es zurück. Kein Zusammenführen: Nichts wird ein Abschnitt.
_Avoid_: Zusammenführen (eine Person wird nie zusammengeführt), Kombinieren, Verknüpfen

**In eigene Notiz auslagern** [Split to own Note]:
Einen markierten Teil eines Textes zu einer eigenen Notiz machen. Den markierten Teil des Textes einer einfachen Notiz oder eines ihrer Abschnitte zu einer eigenen einfachen Notiz machen (obf-1236): im selben Bereich oder Thema wie die Notiz, oder mit ihr unsortiert, im selben Textformat, und vor KI verborgen, wenn die Notiz es ist. Der markierte Teil verlässt den Text, aus dem er kam; ein darin platziertes Foto bleibt, wo es war. Ein Rückgängig setzt den Text zurück und legt die neue Notiz in den Papierkorb.
_Avoid_: Extrahieren, Ausschneiden, Trennen

**Wichtigkeit** [Importance]:
Wie wichtig dir eine Notiz ist: unwichtig, normal oder wichtig. Wie viel eine Notiz zählt: unwichtig, normal (Standard) oder wichtig.
_Avoid_: Priorität, Stern

**Einfügen** [Paste]:
Das zuletzt Kopierte, Text oder ein Bild, als neue Notiz festhalten. Erfassen, was in der Zwischenablage liegt: auf dem Handy „Einfügen“ im Fächer von „+“, das die Zwischenablage erst beim Tippen liest und die Schnellnotiz mit ihrem Text und ihrem Bild als Foto der Notiz füllt, beides in eine Notiz, und „Einfügen“ im Notiz-Editor, das es in die offene Notiz bringt; am Computer Strg+V in der leeren Schnellnotiz und Einfügen im Notiz-Dialog (#352).
_Avoid_: Importieren, Aus der Zwischenablage erfassen

**Import** [Import]:
Dateien aus einer anderen App oder einem Ordner als Notizen in die App holen. Notizen aus Dateien machen, die eine andere App oder ein Ordner hält: auf dem Handy in den Einstellungen, am Computer im Menü Datei, die Dateien mit der Dateiauswahl des Systems gewählt. Jede Markdown- oder Textdatei eines Ordners wird eine Notiz, aus Markdown formatiert, mit dem Namen der Datei als erster Zeile, wenn ihr Text nicht schon damit beginnt, erfasst zu der Zeit, zu der die Datei zuletzt geändert wurde; alle landen in einem neuen Bereich, der nach der Quelle benannt ist, neben einem Bereich dieses Namens statt darin, und keine ist unsortiert oder bekommt einen Stupser. Andere Dateien werden übersprungen und gezählt. Ein Export von Google Notizen (Google Keep) aus Google Takeout, gepackt oder entpackt, wird ebenso in einen eigenen neuen Bereich importiert: Jede Notiz wird eine Notiz, erfasst zu der Zeit, zu der sie in Keep angelegt wurde, ihr Titel als erste Zeile, ihre Labels als #Wörter in einer letzten Zeile, eine Liste als Checkliste mit ihren Zeilen, abgehakt wie in Keep, nicht auf der Agenda, bis du sie dort einschaltest, ihre Bilder als ihre Fotos; Notizen im Papierkorb von Keep werden übersprungen und gezählt, archivierte importiert. Ein CSV-Export von Passwörtern aus Chrome oder dem Google Passwortmanager, Apple Passwörter, Firefox, Bitwarden, KeePassXC oder KeePass, erkannt an seiner ersten Zeile, wird in einen neuen Bereich importiert, der nach der Datei benannt ist (obf-1199): Jede Zeile wird ein Zugang, ihr Name oder der Host ihrer Adresse sein Name, ihre Notizen, die eigenen Felder von Bitwarden und der Ordner oder die Gruppe seine Beschreibung, ihr Benutzername, ihr Passwort, ihre Adressen und ihr Einmalcode seine Felder, nie sein Text; eine Zeile ohne Passwort und ohne Adresse und eine anderer Art, etwa eine Notiz von Bitwarden, wird übersprungen und gezählt, und die App bietet an, den neuen Bereich zu sperren und vor KI zu verbergen, wie beim ersten Zugang. Personen kommen auf derselben Seite herein (obf-1242): auf dem Telefon liest „Kontakte importieren“ die gewählten Kontakte des Telefons einmal, und eine vCard-Datei der Version 2.1, 3.0 oder 4.0 oder ein Kontakt, den die Kontakte-App teilt, macht aus jeder ihrer Karten, die jemanden nennt, eine Person; sie landen im Bereich für Personen, nicht in einem neuen Bereich.
_Avoid_: Paket (ein Paket bringt Kopien von Old-Brain-Fix-Notizen), Einfügen, Bündel (ein Bündel ist ein Weg der Synchronisierung), Hochladen

**Mail** [Mail]:
Eine E-Mail, die du an dein eigenes Postfach weitergeleitet hast; die App holt sie ab und speichert sie als Notiz. Eine E-Mail, die du an dein Postfach weitergeleitet hast und die die App als Notiz abholt: Die erste Zeile der Notiz ist ihr Betreff, „Mail“, wenn sie keinen hat, dann eine Zeile „From:“ mit dem Absender und ihr Text; ein HTML-Text wird wie bei einem Import zu formatiertem Text, nichts davon wird ausgeführt oder geladen. Ihre Bilder werden die Fotos der Notiz, ihre anderen Dateien Anhänge. Sie landet im Bereich „Mail“, der mit der ersten angelegt und neu angelegt wird, wenn er gelöscht ist, erfasst zu der Zeit, zu der sie gesendet wurde, weder unsortiert noch mit einem Stupser. Jede Mail wird einmal genommen, erkannt an ihrer Message-ID, und wandert, wenn ihre Notiz geschrieben ist, im Postfach in den Ordner „Old Brain Fix“; eine schon genommene Mail wandert nur.
_Avoid_: E-Mail-Notiz, Nachricht, Import (ein Import liest Dateien, die du wählst)

**Markdown-Ordner** [Vault]:
Ein Ordner mit Textdateien, den die App am Computer aus deinen Notizen schreibt, damit du sie in ein anderes Programm mitnehmen kannst. Ein Ordner mit Markdown-Dateien, den die Desktop-App von Hand mit Datei ▸ „Als Markdown-Ordner exportieren…“ schreibt, für den Tag, an dem du zu einem anderen Werkzeug wie Obsidian wechselst, und der Weg von dort zurück. Ein Ordner je Bereich, ein Unterordner je Thema; jede Notiz eine Datei, benannt nach ihrer ersten Zeile und dem Tag ihrer Erfassung, ihr Text wie geschrieben, ihre Abschnitte als datierte Teile, ihre Zeilen, Einträge oder ihr Vorrat als Markdown gezeichnet, ihre Fotos, Aufnahmen und Anhänge in einem Ordner `attachments` daneben, und was das Markdown nicht zeigt (Erfassungszeit, Bereich, Thema, Wichtigkeit, Routinen und Erinnerungen mit ihren Zeitplänen und Erledigt-Haken, wer sie schrieb, Dateien) als Eigenschaften an ihrem Anfang. Alles, was dieses Gerät lesen kann, kommt hinein, Notizen anderer Menschen in geteilten Bereichen und Notizen, die vor KI verborgen sind, eingeschlossen, aber kein Erfassungskontext; er ist nicht verschlüsselt. Er wird jedes Mal neu in einen neuen Ordner geschrieben und ist kein Ort zum Arbeiten: Änderungen darin kommen nie von selbst zurück. „Aus einem Markdown-Ordner neu aufbauen…“ beim ersten Start nimmt ihn nur in ein leeres Old Brain Fix auf, so wie eine Sicherung wiederhergestellt wird: jede Notiz mit ihren Eigenschaften, jede Notiz, jeder Bereich und jedes Thema neu und von diesem Gerät signiert, eine Datei aus dem anderen Werkzeug als neue Notiz mit ihrem Text, ihren #Wörtern und dem Datum ihrer Datei, abgelegt nach ihren Ordnern. Die Sicherung bleibt der Weg, alles zu behalten.
_Avoid_: Tresor (der Ordner ist nicht verschlossen), Vault, Sicherung (eine Sicherung ist verschlüsselt und behält alles), Synchronisierter Ordner, Paket, Exportieren (in der App heißt die Aktion „Als Markdown-Ordner exportieren…“)

**Postfach** [Mailbox]:
Dein eigenes E-Mail-Konto, aus dem die App weitergeleitete E-Mails abholt. Dein eigenes IMAP- oder POP3-Postfach, an das du Mails weiterleitest und aus dem die App sie abholt, mit „Jetzt abholen“ und im Hintergrund: sein Server, Port, Benutzername und Passwort, einmal für alle deine eigenen Geräte eingerichtet und nur aus dem gelesen, was sie geschrieben haben, das Passwort nur für diesen Server und Benutzernamen behalten. Die App verbindet sich über TLS mit geprüftem Zertifikat; kein Server des Entwicklers ist beteiligt. Der KI-Anschluss liest Server, Port und Benutzernamen, und eine KI-Aufgabe setzt sie, nach deiner Prüfung; keiner liest oder schreibt das Passwort.
_Avoid_: Konto (ein Konto ist ein Haushaltsbuch), Posteingang (der Ordner des Postfachs, in dem die Mails ankommen), E-Mail-Adresse

## Text

**Formatierter Text** [Formatted text]:
Text mit Fettschrift, Farben, Überschriften, Listen und Links statt nur normaler Schrift. Der Text einer Notiz oder eines Abschnitts, als Markdown in der eigenen Auswahl der App gespeichert: fett, kursiv, durchgestrichen, unterstrichen, eine Textfarbe, eine Schriftgröße, eine Hervorhebung, verdeckter Text, zwei Überschriftenebenen, Aufzählungen und nummerierte Listen mit bis zu drei Ebenen (obf-1187), Zitate, Links, Code im Text, Codeblöcke, Tabellen, die in den Text gesetzten Fotos der Notiz und Kritzeleien auf seinen Wörtern. Eine Textfarbe ist eine von sechs, Rot, Orange, Grün, Blau, Lila und Grau, jede in einem Ton, der auf den Karten des hellen und des dunklen Designs lesbar ist; eine Schriftgröße ist klein, groß oder sehr groß, ein Schritt von der Größe der Wörter um sie herum, die der Textgröße des Geräts folgt, oder die normale Größe (obf-1181). Eine Hervorhebung ist ein farbiger Grund hinter Wörtern, die ihre eigene Farbe behalten: eine von sechs, Gelb, Grün, Blau, Rosa, Orange und Lila, Gelb, wenn keine andere gewählt ist, jede in einem Ton, auf dem der Text im hellen und im dunklen Design lesbar ist (obf-1182). Verdeckter Text bleibt auf dem Bildschirm verdeckt, bis er angetippt oder angeklickt wird (obf-1190). Ein in den Text gesetztes Foto steht als eigener Block zwischen zwei Zeilen, so breit wie die Spalte oder schmaler, wenn das Foto es ist; es bleibt eines der Fotos der Notiz, mit seinem Fototext, seiner Synchronisierung und seiner Ansicht, und aus dem Text gelöscht steht es wieder neben dem Text (obf-1183). Eines, das die Notiz nicht hat, noch nicht synchronisiert oder entfernt, zeigt an seiner Stelle einen Platzhalter. Ein Text bleibt unformatiert, bis er zum ersten Mal formatiert wird, über die Formatleiste, durch getipptes Markdown oder durch Einfügen eines Texts, der ein Format verwendet, und bleibt von da an formatiert. Aus Word, Teams oder einer Webseite eingefügter Text behält die Formate, die die Auswahl hält; bei einem unformatierten Text fragt der Notiz-Editor zuerst „Daraus einen formatierten Text machen?“ (obf-1174). Transkripte und Fototexte bleiben unformatiert.
_Avoid_: Rich Text, gestalteter Text

**Code-Text** [Code text]:
Eine Notiz, die in Schreibmaschinenschrift genau so gezeigt wird, wie du sie getippt hast, etwa für Programmcode. Der ganze Text einer einfachen Notiz als Code: in der Schrift fester Breite genau so gezeigt, wie er geschrieben ist, ohne Zeilenumbruch, nichts darin als Markdown, Statuskästchen oder #Wort gelesen; im Notiz-Editor lässt er sich seitwärts schieben. Er wird an der Plakette „Textformat“ im Notiz-Editor eingestellt, die ihn auch wieder zu einem unformatierten oder formatierten Text macht, und der Editor bietet ihn an, wenn ein eingefügter Text wie ein Skript oder Code aussieht. Die Suche findet seine Wörter; Teilen und Text kopieren geben ihn, wie er ist. Ein Code-Text ist keine Checkliste oder Einkaufsliste und wird zu keiner anderen Art.
_Avoid_: Skript, Schnipsel, Codeblock (ein Codeblock ist Teil eines formatierten Texts)

**Grammatik** [Grammar]:
Eine Datei, die der App sagt, wie sie Programmcode farbig anzeigt; für jede Programmiersprache gibt es eine eigene. Die Datei, die Code in einer Sprache einfärbt: eine gewöhnliche Sublime-Syntaxdefinition (`.sublime-syntax`), als Daten gelesen, nichts darin wird ausgeführt, innerhalb der Teilmenge, die beide Apps gleich lesen. Etwa fünfzehn liegen der App bei. Weitere fügst du mit „Grammatik hinzufügen …“ unter Einstellungen ▸ Codesprachen hinzu und entfernst sie dort; eine hinzugefügte ist eine Einstellung der Person, auf all deinen eigenen Geräten und nie bei einer anderen Person, und färbt Code-Texte und Codeblöcke ihrer Sprache; eine für eine mitgelieferte Sprache ersetzt die mitgelieferte, bis du sie entfernst. Eine Datei jenseits der Teilmenge wird mit dem Grund abgelehnt, und nichts wird hinzugefügt.
_Avoid_: Plugin, Syntax, Hervorheber, Sprachdatei

**Formatleiste** [Format bar]:
Die Reihe von Knöpfen, mit denen du Text fett oder farbig machst oder in eine Überschrift oder Liste verwandelst. Die Reihe von Tasten, die die Auswahl oder das Wort am Cursor formatiert, oder die Zeilen, die die Auswahl berührt, und ein ☐ oder eine Tabelle einsetzt: auf dem Handy auf der Tastatur im Notiz-Editor und in Zur Notiz hinzufügen, am Computer über dem Textfeld des Notiz-Editors.
_Avoid_: Werkzeugleiste, Symbolleiste

**Absturzkopie** [Crash copy]:
Eine Kopie des Textes, den du am Computer gerade tippst und noch nicht gespeichert hast, damit bei einem Absturz nichts verloren geht. Was der Computer vom Text einer Notiz und den Texten ihrer Abschnitte behält, die im Notiz-Dialog oder im eigenen Fenster einer Notiz getippt und noch nicht gespeichert sind, damit ein Absturz nichts davon verliert (obf-1178): eine Datei neben der Datenbank auf diesem Computer, geschrieben, sobald das Tippen zwei Sekunden ruht, außerhalb des Logs, also nie synchronisiert, nicht im Verlauf und kein Schritt von Rückgängig. Sie verschwindet, sobald der Text gespeichert oder die Notiz verlassen ist. Findet ein Start eine, fragt er Wiederherstellen, das die Notiz mit ihr getippt und noch nicht gespeichert öffnet, oder Verwerfen; eine von einer Notiz, die fehlt, im Papierkorb liegt oder zusammengeführt ist, wird ohne Frage gelöscht.
_Avoid_: Entwurf (ein Entwurf ist eine Änderung der Ausstehenden Änderungen, ADR 0022), automatisches Speichern, Sicherung (eine Sicherung ist die verschlüsselte Datei von allem)

**Tabelle** [Table]:
Zeilen und Spalten in einem Text. Reihen und Spalten in einem formatierten Text, geschrieben als Markdown-Tabelle wie bei GitHub: eine Kopfreihe, die erste Spalte als Überschriften, wenn sie so markiert ist, und Zellen mit je einer Zeile Formatierung. Sie wird im Editor an Ort und Stelle bearbeitet, Zelle für Zelle, und dort werden Reihen und Spalten eingefügt, verschoben und gelöscht und Spalten ausgerichtet; von einer Karte oder einem Text, der nur gelesen wird, öffnet sie sich im Vollbild.
_Avoid_: Tabellenkalkulation, Raster

**Statuskästchen** [Box]:
Ein kleines Zeichen im Text, das zeigt, ob etwas offen ☐, erledigt ✅ oder gescheitert ❌ ist, und das du ändern kannst. Ein ☐ (offen), ✅ (erledigt) oder ❌ (gescheitert) irgendwo im Text einer Notiz oder eines Abschnitts, auch mitten in einem Wort und in einer Zelle einer Tabelle, aber nicht in Code im Text oder in einem Codeblock; es wird beim Speichern des Textes zu einem Statuskästchen mit einer eigenen Kennung, die unsichtbar im Text steht, und das Zeichen, mit dem es geschrieben wurde, ist der Zustand, mit dem es beginnt. Ein Tippen oder Klicken darauf bietet die beiden anderen Zustände an. Jede Änderung seines Zustands wird neben dem Text gespeichert, die neueste gilt, darum lassen sich auch die Statuskästchen eines Abschnitts ändern, während sein Text bleibt, wie er ist, und in einem geteilten Bereich ändert jeder mit einer Rolle dort jedes Statuskästchen, während das Hinzufügen, Verschieben und Löschen von Statuskästchen eine Änderung des Textes bleibt. Kopien, Weitergaben und gesendete Notizen zeigen jedes Statuskästchen in seinem jetzigen Zustand. Transkripte und Fototexte enthalten keine Statuskästchen.
_Avoid_: Statuszeichen (der frühere Name), Kästchen, Haken (eine Zeile einer Checkliste hat das Kästchen)

**Kritzelei** [Doodle]:
Ein Pfeil zwischen Wörtern oder ein Kringel um Wörter, über einen Text gezeichnet. Ein Pfeil von einigen Wörtern zu anderen oder ein Kreis um einige Wörter in einem formatierten Text, gezeichnet über die Wörter, an denen sie hängt: Bricht der Text anders um, auf einem anderen Bildschirm oder bei einer anderen Fensterbreite, geht sie mit ihren Wörtern mit (obf-1184). Freihand gibt es nicht. Sie steht im Text als Spanne in Klammern um ihre Wörter, `[Mama]{.ring}`, oder `[Mama]{.from-1}` und `[Papa]{.to-1}` für einen Pfeil, und wird darum mit dem Text synchronisiert, gerät mit ihm in Konflikt und reist mit ihm; ein Pfeil, dessen andere Wörter gelöscht sind, wird nicht mehr gezeichnet, und seine Zeichen bleiben um die übrigen Wörter stehen. Suche, Vorschauen und die KI sehen nur die Wörter; andere Markdown-Apps zeigen die Zeichen um sie herum.
_Avoid_: Zeichnung, Skizze, Anmerkung

**Verdeckter Text** [Covered text]:
Wörter, die auf dem Bildschirm verdeckt sind, bis du sie antippst, etwa ein Passwort. Wörter eines formatierten Texts, die auf dem Bildschirm verdeckt sind, bis sie angetippt oder angeklickt werden, etwa ein Passwort, geschrieben `||geheim||` (obf-1190). Sie sind überall verdeckt, wo der Text steht: in der Notiz, auf ihrer Karte, in der Vorschau, in der Leseansicht und im Editor. Ein Tippen oder Klicken deckt sie auf; im Editor bleiben sie dann lesbar und bearbeitbar, bis der Cursor sie verlässt. Verdeckt werden sie wieder beim zweiten Tippen oder Klicken, beim Verlassen der Seite oder wenn die App in den Hintergrund geht, je nachdem, was zuerst kommt. Die Formatleiste verdeckt eine Auswahl oder das Wort am Cursor und deckt es wieder auf. Suche, Kopieren, Teilen, die KI und die Synchronisierung nehmen sie als einfachen Text, die Suche findet sie also; Verdecken ist keine Verschlüsselung, und andere Markdown-Apps zeigen die Zeichen um die Wörter. In einer Tabelle wird nichts verdeckt, deren Zellen die Striche trennen.
_Avoid_: Spoiler, versteckter Text, Geheimtext

**#Wort** [Tag]:
Ein Wort mit # davor, etwa #Garten, das du in einen Text schreibst, um ihn über dieses Wort wiederzufinden. Ein Wort mit „#“ davor in einem Text, etwa „#Garten“: Buchstaben, Ziffern, „_“ und „-“, mindestens eines davon ein Buchstabe. Ein „/“ darin verschachtelt es, etwa „#leben/gesundheit/rücken“, und die Suche nach „#leben“ findet es. Es wird hervorgehoben, und ein Tippen oder Klicken darauf öffnet die Suche danach. Für ein #Wort wird nichts gespeichert; die Liste der #Wörter nach ihren Ebenen wird aus den Texten der Notizen gelesen. Es ist kein Thema und kein Teil des Erfassungskontexts.
_Avoid_: Etikett, Schlagwort, Hashtag

**App-Link** [App link]:
Ein Link in einem Text, der eine Stelle in der App öffnet, etwa eine andere Notiz oder eine Seite der Einstellungen. Ein Link in einem formatierten Text, dessen Adresse das Schema der App hat, `oldbrainfix://`, etwa `[Backups](oldbrainfix://settings/backups)`: Er öffnet eine Notiz, einen Bereich oder ein Thema, die Agenda, Unsortiert, eine Seite der App oder einen Abschnitt der Einstellungen, eine Seite der Anleitung oder eine Datei des geteilten Ordners (am Computer des synchronisierten Ordners). Er öffnet ohne Nachfrage, eine Datei aber erst nach einer Frage, die sie und die App nennt, die sie öffnet, und nie eine außerhalb dieses Ordners. „Link zu…“ in der Formatleiste wählt sein Ziel, sodass niemand eine ID tippt; die IDs sind auf jedem Gerät dieselben, sodass er synchronisiert und mit seinem Text geteilt wird. Wo sein Ziel nicht zu sehen ist, sagt er „Hier nicht verfügbar“; andere Markdown-Apps zeigen seine Wörter.
_Avoid_: Deep Link, interner Link, URL-Schema, Dateilink (ein Dateilink ist eine Art App-Link)

**Verlinkt von** [Linked from]:
Die Liste am Ende einer Notiz, die zeigt, welche anderen Notizen auf sie verlinken. Der Teil am Ende einer Notiz, nach ihren Abschnitten, der die Notizen nennt, deren Text oder Abschnitte einen App-Link zu ihr enthalten, eine Zeile je Notiz mit ihrer ersten Zeile, wie sie sich liest; ein Tippen oder Klicken öffnet sie. Er steht in der Detailansicht, im Notiz-Editor, im Notiz-Dialog und im eigenen Fenster einer Notiz, nie in der Kompaktansicht, und nur, solange eine Notiz dorthin verlinkt. Genannt werden nur Notizen, die dieser Leser sehen darf: keine aus dem Papierkorb, keine zusammengeführten, keine eines geteilten Bereichs, dessen Mitglied er nicht ist, und keine eines gesperrten Bereichs, solange er zu ist. Dafür wird nichts gespeichert; es wird aus den Texten gelesen. Links zu Bereichen, Themen, Seiten und Dateien haben keines, Weblinks auch nicht.
_Avoid_: Backlink, Rückverweis, Erwähnung

**Beziehung** [Relation]:
Eine Verbindung zwischen zwei Notizen, die sagt, wie sie zusammenhängen, etwa „Teil von“. Eine Verbindung mit Bedeutung von einer Notiz zu einer anderen: eine Art und eine freie Anmerkung, gehalten von der Notiz, an der sie angelegt wurde, und auf beiden gezeigt. Die Arten sind „Hängt zusammen mit“ (in beide Richtungen), „Teil von“ / „Hat als Teil“, „Über“ / „Behandelt in“, „Getroffen“ (in beide Richtungen), „Folgt auf“ / „Gefolgt von“ und „Hält“ / „Gehalten von“, eine Person, die ein Konto hält, das ein Bankkonto ist (obf-1363); eine Art aus einer anderen App bleibt erhalten und wird mit ihrem Namen gezeigt. „Beziehung zu …“ im Notiz-Editor, im Notiz-Dialog und im eigenen Fenster einer Notiz wählt die andere Notiz, dann Art und Anmerkung. Eine Notiz mit Teilen zeigt sie unter sich als ein Dokument, jeden Teil mit seiner eigenen Art und seinen Knöpfen, in einer Reihenfolge zum Ziehen, die bei ihr bleibt (obf-1238); ihre übrigen Beziehungen nennt sie unter „Zusammenhänge“, vor „Verlinkt von“. Eine Beziehung zu einer Notiz im Papierkorb, einer zusammengeführten, einer in einem gesperrten Bereich, solange er zu ist, oder einer, die dieser Leser nicht sehen darf, wird nicht gezeigt.
_Avoid_: Link, Verweis, Verknüpfung (Verknüpfen meidet das Zusammenführen)

## Sortieren

**Bereich** [Area]:
Eine Gruppe, in die du deine Notizen einsortierst, etwa Haushalt, Arbeit oder Kinder. Die oberste Ebene, unter der du Notizen ablegst, etwa Haushalt, Arbeit, Kinder, Arzt. Mit optionaler Farbe und optionalem Symbol.
_Avoid_: Domäne, Kategorie (die gehört zu einer Buchung), Ordner

**Thema** [Topic]:
Eine kleinere Gruppe in einer größeren, etwa Küche im Bereich Haushalt, um Notizen feiner zu sortieren. Die zweite und letzte Ebene, innerhalb eines Bereichs, etwa Haushalt/Küche, Kinder/Schule.
_Avoid_: Kategorie (die gehört zu einer Buchung), Unterkategorie, Schlagwort (ein #Wort ist ein Wort des Textes)

**Favorit** [Favourite]:
Eine Notiz oder eine Gruppe von Notizen, die du mit einem Stern markiert hast, damit du sie sofort auf der Startseite findest. Ein Bereich, ein Thema oder eine Notiz, die du mit einem Stern markiert hast, damit du sie sofort im Ort „Favoriten“ findest (obf-1208): auf dem Handy oben in der Bereichsliste, am Computer oben in der Seitenleiste, in den Gruppen Bereiche, Themen und Notizen. Der Stern gehört dir allein und liegt auf deinen eigenen Geräten wie eine eigene Anzeige, also markiert in einem geteilten Bereich jeder Mensch für sich, und niemand sonst sieht ihn. Favoriten zeigt nur, was markiert ist: die Bereiche in deiner eigenen Reihenfolge, die Themen nach ihren Bereichen, die Notizen die zuletzt erfasste zuerst. Eine Notiz im Papierkorb oder eine zusammengeführte, ein Bereich oder Thema, den es nicht mehr gibt, und die Themen und Notizen eines gesperrten Bereichs, solange er zu ist, fehlen; ein markierter gesperrter Bereich bleibt.
_Avoid_: Lesezeichen, Anheften, Gefällt mir

**Aufräumen** [Grooming]:
Die Seite, die Notizen findet, die du aufräumen könntest, und vorschlägt, was du mit ihnen tun kannst. Der Ort, der Notizen findet, die sich aufzuräumen lohnen, und Gruppe für Gruppe anbietet, was mit ihnen geschehen soll (obf-1209), auf dem Handy und am Computer gleich. Er sucht nur, solange er offen ist, und zeigt dabei, dass er sucht, nie im Hintergrund, und hört auf, wenn du ihn verlässt; zuerst fragt er nach Fingerabdruck oder PIN, um auch die gesperrten Bereiche zu durchsuchen, und durchsucht nur die offenen, wenn du ablehnst. Jede Gruppe zeigt ihre Notizen mit ihren Orten, einen Vorschlag und die Wahl, ihn auszuführen oder später zu entscheiden; ein Überspringen gibt es nicht, und eine Gruppe erscheint jedes Mal wieder, solange es sie gibt. Genaue Doppel sind Notizen derselben Art und desselben Textes, mit denselben Fotos, Aufnahmen und Dateien, denselben Zeilen und bei einem Zugang jedem Feld gleich, auch dem Passwort, und ohne Ergänzung. Ausgeführt behält er eine, zuerst eine Notiz in einem gesperrten Bereich, sonst die älteste, legt die anderen in den Papierkorb, gibt ihre Routinen und Erinnerungen der behaltenen und lässt jeden App-Link auf sie auf die behaltene zeigen. Derselbe Text an einem Ort an verschiedenen Tagen ist ein Tagebuch und kein Doppel. Kram ist eine leere Notiz, eine ohne Text, Aufnahme, Foto, Datei, Routine, Erinnerung, Frosch, Zeile oder Ergänzung, und eine Checkliste mit jeder Zeile abgehakt; ausgeführt legt er sie in den Papierkorb, und eine Einkaufsliste mit allen Zeilen durchgestrichen ist kein Kram. Jeder Bereich, den ein Import gemacht hat und in dem noch Notizen liegen, ist eine Gruppe, etwa „Aus Notes: 120 Notizen seit 3. Nov.“; ausgeführt öffnet er den Bereich und verschiebt nichts. Ältere Fassungen (obf-1210) sind einfache Notizen, von denen eine wie die Kopie einer anderen heißt, etwa „(conflicted copy …)“, „sync-conflict“, „(1)“ oder „Kopie“, oder mindestens 80 % der Zeilen einer anderen enthält; Notizen über dieselbe Sache sind die übrigen einfachen Notizen mit demselben Titel oder denselben #Wörtern, höchstens wenige und kein Tagebuch, oder mit vielen seltenen Wörtern gemeinsam, und Zugänge mit demselben Benutzernamen für dieselbe Webadresse oder App. Ausgeführt führt er sie zu einer zusammen, zuerst einer Notiz in einem gesperrten Bereich, sonst der neuesten, wie Zusammenführen es tut, sodass ihre Routinen und Erinnerungen dort erscheinen, und lässt jeden App-Link auf sie auf diese zeigen. Eine Checkliste, eine Einkaufsliste, eine Strichliste, eine Einheit und eine Person nehmen an keinem teil, eine Person lässt das Aufräumen ganz in Ruhe, und ein Konflikt ist keine ältere Fassung. Notizen eines geteilten Bereichs nehmen nicht teil (ADR 0067). Zuletzt kommen die leeren Bereiche und Themen (obf-1250, ADR 0083), mit einem Kästchen je Zeile: ein Bereich oder Thema, in dem keine Notiz außerhalb des Papierkorbs liegt, eine zusammengeführte mitgezählt, und bei einem Bereich auch in keinem seiner Themen; ausgeführt löscht er die angehakten, die noch leer sind. Der Bereich „Old Brain Fix“, der Bereich für Personen, ein gesperrter Bereich, ein geteilter Bereich, den du nicht verwaltest, und alles in einem Nachlass werden nie angeboten.
_Avoid_: Bereinigen, Entrümpeln, Putzen

**Browser** [Browser]:
Die Seite, auf der du deine Notizen nach Gruppen geordnet findest und öffnest. Wo du abgelegte Notizen findest und öffnest. Auf dem Handy die Seite, die „Suchen und stöbern“ (der Ordner in der oberen Leiste der Agenda) öffnet: die Bereichsliste mit einer Suche über alle Notizen, Alle Notizen, Frösche und Papierkorb in ihrer Leiste, und von ihr aus jeder Bereich und jedes Thema. Auf dem Desktop die Seitenleiste und die Liste daneben.
_Avoid_: Suchseite, Bibliothek

**Unsortiert** [Unsorted]:
Eine neue Notiz, die du noch in keine Gruppe gelegt und zu keiner Aufgabe gemacht hast; die App erinnert dich weiter an sie. Der Zustand einer Notiz, um die sich noch niemand gekümmert hat. Eine Notiz verlässt Unsortiert, wenn sie einen Bereich oder ein Thema bekommt, eine Routine, Erinnerung oder einen Frosch hervorbringt, zur Strichliste, Checkliste oder Einkaufsliste gemacht, zusammengeführt oder gelöscht wird. Sie wird wieder unsortiert, wenn ihr Bereich oder Thema gelöscht wird und du seine Notizen nach Unsortiert zurückschickst.
_Avoid_: Unkategorisiert, Posteingang

**Stupser** [Nudge]:
Die Erinnerung daran, dass neue Notizen noch in keiner Gruppe liegen und noch keine Aufgaben sind. Die Erinnerung, dass unsortierte Notizen warten. Ihre Zeit wird beim Erfassen gewählt (10 Min., 30 Min., 1 Std.), ein Stupser gilt für alle unsortierten Notizen, und Stupser kommen so lange, bis keine mehr übrig ist.
_Avoid_: Erinnerung (das ist etwas anderes), Nörgeln (das ist Erneut erinnern)

**Ruhezeit** [Quiet Hours]:
Die Stunden des Tages, die du einstellst, etwa 22:00 bis 07:00, in denen die App stumm bleibt. Ein tägliches Zeitfenster, in dem Stupser warten und Routinen und Erinnerungen ohne Ton und Vibration erscheinen, auch wenn sie erneut erinnern, außer die Routine hat Eskalation an. Das erste Klingeln einer ganztägigen Fälligkeit wartet, bis das Zeitfenster endet. Eine Vorwarnung im Zeitfenster erscheint ebenfalls ohne Ton.

**Startauswahl** [Starter Set]:
Die fertigen Gruppen für deine Notizen, die die App beim ersten Start anbietet; du wählst, welche du behältst. Die Bereiche und Themen, die beim ersten Start angeboten werden; du wählst, welche du behältst.

**Einfach und Erweitert** [Simple and Advanced]:
Ein Schalter, der bestimmt, wie viel die App zeigt: Einfach bietet das Wichtigste, Erweitert den Rest dazu. Ein Schalter der Person, auf allen ihren eigenen Geräten gleich, beim ersten Start mit der Startauswahl gefragt, Einfach ausgewählt, und in den Einstellungen geändert. Einfach bietet an, Notizen, Checklisten, Einkaufslisten, Erinnerungen und Routinen anzulegen; Erweitert fügt Strichlisten, Einheiten, Frösche, Themen, die Formatleiste und Rollen in geteilten Bereichen hinzu. Was es schon gibt, bleibt in Einfach sichtbar und nutzbar; nur Neues davon anzulegen ist verborgen, und Erneut erinnern und Eskalation des Klingelns werden nur in Erweitert eingestellt, klingeln aber auch in Einfach. Nie gewählt zählt als Erweitert.
_Avoid_: Modus, Stufe, Anfänger, Profi

**Hilfe-Notiz** [Help Note]:
Eine Notiz, die die App selbst schreibt, um etwas zu erklären, etwa was in einer Version neu ist. Eine Notiz, mit der die App sich selbst erklärt: je Version ein „Neu in X.Y.Z“ mit ihren Versionshinweisen, angelegt beim Update auf diese Version. Sie liegen in ihrem eigenen Bereich „Old Brain Fix“, nie unsortiert und ohne Stupser, in der Sprache des Geräts, das sie zuerst anlegt, jede einmal je Person. „Schnellstart“, eine Checkliste mit Schritten zum Ausprobieren, und „Was die Symbole bedeuten“ bekam bis 0.6.1, wer neu war; ab 0.7.0 erklären Tipps die Seiten, kein Gerät legt die beiden mehr an, und schon angelegte bleiben, wie du sie hast. Du bearbeitest, verschiebst und löschst sie wie jede Notiz; eine gelöschte kommt nicht wieder.
_Avoid_: Tutorial, Einführung, Änderungsnotiz

**Tipp** [Spotlight]:
Ein kurzer Tipp, der eine Sache auf einem Bildschirm erklärt, wenn du ihn zum ersten Mal siehst. Erklärt eine Sache auf einer Seite: Die Seite wird um sie herum abgedunkelt, und eine Karte daneben sagt in einem Satz, was sie tut. Eine Seite zeigt ihre Tipps beim ersten Besuch nacheinander, „Weiter“ den nächsten, „Überspringen“ oder ein Tippen außerhalb der Karte beendet sie; danach bekommt nur Neues auf der Seite einmal seinen Tipp. Jedes Gerät merkt sich, welche es gezeigt hat; ein Gerät, das von einer früheren Version kommt, zählt die Tipps zu dem, was es schon hatte, als gezeigt, und „Tipps wieder zeigen“ in den Einstellungen bringt sie auf diesem Gerät zurück.
_Avoid_: Tutorial, Anleitung, Hilfe-Notiz

## Routinen und Erinnerungen

**Routine** [Routine]:
Etwas, das du nach Plan immer wieder tust, etwa Tabletten nehmen; die App erinnert dich jedes Mal. Etwas, das nach einem wiederkehrenden Plan zu tun ist (Tabletten, Hausaufgaben, Putzen), immer aus einer Notiz hervorgegangen und mit ihr verknüpft. Eine Routine einer Einheit führt sie aus.
_Avoid_: Pflicht, Aufgabe, Gewohnheit, To-do

**Erinnerung** [Reminder]:
Ein Wecker für eine Sache zu einer Zeit, etwa einen Zahnarzttermin; er meldet sich wieder, bis du ihn abhakst. Eine Routine, die nur einmal stattfindet. Eine Notiz bekommt beide über einen Eintrag, Erinnere mich …, dessen Editor als Erinnerung beginnt und Einmal unter seinen Wiederholungen hat (#344); Karten, die Agenda und Alle Routinen und Erinnerungen nennen jede nach ihrem Zeitplan Erinnerung oder Routine. Ist „Notiz in den Papierkorb legen, wenn ihre einmalige Erinnerung erledigt ist“ eingeschaltet, eine Einstellung der Person, auf allen ihren eigenen Geräten gleich, legt „Erledigt“ bei einer Erinnerung, der einzigen Routine oder Erinnerung einer einfachen Notiz, die Notiz mit ihr in den Papierkorb; Zurücknehmen holt sie nicht zurück, der Papierkorb schon.
_Avoid_: Alarm, Termin, Ereignis

**Frosch** [Frog]:
Eine Aufgabe ohne Uhrzeit, die du einmal erledigst; die App bietet dir jeden Tag eine an. Eine Aufgabe einer Notiz ohne Uhrzeit, einmal zu erledigen, auf der Agenda angeboten, damit du jeden Tag einen isst.
_Avoid_: Hausarbeit, Aufgabe, To-do

**Fälligkeit** [Occurrence]:
Ein einzelner Termin einer wiederkehrenden Aufgabe, etwa Dienstag um 08:00. Ein fälliger Moment einer Routine, etwa Dienstag 08:00. Jede Fälligkeit wird für sich abgehakt.
_Avoid_: Instanz, Slot

**Erledigt** [Done]:
Eine Aufgabe, die du als erledigt abgehakt hast. Eine Fälligkeit, die du abgehakt hast. Früh oder spät abhaken verschiebt nie den Plan.
_Avoid_: Abgeschlossen, Abgehakt (in der App)

**Nicht heute** [Not today]:
Die Wahl für eine Aufgabe, die du heute nicht machst: heute weglassen oder auf morgen schieben. Die Wahl für eine Fälligkeit, die du heute nicht erledigen wirst, neben „Später“: Auslassen, oder Morgen, das sie auslässt und eine einmalige Fälligkeit derselben Routine am Tag danach zur selben Zeit hinzufügt. Keins von beiden ändert den Plan.
_Avoid_: Aufschieben, Umplanen (das ändert den Plan), Vertagen

**Auslassen** [Skip]:
Entscheiden, eine Aufgabe dieses Mal nicht zu machen; sie klingelt nicht mehr und zählt nicht als verpasst. Eine Fälligkeit als nicht zu erledigen markieren, eine Entscheidung und kein Versäumnis: Sie ist weder erledigt noch verpasst, ihr Alarm und das erneute Erinnern hören auf, sie erscheint nie in der Verpasst-Übersicht, und sie fällt aus der Einhaltung heraus, die die ausgelassenen daneben zählt. Es lässt sich zurücknehmen.
_Avoid_: Verwerfen, Abbrechen, Verpasst

**Ruhiger Tag** [Quiet day]:
Ein Tag, den du stummgeschaltet hast, etwa wenn du krank bist: Nichts klingelt, aber deine Aufgaben bleiben sichtbar und lassen sich abhaken. Ein Tag, den du mit „Heute ruhig“ im Menü der Agenda ruhig gemacht hast, etwa wenn du krank bist: Die Agenda zeigt weiter alles, und du hakst es einzeln ab, aber an dem Tag meldet sich nichts, kein Klingeln, kein erneutes Erinnern, keine Vorwarnung, keine Eskalation, kein Stupser und kein Änderungs-Stupser. Was an ihm beginnt und um Mitternacht noch nicht erledigt ist, gilt als ausgelassen, erscheint also nie in der Verpasst-Übersicht, und die Einhaltung zählt es daneben. Er ist eine Einstellung der Person, auf allen eigenen Geräten gleich, und endet auf jedem um Mitternacht nach dessen Uhr; Beenden beendet ihn früher, und dann klingelt wieder, was noch kommt, nicht, was vorbei ist.
_Avoid_: Ruhezeit (das ist ein tägliches Fenster dieses Geräts), Nicht stören, freier Tag

**Pause** [Pause]:
Eine wiederkehrende Aufgabe eine Zeit lang anhalten, etwa im Urlaub; sie klingelt nicht, bis sie zurück ist. „Pausieren…“ im Routinen-Editor hält eine wiederholte Routine für diese Person an, bis zu einem gewählten Tag, dem ersten, an dem sie wieder läuft („Wieder ab 11. Jan.“), oder bis Fortsetzen („Pausiert“). Solange sie pausiert ist, hat die Routine keine Termine: kein Klingeln, kein erneutes Erinnern, keine Vorwarnung, nichts auf der Agenda, nichts in der Verpasst-Übersicht, und die Einhaltung lässt die Zeit aus und zählt nichts als ausgelassen; ein Termin, der vor der Pause begann, bleibt, wie er ist. Sie ist eine Einstellung der Person, auf allen eigenen Geräten gleich, und endet um Mitternacht des gewählten Tages auf jedem nach dessen Uhr; andere in einem geteilten Bereich behalten ihre Termine. Eine Erinnerung wird nie pausiert.
_Avoid_: Auslassen (das ist ein Termin), Ruhiger Tag (das ist der ganze Tag der Person), Später, aussetzen

**Erneut erinnern** [Re-nag]:
Immer wieder klingeln für eine Aufgabe, die du übergangen hast, bis du sie abhakst. Eine unbeachtete Fälligkeit in festem Abstand wieder auslösen, bis sie erledigt ist, verschoben oder ausgelassen wird oder die nächste Fälligkeit beginnt.
_Avoid_: Wiederholen, Erinnerung

**Vorwarnung** [Heads-up]:
Ein Hinweis im Voraus, etwa „Zahnarzt in 20 Min.“, damit du rechtzeitig loskommst. Eine Benachrichtigung vor einer Fälligkeit, etwa „Zahnarzt in 20 Min.“ um 9:40 für 10:00, damit Zeit bleibt, loszugehen: ohne erneutes Erinnern, ohne etwas abzuhaken, und die Fälligkeit klingelt weiter zu ihrer Zeit. Eine Routine oder Erinnerung hat beliebig viele, jede ein Abstand vor ihrem Beginn, etwa „1 Tag vorher“ und „20 Min. vorher“; eine ganztägige nur ganze Tage, an dem Tag zu der Zeit, zu der ihr ganztägiges Klingeln klingeln würde. Erledigt, Auslassen oder „Später“ an der Fälligkeit vor einer Vorwarnung hebt sie auf. Sie gehören dir, auf deinen eigenen Geräten wie eine eigene Anzeige, sodass in einem geteilten Bereich jede Person ihre eigenen für eine geteilte Routine einstellt, niemand sonst sie bekommt und ein Mitglied dafür die Routine nicht ändern dürfen muss.
_Avoid_: Erinnerung (das ist eine Routine, die einmal stattfindet), Voralarm, Stupser

**Eskalation** [Escalation]:
Eine Einstellung: Eine mehrmals übergangene Aufgabe wird zu einem lauten Wecker über den ganzen Bildschirm. Ein Schritt, den du einschalten kannst: eine Fälligkeit, die mehrmals unbeachtet wieder geklingelt hat, wird zu einem Vollbild-Alarm mit Ton. Den Vollbild-Alarm gibt es nur auf dem Telefon; auf dem Desktop wird die Benachrichtigung dringend, mit dem Alarmton des Systems.

**Klingeln** [Ring]:
Der Ton, mit dem eine Aufgabe klingelt, von sanft bis dringend, oder ein eigener Ton. Wie eine Routine oder Erinnerung klingelt: der Ton, mit dem ihre Fälligkeiten auf jedem Gerät statt mit dessen eigenem Ton klingeln, einer von sechs, die Old Brain Fix mitbringt, von sanft bis dringend, oder ein eigener Ton, eine gewählte Datei oder eine im Editor gemachte Aufnahme, kürzer als 30 Sekunden, als AAC in `.m4a` gespeichert und mit der Routine synchronisiert wie ein Foto, wobei der Gong klingelt, wo er nicht abgespielt werden kann, ohne Ton klingelt jedes Gerät mit seinem eigenen; ihr eigener Abstand für Erneut erinnern statt dem des Geräts; und ihre Eskalation. Ein Gerät mit ausgeschalteten Benachrichtigungen oder in seiner Ruhezeit bleibt trotzdem still, und eine eskalierte Fälligkeit klingelt mit dem Alarmton des Systems. Es gehört zur Routine, ist auf jedem Gerät gleich und wird im Abschnitt Klingeln ihres Editors eingestellt, Erneut erinnern und Eskalation nur in Erweitert.
_Avoid_: Alarm, Klingelton

**Verpasst** [Missed]:
Eine Aufgabe, die weder abgehakt noch bewusst ausgelassen wurde, bis ihre Zeit abgelaufen war. Eine Fälligkeit, die weder erledigt noch ausgelassen wurde: bei einer Routine, wenn ihre nächste Fälligkeit beginnt, bei einer Erinnerung um Mitternacht.
_Avoid_: Überfällig, Übersprungen, Ausgelassen (das ist ein Auslassen, deine Entscheidung)

**Verpasst-Übersicht** [Missed Summary]:
Die Karte, die auflistet, welche Aufgaben du verpasst hast und wie oft; sie zählt, seit du die Karte zuletzt als gesehen markiert hast. Die Karte in der Agenda, die auflistet, was verpasst wurde und wie oft, seit du es zuletzt bestätigt hast. Auf einem Handy lässt sie weg, was verpasst wurde, während „Benachrichtigungen auf diesem Handy“ aus war.

**Nachhol-Benachrichtigung** [Catch-up Notification]:
Ein Hinweis, nachdem dein Gerät aus war, der sagt, wie viele Aufgaben du in der Zeit verpasst hast. Die eine Benachrichtigung, nachdem das Gerät aus oder leer war, die sagt, wie viel in der Zeit verpasst wurde.

**Serie** [Streak]:
Wie oft hintereinander du eine wiederkehrende Aufgabe erledigt hast. Die Folge aufeinanderfolgender Fälligkeiten einer Routine, die erledigt wurden; eine ausgelassene unterbricht sie nicht und zählt nicht mit.

**Einhaltung** [Adherence]:
Wie oft du eine wiederkehrende Aufgabe wirklich erledigt hast, wenn sie fällig war, etwa „92 % in diesem Monat“. Der Anteil der Fälligkeiten einer Routine, die in einem Zeitraum erledigt wurden, ohne die ausgelassenen, die daneben gezählt werden, etwa "92 % in diesem Monat · 3 ausgelassen".

**Startseite** [Dashboard]:
Die Startseite der App, mit einem Knopf für jeden ihrer Teile. Die Seite, mit der die App beginnt, auf dem Telefon und dem Desktop: ein Knopf für jeden Ort der App, Agenda, Bereiche, Personen, Finanzen, Aufräumen, Importe, Einstellungen, Fragen, solange es eingeschaltet ist, und Profil, jeder mit einer Zahl, wo eine sagt, was wartet: die heute fälligen Fälligkeiten, die weder erledigt noch ausgelassen sind, die unsortierten Notizen, die Personen und die Konten. Auf dem Telefon liegt sie eine Wischbewegung links der Agenda, auf dem Desktop ist sie die erste Zeile der Seitenleiste.
_Avoid_: Startbildschirm, Übersicht, Dashboard

**Agenda** [Agenda]:
Die Seite, die zeigt, was heute und in der kommenden Woche ansteht. Die Fälligkeiten von heute, dann gedimmt morgen, mit der Verpasst-Übersicht und der Zahl der unsortierten Notizen obenauf; eine Wischbewegung rechts der Startseite.
_Avoid_: Tagesansicht

**Kalenderseite** [Calendar page]:
Die Seite am Handy, auf der du die App mit deinem Kalender verbindest, damit du deine Termine siehst und die App deine Aufgaben dort einträgt. Die Seite des Telefons für seine Kalender: „Aus deinem Kalender lesen“, das die Termine der gewählten Kalender auf der Agenda zeigt und beim Erfassen den laufenden Termin festhält, und „In deinen Kalender schreiben“, das die Routinen und Erinnerungen in einen Kalender schreibt. Nur auf dem Telefon: Der Desktop hat keine Kalenderseite und zeigt keine Termine.

## Strichlisten

**Strichliste** [Tally]:
Eine Notiz, die zählt, wie viel du von etwas gemacht hast, etwa Liegestütze oder gelesene Seiten. Eine Notiz, die festhält, wie viel von etwas getan wurde, etwa Liegestütze, gelesene Seiten oder Minuten Video: ihr Text ist ihr Name und ihre Beschreibung, und ihr Inhalt ihre Felder, jedes eine Zahl mit Maßeinheit, einem freiwilligen Ziel je Balken und einer Regel für mehrere Sätze oder Einträge in einem Balken (ihre Summe oder der größte), oder ein Abhakfeld, und ihre Einträge, untereinander aufgelistet, der neueste zuerst, und als ein Diagramm je Feld gezeigt, ein Balken je ihrer Balkenlänge, Tag, Woche, Monat oder Jahr, mit der Strichliste eingerichtet, und ihre Zahl der Sätze, anfangs 1: über 1 zählt sie in Sätzen, jeder neue Eintrag beginnt mit so vielen, und sie ist ein Ziel, als „×3“ hinter ihren Zielen gezeigt. Eine Strichliste, die vor der Zahl in Sätzen zählte (obf-1159) oder deren Feld ein anderes multiplizierte (#200), beginnt mit so vielen, wie ihr neuester Eintrag hat, mindestens 2.
_Avoid_: Tracker, Protokoll, Training, Übung, Gewohnheit

**Eintrag** [Entry]:
Ein einzelner Eintrag von etwas, das du zählst, etwa die 20 Liegestütze von heute. Ein Datensatz einer Strichliste: ein Haken für einige ihrer Abhakfelder, ein Wert für einige ihrer Zahlenfelder in jedem ihrer Sätze (eine Reihe, wenn die Strichliste nicht in Sätzen zählt), ein Datum, eine Zeile Text und sein Verfasser.
_Avoid_: Abschnitt (ein Abschnitt ist ein datierter Teil des Textes einer Notiz), Datensatz

**Satz** [Set]:
Ein Durchgang einer Übung, etwa 10 Wiederholungen mit 60 kg, wenn du mehrere Durchgänge aufschreibst. Eine Reihe eines Eintrags über die Zahlenfelder seiner Strichliste, etwa 60 kg × 10 und dann 65 kg × 8, in einer Strichliste, die in Sätzen zählt: Ein Satz wiederholt alle ihre Felder, und verschiedene Übungen sind verschiedene Strichlisten. Ein neuer Eintrag beginnt mit der Zahl der Sätze der Strichliste, jeder mit den Werten des Satzes davor, der erste mit ihren Zielen; „Satz hinzufügen“ beginnt einen weiteren mit den Werten des Satzes davor, und ein Eintrag mit weniger macht die Auswahl einer Einheit trotzdem erledigt und zeigt „2/3 Sätze“; jedes Feld fasst die Sätze eines Eintrags nach seiner Regel zusammen, Wiederholungen als Summe, ein Gewicht als das größte. Ein Eintrag, der festgehalten wurde, als ein Feld ein anderes multiplizierte, etwa 3 Runden × 20 Liegestütze, liest sich als so viele Sätze.
_Avoid_: Runde, Wiederholung, Multiplikator

**Abhakfeld** [Check field]:
Ein Kästchen, das du abhakst, statt eine Zahl einzutragen, jedes Mal wenn du aufschreibst, was du getan hast, etwa „Zimmer geputzt“. Ein Feld einer Strichliste, das in jedem Eintrag ein Kästchen ist, einmal je Eintrag über seinen Sätzen abgehakt; ein Haken zählt als 1, etwa eine Strichliste je Raum für eine Einheit fürs Putzen. Statt eines Diagramms zeigt es die letzten drei Wochen als Raster, eine Zeile je Woche ab dem Ersten Tag der Woche, die aktuelle unten, ein X an jedem abgehakten Tag, wie oft auch immer, für jede Balkenlänge. Die Strichliste zeigt den Tag, an dem es zuletzt abgehakt wurde, „Zuletzt: vor 12 Tagen“, und wie oft es in dieser Kalenderwoche, diesem Monat und diesem Jahr abgehakt wurde, „Diese Woche 1 · diesen Monat 2 · dieses Jahr 3“, die Woche ab dem Ersten Tag der Woche, einer Einstellung der Person, anfangs dem ersten Tag der Region des Geräts, sonst seiner Sprache: jeden Eintrag einmal, nach dem Tag, für den er zählt, so zählt einer, der auf einen früheren Tag gesetzt ist, an diesem Tag und einer nach heute noch nicht (obf-1203). „Treffen mit …“ macht eine Strichliste, nach einer Person benannt, mit einem Abhakfeld „Getroffen“, um festzuhalten, wann du sie getroffen hast: Es wählt eine Person oder legt eine aus dem getippten Namen dort an, wo die Strichliste hinkommt, die erste mit dem Angebot des Bereichs „Personen“, und die Strichliste hält die Beziehung „Getroffen“ zu ihr (obf-1244). Eine früher angelegte Strichliste „Treffen mit“ bleibt unverbunden, bis „Beziehung zu …“ sie verbindet.
_Avoid_: Checkbox, Statuskästchen (ein Statuskästchen ist ein ☐ in einem Text), Zeile

**Einheit** [Session]:
Eine Notiz, die dir jedes Mal ein paar Übungen oder Aufgaben auswählt, aus einer Liste, die du angelegt hast. Eine Notiz, die für jede Fälligkeit ihrer Routinen einige Strichlisten aus ihrem Vorrat auswählt, so viele, wie ihre Anzahl für den Wochentag sagt, nach ihrer Regel: Zufällig, Reihum (in der Reihenfolge des Vorrats, weiter, wo sie stehen blieb) oder Am seltensten (die mit den wenigsten Einträgen zuerst). Die Notiz hält den Vorrat, die Anzahl und die Regel; jede ihrer Routinen, etwa Montag und Mittwoch um 7:00 und Samstag um 10:00, sagt nur, wann sie läuft, und Reihum macht von einem Lauf zum nächsten weiter, auch über die Routinen hinweg. Die Auswahl ist auf allen deinen Geräten und für alle in einem geteilten Bereich dieselbe, und „Noch eine“ tauscht eine davon aus. Eine Fälligkeit davon ist erledigt, sobald jede ausgewählte Strichliste einen Eintrag daraus hat, von wem auch immer, oder wenn du sie abhakst. Ihre Karte und ihre Seite listen ihre bisherigen Läufe, der neueste zuerst, jede Auswahl erledigt oder nicht erledigt.
_Avoid_: Workout, Training, Playlist, Satz (der gehört zu einem Eintrag)

## Konten

**Konto** [Account]:
Eine Notiz, die auflistet, welches Geld auf einem Konto ein- und ausgeht, etwa ein Bankkonto oder das Bargeld im Portemonnaie. Eine Notiz, die das Haushaltsbuch eines Kontos ist, etwa des Girokontos oder des Bargelds im Geldbeutel (obf-1245): ihr Text ist ihr Name und ihre Beschreibung, und ihr Inhalt ihre Währung und ihre Buchungen, neueste zuerst, die letzten fünf und die älteren darunter eingeklappt, ihr Kontostand und je Monat ihre Einnahmen, ihre Ausgaben und die Summe jeder Kategorie. Ihre Währung, ein ISO-4217-Code wie EUR, wird beim Anlegen gewählt, von der Region des Geräts vorgeschlagen, und ändert sich nie. Eine einfache Notiz wird eines am Abzeichen „Art“; ein Konto bleibt ein Konto. Mit mehr als einem gezeigten Konto zeigt seine Seite unter dem Kontostand „Alle Konten“: die Kontostände der Konten in den Listen, außer denen eines geschlossenen gesperrten Bereichs, je Währung addiert, nebeneinander, nie umgerechnet. In einem geteilten Bereich zählen die Buchungen aller. Seine Seite bietet jedem, der eine Buchung hinzufügen darf, neben „Buchung hinzufügen“ „Kontoauszug importieren“ an (obf-1247). Es wird nie zusammengeführt, und das Aufräumen lässt es in Ruhe; ein Paket, eine gesendete Notiz und die anderen Exporte tragen nur seinen Namen und seine Beschreibung. Es hält auch die IBAN des Bankkontos, ohne Leerzeichen gespeichert, in Vierergruppen gezeigt und markiert, wenn ihre Prüfung fehlschlägt, die BIC seiner Bank und seinen Inhaber, und ob es „Meins“ ist (obf-1363), und eine Zahlungskarte (obf-1379). Eine Person hält ein Bankkonto über die Beziehung „Hält“: „Bankkonto hinzufügen …“ im Personen-Editor legt ein Konto dort an, wo die Person ist, nicht „Meins“ und ohne Währung, die es später einmal bekommen kann; seine Karte nennt die Inhaber, „Gehalten von Anna Weber“. Die Suche findet ein Konto an seiner IBAN, mit oder ohne Leerzeichen. Fragen und die KI lesen seine Buchungen, Summen und Bankdaten; ein KI-Auftrag darf eines anlegen, auch eines, das eine Person hält, und seine Importspalten und Bankdaten setzen, geprüft, nie „Meins“, und schreibt und importiert keine Buchung.
_Avoid_: Hauptbuch, Budget, Geldbörse, Zugang (ein Zugang hält ein Passwort)

**Meins** [Mine]:
Der Schalter, der sagt, dass ein Geldkonto in der App dein eigenes ist; nur deine eigenen Konten werden auf der Seite „Finanzen“ zusammengezählt. Der Schalter eines Kontos, der sagt, dass es dein eigenes ist (obf-1363). Nur Konten, die „Meins“ sind, stehen in der Liste der Seite „Finanzen“, in ihrem „Dieser Monat“ und in „Alle Konten“ eines Kontos. Ein Konto, das in „Finanzen“ oder am Abzeichen „Art“ angelegt wird, ist „Meins“, ebenso jedes vorher angelegte; eines, das „Bankkonto hinzufügen …“ an einer Person anlegt, ist es nicht. Ein Konto, das nicht „Meins“ ist, zeigt sich weiter bei seiner Person, unter „Alle Notizen“ und in der Suche. Du schaltest ihn am Konto um; die KI nie.
_Avoid_: eigenes Konto, privat, persönlich (ein persönlicher Bereich ist etwas anderes)

**Zahlungskarte** [Payment card]:
Eine Kredit- oder Debitkarte, in der App gespeichert: ihre Nummer, ihr Ablaufmonat, der Name darauf und ihr Sicherheitscode. Eine Kredit- oder Debitkarte, die ein Konto hält (obf-1379): ihre Nummer, ihr Ablaufmonat, der Name darauf und ihr Sicherheitscode. „Karte hinzufügen …“ in „Finanzen“ legt ein neues Konto an, das „Meins“ ist und nur eine Karte hält, und fragt nach seiner Währung; der Editor jedes Kontos hat einen Abschnitt „Karte“. Die Nummer zeigt sich als „•••• 4821“ und der Code verdeckt, jeweils mit einem Tippen gezeigt und kopiert; auf Android füllt der Autofill-Dienst eine Karte in ein Zahlungsformular, auf dem iPhone und dem Desktop geben Kopierknöpfe jeden Teil. Eine Nummer, deren Prüfung fehlschlägt, bleibt erhalten und wird markiert, und eine Karte nach dem letzten Tag ihres Ablaufmonats wird als „Abgelaufen“ markiert. Die Suche und die KI sehen nur die letzten vier Ziffern der Nummer, nie die ganze Nummer oder den Code, und die KI setzt nie eine Karte; ein Paket und die anderen Exporte lassen sie weg. In einem geteilten Bereich gelten die Regeln eines Zugangs: Alle dort lesen sie, ihr Autor oder ein Verwalter ändert sie.
_Avoid_: Karte allein, wo die Karte einer Notiz gemeint sein könnte, Kreditkarte (eine Debitkarte ist auch eine), CVV oder CVC (sag Sicherheitscode)

**Buchung** [Transaction]:
Ein Eintrag in einem Geldkonto in der App: Geld, das hereinkam oder hinausging, sein Tag und wer es bekam oder gab. Ein Datensatz eines Kontos: ihr Tag, ihr Betrag in der Währung des Kontos, Geld herein oder hinaus (Erhalten oder Ausgegeben), ihr Zahlungspartner, ihre Kategorie und eine Zeile Text, und, wenn ein Kontoauszug sie gebracht hat, die Referenz der Bank für die Buchung, die kein Formular zeigt oder ändert (obf-1247). Der Betrag wird in ganzen kleinsten Einheiten gehalten, Cent bei EUR, keine bei JPY. Ihr Autor oder ein Verwalter ändert oder entfernt sie, wie einen Eintrag einer Strichliste.
_Avoid_: Eintrag (der gehört zu einer Strichliste), Zahlung, Transaktion

**Umbuchung** [Transfer]:
Geld, das zwischen zwei deiner eigenen Konten wandert; es zählt weder als Einnahme noch als Ausgabe. Die eingebaute Kategorie einer Buchung, die Geld zwischen zwei eigenen Konten verschiebt: zwei gewöhnliche Buchungen, Geld aus dem einen und in das andere, jede in „Umbuchung“, die die Summen der Einnahmen und Ausgaben auslassen; der Kontostand zählt sie. Dieselbe Kategorie in jeder Sprache.
_Avoid_: Überweisung (die geht an andere), Transfer

**Zahlungspartner** [Payee]:
Wer das Geld bekommt oder gibt, etwa ein Geschäft oder dein Arbeitgeber.
_Avoid_: Empfänger (bei Einnahmen ist er der Zahler), Gegenkonto

**Kategorie** [Category]:
Wofür Geld ausgegeben oder eingenommen wurde, etwa Essen oder Miete. Wofür das Geld einer Buchung war, etwa Lebensmittel oder Miete, wonach die Monate eines Kontos summiert werden (obf-1246). Du hältst eine Liste davon für alle deine Konten, eine Einstellung von dir auf allen deinen eigenen Geräten, auf der Seite Finanzen unter Kategorien: Sie beginnt mit einem Startpaket (Einkommen, Miete, Lebensmittel, Verkehr, Gesundheit, Versicherungen, Freizeit, Einkäufe), dessen Kategorien du umbenennen oder entfernen kannst, und ein Name, den du im Formular einer Buchung tippst, kommt dazu. Eine Buchung hält den Wert der Kategorie und die Liste ihren Namen, sodass eine Umbenennung an jeder Buchung erscheint, in einem geteilten Bereich auch an denen der anderen; die Buchungen einer entfernten behalten sie. „Umbuchung“ ist eingebaut und nicht in der Liste.
_Avoid_: Schlagwort (das steht im Text einer Notiz), Etikett, Budget

**Zahlungspartnerregel** [Payee rule]:
Die App merkt sich, wofür du an ein Geschäft oder eine Person zahlst, etwa Essen, und trägt es bei späteren Zahlungen selbst ein. Die Kategorie eines Zahlungspartners, gemerkt, wenn du eine Buchung mit diesem Zahlungspartner und einer Kategorie speicherst (obf-1246): Jede spätere Buchung dieses Zahlungspartners, getippt oder importiert, bekommt sie, solange ihre Kategorie noch leer ist, und du kannst sie ändern. Ein Zahlungspartner passt ohne Leerzeichen am Rand und in jeder Schreibung. Eine Einstellung von dir, auf der Seite Finanzen unter Zahlungspartnerregeln mit Entfernen aufgeführt; eine Kategorie zu entfernen entfernt ihre Regeln. Regeln ändern keine schon geschriebene Buchung, und die KI liest sie nie.
_Avoid_: Automatik, Filter, Zuordnung

**Kontoauszug** [Statement]:
Eine Datei deiner Bank, in der alle Geldeingänge und Geldausgänge deines Kontos stehen; die App liest sie auf einmal ein. Der Export der Bank mit den Buchungen eines Kontos, eine CAMT.053-Datei oder eine CSV-Datei, den „Kontoauszug importieren“ einem Konto in einem Schritt als Buchungen hinzufügt (obf-1247). Jeder gebuchte Umsatz oder jede Datenzeile wird eine Buchung, ihre Kategorie aus der Zahlungspartnerregel ihres Zahlungspartners; eine Zeile, die das Konto schon als nicht entfernte Buchung mit demselben Tag, Betrag, Zahlungspartner und derselben Referenz hält, wird übersprungen, sodass ein überlappender Kontoauszug nur die neuen Zeilen hinzufügt. Der Import sagt, wie viele hinzugefügt, übersprungen und abgelehnt wurden, und bietet Rückgängig an, das die hinzugefügten entfernt.
_Avoid_: Bankabgleich, Hochladen, CSV-Import (ein Kontoauszug kann CAMT sein), Sicherung

**Importspalten** [Import columns]:
Welcher Teil jeder Zeile in der Datei einer Bank das Datum ist, welcher der Betrag und welcher die anderen Angaben. Welche Spalten der CSV-Kontoauszüge eines Kontos das Datum, den Betrag und, wenn gewählt, den Zahlungspartner und den Text halten, nach ihren Namen in der Kopfzeile (obf-1247). Die App fragt beim ersten CSV-Import eines Kontos danach und schlägt Namen vor, und fragt erst wieder, wenn eine Datei mit ihnen nicht lesbar ist. Eine Einstellung von dir für dieses Konto, auf allen deinen eigenen Geräten, denn jeder exportiert von seiner eigenen Bank. Die KI darf sie lesen und setzen, geprüft.
_Avoid_: Zuordnung, Spaltenreihenfolge, Format

## Checklisten und Einkaufslisten

**Checkliste** [Checklist]:
Eine Notiz mit Zeilen zum Abhaken, etwa eine Packliste. Eine Notiz, deren Zeilen abgehakt werden, etwa eine Packliste: ihr Text ist ihr Name und ihre Beschreibung über den Zeilen, jede Zeile hat ihr Kästchen, und eine Zeile kann eine Gruppe von Zeilen unter sich haben, höchstens zwei Ebenen. Jede Zeile einer Gruppe abzuhaken hakt die übergeordnete Zeile ab, die übergeordnete Zeile abzuhaken hakt ihre ganze Gruppe ab, und den Haken einer Zeile der Gruppe wegzunehmen nimmt auch den der übergeordneten Zeile weg. Eine Notiz ist höchstens eines von Strichliste, Checkliste und Einkaufsliste; sie wird wieder eine einfache Notiz mit jeder Zeile als Zeile ihres Textes, oder eine Einkaufsliste ihrer Zeilen, die abgehakten durchgestrichen. Eine Routine oder Erinnerung aus einer Checkliste beginnt jede Fälligkeit ohne abgehakte Zeile, auf allen deinen Geräten und für alle in einem geteilten Bereich gleich; die Fälligkeit ist erledigt, sobald jede Zeile für sie abgehakt ist, von wem auch immer, oder wenn du sie abhakst. Die Agenda zeigt heute jede Checkliste ohne Routine oder Erinnerung, die offene Zeilen hat, mit ihrem Namen und jeder offenen Zeile darunter, dazu den heute abgehakten Zeilen, den Tag über durchgestrichen, als eine Reihe mit der Zahl, etwa „Vor der Reise: 3 von 7 offen“, oder gar nicht, wie du es unter „Auf der Agenda zeigen“ für sie gewählt hast: eine Wahl nur für dich, auf deinen eigenen Geräten gehalten wie eine eigene Anzeige, sodass in einem geteilten Bereich jede Person für ihre eigene Agenda entscheidet.
_Avoid_: To-do-Liste, Aufgabenliste, Todo

**Einkaufsliste** [Shopping List]:
Eine Notiz mit Zeilen zum Abhaken, die nach einer Zeit, die du einstellst, wieder offen sind, etwa Milch jede Woche. Eine Notiz, deren Zeilen eine Weile nach dem Abhaken wiederkommen, etwa für den Wocheneinkauf: ihr Text ist ihr Name und ihre Beschreibung über den Zeilen, und ihre Zeilen haben keine Gruppen. Die offenen Zeilen behalten die Reihenfolge, in der sie eingegeben wurden, eine neue Zeile kommt ans Ende. Jede Zeile hat ihre Wiederkehr, auf einem Abzeichen an ihrem Ende („—“, „4W“, „3M“): keine, Einmal oder eine Zahl von Tagen, Wochen, Monaten oder Jahren; eine neue Zeile hat keine. Eine Zeile abzuhaken streicht sie durch und schiebt sie zu den durchgestrichenen ans Ende, die am frühesten wiederkommende zuerst und die ohne Wiederkehr zuletzt (#328), daneben, wann sie wiederkommt („in 3 Tagen“); mit Beginn dieses Tages nach der Uhr des Geräts ist sie wieder offen, an ihrem Platz: so viele Tage oder Wochen später, oder am selben Tag des Monats so viele Monate oder Jahre später, am letzten Tag des Monats, wenn er kürzer ist. Eine Zeile ohne Wiederkehr bleibt durchgestrichen, bis eine eingestellt ist, die dann ab ihrem Abhaken zählt. Eine Zeile mit Einmal ist nach dem Abhaken weg. Einen Namen hinzuzufügen, den die Liste schon hat, in beliebiger Schreibung und mit Leerzeichen davor oder danach, fügt nichts hinzu: eine durchgestrichene oder weggegangene Zeile dieses Namens kommt sofort wieder, an ihrem Platz, und eine offene bleibt. Sie wird aus einer Notiz gemacht und wieder eine einfache Notiz wie eine Checkliste, die durchgestrichenen Zeilen mit „✓ “ davor, oder eine Checkliste ihrer Zeilen, die durchgestrichenen abgehakt. Eine Routine oder Erinnerung aus ihr ist nur erledigt, wenn du sie abhakst. Die Agenda zeigt heute jede Einkaufsliste mit offenen Zeilen so, wie du es mit „Auf der Agenda zeigen“ für sie gewählt hast: eine Reihe mit der Zahl ihrer offenen Zeilen, etwa „Wocheneinkauf: 4 offen“, so ist es voreingestellt; jede offene Zeile in einer eigenen Reihe, dort abhakbar, wobei eine heute abgehakte Zeile den Tag über durchgestrichen bleibt; oder gar nicht. Eine Liste ohne offene Zeilen zeigt sie nur mit den heute abgehakten Zeilen, in eigenen Reihen. Die Wahl ist nur für dich, auf deinen eigenen Geräten gehalten wie eine eigene Anzeige, sodass in einem geteilten Bereich jede Person für ihre eigene Agenda entscheidet; eine Liste, für die niemand gewählt hat, beginnt so, wie die frühere Einstellung des Geräts für alle Einkaufslisten sie zeigte. Eine einfache Notiz kann mit „Zu einer Einkaufsliste hinzufügen“ im Notiz-Editor und im Notiz-Dialog in eine Einkaufsliste gehen (#352): jede ihrer Zeilen wird eine Zeile der Liste, und die Notiz bleibt nicht. Eine Notiz mit einer Aufnahme bleibt als Abschnitt an der Liste, ihre Aufnahme dort zum Nachhören, und die im Transkript gesprochenen Dinge werden Zeilen: getrennt an Kommas, an „und“ und „and“ und an den Pausen, die Whisper markiert, einmal hinzugefügt, sobald die Aufnahme transkribiert ist, auch wenn das Sprachmodell später kommt (#311).
_Avoid_: Einkaufszettel, Dauerliste

**Zeile** [Line]:
Eine Zeile einer Liste, die du abhaken kannst. Eine Zeile einer Checkliste oder Einkaufsliste: ein Text, ob sie abgehakt ist, und ihr Platz, oben oder, auf einer Checkliste, in der Gruppe der Zeile darüber; auf einer Einkaufsliste auch ihre Wiederkehr. Jedes Abhaken und jedes Zurücknehmen davon ist ein Eintrag für sich; der Text der Notiz wird dabei nie geändert.
_Avoid_: Punkt, Aufgabe, To-do, Eintrag (das ist einer Strichliste)

## Menschen und Geräte

**Gerät** [Device]:
Ein Handy oder Computer, auf dem die App installiert ist. Eine Installation der App, auf einem Handy oder einem Computer. Die meisten Einstellungen gehören zu einem Gerät und werden nie abgeglichen; die Einstellungen der Person, Einfach oder Erweitert und „Notiz in den Papierkorb legen, wenn ihre einmalige Erinnerung erledigt ist“, werden mit ihren eigenen Geräten abgeglichen.

**Koppeln** [Pairing]:
Zwei Handys, zwei Computer oder zwei Menschen miteinander verbinden, damit sie Notizen sicher austauschen können. Zwei Geräte oder eine Person miteinander bekannt machen, persönlich oder per Code, wobei sie die Schlüssel bekommen, die sie brauchen.

**Adresse von Hand** [Address by hand]:
Der Name oder die Nummer, unter der du eines deiner eigenen Geräte erreichst, von dir eingetippt, wenn die App das Gerät nicht von selbst findet. Eine Adresse, die du für ein gekoppeltes eigenes Gerät eintippst, etwa seinen Tailscale-Namen, an der der Abgleich es über ein VPN erreicht, wenn das lokale Netz es nicht findet. Eine Einstellung des Geräts, das sie hat, nie abgeglichen; das gemerkte Zertifikat entscheidet weiter, ob das Gerät, das dort antwortet, das gekoppelte ist.
_Avoid_: Fernzugriff, Relay, Serveradresse

**Geteilter Bereich** [Shared Area]:
Eine Gruppe von Notizen, die andere Menschen mit dir sehen und ändern; alles außerhalb bleibt privat. Ein Bereich, den andere Menschen mit abgleichen. Alles außerhalb bleibt privat.

**Änderungs-Stupser** [Changes Nudge]:
Der Hinweis, dass Menschen, mit denen du teilst, deine neuesten Änderungen noch nicht bekommen haben. Der Hinweis, dass Menschen, die über Bündel abgleichen, Änderungen fehlen, etwa „Änderungen für Bob und Carol“. Er kommt 30 Minuten nach der ersten Änderung, die noch kein Bündel für sie trug, einer für alle, die warten, und kommt wieder wie der Stupser, bis an jede von ihnen ein Bündel ging. Ihn zu öffnen schickt jeder Person ihr Bündel.
_Avoid_: Erinnerung (das ist etwas anderes), Abgleich-Erinnerung

**Verwalter** [Manager]:
Jemand, der in einer geteilten Gruppe von Notizen alles darf. Eine Person, die in einem geteilten Bereich alles darf.

**Mitglied** [Member]:
Jemand, der in einer geteilten Gruppe von Notizen Notizen hinzufügen und Dinge abhaken darf, aber nicht alles ändern. Eine Person in einem geteilten Bereich, die Notizen hinzufügen und ergänzen, Fälligkeiten und Frösche abhaken, Zeilen jeder Checkliste und Einkaufsliste hinzufügen und abhaken und den Zustand jedes Statuskästchens ändern darf, aber keine Routinen, Erinnerungen, Frösche, Notizen anderer oder die Zeilen ihrer Checklisten und Einkaufslisten ändern.
_Avoid_: Gast, Betrachter

**Gesendete Notiz** [Sent Item]:
Eine einzelne Notiz, als Datei an einen anderen Menschen geschickt, der die App benutzt. Eine einzelne Notiz mit ihren Routinen oder Erinnerungen, als Datei an einen anderen Menschen mit Old Brain Fix geschickt, außerhalb jedes geteilten Bereichs, mit „An eine Person senden“. Wer sie bekommt, sieht sie vorher an und nimmt sie an; wer sie geschickt hat, kann später eine Aktualisierung oder eine Absage nachschicken.
_Avoid_: Einladung, Teilen (Mit einer App teilen gibt eine Notiz an eine andere App), Paket (ein Paket gibt Kopien, und nichts verbindet sie zurück), Bündel (ein Bündel ist ein Weg zum Abgleichen)

**Mit einer App teilen** [Share to an app]:
Eine Kopie der Notiz an eine andere App schicken, etwa an einen Messenger oder ein E-Mail-Programm. Eine Kopie einer Notiz an eine andere App geben, etwa einen Messenger oder die Mail: ihren Text und ihre Abschnitte, jeden unter seinem Datum, mit HTML neben dem Markdown eines formatierten Texts, und ihre Fotos und Aufnahmen als Dateien. Auf dem Handy bekommt sie das Teilen-Menü; am Computer legen „Als Text kopieren“ und „Als Markdown speichern …“ dasselbe in die Zwischenablage oder in eine Datei. Eine kopierte Checkliste oder Einkaufsliste, „Text kopieren“ auf dem Handy und „Als Text kopieren“ am Computer, legt dazu ihre Zeilen nach ihrem Text als Markdown-Aufgaben ab (#323), `- [ ] Milch` und `- [x] Eier`, die durchgestrichenen Zeilen einer Einkaufsliste abgehakt. „Kopieren“ im Vollbild einer Tabelle legt nur diese Tabelle in die Zwischenablage, als HTML-Tabelle neben ihrem Markdown (#324). Von der anderen App kommt nichts zurück, und nichts davon wird abgeglichen.
_Avoid_: Gesendete Notiz und „An eine Person senden“ (damit geht eine Notiz an einen anderen Menschen mit Old Brain Fix), Paket (ein Paket gibt einem anderen Menschen mit Old Brain Fix Kopien), Geteilter Bereich, Exportieren

**Paket** [Pack]:
Eine Datei mit Kopien ausgewählter Notizen, die jemand anderes mit der App öffnet und behält. Eine Datei mit Kopien von Notizen aus einem Bereich, einem Thema oder einer Notiz, gemacht mit „Als Paket exportieren…“ und über einen beliebigen Messenger weitergegeben; wer sie bekommt, öffnet sie mit der App und behält die Kopien als eigene. Beide sehen denselben Baum dessen, was darin ist, und wählen aus, was mitgeht: jede Notiz mit dem, was sie ist (ihr Text, ihre Abschnitte, ihre Art, ihre Routinen und Erinnerungen, ein offener Frosch), nie die Einträge ihrer Strichliste, Haken, Erledigt-Haken, ihr Erfassungskontext oder ihr Verlauf; ihre Fotos, Aufnahmen, Fototexte und Transkripte jedes für sich; und unter einer Einheit die Strichlisten, aus denen sie anderswo wählt. „Mein Profil beifügen“ signiert es mit dem Profil der Person, die es schickt; ohne Haken bei „Als meine übernehmen“ behält jede Notiz eine Plakette, von wem sie kam, etwa „Von Ann“, bis du sie entfernst. Die Kopien landen in neuen Bereichen und Themen, nie in einem, den es schon gibt; nichts verbindet sie zurück, aktualisiert oder sagt sie ab.
_Avoid_: Gesendete Notiz (eine Notiz, verschlüsselt, gehört der Person, die sie schickt), Mit einer App teilen, Import, Bündel (ein Bündel ist ein Weg zum Abgleichen), Exportieren (in der App heißt die Aktion „Als Paket exportieren…“)

**Profil** [Profile]:
Der Name und das Bild, unter denen ein Mensch in der App zu sehen ist. Ein Mensch, wie die App ihn zeigt: ein Name und ein Bild, unter einer eigenen Kennung. Jeder Mensch hat ein Profil für alle seine Geräte.
_Avoid_: Konto, Benutzer, Avatar (das Bild ist nur ein Teil davon)

**AXT-Schlüssel** [AXT key]:
Ein geheimer Schlüssel, der nur auf deinen Geräten liegt und ihre Dateien unterschreibt, damit andere Apps prüfen können, dass sie von dir stammen. Der Schlüssel, der jede AXT-Datei signiert, die deine Geräte schreiben, einer pro Profil (obf-1254), sodass andere Apps dich als einen Absender sehen, gleich welches Gerät die Datei schrieb. Er entsteht mit der ersten AXT-Datei, geht nur auf deine eigenen Geräte und in ihre Sicherungen und nie zu jemand anderem.
_Avoid_: Geräteschlüssel (jedes Gerät signiert seine Einträge mit einem eigenen Schlüssel), Sicherungsschlüssel

**Bekannter Absender** [Remembered sender]:
Eine andere App, der du erlaubt hast, dir ihre Daten zu schicken, ohne jedes Mal zu fragen. Eine App, deren AXT-Einträge du mit angehaktem „Von diesem Absender immer übernehmen“ angenommen hast, als ihre erste Datei aufging oder ihre erste Verbindung aus der Nähe kam (obf-1033). Ihre späteren Dateien werden beim Öffnen übernommen, nach Unsortiert, ohne Nachfrage; nur der Schlüssel, der einen Eintrag gesendet hat, darf die daraus übernommene Notiz ändern oder löschen. Gemerkt nur auf diesem Gerät. Jeder Eintrag wird zur Notiz: ein Termin zu einer Notiz mit Erinnerung, eine Aufgabe zu einer mit Erinnerung oder Routine, eine Person zu einer Person, jeder andere Typ zu einer Notiz, die seine Felder mit ihren Namen zeigt, in Unsortiert; Verknüpfungen zwischen Einträgen werden zu Beziehungen.
_Avoid_: vertraute App, Kontakt (eine Person ist eine Notiz), gekoppeltes Gerät (Koppeln verbindet deine eigenen Geräte)

**App in der Nähe** [App nearby]:
Eine andere App im selben WLAN oder Heimnetz, die mit dieser App Daten austauscht, nachdem eine der beiden Apps den QR-Code der anderen gescannt hat. Eine andere App im selben lokalen Netz, die mit Old Brain Fix AXT-Einträge über eine direkte Verbindung austauscht, nachdem eine den QR-Code der anderen gescannt hat (obf-1033): „Von einer App in der Nähe übernehmen“ zeigt den Code und übernimmt, was hereinkommt, wie die Datei eines bekannten Absenders; „An eine App in der Nähe senden…“ scannt den Code der anderen App, auf dem Desktop eingefügt als Text, und sendet die gewählten Notizen wie eine AXT-Datei. Nichts geht über das Internet; der Code ist nur zu sehen, solange die Seite offen ist.
_Avoid_: Abgleich im lokalen Netz (der Abgleich ist zwischen deinen eigenen Geräten), Relay, Koppeln

**Eigene Anzeige** [Override]:
Ein Name oder Bild, das nur du für einen anderen Menschen verwendest, etwa „Mama“. Ein Name oder Bild, das du dem Profil eines anderen Menschen nur für dich gibst, etwa "Mama". Es bleibt auf deinen eigenen Geräten.
_Avoid_: Spitzname, Kontaktname

**Menschen** [People]:
Alle Menschen, die deine App mit Name und Bild kennt. Alle Profile, die deine Geräte kennen, aufgelistet auf der Profilseite.
_Avoid_: Kontakte, Freunde

**Profilkarte** [Profile card]:
Dein eigener Name und dein Bild, an jemand anderen geschickt, damit dessen App dich erkennt. Das eigene Profil eines Menschen, als kleine Datei mit Bild über einen beliebigen Messenger geschickt oder ohne Bild als QR-Code gezeigt. Wer sie öffnet, hat den Menschen unter Menschen, nicht bestätigt, außer der QR-Code wurde vor Ort gescannt; sie teilt nie einen Bereich.
_Avoid_: Visitenkarte, Kontaktkarte, Einladung

**Blockieren** [Block]:
Einen Menschen aussperren: Alles, was er geschrieben hat, wird von deinen Geräten gelöscht, und Neues von ihm wird nicht mehr gezeigt. Was du mit einer Person tust, deren Geschriebenes du nie wieder sehen willst: Auf allen deinen eigenen Geräten wird alles gelöscht, was sie geschrieben hat, und nichts Neues davon wird behalten, gezeigt oder weitergegeben, in keinem geteilten Bereich und von keinem Gerät, das es weiterreicht, und keine gesendete Notiz von ihr wird gezeigt; nur ihre Erledigt-Haken bleiben, ohne ihren Namen und ihr Bild. Die Person erfährt es nicht. Einen Verwalter eines geteilten Bereichs zu blockieren heißt, diesen Bereich zu verlassen. Hebst du die Blockierung auf, kommt ihr Geschriebenes wieder.
_Avoid_: Sperren, Stummschalten, Ignorieren

**Konflikt** [Conflict]:
Zwei verschiedene Fassungen derselben Notiz: Du hast sie auf zwei Geräten geändert, bevor ein Gerät die Änderung des anderen bekommen hatte; du wählst, welche bleibt. Zwei Fassungen desselben von Hand bearbeiteten Feldes, auf verschiedenen Geräten geschrieben, ohne dass eines das andere gesehen hatte. Bis dahin zeigt sich die neueste; du wählst, welche bleibt.
_Avoid_: Zusammenstoß, Merge-Konflikt

**Ausstehende Änderungen** [Pending Changes]:
Änderungen, die als Vorschau gezeigt werden und nur bleiben, wenn du sie annimmst. Änderungen, die du siehst, als wären sie behalten, die aber erst behalten werden, wenn du sie annimmst; lehnst du ab, bleibt nichts zurück. Was du in der Zwischenzeit bearbeitest, gewinnt beim Annehmen. Gilt für eine KI-Aufgabe, einen aus der Ferne angebotenen Bereich und die gesendete Notiz einer fremden Person bis „Zeigen“.
_Avoid_: Entwurf, Zwischenstand, Vorschau (eine Vorschau zeigt, ohne etwas zu behalten)

**KI-Aufgabe** [AI Task]:
Eine Aufgabe, die du einer KI gibst, etwa Tippfehler in deinen Notizen zu verbessern. Eine Arbeit, die du über den KI-Port des Computers einem KI-Modell deiner Wahl gibst, etwa Tippfehler zu beheben oder alles über ein Thema zu entfernen, oder was ein Modell ändert, wenn du es in der Fragen-Ansicht darum bittest, etwa das Neue abzulegen. Alles, was sie ändert, ist eine ausstehende Änderung; was über den KI-Port kommt, prüfst du zusammen, wenn du sagst, dass die Aufgabe fertig ist, und nimmst es als Ganzes an oder lehnst es ab; was Fragen ändert, steht unter seiner Antwort, wo du es auch einzeln annimmst oder ablehnst (obf-1418). Eine nach der anderen; der Abgleich wartet so lange.
_Avoid_: Agent, Assistent, Chat, KI-Modus

**Fragen-Ansicht** [Ask panel]:
Wo du am Computer eine Frage zu deinen Notizen stellst und eine KI mit Hilfe deiner Notizen antwortet. Wo du den Computer zu deinen Notizen fragst (KI ▸ Fragen …): Die Frage geht an einen Anbieter, den du mit deinem eigenen API-Schlüssel eingetragen hast, Anthropic oder einen OpenAI-kompatiblen wie ein lokales Ollama, dessen Modell die Notizen über die Werkzeuge des KI-Ports sucht und liest und mit Links zu den Notizen antwortet, aus denen es die Antwort hat. Gesendet wird nur, was das Modell findet und liest, nie was vor KI verborgen ist. Das Fragen hält keinen Abgleich an; eine Änderung des Modells, etwa das Ablegen des Neuen, wartet unter der Antwort, bis du sie annimmst oder ablehnst (obf-1418), solange über dem Fragefeld „Darf Notizen ändern“ gewählt ist, wie anfangs am Computer; bei „Nur lesen“ daneben liest das Modell nur (obf-1419). Eine Antwort ist weg, sobald du die Ansicht verlässt, außer du behältst sie als Notiz. Die Seite Fragen auf dem Handy fragt genauso, direkt: Jedes Gerät hat seinen eigenen Anbieter mit Adresse, Schlüssel und Modell, auf ihm eingetragen und nie abgeglichen, und das Modell des Handys sucht und liest die Notizen des Handys über Werkzeuge, die nur lesen. Das Modell wird auf einer Plakette am Fragefeld gewählt, am Desktop links daneben, auf dem Handy darüber, aus denen, die der Anbieter listet, oder in „Anderes Modell …“ eingetippt, und für jede spätere Frage auf diesem Gerät gefragt, bis ein anderes gewählt wird; ein x nimmt ein Modell nur auf diesem Gerät aus der Liste (obf-1249). Neue Unterhaltung legt die Fragen und Antworten unter Unterhaltungen ab, höchstens 50, nur auf diesem Gerät, und von dort öffnest du eine wieder (obf-1232). Das Handy nennt vor der ersten Frage an einen Anbieter diesen und was gesendet wird und fragt nach deiner Erlaubnis.
_Avoid_: Chat, Assistent, Copilot, KI-Suche

## Privatsphäre

**App-Sperre** [App Lock]:
Eine Sperre für die App, die du einschalten kannst: Zum Lesen deiner Notizen musst du entsperren; neue Notizen kannst du ohne Entsperren schreiben. Eine optionale Sperre vor dem Stöbern in der App. Das Erfassen braucht sie nie.

**Bereichssperre** [Area Lock]:
Eine wählbare Sperre für eine Gruppe von Notizen, die auch bei geöffneter App verschlossen bleibt. Eine optionale Sperre auf einem einzelnen Bereich, die zu bleibt, auch während die App offen ist.

**Maskiert** [Masked]:
Wie eine Aufgabe aus einer Gruppe von Notizen, die du gesperrt hast, in Weckern erscheint: nur „Private Routine“ und die Uhrzeit, nie ihr eigener Text. Wie eine Fälligkeit aus einem gesperrten Bereich in Alarmen und in der Agenda erscheint, wenn ihr Bereich das so will: "Private Routine, 08:00", trotzdem abhakbar.

**Vor KI verborgen** [Hidden from AI]:
Eine Einstellung an einer Notiz oder einer Gruppe von Notizen, die jede KI, die du mit der App nutzt, davon abhält, sie zu lesen. Eine Markierung, die du auf einen Bereich oder eine einzelne Notiz setzt, auf dem Handy oder am Computer, nur für deine eigenen Geräte: Für die KI (eine KI-Aufgabe, das Fragen am Computer) gibt es die Notiz, jede Notiz des Bereichs und ihre Ergänzungen, Routinen, Erinnerungen, Frösche, Zeilen und #Wörter nicht, nicht einmal als Anzahl. Verborgen und geteilt schließen sich aus: In einem geteilten Bereich wird die Markierung nicht angeboten, und was verborgen ist, wird weder in einen geteilten Bereich abgelegt noch mit einer Notiz eines geteilten Bereichs zusammengeführt, geteilt, gesendet oder in ein Paket gelegt, bis du die Markierung abnimmst. Du selbst siehst und exportierst es wie immer.
_Avoid_: privat, geheim, ausgeschlossen, gesperrt (eine Bereichssperre ist etwas anderes)

**Zugang** [Login]:
Eine Notiz, die ein Passwort mit dem Benutzernamen und der Webseite aufbewahrt, zu der es gehört. Eine Notiz, die ein Passwort aufbewahrt (obf-1195): Ihr Text ist ihr Name und ihre Beschreibung, und ihr Inhalt ihre Adressen (Webadressen, Domains und Apps), ihr Benutzername, ihr Passwort, ihr Einmalcode und ihre Passkeys, Ende-zu-Ende synchronisiert wie jede Notiz. Eine einfache Notiz wird am Abzeichen „Art“ zu einem: Ihre Zeilen, die mit „user:“, „pass:“, „otp:“ oder „url:“ beginnen (oder „Benutzername:“, „Passwort:“, „Kennwort:“, „login:“, „email:“, „pw:“ und ähnlich, mehrere in einer Zeile nach einem Komma), und ihre Zeilen, die eine Webadresse sind, füllen diese, der Rest bleibt ihr Name und ihre Beschreibung; zurück zur einfachen Notiz sind sie wieder Zeilen ihres Textes, das Passwort in einem formatierten Text verdeckt. Zugang anlegen… unter Diese Notiz tut dasselbe mit Webadresse, Benutzername und Passwort, unter ihren Zeilen gewählt oder getippt (obf-1287). Das Passwort, der Einmalcode und die Passkeys liegen nie in ihrem Text: Die Suche und die KI finden einen Zugang über seinen Namen, seine Beschreibung, seinen Benutzernamen und seine Adressen, nie über ein Geheimnis, und die KI erfährt nur, ob er eines hat. Der Verlauf zeigt jede Änderung des Passworts verdeckt, bis man darauf tippt. Ein Export (Text kopieren, Mit einer App teilen, An eine Person senden, Als Paket exportieren…, Als AXT-Datei exportieren…, Als Markdown speichern …, der Markdown-Ordner) fragt einmal, ob die Passwörter und Einmalcodes seiner Zugänge mitgehen, Nein vorgewählt: ohne sie geht ein Zugang mit Name, Beschreibung, Benutzername und Adressen (obf-1200); eine Sicherung enthält alles. Wenn der erste Zugang entsteht, bietet die App einen Bereich für Passwörter an, mit Bereichssperre und vor KI verborgen. Ein Import des CSV-Exports eines Passwortmanagers macht aus jeder seiner Zeilen einen Zugang.
_Avoid_: Passworteintrag, Konto (ein Konto hält Buchungen), Anmeldedaten, Eintrag (der gehört zu einer Strichliste)

**Einmalcode** [One-time code]:
Ein Code aus sechs oder acht Ziffern, der sich alle 30 Sekunden ändert und den manche Webseiten nach dem Passwort verlangen. Der zweite Faktor, den ein Zugang aufbewahrt (obf-1196): ein Code aus 6 oder 8 Ziffern, der alle 30 Sekunden wechselt oder so oft, wie seine Website es sagt, berechnet aus einem Geheimnis, das die Website als QR-Code oder als „otpauth://“-Link gibt (TOTP, mit SHA1, SHA256 oder SHA512). Das Handy nimmt ihn, indem es den QR-Code scannt, oder aus einem eingefügten Link, der Computer aus einem eingefügten Link oder dem getippten Geheimnis; der Zugang zeigt den aktuellen Code mit den Sekunden, die er noch gilt, auch auf seiner Karte in der Detailansicht (obf-1294). Ein Code nach Zähler (HOTP) wird nicht genommen. Das Geheimnis geht nie an die KI oder in die Suche, und ein Export nimmt es nur mit, wenn man es so sagt.
_Avoid_: OTP, 2FA-Code, Token, TAN

**Sicherung** [Backup]:
Eine geschützte Kopie von allem in der App, als Datei gespeichert, die sich nur mit deinem langen Passwort öffnen lässt. Eine verschlüsselte Datei mit allem, was auf einem Gerät ist, geöffnet mit einer Passphrase. Eine aus einem Ordner stellt das Gerät ganz wieder her, mit seinen Sperren, Ordnern und gekoppelten Geräten; die Kopie bei Google lässt diese zurück.

**Nachfolger** [Successor]:
Das neue Gerät, das den Platz eines alten einnimmt, nachdem du deine Sicherung darauf zurückgespielt hast. Das Gerät, auf dem eine Sicherung wiederhergestellt wurde, so wie die gekoppelten Geräte des alten es sehen: Es behält eine eigene Identität, und sie nehmen es an die Stelle des alten, durch eine Erklärung, die der Schlüssel des alten Geräts unterschrieben hat.

**Wiederherstellungsblatt** [Recovery Sheet]:
Ein Blatt zum Ausdrucken mit einem Schlüssel, der deine Sicherungen öffnet, wenn du ihr Passwort nicht mehr weißt. Eine druckbare Seite mit dem Wiederherstellungsschlüssel für die Sicherungen all deiner Geräte, für eine Schublade oder einen Passwortmanager. Eine pro Profil.

**Nachlasskontakt** [Legacy Contact]:
Ein Mensch, den du benennst, damit er nach deinem Tod an deine gesicherten Notizen kommt. Ein Gerät einer anderen Person, das du benennst, damit sie deine Sicherungen öffnen kann, wenn du nicht mehr da bist. Immer wenn es eines deiner Geräte trifft, bekommt es die neueste Sicherung, für es noch einmal versiegelt, und behält nur die neueste; es öffnet sie nur zusammen mit dem Nachlassblatt dieses Kontakts, alle Sperren eingeschlossen. Mehrere lassen sich benennen, auf dem Handy und am Computer; wer entfernt wird, dessen Blatt öffnet nichts, was danach kommt, und sein Gerät löscht die Kopie, die es hält (ADR 0066).
_Avoid_: Erbe, Notfallkontakt, Vertrauenskontakt, Nachfolger (das ist dein eigenes wiederhergestelltes Gerät)

**Nachlassblatt** [Legacy Sheet]:
Ein Blatt zum Ausdrucken für den Erben deiner Notizen, mit einem Schlüssel, den er zum Öffnen braucht. Eine druckbare Seite für einen Nachlasskontakt mit einem eigenen Schlüssel, getrennt von dem des Wiederherstellungsblatts. Weder das Blatt noch das Gerät des Kontakts öffnet allein etwas.
_Avoid_: Wiederherstellungsblatt (es öffnet deine eigenen Sicherungen)

**Nachlass** [Legacy space]:
Was der erbende Mensch sieht, nachdem er deine Sicherung geöffnet hat: deine Notizen, getrennt von seinen eigenen. Was das Gerät eines Nachlasskontakts aus einer Kopie macht, sobald das Nachlassblatt sie öffnet, gezeigt als „Nachlass“ und der Name der Person: ihre Sicherung in einen eigenen Speicher neben dem des Kontakts wiederhergestellt, mit allen Rechten und allen Sperren offen. Er bleibt getrennt von den eigenen Bereichen des Kontakts; ein Bereich daraus, der übernommen wird, wird ein neuer eigener Bereich des Kontakts, mit Zugängen und Dateien, ohne Routinen, Erinnerungen und Frösche. Nichts davon wird synchronisiert, gekoppelt, im Namen der Person verschickt oder klingelt; Schließen löscht ihn, und die gehaltene Kopie öffnet sich wieder (ADR 0066).
_Avoid_: Erbschaft, Archiv, geerbte Bereiche, Wiederherstellen (das macht das Gerät des Kontakts zu dem der Person)
