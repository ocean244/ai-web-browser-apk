#!/usr/bin/env bash
set -Euo pipefail
IFS=$'\n\t'

mkdir -p "${HOME}/ai-triad/logs" "${HOME}/ai-triad/out"
chmod 755 "${HOME}/triad-s24u.sh" "${HOME}/triad-ui.sh" "${HOME}/triad-sync-shared.sh"
bash -n "${HOME}/triad-s24u.sh" && bash -n "${HOME}/triad-ui.sh" && bash -n "${HOME}/triad-sync-shared.sh"

TRIAD_CTX="${TRIAD_CTX:-2048}" "${HOME}/triad-s24u.sh" init > "${HOME}/ai-triad/logs/init_2048.out" 2>&1 || true
"${HOME}/triad-s24u.sh" status > "${HOME}/ai-triad/logs/status_2048.out" 2>&1 || true
"${HOME}/triad-sync-shared.sh" >> "${HOME}/ai-triad/logs/sync_shared.out" 2>&1 || true
chmod 644 "${HOME}/ai-triad/logs/init_2048.out" "${HOME}/ai-triad/logs/status_2048.out" "${HOME}/ai-triad/out/summary.md" "${HOME}/ai-triad/out/live_status.json" 2>/dev/null || true

nohup "${HOME}/triad-ui.sh" web 3 2048 >> "${HOME}/ai-triad/logs/web_ui.log" 2>&1 < /dev/null &
sleep 1
exec "${HOME}/triad-ui.sh" cli 3 2048
