import { promises as fs } from "node:fs";
import path from "node:path";
import type { ExtensionAPI, ExtensionContext } from "@oh-my-pi/pi-coding-agent";

export const markerType = "gproxy-subagent-lifecycle-v1";
export const lifecycleChannel = "gproxy:subagent-lifecycle";
export const chatgptBaseUrl = "@GPROXY_CHATGPT_BASE_URL@";
export const outboxVersion = 1;

type Phase = "registered" | "running" | "waiting" | "completed" | "failed" | "closed";

export interface SubagentIdentity {
  version: 1;
  kind: "sub";
  sessionId: string;
  agentId: string;
  parentAgentId: string;
}

export interface LifecycleMarker extends SubagentIdentity {
  revision: number;
  phase: Phase;
  updatedAt: number;
  completedAt: number | null;
  closedAt: number | null;
  // OMP completion and shutdown are NOT permanent-retirement events.
  retired: false;
  cleanupEligible: false;
}

export interface RetirementItem {
  version: 1;
  retirementId: string;
  retiredAt: number;
  identity: SubagentIdentity;
  attempts: number;
  nextAttemptAt: number;
  lastError: string | null;
}

export interface RetirementReceipt {
  version: 1;
  accepted: true;
  retirementId: string;
  status: string;
  graceUntilMs: number;
  attempts: number;
  deletedAtMs: number | null;
}

export interface RetirementDeps {
  fetch: typeof fetch;
  env: Record<string, string | undefined>;
  outboxPath: string;
  endpoint?: string;
  apiKey?: string;
  now: () => number;
  newId: () => string;
  retryBaseMs?: number;
  log?: (message: string) => void;
}

export interface LifecycleOptions {
  installHooks?: boolean;
  deps?: Partial<RetirementDeps>;
}

