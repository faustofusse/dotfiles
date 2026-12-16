/**
 * Exposes the Rex CLI as codemode tools (namespace `rex`).
 *
 * Tools use `exposure: "codemode"`: they are not declared to the model directly,
 * but codemode scripts can call them as `tools.rex_capture({...})` etc. and get
 * structured results back: `{ exit_code, stdout, stderr, data? }`, where `data`
 * is parsed JSON for commands that support `--json`.
 */

import { execFileSync } from "node:child_process";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

const REX = process.env.REX_CLI || "rex";

function rexAvailable() {
	try {
		execFileSync(REX, ["version"], { stdio: "ignore", timeout: 5000 });
		return true;
	} catch {
		return false;
	}
}

function loadGuide(): string | undefined {
	try {
		return execFileSync(REX, ["__internal", "skill", "--feature-session-naming=false"], {
			encoding: "utf8",
			timeout: 5000,
		});
	} catch {
		return undefined;
	}
}

const outputSchema = Type.Object({
	exit_code: Type.Number(),
	stdout: Type.String(),
	stderr: Type.String(),
	data: Type.Optional(Type.Unknown({ description: "Parsed JSON output, when the command printed JSON" })),
});

// Shared scope options
const S = {
	session: Type.Optional(Type.String({ description: "Session ID or label (-s). Defaults to the server's choice; $REX_SESSION is the agent's own session" })),
	window: Type.Optional(Type.String({ description: "Window (tab) ID, label or 1-based position (-w)" })),
	block: Type.Optional(Type.String({ description: "Block (pane) ID, label or ID suffix (-b)" })),
	server: Type.Optional(Type.String({ description: "Rex server/host (-S)" })),
};

type Scope = { session?: string; window?: string; block?: string; server?: string };

function scopeArgs(p: Scope, opts: { block?: boolean; window?: boolean } = {}) {
	const a: string[] = [];
	if (p.server) a.push("-S", p.server);
	if (p.session) a.push("-s", p.session);
	if (p.window && opts.window !== false) a.push("-w", p.window);
	if (p.block && opts.block !== false) a.push("-b", p.block);
	return a;
}

function parseJson(stdout: string): unknown {
	const t = stdout.trim();
	if (!t) return undefined;
	try {
		return JSON.parse(t);
	} catch {
		// `--wait --json` prints the creation result followed by more lines; try JSONL
		const lines = t.split("\n").filter(Boolean);
		try {
			const parsed = lines.map((l) => JSON.parse(l));
			return parsed.length === 1 ? parsed[0] : parsed;
		} catch {
			return undefined;
		}
	}
}

