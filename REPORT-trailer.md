# vise-trailer one-folder migration report

Branch: `feature/one-folder-package`
Scope: mod package only. No game layer, no VISE core layer touched.

## Result

The mod is now exactly one directory:

```
packages/vise_trailer/
  vise.mod.json
  scripts/
    main.luau
    lib/
      core.luau
  assets/
    icon.png
    splash.png
    bg.png
  plugins/
    vise-trailer-cash.asi        (build output, git-ignored)
```

`packages/vise_trailer/vise.mod.json`:

```json
{
  "schema": "vise.mod.v1",
  "id": "vise_trailer",
  "name": "Trailer Hoes",
  "version": "0.4.4",
  "entry": "scripts/main.luau",
  "plugins": ["plugins/vise-trailer-cash.asi"],
  "load_order": 0
}
```

The package id `vise_trailer` keeps the storage key unchanged: `scripts/.data/vise_trailer.json`
(`STORE_KEY = "save"`, entry is now `main.luau`, so the runtime package id must supply the stem).

## Path mapping

| Before | After |
|---|---|
| `scripts/vise_trailer.luau` | `packages/vise_trailer/scripts/main.luau` |
| `scripts/lib/vise_trailer_core.luau` | `packages/vise_trailer/scripts/lib/core.luau` |
| `scripts/lib/vise_trailer_icon.png` | `packages/vise_trailer/assets/icon.png` |
| `scripts/lib/vise_trailer_splash.png` | `packages/vise_trailer/assets/splash.png` |
| `scripts/lib/vise_trailer_bg.png` | `packages/vise_trailer/assets/bg.png` |
| `plugin/build/vise-trailer-cash.asi` | `packages/vise_trailer/plugins/vise-trailer-cash.asi` |
| `bin/scripts/vise_trailer.luau` | `bin/packages/vise_trailer/` (one folder) |
| `bin/plugins/vise-trailer-cash.asi` | `bin/packages/vise_trailer/plugins/vise-trailer-cash.asi` |

Shared VISE modules stay where VISE ships them: `scripts/lib/list_menu_helpers.luau`,
`ui_kit_draw.luau`, `ui_kit_font.luau`, `ui_kit_atlas.png`. They are still required bare
(`require("list_menu_helpers")`, `require("ui_kit_draw")`).

## Files changed

- Moved (git rename) the five mod files into `packages/vise_trailer/`.
- Added `packages/vise_trailer/vise.mod.json`.
- `packages/vise_trailer/scripts/main.luau`
  - `require("vise_trailer_core")` -> `require("@/core")`
  - `picture_load("lib/vise_trailer_icon.png", "vise_trailer_icon")` -> `"@/assets/icon.png"`
  - `Draw.picture("lib/vise_trailer_splash.png", ...)` -> `"@/assets/splash.png"`
  - `Draw.picture("lib/vise_trailer_bg.png", ...)` -> `"@/assets/bg.png"`
  - comments updated to the package paths; picture keys (`vise_trailer_icon`, `vise_trailer_splash`,
    `vise_trailer_bg`) unchanged and already package-prefixed.
- `packages/vise_trailer/scripts/lib/core.luau`: header only (file name and entry name).
- `tests/core_test.luau`: `require("@/core")`.
- `tests/flow_test.luau`: package paths for the entry/core, `@/` resolution in the fake `require`,
  expected picture paths `@/assets/*.png`.
- `tests/luau_runner.cpp`: `--package <dir>` argument; `require("@/name")` ->
  `<dir>/scripts/lib/<name>.luau`; `/` and `\` both accepted so the same tests run on Windows and Linux.
- `tests/run-tests.cmd`: passes `--package "packages\vise_trailer" "tests\lib"`.
- `plugin/build.cmd`: builds to `..\packages\vise_trailer\plugins\vise-trailer-cash.asi`, creates the
  folder, message updated.
- `tools/make_icon.ps1`: default output path comment updated.
- `.gitignore`: ignores the plugin build output `packages/vise_trailer/plugins/*.asi`.
- `README.md`, `README.de.md`: install, update, uninstall and file listing now describe one folder;
  migration says to delete the old flat files so nothing loads twice. No two-folder fallback.

## Tests

Luau was compiled from `third_party/luau` with g++ 13.3 on Linux and the offline runner was built
against the changed `tests/luau_runner.cpp`:

```
/tmp/vt-luau/luau_runner tests/core_test.luau --package packages/vise_trailer tests/lib
core: 594 passed, 0 failed

/tmp/vt-luau/luau_runner tests/flow_test.luau --package packages/vise_trailer tests/lib
flow: 234 passed, 0 failed
```

`flow_test` loads `packages/vise_trailer/scripts/main.luau`, resolves `@/core` to
`packages/vise_trailer/scripts/lib/core.luau`, and asserts the `@/assets/*.png` paths, so the new
layout is exercised, not just parsed.

Manifest JSON was parsed and checked against the spec fields (`schema`, `id`, `entry`, `plugins`).

## Remaining build steps (Windows)

1. Build the native plugin on Windows: `plugin\build.cmd` -> `packages\vise_trailer\plugins\vise-trailer-cash.asi`.
   Not built here: the `.asi` target is MSVC/Windows only.
2. Run the full Windows test command `tests\run-tests.cmd` (it builds Luau and the runner with MSVC);
   the Linux run above uses the same sources and arguments.
3. Package `packages\vise_trailer\` (including the built `.asi`) into the release zip as `bin\packages\vise_trailer\`.
   The `.asi` is git-ignored, so the release step must build it first.
