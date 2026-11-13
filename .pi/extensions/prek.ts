// Lints the files an agent edits with this repo's prek hooks, and installs the
// prek commit hook at session start. pi loads it from .pi/extensions; oh-my-pi
// loads .omp/extensions/prek.ts, a symlink to this file. The logic is in
// .github/lint/agent-hook.sh, shared with the other harnesses' hooks.
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

type EditDetails = {
  path?: string;
  move?: string;
  perFileResults?: { path: string; move?: string; op?: string; isError?: boolean }[];
};

// Finds the script from the repo root, so it works from any working directory.
const hook = (pi: ExtensionAPI, cwd: string, args: string[]) =>
  pi.exec(
    "sh",
    [
      "-c",
      'exec sh "$(git rev-parse --show-toplevel)/.github/lint/agent-hook.sh" "$@"',
      "agent-hook",
      ...args,
    ],
    { cwd, timeout: 300_000 },
  );

export default function (pi: ExtensionAPI) {
  pi.on("session_start", async (_event, ctx) => {
    await hook(pi, ctx.cwd, ["start"]);
  });

  pi.on("tool_result", async (event, ctx) => {
    if (event.isError || (event.toolName !== "edit" && event.toolName !== "write")) return;
    // pi puts the path in input.path; oh-my-pi's edit modes report it in details.
    const details = event.details as EditDetails | undefined;
    const files = details?.perFileResults
      ? details.perFileResults
          .filter((r) => !r.isError && r.op !== "delete")
          .map((r) => r.move ?? r.path)
      : [details?.move ?? details?.path ?? (event.input as { path?: string }).path].filter(
          (f): f is string => Boolean(f),
        );
    if (files.length === 0) {
      // A list of only deleted or failed files is legitimately empty; no path at all
      // means the harness's result format changed, and linting would silently stop.
      if (details?.perFileResults) return;
      const text = `prek.ts: no path in the ${event.toolName} result; the harness's format may have changed.`;
      return { content: [...event.content, { type: "text", text }] };
    }
    const result = await hook(pi, ctx.cwd, ["files", ...files]);
    if (result.code === 0) return;
    return { content: [...event.content, { type: "text", text: result.stderr || result.stdout }] };
  });
}
