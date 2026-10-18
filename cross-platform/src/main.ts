import { invoke } from "@tauri-apps/api/core";
import { listen } from "@tauri-apps/api/event";

type TransformChoice = { id: string; title: string };

type ClipView = {
  id: string;
  preview: string;
  primary: string;
  primaryLabel: string;
  language: string | null;
  colorHex: string | null;
  sensitive: boolean;
  pinned: boolean;
  source: string | null;
  createdAt: string;
  transforms: TransformChoice[];
  imageDataUrl: string | null;
};

type SnippetView = {
  id: string;
  title: string;
  body: string;
  tags: string[];
  notes: string;
  variables: string[];
};

type PackView = {
  id: string;
  title: string;
  template: string;
  templateTitle: string;
  updatedAt: string;
};

type PlatformInfo = {
  os: string;
  session: string;
  hotkeyNote: string;
  clipboardNote: string;
  pasteNote: string;
};

type SettingsView = {
  hotkey: string;
  hotkeyWarning: string;
  retentionCount: number;
  retentionDays: number;
  sensitiveTtlSeconds: number;
  launchAtLogin: boolean;
  restoreClipboardAfterPaste: boolean;
  deniedAppNames: string[];
  deniedBundleIds: string[];
  aiEnabled: boolean;
  aiProvider: string;
  aiEndpoint: string;
  aiNote: string;
};

type Snapshot = {
  clips: ClipView[];
  snippets: SnippetView[];
  packs: PackView[];
  settings: SettingsView;
  nudge: boolean;
  nudgeMessage: string;
  nudgeBuy: string;
  nudgeDismiss: string;
  coffeeTitle: string;
  alsoTitle: string;
  platform: PlatformInfo;
  status: string;
};

const KINDS: Array<[string, string]> = [
  ["", "All kinds"],
  ["plainText", "Text"],
  ["code", "Code"],
  ["json", "JSON"],
  ["markdown", "Markdown"],
  ["url", "URL"],
  ["email", "Email"],
  ["phone", "Phone"],
  ["color", "Color"],
  ["filePath", "Path"],
  ["file", "File"],
  ["image", "Image"],
  ["date", "Date"],
  ["number", "Number"],
  ["sensitive", "Sensitive"],
];

const SECTIONS: Array<[string, string]> = [
  ["requester", "Requester"],
  ["outcome", "Desired outcome"],
  ["sources", "Sources"],
  ["acceptanceCriteria", "Acceptance criteria"],
  ["boundaries", "Boundaries"],
  ["blockerRule", "Blocker rule"],
  ["receipts", "Receipts"],
];

const appElement = document.querySelector<HTMLDivElement>("#app");
if (!appElement) {
  throw new Error("missing app root");
}
const app: HTMLDivElement = appElement;

let searchTimer = 0;
let tab = "history";
let search = "";
let kind = "";
let snapshot: Snapshot | null = null;
let selected = 0;
let toast = "";
let capturingHotkey = false;
let snippetDraft: { id: string | null; title: string; body: string; tags: string; notes: string } = {
  id: null,
  title: "",
  body: "",
  tags: "",
  notes: "",
};
let packTitle = "";
let packTemplate = "plainBundle";
let packNotes = "";
let packIds: string[] = [];
let packSections: Record<string, string> = {};
let packPreview = "";

function el<K extends keyof HTMLElementTagNameMap>(tag: K, className?: string, text?: string): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

async function refresh(): Promise<void> {
  snapshot = await invoke<Snapshot>("snapshot", { query: { search, kind: kind || null } });
  if (snapshot.status) toast = snapshot.status;
  if (selected >= snapshot.clips.length) selected = 0;
  render();
}

