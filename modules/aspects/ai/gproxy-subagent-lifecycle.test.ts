import { expect, test } from "bun:test";
import { promises as fs } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import type { ExtensionAPI } from "@oh-my-pi/pi-coding-agent";
import plugin, {
  chatgptBaseUrl,
  enqueueRetirement,
  extractTranscriptIdentity,
  flushOutbox,
  lifecycleChannel,
  markerType,
  nextMarker,
  processDeletedTranscript,
  retirementEndpoint,
  wrapDeleteSessionWithArtifacts,
  type RetirementDeps,
  type SubagentIdentity,
} from "./gproxy-subagent-lifecycle";

function harness(kind = "sub", parentId: string | undefined = "Main") {
  const handlers = new Map<string, (event: any, ctx: any) => unknown>();
  const entries: any[] = [];
  const emitted: any[] = [];
  const ctx = {
    agent: { kind, id: "worker", parentId, name: "explore", depth: 0 },
    model: { baseUrl: chatgptBaseUrl },
    sessionManager: {
      getSessionId: () => "child-session",
      getEntries: () => entries,
    },
    hasPendingMessages: () => false,
  };
  plugin({
    on(name: string, handler: (event: any, ctx: any) => unknown) {
      handlers.set(name, handler);
    },
    appendEntry(customType: string, data: unknown) {
      entries.push({ type: "custom", customType, data });
    },
    events: {
      emit(channel: string, data: unknown) { emitted.push({ channel, data }); },
    },
  } as unknown as ExtensionAPI, { installHooks: false });
  return {
    entries, emitted, ctx,
    emit(name: string, event: unknown = {}) { return handlers.get(name)!(event, ctx); },
    latest() { return entries.at(-1)?.data; },
  };
}

test("main sessions and subagents without parent identity never receive markers or payload changes", () => {
  for (const h of [harness("main"), harness("sub", "")]) {
    h.emit("session_start");
    h.emit("agent_start");
    h.emit("agent_end", { messages: [{ role: "assistant", stopReason: "stop" }] });
    h.emit("session_shutdown");
    expect(h.entries).toEqual([]);
    expect(h.emit("before_provider_request", { payload: { model: "test" } })).toBeUndefined();
  }
});

test("successful completion is durable metadata, not permission to delete", () => {
  const h = harness();
  h.emit("session_start");
  h.emit("agent_start");
  h.emit("agent_end", { messages: [{ role: "assistant", stopReason: "stop", content: "private output" }] });
  expect(h.latest().phase).toBe("completed");
  expect(h.latest().completedAt).toBeNumber();
  expect(h.latest().cleanupEligible).toBe(false);
  expect(h.latest().retired).toBe(false);
  expect(h.entries.every(entry => entry.customType === markerType)).toBe(true);
  expect(h.emitted.at(-1).channel).toBe(lifecycleChannel);
  expect(JSON.stringify(h.entries)).not.toContain("private output");
});

test("shutdown does not turn a completed or parked session into a retired session", () => {
  const h = harness();
  h.emit("agent_start");
  h.emit("agent_end", { messages: [{ role: "assistant", stopReason: "stop" }] });
  const completedAt = h.latest().completedAt;
  h.emit("session_shutdown");
  expect(h.latest()).toMatchObject({
    phase: "closed", completedAt, retired: false, cleanupEligible: false,
  });
  expect(h.latest().closedAt).toBeNumber();
});

test("automatic continuations, async work and queued messages are not completion", () => {
  for (const flags of [{ willContinue: true }, { awaitingAsyncWork: true }, { pending: true }]) {
    const h = harness();
    h.ctx.hasPendingMessages = () => Boolean("pending" in flags && flags.pending);
    h.emit("agent_end", { messages: [{ role: "assistant", stopReason: "stop" }], ...flags });
    expect(h.latest()).toMatchObject({ phase: "waiting", completedAt: null, cleanupEligible: false });
  }
});

test("aborts, errors, truncation, tool handoffs and missing final replies are retained", () => {
  for (const reason of ["aborted", "error", "length", "toolUse", undefined]) {
    const h = harness();
    const messages = reason ? [{ role: "assistant", stopReason: reason }] : [];
    h.emit("agent_end", { messages });
    expect(h.latest()).toMatchObject({ phase: "failed", completedAt: null, cleanupEligible: false });
  }
});

test("resuming a session clears previous completion evidence and preserves revision ordering", () => {
  const h = harness();
  h.emit("agent_end", { messages: [{ role: "assistant", stopReason: "stop" }] });
  const revision = h.latest().revision;
  h.emit("session_start");
  expect(h.latest()).toMatchObject({ phase: "registered", revision: revision + 1, completedAt: null });
  h.emit("agent_start");
  expect(h.latest()).toMatchObject({ phase: "running", completedAt: null, closedAt: null });
});

