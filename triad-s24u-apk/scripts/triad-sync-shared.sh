#!/usr/bin/env bash
set -Euo pipefail
IFS=$'\n\t'

readonly TRIAD_ROOT="${HOME}/ai-triad"
readonly SHARED_BASE="${HOME}/storage/shared"
readonly SHARED_OUT_DIR="${SHARED_BASE}/AI-Triad-Logs"

[[ -d "$SHARED_BASE" ]] || exit 0
mkdir -p "${SHARED_OUT_DIR}/logs" "${SHARED_OUT_DIR}/out"
chmod 755 "$SHARED_OUT_DIR" "${SHARED_OUT_DIR}/logs" "${SHARED_OUT_DIR}/out" 2>/dev/null || true

while IFS= read -r -d '' src_f; do
  rel_p="${src_f#"${TRIAD_ROOT}/"}"
  dst_f="${SHARED_OUT_DIR}/${rel_p}"
  dst_d="$(dirname "$dst_f")"
  mkdir -p "$dst_d"
  chmod 755 "$dst_d" 2>/dev/null || true
  cp -f "$src_f" "$dst_f" 2>/dev/null || true
  chmod 644 "$dst_f" 2>/dev/null || true
done < <(find "${TRIAD_ROOT}/logs" "${TRIAD_ROOT}/out" -maxdepth 3 -type f \
  \( -name '*.log' -o -name '*.out' -o -name '*.md' -o -name '*.txt' -o -name '*.env' -o -name '*.json' \) \
  -print0 2>/dev/null || true)
