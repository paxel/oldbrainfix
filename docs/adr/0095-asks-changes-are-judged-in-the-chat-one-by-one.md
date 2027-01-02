# Ask's changes are judged in the chat, one by one

Ask's changes waited in one AI Task, accepted or rejected whole on a page of its own (ADR 0022, ADR 0026, ADR 0063). On the phone the way to that page was the first line of the scrolling chat, so nobody found it (obf-1418, #764). Now the chat shows them under the answer that made them, with Accept, Reject and Inspect for the answer and for each change. Both cores do it alike.

## What one change is

- **A change is what one tool call of Ask drafted.** A call often writes several entities that only make sense together: a Checklist with its lines, a Join with the Routines it moves, a deleted Topic with the Notes it lets go. Taking a call apart would leave half of it.
- **Two calls that drafted on the same entity are one change.** The review compares the log with the last draft, so there is one difference to judge. It stands under the latest answer that drafted on it.
- **Accept takes what a change needs.** When a change names an entity that another change makes, such as a Note filed into a new Topic, accepting it accepts that one too.
- **Reject takes what needs the change.** Rejecting the new Topic rejects the filing into it. So nothing kept or still waiting names an entity that was rejected.

## Where it is kept

- **The drafts stay in the one pending set of kind `ai-task`**, in the bytes of ADR 0022. Deciding on some of them writes or drops only their drafts; the set is gone with its last one.
- **Which drafts are Ask's is the local setting `askChanges`**: a JSON list, the oldest first, of `{"entities":[…],"id":…}`, one per tool call. It holds ids only, never a value, since a change may hold a password. It is never synced, never in the log and in no Backup, like the chats (ADR 0082).
- **An answer in the chat names its changes by those ids** (`changes`). An entry without the field, as every one kept before, names none.
- An id whose drafts are all decided is dropped from the setting. An answer that names it shows nothing for it.

## Nothing waits out of sight

- Changes of Ask that no answer of the open chat names stand at the end of the chat, under a heading of their own. That covers another chat, a chat dropped by Start over or by the cap of 50, a question that failed or was stopped after a change, and what waited before the update.
- While changes wait further up than the last answer, a line above the question field says so and goes to them. It does not scroll with the chat.
- Accept and Reject are off while a question runs, since the model may still draft on the same entity.

## The AI port

The desktop's AI port drafts into the same set. What `askChanges` does not name is the port's, on the desktop: only that is on the review page, and Accept all and Reject all there act on only that, together with what it needs or what needs it. The phone has no port, so there everything that waits is Ask's.

## Considered Options

- One set per answer (rejected: a later question must read and may change what an earlier one drafted, and the tools read one set).
- The answer's mark in the pending file (rejected: its bytes are the same in both cores and in stores already written).
- A field at a time (rejected: a Routine without its rule, or a Note without its type, is no change anybody would keep).
- Everything connected by a reference as one change (rejected: five Notes filed into one new Topic could only be judged together).
- The entities in the chat's own setting (rejected: Start over would drop the only record that a waiting change is Ask's).

## Consequences

- Accept may keep more than the one change shown, and Reject may drop more. The screen names the others before it does so.
- The rules of the old review page hold in the chat: passwords and one-time codes are covered, a change in a locked Area is named only as locked, and a field the user edited since keeps the user's value.

## Changes to earlier decisions

- ADR 0022: a set can be decided in parts.
- ADR 0063: the phone's review page is gone.
