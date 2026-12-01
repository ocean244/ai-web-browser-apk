#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

readonly UI_SCRIPT_TRIAD="${HOME}/triad-s24u.sh"
readonly UI_SCRIPT_DIAG="${HOME}/triad-diag.sh"
readonly UI_BASE_DIR="${HOME}/ai-triad"
readonly UI_LOGS_DIR="${UI_BASE_DIR}/logs"
readonly UI_OUT_DIR="${UI_BASE_DIR}/out"
readonly UI_BIND_HOST="127.0.0.1"
readonly UI_BIND_PORT="8088"
readonly UI_EVENT_LOG="${UI_LOGS_DIR}/triad_ui.log"
readonly UI_FINAL_MD="${UI_OUT_DIR}/latest_final.md"
readonly UI_SUMMARY_MD="${UI_OUT_DIR}/summary.md"
readonly UI_LIVE_JSON="${UI_OUT_DIR}/live_status.json"
readonly UI_CTX_STREAM_MD="${UI_OUT_DIR}/context_stream.md"

mkdir -p "$UI_LOGS_DIR" "$UI_OUT_DIR"
chmod 755 "$UI_LOGS_DIR" "$UI_OUT_DIR" 2>/dev/null || true

free_port_8088() {
  python3 - << 'PORT_PY' || true
import os, pathlib, signal

target_hex = f"{8088:04X}"
pids = set()
for tcp_p in ("/proc/net/tcp", "/proc/net/tcp6"):
    p = pathlib.Path(tcp_p)
    if not p.exists():
        continue
    for line in p.read_text(encoding="utf-8", errors="replace").splitlines()[1:]:
        parts = line.split()
        if len(parts) < 10:
            continue
        local_addr = parts[1]
        if local_addr.endswith(":" + target_hex):
            inode = parts[9]
            if inode == "0":
                continue
            sock_tag = f"socket:[{inode}]"
            for proc_d in pathlib.Path("/proc").iterdir():
                if not proc_d.name.isdigit():
                    continue
                pid = int(proc_d.name)
                if pid == os.getpid():
                    continue
                fd_d = proc_d / "fd"
                try:
                    for fd in fd_d.iterdir():
                        try:
                            if os.readlink(fd) == sock_tag:
                                pids.add(pid)
                        except OSError:
                            pass
                except OSError:
                    pass

for pid in pids:
    try:
        os.kill(pid, signal.SIGKILL)
    except OSError:
        pass
PORT_PY
  sleep 0.2
}

pre_purge_ram() {
  "$UI_SCRIPT_TRIAD" clean >> "$UI_EVENT_LOG" 2>&1 || true
}

sync_files() {
  if [[ -x "${HOME}/triad-sync-shared.sh" ]]; then
    "${HOME}/triad-sync-shared.sh" >> "${UI_LOGS_DIR}/sync_shared.out" 2>&1 || true
  fi
}

run_ask_to_file() {
  local prompt="$1" rounds="${2:-3}" ctx="${3:-2048}"
  local ts run_log
  pkill -9 -f "triad-s24u\.sh|llama-server|llama-cli" 2>/dev/null || true
  rm -rf "${UI_BASE_DIR}/run/triad.lock" "${UI_BASE_DIR}/run/active-server.pid" 2>/dev/null || true
  pre_purge_ram
  ts="$(date '+%Y%m%d_%H%M%S')"
  run_log="${UI_LOGS_DIR}/ask_${ts}.log"
  printf '[%s] ASK rounds=%s ctx=%s prompt=%s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$rounds" "$ctx" "$prompt" >> "$UI_EVENT_LOG"
  TRIAD_CTX="$ctx" "$UI_SCRIPT_TRIAD" run --rounds "$rounds" "$prompt" > "$run_log" 2>&1 || true
  [[ -x "$UI_SCRIPT_DIAG" ]] && "$UI_SCRIPT_DIAG" > "${UI_LOGS_DIR}/diag_run.out" 2>&1 || true
  sync_files
  printf '%s\n' "$run_log"
}

