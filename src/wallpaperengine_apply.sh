#!/usr/bin/env bash
# $1 workshop id, $2 monitors (comma separated or "all"), $3 thumbnail, $4 title, $5 stop file
set -u
WE_ID="${1:-}"
SCREENS="${2:-all}"
THUMB="${3:-}"
TITLE="${4:-Wallpaper Engine wallpaper}"
STOP_FILE="${5:-}"
if ! [[ "$WE_ID" =~ ^[0-9]+$ ]]; then
    echo "invalid workshop id: $WE_ID" >&2
    exit 2
fi
notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Serpantinum" "Wallpaper Engine" "$1" >/dev/null 2>&1 || true
    fi
}
STEAM_ROOT="${STEAM_ROOT:-$HOME/.steam/steam}"
PROJECT_JSON="$STEAM_ROOT/steamapps/workshop/content/431960/$WE_ID/project.json"
SETTINGS="$HOME/.config/serpantinum/settings.json"
WALLPAPER_DIR="$(python3 - "$SETTINGS" <<'PY' 2>/dev/null
import json, sys
try:
    with open(sys.argv[1], "r", encoding="utf-8") as fh:
        print(json.load(fh).get("wallpaperDir") or "")
except Exception:
    pass
PY
)"
WALLPAPER_DIR="${WALLPAPER_DIR:-$HOME/Pictures/Wallpapers}"
mkdir -p "$WALLPAPER_DIR" 2>/dev/null || true
PREVIEW_DEST=""
if [[ -n "$THUMB" && -f "$THUMB" ]]; then
    EXT="$(python3 - "$THUMB" <<'PY' 2>/dev/null
import sys
with open(sys.argv[1], "rb") as fh:
    head = fh.read(16)
if head.startswith(b"\xff\xd8\xff"):
    print("jpg")
elif head.startswith(b"\x89PNG\r\n\x1a\n"):
    print("png")
elif head[:4] == b"RIFF" and head[8:12] == b"WEBP":
    print("webp")
elif head.startswith(b"GIF8"):
    print("gif")
else:
    print("jpg")
PY
)"
    PREVIEW_DEST="$WALLPAPER_DIR/WE_${WE_ID}.${EXT:-jpg}"
    cp -f "$THUMB" "$PREVIEW_DEST" 2>/dev/null || PREVIEW_DEST=""
fi
declare -a MONITORS=()
if [[ -z "$SCREENS" || "$SCREENS" == "all" ]]; then
    while IFS= read -r monitor; do
        [[ -n "$monitor" ]] && MONITORS+=("$monitor")
    done < <(hyprctl monitors -j 2>/dev/null | python3 -c '
import json, sys
try:
    for monitor in json.load(sys.stdin):
        if monitor.get("name"):
            print(monitor["name"])
except Exception:
    pass
')
else
    IFS=',' read -r -a raw_monitors <<< "$SCREENS"
    for monitor in "${raw_monitors[@]}"; do
        monitor="${monitor//[[:space:]]/}"
        [[ -n "$monitor" ]] && MONITORS+=("$monitor")
    done
fi
if [[ ${#MONITORS[@]} -eq 0 ]]; then
    echo "no monitors resolved from: $SCREENS" >&2
    notify "Could not find a monitor to apply to."
    exit 3
fi
if [[ ! -f "$PROJECT_JSON" ]]; then
    notify "Press Subscribe in Steam to download: $TITLE"
    if command -v steam >/dev/null 2>&1; then
        setsid steam "steam://url/CommunityFilePage/$WE_ID" >/dev/null 2>&1 < /dev/null &
    else
        echo "steam command not found" >&2
        exit 4
    fi
    deadline=$((SECONDS + 900))
    while [[ ! -f "$PROJECT_JSON" && $SECONDS -lt $deadline ]]; do
        if [[ -n "$STOP_FILE" && ! -f "$STOP_FILE" ]]; then
            exit 8
        fi
        sleep 2
    done
    if [[ ! -f "$PROJECT_JSON" ]]; then
        notify "Timed out waiting for Steam to download: $TITLE"
        exit 5
    fi
    sleep 5
fi
if ! command -v linux-wallpaperengine >/dev/null 2>&1; then
    notify "linux-wallpaperengine is not installed."
    exit 6
fi
# shortcut: kills every linux-wallpaper instance, including a manually started one; upgrade to per-instance pid tracking if that matters.
pkill -x linux-wallpaper 2>/dev/null || true
sleep 0.4
ARGS=(--silent)
for monitor in "${MONITORS[@]}"; do
    ARGS+=(--screen-root "$monitor" --bg "$WE_ID")
done
setsid linux-wallpaperengine "${ARGS[@]}" >/tmp/linux-wallpaperengine.log 2>&1 < /dev/null &
sleep 1.5
if ! pgrep -x linux-wallpaper >/dev/null 2>&1; then
    notify "Wallpaper Engine could not start: $TITLE"
    exit 7
fi
LIB_DIR="$HOME/.local/state/serpantinum/wallpaperengine"
mkdir -p "$LIB_DIR" 2>/dev/null || true
LIB_FILE="$LIB_DIR/library.json"
flock "$LIB_FILE.lock" python3 - "$LIB_FILE" "$WE_ID" "$TITLE" "$PREVIEW_DEST" "$(IFS=,; echo "${MONITORS[*]}")" <<'PY' 2>/dev/null || true
import json, os, sys, time
path, item_id, title, preview, screens = sys.argv[1:6]
entries = []
try:
    with open(path, "r", encoding="utf-8") as fh:
        loaded = json.load(fh)
    if isinstance(loaded, list):
        entries = loaded
except Exception:
    pass
entry = {"id": item_id, "title": title, "preview": preview,
         "screens": [s for s in screens.split(",") if s], "appliedAt": int(time.time())}
entries = [e for e in entries if str((e or {}).get("id")) != item_id]
entries.insert(0, entry)
tmp = path + ".tmp." + str(os.getpid())
with open(tmp, "w", encoding="utf-8") as fh:
    json.dump(entries, fh, ensure_ascii=False, indent=2)
os.replace(tmp, path)
PY
notify "Applied: $TITLE"
exit 0