function render(): void {
  if (!snapshot) return;
  const restoreSearch = document.activeElement?.id === "history-search";
  app.replaceChildren();
  const header = el("header");
  const titles = el("div");
  titles.append(el("h1", undefined, "Active Clipboard"));
  titles.append(el("p", undefined, "Free, from Skeptacular Apps"));
  const actions = el("div", "brand-actions");
  actions.append(button(snapshot.coffeeTitle, "coffee", () => void run(() => invoke("open_coffee"))));
  actions.append(button(snapshot.alsoTitle, "quiet", () => void run(() => invoke("open_also"))));
  header.append(titles, actions);
  app.append(header);

  if (snapshot.nudge) {
    const nudge = el("section", "nudge");
    nudge.append(el("p", undefined, snapshot.nudgeMessage));
    const row = el("div", "row");
    row.append(button(snapshot.nudgeBuy, "coffee", () => void run(() => invoke("open_coffee"))));
    row.append(button(snapshot.nudgeDismiss, "quiet", () => void run(() => invoke("dismiss_nudge"))));
    nudge.append(row);
    app.append(nudge);
  }

  const nav = el("nav");
  for (const [id, label] of [
    ["history", "History"],
    ["snippets", "Snippets"],
    ["packs", "Packs"],
    ["settings", "Settings"],
  ] as const) {
    const item = button(label, undefined, () => {
      tab = id;
      render();
    });
    item.setAttribute("aria-selected", tab === id ? "true" : "false");
    nav.append(item);
  }
  app.append(nav);

  const main = el("main");
  if (tab === "history") main.append(historyView(snapshot));
  if (tab === "snippets") main.append(snippetsView(snapshot));
  if (tab === "packs") main.append(packsView(snapshot));
  if (tab === "settings") main.append(settingsView(snapshot));
  app.append(main);

  if (restoreSearch) {
    const box = document.querySelector<HTMLInputElement>("#history-search");
    if (box) {
      box.focus();
      const end = box.value.length;
      box.setSelectionRange(end, end);
    }
  }

  if (toast) {
    const node = el("div", "toast", toast);
    app.append(node);
    window.setTimeout(() => {
      if (toast === node.textContent) {
        toast = "";
        node.remove();
      }
    }, 2400);
  }
}

function historyView(data: Snapshot): HTMLElement {
  const wrap = el("div");
  const filters = el("div", "filters");
  const searchBox = document.createElement("input");
  searchBox.type = "search";
  searchBox.id = "history-search";
  searchBox.placeholder = "Search history";
  searchBox.value = search;
  searchBox.addEventListener("input", () => {
    search = searchBox.value;
    window.clearTimeout(searchTimer);
    searchTimer = window.setTimeout(() => void refresh(), 160);
  });
  const kindBox = document.createElement("select");
  for (const [value, label] of KINDS) {
    const option = document.createElement("option");
    option.value = value;
    option.textContent = label;
    option.selected = value === kind;
    kindBox.append(option);
  }
  kindBox.addEventListener("change", () => {
    kind = kindBox.value;
    void refresh();
  });
  filters.append(searchBox, kindBox);
  wrap.append(filters);

  if (data.clips.length === 0) {
    wrap.append(el("p", "empty", "Nothing in history yet. Copy something in another app."));
    return wrap;
  }
  data.clips.forEach((clip, index) => {
    const card = el("article", "clip");
    if (index === selected) card.style.outline = "2px solid #1c1915";
    const top = document.createElement("header");
    const meta = el("div", "meta");
    if (clip.colorHex) {
      const swatch = el("span", "swatch");
      swatch.style.background = clip.colorHex;
      meta.append(swatch);
    }
    meta.append(document.createTextNode(`${clip.primaryLabel}${clip.language ? ` · ${clip.language}` : ""}${clip.source ? ` · ${clip.source}` : ""}`));
    top.append(meta);
    const actions = el("div", "row");
    actions.append(button(clip.pinned ? "Unpin" : "Pin", "quiet", () => void run(() => invoke("pin_clip", { request: { id: clip.id, pinned: !clip.pinned } }))));
    if (!clip.sensitive) {
      actions.append(button("Snippet", "quiet", () => void run(() => invoke("promote_clip", { request: { id: clip.id } }))));
    }
    actions.append(button("Delete", "quiet", () => void run(() => invoke("delete_clip", { request: { id: clip.id } }))));
    actions.append(button("Paste", "primary", () => void pasteClip(clip.id, null)));
    top.append(actions);
    card.append(top);
    const preview = el("div", clip.sensitive ? "preview sensitive" : "preview", clip.preview);
    card.append(preview);
    if (clip.imageDataUrl) {
      const image = document.createElement("img");
      image.className = "thumb";
      image.alt = "Copied image";
      image.src = clip.imageDataUrl;
      card.append(image);
    }
    if (clip.transforms.length > 0) {
      const row = el("div", "row");
      for (const transform of clip.transforms) {
        row.append(button(transform.title, "quiet", () => void pasteClip(clip.id, transform.id)));
      }
      card.append(row);
    }
    card.addEventListener("click", () => {
      selected = index;
      render();
    });
    wrap.append(card);
  });
  return wrap;
}

