/**
 * Reports pi's state to Rex (or any terminal supporting the Program Status
 * Protocol, OSC 7501) so the session shows up as working/done/blocked.
 * https://www.superlogical.com/rex/docs/build/program-status
 *
 * Pi's TUI wraps messages in OSC 133 prompt zones, and terminals drop
 * working/blocked records on every OSC 133;A. So the current status is
 * re-sent after any stdout write that contains one.
 */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

type State = "idle" | "working" | "done" | "blocked" | "clear";

const APP = "pi";
const PROMPT_START = "\x1b]133;A";

function enabled() {
	return (process.env.TERM_PROGRAM === "rex" || !!process.env.REX_BLOCK) && process.stdout.isTTY;
}

function b64(text: string) {
	// control chars make the terminal discard the whole report
	const clean = text.replace(/[\u0000-\u001f\u007f-\u009f]/g, " ").slice(0, 300);
	return Buffer.from(clean, "utf8").toString("base64");
}

function encode(state: State, msg?: string, kind?: string) {
	let body = `state=${state}`;
	if (state !== "clear") body += `:app=${APP}`;
	if (kind) body += `:kind=${kind}`;
	if (msg) body += `:msg=${b64(msg)}`;
	return `\x1b]7501;${body}\x1b\\`;
}

// Single patch per process, survives extension reloads.
const G = globalThis as any;
const KEY = Symbol.for("rex-program-status");
type Shared = { current: string | undefined; rawWrite: (s: string) => boolean };

function shared(): Shared {
	if (G[KEY]) return G[KEY];
	const out = process.stdout as any;
	const orig = out.write.bind(out);
	const s: Shared = { current: undefined, rawWrite: (str) => orig(str) };
	out.write = (chunk: any, ...rest: any[]) => {
		const ret = orig(chunk, ...rest);
		if (s.current && typeof chunk === "string" && chunk.includes(PROMPT_START)) orig(s.current);
		return ret;
	};
	G[KEY] = s;
	return s;
}

export default function rexProgramStatus(pi: ExtensionAPI) {
	if (!enabled()) return;
	const s = shared();

	let active = false;

	const report = (state: State, msg?: string, kind?: string) => {
		const seq = encode(state, msg, kind);
		// only working/blocked get dropped by OSC 133;A
		s.current = state === "working" || state === "blocked" ? seq : undefined;
		s.rawWrite(seq);
	};

	const publish = (settled = false) => {
		if (active) report("working");
		else report(settled ? "done" : "idle");
	};

	pi.on("session_start", (_event, ctx: any) => {
		active = active || ctx?.isIdle?.() === false;
		publish();
	});

	pi.on("agent_start", () => {
		active = true;
		publish();
	});

	pi.on("agent_settled", (_event, ctx: any) => {
		if (ctx?.isIdle?.() !== true) return;
		active = false;
		publish(true);
	});

	pi.on("session_shutdown", () => {
		report("clear");
	});
}
