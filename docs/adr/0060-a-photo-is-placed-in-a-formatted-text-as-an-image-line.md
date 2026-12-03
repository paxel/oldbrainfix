# A photo is placed in a formatted text as an image line

Amends ADR 0033. A formatted text can hold images (obf-1183, #507, Q8, Q9, Q11): each one of the Note's photos, placed in the text as a block of its own between two lines, as wide as the column or narrower when the photo is narrower. It stays one of the Note's photos: it keeps its Photo Text, its sync (ADR 0012, ADR 0020) and its viewer. Both apps and both cores read, show and edit images alike, in the same version (Q5). The text stays Markdown kept as written (ADR 0033): an image is characters of the text, nothing else is stored, and a text that holds none reads as before.

## The line

An image is a line that is, without the spaces and tabs at its ends, `![alt](photo:<hash>)`: CommonMark's image, its destination `photo:` and the hash the photo is kept under, which the Note's field `photo:<hash>` already names (ADR 0020). The hash is a blob's name, 64 lowercase hex digits (`blobs::is_hash`); `Photo:`, an upper-case hash, a hash of another length, a title, a web address, anything after the `)` on the line, or a line mark before the `!` (`- `, `> `, `# `) makes no image, so the whole shows as written, as images did before. The alt text runs from the `[` to the first `]` that is not escaped, a `\` before ASCII punctuation showing that character as everywhere else (ADR 0033); it is read as no other format. A line of a code block is never an image. An image ends a table, as a heading does, so a line of one is neither a row nor a header row.

Each image is a block of kind `image` (`MarkdownBlockKind.image`, `BlockKind::Image`) holding the image (`MarkdownImage`, `markdown::image::Image`): its line, where its alt text lies as written, the alt text as it shows and the photo's hash. The block's parts are those of its alt text, runs shown as written and escaped characters, and its content starts at the line's start. The fixture `markdown.json` holds every image and the photos each text places.

## Which photo an image shows

The text names a photo; it may have been written by another person in a Shared Area, or come in a Sent Item, a Pack or a merged Note. An image shows a photo only when the hash is one of the photos of the Note, or of the merged Note, whose text holds it (`MarkdownImage.shows`, `Image::shows`), never another blob of this Device by its hash. Nothing is fetched, kept or published because a text names a hash: the bytes go and come by the photo's own field as before (ADR 0020), and an image is no field. An image of a photo the Note does not have, one not synced yet or one removed, stays in the text and the apps show a placeholder in its place, its alt text with it.

The photos beside the text are the Note's photos its text does not place (`Note.photosBeside`, `Note::photos_beside`, and a Section's alike; `MarkdownImages.beside`, `markdown::image::beside`), in the order they were added; a text of another format places none. A photo placed twice shows twice.

## Reading

The visible text (`Markdown.plain`, `TextFormats.visible`) has an image as its alt text, its escapes resolved, an empty line when it has none, so search, previews, alarms and the AI's read tools see the words a person wrote about the photo and nothing of the hash. Its Photo Text stays beside the photo and is found as before. The alt text holds no tag, no Box and no web address: the line is taken as written (`Markdown.literalRanges`). `Markdown.escape` writes a `\` before every `[` already, so a Photo Text or Transcript taken over never becomes an image.

