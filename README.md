# vise-trailer: Trailer Hoes

[Deutsch](README.de.md) · **English**

A phone app for GTA VI (1.0.2.1) as a **VISE** script. Buy trailers on your phone, have them delivered,
and keep them like your own cars: they stay where you park them, also after a restart. Each story save keeps
its own trailers.
Store your stash bags in them, like in a car's trunk.

- **Phone app "Trailer Hoes"**: choose its icon on the phone. (On a VISE before 0.5.0: **RB** while the
  phone is out, keyboard **Page Up**.)
  It is drawn into the phone's own display, in the look of its start screen.
- **Buy trailers**: 11 models, from the small trailer to the car carrier. They are delivered to you.
- **My trailers**: see where they are, have one brought to you, mark it on the GPS (a route to it, gone once you are there), or sell it back.
  A trailer already standing within 100 m of you is not delivered again (`redeliver_distance`).
- **Map icon**: your trailers show on the map as a pink car on dark violet.
- **Trailer storage**: stand behind your trailer and press **X**:
  - with a stash bag on your back and the trailer empty: **Stow bag**, at once, with the game's own trunk animation
  - otherwise **Storage 1/4** opens the list: take a bag (with its value) or stow yours; **B** goes back
  - how many bags each trailer holds is set per model (some hold none), see [Settings](#settings)
- **Trader**: a trailer dealer on the map who sells the same models in person.
- **Languages**: English, German, French, Spanish, Italian, Portuguese, Polish (follows the game). Trailer
  names come from the game itself where it has them.

Buying and selling uses the money on your Buckme account, all of it (selling pays back 80 %). A sale that
would take the account past its limit (the game's, it grows with the story) is refused: "account full".

## Requirements

- GTA VI **1.0.2.1**
- [VISE](https://github.com/letilav0/VISE) — the first build whose `vise-bundle.json`
  `features` list contains `"packages"` (0.5.0 does not; it ignores `packages/`). That bundle
  ships the Luau runtime (`plugins\vise-luau.asi`) and the UI kit (`scripts\lib\list_menu_helpers.luau`,
  `ui_kit_draw.luau`, `ui_kit_font.luau`, `ui_kit_atlas.png`). The phone icon, story saves and
  events need 0.5.0 or later; on 0.4.0 the app runs but cannot charge or pay back.
- For money: the plugin `packages\vise_trailer\plugins\vise-trailer-cash.asi` from the release zip. It books purchases
  and sales the way the game does, with the game's own money notice. Without it nothing is bought or sold.

## Install

The game must be closed: while it runs, the files are locked.

1. Install the first VISE build whose `vise-bundle.json` lists `"features": ["packages"]` as its own
   instructions say (0.5.0 does not). You now have a `bin\` folder with the runner `.exe`,
   `scripts\` and `plugins\`.
2. From the release zip `vise-trailer-<version>.zip`, copy the one folder `packages\vise_trailer\` into your
   VISE `bin\packages\` folder:

   ```
   bin\packages\vise_trailer\vise.mod.json
   bin\packages\vise_trailer\scripts\main.luau
   bin\packages\vise_trailer\scripts\lib\core.luau
   bin\packages\vise_trailer\assets\icon.png
   bin\packages\vise_trailer\assets\splash.png
   bin\packages\vise_trailer\assets\bg.png
   bin\packages\vise_trailer\plugins\vise-trailer-cash.asi
   ```

   The manifest (`vise.mod.json`) names the entry script and the plugin; nothing is copied loose into
   `scripts\` or `plugins\`.

3. Start the game through VISE. `vise.log` (next to the runner) should show:

   ```
   vise_trailer: 0.4.4 loaded, 0 trailers owned
   vise_trailer: story save load 0: 0 trailers
   ```

4. Take out your phone: the app icon "Trailer Hoes" is there and opens the app.

## Update

Close the game first.

1. If you changed settings at the top of `bin\packages\vise_trailer\scripts\main.luau`, note them down: the new
   file replaces them, and you put your values back in `SETTINGS` afterwards.
2. From the new release zip, copy `packages\vise_trailer\` over your VISE `bin\packages\vise_trailer\` folder and
   replace it (the whole one folder, plugin included).
3. Start the game through VISE. `vise.log` shows the new version (`vise_trailer: 0.4.4 loaded`).

Your trailers are kept: they live in your story saves (VISE 0.5.0) or in `bin\scripts\.data\vise_trailer.json`.
Do not delete the `.data` folder. The first start of 0.4.0 or later moves trailers from `.data` into the save
that is loaded, once.

Coming from 0.4.3: copy the package folder over. The old loose files can stay: the package wins, so
VISE ignores the flat `bin\scripts\vise_trailer.luau` (and logs it) and does not load a same-named flat
`bin\plugins\vise-trailer-cash.asi`. The other old files are unused; delete them for a clean folder. The
plugin is now inside the package (`packages\vise_trailer\plugins\vise-trailer-cash.asi`, 0.5.1). The app
0.4.4 and the plugin 0.5.1 only work together: with the old plugin nothing is bought or sold.

Coming from 0.3.x, also:

- Update VISE to a build whose `vise-bundle.json` lists `"features": ["packages"]` (0.5.0 does not). On
  0.4.0 the app runs but cannot buy or sell.
- Replace `packages\vise_trailer\plugins\vise-trailer-cash.asi`: 0.3.x booked on your cash, 0.4.x books on your bank account the
  way the game does.
- Since 0.4.3 every trailer costs ten times as much. Selling pays back 80 % of today's price.

## Uninstall

Delete the one folder `bin\packages\vise_trailer\`. The game ignores the small trailer list left in your saves.

## Settings

All settings are at the top of `packages\vise_trailer\scripts\main.luau`, in the `SETTINGS` table. Save the file and VISE
reloads the script while the game runs. A few you may want:

| Setting | What it does |
|---|---|
| `storage_spaces` | Bags each trailer model holds, e.g. `trailersmall = 2`, `trailercar = 0` (0 = no storage). The game gives every trailer 4; more than 4 is untested. |
| `trailer_storage` | `false` turns the trailer storage off. |
| `charge_money` | `false` makes trailers free. |
| `show_prices` | Prices in the shop list. |
| `marker`, `map_blip` | The marker over your trailers and their map icons. |
| `blip_custom`, `blip_sprite_color`, `blip_frame_color` | The map icon's own colours (`0xRRGGBB`); `blip_custom = false` keeps the game's blue car. |
| `route_color`, `route_done` | The GPS route's colour, and how near (metres) counts as arrived. |
| `redeliver_distance` | How far (metres) a trailer out in the world must be from you to be delivered again. |

The German README ([README.de.md](README.de.md)) describes every setting and how each part works.

## Build from source

- The app is plain Luau in `packages\vise_trailer\`: that one folder is what you install.
- Offline tests: `tests\run-tests.cmd` (builds Luau from `third_party\luau` with the Visual Studio 2022 C++ tools).
- `plugin\` holds the cash plugin `vise-trailer-cash` (0.4.x, C++): `plugin\build.cmd` builds it with the Visual
  Studio 2022 C++ tools into `packages\vise_trailer\plugins\vise-trailer-cash.asi`.

## License

vise-trailer is free software under the **GNU General Public License v3.0 or later** ([LICENSE](LICENSE)),
with an **attribution term** (GPLv3 section 7(b)) in [NOTICE](NOTICE): every fork, modified version or work
based on it must keep the NOTICE file and name this project as its basis in its README and in the notes of
every release:

> Based on vise-trailer by bagelshootingvertigo (https://github.com/bagelshootingvertigo/vise-trailer)

Third-party parts keep their own licenses (Luau and the VISE SDK, both MIT). This project is not affiliated
with Rockstar Games or Take-Two Interactive.
