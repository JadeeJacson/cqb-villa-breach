#!/usr/bin/env bash
# Durable outputs belong in /data, not /tmp. Does not install tools or push commits.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
GODOT_BIN=${GODOT_BIN:-/data/tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64}
OUTPUT=${VILLA_QA_OUTPUT:-/data/villa-qa-$(date -u +%Y%m%dT%H%M%SZ)}
ROUTES=false; RENDER=false
for arg in "$@"; do
    case "$arg" in
        --routes) ROUTES=true ;;
        --render) RENDER=true ;;
        *) echo "Usage: $0 [--routes] [--render]" >&2; exit 2 ;;
    esac
done
mkdir -p "$OUTPUT"
VERSION=$("$GODOT_BIN" --version)
printf '%s\n' "$VERSION" | tee "$OUTPUT/engine-version.txt"
[[ "$VERSION" == 4.7.2.stable.* ]] || { echo 'Require exact 4.7.2 stable engine' >&2; exit 2; }
run_test() {
    local name=$1 marker=$2 scene=$3; shift 3
    local rc=0
    timeout 300 "$GODOT_BIN" --path "$ROOT" --audio-driver Dummy "$@" "$scene" > "$OUTPUT/$name.log" 2>&1 || rc=$?
    if (( rc != 0 )) || grep -Eq 'SCRIPT ERROR:|^ERROR:|\[FAIL\]' "$OUTPUT/$name.log" || ! grep -Eq "^\[$marker\].*failed=0$" "$OUTPUT/$name.log"; then
        tail -30 "$OUTPUT/$name.log" >&2
        echo "FAILED $name (exit $rc; completion marker required)" >&2; exit 1
    fi
    grep -E "^\[$marker\]" "$OUTPUT/$name.log"
    # Do not suppress teardown warnings just because assertions passed.
    grep -E '^WARNING:|^ERROR:' "$OUTPUT/$name.log" || true
}
run_test practicals VILLA-PRACTICALS res://tests/villa_exterior/verify_villa_practicals.tscn --headless --fixed-fps 60
run_test preview EXTERIOR-PREVIEW res://tests/villa_exterior/verify_exterior_preview.tscn --headless --fixed-fps 60
run_test quality VISUAL-QUALITY res://tests/villa_round1/verify_visual_quality.tscn --headless --fixed-fps 60
if $ROUTES; then
    run_test exterior EXTERIOR-FURNITURE res://tests/villa_exterior/verify_exterior_furniture.tscn --headless --fixed-fps 60 --max-fps 120
fi
if $RENDER; then
    # Caller supplies an actual display, e.g. Xvfb :99, and Vulkan-capable drivers.
    : "${DISPLAY:?Set DISPLAY to a working X server before --render}"
    export VILLA_PRACTICAL_CAPTURE="$OUTPUT/captures"
    run_test rendered VILLA-PRACTICALS res://tests/villa_exterior/verify_villa_practicals.tscn --display-driver x11 --rendering-method forward_plus --resolution 960x540
fi
echo "Logs: $OUTPUT"
echo 'Dummy audio; no listening/AI/combat/mission/FPS acceptance. Read images manually.'
