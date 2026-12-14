# OMP subagent lifecycle markers and retirement

Home Manager installs `gproxy-subagent-lifecycle.ts` as an OMP extension.
It uses OMP's `ctx.agent.kind`, not task depth, to distinguish subagents
from parent sessions. The extension records only identifiers and lifecycle
timestamps, never prompts, outputs, credentials or transcript paths.

Each subagent writes a `gproxy-subagent-lifecycle-v1` custom session entry
and emits `gproxy:subagent-lifecycle` on OMP's event bus. Custom entries
are operational metadata, not model context. They survive session persistence.
Markers include the OMP session ID, agent ID, parent **agent** ID, a revision,
phase, completion timestamp and close timestamp. A parent agent ID is not a
parent session ID and must not be used as one.

On requests to the configured GProxy ChatGPT route only, the extension adds
the identity as the string-valued Responses `metadata.gproxy_subagent`.
It preserves other request metadata and does not change model selection.

## Safety boundary

A successful final assistant reply with no pending continuation or messages
records `completed`. Errors, aborts, truncation, tool handoffs and missing
replies do not. Resuming the session clears old completion evidence.
**Completion, shutdown, parking and explicit kill tombstones remain
non-retirement events**, so every marker still carries `retired: false` and
`cleanupEligible: false`.

Permanent retirement is an explicit, irreversible **transcript deletion**:
the installed extension wraps OMP's `FileSessionStorage` and
`IndexedSessionStorage` `deleteSessionWithArtifacts` methods and inspects the
transcript *before* deletion. Only a transcript whose last
`gproxy-subagent-lifecycle-v1` subagent marker proves its identity is
enrolled. Main sessions, transcripts without a marker and failed deletions
are ignored. A separate out-of-process deletion path (for example `omp gc`)
cannot be observed by the extension runtime until extended.

A retired identity is written to a local `0600` outbox at
`~/.omp/agent/gproxy-lifecycle-outbox.json` containing only the identity,
retirement ID, timestamps, attempt count and last delivery error. It is
delivered to `POST {chatgpt provider mount}/subagent-lifecycle` with the
configured `OPENAI_API_KEY` and `x-gproxy-harness: omp`. The outbox item is
removed only after GProxy returns a valid receipt matching its retirement ID.
Failed deliveries retain the same retirement ID and retry with bounded
exponential backoff (also on main-session startup and every 30 seconds).
No prompts, outputs, transcript paths, cookies or keys are stored in the
outbox or sent in the retirement body.

## GProxy receipt and cleanup

GProxy accepts the receipt only on the `omp` harness and only when the
subagent identity matches a conversation binding recorded from earlier
subagent turns for a visible credential. It durably marks that binding retired
and persists the receipt in provider-scoped state before acknowledging it.

Cleanup runs in the host background worker after a **24 hour grace period**.
Before each deletion it re-reads the binding and refuses cleanup if the
subagent was revived/rebound (a later turn reactivates the binding), if the
credential/identity no longer matches, or if the permanent-retirement receipt
does not match. Only conversations bound to that exact subagent identity and
credential are soft-deleted; parent chats are never bound or touched.
Failed deletions remain queued and retry with bounded exponential backoff.
Completed/cancelled receipts are retained for 30 days for idempotent replies.

## Verification

```sh
bun test modules/aspects/ai/gproxy-subagent-lifecycle.test.ts
```

Only the extension source is installed. Tests and this document are not
discovered as OMP extensions. Home Manager must be rebuilt separately;
editing dotfiles does not activate this extension in an existing session.
