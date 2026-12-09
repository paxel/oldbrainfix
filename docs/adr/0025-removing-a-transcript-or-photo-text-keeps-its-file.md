# Removing a Transcript or Photo Text keeps its file; only the owner removes one

A Transcript or Photo Text is the machine's suggestion and stays read-only (#110). The user takes it over into the Note's own text instead of editing it: "Replace Note text" and "Append to Note text" are an edit of the Note's text (`edit`, ADR 0002), nothing of their own. The generated text can then be removed, and made again while its file is there.

## Removing

Removing is an edit to the Note, like removing a recording or photo (ADR 0020): `transcript:<hash>` or `ocr:<hash>` set to null, a version 1 entry with no key of its own, signed, synced and won by latest wins like any other. The recording or photo is not touched. Search no longer finds the text. The Note lists the hash among `removedTranscripts` or `removedPhotoTexts` (`removed_transcripts`, `removed_photo_texts`), and `untranscribed` and `unreadPhotos` leave it out, so no Device makes the text again on its own. Null now means removed; absent still means not made yet, and empty still means nothing was found.

Both cores offer `mayRemoveTranscript` / `mayRemovePhotoText` and `removeTranscript` / `removePhotoText` on Notes (`may_remove_transcript` … in Rust), for a Note or a merged Note shown as a Section. They refuse a text that is missing or empty, and the text of a recording or photo that was removed: that text is all the Note keeps of it. They also refuse it on a Note this Device may not change (`mayChange`).

Transcribing or reading again writes the new result with `setTranscript` / `setPhotoText` as before, which replaces the text and ends a removal. The apps offer it while the file is on this Device and the Note is this Device's to change.

## Roles

ADR 0013 lets a Member add Transcripts and Photo Texts to any Note, since the machine on any Device writes them. That now holds only for a text: a null under `transcript:` or `ocr:` is judged as any other edit of the Note, so a Member's removal on another person's Note is ignored on every Device. Writing a text over another one stays allowed to a Member at the level of the log, as before; the apps offer transcribing and reading again only where `mayChange` holds.

## Older versions

An older version reads the null as absent: the recording or photo has no text, so it does not show one and search does not find it, but it transcribes or reads the file again when it holds the bytes and the model, and the new text then reaches every Device. An older version also judges a Member's removal as a text a Member may add, so on it such a removal counts.

## Removed files (obf-1084)

Amended by obf-1084 (ADR 0020): removing a recording or photo now puts its text into the Note's text and removes the Transcript or Photo Text with it, so a text with no file left exists only on Notes whose file was removed before. Refusing to remove that text stays as it was.

## The Transcript of a removed recording (obf-1207)

Amended by obf-1207 (ADR 0020): removing a recording keeps its Transcript beside the Note again, and that Transcript may now be removed too: `mayRemoveTranscript` / `removeTranscript` (`may_remove_transcript` / `remove_transcript`) take the hash of a recording among `removedRecordings` as of one that is there, with the same rules (a text with words, `mayChange`), and write the same null. Nothing of the recording is left then: it is in neither `removedRecordings` nor `removedTranscripts`, which lists only recordings that are there. It cannot be transcribed again, as its bytes are gone, so the apps ask once before removing it instead of offering an undo (UI laws, "Deleting for good confirms once"), and show no "Transcribe again" under it. A Member's null on another person's Note is ignored as any other. The Photo Text of a photo removed before obf-1084 still may not be removed.

## Formatted text (ADR 0033)