function object(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function validIdentifier(value: unknown): value is string {
  return typeof value === "string"
    && value.length > 0
    && value.length <= 128
    && /^[\x21-\x7e]+$/.test(value);
}

export function isSubagentIdentity(value: unknown): value is SubagentIdentity {
  return object(value)
    && value.version === 1
    && value.kind === "sub"
    && validIdentifier(value.sessionId)
    && validIdentifier(value.agentId)
    && validIdentifier(value.parentAgentId);
}

export function identityOf(marker: Pick<LifecycleMarker, "version" | "kind" | "sessionId" | "agentId" | "parentAgentId">): SubagentIdentity {
  return {
    version: 1,
    kind: "sub",
    sessionId: marker.sessionId,
    agentId: marker.agentId,
    parentAgentId: marker.parentAgentId,
  };
}

export function sameIdentity(a: SubagentIdentity, b: SubagentIdentity): boolean {
  return a.sessionId === b.sessionId && a.agentId === b.agentId && a.parentAgentId === b.parentAgentId;
}

export function nextMarker(
  identity: Pick<LifecycleMarker, "sessionId" | "agentId" | "parentAgentId">,
  previous: LifecycleMarker | undefined,
  phase: Phase,
  now: number,
): LifecycleMarker {
  const sameSession = previous?.sessionId === identity.sessionId;
  return {
    version: 1,
    kind: "sub",
    ...identity,
    revision: sameSession ? previous.revision + 1 : 1,
    phase,
    updatedAt: now,
    completedAt: phase === "completed" ? now
      : phase === "closed" && sameSession ? previous.completedAt : null,
    closedAt: phase === "closed" ? now : null,
    retired: false,
    cleanupEligible: false,
  };
}

function restoredMarker(ctx: ExtensionContext): LifecycleMarker | undefined {
  // Only recover ordering. session_start invalidates old completion evidence.
  for (const entry of [...ctx.sessionManager.getEntries()].reverse()) {
    if (entry.type !== "custom" || entry.customType !== markerType || !object(entry.data)) continue;
    const data = entry.data;
    if (data.version === 1 && data.sessionId === ctx.sessionManager.getSessionId()
      && typeof data.revision === "number" && Number.isSafeInteger(data.revision)
      && data.revision > 0) {
      return {
        version: 1,
        kind: "sub",
        sessionId: data.sessionId,
        agentId: ctx.agent.id,
        parentAgentId: ctx.agent.parentId ?? "",
        revision: data.revision,
        phase: "registered",
        updatedAt: Date.now(),
        completedAt: null,
        closedAt: null,
        retired: false,
        cleanupEligible: false,
      };
    }
  }
}

/** Read the last durable subagent marker out of a transcript. Never returns prompts or outputs. */
export function extractTranscriptIdentity(content: string): SubagentIdentity | undefined {
  let found: SubagentIdentity | undefined;
  for (const line of content.split("\n")) {
    if (!line.trim()) continue;
    let entry: unknown;
    try {
      entry = JSON.parse(line);
    } catch {
      continue;
    }
    if (!object(entry) || entry.type !== "custom" || entry.customType !== markerType || !object(entry.data)) {
      continue;
    }
    const data = entry.data;
    const candidate = {
      version: data.version,
      kind: data.kind,
      sessionId: data.sessionId,
      agentId: data.agentId,
      parentAgentId: data.parentAgentId,
    };
    if (isSubagentIdentity(candidate)) found = candidate;
  }
  return found;
}

export function retirementEndpoint(baseUrl: string): string {
  const trimmed = baseUrl.trim().replace(/\/+$/, "");
  const root = trimmed.endsWith("/v1") ? trimmed.slice(0, -3) : trimmed;
  return `${root}/subagent-lifecycle`;
}

export function retryDelayMs(attempts: number, baseMs = 5_000): number {
  const exponent = Math.max(0, Math.min(attempts - 1, 8));
  return Math.min(5 * 60_000, baseMs * 2 ** exponent);
}

interface Outbox {
  version: 1;
  items: RetirementItem[];
}

function defaultOutboxPath(env: Record<string, string | undefined>): string {
  const home = env.HOME?.trim() || ".";
  return path.join(home, ".omp", "agent", "gproxy-lifecycle-outbox.json");
}

function defaultDeps(overrides: Partial<RetirementDeps> = {}): RetirementDeps {
  const env = overrides.env ?? process.env;
  return {
    fetch: globalThis.fetch.bind(globalThis),
    env,
    outboxPath: defaultOutboxPath(env),
    now: () => Date.now(),
    newId: () => crypto.randomUUID(),
    ...overrides,
  };
}

function emptyOutbox(): Outbox {
  return { version: outboxVersion, items: [] };
}

function validItem(value: unknown): value is RetirementItem {
  return object(value)
    && value.version === 1
    && typeof value.retirementId === "string"
    && value.retirementId.length > 0
    && typeof value.retiredAt === "number"
    && Number.isFinite(value.retiredAt)
    && isSubagentIdentity(value.identity)
    && typeof value.attempts === "number"
    && Number.isSafeInteger(value.attempts)
    && value.attempts >= 0
    && typeof value.nextAttemptAt === "number"
    && Number.isFinite(value.nextAttemptAt)
    && (value.lastError === null || typeof value.lastError === "string");
}

async function readOutbox(outboxPath: string): Promise<Outbox> {
  let raw: string;
  try {
    raw = await fs.readFile(outboxPath, "utf8");
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === "ENOENT") return emptyOutbox();
    throw error;
  }
  const parsed: unknown = JSON.parse(raw);
  if (!object(parsed) || parsed.version !== outboxVersion || !Array.isArray(parsed.items)
    || !parsed.items.every(validItem)) {
    throw new Error("invalid retirement outbox");
  }
  return { version: outboxVersion, items: parsed.items };
}

async function writeOutbox(outboxPath: string, outbox: Outbox): Promise<void> {
  await fs.mkdir(path.dirname(outboxPath), { recursive: true, mode: 0o700 });
  const temp = `${outboxPath}.${process.pid}.tmp`;
  await fs.writeFile(temp, `${JSON.stringify(outbox)}\n`, { encoding: "utf8", mode: 0o600 });
  await fs.rename(temp, outboxPath);
}

const locks = new Map<string, Promise<unknown>>();
async function serialize<T>(key: string, fn: () => Promise<T>): Promise<T> {
  const previous = locks.get(key) ?? Promise.resolve();
  const next = previous.then(fn, fn);
  locks.set(key, next.catch(() => undefined));
  try {
    return await next;
  } finally {
    if (locks.get(key) === next) locks.delete(key);
  }
}

function safeError(error: unknown, apiKey: string | undefined): string {
  const raw = error instanceof Error ? error.message : String(error);
  const redacted = apiKey && apiKey.length > 0 ? raw.split(apiKey).join("[redacted]") : raw;
  return redacted.slice(0, 160);
}

function deliveryRequest(item: RetirementItem) {
  return {
    version: 1,
    event: "retired",
    retirementId: item.retirementId,
    retiredAt: item.retiredAt,
    identity: item.identity,
  };
}

