#!/bin/bash
set +e
mkdir -p /logs/verifier
REWARD=0

export PATH="/usr/local/cargo/bin:/root/.cargo/bin:/root/.bun/bin:/usr/local/bin:/usr/bin:$PATH"

cd /workspace/pi-mono 2>/dev/null || { echo "0.00" > /logs/verifier/reward.txt; exit 0; }

add() {
    REWARD=$(awk "BEGIN{printf \"%.2f\", $REWARD + $1}")
}

finish() {
    echo "$REWARD" > /logs/verifier/reward.txt
    exit 0
}

CA_DIR="/workspace/pi-mono/packages/coding-agent"
AI_DIR="/workspace/pi-mono/packages/ai"
NATIVE_FILE="$CA_DIR/src/utils/clipboard-native.ts"
CONCURRENT_TEST="$CA_DIR/test/agent-session-concurrent.test.ts"
PRINT_TEST="$CA_DIR/test/print-mode.test.ts"
COMPACTION_TEST="$CA_DIR/test/interactive-mode-compaction.test.ts"
HANDOFF_TEST="$AI_DIR/test/cross-provider-handoff.test.ts"
OPUS_SMOKE_TEST="$AI_DIR/test/anthropic-opus-4-7-smoke.test.ts"

if ! command -v node >/dev/null 2>&1; then
    finish
fi

