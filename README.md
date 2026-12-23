# DragonLR Content

Central repository for downloadable content distributed by the DragonLR Launcher.

## Content layout

- `mods/<ModName>/` — current mod packages and manifests
- `mods/<ModName>/versions/<version>/` — immutable snapshots of previously published mod versions
- `assets/<PackageName>/` — shared assets
- `audio/<PackageName>/` — optional audio packs
- `textures/<PackageName>/` — texture packs
- `extensions/<PackageName>/` — extensions and integrations

## Catalog

`catalog.json` lists the packages the launcher offers under Extras (folder, title, description). A package listed there only needs
its `mods/<Folder>/manifest.json`; the launcher reads it, downloads every file and checks its size and Git blob SHA-1.

## Published packages

### DragonEnvironment

- Manifest: [mods/DragonEnvironment/manifest.json](mods/DragonEnvironment/manifest.json)
- Current version: 0.3.3
- Previous version archive: [0.3.2](mods/DragonEnvironment/versions/0.3.2/)
- Install target: `gamedata/mods/Extra/DragonEnvironment/`

Version folders are immutable snapshots. The current manifest lists each downloadable package-relative file, byte size, and Git blob SHA-1. Keep paths and hashes synchronized when publishing updates.

Version 0.3.3 removes Rain as a standalone weather state, retains rain ambience, thunder and lightning within Storm, and removes the non-working ground ripple sprite and its setting.

Only distribute content for which the project has the necessary redistribution rights.

Package imports are integrity-checked against the published manifest before assets are committed.

### Infinite World HUD

`mods/InfiniteWorldHUD/` (4.2.2): combat HUD in the style of Dragon Ball Z: Infinite World, drawn over the picture (four PNG layers, portrait, life with reserve, ki bars, reserve markers, team dock). Install target: `gamedata/mods/Extra/InfiniteWorldHUD/`. It only draws; it does not change the fight. Uses the engine's `hud.hide_game`, fighter data and `bt3.audio`; `explosion.wav` is the sound of the frame explosion (setting `boom`).
