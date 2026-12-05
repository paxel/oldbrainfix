# Each Device asks its own bot, with the read tools in both cores

Supersedes the part of ADR 0051 by which the phone asks through the desktop ("The phone asks through the desktop (#267)" and what #317 added for it). The rest of ADR 0051 and ADR 0058 stands: the same two protocols, the same read tools, the same system prompt and loop, Hidden from AI out of every request.

Amended by obf-1211 (1.0.1): ADR 0058 is withdrawn on the desktop, whose Ask panel drafts through the AI port's tools again (ADR 0026, ADR 0051). The phone keeps the eight read tools and the system prompt that tells its model it only reads; the desktop core holds them as `READ_TOOLS`, `read_tools`, `Store::read_tool` and `READ_SYSTEM`, which the cross-core fixtures check against the Dart core.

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

Amended by obf-1223 (#550): the read set has an eleventh tool, `read_guide`, which reads the user guide bundled with both apps, as ADR 0051 now says: the pages with their titles and summaries, a page's outline, or one of its boxes, in the language of the app. Both cores read the same generated file, `guide_text.dart`. The fixture `ask-tools` lists the pages and reads a page and a box in English and German, a language the guide has not, an unknown page and box and odd arguments, and the desktop core replays them. The words the model is told to search and to read go only to an OpenAI-compatible provider, and to none after `read_guide`.