cli_interface() {
  local rounds="${1:-3}" ctx="${2:-2048}" line block rlog
  pre_purge_ram
  printf '=== OKNO 3 MODELI (LOKAL-AI) | ctx=%s | rundy=%s | wpisz "exit" aby wyjść ===\n' "$ctx" "$rounds"
  printf 'Komendy: /status (diagnostyka do pliku), ::BEGIN ... ::END (wielolinijkowe zapytanie), exit\n'
  while IFS= read -r -p "LOKAL-AI> " line; do
    case "$line" in
      "") continue ;;
      "exit"|"quit"|"/exit"|"/quit")
        sync_files
        break
        ;;
      "/status")
        "$UI_SCRIPT_TRIAD" status > "${UI_LOGS_DIR}/status.out" 2>&1 || true
        [[ -x "$UI_SCRIPT_DIAG" ]] && "$UI_SCRIPT_DIAG" > "${UI_LOGS_DIR}/diag_run.out" 2>&1 || true
        sync_files
        printf '[INFO] Zapisano status.out i diag.out do %s/\n' "$UI_LOGS_DIR"
        continue
        ;;
    esac
    if [[ "$line" == "::BEGIN" ]]; then
      block=""
      while IFS= read -r -p "... " line; do
        [[ "$line" == "::END" ]] && break
        block+="${line}"$'\n'
      done
      rlog="$(run_ask_to_file "$block" "$rounds" "$ctx")"
    else
      rlog="$(run_ask_to_file "$line" "$rounds" "$ctx")"
    fi
    printf '[INFO] Log rundy: %s\n' "$rlog"
    if [[ -f "$UI_LIVE_JSON" ]]; then
      printf '[LIVE] '
      cat "$UI_LIVE_JSON"
    fi
    if [[ -f "$UI_CTX_STREAM_MD" ]]; then
      printf '\n--- OKNO KONTEKSTOWE (%s) ---\n' "$UI_CTX_STREAM_MD"
      cat "$UI_CTX_STREAM_MD"
    fi
    if [[ -f "$UI_FINAL_MD" ]]; then
      printf '\n--- OSTATECZNA ODPOWIEDŹ (%s) ---\n' "$UI_FINAL_MD"
      cat "$UI_FINAL_MD"
      printf '\n--- KONIEC ---\n'
    else
      printf '[WARN] Brak %s — sprawdź %s oraz %s\n' "$UI_FINAL_MD" "$rlog" "$UI_SUMMARY_MD"
    fi
  done
}

