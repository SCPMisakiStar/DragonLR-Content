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

### Infinite World mods

Lua mods for DragonLR that dress the fight in the style of Dragon Ball Z: Infinite World. Install target: `gamedata/mods/Extra/<Folder>/`. They only draw and move the camera of the view; they do not change the fight.

- `mods/InfiniteWorldHUD/` — combat HUD (3.0.4). Needs the game's `hud.hide_game`, `switch_gauge` and fighter data of the current engine.
- `mods/InfiniteWorldAnnouncements/` — technique announcement (1.9). Needs `move_id`, `move_seq`, `form_name` and `hud.hide_game("technique")`.
- `mods/Camera2D/` — 2D side camera (1.8). Needs `bt3.split_screen`, `height`, `action_id` and `cam.obstacle`.

An engine without those fields loads the mod but it does not work as intended; the launcher build that offers them includes them.
