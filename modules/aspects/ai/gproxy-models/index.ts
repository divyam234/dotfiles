import { Model, Plugin, Provider } from "@opencode/plugin";

function parseModelIDs(value: unknown): string[] {
  if (!value || typeof value !== "object" || !("data" in value) || !Array.isArray(value.data)) {
    throw new Error("Invalid GProxy model inventory");
  }
  const ids = value.data.map((entry: unknown) => {
    if (!entry || typeof entry !== "object" || !("id" in entry)
      || typeof entry.id !== "string" || !entry.id.trim()) {
      throw new Error("Invalid GProxy model ID");
    }
    return entry.id;
  });
  return [...new Set(ids)];
}

export default Plugin.define({
  id: "gproxy.models",
  async setup(ctx) {
    const baseURL = ctx.options.baseURL;
    if (typeof baseURL !== "string" || !baseURL.startsWith("https://")) {
      throw new Error("GProxy model discovery requires an HTTPS baseURL");
    }
    const providerID = Provider.ID.make("openai");
    const apiKey = process.env.OPENAI_API_KEY;
    if (!apiKey) throw new Error("GProxy model discovery requires OPENAI_API_KEY");
    let inventory: string[];
    try {
      const response = await fetch(`${baseURL.replace(/\/+$/, "")}/models`, {
        headers: { Authorization: `Bearer ${apiKey}` },
        signal: AbortSignal.timeout(10_000),
        redirect: "error",
      });
      if (!response.ok) throw new Error(`GProxy model discovery returned HTTP ${response.status}`);
      inventory = parseModelIDs(await response.json());
    } catch {
      console.warn("GProxy model discovery failed; retaining the default model inventory");
      return;
    }

    await ctx.provider.transform(editor => {
      const provider = editor.get(providerID);
      if (!provider) return;
      editor.models.set(providerID, inventory.map(id =>
        provider.models.get(id) ?? Model.Info.default(providerID, Model.ID.make(id)),
      ));
    });
  },
});