The HTML beside a formatted text (#129, obf-1175) writes an image as its alt text in a `<p>` of its own, escaped, and nothing when it has none. It writes no `<img>`: no address of the text names a photo another app could load, an empty `src` shows a broken picture in most apps, and a `data:` address would put the photo's bytes into every copy of the text. The photos go beside the text as files when a Note is handed to another app, as before.

## Editing

The editors place and move images with the cores' edits, which change the text and nothing else:

- `MarkdownImages.insert` (`markdown::image::insert`) puts `![](photo:<hash>)`, its alt text empty, on a line of its own, with the text's first kind of line break: at a blank line in place of it; before the words of a line at their start; after them at their end; in a table, a code block or an image after it, and in a code block that runs to the end of the text before it; anywhere else in a line between its two parts, the line split there. The cursor goes to the start of the line after it, an empty one at the end of the text. A text that is not a hash changes nothing.
- `MarkdownImages.remove` (`remove`) takes the image's line away with its line break. The photo stays the Note's and shows beside the text again: deleted from the text, it stays as a photo (Q9).
- `MarkdownImages.moveUp` and `moveDown` (`move_up`, `move_down`) swap the image's line with the block above or under it, a line, a whole table or a whole code block, the line break between them kept, the cursor at the image's start. A move that would leave it no image, as into a code block that runs to the end of the text, changes nothing.

Formats, links and line formats leave an image's line as it is, as they leave a code block's (`toggle`, `link`, `colour`, `size`, `highlight`, `toggleLine`); a line format of kind `image` changes nothing. The alt text is edited in the source as typed text.

## A photo removed from the Note

Removing a photo leaves the images of it in the text as they are; they show as placeholders. The removal is often another Device's or another person's, arriving by sync, where no edit of the text is made, so a placeholder has to be shown anyway; and an edit of the text written with every removal would be a second, conflictable change (ADR 0011) to a text that may be plain or of a format this version does not know. The placeholder says that a picture stood here, which a forgetful person may need; deleting it from the text is one edit.

## Blocks that stand in place of their lines

A table and an image are the blocks of a formatted text that the apps draw as a thing of their own in place of their lines (`MarkdownEmbed`, a sealed class implemented by `MarkdownTable` and `MarkdownImage`; `markdown::Embed`, an enum of `Table` and `Image`): each tells where it lies in the text and its first and last line, `Markdown.embeds` (`markdown::embeds`) lists them top first, and a line's block tells which it belongs to (`MarkdownBlock.embed`, `Block::embed`). A later kind of such a block, a diagram drawn from a code block's text for example, is another variant there, so every switch that draws them is told of it by the compiler in both apps. No plugin reads the text; each kind is the cores' own, read alike in both.

## Considered Options

- A paragraph that is only an image, as CommonMark has it, or images anywhere in a line (rejected: Q8 places an image between two lines, as wide as the column; inside a line it would be a picture as high as a word, and every line is a block of its own here).
- The photo by its position among the Note's photos, `photo:1` (rejected: positions change when a photo is removed, and two Devices adding photos at once number them differently), or by a new id of its own (rejected: the hash already names the photo in the Note's fields and in sync, and a second name would have to be kept beside it).
- An attribute or comment instead of Markdown's image, `<!-- photo … -->` or `{photo=…}` (rejected: other Markdown apps would show nothing of it, where `![alt](photo:…)` shows the alt text or a missing picture, and a person reading the source sees what it is).
- Writing the photo's bytes into the text as a `data:` address (rejected: a text a hundred times larger, synced and searched with every edit, and the Photo Text and the sync of photos lost).
- Showing any blob of the Device whose hash a text names (rejected: a text another person wrote could show a photo of a Note they cannot see).
- Taking an image out of the text when its photo is removed (rejected above), or removing the photo when its image is deleted (rejected by Q9: deleted from the text, it stays beside it).
- `<img alt="…">` without `src` in the HTML (rejected: most apps draw a broken picture for it).
- A generic block for plugins now (rejected by Q11: the seam is kept, no plugin is built).

## Consequences

- A formatted text holding a line `![…](photo:<64 hex digits>)` reads as an image from obf-1183 on; nothing of it is lost, and `\[` keeps it as written.
- A Device of an earlier version shows an image as its line as written, and the photo beside the text, as all photos were.
- Other Markdown apps, the Markdown handed to them (#129) and a Markdown folder (ADR 0050) show the alt text or a missing picture: `photo:` is no address they can load.
- An image right under a table ends the table here, where GFM reads it as a row; removing or moving an image away from under a table makes the line that follows it a row again, as any line typed right under a table is (ADR 0033).
- A Sent Item carries no photos (ADR 0015), so its images show as placeholders at the receiver; a Pack carries the photos it ticks, so an image shows when its photo went with it.