function snippetsView(data: Snapshot): HTMLElement {
  const wrap = el("div");
  const form = el("article", "card");
  form.append(field("Title", "text", snippetDraft.title, (value) => (snippetDraft.title = value)));
  form.append(area("Body", snippetDraft.body, (value) => (snippetDraft.body = value)));
  form.append(field("Tags, comma separated", "text", snippetDraft.tags, (value) => (snippetDraft.tags = value)));
  form.append(field("Notes", "text", snippetDraft.notes, (value) => (snippetDraft.notes = value)));
  const row = el("div", "row");
  row.append(button("Save snippet", "primary", () => void run(async () => {
    await invoke("save_snippet", {
      request: {
        id: snippetDraft.id,
        title: snippetDraft.title,
        body: snippetDraft.body,
        tags: snippetDraft.tags.split(",").map((tag) => tag.trim()).filter(Boolean),
        notes: snippetDraft.notes,
      },
    });
    snippetDraft = { id: null, title: "", body: "", tags: "", notes: "" };
  })));
  row.append(button("Clear", "quiet", () => {
    snippetDraft = { id: null, title: "", body: "", tags: "", notes: "" };
    render();
  }));
  form.append(row);
  wrap.append(form);

  if (data.snippets.length === 0) {
    wrap.append(el("p", "empty", "No snippets yet. The first launch seeds one handoff prompt if the folder is empty."));
  }
  for (const snippet of data.snippets) {
    const card = el("article", "card");
    card.append(el("strong", undefined, snippet.title));
    card.append(el("p", "preview", snippet.body));
    if (snippet.variables.length > 0) {
      card.append(el("p", "meta", `Asks for ${snippet.variables.join(", ")}`));
    }
    const actions = el("div", "row");
    actions.append(button("Edit", "quiet", () => {
      snippetDraft = { id: snippet.id, title: snippet.title, body: snippet.body, tags: snippet.tags.join(", "), notes: snippet.notes };
      render();
    }));
    actions.append(button("Delete", "quiet", () => void run(() => invoke("delete_snippet", { request: { id: snippet.id } }))));
    actions.append(button("Paste", "primary", () => void pasteSnippet(snippet)));
    card.append(actions);
    wrap.append(card);
  }
  return wrap;
}

function packsView(data: Snapshot): HTMLElement {
  const wrap = el("div");
  const form = el("article", "card");
  form.append(el("p", "note", "Pick at least two clips. Sensitive clips are left out of the rendered pack."));
  form.append(field("Title", "text", packTitle, (value) => (packTitle = value)));
  const template = document.createElement("select");
  for (const [value, label] of [
    ["plainBundle", "Plain bundle"],
    ["handoffTaskRecord", "Handoff / Task Record"],
  ] as const) {
    const option = document.createElement("option");
    option.value = value;
    option.textContent = label;
    option.selected = packTemplate === value;
    template.append(option);
  }
  template.addEventListener("change", () => {
    packTemplate = template.value;
    render();
  });
  const templateLabel = el("label");
  templateLabel.append(el("span", undefined, "Template"), template);
  form.append(templateLabel);
  form.append(area("Notes", packNotes, (value) => (packNotes = value)));
  const checks = el("div", "checks");
  for (const clip of data.clips.filter((item) => !item.sensitive)) {
    const label = el("label");
    const box = document.createElement("input");
    box.type = "checkbox";
    box.checked = packIds.includes(clip.id);
    box.addEventListener("change", () => {
      packIds = box.checked ? [...packIds, clip.id] : packIds.filter((id) => id !== clip.id);
      render();
    });
    label.append(box, document.createTextNode(` ${clip.preview.slice(0, 80) || clip.primaryLabel}`));
    checks.append(label);
    if (packTemplate === "handoffTaskRecord" && packIds.includes(clip.id)) {
      const section = document.createElement("select");
      for (const [value, name] of SECTIONS) {
        const option = document.createElement("option");
        option.value = value;
        option.textContent = name;
        option.selected = (packSections[clip.id] ?? "sources") === value;
        section.append(option);
      }
      section.addEventListener("change", () => {
        packSections[clip.id] = section.value;
      });
      checks.append(section);
    }
  }
  form.append(checks);
  const row = el("div", "row");
  row.append(button("Preview", "quiet", () => void run(async () => {
    packPreview = await invoke<string>("preview_pack", { request: packRequest() });
    render();
  })));
  row.append(button("Save pack", "primary", () => void run(() => invoke("save_pack", { request: packRequest() }))));
  form.append(row);
  if (packPreview) form.append(el("pre", "preview", packPreview));
  wrap.append(form);

  for (const pack of data.packs) {
    const card = el("article", "card");
    card.append(el("strong", undefined, pack.title));
    card.append(el("p", "meta", pack.templateTitle));
    const actions = el("div", "row");
    actions.append(button("Paste", "primary", () => void run(() => invoke<string>("paste_pack", { request: { id: pack.id } }).then(showStatus))));
    actions.append(button("Delete", "quiet", () => void run(() => invoke("delete_pack", { request: { id: pack.id } }))));
    card.append(actions);
    wrap.append(card);
  }
  return wrap;
}