export default function rex(pi: ExtensionAPI) {
	if (!rexAvailable()) return;

	const guide = loadGuide();
	const namespace = {
		name: "rex",
		description:
			"Rex terminal multiplexer: sessions, windows (tabs), blocks (panes). Results are { exit_code, stdout, stderr, data? } where data is parsed JSON. " +
			`Current session: ${process.env.REX_SESSION ?? "unset"}, current block: ${process.env.REX_BLOCK ?? "unset"}. ` +
			"Use describeNamespace('rex') for the full guide; use tools.rex({ args }) for anything not covered.",
		instructions: guide,
	};

	async function exec(args: string[], signal?: AbortSignal, timeoutMs?: number) {
		const r = await pi.exec(REX, ["--color", "never", ...args], { signal, timeout: timeoutMs });
		const data = parseJson(r.stdout);
		const structured = { exit_code: r.code, stdout: r.stdout, stderr: r.stderr, ...(data !== undefined ? { data } : {}) };
		const text = [r.stdout.trimEnd(), r.stderr.trim() ? `[stderr]\n${r.stderr.trim()}` : "", r.code ? `[exit ${r.code}]` : ""]
			.filter(Boolean)
			.join("\n");
		return {
			content: [{ type: "text" as const, text: text || "(no output)" }],
			details: { args, exit_code: r.code },
			structuredContent: structured,
			isError: r.code !== 0 && !r.killed ? true : undefined,
		};
	}

	const reg = (def: {
		name: string;
		description: string;
		parameters: any;
		build: (p: any) => string[];
		then?: (p: any) => string[] | undefined;
		timeout?: (p: any) => number | undefined;
		readOnly?: boolean;
	}) =>
		pi.registerTool({
			name: def.name,
			label: def.name.replace("_", " "),
			description: def.description,
			parameters: def.parameters,
			outputSchema,
			exposure: "codemode",
			namespace,
			annotations: { readOnlyHint: !!def.readOnly, destructiveHint: false, openWorldHint: false },
			async execute(_id, params, signal) {
				const first = await exec(def.build(params), signal, def.timeout?.(params));
				const next = def.then?.(params);
				if (!next || first.isError) return first;
				return exec(next, signal);
			},
		} as any);

	reg({
		name: "rex",
		description: "Run any rex CLI command. `args` are the words after `rex`, e.g. ['session','rename','ID','name']. Add '--json' where supported to get `data`.",
		parameters: Type.Object({
			args: Type.Array(Type.String()),
			timeout_ms: Type.Optional(Type.Number()),
		}),
		build: (p) => p.args,
		timeout: (p) => p.timeout_ms,
	});

	reg({
		name: "rex_whoami",
		description: "Show identity, server, and current Rex location (session/block).",
		parameters: Type.Object({ server: S.server }),
		build: (p) => [...scopeArgs(p), "whoami", "--json"],
		readOnly: true,
	});

	reg({
		name: "rex_ls",
		description: "List sessions.",
		parameters: Type.Object({ server: S.server }),
		build: (p) => [...scopeArgs(p), "ls", "--json"],
		readOnly: true,
	});

	reg({
		name: "rex_session_inspect",
		description: "Inspect a session: active_window_id and every window's layout, window_id, focused_block_id.",
		parameters: Type.Object({ session: Type.String(), server: S.server }),
		build: (p) => [...scopeArgs({ server: p.server }), "session", "inspect", p.session, "--json"],
		readOnly: true,
	});

	reg({
		name: "rex_window_ls",
		description: "List windows (tabs) in a session.",
		parameters: Type.Object({ session: S.session, server: S.server }),
		build: (p) => [...scopeArgs(p), "window", "ls", "--json"],
		readOnly: true,
	});

	reg({
		name: "rex_block_ls",
		description: "List blocks (panes), optionally scoped to a session/window or across all sessions.",
		parameters: Type.Object({ session: S.session, window: S.window, all: Type.Optional(Type.Boolean()), server: S.server }),
		build: (p) => [...scopeArgs(p), "block", "ls", "--json", "--short=false", ...(p.all ? ["-A"] : [])],
		readOnly: true,
	});

	reg({
		name: "rex_block_inspect",
		description: "Inspect a block: window_id and available methods.",
		parameters: Type.Object({ block: Type.String(), session: S.session, server: S.server }),
		build: (p) => [...scopeArgs({ server: p.server, session: p.session }), "block", "inspect", p.block, "--json"],
		readOnly: true,
	});

	const spawnParams = {
		command: Type.Optional(Type.Array(Type.String(), { description: "Command and args (one word each). Use ['sh','-c','a | b'] for shell syntax. Omit for a shell." })),
		session: S.session,
		window: S.window,
		block: Type.Optional(Type.String({ description: "Split anchor block" })),
		server: S.server,
		cwd: Type.Optional(Type.String()),
		split: Type.Optional(Type.Union([Type.Literal("right"), Type.Literal("left"), Type.Literal("above"), Type.Literal("below")])),
		ratio: Type.Optional(Type.Number({ description: "New block's percent of the split, 1-99" })),
		label: Type.Optional(Type.String()),
		keep_open: Type.Optional(Type.Boolean({ description: "Keep the terminal open after the command exits" })),
		focus: Type.Optional(Type.Boolean({ description: "Focus the new block (default true). Use false for background work" })),
		wait: Type.Optional(Type.Boolean({ description: "Wait for the command and return its exit status" })),
		shell: Type.Optional(Type.String({ description: "Shell for the login environment, or 'none'" })),
		interactive: Type.Optional(Type.Boolean()),
	};

	const spawnArgs = (p: any) => {
		const a: string[] = ["--json"];
		if (p.cwd) a.push("-c", p.cwd);
		if (p.split) a.push(`--split=${p.split}`);
		if (p.ratio != null) a.push("--ratio", String(p.ratio));
		if (p.label) a.push("--label", p.label);
		if (p.keep_open) a.push("--keep-open");
		if (p.focus != null) a.push(`--focus=${p.focus}`);
		if (p.wait) a.push("--wait");
		if (p.shell) a.push("--shell", p.shell);
		if (p.interactive) a.push("--interactive");
		if (p.command?.length) a.push("--", ...p.command);
		return a;
	};

	reg({
		name: "rex_run",
		description: "Run a command in a new block. Opens a new tab unless `split` is given. Returns block_ids (and window_id) in data.",
		parameters: Type.Object(spawnParams),
		build: (p) => [...scopeArgs(p), "run", ...spawnArgs(p)],
		timeout: (p) => (p.wait ? undefined : 30000),
	});

	reg({
		name: "rex_split",
		description: "Split a block (default: focused, to the right) and start a shell or command in the new block. data.block_ids[0] is the new block.",
		parameters: Type.Object(spawnParams),
		build: (p) => [...scopeArgs(p), "split", ...spawnArgs(p)],
		timeout: (p) => (p.wait ? undefined : 30000),
	});

	reg({
		name: "rex_window_new",
		description: "Create a named window (tab) in a session, optionally running a command.",
		parameters: Type.Object({
			label: Type.Optional(Type.String()),
			command: spawnParams.command,
			session: S.session,
			server: S.server,
			cwd: spawnParams.cwd,
			keep_open: spawnParams.keep_open,
			focus: spawnParams.focus,
			shell: spawnParams.shell,
			interactive: spawnParams.interactive,
		}),
		build: (p) => {
			const a = [...scopeArgs({ server: p.server, session: p.session }), "window", "new", "--json"];
			if (p.cwd) a.push("-c", p.cwd);
			if (p.keep_open) a.push("--keep-open");
			if (p.focus != null) a.push(`--focus=${p.focus}`);
			if (p.shell) a.push("--shell", p.shell);
			if (p.interactive) a.push("--interactive");
			if (p.label) a.push(p.label);
			if (p.command?.length) a.push("--", ...p.command);
			return a;
		},
	});

	reg({
		name: "rex_capture",
		description: "Read a terminal block's screen and scrollback as text (defaults to $REX_BLOCK). Use `tail` to keep only the last N lines.",
		parameters: Type.Object({
			...S,
			format: Type.Optional(Type.Union([Type.Literal("text"), Type.Literal("html"), Type.Literal("vt")])),
			trim: Type.Optional(Type.Boolean({ description: "Remove trailing blank lines (default true)" })),
			unwrap: Type.Optional(Type.Boolean({ description: "Join soft-wrapped lines" })),
		}),
		build: (p) => {
			const a = [...scopeArgs(p), "capture"];
			if (p.format) a.push(`--format=${p.format}`);
			if (p.trim !== false) a.push("--trim");
			if (p.unwrap) a.push("--unwrap");
			return a;
		},
		readOnly: true,
	});

	reg({
		name: "rex_send",
		description: "Type text into a terminal block. Set enter: true to press Enter afterwards.",
		parameters: Type.Object({ text: Type.String(), enter: Type.Optional(Type.Boolean()), ...S }),
		build: (p) => [...scopeArgs(p), "send", p.text],
		then: (p) => (p.enter ? [...scopeArgs(p), "send-key", "enter"] : undefined),
	});

	reg({
		name: "rex_send_key",
		description: "Send key presses to a terminal block, e.g. ['enter'], ['ctrl+c'], ['shift+left','shift+left'].",
		parameters: Type.Object({
			keys: Type.Array(Type.String()),
			action: Type.Optional(Type.Union([Type.Literal("press"), Type.Literal("release"), Type.Literal("repeat")])),
			...S,
		}),
		build: (p) => [...scopeArgs(p), "send-key", ...(p.action ? ["--action", p.action] : []), ...p.keys],
	});

	reg({
		name: "rex_wait",
		description: "Wait for a block's command (returns its exit status as exit_code), or a window/session, to end. Use `for` (e.g. '30s', '10m') to bound it.",
		parameters: Type.Object({ target: Type.String(), for: Type.Optional(Type.String()), session: S.session, window: S.window, server: S.server }),
		build: (p) => [...scopeArgs(p), "wait", "--json", ...(p.for ? ["--for", p.for] : []), p.target],
	});

	reg({
		name: "rex_focus",
		description: "Focus a block or window by ID/label/position, or move focus: left, right, up, down, next, prev.",
		parameters: Type.Object({ target: Type.String(), wrap: Type.Optional(Type.Boolean()), session: S.session, window: S.window, server: S.server }),
		build: (p) => [...scopeArgs(p), "focus", ...(p.wrap ? ["--wrap"] : []), p.target],
	});

	reg({
		name: "rex_zoom",
		description: "Zoom a block to fill its window. on: true/false sets the state; omitted toggles.",
		parameters: Type.Object({ on: Type.Optional(Type.Boolean()), ...S }),
		build: (p) => [...scopeArgs(p), "zoom", ...(p.on === true ? ["--on"] : p.on === false ? ["--off"] : [])],
	});
}
