# The desktop asks the user's own provider through the AI port's tools

Partly superseded by ADR 0063 (obf-1192): each Device asks its own provider, and the phone no longer asks through the desktop; what is said below about the phone holding no provider and no key, and the sections "The phone asks through the desktop (#267)" and the phone's part of #317, no longer holds. The rest stands.

A second brain must answer questions about what it holds, with the Notes the answer came from (#267, Q618, Q619, Q637, Q638, Q632, Q640–Q642). The phone runs no model and talks to no AI provider: a model on the phone is useless and drains it, and a provider in the phone app brings in App Store guideline 5.1.2(i) and the stores' AI policies for little gain. So the desktop is the AI client. Its **Ask panel** asks a provider the user enters, with their own API key; Old Brain Fix provides no model and no account. The protocol and the loop are in the Rust core (`ask.rs`), with no egui in them, so that the phone's question through the desktop (#267, next step) runs the same code; the panel is the desktop's (`ask_view.rs`).

## Two protocols, plain HTTP

- **Anthropic's Messages API** (`https://api.anthropic.com/v1/messages`, `anthropic-version: 2023-06-01`, the key in `x-api-key`). The model is `claude-opus-5-5` while the user names none. Each request sends `thinking: {type: "adaptive"}` and a `max_tokens` of 16 000, never `budget_tokens`, `temperature`, `top_p` nor a forced `tool_choice`. The system prompt and the tools never change, so the system block carries `cache_control: {type: "ephemeral"}`, which caches the tools before it too; the time and the question come in the user's turn. The assistant's content goes back as it came, its thinking blocks included, and every tool result of a turn in one user message. `stop_reason` `tool_use` answers the tools, `pause_turn` asks again as the turn stands, `refusal` shows that the model declined, `max_tokens` (and `model_context_window_exceeded`) shows the answer so far, marked as cut off.
- **OpenAI-compatible Chat Completions** at a base URL the user enters (`<base>/chat/completions`), which DeepSeek, OpenRouter, Ollama, LM Studio and most others speak; Ollama on this computer (`http://localhost:11434/v1`) while none is entered. The tools are function tools; the key goes as `Authorization: Bearer` only when one is entered, as a local model needs none. Arguments come as a JSON text: one that is no JSON object is answered to the model as an error for that call, and the question goes on. `finish_reason` `length` marks the answer as cut off, `content_filter` as declined. While "Let the model think" is off, the default (#318, Q723), the request carries `reasoning_effort: "none"`: Ollama's `/v1/chat/completions` reads it as `think: false` (its `ThinkingFromReasoningEffort` in `openai/openai.go`, v0.40.13), a model without thinking takes it, and OpenAI lists `none` among its efforts. Ollama's `think` itself is no field of that endpoint and is ignored there, and an effort such as `low` is refused by a model that cannot think, so "Let the model think" on sends nothing. A server that refuses the request with 400 or 422, as one that knows no `reasoning_effort` or not `none` for its model may, is asked once more without it, and a second refusal is its error. A model that thinks whatever it is asked, such as Ollama's `qwen3:4b` (Qwen3-4B-Thinking-2507, whose template always opens `<think>`), then writes its thinking into the content, ended by `</think>`: what comes before the last `</think>` is left out of the answer and of the turn sent back.

There is no official Anthropic SDK for Rust, and the provider crates bring an async runtime the desktop does not have. The requests are plain HTTPS through `ureq`, which the speech model's download already uses, with no redirect followed, so that the key goes only to the address entered. An `http://` base URL is allowed only on this computer and the home network (a loopback, private or link-local address, `localhost`, a `.local` name), where a local model runs; anything else must be `https://`. Error replies are read with their body, so that a refused key or an unknown model is said in the provider's words.

## The tools: the AI port's, read without an AI Task

The model works through the AI port's tools (ADR 0026), called in-process. Two new tools only read, on the port as well: `find_notes` searches several words at once through the search the lists use (ADR 0048) and gives each Note found with its title, capture time, place, the words it holds and a short excerpt, the Notes holding most words first; `list_new` gives the Notes captured or amended since a day or a time. The panel offers its model a short list (`ASK_TOOLS`): these two, `read_note`, `read_attachment_text`, `list_places`, `list_tags`, `list_routines` and `read_check_offs`, and for filing what is new `file_note`, `add_area`, `add_topic` and `edit_note`. Not `list_notes`, which hands out every Note's text at once, nor `read_photo`, whose pictures the Photo Texts already read: only what the model finds and reads is sent. A short list also leaves room for a small local model's context.

`Store::ask_tool` answers them as the AI sees the store (`Store::for_ai`, ADR 0049), so a Note or Area Hidden from AI is in no request. A tool that reads runs in no AI Task. The first change the model makes opens the AI Task (`Store::open_ai_task`, the one that waits if one does) and is drafted there through the screens' own calls, as the AI port drafts it; the trust rules of ADR 0026 hold unchanged. An AI Task the question opened and left without a change is declined at the end (`Store::drop_empty_ai_task`), so no review waits for it. (Sync no longer waits for a review, #389.)

## The loop off the window's thread

A `Conversation` is the protocol alone: it gives the next request, takes the reply, and says whether the model calls tools, paused, or answered. `ask::run` drives it through a `Transport`, `Web` on the network or a fake in the tests. On the desktop the requests run on a thread of their own; each round of tools crosses a channel to the window, which answers it on its own thread and wakes as the AI port's calls do. A question stopped, or the panel left, drops the channel: the thread's next round of tools hears so, and what it then brings is dropped. At most 24 rounds per question.

## The answer

The model is told to link every Note it uses as an app link (ADR 0046), `[title](oldbrainfix://note/<id>)`. The answer is its Markdown text, the ids of the Notes it links in the order first linked, the ids of the Notes the tools handed out in full, whether it was cut off, and whether a source could not be checked (see "Answers only from the Notes read" below). The panel draws the text as a formatted text, each link opening its Note, and lists the Notes it came from by their titles. A question not answered goes back into the field, and its cause and fix stay under it until the next is asked, the provider's own message behind Details (#317). An answer is gone once the list shows another place, unless "Keep as Note" saved the question and the answer, with its links, as a new Unsorted Note in Markdown. A follow-up is asked after the earlier questions and answers of the panel, as text.

## The provider is a local setting

`ask:protocol`, and per protocol its model, key and base URL (`ask:anthropic:model`, `ask:anthropic:key`, `ask:openai:url`, `ask:openai:model`, `ask:openai:key`), and "Let the model think" (`ask:openai:think`, #318), are local settings of the desktop: never synced and in no Backup, like `ai:token`. Each protocol keeps its own, so switching back finds the key entered before. No tool reads the provider; `read_settings` says only whether "Let the model think" is on (`askThinks`), as it says `aiOn`. The system keyring would protect nothing more, since whoever reads the database reads every Note (ADR 0016), and it fails on a Linux desktop without a Secret Service.

## Considered Options

- Embeddings (rejected, Q642): those from the provider would send every Note to it once and again on each change; a model shipped with the desktop would be one more to ship and update. The full-text index and the model's own searches with synonyms find what they find at a private scale.
- Every tool of the AI port in the panel (rejected: some 60 schemas fill a small local model's context, and `list_notes` would send everything at once).
- An AI Task opened for each question (rejected: sync would pause for every question).
- The provider's SDK or an HTTP crate with an async runtime (rejected: the desktop has none, and the protocol is two JSON requests).
- `http://` to any address (rejected: the key and the Notes read would cross the internet unencrypted).
- Answers kept until the app quits (rejected, Q632: most questions are throwaway, and the log keeps everything forever). Reversed by obf-1228, below: the thread is kept on the Device, outside the log.
- Ollama's `think: false` for "Let the model think" off (rejected, #318: `/v1/chat/completions` ignores it, tried on 0.40.13), and `/no_think` in the user's turn (rejected: a soft switch of Qwen3's hybrid models only, words in the question for every other model).

## Consequences

- What the model finds and reads reaches the provider: the names of the Areas, Topics and tags, the Routines and Reminders with their check-offs when it lists them, the titles and excerpts of the Notes found, and the Notes read in full with their Sections, Transcripts, Photo Texts, Attachment Texts and Capture Context. Nothing Hidden from AI does, a count included.
- Asking leaves sync running; only a change the model drafts pauses it, until the review.
- A small local model may search poorly or get a tool's arguments wrong; it hears what went wrong and may try again, and the question ends after 24 rounds.

## The phone asks through the desktop (#267)

Amended by #267 (Q640, Q641): the phone holds no provider and no key; it asks the user's own desktop over the paired connection (ADR 0003), and the desktop runs the question as the panel does. The wire and who may ask are in ADR 0003.

- The desktop asks with its own provider and key, on its clock, through `Store::ask` (`Store::answer_question` in `lan_ask.rs`): the same tools, the same system prompt, Hidden from AI out of every request, the earlier exchanges the phone sends asked before the question, as the panel's follow-ups. A change the model makes is a draft of the AI Task, reviewed on the desktop only; the answer says whether a review now waits, read after the question, so that one that failed after a draft says so too.
- The phone gets the answer's text and the ids of the Notes it links, which open on the phone, whether it was cut off, and whether a source could not be checked (`unchecked`, #294; a reply without it is one with none removed). Amended by #314: it also gets the ids of the Notes the model read in full (`read`), for "Also read". A question not answered comes back with its kind and, for a refused key, another error of the provider, no reply from it or one that could not be read, the provider's message.
- The key never leaves the desktop: the provider is named to the phone by its protocol, model and host alone, and every message of a failure has the key and the user and query of the address replaced before it goes out, since a provider may repeat the key it refused and an error the address.
- Before the first question the phone names the provider and what is sent and asks the user's permission (guideline 5.1.2(i)); "Keep as Note" saves the question and the answer on the phone as on the desktop. That screen is the phone's.

### Consequences

- A phone's question reads the desktop's Notes, those Hidden from AI aside, and reaches the desktop's provider; the desktop must be running, at home or through the user's VPN.
- One question at a time on the desktop: a second phone asking meanwhile hears that the desktop is busy.
- A phone's question that opened an AI Task and left it without a change declines it at its end, as the panel does; unlike the panel, it does not see whether the AI port's client works in that task meanwhile without having changed anything yet.

## What it is doing and why it failed (#317)

Amended by #317 (Q722): a question that came back after a second with nothing said looked like one never asked.

- While the provider cannot be asked, no model, no key, an address it may not ask, or "AI (experimental)" off, the question field says so with the fix and Ask cannot be pressed.
- While a question runs, a status line under it says whom it asks and how many Notes the model has read in full so far, with Stop. The count follows the one rule of what a question has read (`ask::note_read`), the same that checks the answer's links: the panel counts the tools it answers on the window's thread, `Store::ask_with` counts for the phone's question.
- The phone learns the count by asking `POST /ask/status` every two seconds by the id it gave the question, and its Stop sends `POST /ask/stop` and drops what comes for that question later (the wire in ADR 0003). A stream of the answer was rejected: the host replies once per request, and a phone of 0.6.0 reads one body.
- A failure stays under its question with its cause and fix until the next question is asked, on the phone and the panel alike, rather than as an announcement at the top, which waits unseen behind another and says only that a question was not answered. Its Details open the cause, the fix and the provider's full message, with Report.
- The phone keeps one connection to its computer for the page (`openAsk`): one made anew whenever the route builds its page again, as it does when an announcement shows at the top, had forgotten the computer, and a question waiting then went nowhere.

## Answers only from the Notes read (#294)

Amended by #294 (Q690, Q691): a plausible answer from general knowledge, such as a date the model guessed, is the worst one for a forgetful user, and the panel answers "what did I write, when, where"; a general question belongs in the provider's own chat.

- The system prompt tells the model to answer only from the Notes it read with `read_note` in this question, never from general knowledge or a guess: an excerpt `find_notes` or `list_new` gives, or a Note an earlier answer named, counts only once the model read that Note in this question; the Areas, Topics, tags, Routines and check-offs the other tools list count too. It links the Note of every statement taken from a Note, and a report of its changes links only Notes it read, and answers "That's not in your Notes", in the language of the question, when the Notes it read hold nothing about it. The prompt stays the same for every question, so that it stays cached.
- A Note counts as read in this question when `read_note` or `read_attachment_text` handed it out without an error. A tool that only names a Note, such as `read_check_offs`, answers for one Hidden from AI or one that does not exist without an error, so it reads none.
- When the model has answered, the core checks every app link to a Note in the text (`ask::checked`, in `Conversation`, so the panel's thread, `Store::ask` and the phone's question all pass through it): a link to a Note not read in this question, which includes every Note Hidden from AI and any id that names none, is removed and its label's words stay as plain text, and the answer is marked `unchecked`. A link's label is read without links, so the check runs again on the text until it removes nothing. Links to other places of the app, to the web, and text in code stay. The Notes the answer links are then read from the checked text, so they are all Notes read. An answer without such a link is not changed and not marked.
- The panel shows "A source could not be checked" under a marked answer, and the phone the same under one marked in the reply. "Keep as Note" keeps the checked text.

### Considered Options

- Dropping a removed link with its words (rejected: the sentence around it would no longer read, and the mark already says that a source is missing).
- Replacing a marked answer with "That's not in your Notes" (rejected, Q691: an answer may hold sources read beside one that is not, and nothing the user could use is thrown away).
- Counting the Notes `find_notes` and `list_new` show as read (rejected: an excerpt is not the Note, and the model is told to read what it uses).

## A small model grounds its answers; "Also read" (#314)

Amended by #314 (Q719): with `qwen2.5:3b`, the end to end check of [obf-1024](https://github.com/paxel/oldbrainfix/issues/331) found the model answering "Your passport is in the blue folder in the desk drawer." from the excerpt of `find_notes`, never calling `read_note`, and answering "That's not in your Notes" to the wifi and the German tyres question without searching at all. Nothing was read, so nothing could be linked, and no source showed (7 of 11 checks green, the same 4 red every time).

- **The system prompt** is five numbered steps in short sentences with a worked example, the rules of #294 unchanged: search with `find_notes` first, always, giving it the question's words one by one; read every Note used with `read_note`, since what `find_notes` and `list_new` show is not enough; answer only from what was read; link every Note used; say "That's not in your Notes" only after a search found nothing. It stays the same for every question, so that it stays cached.
- **Told once to search, told once to read.** The prompt alone did not do it: the model makes one round of tools and then answers. So `Conversation` checks each answer before it counts. When the model answers having called no tool at all, it hears once, as the user's turn, `ask::search_first`: "Search the Notes first for my question "…": call find_notes with its main words", the question quoted (amended by #315: without it, after earlier exchanges, the model searched the words of an earlier question). When it answers having read no Note, and `find_notes` or `list_new` showed it some, it hears once to call `read_note` with `{"id":"note:…"}` for each Note it uses, the first three shown named; the call is spelt out because the model otherwise passed the id as `note`, the key of `read_attachment_text`. Amended by #315: it still did so at times, so a `read_note` call with `note` and no `id` reads the Note by `id` (`ask::mended`), for the read and for what counts as read alike. Then its next answer counts, whatever it says, unless it has no words (amended by #315): an answer without words that was not cut off goes back once per question with what fits, to read the Notes shown, to search (`search_first`), or, when it read or called other tools, "Answer my question "…" from the Notes you read." An answer cut off at its length is never sent back, nor one after a search that found nothing, nor one after another tool, since an answer from the Areas, tags or Routines those list counts. Its first answer stays in the conversation before the word. That is at most three more rounds, within the 24, and a model that reads before it answers, as Claude does, never hears either.
- **What counts as read is unchanged** (`ask::note_read`): a Note an excerpt showed does not count, and no answer that quotes an excerpt is counted as having read it. "Also read" names what the model read in full, the same Notes the links are checked against.
- **"Also read".** Under each answer, the Notes it links come first ("From these Notes"), then "Also read" with the other Notes read in full for this question, in the order read (`Answer::also_read`), each opening its Note on a click or a tap. A small model often reads a Note and answers from it without a link; the user still sees where the answer came from. The phone gets the ids read as `read` in the answer (ADR 0003) and shows them through the same check as the links: none it does not hold, in the Trash, merged, or in a locked Area while it is closed. A phone of 0.6.0 ignores `read`; from a desktop of 0.6.0 it is missing and nothing shows under "Also read".

### Considered Options

- `find_notes` giving fewer and shorter excerpts that say "read_note for the full text" (rejected: with a hint in the output, a title cut to three words, or only the ids, the model still answered without reading, from a guess when it saw no text; a short Note's title is its whole text anyway).
- Counting a Note whose excerpt the answer quotes as "Also read" (rejected: an excerpt seen is not the Note read, #294 rejected counting it, and "Also read" would then promise more than the links' check holds).
- Forcing a tool with `tool_choice` (rejected: Ollama ignored it, and Anthropic's adaptive thinking takes no forced tool).
- Searching a phrase's words one by one when the phrase finds nothing (left out: once the prompt asks for the words one by one, the model gave them so).
- "In the language of my question" in the two words to the model (rejected: with it the model answered again without reading more often; the system prompt already says so).

### Consequences

- An answer before any tool, and one from an excerpt, cost one more request each; a provider that reads first pays nothing more.
- On `qwen2.5:3b` the passport, wifi and tyres questions are read and answered from their Notes; whether the answer also links them still depends on the model, which "Also read" covers.


## A thread with editable questions (#315)

Amended by #315 (Q720): the answers stood the newest first under the field, and an earlier question could not be picked to ask it again in other words.

- **The session is a thread.** The panel and the phone's page show the questions of the session the oldest first, each with its answer, the Notes it links, then "Also read", and Keep as Note; the question asked with its status line, or the last one not answered, ends it. The question field sits under the thread, which scrolls to the newest once a question is asked and once it comes back, its top at the top where it is longer than the room.
- **Edit** beside each question puts it into the field with the cursor at its end; the question keeps its place in the thread, and the one asked from the field joins the thread at its end. Edit is greyed while a question runs, as the field is. On the desktop, Up in the empty field fetches the last question asked.
- **What the model sees.** Each question is still one conversation of its own with the earlier questions and answers of the thread before it, as text; a question asked again after Edit goes after the whole thread, the earlier wording included. The earlier exchanges no longer go as turns of their own but as one block in the question's turn: after the time, "Earlier in this session, for context only:", each exchange as `Q: …` and `A: …`, then "My question now: …". A question without earlier exchanges is sent as before. The phone still sends each question as its own `POST /ask` with the earlier exchanges (ADR 0003); nothing on the wire changes.
- **Why one block.** With the earlier exchanges as turns of their own, `qwen2.5:3b` answered "What is the wifi password?" after "Where is my passport?" with the passport again, or said "That's not in your Notes" without searching: the e2e checks of two questions in a session were green 3 of 5 times on the panel and 0 of 5 on the phone. Replayed against the model ten times each, with the quoted `search_first`: a thread of two followed by a third question found and read its Note 10 of 10 times as one block, 8 of 10 as turns; a follow-up that needs the earlier question ("And the spare house key?" after the passport) 9 of 10 against 6 of 10. Passport then wifi, the first answer as the model gave it, scored 7 of 10 as one block against 9 of 10 as turns.
- **The thread lives as the answers did** (Q632): it is gone once the panel is left or the page closed, and Start over drops it. Nothing new is stored, and the AI port gains no tool. Reversed by obf-1228, below: the thread stays until Start over.

### Considered Options

- Keeping the thread until the app quits (rejected: Q632 decided that an answer is gone when the panel closes, and #315 asks for a thread, not for a longer life). Reversed by obf-1228, below.
- An edited question replacing its place in the thread and dropping the questions after it (rejected: it throws away answers the user may still want, and the thread no longer shows what was asked).
- Up walking further back through the questions, as a shell does (left out: #315 asks for the last question; Edit reaches every other).
- The earlier exchanges as turns of their own, each earlier question marked "Earlier question:" and the current one "Answer this question now:" (rejected: with the quoted nudge 5, 5 and 4 of 5 for passport then wifi, the thread and the follow-up, measured in five replays only; with the unquoted nudge 4, 3 and 3 of 5).
- The search nudge without the question quoted (rejected: passport then wifi 2 of 5 as turns of their own).

## What an answer offers (#316)

Amended by #316 (Q721): Keep as Note was the only thing that could be done with an answer.

- **Four actions in one row** under each answer of the thread, on the panel and the phone's page alike: Copy, Keep as Note, Add to Note… and Share, each under the name the app already gives it. A question not answered has none of them, and an answer without words has no Copy and no Share.
- **Copy and Share hand on the answer alone**, as a Note's formatted text goes to another app (#129): its Markdown source as the model wrote it, its app links kept, each item that starts with a box written as a task list item, and HTML beside it, where an app link is only its label (ADR 0046). The question stays behind, since the reader typed it.
- **Add to Note… adds what Keep as Note keeps**, the question as its first line and the answer after it in Markdown, to an existing Note picked in Add to Note… (#308, the same picker and its "Added to recently"). It goes in as a Section at once, as a capture does: written where that Note lies, so it is sealed for the same people, with no Nudge, and merged into it in one batch. The thread stays, and "Added to “…”" under the answer opens that Note.
- **On the desktop, Share is "Save as Markdown…"**: the desktop has no share sheet, and its Share to an app is "Copy as text" and "Save as Markdown…" (CONTEXT.md), so Copy is "Copy as text" and Share writes the answer into a Markdown file, the name proposed from the question. On the phone, Copy is "Copy text" and Share is "Share to an app", which opens the share sheet with the text and its HTML.
- Nothing goes over the wire: the phone keeps, adds, copies and shares on its own. The AI port gains no tool, since nothing new is stored.

### Considered Options

- Keep as Note as the only button and the other three in a ⋮ menu (rejected: complaint 6 was that nothing else could be done with an answer, and four buttons fit a row that wraps).
- Copy and Share with the question as the first line, as Keep as Note keeps it (rejected: what is pasted or sent is the answer, and the question was typed by the reader).
- On the desktop, Share as a file the system hands on, as an Occurrence's Share saves a calendar file (rejected: that file is what a calendar app imports; an answer's text goes as a Note's does, and "Save as Markdown…" is the desktop's name for that).
- Share left out on the desktop, as Copy as text already hands the text on (rejected: a file keeps the answer outside the app, which the clipboard does not).

## Ask lists Notes by title (obf-1224)

Amended by obf-1224 (1.0.1, #551): Ask could not answer "which Notes do I have in Health?", since it could only search words. The reason `list_notes` was left out above, that the AI port's one hands out every Note's text at once, does not hold for a `list_notes` that gives no text.

- **Ask's own `list_notes`** is a read tool of both cores (`READ_TOOLS`, `askToolNames`), offered by the phone's Ask and the desktop's panel alike (`ASK_TOOLS`). It lists all Notes, those in one Area or Topic (an Area's Topics included), or the Unsorted ones (`unsorted` wins over `place`, and an empty `place` reads as left out), newest capture first, then by id. Each row is what `find_notes` names without the excerpt, its id, title (the first line, cut after 100 characters), capture time, place and whether it is Unsorted, and besides it its kind, its Area and Topic each by id and name, and `changed`: the later of when its text was last edited (as a Section's `modified`, by latest wins) and when its newest Amend or merged Note was captured, null while neither or while that is not after its own capture, as for an older Note merged into it. Never its text past the title, a description, Sections, Transcripts or any other text.
- It gives 50 Notes unless asked for fewer or more, at most 200, from a `from` counted from 0, with `found` counting them all, so a small local model's context survives a large store and the model can page on. Kinds and times are read for the page only.
- It runs as every Ask tool does, as the AI sees the store (`Store::for_ai`, `Store.forAi`): what is Hidden from AI does not exist, and a `place` Hidden from AI is refused as one there is none of ("not an Area or Topic"). Area Locks are not read, as by the other read tools; the phone's Ask page leaves out the sources in an Area closed now.
- The AI port's `list_notes` stays as it is, with the text, on the port only. The panel's tool list (`ask_tools`) takes the definitions of the tools that only read from the phone's read set, so the panel is told Ask's `list_notes` and the `list_tags` that points to `find_notes` instead of the port's `list_notes` search; `Store::ask_tool` and `Store::read_tool` answer `list_notes` with Ask's.
- The system prompts (`SYSTEM`, `READ_SYSTEM`, `askSystem`) name `list_notes` in step 1 for the titles of the Notes in an Area or Topic, the Unsorted ones or all, and step 3 counts the titles the other tools list. The Notes it lists count neither as read nor as shown: an answer that only lists them is not sent back to read first, and a link to one not read with `read_note` is removed as before.

### Considered Options

- Offering the AI port's `list_notes` in Ask (rejected: it hands out every Note's text at once).
- A search argument as the port's has (rejected: `find_notes` searches; this one only lists by place).
- Counting the Notes it lists as shown, so that the model is told to read before it answers (rejected: "which Notes are in Health?" is answered by the titles, and three more reads fill a small model's context).

## Ask reads a Tally's entries (obf-1225)

Amended by obf-1225 (1.0.1, #552): Ask said it could not read a Tally, since `read_note` gives a Tally's fields but none of its entries.

- **`read_tally_entries`** is a read tool of both cores (`READ_TOOLS`, `askToolNames`), offered by the phone's Ask and the desktop's panel alike (`ASK_TOOLS`). Each entry is what the AI port's `read_tally_entries` hands out: when it counts for and its day on the Device's clock, what it counts for each field in the field's unit, its sets and its line of text, everyone's in a Shared Area, newest first. The range is the port's, `from` and `until` as days YYYY-MM-DD, by the entry's day; without one the latest entries come.
- Ask's answer is an object: the latest 200 entries at most (`entries`) and how many there are in the range (`found`), so a Tally of years of entries does not fill a small local model's context; a narrower range reaches older ones. The AI port's own tool keeps handing out every entry as a list.
- It only reads: no entry is written, changed or removed. It runs as the AI sees the store (`Store::for_ai`, `Store.forAi`): a Tally Hidden from AI is refused as one there is none of ("not a Tally").
- The Rust core answers it through `Store::ask_read`, as Ask's `list_notes`, taking the port's entries and cutting them; the Dart core reads the same entries the same way. The system prompts name it in step 1, "Use read_tally_entries with the id of a Tally for what it counted", and step 3 counts the Tally entries the other tools list. They do not count as read Notes: a link to the Tally's Note still needs `read_note`.

### Considered Options

- The AI port's tool as it is (rejected: it hands out every entry of the range at once).
- `from` and `to` (rejected: the port and `read_check_offs` name the range `from` and `until`).
- A `limit` argument (left out: the range narrows what comes, and 200 entries are about what a small local model reads at once).

## Ask helps with the app itself (obf-1223)

Amended by obf-1223 (1.0.1, #550): asked "wie kannst du mir helfen?", Ask searched the Notes for "helfen" and showed three Notes that had nothing to do with the question. The question was about the app, which no Note answers; the nudges of #314 above forced the search and the read anyway.

- **The guide in both apps.** `tool/site/guide-text.js` makes the user guide's pages (`site/<lang>/guide/*.html`, the start page left out) plain text, in English and German: each page's slug and title, the text before its boxes, and each box's lines, its heading with its app link (`oldbrainfix://guide/<page>#<anchor>`, the anchor of the page in that language), its purpose, the phone's and the desktop's steps and its details; pictures are left out. It writes one file, `packages/oldbrainfix_core/lib/src/guide_text.dart`, a Dart const holding the JSON. The Dart core reads the const; the desktop core includes the same file and reads the JSON between its quotes, so both read the same bytes. `tool/site/guide-text.test.js` fails while the file is stale against the site's HTML; a guide page changed means running the generator and regenerating the fixtures.
- **`read_guide`** is a read tool of both cores (`READ_TOOLS`, `askToolNames`), offered by the phone's Ask and the desktop's panel alike (`ASK_TOOLS`; the AI port has none, so `ask_tools` adds it after the port's, and `Store::ask_tool` answers every tool of the read set without an AI Task). Without a page it lists the pages by name and title, without their summaries, which would fill a small local model's context; with a page it gives the page's outline, the text before its boxes and each box's heading with its link and its purpose; with a page and a box, by the anchor its link ends in, that box in full. A page in full would be up to 80,000 characters, more than a small local model's context; an outline is at most about 4,500 and a box at most about 18,000. It reads the guide in the language of the app (`AskConversation.language`, `Conversation::in_language`, the phone's and the window's language), English for any other; an unknown page or box is an error naming those there are.
- **The system prompts** (`SYSTEM`, `READ_SYSTEM`, `askSystem`) tell the model first to decide whether the question is about the app itself or about the Notes. A question about the app, such as "What can you do for me?" or how something works, is not about the Notes: the model never calls `find_notes` for it but calls `read_guide` with `{}`, then with a page and a box, answers from the guide only and links the box it used. The five steps hold for every other question. A guide link is no Note link: the check of the answer's links leaves it as it is, and the app opens the guide's page on the website in its language.
- **Search first offers the guide.** The end to end check with `qwen2.5:3b` found the model answering "How can you help me?" without a tool; told to search, it called `find_notes` with the question's words and answered with the wifi password, the bug of this ticket. So `search_first` now reads "If my question "…" is about the app itself, call read_guide with {}. Otherwise search the Notes first: call find_notes with its main words, …". With it, and with the prompt above, the model read the guide for the English and the German question.
- **The fixed part of a request stays small.** Ollama gives `qwen2.5:3b` a context of 4,096 tokens and cuts a longer prompt from its start, the system prompt included; the model then answered the second question of a session from nothing (the wifi password "stored in note:…, in the Network tab"). The system prompt and the tools took 3,319 tokens with the first wording of this amendment and the page summaries in the list, which left too little for a session's second question or for the list of pages. The shorter prompt paragraph, the short `read_guide` description and the list without summaries bring it to 3,190, and the longest request of the session check to 3,802.
- **The nudges only for an OpenAI-compatible provider.** "Told once to search, told once to read" (#314) is for a small local model. Anthropic's models pick their tools, so a `Conversation` with Anthropic's Messages API is never told to search or to read first. Neither is a model that called `read_guide` in the question, whichever provider: it answers a question about the app, so a search it made as well does not make it read the Notes shown. An answer without words still goes back once (#315), never to search or to read: with "Answer my question "…"." (`answer_again`, `answerAgain`) while no Note was read, since "from the Notes you read" would point a model that read only the guide to "That's not in your Notes", and with "Answer my question "…" from the Notes you read." once one was.

### Considered Options

- The guide's page in full, or paged by characters as `read_attachment_text` (rejected: the box a question needs may stand far down a long page, which a small model does not page to).
- The guide as a Flutter asset handed to the Dart core, as `assets/help/whats_new.json` (rejected: the core would need it handed in on every question; a const needs nothing).
- Two generated files, a Dart const and a text file for the desktop core (rejected: one file both read cannot drift).
- The nudges off for every provider (rejected: `qwen2.5:3b` still answers from an excerpt or without a search, as #314 found).

## The thread stays until Start over (obf-1228)

Amended by obf-1228 (1.0.1, #555), reversing Q632: an answer often links the Notes it came from, and the user follows a link to read one and comes back to ask on. On the phone the thread was gone once the page was left, so a link in an answer that leaves the page, such as one to the Agenda, lost the investigation, and so did a restart of the app, such as after a link to the web sent it to the background.

- **Kept until Start over.** The panel and the phone's page keep their thread, the questions answered with their answers, through leaving the panel or the page, opening a Note from it and a restart of the app; only Start over drops it. A question still asked when the page is left is still dropped, and a question not answered is not kept.
- **On this Device only.** The thread is a local setting of the Device (ADR 0008), `askThread`, under the same key and in the same shape in both cores (`ask_thread.dart`, `ask_thread.rs`): a JSON list, the oldest first, each exchange with its question, the answer's text, the Notes it links (`notes`) and read (`read`), `cut` and `unchecked`, the provider's name and the model, which Report answer names, and the Notes it was kept as (`kept`) and added to last (`added`), by id. The provider's address and key are not kept with it. It is never synced, never in the log and in no Backup, under the same protection as the store.
- **Nothing Hidden from AI kept with it.** Each time the thread is read, the Notes it names that are now Hidden from AI, or no longer on the Device, are left out: their ids, and their links in the answers, whose words stay as plain text, as the check of the answer's links does (#294); what is left out is written back so. The words of an answer stay as the model gave them, and go along with a follow-up as before. A Note in a closed locked Area or in the trash stays in the thread and is only not shown, as before.
- **Titles are read again.** The thread keeps Notes by id; the titles under an answer are read from the Notes when it is shown.

### Considered Options

- The thread in the app's own storage beside the store, such as SharedPreferences on the phone (rejected: the thread holds what the Notes say, and belongs under the store's protection).
- Several saved threads with a list and New chat (left for 1.1.0; done by obf-1232, ADR 0082, where Start over drops the open chat only).
- Dropping a Note from the thread at once when it is marked Hidden from AI (left out: a mark may arrive by sync while Ask is not open; reading the thread checks every mark, whoever set it).

## Ask reads the compendium (obf-1336)

Amended by obf-1336 (#672): the guide's boxes became short (obf-1334), their depth moved into the compendium, a page under `site/<lang>/compendium/` for each guide page with one section per box. Ask answered from the boxes only.

- **The box and its section apart.** `tool/site/guide-text.js` keeps each box's lines to its heading with its app link, its purpose and the steps on each Device, which `read_guide` gives as before; beside them each box holds its compendium section's name (`name`, the box's name, which can differ from its anchor) and the section's text as lines (`deep`), in the same generated file both cores read. A box read with `read_guide` is at most about 1,000 characters.
- **`read_compendium`** is a read tool of both cores after `read_guide` (`READ_TOOLS`, `askToolNames`, `ASK_TOOLS`). It takes the page and the box `read_guide` took (`{"page": "<slug>", "box": "<anchor>"}`, both required) and gives the section's lines in the language of the app, English for any other, with the box, the page and the page's title. A question pays for the depth only when the box does not answer it.
- **Cut at 4,000 characters.** A section is up to about 18,000 characters, which would flood a small local model's context; the cut is fixed, not measured against a model. Longer than 4,000 characters (`compendiumChars`, `COMPENDIUM_CHARS`, counted by code point in both cores), it keeps its whole lines that fit (the first line cut inside when it alone is longer) and ends with the line "Cut here; the rest is at https://paxel.github.io/oldbrainfix/<lang>/compendium/<page>.html#<name>", in the language read. An unknown page or box is the same error as `read_guide`'s, naming those there are; a call without a page or a box is an error asking for both.
- **The prompts** (`SYSTEM`, `READ_SYSTEM`, `askSystem`, `askChangeSystem`) add one clause after the steps of the guide: "when that box does not answer in enough detail, call read_compendium with the same page and box". A model that called `read_compendium` in a question is not nudged, as one that called `read_guide`. The clause and the tool lengthen the fixed part of a request; the end to end check shows whether Ollama still keeps the whole prompt.

### Considered Options

- The section in every box `read_guide` gives, after "More details:" (rejected: every question about the app paid for up to 18,000 characters; with a tool of its own, a question pays for the depth only when it needs it).