function settingsView(data: Snapshot): HTMLElement {
  const wrap = el("div");
  const card = el("article", "card");
  const settings = data.settings;
  card.append(el("p", undefined, `Global hotkey: ${settings.hotkey}`));
  card.append(button(capturingHotkey ? "Press the new shortcut…" : "Change hotkey", "primary", () => {
    capturingHotkey = true;
    render();
  }));
  if (settings.hotkeyWarning) card.append(el("p", "warn", settings.hotkeyWarning));
  card.append(el("p", "note", data.platform.hotkeyNote));
  card.append(numberField("History size", settings.retentionCount, (value) => void patch({ retentionCount: value })));
  card.append(numberField("Keep unpinned clips this many days (0 keeps them until the size limit)", settings.retentionDays, (value) => void patch({ retentionDays: value })));
  card.append(numberField("Sensitive clip lifetime, seconds", settings.sensitiveTtlSeconds, (value) => void patch({ sensitiveTtlSeconds: value })));
  card.append(check("Launch at login", settings.launchAtLogin, (value) => void patch({ launchAtLogin: value })));
  card.append(check("Restore the previous clipboard after paste", settings.restoreClipboardAfterPaste, (value) => void patch({ restoreClipboardAfterPaste: value })));
  card.append(area("App names that must not be captured, one per line", settings.deniedAppNames.join("\n"), (value) => {
    void patch({ deniedAppNames: value.split("\n") });
  }));
  card.append(area("Bundle or app ids that must not be captured, one per line", settings.deniedBundleIds.join("\n"), (value) => {
    void patch({ deniedBundleIds: value.split("\n") });
  }));
  card.append(el("p", "note", data.platform.clipboardNote));
  card.append(el("p", "note", data.platform.pasteNote));
  card.append(el("h2", undefined, "AI"));
  card.append(el("p", "note", "This build has no network client. Saving an endpoint does not send clipboard text anywhere."));
  card.append(check("AI marked on", settings.aiEnabled, (value) => void patch({ aiEnabled: value })));
  const provider = document.createElement("select");
  for (const [value, label] of [
    ["off", "Off"],
    ["ollama", "Ollama"],
    ["openAICompatible", "OpenAI-compatible"],
  ] as const) {
    const option = document.createElement("option");
    option.value = value;
    option.textContent = label;
    option.selected = settings.aiProvider === value;
    provider.append(option);
  }
  provider.addEventListener("change", () => void patch({ aiProvider: provider.value }));
  const providerLabel = el("label");
  providerLabel.append(el("span", undefined, "Provider"), provider);
  card.append(providerLabel);
  card.append(field("Endpoint", "text", settings.aiEndpoint, (value) => void patch({ aiEndpoint: value })));
  card.append(el("p", "note", settings.aiNote));
  wrap.append(card);
  return wrap;
}

function packRequest() {
  return {
    title: packTitle,
    template: packTemplate,
    clipIds: packIds,
    sections: Object.entries(packSections)
      .filter(([clipId]) => packIds.includes(clipId))
      .map(([clipId, section]) => ({ clipId, section })),
    notes: packNotes,
  };
}

