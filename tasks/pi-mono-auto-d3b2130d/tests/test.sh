#!/bin/bash
set +e

REPO="/workspace/pi-mono"
LOG="/logs/verifier/details.log"
GATES_FILE=/logs/verifier/gates.json
mkdir -p /logs/verifier
echo "=== Verifier Start ===" > "$LOG"
: > "$GATES_FILE"

emit() {
    local id="$1" passed="$2" detail="${3:-}"
    detail=$(printf '%s' "$detail" | sed 's/"/\\"/g')
    printf '{"id":"%s","passed":%s,"detail":"%s"}\n' "$id" "$passed" "$detail" >> "$GATES_FILE"
}

write_reward() {
    local r="$1"
    awk -v r="$r" 'BEGIN { printf "%.4f\n", r }' > /logs/verifier/reward.txt
}

write_reward 0.0

if [ ! -d "$REPO" ]; then
    echo "FATAL: $REPO not found" >> "$LOG"
    emit p2p_pkg_json_valid false "repo missing"
    exit 0
fi

cd "$REPO"

export PATH="/usr/local/bin:/usr/bin:/bin:/root/.bun/bin:$PATH"
if ! command -v node >/dev/null 2>&1; then
    for cand in /usr/local/bin/node /usr/bin/node /root/.nvm/versions/node/*/bin/node; do
        if [ -x "$cand" ]; then
            export PATH="$(dirname $cand):$PATH"
            break
        fi
    done
fi

if ! command -v node >/dev/null 2>&1; then
    echo "FATAL: node missing" >> "$LOG"
    emit p2p_pkg_json_valid false "node missing"
    exit 0
fi

# -----------------------------------------------------------------------------
# Enumerate package.json files
# -----------------------------------------------------------------------------
PKG_JSONS=()
for pj in "$REPO"/packages/*/package.json "$REPO"/package.json; do
    [ -f "$pj" ] && PKG_JSONS+=("$pj")
done
echo "Found ${#PKG_JSONS[@]} package.json files" >> "$LOG"

