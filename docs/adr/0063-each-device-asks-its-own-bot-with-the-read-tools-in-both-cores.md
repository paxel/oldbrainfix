# Each Device asks its own bot, with the read tools in both cores

Supersedes the part of ADR 0051 by which the phone asks through the desktop ("The phone asks through the desktop (#267)" and what #317 added for it). The rest of ADR 0051 and ADR 0058 stands: the same two protocols, the same read tools, the same system prompt and loop, Hidden from AI out of every request.

Amended by obf-1211 (1.0.1): ADR 0058 is withdrawn on the desktop, whose Ask panel drafts through the AI port's tools again (ADR 0026, ADR 0051). The phone keeps the eight read tools and the system prompt that tells its model it only reads; the desktop core holds them as `READ_TOOLS`, `read_tools`, `Store::read_tool` and `READ_SYSTEM`, which the cross-core fixtures check against the Dart core. The phone may change since obf-1288, below.

With ADR 0051 the phone held no provider and no key and asked the user's own desktop over the paired connection. A question from the phone then needed the desktop running and reachable, and a local model had to be reached from the desktop. The user wants to enter a bot on the phone itself, Claude's API or another model with its key, and keep Ask on the phone (obf-1192, #516).

## Each Device has its own bot entry

- A Device asks the provider entered on it: Anthropic's Messages API or an OpenAI-compatible Chat Completions API at a base URL, the model, the API key, and "Let the model think" (#318). The phone's Ask page asks its own bot directly.
- The entry is never synced and in no Backup (Q29): a local model may be reached at another address from each Device, and the key stays on the Device it was entered on. The desktop keeps it as before in its local settings (`ask:protocol`, `ask:anthropic:*`, `ask:openai:*`, ADR 0051), which no entry, sync or Backup carries (they are not among the settings a Backup carries). The phone keeps it in its secure storage (Keychain, Android Keystore). The Dart core holds its type, `AskProvider`, with the defaults the desktop fills in (Anthropic's address and model, Ollama's address) and a JSON form for that storage, and keeps nothing of it itself.
- The addresses allowed are the same on each Device (`askUrlAllowed`, `ask::url_allowed`): any `https://` address, `http://` only to a loopback, private or link-local address, `localhost` or a `.local` name. On the phone a model on the computer at home is reached by its address on the home network.
- The permission before the first question (App Store guideline 5.1.2(i), Allow / Not now) stays on the phone and names the phone's own provider: Anthropic, or the host of the base URL with its port (`AskProvider.name`).

## The read tools and the loop in both cores

- `ask_tools.dart` is the twin of `ai_tools.rs`: the same eight tools (ADR 0058), ten with `list_notes` (obf-1224) and `read_tally_entries` (obf-1225, ADR 0051), the same names, input schemas and descriptions word for word, and the same outputs byte for byte for the same store. The descriptions keep "this computer's clock"; on the phone it is the phone's.
- Each output is JSON with the keys of every object sorted and no spaces (`AskToolOutput.json`, `ToolOutput::json`). The desktop core sorts it explicitly: the gui's `oldbrainfix-l10n` crate switches on `serde_json`'s `preserve_order`, so a build of the whole workspace kept the order keys were inserted in while the core's own tests sorted them.
- `ask.dart` is the twin of `ask.rs`: the same system prompt, requests, 24 rounds, `reasoning_effort: "none"` while the model may not think and the one retry without it, the thinking before `</think>` left out, the words the model is told to search and to read, `read_note` mended to its `id`, the check of the answer's links against the Notes read, "Also read", and the failures by kind (`AskFailure`: key, provider, network, unreadable, rounds, refused, stopped). The question is put in the same words with the time as the desktop tells it (`askNow`).
- The Dart transport (`WebTransport`) is `dart:io`'s `HttpClient`, which the core already uses for the LAN: no new dependency. It follows no redirect, so the key goes to the address entered only, and waits 30 seconds for a connection and 600 seconds for the whole answer. A fake one stands in for it in the tests.
- `desktop/fixtures/ask-tools/` holds a log with Notes of every kind, some Hidden from AI, and every tool called on it with sample arguments; the desktop core replays it and must hand out the same text, along with the system prompt, the schemas, the words the model is told, the time, the checked links and the addresses allowed.

## Hidden from AI in the Dart core

The tools run as the AI sees the store, as in the desktop core (ADR 0049): `Store.forAi` is the twin of `Store::for_ai`. Inside it every read leaves out what is Hidden from AI, as if it had never been: an entity's history and the history of the log alone, the entities and fields with a prefix, the entities of a type, and the reads of many entities at once. Nothing worked out from those reads is kept, nor taken from what was kept. The marks are read once per scope, and working out what they hide reads everything. Each tool call runs in a scope of its own, at once and to its end; the request to the provider waits outside any scope, so the phone's screens never read as the AI.

Area Locks do not keep an Area from the tools, as on the desktop, where `list_tags` closes none: a lock is about who looks at the screen, and Hidden from AI is the mark that keeps an Area from the AI.

## The paired way goes

`POST /ask`, `GET /ask/provider`, `POST /ask/status` and `POST /ask/stop` on the desktop's paired host (`lan_ask.rs`, `AskDesk`), and the phone's `askDesktop` (`lan_ask.dart`), are removed, with their fixture `ask.json`; the addresses typed by hand it also held moved to `pair_codes.json`. The paired host answers these paths as any path it does not know: 404 to a paired Device with its proof, 403 to anyone without it, 503 while sync is paused. A phone of 0.11 or earlier asking a desktop of this version reads the 404 as a desktop that answers no questions. The sync format and everything else of pairing and sync stay as they are.

## Considered Options

- Keep asking through the desktop (rejected: the desktop had to run and be reachable, and the user wants the phone to ask a bot of its own).
- One bot entry synced to all of the user's Devices (rejected, Q29: a local model is not reached from outside and may have another address on each Device, and the key would travel with every sync and Backup).
- The tools only on the desktop, the phone asking the desktop for each tool call (rejected: the desktop would still have to run, which is what goes).
- An Anthropic or OpenAI SDK for Dart (rejected: the protocol is two JSON requests, and an SDK brings dependencies and licences for nothing more).

## Consequences

- A question on the phone needs no desktop; it goes from the phone's network to the phone's provider. A local model on the desktop is reached from the phone only on the same network or through the user's VPN.
- The phone's model reads the phone's Notes: what the phone holds after its last sync, nothing Hidden from AI.
- Ask's tools and loop change in both cores together; the fixture fails when one hands out other text.

## Logins (ADR 0064)

Amended by ADR 0064 (obf-1195): `read_note` names a Login's kind `login` and hands out its username and addresses under `login`, with whether it holds a password, a one-time code and a passkey; `find_notes` matches its username and addresses. No tool ever hands out a Login's password, one-time code or passkey, in both cores alike (the fixture `ask-tools`).

## Ask lists Notes by title (obf-1224)

Amended by obf-1224 (#551): the read set has a ninth tool, Ask's own `list_notes`, which lists Notes by title, kind, place and times, never their text, as ADR 0051 now says. The desktop's panel offers the same one; the AI port's `list_notes` with the text stays on the port only. The fixture `ask-tools` calls it with every filter and odd arguments, and the desktop core replays it.

## Ask reads a Tally's entries (obf-1225)

Amended by obf-1225 (#552): the read set has a tenth tool, `read_tally_entries`, the latest 200 entries of a Tally at most with how many there are, newest first, within a range of days, as ADR 0051 now says. The desktop's panel offers the same one; the AI port's keeps handing out every entry. The fixture `ask-tools` holds entries of a Tally and of one Hidden from AI, an entry whose day on the fixture's clock is not its UTC day, and calls with each range and odd arguments.

## Ask reads the user guide (obf-1223)

Amended by obf-1223 (#550): the read set has an eleventh tool, `read_guide`, which reads the user guide bundled with both apps, as ADR 0051 now says: the pages with their titles, a page's outline, or one of its boxes, in the language of the app. Both cores read the same generated file, `guide_text.dart`. The fixture `ask-tools` lists the pages and reads a page and a box in English and German, a language the guide has not, an unknown page and box and odd arguments, and the desktop core replays them. The words the model is told to search and to read go only to an OpenAI-compatible provider, and to none after `read_guide`.

## The phone's Ask may change, once allowed (obf-1288)

Amended by [obf-1288](https://github.com/paxel/oldbrainfix/issues/616): the phone's Ask no longer only reads. The user wants it able to change the Notes, such as making a Login of a Note, when allowed (Q15, Q16).

- **An opt-in per Device, off at first.** "Let Ask change your Notes" sits on the page behind the Ask page's ⚙ (obf-1285), kept with the provider in the phone's secure storage (`AskBot.mayChange`, `mayChange` in its JSON), never synced and in no Backup; an entry kept before reads as off. The desktop's Ask panel needs none: it drafts through the AI port's tools already (ADR 0051).
- **The tools.** While it is on, `AskConversation` tells the model the desktop core's `SYSTEM` word for word (`askChangeSystem`) and offers 30 change tools after the read tools (`askChangeTools`, `ask_changes.dart`), the Dart twins of `tools()` in `ai_tools.rs` with the same names, schemas and descriptions: Notes and Sections (`capture_note`, `edit_note`, `amend_note`, `edit_section`, `set_text_format`, `remove_captured`), filing, Merges, the trash and Importance (`file_note`, `merge_notes`, `trash_note`, `restore_note`, `set_importance`), Areas and Topics (`add_area`, `add_topic`, `rename_place`, `set_area_colour`, `set_area_icon`, `set_topic_icon`, `delete_place`, `merge_places`), Routines and Reminders (`add_routine`, `reschedule_routine`, `set_renag`, `set_escalation`, `set_sound`, `set_heads_ups`, `trash_routine`, `restore_routine`), Logins and their values (`make_login`, `set_login`) and Favourites (`set_favourite`). The port's other change tools stay on the desktop: the code language, Tallies, Sessions, Checklist and Shopping List Lines and their Agenda, Frogs, Persons and their Join, Accounts, Categories and Payee rules, Relations and the order of parts. Sending, sharing and settings have no tool on either Device, and the user's own data (check-offs, ticks, entries, picks) stays read-only. Off, a change tool is a tool there is none of and nothing is written, as before.
- **Every change is a Pending Change of one AI Task** (`ai_task.dart`, ADR 0022, ADR 0026): the first change of a question opens the pending set of kind `ai-task`, and later questions add to it until it is decided, one at a time. The tools write through the same calls as the screens; inside `AiTask.drafting` each `Store.append` becomes a draft instead (`Store.drafter`), checked by `_checkAiDraft`, the twin of the desktop core's `check_ai_draft` for the fields these tools write: the fields an AI Task may write at all, a Capture Context only removed, types and links only when made, a Note made a Login and no other kind, never a passkey, a sound of one's own never replaced, and only what this Device's role in the Shared Area allows. Photos, recordings, files, sounds, blobs and local settings cannot be written meanwhile (`_refuseWhileDrafting`, the twin of `refuse_while_drafting`). A refused change says why in the tool's output; an AI Task it opened and left empty is declined again, and one a question opened and left without a change, such as the same Importance again, is declined when the question ends (`AiTask.dropEmptyAiTask`, the twin of `drop_empty_ai_task`).
- **Hidden from AI stays out.** Each change runs inside `Store.forAi`; a draft whose entity, or the Note, Area or Topic it is filed into, merged into or put on, is Hidden from AI is refused as an unknown id (`_draftReachesHidden`), and an Area or Topic holding a Note Hidden from AI is not deleted or merged.
- **The phone's AI Task is not shown**, as ADR 0026 has the phone open no set that is shown, Area offers and Sent Items alike. Its set is opened with `shown: false`: no screen, list, alarm, Autofill, sync, send, Backup or export of the phone reads a change before Accept. Only the AI's reads inside `forAi` see the drafts (`Store._aiSeesDrafts`), so that a tool reads what the tools before it drafted, as on the desktop. The Ask page says "Changes by Ask wait for your review" with Review while the set waits, also once the switch is off again; Review lists the changes grouped by kind (`Store.aiReview`), a password and a one-time code covered, with Accept, which keeps them all, and Reject, which keeps none. What the user edits in the meantime wins on Accept, as for every Pending Change.
- `desktop/fixtures/ask-changes/` holds a log and each change tool called on it, its drafts, outputs and refusals, the system prompt and the schemas; the desktop core replays it and must draft the same.

### Considered Options

- Showing the phone's drafts as the desktop shows an AI Task's, as if they were kept (rejected): on the phone they would reach the alarms, Autofill and the lists before the user saw the review, and the phone has no line at the top of every screen to say so. The phone's alarm plan relies on that (ADR 0026).
- The opt-in in Settings (rejected: Ask's settings sit with Ask since obf-1285).
- Every change tool of the port (rejected: the ticket names Notes, Areas, Topics, Merges, the trash, Importance, Routines and Reminders, Logins and their values, and Favourites).

## The switch moves onto the Ask page, on both Devices (obf-1346)

Amended by [obf-1346](https://github.com/paxel/oldbrainfix/issues/682): the switch leaves the page behind ⚙. On the phone and the desktop, the Ask page shows two setting badges by the question field: the model asked, whose list picks, takes off and types a model ("Other model…"), and Changes, On or Off, switched with one tap. The phone keeps it in `AskBot.mayChange`, off at first, as before. The desktop gets the switch too, on at first so its panel keeps drafting as it did, kept in the local setting `ask:mayChange` of this computer, never synced and in no Backup. While it is off, the desktop's `Conversation` tells the model `READ_SYSTEM`, offers only the read tools and refuses a change tool before any AI Task is opened (`Store::ask_calls`), as the phone does.
