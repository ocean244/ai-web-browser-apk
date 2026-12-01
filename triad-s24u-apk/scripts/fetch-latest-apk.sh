#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

readonly GH_USER="ocean244"
readonly GH_REPO="triad-s24u-apk"
readonly GH_TOKEN="${GH_TOKEN:-${GITHUB_TOKEN:-}}"
readonly DEST_DIR="${HOME}/storage/shared/Download/AI-Triad-APK"

mkdir -p "$DEST_DIR"
python3 - << 'DL_APK_PY'
import json, os, pathlib, urllib.request

user = os.environ.get("GH_USER", "ocean244")
repo = os.environ.get("GH_REPO", "triad-s24u-apk")
token = os.environ.get("GH_TOKEN", "")
dest = pathlib.Path(os.environ["DEST_DIR"])
dest.mkdir(parents=True, exist_ok=True)

headers = {"User-Agent": "triad-s24u-apk-fetcher/1.0", "Accept": "application/vnd.github+json"}
if token:
    headers["Authorization"] = f"Bearer {token}"

api_url = f"https://api.github.com/repos/{user}/{repo}/releases"
req = urllib.request.Request(api_url, headers=headers)
with urllib.request.urlopen(req, timeout=20) as resp:
    releases = json.loads(resp.read().decode("utf-8", errors="replace"))

downloaded = []
for rel in releases:
    for asset in rel.get("assets") or []:
        name = asset.get("name") or ""
        url = asset.get("browser_download_url") or ""
        if name.endswith(".apk") and url:
            out_p = dest / name
            areq = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(areq, timeout=120) as aresp:
                out_p.write_bytes(aresp.read())
            downloaded.append(str(out_p))

print("DOWNLOADED_APKS:", json.dumps(downloaded, ensure_ascii=False))
DL_APK_PY
ls -lh "$DEST_DIR"