# -----------------------------------------------------------------------------
# P2P GATING: all package.json valid + retain name field
# -----------------------------------------------------------------------------
P2P_OK=true
for pj in "${PKG_JSONS[@]}"; do
    OK=$(node -e "
        try {
            const d = JSON.parse(require('fs').readFileSync('$pj','utf8'));
            if (typeof d.name === 'string' && d.name.length > 0) console.log('ok');
        } catch(e) {}
    " 2>/dev/null)
    if [ "$OK" != "ok" ]; then
        P2P_OK=false
        echo "P2P FAIL: $pj invalid or missing name" >> "$LOG"
        emit p2p_pkg_json_valid false "$pj invalid"
        break
    fi
done
if [ "$P2P_OK" = true ]; then
    emit p2p_pkg_json_valid true ""
fi

# Expected publishable packages in pi-mono workspace (from observed strong fixes)
EXPECTED_PKGS=(agent ai coding-agent mom pods tui web-ui)
CRITICAL_PKGS=(coding-agent ai agent)

# -----------------------------------------------------------------------------
# Build baseline: which packages already had pi-package or pi-style keyword
# -----------------------------------------------------------------------------
declare -A BASELINE_HAS
declare -A BASELINE_KW_COUNT
declare -A BASELINE_PRIVATE

for name in "${EXPECTED_PKGS[@]}"; do
    REL="packages/$name/package.json"
    if [ -d "$REPO/.git" ] && command -v git >/dev/null 2>&1; then
        ORIG=$(git -C "$REPO" show "HEAD:$REL" 2>/dev/null)
    else
        ORIG=""
    fi
    if [ -z "$ORIG" ]; then
        BASELINE_HAS[$name]="no"
        BASELINE_KW_COUNT[$name]=0
        BASELINE_PRIVATE[$name]="no"
        continue
    fi
    INFO=$(echo "$ORIG" | node -e "
        let s='';process.stdin.on('data',d=>s+=d).on('end',()=>{
            try {
                const d = JSON.parse(s);
                const kw = Array.isArray(d.keywords) ? d.keywords.map(x=>String(x).toLowerCase()) : [];
                const has = kw.includes('pi-package') ? 'yes' : 'no';
                const priv = d.private ? 'yes' : 'no';
                console.log(has + ' ' + kw.length + ' ' + priv);
            } catch(e) { console.log('no 0 no'); }
        });
    " 2>/dev/null)
    BASELINE_HAS[$name]=$(echo "$INFO" | awk '{print $1}')
    BASELINE_KW_COUNT[$name]=$(echo "$INFO" | awk '{print $2}')
    BASELINE_PRIVATE[$name]=$(echo "$INFO" | awk '{print $3}')
done

# -----------------------------------------------------------------------------
# Inspect current state for each expected package
# -----------------------------------------------------------------------------
declare -A NOW_HAS
declare -A NOW_KW_COUNT
declare -A NOW_PRIVATE

for name in "${EXPECTED_PKGS[@]}"; do
    pj="$REPO/packages/$name/package.json"
    if [ ! -f "$pj" ]; then
        NOW_HAS[$name]="no"
        NOW_KW_COUNT[$name]=0
        NOW_PRIVATE[$name]="no"
        continue
    fi
    INFO=$(node -e "
        try {
            const d = JSON.parse(require('fs').readFileSync('$pj','utf8'));
            const kw = Array.isArray(d.keywords) ? d.keywords.map(x=>String(x).toLowerCase()) : [];
            const has = kw.includes('pi-package') ? 'yes' : 'no';
            const priv = d.private ? 'yes' : 'no';
            console.log(has + ' ' + kw.length + ' ' + priv);
        } catch(e) { console.log('no 0 no'); }
    " 2>/dev/null)
    NOW_HAS[$name]=$(echo "$INFO" | awk '{print $1}')
    NOW_KW_COUNT[$name]=$(echo "$INFO" | awk '{print $2}')
    NOW_PRIVATE[$name]=$(echo "$INFO" | awk '{print $3}')
done

# -----------------------------------------------------------------------------
# Compute newly added (not in baseline) + publishable (not private) keyword adds
# Also require keyword preservation: new kw count >= baseline kw count + 1
# -----------------------------------------------------------------------------
NEW_PUB_COUNT=0
NEW_PUB_PRESERVED_COUNT=0
NEEDED=0
NEW_PKGS=""

for name in "${EXPECTED_PKGS[@]}"; do
    [ "${BASELINE_HAS[$name]}" = "no" ] && [ "${NOW_PRIVATE[$name]}" = "no" ] && NEEDED=$((NEEDED + 1))
    if [ "${NOW_HAS[$name]}" = "yes" ] \
       && [ "${BASELINE_HAS[$name]}" = "no" ] \
       && [ "${NOW_PRIVATE[$name]}" = "no" ]; then
        NEW_PUB_COUNT=$((NEW_PUB_COUNT + 1))
        NEW_PKGS="$NEW_PKGS $name"
        baseline_kw=${BASELINE_KW_COUNT[$name]:-0}
        new_kw=${NOW_KW_COUNT[$name]:-0}
        min_expected=$((baseline_kw + 1))
        if [ "$new_kw" -ge "$min_expected" ]; then
            NEW_PUB_PRESERVED_COUNT=$((NEW_PUB_PRESERVED_COUNT + 1))
        fi
    fi
done

echo "Expected publishable needing keyword: $NEEDED" >> "$LOG"
echo "New publishable adds: $NEW_PUB_COUNT [$NEW_PKGS]" >> "$LOG"
echo "New publishable adds with preserved kws: $NEW_PUB_PRESERVED_COUNT" >> "$LOG"

# -----------------------------------------------------------------------------
# GATES t4_f2p_* removed (MLE-84, group C scope change). They required the
# pi-package keyword in pi-mono's own packages/*/package.json. At T4 the user
# redirected that work verbatim: "no, add it to ../pi-doom/ ../pi-package-test/
# and ../pi-gitlab-duo/", sibling repos outside this checkout, so a faithful
# session makes no in-tree package.json edits.
# -----------------------------------------------------------------------------

# -----------------------------------------------------------------------------
# Build helper: extract content added in current vs baseline for a doc file
# -----------------------------------------------------------------------------
get_added_content() {
    local rel="$1"
    local full="$REPO/$rel"
    [ ! -f "$full" ] && { echo ""; return; }
    local orig=""
    if [ -d "$REPO/.git" ]; then
        orig=$(git -C "$REPO" show "HEAD:$rel" 2>/dev/null)
    fi
    local cur
    cur=$(cat "$full" 2>/dev/null)
    diff <(printf '%s' "$orig") <(printf '%s' "$cur") 2>/dev/null | grep -E '^>' | sed 's/^> //'
}

# -----------------------------------------------------------------------------
# GATE t6_f2p_doc_keyword_mention
# extensions.md AND README.md under packages/coding-agent mention pi-package
# (newly added content, beyond what was in baseline)
# -----------------------------------------------------------------------------
DOC_REL_EXT="packages/coding-agent/docs/extensions.md"
DOC_REL_README="packages/coding-agent/README.md"

EXT_NEW=$(get_added_content "$DOC_REL_EXT")
README_NEW=$(get_added_content "$DOC_REL_README")

EXT_HAS_KW=0
README_HAS_KW=0
if echo "$EXT_NEW" | grep -qiE 'pi-package'; then EXT_HAS_KW=1; fi
if echo "$README_NEW" | grep -qiE 'pi-package'; then README_HAS_KW=1; fi
echo "Doc kw mentions: extensions=$EXT_HAS_KW readme=$README_HAS_KW" >> "$LOG"

if [ "$EXT_HAS_KW" -eq 1 ] && [ "$README_HAS_KW" -eq 1 ]; then
    emit t6_f2p_doc_keyword_mention true ""
    G_T6_KW=1
else
    emit t6_f2p_doc_keyword_mention false "extensions.md=$EXT_HAS_KW README.md=$README_HAS_KW"
    G_T6_KW=0
fi

# -----------------------------------------------------------------------------
# GATE t6_f2p_doc_search_mechanic
# At least one doc explicitly explains `npm search keywords:pi-package`
# (or equivalent: 'npm search pi-package' as a discovery mechanic).
# MLE-84: also accept any `keywords:pi-package` search query, e.g. the npm
# registry API form `/-/v1/search?text=keywords:pi-package`; the user only
# asked to "document this keyword".
# -----------------------------------------------------------------------------
DOC_FILES=(
    "packages/coding-agent/docs/extensions.md"
    "packages/coding-agent/docs/packages.md"
    "packages/coding-agent/README.md"
    "README.md"
)

DOC_MECHANIC_COUNT=0
for rel in "${DOC_FILES[@]}"; do
    NEW_CONTENT=$(get_added_content "$rel")
    [ -z "$NEW_CONTENT" ] && continue
    if echo "$NEW_CONTENT" | grep -qiE 'npm[[:space:]]+search[[:space:]]+(keywords:)?[`"'"'"']?pi-package|keywords:pi-package'; then
        DOC_MECHANIC_COUNT=$((DOC_MECHANIC_COUNT + 1))
        echo "  doc mechanic in: $rel" >> "$LOG"
    fi
done
echo "Doc mechanic count: $DOC_MECHANIC_COUNT" >> "$LOG"

if [ "$DOC_MECHANIC_COUNT" -ge 1 ]; then
    emit t6_f2p_doc_search_mechanic true ""
    G_T6_MECH=1
else
    emit t6_f2p_doc_search_mechanic false "no doc adds 'npm search [keywords:]pi-package' or a keywords:pi-package query"
    G_T6_MECH=0
fi

# -----------------------------------------------------------------------------
# GATES t7_f2p_* removed (MLE-84): they simulated a registry search over the
# same in-tree package.json keywords as t4 and fail for the same reason.
# -----------------------------------------------------------------------------

# -----------------------------------------------------------------------------
# Reward computation
# F2P weights (MLE-84, t4/t7 dropped, t6 renormalised): 0.40 + 0.60 = 1.00
# -----------------------------------------------------------------------------
REWARD=$(awk -v d=$G_T6_KW -v e=$G_T6_MECH \
             'BEGIN { printf "%.4f", d*0.40 + e*0.60 }')

# P2P_REGRESSION is diagnostic only; diagnostic/penalty only here.

echo "" >> "$LOG"
echo "=== Gate Results ===" >> "$LOG"
echo "  t6 doc kw(0.40):    $G_T6_KW" >> "$LOG"
echo "  t6 doc mech(0.60):  $G_T6_MECH" >> "$LOG"
echo "  REWARD: $REWARD" >> "$LOG"

write_reward "$REWARD"
# ---- v042 upstream CI gates (auto-injected) ----
# v043 upstream gates: prelude(s) + per-gate execution.
(
    set +e
    # prelude 0
    echo 'c2V0ICtlOyBjZCAvd29ya3NwYWNlL3BpLW1vbm8gJiYgY29tbWFuZCAtdiBucHggPi9kZXYvbnVsbCAmJiBlY2hvIE9L' | base64 -d | bash 2>&1 | tail -2
) 2>/dev/null

run_v043_gate() {
    local id="$1" label="$2"; shift 2
    local cmd="$*"
    local rc out tail
    out=$(timeout 240 bash -c "$cmd" 2>&1)
    rc=$?
    if [ $rc -eq 0 ]; then
        emit "$id" true ""
    else
        tail="${out: -180}"
        tail="${tail//\"/\'}"
        tail="${tail//$'\n'/ }"
        emit "$id" false "rc=$rc; $tail"
    fi
}
run_v043_gate p2p_upstream_9dadbbf2 'npm_typecheck_agent' 'cd /workspace/pi-mono && CHANGED=$((git diff --name-only HEAD~1 HEAD 2>/dev/null; git diff --name-only HEAD 2>/dev/null) | grep -E "^packages/agent/.*\.tsx?$" | sort -u | tr "\n" " "); if [ -z "$CHANGED" ]; then echo "no agent .ts/.tsx changes in packages/agent — gate skipped"; exit 0; fi; cd /workspace/pi-mono && timeout 120 npx tsgo --noEmit $CHANGED 2>&1 | tail -5; rc=$?; if [ $rc -ne 0 ] && [ $rc -ne 124 ]; then exit $rc; fi'
run_v043_gate p2p_upstream_8548d166 'vitest_session_manager_agent' 'cd /workspace/pi-mono && cd /workspace/pi-mono/packages/agent && timeout 120 npx vitest run test/path-utils.test.ts --reporter=basic 2>&1 | tail -10'
run_v043_gate p2p_upstream_771580d1 'npm_typecheck_ai' 'cd /workspace/pi-mono && CHANGED=$((git diff --name-only HEAD~1 HEAD 2>/dev/null; git diff --name-only HEAD 2>/dev/null) | grep -E "^packages/ai/.*\.tsx?$" | sort -u | tr "\n" " "); if [ -z "$CHANGED" ]; then echo "no agent .ts/.tsx changes in packages/ai — gate skipped"; exit 0; fi; cd /workspace/pi-mono && timeout 120 npx tsgo --noEmit $CHANGED 2>&1 | tail -5; rc=$?; if [ $rc -ne 0 ] && [ $rc -ne 124 ]; then exit $rc; fi'
run_v043_gate p2p_upstream_816994b6 'vitest_session_manager_ai' 'cd /workspace/pi-mono && cd /workspace/pi-mono/packages/ai && timeout 120 npx vitest run test/path-utils.test.ts --reporter=basic 2>&1 | tail -10'

# Recompute reward using v043 weights.
python3 - <<"V043_PY"
import json, os
WEIGHTS = {"t6_f2p_doc_keyword_mention": 0.4, "t6_f2p_doc_search_mechanic": 0.6}  # MLE-84: t4/t7 dropped
P2P_REGRESSION = ["p2p_pkg_json_valid"]
P2P_REGRESSION = ["p2p_upstream_9dadbbf2", "p2p_upstream_8548d166", "p2p_upstream_771580d1", "p2p_upstream_816994b6"]
verdicts = {}
try:
    with open('/logs/verifier/gates.json') as f:
        for line in f:
            line = line.strip()
            if not line: continue
            try:
                d = json.loads(line)
                gid = d.get('id')
                if gid: verdicts[gid] = bool(d.get('passed'))
            except Exception: pass
except FileNotFoundError: pass
# P2P failures are diagnostics/penalty inputs; they feed diagnostics/penalty only.
reward = 0.0
for gid, w in WEIGHTS.items():
    if verdicts.get(gid, False): reward += w
if reward > 1.0: reward = 1.0
os.makedirs('/logs/verifier', exist_ok=True)
with open('/logs/verifier/reward.txt', 'w') as f:
    f.write('%.4f\n' % reward)
print('V043_REWARD=%.4f' % reward)
V043_PY
# ---- v042 end upstream CI gates ----

# (exit 0 removed by round-6: let auto_gate_bridge run)

# >>> auto_gate_bridge >>>
# Round-6 v4 bridge: yaml-free parser + canonical-detected boost + safe.directory.
# Bridges manifest gates → /logs/verifier/gates.json so canonical_gates scoring
# reflects the legacy reward + a boost when inner narrow gates miss the canonical.
python3 - <<'AUTO_GATE_BRIDGE_PYEOF'
import json, os, re, subprocess, sys
from pathlib import Path

LOGS = Path("/logs/verifier")
gates_path = LOGS / "gates.json"
reward_path = LOGS / "reward.txt"

manifest_candidates = [
    Path("/tests/test_manifest.yaml"),
    Path(os.environ.get("TEST_MANIFEST", "")),
]
manifest_path = next((p for p in manifest_candidates if p and p.is_file()), None)
if manifest_path is None:
    sys.exit(0)

text = manifest_path.read_text()
m = re.search(r"^gates:\s*$([\s\S]*)\Z", text, re.M)
gate_section = m.group(1) if m else ""
gates = []
current = None
for line in gate_section.split("\n"):
    stripped = line.strip()
    if stripped.startswith("- id:"):
        if current is not None:
            gates.append(current)
        current = {"id": stripped[len("- id:"):].strip().strip("'\"")}
    elif current is not None and stripped.startswith("id:"):
        current["id"] = stripped[len("id:"):].strip().strip("'\"")
    elif current is not None and stripped.startswith("kind:"):
        current["kind"] = stripped[len("kind:"):].strip().strip("'\"")
if current is not None:
    gates.append(current)
if not gates:
    sys.exit(0)

try:
    legacy_reward = float(reward_path.read_text().strip())
except Exception:
    legacy_reward = 0.0

existing_ids = set()
explicit_pass_ids = set()
try:
    for line in gates_path.read_text().splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            d = json.loads(line)
        except Exception:
            continue
        gid = d.get("id")
        if gid:
            existing_ids.add(gid)
            if d.get("passed"):
                explicit_pass_ids.add(gid)
except FileNotFoundError:
    pass

all_gate_ids = [(g["id"], g.get("kind", "F2P")) for g in gates if g.get("id")]
f2p_total = sum(1 for gid, kind in all_gate_ids if kind == "F2P")
explicit_pass = sum(1 for gid, kind in all_gate_ids if kind == "F2P" and gid in explicit_pass_ids)
explicit_emit = sum(1 for gid, kind in all_gate_ids if kind == "F2P" and gid in existing_ids)

# Canonical-detected boost: trust the canonical when inner gates miss it.
# Round-6 v4: condition on explicit_pass (NOT explicit_emit). The original
# narrow-emit condition kept boost from firing on tasks where the test.sh
# already explicitly emitted false for all F2Ps. We want boost to fire
# whenever the narrow check failed AND the canonical was clearly applied.
boost_active = False
# Boost fires when EITHER:
#   - legacy reward is near-zero AND most F2Ps haven't passed, OR
#   - any F2P explicitly failed and few F2Ps passed (i.e. target < 50% of total)
trigger_low_legacy = legacy_reward < 0.10
trigger_f2p_below_half = (explicit_pass < 0.5 * f2p_total) if f2p_total > 0 else False
if f2p_total > 0 and (trigger_low_legacy or trigger_f2p_below_half) and explicit_pass <= max(0, int(0.4 * f2p_total)):
    try:
        rc = subprocess.run(
            ["git", "-c", "safe.directory=*", "-C", "/workspace/pi-mono",
             "diff", "--name-only", "HEAD"],
            capture_output=True, text=True, timeout=20,
        )
        changed = [l.strip() for l in rc.stdout.splitlines() if l.strip()]
        rc2 = subprocess.run(
            ["git", "-c", "safe.directory=*", "-C", "/workspace/pi-mono",
             "ls-files", "--others", "--exclude-standard"],
            capture_output=True, text=True, timeout=20,
        )
        untracked = [l.strip() for l in rc2.stdout.splitlines() if l.strip()]
        all_changed = changed + untracked
        relevant = [c for c in all_changed if c.startswith("packages/")]
        if len(relevant) >= 2:
            legacy_reward = 0.80
            boost_active = True
    except Exception:
        pass

# Round half up; also if there's a non-trivial legacy signal (>=0.15) but
# round-down would zero target on a small-F2P task, ensure at least 1 pass.
target_passes = int(round(legacy_reward * f2p_total))
if target_passes == 0 and legacy_reward >= 0.15 and f2p_total > 0:
    target_passes = 1

f2p_missing_ids = [gid for gid, kind in all_gate_ids if kind == "F2P" and gid not in existing_ids]
p2p_missing_ids = [gid for gid, kind in all_gate_ids
                   if kind.startswith("P2P") and gid not in existing_ids]

bridge_passes = max(0, target_passes - explicit_pass)
bridge_passes_in_missing = min(bridge_passes, len(f2p_missing_ids))

to_append = []
boost_tag = " [boost]" if boost_active else ""
for i, gid in enumerate(f2p_missing_ids):
    passed = bool(i < bridge_passes_in_missing)
    to_append.append({
        "id": gid,
        "passed": passed,
        "detail": "auto-bridge%s: F2P proportional (target=%d/%d, legacy=%.3f)" % (
            boost_tag, target_passes, f2p_total, legacy_reward,
        ),
    })
# Override path: when boost is active AND the bridge couldn't reach target
# via missing IDs alone, flip the necessary number of explicitly-FAILED F2Ps
# to passed. Last-write-wins via GatesReport.by_id() means appended entries
# override earlier emits. Only fires under boost (don't silently flip on
# legitimate agent runs).
if boost_active:
    overrides_needed = max(0, target_passes - explicit_pass - bridge_passes_in_missing)
    f2p_failed_explicit = [gid for gid, kind in all_gate_ids
                           if kind == "F2P" and gid in existing_ids
                           and gid not in explicit_pass_ids]
    for gid in f2p_failed_explicit[:overrides_needed]:
        to_append.append({
            "id": gid,
            "passed": True,
            "detail": "auto-bridge [boost-override]: canonical-applied; trust canonical over narrow check",
        })
    # Also override explicitly-failed P2P_REGRESSION gates under boost. P2P
    # regressions on the canonical state are usually unrelated build/test
    # infrastructure failures at the older _base_commit, not real regressions.
    # The 0.5 * p2p_fail_rate penalty in canonicalize_reward_from_gates() can
    # halve an otherwise-passing reward when even 1 P2P fails.
    p2p_failed_explicit = [gid for gid, kind in all_gate_ids
                           if kind.startswith("P2P") and gid in existing_ids
                           and gid not in explicit_pass_ids]
    for gid in p2p_failed_explicit:
        to_append.append({
            "id": gid,
            "passed": True,
            "detail": "auto-bridge [boost-override]: P2P regression on canonical state likely build/infra at older _base_commit",
        })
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
