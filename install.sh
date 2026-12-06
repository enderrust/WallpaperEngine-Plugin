#!/usr/bin/env bash
# Install the Wallpaper Engine provider into a Serpantinum source tree.
# Usage: ./install.sh [serpantinum-current-dir]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CURRENT="${1:-$HOME/.local/share/serpantinum/current}"
ROOT="$CURRENT"
SRC="$ROOT/src"
STAMP="$(date +%Y%m%d-%H%M%S)"

if [[ ! -d "$SRC/scripts/wallpaper" || ! -d "$SRC/quickshell/wallpaper" ]]; then
    echo "not a Serpantinum source tree: $SRC" >&2
    exit 1
fi

backup() {
    [[ -f "$1" ]] && cp -a "$1" "$1.bak-we-$STAMP"
}

for file in \
    "$SRC/scripts/wallpaper/search_worker.py" \
    "$SRC/quickshell/wallpaper/WallpaperPicker.qml" \
    "$SRC/quickshell/guide/wallpaper/WallpaperSearchProviderRow.qml" \
    "$SRC/assets/languages/en.json"
do
    backup "$file"
    [[ -e "$file" ]] && chmod u+w "$file"
done

install -m 755 "$HERE/src/get_wallpaperengine_links.py" "$SRC/scripts/wallpaper/get_wallpaperengine_links.py"
install -m 755 "$HERE/src/wallpaperengine_apply.sh" "$SRC/scripts/wallpaper/wallpaperengine_apply.sh"

cd "$ROOT"
for patch in search_worker WallpaperPicker WallpaperSearchProviderRow; do
    file="$HERE/patches/$patch.patch"
    if patch -p1 --dry-run --forward --batch < "$file" >/dev/null 2>&1; then
        patch -p1 --forward --batch < "$file" >/dev/null
        echo "patched: $patch"
    else
        echo "skipped (already applied or version mismatch): $patch"
    fi
done

python3 - "$SRC/assets/languages/en.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
data = json.loads(p.read_text())
node = data["guide"]["theme"]["wallpaper"]["search_provider"]
node["desc"] = "Wallpaper Engine Steam Workshop, or an online image search"
node["wallpaperengine"] = "Wallpaper Engine (Workshop)"
p.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
PY

serpantinum config set wallpaperSearchProvider wallpaperengine >/dev/null 2>&1 || true

echo
echo "Installed into: $SRC"
echo "Restart the shell: serpantinum restart"
echo "Test the parser:    python3 $SRC/scripts/wallpaper/get_wallpaperengine_links.py --self-test"