function button(label: string, className: string | undefined, onClick: () => void): HTMLButtonElement {
  const node = el("button", className, label);
  node.type = "button";
  node.addEventListener("click", (event) => {
    event.stopPropagation();
    onClick();
  });
  return node;
}

function field(label: string, type: string, value: string, onChange: (value: string) => void): HTMLLabelElement {
  const wrap = el("label");
  const input = document.createElement("input");
  input.type = type;
  input.value = value;
  input.addEventListener("change", () => onChange(input.value));
  wrap.append(el("span", undefined, label), input);
  return wrap;
}

function numberField(label: string, value: number, onChange: (value: number) => void): HTMLLabelElement {
  const wrap = el("label");
  const input = document.createElement("input");
  input.type = "number";
  input.value = String(value);
  input.addEventListener("change", () => onChange(Number(input.value)));
  wrap.append(el("span", undefined, label), input);
  return wrap;
}

function area(label: string, value: string, onChange: (value: string) => void): HTMLLabelElement {
  const wrap = el("label");
  const input = document.createElement("textarea");
  input.value = value;
  input.addEventListener("change", () => onChange(input.value));
  wrap.append(el("span", undefined, label), input);
  return wrap;
}

function check(label: string, value: boolean, onChange: (value: boolean) => void): HTMLLabelElement {
  const wrap = el("label");
  const input = document.createElement("input");
  input.type = "checkbox";
  input.checked = value;
  input.addEventListener("change", () => onChange(input.checked));
  wrap.append(input, document.createTextNode(` ${label}`));
  return wrap;
}

async function pasteClip(id: string, transform: string | null): Promise<void> {
  await run(async () => {
    const message = await invoke<string>("paste_clip", { request: { id, transform } });
    showStatus(message);
  });
}

async function pasteSnippet(snippet: SnippetView): Promise<void> {
  const values: Array<[string, string]> = [];
  for (const name of snippet.variables) {
    const value = window.prompt(name, "");
    if (value === null) return;
    values.push([name, value]);
  }
  await run(async () => {
    const message = await invoke<string>("paste_snippet", { request: { id: snippet.id, values } });
    showStatus(message);
  });
}

async function patch(body: Record<string, unknown>): Promise<void> {
  await run(() => invoke("update_settings", { patch: body }));
}

function showStatus(message: string): void {
  toast = message;
  if (snapshot) snapshot.status = message;
  render();
}

async function run(action: () => Promise<unknown>): Promise<void> {
  try {
    await action();
    await refresh();
  } catch (error) {
    toast = error instanceof Error ? error.message : String(error);
    render();
  }
}

window.addEventListener("keydown", (event) => {
  if (capturingHotkey) {
    if (event.key === "Escape") {
      capturingHotkey = false;
      render();
      return;
    }
    if (["Control", "Shift", "Alt", "Meta"].includes(event.key)) return;
    event.preventDefault();
    const modifiers: string[] = [];
    if (event.ctrlKey) modifiers.push("Control");
    if (event.altKey) modifiers.push("Alt");
    if (event.shiftKey) modifiers.push("Shift");
    if (event.metaKey) modifiers.push("Meta");
    capturingHotkey = false;
    void run(async () => {
      const response = await invoke<{ hotkey: string; warning: string; registered: boolean }>("set_hotkey", {
        request: { code: event.code, modifiers },
      });
      toast = response.registered ? `Hotkey set to ${response.hotkey}` : "That hotkey could not be registered.";
    });
    return;
  }
  if (tab !== "history" || !snapshot || snapshot.clips.length === 0) return;
  if (event.key === "ArrowDown") {
    selected = Math.min(snapshot.clips.length - 1, selected + 1);
    render();
    event.preventDefault();
  } else if (event.key === "ArrowUp") {
    selected = Math.max(0, selected - 1);
    render();
    event.preventDefault();
  } else if (event.key === "Enter") {
    const clip = snapshot.clips[selected];
    if (clip) void pasteClip(clip.id, null);
    event.preventDefault();
  }
});

void listen("history-changed", () => {
  void refresh();
});
void listen<string>("status", (event) => {
  showStatus(event.payload);
});
void listen<string>("show-tab", (event) => {
  tab = event.payload;
  render();
});

void refresh();
