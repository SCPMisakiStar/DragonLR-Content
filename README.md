# DragonLR Content

Central repository for downloadable content distributed by the DragonLR Launcher.

## Content layout

- `mods/<ModName>/` — mod packages and manifests
- `assets/<PackageName>/` — shared assets
- `audio/<PackageName>/` — optional audio packs
- `textures/<PackageName>/` — texture packs
- `extensions/<PackageName>/` — extensions and integrations

## Published packages

### DragonEnvironment

- Manifest: [mods/DragonEnvironment/manifest.json](mods/DragonEnvironment/manifest.json)
- Version: 0.3.2
- Install target: `gamedata/mods/Extra/DragonEnvironment/`

The manifest lists each package-relative file, byte size, and Git blob SHA-1. Keep paths and hashes synchronized when publishing updates.

Only distribute content for which the project has the necessary redistribution rights.


Package imports are integrity-checked against the published manifest before assets are committed.
