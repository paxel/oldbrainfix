# The AI port: an MCP server on the loopback that writes only Pending Changes

An AI Task (#112) lets a model the user picks, local or in the cloud, work on the user's Notes for one job: fixing typos, a cleanup, finding and removing everything about a topic, better alarms. The desktop opens an MCP server for it on request. Everything the model changes waits as Pending Changes (ADR 0022) until the user has reviewed it. The port is in the Rust core (`ai_port.rs`, `ai_tools.rs`, `ai_task.rs`); the phone has none, and the Dart core does not change.

## The port

The port is off by default. The user opens it in Settings. "Done, review" shows the review with the port still open (obf-1388), so that "Keep the port open for the next task" can be ticked there; Accept all, Reject all and "Close the port" close it, and so does "Done, review" on a task that changed nothing. Quitting the app also closes it, and the review then waits for the next start. It is plain HTTP on 127.0.0.1 only, on the port it had last time while that port is free (kept in the local setting `ai:port`). MCP's Streamable HTTP is served without a stream: `POST /mcp` carries one JSON-RPC message, the answer comes back as JSON, a notification gets 202, and any other method gets 405. Every request must carry `Authorization: Bearer <token>`. The token is 32 random bytes, hex, made once and kept in the local setting `ai:token`, so that a client the user set up once stays set up. It is compared by its SHA-256 digest, never as text. A request without the token gets 401. A request whose `Origin` is not the loopback, as from a web page in the user's browser, gets 403. Both are refused before anything reaches the store. No crate is used: the MCP crates for Rust bring an async runtime the desktop does not have, and the protocol here is a few JSON-RPC methods (`initialize`, `ping`, `tools/list`, `tools/call`) over the HTTP reading the LAN host already has.

As in the LAN host (ADR 0003), the network runs on threads of its own and never touches the store. `initialize`, `ping` and `tools/list` are answered there. Each `tools/call` crosses a channel to the app, which answers it on its own thread (`AiCall::answer`) or turns it away (`AiCall::refuse`).

## The tools

The tools read Notes with their Sections, Transcripts, Photo Texts and Capture Context, a photo scaled down to at most 2048 pixels on its longest side (1024 unless asked), the Areas and Topics, the Routines and Reminders, and this Device's settings. They change what the user can change in Notes, Areas, Topics, Merges, the trash, Importance, Routines and Reminders (the schedule, Re-nag, Escalation and, since obf-1256, the shipped sound it rings with, ADR 0086). Recordings are read only as their Transcripts. There are no tools that reach other people (sending, sharing, Profile cards, blocking), none that check off an Occurrence, since that says something was done, and none that write a setting.

A tool that changes something runs through the same calls the screens use, inside `Store::drafting` on the thread that answers it. There every `append` becomes a draft of the AI Task's set instead of an entry, and the reads see the draft at once. A call that fails leaves the set as it was before the call. The user's own edits, on the app's thread or after the call, reach the log as always, and win at Accept when they came later (ADR 0022).

## Trust rules

- An AI Task writes drafts only. It writes no entry, photo, recording, local setting or blob, and takes in nothing from elsewhere. Any of these inside `drafting` is an error.
- Each draft must be a field an AI Task may write: on a Note its type, capture time, text, place, Importance, trash, Merge, spawned mark and Nudge; on a Section its type, Note, capture time and text; on a Routine its type, Note, schedule, Re-nag, Escalation, sound (obf-1256) and trash; on an Area its type, name, colour and icon; on a Topic its type, Area, name and icon (obf-1156). That rules out roles, blocks, Overrides, a Sent Item's link, Profiles, check-offs, photos and recordings. A type, capture time or link is written only when the entity is made, and a type only as what the entity's id says it is (an Area or Topic may be deleted).
- A draft must be allowed by this Device's role in the Shared Area, as the log has it (`judged`, ADR 0013 and 0022): changing a Note or Section needs `may_change`; filing, merging into or amending in a Shared Area needs a role there; changing a Routine, Area or Topic needs `may_manage`. These are the checks the screens make before they write. Other Devices would ignore what the role does not allow, but the model gets a refusal at once and the review never lists a change no one would keep.
- Sync goes on while the port is open and while the review waits (#389). The drafts are no entries, so nothing that syncs, relays or backs up carries them: the LAN host, joining a host, the shared folder, bundles and offering an Area send the log alone. A Note sent goes as the log has it (`Store::log_only` around the Sent Item), and one only the task made is not sent before Accept. The Changes Nudge counts the log alone. What comes in meanwhile goes into the log as ever, and the review marks where it touches a draft (below).
- Alarms fire from the log alone (`Store::log_only` around the alarm plan). A Routine the task added does not fire before Accept, and one it rescheduled fires as the log has it. The Agenda shows the pending changes as stored, as every read does.
- Area Locks do not exist on the desktop yet. Until they do, the port has nothing to unlock. When they come, a call that reads or changes a locked Area waits until the user unlocks it, as opening the Area does, and the AI keeps it until it locks again.

## The review

`Store::ai_review` lists every field the task changes, by entity, with what the log holds now (before) and what the task wrote last (after), `mine_wins` where one of the user's own Devices wrote the field after the task did, so that Accept keeps the user's value, and `synced` where an edit of another Device came in by sync after the task wrote the field (#389). With `mine_wins` it was one of the user's own other Devices and Accept keeps it, the newer value, as for an edit on this Device (ADR 0022). Without, it was another person's, and Accept writes the task's value over it, as for an edit of theirs before the task; the mark lets the user see it first. Only an edit the roles let count marks a field (`Store::logged_history`); the mark is shown and trusted for nothing. A field written back to what the log holds is no change. The changes are grouped as Notes added, filed, merged, moved to the trash, restored, text changed, Importance changed, Routines changed, Areas and Topics changed, and anything else, and each item names the Note to open. Accept all is `accept_pending` and Reject all is `decline_pending` (ADR 0022). There is one AI Task at a time: opening the port while one waits continues it.

## Considered Options

- An MCP crate (rejected: it needs an async runtime, and its stdio or SSE transports are not what a loopback port with a token needs).
- A token made each time the port opens (rejected: the user would have to copy the client config before every task).
- Separate draft versions of every write (rejected: they would drift from the calls the screens use, in the entries they write and in what they check).
- Letting the AI's drafts set alarms before Accept (rejected: a schedule the user might reject would move a real alarm, such as one for pills).
- Holding the user's own edits while the port is open (rejected, as in ADR 0022: capturing and editing never wait).

## Consequences

- A client set up once keeps working until the token is deleted. Anyone who can read the client's config can use the port while it is open.
- While an AI Task waits for review, the other Devices sync with this one as ever and get none of its changes until Accept. A Note the user sends meanwhile goes without the task's changes, though the screens show them.
- The phone never opens a set that is shown, so its alarm plan still reads through shown sets. The phone must read its alarms from the log alone before it shows a set.

## Changes to earlier decisions

- ADR 0022: the AI Task is a set of kind `ai-task`, shown, with no payload, holding drafts only. The alarm plan reads the log alone. Sync does not wait for it (#389).

## Capture Context (ADR 0037)

Amended by ADR 0037 (#162): a tool removes one detail of a Note's or Section's Capture Context (`remove_captured`), and an AI Task may write the fields of a Capture Context (`location`, `sourcePackage`, `sourceLabel`, `calendar`, `bluetooth`) only as null, where this Device may change the Note or Section. Such a removal is reviewed among anything else.

## Editing a Section (#183)

Amended by #183: `edit_section` replaces the text of one Section, an Amend or a merged Note, by the id `read_note` lists, which also shows for each Section whether this Device may edit it and when and by whom it was last modified. It writes the `text` the field list already allowed on a Section where this Device may change it, so no trust rule changed; the edit is reviewed with the other text changes.

## Who may connect (#167)

Amended by #167: the port is no longer on the loopback only when the user chooses so. An AI client in a Docker container, such as Claude Code in a sandbox, cannot reach 127.0.0.1 of the computer, which inside the container is the container itself. The AI port's card offers **Who may connect**, kept in the local setting `ai:reach` (`local` or `docker`) and changed only while the port is closed; the port still stays closed at every start.

- **This computer only** (`local`, the default): binds 127.0.0.1 as before. The `Host` header must name `localhost`, `127.0.0.1` or `::1`; `host.docker.internal` is refused, so a container that reaches the port anyway, through host networking or a forward, gets 403.
- **Docker containers on this computer** (`docker`): on Linux the port binds only this computer's address on the `docker0` bridge, read from `/proc/net/route` (the bridge's network) and `/proc/net/fib_trie` (the local address in it), with no new crate and no `unsafe`; the loopback and the other networks are not bound. Docker Desktop on macOS and Windows forwards `host.docker.internal` to the computer's loopback, so there the port stays on 127.0.0.1. Accepted `Host` names are the bound address and `host.docker.internal`. The address shown and the copied client config, Claude Code command and Claude Desktop config use `http://host.docker.internal:<port>/mcp`. With no `docker0` bridge on Linux the card says so, and the port does not open: no AI Task is opened (`Error::NoDockerBridge`).

Unchanged in both: the token on every request, compared by its digest; the refusal of a request whose `Origin` is not the loopback; Pending Changes only. New in both: a request whose `Host` is not on the choice's list, or that has none, gets 403 before the `Origin` and the token are looked at. The list is never empty, so DNS rebinding, a web page whose own name was pointed at this computer, is blocked.

Security: every container on the Docker bridge, not only the one the user meant, can reach the port while it is open, and the token (256 bits) is the only barrier; anyone who can read the client's config in a container can use the port. A Linux container must be started with `--add-host=host.docker.internal:host-gateway` to resolve the name; with rootless Podman, `host-gateway` may not point at `docker0`. The card says that every container on the bridge can reach the port and how to start a Linux container. Requests cross the bridge as plain HTTP, which does not leave the computer.

Considered: an address of the user's choice (rejected: it would put the token on the network unencrypted, and no use of the app needs it); binding every address (`0.0.0.0`) with the `Host` check alone (rejected: other machines on the network could try the token).

## Tallies, Sessions, Checklists, Shopping Lists and Frogs (#168)

Amended by #168: the tools read and set up every kind that came after the port, and read, but never write, what the user recorded.

- Reading: `list_notes` and `read_note` name each Note's kind, `plain`, `checklist`, `shoppingList` or `tally` (a Note is at most one of the last three), its open Frog and the Sessions spawned from it. `read_note` adds the parts: a Tally's fields with unit, target (in the field's unit), rule and the field each multiplies (#200), the Lines of a Checklist (text, group, checked) or Shopping List (text, reappear time, struck), its Frogs, the Boxes of its text and of each Section's text with their states as they are (ADR 0035), and each Session among its Routines with its pool, count, picking rule and weekday counts, as `list_routines` does.
- Set-up tools, each a Pending Change through the screens' own calls: `make_tally`, `add_tally_field`, `rename_tally_field`, `set_tally_field` (unit, target, rule, the field it multiplies; `add_tally_field` takes that too, #200), `remove_tally_field` (hidden, its values kept); `make_session` and `set_session` (pool, count, picking rule, weekday counts; the schedule with `reschedule_routine`); `make_list` (Checklist or Shopping List), `list_to_plain`, `switch_list` (#188), `add_line`, `rename_line`, `move_line`, `group_line`, `set_reappear`, `remove_line`; `make_frog` and `frog_to_plain` (the open Frog to the trash, the Note kept). A Tally's fields keep the order they were added in, in both cores, so there is no tool to reorder them.
- The user's own data is read only, each item with its date, narrowed by `from` and `until` (days on this computer's clock, both included): `read_tally_entries` (a multiplied field as the product with its factors, a multiplier with no value of its own, #200), `read_ticks` (the checks of a list's Lines, also per Occurrence of a Routine spawned from it, and the ticks of Boxes), `read_check_offs`, `read_skips` (the Occurrences the user skipped, with the one Tomorrow added; a skip is never drafted, #269), `read_eaten_frogs`, `read_note_history` (every change of a Note, its Amends and its Lines with who made it, #193) and `read_session_picks`; check-offs, skips and picks go by the day of their Occurrence, the rest by the day of their moment. `Store::ai_tool` takes this computer's clock for these days and for a Shopping List's struck Lines.
- Trust rules: an AI Task may further write on a Note its `kind` and the fields of a Tally (`tally:<field>:name`, `unit`, `target`, `rule`, `hidden`, `multiplies`); on a Routine a Session's `session:pool`, `session:count`, `session:count:<weekday>` and `session:rule`; on a Line its type, Note, making, text, order, group and reappear time; on a Frog its type, Note and trash. It never writes a Tally entry, a Line's `checked`, a check of a Line or a check-off on a Routine (`check@…`, `done@…`), a Session's pick or entry (`pick@…`, `entry@…`), a Frog's `done`, today's Frogs (`frogs:pick`) nor a Box's tick (`box@…`): the judge refuses them whatever call writes them. Making a list of a text with a line marked "✓ " is refused, as that Line would be checked, and so is adding a name a Shopping List holds checked, which would bring it back. A Line's made-once fields are its type, Note and making. The roles' checks are those of the screens: changing a Line needs `Checklists::may_edit`, adding one a role in its Area, a Frog and a Session `may_manage`.
- The review groups these as Tallies changed, Checklists and Shopping Lists changed (a Note's kind and its Lines), Frogs changed and Sessions changed (every field of a Routine that is a Session), each with its before and after: a Tally's field by its name and a target in its unit, a Line's place counted from 1, a pool by the titles of its Notes.

Amended by #186: `read_note` names how a Shopping List shows on the user's own Agenda (`agenda`: `off`, `count` or `lines`; null for any other Note), and `set_shopping_agenda` sets it as a Pending Change through the screens' own call (ADR 0030). An AI Task may thus write on the user's own `agenda:<note id>` the field `shopping`, for a Note that is a Shopping List, whatever the role in its Area, as the user may; a Checklist's switch (`agenda`) stays out of its reach. The choice is read from the log alone, so it shows on the Agenda only once accepted. The review shows it among the Checklists and Shopping Lists changed, under the list's Note.

Amended by #219: a Checklist without a Routine or Reminder has the same three choices, so `read_note` names its choice too (`agenda`: `off`, `count` or `lines`; null for a Checklist with a Routine, whose choice does not apply), and `set_checklist_agenda` sets it as a Pending Change, beside `set_shopping_agenda`. An AI Task may thus write on the user's own `agenda:<note id>` the field `agenda` as well, for a Checklist without a Routine, whatever the role in its Area; the review shows it the same way.

## A Note is its kind (#188)

Amended by ADR 0038: `read_note` reports a Note's name and description beside its kind, null for a Plain Note, and `switch_list` switches a Checklist and a Shopping List into each other as a Pending Change, refusing a list with a checked or struck Line.

## Code text (#213)

Amended by #213: `list_notes` and `read_note` report the format of a Note's text (`textFormat`: `plain`, `markdown` or `code`), and `set_text_format` sets the format of a Plain Note's text as a Pending Change through `Notes::set_format` (ADR 0018): a plain or formatted text becomes code and back, a formatted text never plain, and a Note of another kind is refused; `make_list`, `make_tally` and `make_session` refuse a Note whose text is code. It writes the Note's `text`, as `edit_note` does, so no trust rule changed; the review shows it with the other text changes.

Amended by obf-1036 (ADR 0054): `list_notes` and `read_note` report a Code text's language (`codeLanguage`, a grammar's scope or null), `list_code_languages` lists the grammars, and `set_code_language` sets the language of a Note whose text is code as a Pending Change through `Notes::set_code_language`, only to a grammar this Device knows or to none. It writes the Note's `language`, a field like the text's look, reviewed with the text changes.

Amended by obf-1037 (ADR 0054): `list_code_languages` lists the person's grammars, the built-in ones and those the person added, one of a built-in scope in the built-in one's place, and `set_code_language` takes any of them. `read_settings` reports the added ones as `grammars`, each by name and scope. No tool adds or removes a grammar: its file is added in the apps' Settings only.

## Sets and Check fields (#264)

Amended by #264 (ADR 0028): `read_note` reports a Tally's `bar` and `sets` and each field's `check` and `countsSets` instead of what it multiplies; `read_tally_entries` reports each entry's `sets`, a row of values per set, and what it counts per field, without factors. `make_tally` and the new `set_tally` take `bar` and `sets`, `add_tally_field` takes `check`; no tool sets `multiplies`. An AI Task may write `tally:bar`, `tally:sets` and a field's `kind`, no longer its `multiplies`.

## Lines checked today (#276)

Amended by #276 (ADR 0030): `read_note` lists a Shopping List's Lines checked Once today after its other Lines, `struck` and `gone`, as they stay struck on the Agenda until the day ends; every Line of a Shopping List carries `gone`. `set_shopping_agenda` and `set_checklist_agenda` say that a list shown as its Lines keeps those checked today struck on the Agenda for the day, unless the Device hides what is checked. No trust rule changed, and the Device's last Shopping List (ADR 0008) has no tool.

## The Areas in the person's own order (#280)

Amended by #280 (ADR 0040): `list_places` lists the Areas in the person's own order, as the apps show them; an Area drafted in the AI Task is missing from the order and comes after those in it, by name among the missing ones. The order is a setting of the person, and no tool writes a setting, so it is read only. No trust rule changed.

## The tag tree (#267)

Amended by #267 (ADR 0032): `list_tags` reads the tag tree, each tag by its levels with its name and whole tag as written most often and its count of Notes, as the apps will show it, a Note drafted in the AI Task included. It only reads, since a tag is part of a text, which the tools that change texts already draft. No trust rule changed.

## Hidden from AI (#267)

Amended by #267 (ADR 0049): every tool runs as the AI sees the store (`Store::for_ai`, inside `Store::ai_tool`), so a Note or Area marked Hidden from AI, the Notes in such an Area and everything on them do not exist for it: not in a read, a search, a list, a count, the tag tree, a Session's pool or picks, a Note's history, or anything worked out and kept for the screens. A tool given such an id answers as for an id there never was. A further trust rule: before anything else, a draft on a hidden entity, or one filing, merging or putting something onto a hidden Note, Area or Topic, is refused as unknown, whatever call writes it. `set_session` keeps the hidden Tallies of a pool the AI rewrites, and `delete_place` refuses a place holding a hidden Note. No tool reads or writes the mark.

## Asking (#267)

Amended by ADR 0051: the desktop's Ask panel calls the port's tools in-process, as the AI sees the store, through `Store::ask_tool`, which reads in no AI Task, and opens the AI Task only at the model's first change, drafted as the port drafts it; one the question left without a change is declined. Two tools that only read join the port, for the user's own MCP client too: `find_notes` (several words at once, the Notes holding most of them first, each with its title, capture time, place, the words it holds and an excerpt) and `list_new` (the Notes captured or amended since a day or a time). The port itself still opens its AI Task when it opens. No trust rule changed.

## Answers only from the Notes read (#294)

Amended by #294 (Q692): the `instructions` the port sends on `initialize` carry the Ask panel's rule (ADR 0051) for the user's own MCP client: answer questions about the Notes only from the Notes read through the port with `read_note`, never from general knowledge or a guess, link the Note of every statement as `[title](oldbrainfix://note/<id>)` (ADR 0046), and say when the Notes read hold nothing about it. The port sees no answer of an outside client, so none is checked. No trust rule changed.

## A Topic's icon (obf-1156)

Amended by obf-1156: a Topic has an icon, one of the Area icons, shown in its Area's colour and without a colour of its own. `set_topic_icon` sets it up as `set_area_icon` sets an Area's, and `list_places` gives each Topic's `icon` beside its id and name. It is a field of the place like its name, so an AI Task may write it on a Topic; no trust rule changed.

Amended by obf-1426: the icon of an Area or a Topic may also be one emoji, which both tools take as they take a key; anything else is refused. No trust rule changed.

## A number of sets per Tally (obf-1159)

Amended by obf-1159 (ADR 0028): `read_note` reports a Tally's `sets` as its number of sets, 1 for none, and `make_tally` and `set_tally` take `sets` as a whole number from 1 to 99. A boolean, as the tools took it before, still counts so an older call does not break: `true` as 2 unless the Tally counts in sets already, `false` as 1. An AI Task may write `tally:setCount` beside `tally:sets`; no trust rule changed.

## Sync goes on while the port is open (#389)

Sync no longer waits from the opening of the port until the review is decided. The AI Task's drafts are kept apart from the log, as a transaction is, so pausing guarded nothing that keeping them apart does not: every path that syncs, relays or backs up reads entries of the log, none reads a pending set (ADR 0022). The one path that read through the shown sets, the Sent Item made from a Note, now reads the log alone. What another Device writes meanwhile comes in by sync and goes into the log; the review marks each field such an edit touched since the task wrote it (`synced`), and Accept decides as before: an edit of the user's own Devices made after the draft stays, another person's is written over. The Trust rules, The review and the Consequences above say so; `Error::SyncPaused` is returned nowhere.

Considered: keeping the pause (rejected: the other Devices, the phone above all, heard nothing while a long task waited, and nothing undecided could leave anyway); letting another person's later edit win at Accept too (rejected: it would change ADR 0022's rule for every set, and the review already shows such an edit before the user accepts).

## The port kept open for the next task (obf-1212)

Amended by obf-1212: Accept all and Reject all close the port first (obf-1168), unless "Keep the port open for the next task" beside them is ticked, which only shows while the port is open and is kept in the local setting `ai:keepOpen`, never synced and in no Backup. Ticked, the task under review is accepted or declined first, and only then the next AI Task opens on the same listener, port number and token (`AiPort::next_task`, which refuses while the task under review still waits). The tool calls are answered on the app's thread, so none is answered in between: a call that came while the user decided is drafted into the next task, and nothing reaches the task under review after the user saw it. `read_settings` reports the choice as `aiKeepsOpen`; no tool changes it. No trust rule changed.

## Notes the port captures are formatted (obf-1227)

Amended by obf-1227: `capture_note` captured every Note as plain text, so the links an AI Task wrote to other Notes, `[title](oldbrainfix://note/<id>)`, showed as written on both apps. It now takes `textFormat`, `plain` or `markdown`, and captures formatted text when it is left out, through `Notes::capture_as`; code or any other value is refused and nothing is captured. `edit_note` keeps the Note's format, as `Notes::edit` always did: a formatted text stays formatted, a code text code, and a plain text plain until `set_text_format` makes it formatted. Both tools say that links and formatting work only in formatted text; the Ask panel's `edit_note` (ADR 0051) says so as well. A Note captured by hand still starts as plain text (Q25). The format is part of the `text` the tool already writes, so no trust rule changed.

## Logins and Favourites (obf-1260)

Amended by obf-1260 (Q1 b, decided by the user): the port was not brought along with 1.0.0 and 1.0.1, so it could not make a Login (ADR 0064) of the password Notes it read. Four tools join it, and `read_note` takes one argument:

- `make_login` makes a Note a Login through `Logins::make`, its labelled lines and addresses filling its values as the kind badge fills them, then sets the `username`, `password`, `addresses` and `oneTimeCode` given. `set_login` sets any of them on a Login; one left out stays, null or empty takes it off. A one-time code is taken as the desktop takes one typed or pasted, an `otpauth://` link or a base32 secret, through `OneTimeCode::link_of` under the Login's name; what is none is refused with the problem's name. A Login is still never merged, and no tool turns one back into a Plain Note, which would put its password into the text that `list_notes`, `find_notes` and Ask hand out.
- `read_note` hands out a Login's `password` and its one-time code's link (`oneTimeCode`) only when called on the port with `secrets: true`; otherwise it says only whether they are held, as before. Ask (ADR 0051, 0063) answers `read_note` through the same code with the secrets always off, whatever its model sends, so its bytes and the Dart twin's stay the same. A passkey is never read nor written.
- `set_favourite` stars an Area, Topic or Note (obf-1208) or takes the star off, and `list_favourites` lists what is starred as the place Favourites shows it. A star is read from the log alone, so a drafted one is listed only once accepted, and a second call in one task undoes the first: the draft is compared with the task's own drafts, not with the log.

The trust rules change: an AI Task may now write a Note's `login:username`, `login:password`, `login:addresses` and `login:otp`, as its role lets it change the Note, never a `login:passkey@…`; and the user's own star, `starred` on `star:<id>`, whatever the role, set only where `Store::may_star` allows it and taken off always. The model sees and writes the secrets the user lets it: the user picks the model and reviews every change. What is Hidden from AI stays out of reach of every one of these tools, its stars included. The review groups the Logins made and their values under "Logins changed", the password and the one-time code covered until clicked as in a Note's History, and a star under the other changes; a card that opens its Note senses its click under its rows, so the covered value takes its own.

Left out after an audit of 1.0.0 and 1.0.1: what reaches other people or files (legacy contacts, exports, imports, autofill, passkeys), what only the screens do (Grooming, which the port does with `merge_notes`, `merge_places`, `trash_note` and `delete_place`; Select all; the editor's commands; tips; Ask's history), what is already there (a Check field, Ask's own tools, merging places of one name, the port kept open), and what lies in a Note's text (covered text, highlights, colours, underline, placed photos, which `edit_note` writes), the Doodles, drawn by hand on the words, and removing a recording apart from its Transcript, which no tool did before.

## Relations between Notes (obf-1237)

Amended by obf-1237 (ADR 0072): `read_note` lists a Note's Relations both ways under `relations`, each with its id, kind, note, the other Note's id and title, and `holds`, whether this Note holds it; the AI port and Ask read it through the same code, and the Dart core's Ask gives the same bytes. A Relation to a Note Hidden from AI is none. `relate_notes` gives a Note a Relation of one of the app's five kinds to another Note, with an optional note, and `remove_relation` removes one by its id and its holder, each a Pending Change through `Relations::relate` and `remove`. The trust rules change: an AI Task may write a Note's `relation:<id>`, as its role lets it change the Note, and a draft whose Relation names a Note Hidden from AI is refused as unknown (`draft_reaches_hidden`). The review lists it under the other changes.

## The order of a Note's parts (obf-1238)

Amended by obf-1238 (ADR 0073): `read_note` lists a Note's parts in the order it shows them (`parts`, the ids of the Notes holding `oldbrainfix.part_of` to it), in the AI port and in Ask alike; a part Hidden from AI is none. `order_parts` sets that order as a Pending Change through `Relations::order_parts`, a part left out keeping its place. The trust rules change: an AI Task may write a Note's `parts:order`, as its role lets it change the Note; like a Session's pool, the order may keep the hidden parts it named, and one newly naming a Note Hidden from AI is refused as unknown (`draft_reaches_hidden`). The review shows it as "Order of parts", one title a line.

## Persons (obf-1241)

Amended by obf-1241 (ADR 0075): `read_note` hands out a Person's fields under `person` and `find_notes` matches its names, company, emails and phone numbers, in the AI port and in Ask alike. `make_person` makes a Note a Person and sets the values given, `set_person` sets any of them; one left out stays, null or empty takes it off, a list given replaces the whole list, a birthday is `YYYY-MM-DD` or `--MM-DD`. The trust rules change: an AI Task may write a Note's `person:*` fields but its picture, `person:photo`, as its role lets it change the Note. The review groups them under "Persons changed". No tool turns a Person back into a Plain Note.

## A sound of one's own (obf-1258)

Amended by obf-1258 (ADR 0086): a Routine that rings with the person's own sound lists `"sound": "own"`, never its hash, name or bytes. `set_sound` takes the six shipped names or null as before and is refused on a Routine with a sound of one's own, as is an AI Task's draft of `sound` there; no AI Task writes a `sound:` carrier. The person's own sound stays read-only to the AI.

## Joining two Persons (obf-1281)

Amended by ADR 0087: `join_persons` joins two Persons, field by field, as the People page does, a Pending Change. The rule that a Routine's `note` is written only when it was made stays for every AI Task; only the Join that `join_persons` drafts may move a Routine of the Person going to the Person kept, to a Note whose Area this Device manages, as it moves the other Person's Routines and Reminders.

## The phone's Ask drafts an AI Task (obf-1288)

Amended by obf-1288 (ADR 0063): the phone has an AI Task too, though no port. Once the user lets the phone's Ask change the Notes, its model calls the Dart twins of 30 of the port's change tools (`ask_changes.dart`), each change drafted into a pending set of kind `ai-task` and checked by the Dart twin of `check_ai_draft` (`ai_task.dart`), the trust rules above unchanged. The phone opens that set not shown, as this ADR has the phone open none that is shown: its alarm plan, lists, Autofill and sync read none of it before Accept, and only the AI's reads see the drafts. The fixture `ask-changes` holds the Dart core's drafts and the desktop core replays them.

## The mailbox (obf-1323)

Amended by ADR 0089: the port reads and sets up one more setting of the person, the mailbox Mails are fetched from. `read_mailbox` reads its server, port and username, whether a password is kept and the Area "Mail" (null when Hidden from AI), from the log alone, never the password. `set_up_mailbox` drafts its server, port and username, reviewed as Other; a password kept stays while the server and username stay. An AI Task's draft of the setup must keep the Area it has, or name an id nothing has yet for the first one, and no AI Task clears the setup or writes its password. Ask has neither tool.

## Ask's changes (obf-1418)

Amended by [ADR 0095](0095-asks-changes-are-judged-in-the-chat-one-by-one.md): the desktop's review page shows only what the port's client changed. What Ask changed is judged in its chat.
