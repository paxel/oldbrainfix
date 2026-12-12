# Ask picks its model from the provider's list

Amends ADR 0026, 0051 and 0063. The model was set once in the settings, typed by its exact name, which a forgetful user does not know and which a provider changes over time (obf-1249, #563, Q19 of 2026-12-06). Ask now offers the models the provider lists, beside the question, and the model picked stays the model asked. Both cores build the request and read the reply alike (`ask.dart`, `ask.rs`, the fixture `ask-tools`).

## The provider lists its models

- The models are listed with one GET: Anthropic's `https://api.anthropic.com/v1/models?limit=1000` with `x-api-key` and `anthropic-version`, as a question sends them; an OpenAI-compatible provider's `<base URL>/models`, the base URL trimmed of its trailing slashes, with `Authorization: Bearer` only when a key is entered, as a local Ollama needs none (`models_request`, `askModelsRequest`). The body is empty. One page is read; a thousand models are more than any provider lists.
- Both replies list the models under `data`, each with its `id`: Anthropic's `{"data": [{"type": "model", "id": …, "display_name": …}], "has_more": …}`, OpenAI's and Ollama's `{"object": "list", "data": [{"id": …, "object": "model"}]}`. The ids are read trimmed as the cores trim (Unicode white space), each once, in the provider's order; an empty id, one that is no text and an entry that is no object are passed over (`models_of`, `askModelsOf`). A reply without a `data` list is unreadable.
- A failure is a question's: 401 and 403 a refused key, another error status the provider's error with its message, a body that is no JSON unreadable, no reply the network. The kinds and the provider's messages are those of `Conversation::take` and `AskConversation.take`.
- The transport gets the list as it posts a question: HTTPS, or HTTP on this computer and the home network, following no redirect, so that the key goes to the address entered only. It waits 30 seconds for a connection and 20 seconds for the whole list, which the user waits for (`Transport::get`, `AskTransport.get`).

## What listing sends, and when

- Listing sends the API key and no Note, nothing of the Notes and nothing Hidden from AI.
- It is refused, without a request, while "AI (experimental)" is off, while the base URL is not one Ask may ask, and while Anthropic has no key (`Provider::unlisted`, `AskProvider.unlisted`, `Store::ask_models`). No model need be named: listing is how one is picked.
- The phone lists only once the user allowed its provider (the permission of ADR 0063, App Store guideline 5.1.2(i)), as it asks only then; since the permission names the model, a model not yet allowed is allowed before its first question, and a provider without a model is listed only once one is typed and allowed. The desktop lists nothing while a dialog is over the Ask panel, so a half-typed address or key is never sent.

## The model picked sticks

- The combo box at the question field (beside it on the desktop, in a row above it on the phone, where a model name does not fit beside it) offers the provider's models and takes one typed; the model picked or typed is the Device's model setting (`ask:anthropic:model`, `ask:openai:model` on the desktop, the phone's provider in its secure storage), asked for every later question on this Device until another is picked. The provider's settings show the same choice: the phone's page behind the Ask page's ⚙ (in Settings before obf-1285), the desktop's AI settings.
- The x beside a model removes it from the list offered, which holds the models listed that were not removed, in the provider's order (`offered_models`, `offeredAskModels`). The models removed are a local setting of the Device per protocol, a JSON array of their names (`ask:anthropic:removed`, `ask:openai:removed` on the desktop; the phone keeps them beside its provider): never synced and in no Backup, like the rest of the provider's entry. A model removed comes back once it is picked or typed. Removing the model asked leaves it asked.

## The AI port

`read_settings` names the model Ask asks (`askModel`, null while none is named) and the models removed (`askModelsRemoved`), read only like every setting there; no tool sets them, and none reads the provider's address or key.

## Considered Options

- Listing the models from a list shipped with the app (rejected: it is out of date the day a provider adds one, and a local model's names are the user's own).
- A model per question that falls back to the setting after it (rejected, Q19: the user asks the next question with the model just picked).
- Showing Anthropic's display names (rejected: the id is what the request sends and what an OpenAI-compatible provider lists alone).
- Reading every page of Anthropic's list (rejected: `limit=1000` holds all of them).
- Syncing the models removed (rejected: each Device asks its own provider, ADR 0063).
- A tool of the AI port that sets the model or the models removed (rejected: the provider's entry is the Device's own and its settings were never set through the port, ADR 0051; reading them is enough to set Ask up with the user).

## Consequences

- Choosing a model asks the provider once, with the key; nothing is sent while the AI is off or the address may not be asked.
- A provider that lists no models still takes a model typed by hand.

## Changes to earlier decisions

- ADR 0051: the model is picked from the provider's list as well as typed; `read_settings` now names the model and the models removed, still never the provider's address or key.
- ADR 0063: each Device keeps the models removed beside its provider, never synced and in no Backup; the transport gets as well as posts.
- ADR 0026: `read_settings` gains `askModel` and `askModelsRemoved`, read only.