web_interface() {
  local rounds="${1:-3}" ctx="${2:-2048}"
  free_port_8088
  pre_purge_ram
  SRV_BASE_DIR="$UI_BASE_DIR" SRV_TRIAD_SH="$UI_SCRIPT_TRIAD" SRV_DIAG_SH="$UI_SCRIPT_DIAG" SRV_SYNC_SH="${HOME}/triad-sync-shared.sh" SRV_HOST="$UI_BIND_HOST" SRV_PORT="$UI_BIND_PORT" SRV_ROUNDS="$rounds" SRV_CTX="$ctx" python3 - << 'WEB_PY' >> "$UI_EVENT_LOG" 2>&1
import datetime, http.server, json, os, pathlib, subprocess, urllib.parse

host = os.environ["SRV_HOST"]
port = int(os.environ["SRV_PORT"])
base_dir = pathlib.Path(os.environ["SRV_BASE_DIR"])
triad_sh = os.environ["SRV_TRIAD_SH"]
diag_sh = os.environ["SRV_DIAG_SH"]
sync_sh = os.environ["SRV_SYNC_SH"]
def_rounds = int(os.environ["SRV_ROUNDS"])
def_ctx = int(os.environ["SRV_CTX"])

HTML_PAGE = """<!doctype html>
<html lang="pl">
<head>
<meta charset="utf-8">
<title>WEB UI DO OBSŁUGI TRIADY</title>
<style>
body { font-family: monospace; background: #111; color: #eee; max-width: 980px; margin: 20px auto; padding: 0 14px; }
textarea { width: 100%; height: 120px; background: #1c1c1c; color: #fff; border: 1px solid #444; padding: 10px; font-family: monospace; }
button, input { background: #222; color: #fff; border: 1px solid #555; padding: 8px 12px; font-family: monospace; margin-top: 8px; }
button { background: #1e4d2b; cursor: pointer; }
pre { background: #181818; border: 1px solid #333; padding: 12px; white-space: pre-wrap; max-height: 460px; overflow-y: auto; }
.row { display: flex; gap: 12px; flex-wrap: wrap; align-items: center; }
.livebox { background: #16221b; border: 1px solid #2e6f40; padding: 10px; margin-top: 10px; }
.modelsbar { background: #151922; border: 1px solid #2c4268; padding: 10px; margin-top: 10px; }
</style>
</head>
<body>
<h2>WEB UI DO OBSŁUGI TRIADY (127.0.0.1:8088)</h2>
<div class="row">
  <label>Rundy: <input id="rounds" type="number" min="1" max="6" value="__ROUNDS__"></label>
  <label>Kontekst (ctx): <input id="ctx" type="number" min="1024" max="32768" step="512" value="__CTX__"></label>
  <button onclick="refreshState()">Odśwież status i odpowiedź</button>
</div>
<div class="modelsbar">
  <b>Wektor:</b> ZAPYTANIE -&gt; MODEL 1 GENERUJE (PRZEKAZUJE) -&gt; MODEL 2 GENERUJE (PRZEKAZUJE) -&gt; MODEL 3 GENERUJE (PRZEKAZUJE) -&gt; OSTATECZNA ODPOWIEDŹ | 0% cenzura, 0% blokady, 0% bezpieczniki
</div>
<div class="livebox" id="liveBox">Etap na żywo: ładowanie...</div>
<textarea id="prompt" placeholder="Wpisz zapytanie do pętli 3 modeli..."></textarea><br>
<button id="sendBtn" onclick="sendPrompt()">Wyślij zapytanie</button>
<span id="statusTxt"></span>
<h3>OKNO KONTEKSTOWE — efekty modeli, przekazania i wyniki (context_stream.md)</h3>
<pre id="contextBox">Ładowanie...</pre>
<h3>OSTATECZNA ODPOWIEDŹ (latest_final.md)</h3>
<pre id="answerBox">Ładowanie...</pre>
<h3>Diagnostyka i raport (summary.md)</h3>
<pre id="summaryBox">Ładowanie...</pre>
<script>
let pollTimer = null;
async function refreshState() {
  const r = await fetch('/api/state');
  const d = await r.json();
  const lv = d.live || {};
  document.getElementById('liveBox').textContent =
    'Stan: ' + (lv.state || '-') +
    ' | Aktualnie pracujący model: ' + (lv.active_model || '-') +
    ' | Runda: ' + (lv.round || '-') +
    ' | Etap: ' + (lv.stage || '-') +
    ' | Konsensus: ' + (lv.consensus || '-') +
    (lv.detail ? ' | ' + lv.detail : '');
  document.getElementById('contextBox').textContent = d.context_stream || '(oczekiwanie na pracę modeli...)';
  document.getElementById('answerBox').textContent = d.answer || '(brak)';
  document.getElementById('summaryBox').textContent = d.summary || '(brak)';
}
async function sendPrompt() {
  const prompt = document.getElementById('prompt').value.trim();
  if (!prompt) return;
  const rounds = parseInt(document.getElementById('rounds').value || '__ROUNDS__', 10);
  const ctx = parseInt(document.getElementById('ctx').value || '__CTX__', 10);
  const btn = document.getElementById('sendBtn');
  const st = document.getElementById('statusTxt');
  btn.disabled = true;
  st.textContent = ' Przetwarzanie w pętli 3 modeli...';
  pollTimer = setInterval(refreshState, 1200);
  try {
    const res = await fetch('/api/ask', {
      method: 'POST',
      headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({prompt, rounds, ctx})
    });
    const out = await res.json();
    st.textContent = ' Zakończono (' + (out.run_log || '') + ')';
    await refreshState();
  } catch (e) {
    st.textContent = ' Błąd: ' + e;
  } finally {
    if (pollTimer) { clearInterval(pollTimer); pollTimer = null; }
    btn.disabled = false;
  }
}
refreshState();
setInterval(refreshState, 2500);
</script>
</body>
</html>
""".replace("__ROUNDS__", str(def_rounds)).replace("__CTX__", str(def_ctx))

class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _send_json(self, code, payload):
        raw = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        path = urllib.parse.urlparse(self.path).path
        if path == "/api/state":
            ans_p = base_dir / "out" / "latest_final.md"
            sum_p = base_dir / "out" / "summary.md"
            live_p = base_dir / "out" / "live_status.json"
            cs_p = base_dir / "out" / "context_stream.md"
            live_obj = {}
            if live_p.exists():
                try:
                    live_obj = json.loads(live_p.read_text(encoding="utf-8", errors="replace"))
                except Exception:
                    live_obj = {}
            self._send_json(200, {
                "live": live_obj,
                "context_stream": cs_p.read_text(encoding="utf-8", errors="replace") if cs_p.exists() else "",
                "answer": ans_p.read_text(encoding="utf-8", errors="replace") if ans_p.exists() else "",
                "summary": sum_p.read_text(encoding="utf-8", errors="replace") if sum_p.exists() else "",
            })
            return
        raw = HTML_PAGE.encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0") or "0")
        body = self.rfile.read(length).decode("utf-8", errors="replace") if length > 0 else "{}"
        data = json.loads(body or "{}")
        prompt = (data.get("prompt") or "").strip()
        rounds = max(1, min(6, int(data.get("rounds") or def_rounds)))
        ctx = max(1024, min(32768, int(data.get("ctx") or def_ctx)))
        if not prompt:
            self._send_json(400, {"error": "empty prompt"})
            return
        subprocess.run(["pkill", "-9", "-f", "triad-s24u\\.sh|llama-server|llama-cli"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        lock_p = base_dir / "run" / "triad.lock"
        if lock_p.exists():
            subprocess.run(["rm", "-rf", str(lock_p)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        subprocess.run([triad_sh, "clean"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        log_dir = base_dir / "logs"
        log_dir.mkdir(parents=True, exist_ok=True)
        ts = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
        rlog = str(log_dir / f"web_ask_{ts}.log")
        env = os.environ.copy()
        env["TRIAD_CTX"] = str(ctx)
        with open(rlog, "w", encoding="utf-8") as lf:
            subprocess.run([triad_sh, "run", "--rounds", str(rounds), prompt], stdout=lf, stderr=subprocess.STDOUT, env=env, check=False)
        if os.path.exists(diag_sh):
            with open(str(log_dir / "diag_run.out"), "w", encoding="utf-8") as df:
                subprocess.run([diag_sh], stdout=df, stderr=subprocess.STDOUT, check=False)
        if os.path.exists(sync_sh):
            subprocess.run([sync_sh], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        self._send_json(200, {"ok": True, "run_log": rlog})

class ReuseTCPServer(http.server.ThreadingHTTPServer):
    allow_reuse_address = True

try:
    ReuseTCPServer((host, port), Handler).serve_forever()
except Exception as exc:
    pathlib.Path(os.environ["SRV_BASE_DIR"], "logs", "web_ui.log").write_text(f"WEB_ERR: {exc}\n", encoding="utf-8")
    raise
WEB_PY
}

case "${1:-web}" in
  web)
    web_interface "${2:-3}" "${3:-2048}"
    ;;
  cli)
    cli_interface "${2:-3}" "${3:-2048}"
    ;;
  both)
    web_interface "${2:-3}" "${3:-2048}" &
    sleep 1
    cli_interface "${2:-3}" "${3:-2048}"
    ;;
  *)
    printf 'Użycie: %s [web|cli|both] [rundy=3] [ctx=2048]\n' "$0" >&2
    exit 2
    ;;
esac
