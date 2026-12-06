# Serpantinum Wallpaper Engine Plugin

Search the global Wallpaper Engine Steam Workshop from Serpantinum's wallpaper picker, sorted by downloads.

Clicking a result opens the item in Steam once. Press **Subscribe**. The plugin waits for the download, copies the preview into your wallpaper folder, and applies the scene with `linux-wallpaperengine`.

## Requires

- Serpantinum 2.7.2
- Wallpaper Engine on Steam (appid `431960`)
- `linux-wallpaperengine` (AUR: `linux-wallpaperengine-git`)
- Steam running

## Install

```bash
git clone https://github.com/enderrust/WallpaperEngine-Plugin.git
cd WallpaperEngine-Plugin
./install.sh
serpantinum restart
```

The installer patches the current Serpantinum version, backs up touched files as `*.bak-we-<timestamp>`, and sets the provider to Wallpaper Engine.

## Use

Super+Space, type a query, click a result. First click for an item opens Steam. Press Subscribe once.

Re-run `./install.sh` after a Serpantinum update.

## Test

```bash
python3 ~/.local/share/serpantinum/current/src/scripts/wallpaper/get_wallpaperengine_links.py --self-test
```

## Files

- `src/get_wallpaperengine_links.py` - Workshop HTML/SSR parser
- `src/wallpaperengine_apply.sh` - download wait, categorize, apply
- `patches/` - Serpantinum 2.7.2 integration patches