test("only the configured ChatGPT route receives subagent identity metadata", () => {
  const h = harness();
  const payload = { metadata: { caller: "preserved" }, input: "private prompt" };
  h.ctx.model.baseUrl = "https://unrelated.example/v1";
  expect(h.emit("before_provider_request", { payload })).toBeUndefined();
  h.ctx.model.baseUrl = chatgptBaseUrl;
  const result = h.emit("before_provider_request", { payload }) as any;
  expect(result.metadata.caller).toBe("preserved");
  expect(JSON.parse(result.metadata.gproxy_subagent)).toEqual({
    version: 1, kind: "sub", sessionId: "child-session", agentId: "worker", parentAgentId: "Main",
  });
  expect(payload.metadata).toEqual({ caller: "preserved" });
  expect(JSON.stringify(h.entries)).not.toContain("private prompt");
});

test("different session identities never inherit completion or revision", () => {
  const identity = { sessionId: "child", agentId: "worker", parentAgentId: "Main" };
  const completed = nextMarker(identity, undefined, "completed", 100);
  const resumed = nextMarker({ ...identity, sessionId: "different" }, completed, "registered", 200);
  expect(resumed).toMatchObject({ revision: 1, completedAt: null, closedAt: null, cleanupEligible: false });
});

const identity: SubagentIdentity = {
  version: 1,
  kind: "sub",
  sessionId: "child-session",
  agentId: "worker",
  parentAgentId: "Main",
};

function transcript(...entries: unknown[]): string {
  return `{"type":"session","id":"child-session"}\n${entries.map(entry => JSON.stringify(entry)).join("\n")}\n`;
}

function markerEntry(data: unknown) {
  return { type: "custom", customType: markerType, data };
}

async function retirementDeps(
  fetchImpl: typeof fetch,
  now: () => number,
  id = "retirement-1",
): Promise<RetirementDeps> {
  const dir = await fs.mkdtemp(path.join(tmpdir(), "gproxy-lifecycle-"));
  return {
    fetch: fetchImpl,
    env: { OPENAI_API_KEY: "test-secret-key" },
    outboxPath: path.join(dir, "outbox.json"),
    endpoint: retirementEndpoint("https://gproxy.example/chatgpt/v1"),
    now,
    newId: () => id,
    retryBaseMs: 1_000,
    log: () => {},
  };
}

function receiptResponse(itemId: string, status = "scheduled") {
  return new Response(JSON.stringify({
    version: 1,
    accepted: true,
    retirementId: itemId,
    status,
    graceUntilMs: 1_000 + 24 * 60 * 60 * 1000,
    attempts: 0,
    deletedAtMs: null,
  }), { status: 200, headers: { "content-type": "application/json" } });
}

test("transcript identity is read only from our last valid subagent marker", () => {
  const valid = { ...nextMarker(identity, undefined, "completed", 100) };
  const content = transcript(
    { type: "message", role: "user", content: "secret prompt" },
    markerEntry({ ...nextMarker(identity, undefined, "registered", 10), parentAgentId: "" }),
    markerEntry(valid),
    { type: "custom", customType: "other", data: valid },
    markerEntry({ ...valid, kind: "main" }),
    "not json",
  );
  expect(extractTranscriptIdentity(content)).toEqual(identity);
  expect(extractTranscriptIdentity(transcript({ type: "message" }))).toBeUndefined();
});

test("retirement endpoint keeps the provider mount and drops /v1", () => {
  expect(retirementEndpoint("https://gproxy.example/chatgpt/v1")).toBe("https://gproxy.example/chatgpt/subagent-lifecycle");
  expect(retirementEndpoint("https://gproxy.example/chatgpt/v1/")).toBe("https://gproxy.example/chatgpt/subagent-lifecycle");
});

test("deleted transcript queues one durable retirement and clears it only on a valid receipt", async () => {
  let now = 5_000;
  const requests: Array<{ url: string; init: RequestInit }> = [];
  const fetchImpl = (async (url: any, init: any) => {
    requests.push({ url: String(url), init });
    return receiptResponse("retirement-1");
  }) as typeof fetch;
  const deps = await retirementDeps(fetchImpl, () => now);
  const content = transcript(markerEntry(nextMarker(identity, undefined, "completed", 100)));

  expect(await processDeletedTranscript("/tmp/child.jsonl", async () => content, deps)).toBe(true);
  expect(requests).toHaveLength(1);
  expect(requests[0].url).toBe("https://gproxy.example/chatgpt/subagent-lifecycle");
  const headers = new Headers(requests[0].init.headers);
  expect(headers.get("authorization")).toBe("Bearer test-secret-key");
  expect(headers.get("x-gproxy-harness")).toBe("omp");
  const body = JSON.parse(String(requests[0].init.body));
  expect(body).toEqual({
    version: 1,
    event: "retired",
    retirementId: "retirement-1",
    retiredAt: 5_000,
    identity,
  });
  expect(JSON.stringify(body)).not.toContain("secret prompt");
  expect(JSON.stringify(body)).not.toContain("/tmp/child.jsonl");
  expect(JSON.parse(await fs.readFile(deps.outboxPath, "utf8")).items).toEqual([]);
  expect(await flushOutbox(deps)).toEqual({ delivered: 0, pending: 0 });
});

