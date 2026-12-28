Instructions for AI coding agents working in this repository.

## Agent skills

### Issue tracker

Issues live as GitHub Issues (`gh` CLI). See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-role vocabulary, label string equals role name. See `docs/agents/triage-labels.md`.

### UI laws

Navigation, capture, Agenda, cards, look and notifications. See `docs/agents/ui-laws.md`. Check every screen change against it.

### Guide writing

The user guide's short boxes with Phone and Desktop tabs. See `docs/agents/guide-writing.md`. Check every guide change against it.

### Readers

Who reads the README, the site, the changelog and the store texts, and which files those are. See `docs/agents/readers.md`. Every change to such a text is written and tested with the `agent-skills:plain-docs` skill.

### Ask end to end

Every Ask change is checked against a real local model with `tool/ask-e2e.sh`. See `docs/agents/ask-e2e.md`.

### Domain docs

Single-context: `CONTEXT.md` + `docs/adr/` at repo root. See `docs/agents/domain.md`.
