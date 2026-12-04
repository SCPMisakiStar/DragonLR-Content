# DragonLR Content

Central repository for downloadable content distributed by the DragonLR Launcher.

## Content layout

- `mods/<ModName>/` — current mod packages and manifests
- `mods/<ModName>/versions/<version>/` — immutable snapshots of previously published mod versions
- `assets/<PackageName>/` — shared assets
- `audio/<PackageName>/` — optional audio packs
- `textures/<PackageName>/` — texture packs
- `extensions/<PackageName>/` — extensions and integrations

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