test("failed receipt stays durable, keeps identity, and retries after backoff", async () => {
  let now = 5_000;
  let succeed = false;
  const requests: any[] = [];
  const fetchImpl = (async (_url: any, init: any) => {
    requests.push(JSON.parse(String(init.body)));
    if (!succeed) return new Response("unavailable", { status: 503 });
    return receiptResponse("retirement-1");
  }) as typeof fetch;
  const deps = await retirementDeps(fetchImpl, () => now);
  expect(await processDeletedTranscript("/tmp/child.jsonl", async () => transcript(markerEntry(nextMarker(identity, undefined, "completed", 100))), deps)).toBe(true);
  expect(requests).toHaveLength(1);
  // A duplicate event before retry reuses the same durable retirement id.
  expect(await processDeletedTranscript("/tmp/child.jsonl", async () => transcript(markerEntry(nextMarker(identity, undefined, "completed", 100))), deps)).toBe(true);
  expect(requests).toHaveLength(1);
  const saved = JSON.parse(await fs.readFile(deps.outboxPath, "utf8"));
  expect(saved.items).toHaveLength(1);
  expect(saved.items[0]).toMatchObject({
    retirementId: "retirement-1", retiredAt: 5_000, attempts: 1, nextAttemptAt: 6_000,
  });
  expect(saved.items[0].lastError).toContain("HTTP 503");
  now = 5_999;
  expect(await flushOutbox(deps)).toEqual({ delivered: 0, pending: 1 });
  succeed = true;
  now = 6_000;
  expect(await flushOutbox(deps)).toEqual({ delivered: 1, pending: 0 });
  expect(requests.at(-1)).toEqual(requests[0]);
  expect(JSON.parse(await fs.readFile(deps.outboxPath, "utf8")).items).toEqual([]);
});

test("malformed receipts are rejected and never clear the outbox", async () => {
  let now = 5_000;
  const fetchImpl = (async () => new Response(JSON.stringify({ accepted: true }), { status: 200 })) as typeof fetch;
  const deps = await retirementDeps(fetchImpl, () => now, "retirement-2");
  await enqueueRetirement(identity, deps);
  const saved = JSON.parse(await fs.readFile(deps.outboxPath, "utf8"));
  expect(saved.items).toHaveLength(1);
  expect(saved.items[0].lastError).toBe("receipt response was invalid");
});

test("only an identity-bearing transcript is enrolled for retirement", async () => {
  const calls: any[] = [];
  const deps = await retirementDeps((async (...args: any[]) => { calls.push(args); throw new Error("no"); }) as typeof fetch, () => 5_000);
  expect(await processDeletedTranscript("/tmp/main.jsonl", async () => transcript({ type: "message" }), deps)).toBe(false);
  expect(calls).toHaveLength(0);
  expect(await processDeletedTranscript("/tmp/missing.jsonl", async () => { throw new Error("ENOENT"); }, deps)).toBe(false);
});

test("only successful deletion of a marked transcript enrolls retirement", async () => {
  let now = 5_000;
  const requests: any[] = [];
  const fetchImpl = (async (_url: any, init: any) => {
    requests.push(JSON.parse(String(init.body)));
    return receiptResponse("retirement-3");
  }) as typeof fetch;
  const deps = await retirementDeps(fetchImpl, () => now, "retirement-3");
  const content = transcript(markerEntry(nextMarker(identity, undefined, "completed", 100)));
  class FakeStorage {
    async readText(): Promise<string> { return content; }
    async deleteSessionWithArtifacts(_path: string, options?: { fail?: boolean }): Promise<void> {
      if (options?.fail) throw new Error("delete failed");
    }
  }
  expect(wrapDeleteSessionWithArtifacts(FakeStorage.prototype, deps)).toBe(true);
  // A second wrap must not double-deliver the same deletion.
  expect(wrapDeleteSessionWithArtifacts(FakeStorage.prototype, deps)).toBe(false);
  const storage = new FakeStorage();
  await expect(storage.deleteSessionWithArtifacts("/tmp/child.jsonl", { fail: true })).rejects.toThrow("delete failed");
  expect(requests).toHaveLength(0);
  const plain = new (class {
    async readText(): Promise<string> { return transcript({ type: "message" }); }
    async deleteSessionWithArtifacts(): Promise<void> {}
  })();
  wrapDeleteSessionWithArtifacts(Object.getPrototypeOf(plain), deps);
  await plain.deleteSessionWithArtifacts();
  expect(requests).toHaveLength(0);
  await storage.deleteSessionWithArtifacts("/tmp/child.jsonl");
  expect(requests).toHaveLength(1);
  expect(requests[0].identity).toEqual(identity);
});
