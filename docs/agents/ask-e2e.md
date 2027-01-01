# Ask end to end

How AI coding agents check an Ask change against a real local model ([obf-1024](https://github.com/paxel/oldbrainfix/issues/331)). The fakes in `tests/ask.rs`, `ask/tests.rs` and the Dart core's `ask_test.dart` prove the protocol, not that a model can use it. Every Ask ticket is also run through this check, and its report carries the output and the screenshots.

The fakes are the gate: an Ask ticket is done when they are green. This check measures how well one model uses the prompt and the tools on one machine; its result goes on the ticket as a report, and a red run does not hold the ticket open.

## Run it

```sh
tool/ask-e2e.sh run                 # build, start Ollama, run every check, stop
tool/ask-e2e.sh run the_desktop     # only the tests whose name holds the filter
tool/ask-e2e.sh start               # start Ollama and pull the model, then…
tool/ask-e2e.sh test [filter]       # …run against it, as often as needed
tool/ask-e2e.sh stop
```

- The script starts Ollama, pinned by digest, in a `docker` or `podman` container on `127.0.0.1:11435`, beside any Ollama of the user's own on 11434. It pulls the model and loads it once, so no test pays for the model load. The first question after a start still takes longer, while Ollama reads the system prompt and the tools for the first time (about 100 s on a CPU); the desktop's tests therefore ask one untimed question first (`warm`).
- The models are kept outside the repo in `ASK_E2E_CACHE` (default `~/.cache/oldbrainfix/ask-e2e`). The panel's PNG files go to `ASK_E2E_SHOTS` (default the system's temp folder), never into the repo.
- Ollama runs with `OLLAMA_CONTEXT_LENGTH` set to `ASK_E2E_CONTEXT` (default 16384). With changes on, Ask's request is about 12700 tokens (64 change tools since obf-1355); Ollama's own default of 4096 cuts it, and the model then makes calls that are all refused. The Ask settings of both apps say so when changes are on.
- The model is `ASK_E2E_MODEL` (default `qwen2.5:3b`). Pass the user's model, such as `qwen3:4b`, for a ticket about local models.
- The Rust build runs before the model starts, at `ASK_E2E_JOBS` jobs (default 1). The gui tests link ALSA and draw through wgpu, as `tool/guide-frames.sh` does: a software Vulkan such as lavapipe draws the PNG files.
- `test` after a code change rebuilds while the model is loaded. Use `run`, or build first with Ollama stopped.
- No CI job runs it. The tests in `desktop/crates/oldbrainfix-gui/tests/ask_e2e.rs` are all `#[ignore]`, and the script runs them one at a time with `--ignored --nocapture`.

## What it checks

Real questions on seeded Notes, through the real code path: `Store::ask` with the real `Web` transport. Each seeded store switches on "AI (experimental)" first (#334); without it the desktop asks no provider.

- **Desktop**: three questions whose answer is in one Note (English and German), one whose answer is in none, two about the app itself (English and German, the window in that language), whose answer reads the guide with `read_guide` and links no Note (obf-1223); a call of `read_compendium` for a box's details counts as reading the guide too, but is not required (obf-1336), an Ollama that is stopped, and a model it lacks. With "Let the model think" off, the default, each of the three carried `reasoning_effort: "none"` in every request, no reply split thinking out, and no `</think>` is left in the answer (#318).
- **Phone** ([obf-1301](https://github.com/paxel/oldbrainfix/issues/631)): since obf-1192 (ADR 0063) the phone asks its own provider directly through the Dart core (`AskOnDevice.ask` with `WebTransport`), no longer through the paired host. `packages/oldbrainfix_core/test/ask_e2e_test.dart` asks the Ollama on `127.0.0.1:11435` with the real `WebTransport` on seeded stores, after the Rust checks; it skips itself unless the script passes `ASK_E2E_URL`, so the core's suite and CI never run it. `tool/ask-e2e.sh run phone` runs it alone. A question whose answer is in one Note: answered within the limit, with words, the Note read, `reasoning_effort: "none"` in every request, no `</think>`. The page itself and the thread are proven by `test/ask_screen_test.dart` with a fake transport.
- **A change by the phone's Ask** (obf-1288, ADR 0063), in the same file, on a store seeded with a Plain Note "Wifi at home" whose lines are `user: ada` and `pass: hunter2`, and a Note in an Area Hidden from AI:
  1. With `mayChange` on, ask "Make a Login of my Wifi at home Note." Before it, untimed, the test sends one request with the same system prompt and tools (`_warm`), so that Ollama has read their 12700 tokens once, as after a Device's first such question (obf-1345): a CPU alone reads them for about five minutes, which no limit of a question fits. Every request carries `askChangeSystem` and the change tools after the read tools. Afterwards `Store.aiTask` names a set of kind `ai-task`, not shown, whose drafts make the seeded Note a Login (`kind` a Login, its username `ada`); the answer has words.
  2. Nothing reached the log: `currentSeq()` is what it was before the question, and the seeded Note read outside `forAi` is still a Plain Note with its text as it was.
  3. No draft names the hidden Note or its Area, and no request, tool outputs included, holds their ids or words.
  4. `askChanges` lists the change under the Logins, as the chat shows it (obf-1418); `acceptAskChanges` keeps it, the Note read outside `forAi` is then a Login, and `aiTask` is null.
  5. With `mayChange` off, the same question's requests carry no change tool and the system prompt that only reads, no `ai-task` set is opened, and the log is unchanged.
- **Panel**: the Ask panel drawn with a real answer, with an answer that is not in the Notes, and with Ollama stopped, its failure under the question and then its Details (`ask-answered.png`, `ask-not-in-notes.png`, `ask-ollama-stopped.png`, `ask-ollama-stopped-details.png`). Two questions of one session in its thread, the first above the second, then Edit putting the first into the field (`ask-thread.png`, `ask-thread-edit.png`, #315). A real answer copied with Copy as text, its Markdown on the clipboard with HTML beside it, then added with Add to Note… to a seeded Note picked by its filter, as a Section of the question and the answer (`ask-actions.png`, `ask-add-to-note.png`, `ask-added.png`, #316). The AI settings at the Ask panel's card with "Let the model think" and the models tried with Ask (`ask-settings.png`, #318), which needs no model. The phone's page itself is Flutter and drawn by none of these: its thread and the actions on its answers, which send nothing over the wire, are proven by `test/ask_screen_test.dart` with a fake transport.

The asserts do not depend on the model's wording. An answer arrives within `ASK_E2E_LIMIT_SECS` (default 120) and has words. The Notes read include the seeded Note that holds the answer. A question the Notes hold nothing about ends with "That's not in your Notes" or links no Note. A failure comes back as its kind (`Network`, `Provider`) with a message. Before any assert, each test prints the question, every round with its time, tokens and tool calls, the answer, its links and the Notes read. A red test therefore still shows what the model did. After the run the script prints `ollama ps` and Ollama's log lines about the context.

A red check on unchanged code is a finding for the ticket, not a reason to loosen the assert.