export async function deliverRetirement(item: RetirementItem, deps: RetirementDeps): Promise<RetirementReceipt> {
  const apiKey = deps.apiKey?.trim() || deps.env.OPENAI_API_KEY?.trim();
  if (!apiKey) throw new Error("GProxy API key is unavailable");
  const endpoint = deps.endpoint ?? retirementEndpoint(chatgptBaseUrl);
  const response = await deps.fetch(endpoint, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "authorization": `Bearer ${apiKey}`,
      "x-gproxy-harness": "omp",
    },
    body: JSON.stringify(deliveryRequest(item)),
  });
  if (!response.ok) throw new Error(`receipt request failed (HTTP ${response.status})`);
  let body: unknown;
  try {
    body = await response.json();
  } catch {
    throw new Error("receipt response was not JSON");
  }
  if (!object(body)
    || body.version !== 1
    || body.accepted !== true
    || body.retirementId !== item.retirementId
    || typeof body.status !== "string"
    || typeof body.graceUntilMs !== "number"
    || !Number.isFinite(body.graceUntilMs)
    || typeof body.attempts !== "number") {
    throw new Error("receipt response was invalid");
  }
  return {
    version: 1,
    accepted: true,
    retirementId: body.retirementId,
    status: body.status,
    graceUntilMs: body.graceUntilMs,
    attempts: body.attempts,
    deletedAtMs: typeof body.deletedAtMs === "number" ? body.deletedAtMs : null,
  };
}

async function flushOutboxUnlocked(deps: RetirementDeps): Promise<{ delivered: number; pending: number }> {
  const outbox = await readOutbox(deps.outboxPath);
  if (outbox.items.length === 0) return { delivered: 0, pending: 0 };
  const now = deps.now();
  let delivered = 0;
  let changed = false;
  const remaining: RetirementItem[] = [];
  for (const item of outbox.items) {
    if (item.nextAttemptAt > now) {
      remaining.push(item);
      continue;
    }
    try {
      await deliverRetirement(item, deps);
      delivered += 1;
      changed = true;
    } catch (error) {
      changed = true;
      const attempts = item.attempts + 1;
      const updated: RetirementItem = {
        ...item,
        attempts,
        nextAttemptAt: now + retryDelayMs(attempts, deps.retryBaseMs),
        lastError: safeError(error, deps.apiKey?.trim() || deps.env.OPENAI_API_KEY?.trim()),
      };
      remaining.push(updated);
      deps.log?.(`GProxy retirement receipt pending: ${updated.lastError}`);
    }
  }
  if (changed) await writeOutbox(deps.outboxPath, { version: outboxVersion, items: remaining });
  return { delivered, pending: remaining.length };
}

export async function flushOutbox(deps: RetirementDeps): Promise<{ delivered: number; pending: number }> {
  return serialize(deps.outboxPath, () => flushOutboxUnlocked(deps));
}

export async function enqueueRetirement(
  identity: SubagentIdentity,
  deps: RetirementDeps,
): Promise<{ delivered: number; pending: number }> {
  if (!isSubagentIdentity(identity)) throw new Error("invalid subagent identity");
  return serialize(deps.outboxPath, async () => {
    const outbox = await readOutbox(deps.outboxPath);
    if (!outbox.items.some(item => sameIdentity(item.identity, identity))) {
      const now = deps.now();
      outbox.items.push({
        version: 1,
        retirementId: deps.newId(),
        retiredAt: now,
        identity: identityOf(identity),
        attempts: 0,
        nextAttemptAt: now,
        lastError: null,
      });
      await writeOutbox(deps.outboxPath, outbox);
    }
    return flushOutboxUnlocked(deps);
  });
}

export async function processDeletedTranscript(
  sessionPath: string,
  readText: (path: string) => Promise<string>,
  deps: RetirementDeps,
): Promise<boolean> {
  let content: string;
  try {
    content = await readText(sessionPath);
  } catch {
    return false;
  }
  const identity = extractTranscriptIdentity(content);
  if (!identity) return false;
  await enqueueRetirement(identity, deps);
  return true;
}

const wrappedMarker = Symbol.for("gproxy.subagent-lifecycle.wrappedDelete");

/** Wrap one storage prototype so only successful deletion of a marked transcript enrolls retirement. */
export function wrapDeleteSessionWithArtifacts(proto: any, deps: RetirementDeps): boolean {
  const original = proto?.deleteSessionWithArtifacts;
  if (typeof original !== "function" || original[wrappedMarker]) return false;
  const wrapped = async function (this: any, sessionPath: string, options?: unknown) {
    let content: string | undefined;
    try {
      content = typeof this?.readText === "function"
        ? await this.readText(sessionPath)
        : await fs.readFile(sessionPath, "utf8");
    } catch {
      content = undefined;
    }
    const identity = content ? extractTranscriptIdentity(content) : undefined;
    const result = await original.call(this, sessionPath, options);
    if (identity) {
      try {
        await enqueueRetirement(identity, deps);
      } catch (error) {
        deps.log?.(`GProxy retirement enqueue pending: ${safeError(error, deps.apiKey?.trim() || deps.env.OPENAI_API_KEY?.trim())}`);
      }
    }
    return result;
  };
  Object.defineProperty(wrapped, wrappedMarker, { value: true });
  proto.deleteSessionWithArtifacts = wrapped;
  return true;
}