Amended by ADR 0033 (#127): "Replace Note text" and "Append to Note text" go through `takeOver` in both cores, which writes the generated text escaped into a formatted Note's text, so it reads as the plain text it is; into a plain Note it goes as it is.

## Considered Options

- An empty text instead of null (rejected: a removal would read as "nothing found", and the judge could not tell a Member's machine finding nothing from a Member removing another person's text).
- Letting the user edit the generated text (rejected by the ticket: only the machine writes it; the Note's text is the user's).
- Removing the text of a removed recording or photo (rejected: nothing of the file would be left).

## Consequences

- A text removed on a Device with an older version still around can come back from that Device until it is updated.
- A removed text stays in the log, as an edited Note text does.

## Attachment Texts (ADR 0047)

Amended by #267: the text read out of an attached file, `fileText:<hash>`, follows the same rules as a Photo Text: removing it is a null that keeps the file, absent means not read and empty means nothing found, it is removed only by the Note's owner or a Manager in a Shared Area while a Member's machine may add one to any Note, and reading again writes a new one that ends the removal (`mayRemoveAttachmentText`, `removeAttachmentText`, `setAttachmentText`; `may_remove_attachment_text` … in Rust).

## The text goes into the Note's text at once (obf-1234)

Amended by obf-1234: nothing read out of a file stays beside it. Every Transcript, Photo Text and Attachment Text goes whole into the Note's own text as soon as it is read out, whatever its length, as a block of its own after the text, a blank line between, or as the whole text when it is blank. Each block starts with the lines `-----8<--------` and `# Extracted text`, then the text trimmed, escaped into a formatted text as `takeOver` escaped it (ADR 0033), as it is into a plain or code text (`ExtractedText` in Dart, `extracted_text` in Rust). In the same batch the text's field (`transcript:<hash>`, `ocr:<hash>`, `fileText:<hash>`) is set to null: null now means read, so `untranscribed`, `unreadPhotos` and `unreadAttachments` leave the file out and no Device reads it again on its own. A reading that finds nothing appends nothing and writes the null all the same. `setTranscript`, `setPhotoText` and `setAttachmentText` (`set_transcript` … in Rust) do it and tell whether they did; the text written is an edit of the Note's text (`edit`), a conflictable edit with its causal context (ADR 0011), so two Devices appending to one Note before they sync give a Conflict and the person picks.

A Device that may not change the Note (`mayChange`, a Member on another person's Note) or that does not know its text's format (ADR 0018) writes nothing and leaves the file unread; the unread lists leave such Notes out on that Device, so the owner's Device reads the file and appends the text. A text field a Device that may not change the Note wrote is ignored as well: `transcript:<hash>`, `ocr:<hash>` and `fileText:<hash>` are judged as any other edit of the Note (ADR 0013), with or without a text, so a Member's Device writes them only on its own Notes in a Shared Area (`shared_areas.dart`, `shared.rs`). This ends the rule above and of #267 that a Member's machine may add a text to any Note. A text a Member's Device wrote on another person's Note, by a version before or a modified app, is in no projection: it never goes into the Note's text, neither by reading out nor by `moveExtractedTexts`, its words are not found, and the file stays unread for the owner's Device, which reads it itself. Considered: keeping such a text and letting only the owner's Device move it (rejected: whoever may not change a Note's text would still word it, through a field the owner's Device copies in unseen). Read again stays while the file is there and this Device may change the Note: each run appends one more block, and the earlier blocks stay as edited.

Removed from both cores and both apps: the text shown beside a file, Remove text (`removeTranscript`, `removePhotoText`, `removeAttachmentText` and their `may…`), "Replace Note text" and "Append to Note text" (`takeOver`), and the stand-in by which a Note without text of its own was named by its first Transcript or Photo Text (obf-1049): such a Note now has the text read out as its own text, and its name and calendar entry come from it like any text, but for the block's header: a Note whose text starts with a block is shown on cards, the Agenda, the calendar, in notifications and in Linked from by the first line with words after the header's two lines, not by `-----8<--------` (`ExtractedText.nameStart` / `unheaded`, `extracted_text::name_start` / `unheaded`, which `shownName` and `calendarText`, `shown_name` and `calendar_text` take). Blank lines before and after the header are passed over, and so is a header right after another one; a header with no words after it leaves the Note without a name, titled by what it holds. The calendar entry's description starts at that line too. The scissors line alone, or a block after other text, changes nothing.

Texts versions before kept beside files, those of removed files included, are moved once (`moveExtractedTexts`, `move_extracted_texts`), which both apps run at each start: each text with words is appended under the header, Note by Note in the order of their ids and in the order the fields were first written, one batch per Note that writes the Note's text and then the nulls. An empty text, of a reading that found nothing, stays as it is. Notes this Device may not change, or of a text format not known here, are skipped and moved by the owner's Device; a text written by a Device that may not change the Note is not there to move. Running at each start, it also moves a text an older version writes later. A voice capture still owing a Shopping List its items said (#311) gets them added from the moved Transcript first.

An older version shows the words in the Note's text and no text beside the file. One that reads the null as not read (see Older versions) may read the file again and write its text beside it; an updated Device moves that text into the Note at its next start, when the Device that wrote it may change the Note.
