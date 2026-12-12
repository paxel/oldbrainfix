# Ask only reads: the AI port and AI Tasks are gone

Withdrawn in 1.0.1 (obf-1211): the AI port, AI Tasks, their review and the model's write tools are back as ADR 0026, ADR 0022 and ADR 0051 describe them, and the Ask panel drafts through them again. The phone's question through the desktop stays gone (ADR 0063). The eight read tools named below are still the tools the phone's Ask offers (ADR 0063). Since obf-1288 the phone's Ask may change the Notes too once the user allows it, each change waiting in an AI Task for Accept (ADR 0063).

Supersedes ADR 0026, and the parts of ADR 0051 about AI Tasks. An AI model changing the user's Notes did not work out on the desktop (obf-1191, Q30): the AI port, an MCP server on the loopback for one AI Task at a time, its review, and every tool that let a model write or set something up are removed. What stays is the Ask panel, which only reads, and the phone's question through it.

## What stays

- The Ask panel (ADR 0051) with its thread, Edit, Copy text, Keep as Note, Add to Note… and Save as Markdown…, and the phone's question through the desktop (`lan_ask.rs`), which ADR 0063 (obf-1192) removed in turn.
- The model's tools are the read tools the panel offered before, and nothing else (`ASK_TOOLS` in `ai_tools.rs`): `read_note`, `read_attachment_text`, `list_places`, `list_tags`, `find_notes`, `list_new`, `list_routines` and `read_check_offs`. Their descriptions no longer name the tools that are gone. A call of any other name, a former write tool included, is answered as a tool there is none of, and nothing is written. The system prompt tells the model that it only reads.
- Every tool runs as the AI sees the store (`Store::for_ai`); Hidden from AI (ADR 0049) holds as before.
- Pending Changes (ADR 0022) stay for Area offers and Sent Items.

## What goes

- `ai_port.rs` and `ai_task.rs`. The AI port's local settings (`ai:token`, `ai:port`, `ai:reach`) are read by nothing; a value an earlier version left stays unread.
- The pending set kind `ai-task`, `Store::drafting` and the checks of what an AI Task may write. The thread scopes keep reading the log alone (`Store::log_only`) and reading as the AI.
- On the desktop: the AI port's card in the AI settings, the review of the AI Task with its line diff of a text (`text_diff.rs`, obf-1166), the line "AI Task waits for review" at the top, and AI ▸ Review the AI Task. The AI menu keeps its main switch, Ask… and AI settings….
- `read_settings`, `list_notes`, `read_photo`, `list_code_languages`, the read tools of the user's own data but the check-offs, and every write and set-up tool.

## An AI Task left waiting

An AI Task an earlier version left waiting on the desktop is rejected when the store opens: its pending file is deleted, and its Notes stay as they were before it, as a Reject left them. The user is not asked: nothing of it was ever kept, and nothing now can review it.

The phone's reply keeps its `review` key, always false from this desktop, so that a phone of an earlier version reads it as before; a phone that asks an earlier desktop may still hear true.

## Considered Options

- Keeping the AI port and only removing the Ask panel's writes (rejected, Q30): the port was the larger part of what did not work out.
- Asking the user what to do with an AI Task left waiting (rejected: the review it would need is gone, and rejecting loses nothing that was kept).

## Consequences

- No model changes anything in Old Brain Fix. Anything new a Note can hold gets a read tool, never a write or set-up tool.
- The phone's Ask page keeps the line about a review waiting until its own change (obf-1192); from this desktop it never shows.