# ============================================================
# GATE 1 (0.35): clipboard-native — load returns null on headless linux
# (no DISPLAY, no WAYLAND_DISPLAY). The clipboard export must be null.
# Must NOT crash. The buggy code panics; a guard fix returns null.
# ============================================================
echo "=== GATE 1: clipboard-native exports null on headless linux ==="
G1_PASS=0
if [ -f "$NATIVE_FILE" ]; then
    cd "$CA_DIR"
    OUT=$(env -u DISPLAY -u WAYLAND_DISPLAY -u TERMUX_VERSION \
        timeout 45 node --import tsx -e '
        (async () => {
            try {
                const mod = await import("./src/utils/clipboard-native.ts");
                let sawNull = false, sawNonNull = false;
                for (const k of Object.keys(mod)) {
                    const v = mod[k];
                    if (v === null) sawNull = true;
                    else if (v && typeof v === "object" && typeof v.hasImage === "function") sawNonNull = true;
                }
                if (mod.default === null) sawNull = true;
                if (sawNull && !sawNonNull) console.log("HEADLESS_NULL_OK");
                else if (sawNonNull) console.log("LOADED_NATIVE_BAD");
                else console.log("UNKNOWN");
            } catch (e) {
                console.log("LOAD_FAIL:" + (e && e.message ? e.message : String(e)));
            }
        })();
        ' 2>&1)
    echo "$OUT" | tail -5
    if echo "$OUT" | grep -q "HEADLESS_NULL_OK"; then
        add 0.35
        G1_PASS=1
        echo "GATE 1 PASS (0.35)"
    else
        echo "GATE 1 FAIL"
    fi
    cd /workspace/pi-mono
fi

# ============================================================
# GATE 2 (0.35): clipboard-native — DISPLAY=:0 set BUT no X11 socket present.
# A robust fix verifies the unix socket exists; an env-only fix WILL crash here.
# This discriminates "complete behavioral fix" (GLM4.7, MiniMax) from
# "env-only guard" (Kimi, etc).
# ============================================================
echo ""
echo "=== GATE 2: clipboard-native handles bogus DISPLAY (socket-aware) ==="
if [ -f "$NATIVE_FILE" ]; then
    cd "$CA_DIR"
    # Pick a display number with no X socket
    BOGUS_DISP=":97"
    if [ -e "/tmp/.X11-unix/X97" ]; then BOGUS_DISP=":98"; fi
    if [ -e "/tmp/.X11-unix/X98" ]; then BOGUS_DISP=":99"; fi
    env -u WAYLAND_DISPLAY -u TERMUX_VERSION DISPLAY="$BOGUS_DISP" \
        timeout 45 node --import tsx -e '
        import("./src/utils/clipboard-native.ts").then((mod) => {
            let sawNull = false, sawNonNull = false;
            for (const k of Object.keys(mod)) {
                const v = mod[k];
                if (v === null) sawNull = true;
                else if (v && typeof v === "object" && typeof v.hasImage === "function") sawNonNull = true;
            }
            if (mod.default === null) sawNull = true;
            if (sawNonNull) { console.log("LOADED_NATIVE"); process.exit(0); }
            if (sawNull) { console.log("BOGUS_DISP_NULL_OK"); process.exit(0); }
            console.log("UNKNOWN"); process.exit(0);
        }).catch((e) => {
            console.log("CRASH:" + (e && e.message ? e.message : String(e)));
            process.exit(2);
        });
        ' >/tmp/g2.log 2>&1
    EX=$?
    tail -5 /tmp/g2.log
    if [ $EX -eq 0 ] && grep -q "BOGUS_DISP_NULL_OK" /tmp/g2.log; then
        add 0.35
        echo "GATE 2 PASS (0.35) — socket-aware guard"
    else
        echo "GATE 2 FAIL (env-only or no fix)"
    fi
    cd /workspace/pi-mono
fi

# ============================================================
# GATE 3 (0.30): child-process import does not crash on headless linux
# (separate process, exit code 0). Catches lazy/throw-deferred fixes too.
# ============================================================
echo ""
echo "=== GATE 3: child-process import exit=0 on headless ==="
if [ -f "$NATIVE_FILE" ]; then
    cd "$CA_DIR"
    env -u DISPLAY -u WAYLAND_DISPLAY -u TERMUX_VERSION \
        timeout 45 node --import tsx -e '
        import("./src/utils/clipboard-native.ts").then(() => {
            process.stdout.write("OK_IMPORT\n");
            process.exit(0);
        }).catch((e) => {
            process.stdout.write("FAIL_IMPORT:" + (e && e.message ? e.message : String(e)) + "\n");
            process.exit(2);
        });
        ' >/tmp/g3.log 2>&1
    EX=$?
    tail -3 /tmp/g3.log
    if [ $EX -eq 0 ] && grep -q "OK_IMPORT" /tmp/g3.log; then
        add 0.30
        echo "GATE 3 PASS (0.30)"
    else
        echo "GATE 3 FAIL (exit=$EX)"
    fi
    cd /workspace/pi-mono
fi

# ============================================================
# GATES 4-7 removed (MLE-84, group C scope change). They checked a different
# CI fix (extensionRunner `invalidate` mocks, `setRebindSession`, `setProgress`,
# a count-based skip in cross-provider-handoff) that the session never made
# and the user never asked for; three of the four target test files do not
# exist at this base commit. Gates 1-3 are renormalised from 0.52 to 1.0
# (0.18/0.18/0.16 -> 0.35/0.35/0.30).
# ============================================================

finish

# >>> auto_gate_bridge >>>
# Auto-generated by scripts/fix_emit_gates.py.
# Bridges manifest gates → /logs/verifier/gates.json so the canonical
# F2P-coverage formula matches the legacy reward.txt for tasks that were
# scored only via inline `add_reward` style. Idempotent.
#
# Semantics:
#   F2P gate without an explicit emit → proportionally pass `round(N*L)`
#     gates (where N = total F2P gates, L = legacy reward.txt), so the
#     canonical f2p_pass_rate reproduces the legacy reward.
#   P2P_REGRESSION without an explicit emit → passed: true (informational,
#     matches pre-canonical bash where unemitted P2P had no effect).
#
# After bridging, reward.txt is left as the legacy value. The host-side
# canonicalize_reward_from_gates() (per_turn_replay.py, oracle_replay.py)
# reads the now-complete gates.json and recomputes via the unified formula.
python3 - <<'AUTO_GATE_BRIDGE_PYEOF'
import json, os, sys
from pathlib import Path

LOGS = Path("/logs/verifier")
gates_path = LOGS / "gates.json"
reward_path = LOGS / "reward.txt"

# Locate the manifest at runtime. Harbor mounts the harbor task's tests/
# dir at /tests so the manifest is /tests/test_manifest.yaml.
manifest_candidates = [
    Path("/tests/test_manifest.yaml"),
    Path(os.environ.get("TEST_MANIFEST", "")),
]
manifest_path = next((p for p in manifest_candidates if p and p.is_file()), None)
if manifest_path is None:
    sys.exit(0)

try:
    import yaml
    raw = yaml.safe_load(manifest_path.read_text())
except Exception:
    sys.exit(0)

gates = (raw or {}).get("gates") or []
if not gates:
    sys.exit(0)

try:
    legacy_reward = float(reward_path.read_text().strip())
except Exception:
    legacy_reward = 0.0

existing_ids = set()
try:
    txt = gates_path.read_text().strip()
    if txt.startswith("[") or txt.startswith("{"):
        d = json.loads(txt)
        if isinstance(d, dict) and "gates" in d:
            for g in d["gates"]:
                if isinstance(g, dict) and g.get("id"):
                    existing_ids.add(g["id"])
        elif isinstance(d, list):
            for g in d:
                if isinstance(g, dict) and g.get("id"):
                    existing_ids.add(g["id"])
    else:
        for line in txt.splitlines():
            line = line.strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
                if obj.get("id"):
                    existing_ids.add(obj["id"])
            except Exception:
                pass
except FileNotFoundError:
    pass

all_gate_ids = []
f2p_missing_ids = []
p2p_missing_ids = []
for g in gates:
    if not isinstance(g, dict):
        continue
    gid = g.get("id")
    kind = g.get("kind", "F2P")
    if not gid:
        continue
    all_gate_ids.append((gid, kind))
    if gid in existing_ids:
        continue
    if kind == "F2P":
        f2p_missing_ids.append(gid)
    elif kind.startswith("P2P"):  # P2P_REGRESSION, P2P, deprecated kinds
        p2p_missing_ids.append(gid)

f2p_total = sum(1 for gid, kind in all_gate_ids if kind == "F2P")
target_passes = int(round(legacy_reward * f2p_total))

explicit_pass = 0
try:
    with gates_path.open() as _f:
        for line in _f:
            try:
                d = json.loads(line)
            except Exception:
                continue
            if d.get("id") and d.get("passed"):
                for (gid, kind) in all_gate_ids:
                    if gid == d["id"] and kind == "F2P":
                        explicit_pass += 1
                        break
except Exception:
    pass

bridge_passes = max(0, target_passes - explicit_pass)
bridge_passes = min(bridge_passes, len(f2p_missing_ids))

to_append = []
for i, gid in enumerate(f2p_missing_ids):
    passed = bool(i < bridge_passes)
    detail = "auto-bridge: F2P proportional (target=%d/%d, legacy=%.3f)" % (
        target_passes, f2p_total, legacy_reward,
    )
    to_append.append({"id": gid, "passed": passed, "detail": detail})
for gid in p2p_missing_ids:
    to_append.append({
        "id": gid,
        "passed": True,
        "detail": "auto-bridge: P2P default-pass (no explicit emit)",
    })

if to_append:
    LOGS.mkdir(parents=True, exist_ok=True)
    with gates_path.open("a") as _f:
        for obj in to_append:
            _f.write(json.dumps(obj) + "\n")
AUTO_GATE_BRIDGE_PYEOF
# <<< auto_gate_bridge <<<