/**
 * OMP exposes no permanent-retirement event. A session transcript deletion is
 * irreversible, so wrap the two storage deletion methods and emit only when
 * the deleted transcript carries our subagent marker. Completion, shutdown,
 * parking and explicit kill tombstones never trigger this path.
 */
export async function installTranscriptDeletionHook(deps: RetirementDeps): Promise<void> {
  const key = Symbol.for("gproxy.subagent-lifecycle.deletionHook");
  const holder = globalThis as unknown as Record<symbol, boolean | undefined>;
  if (holder[key]) return;
  holder[key] = true;
  try {
    const root = await import("@oh-my-pi/pi-coding-agent");
    for (const cls of [root.FileSessionStorage, root.IndexedSessionStorage]) {
      wrapDeleteSessionWithArtifacts(cls?.prototype, deps);
    }
  } catch (error) {
    holder[key] = false;
    deps.log?.(`GProxy deletion hook unavailable: ${safeError(error, deps.apiKey?.trim() || deps.env.OPENAI_API_KEY?.trim())}`);
  }
}

export default function (pi: ExtensionAPI, options: LifecycleOptions = {}) {
  const deps = defaultDeps(options.deps);
  let marker: LifecycleMarker | undefined;
  let hookStarted = false;

  function record(ctx: ExtensionContext, phase: Phase) {
    if (ctx.agent.kind !== "sub" || !ctx.agent.parentId) return;
    marker = nextMarker({
      sessionId: ctx.sessionManager.getSessionId(),
      agentId: ctx.agent.id,
      parentAgentId: ctx.agent.parentId,
    }, marker, phase, Date.now());
    // Operational metadata only: no prompts, outputs, paths, cookies or keys.
    // appendEntry persists it without adding it to the model's context.
    pi.appendEntry(markerType, marker);
    pi.events.emit(lifecycleChannel, { ...marker });
  }

  function startRetirementRuntime(main: boolean) {
    if (options.installHooks !== false && !hookStarted) {
      hookStarted = true;
      void installTranscriptDeletionHook(deps).catch(() => {});
    }
    if (main) {
      void flushOutbox(deps).catch(() => {});
      if (typeof pi.setInterval === "function") {
        pi.setInterval(() => {
          void flushOutbox(deps).catch(() => {});
        }, 30_000);
      }
    }
  }

  pi.on("session_start", (_event, ctx) => {
    if (ctx.agent.kind !== "sub") {
      startRetirementRuntime(true);
      return;
    }
    startRetirementRuntime(false);
    marker = restoredMarker(ctx);
    record(ctx, "registered");
  });

  pi.on("agent_start", (_event, ctx) => record(ctx, "running"));

  pi.on("agent_end", (event, ctx) => {
    if (ctx.agent.kind !== "sub") return;
    if (event.willContinue || event.awaitingAsyncWork || ctx.hasPendingMessages()) {
      record(ctx, "waiting");
      return;
    }
    // Only an actual successful final assistant message is completion evidence.
    // Missing messages, length limits, tool handoffs, errors and aborts retain it.
    const last = event.messages.at(-1);
    record(ctx, last?.role === "assistant" && last.stopReason === "stop" ? "completed" : "failed");
  });

  pi.on("session_shutdown", (_event, ctx) => record(ctx, "closed"));

  pi.on("before_provider_request", (event, ctx) => {
    if (ctx.agent.kind !== "sub" || !ctx.agent.parentId
      || ctx.model?.baseUrl?.replace(/\/+$/, "") !== chatgptBaseUrl.replace(/\/+$/, "")
      || !object(event.payload)) return;
    if (event.payload.metadata !== undefined && !object(event.payload.metadata)) return;
    if (!marker || marker.sessionId !== ctx.sessionManager.getSessionId() || marker.phase !== "running") {
      record(ctx, "running");
    }
    if (!marker) return;
    const identity = JSON.stringify(identityOf(marker));
    // Keep metadata small; never truncate identifiers to fit our budget.
    if (identity.length > 512) return;
    return {
      ...event.payload,
      metadata: { ...event.payload.metadata, gproxy_subagent: identity },
    };
  });
}
