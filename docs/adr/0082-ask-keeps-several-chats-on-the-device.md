# Ask keeps several chats on the Device

Amends ADR 0051 (its obf-1228 section). The thread kept until Start over was one: a new topic meant throwing away the investigation before, and the user, who forgets, could not come back to it (obf-1232, #559). Ask now keeps several chats, with New chat and a list of the earlier ones, on top of the stored thread of obf-1228. Both cores keep them alike (`ask_thread.dart`, `ask_thread.rs`).

## The open chat and the earlier chats

- **The open chat is the thread of obf-1228.** It stays the local setting `askThread`, under the same key and in the same shape, so a thread kept before the update is the open chat after it, with nothing to migrate.
- **The earlier chats are one more local setting**, `askChats`: a JSON list of chats, the one left last first, each a list of exchanges in the shape of `askThread`, the oldest first. Like the thread it is never synced, never in the log and in no Backup, under the same protection as the store.
- **New chat** puts the open chat, if it holds an answered question, first in the list and leaves an empty one open. **Opening an earlier chat** from the list makes it the open chat, takes it out of the list, and puts the chat open before first in the list. An empty chat is never kept.
- **Start over** still drops the open chat, for good; the earlier chats stay. A chat is deleted by opening it and Start over.
- **At most 50 earlier chats** are kept; beyond them the oldest goes.
- **Nothing Hidden from AI kept with them.** Each time the earlier chats are read, every chat is checked as the open thread is: the Notes now Hidden from AI or no longer on the Device are left out, their ids and their links, their words staying, and what is left out is written back so. A chat opened from the list is therefore clean before a follow-up sends its answers to the provider.
- **While a question runs**, New chat and the list are not offered, as Start over is not, so an answer never lands in another chat.
- The list names each chat by its first question.

## Considered Options

- One list holding every chat, the open one marked (rejected: it moves the thread kept by obf-1228 to a new key, and an update that failed halfway would lose it).
- New chat in place of Start over (rejected: deleting a chat must stay possible without a list of its own, and obf-1228's Start over is in the guide and the users' hands).
- A delete button per chat in the list (left out: opening it and Start over does it, with the chat in view first).
- No cap (rejected: every answer lies in one setting string, read whole each time the list is shown).
- Syncing the chats (rejected: each Device asks its own provider, ADR 0063, and the thread was kept on the Device for the same reason, ADR 0051).

## Consequences

- A thread of obf-1228 survives the update as the open chat.
- The 51st chat left drops the oldest without asking.

## Changes to earlier decisions

- ADR 0051: "Several saved threads with a list and New chat", left for 1.1.0 there, is this decision; Start over drops the open chat only.
