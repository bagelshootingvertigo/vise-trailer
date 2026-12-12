# vise-trailer: Trailer Hoes

[Deutsch](README.de.md) · **English**

A phone app for the title (1.0.2.1) as a **VISE** script. Buy trailers on your phone, have them delivered,
and keep them like your own cars: they stay where you park them, also after a restart or loading a save.
Store your stash bags in them, like in a car's trunk.

- **Phone app "Trailer Hoes"**: open it with **RB** while the phone is out (keyboard: **Page Up**).
  It is drawn into the phone's own display, in the look of its start screen.
- **Buy trailers**: 11 models, from the small trailer to the car carrier. They are delivered to you.
- **My trailers**: see where they are, have one brought to you, or sell it back.
- **Trailer storage**: stand behind your trailer and press **X**:
  - with a stash bag on your back and the trailer empty: **Stow bag**, at once, with the game's own trunk animation
  - otherwise **Storage 1/4** opens the list: take a bag (with its value) or stow yours; **B** goes back
  - how many bags each trailer holds is set per model (some hold none), see [Settings](#settings)
- **Trader**: a trailer dealer on the map who sells the same models in person.
- **Languages**: English, German, French, Spanish, Italian, Portuguese, Polish (follows the game).

Prices are paid from your in-game cash by the small plugin `vise-trailer-cash.asi`.

## Requirements

- The title **1.0.2.1**
- [VISE](https://github.com/letilav0/VISE) **0.4.0** with its Luau runtime (`plugins\vise-luau.asi`) and its
  UI kit (`scripts\lib\list_menu_helpers.luau`, `ui_kit_draw.luau`, `ui_kit_font.luau`, `ui_kit_atlas.png`),
  all part of `VISE-Runner-Bundle-0.4.0-windows-x64.zip`

## Install

1. Install VISE 0.4.0 as its own instructions say. You now have a `bin\` folder with the runner `.exe`,
   `scripts\` and `plugins\`.
2. From the release zip `vise-trailer-<version>.zip`, copy the contents of its `bin\` folder into your VISE
   `bin\` folder:

   ```
   bin\scripts\vise_trailer.luau
   bin\scripts\lib\vise_trailer_core.luau
   bin\scripts\lib\vise_trailer_icon.png
   bin\scripts\lib\vise_trailer_splash.png
   bin\scripts\lib\vise_trailer_bg.png
   bin\plugins\vise-trailer-cash.asi
   ```

3. Start the game through VISE. `vise.log` (next to the runner) should show:

   ```
   vise_trailer: 0.3.65 loaded, 0 trailers owned
   vise-trailer-cash: loaded 0.3.6, …
   ```

4. Take out your phone: the app icon "Trailer Hoes" is there, and **RB** opens the app.

Updating: copy the new files over the old ones. Your trailers are kept in `bin\scripts\.data\vise_trailer.json`;
leave that file in place. Script changes load while the game runs; a new `.asi` needs a game restart.

Uninstalling: delete the files above (and `scripts\.data\vise_trailer.json` to forget your trailers).

## Settings

All settings are at the top of `scripts\vise_trailer.luau`, in the `SETTINGS` table. Save the file and VISE
reloads the script while the game runs. A few you may want:

| Setting | What it does |
|---|---|
| `storage_spaces` | Bags each trailer model holds, e.g. `trailersmall = 2`, `trailercar = 0` (0 = no storage). The game gives every trailer 4; more than 4 is untested. |
| `trailer_storage` | `false` turns the trailer storage off. |
| `charge_money` | `false` makes trailers free (no plugin needed then). |
| `show_prices` | Prices in the shop list. |
| `marker`, `map_blip` | The marker over your trailers and their map icons. |

The German README ([README.de.md](README.de.md)) describes every setting and how each part works.

## Build from source

- The app is plain Luau: `scripts\` is what you install.
- Offline tests: `tests\run-tests.cmd` (builds Luau from `third_party\luau` with the Visual Studio 2022 C++ tools).
- The plugin: `plugin\build.cmd` (Visual Studio 2022, x64), output `plugin\build\vise-trailer-cash.asi`.

## License

vise-trailer is free software under the **GNU General Public License v3.0 or later** ([LICENSE](LICENSE)),
with an **attribution term** (GPLv3 section 7(b)) in [NOTICE](NOTICE): every fork, modified version or work
based on it must keep the NOTICE file and name this project as its basis in its README and in the notes of
every release:

> Based on vise-trailer by bagelshootingvertigo (https://github.com/bagelshootingvertigo/vise-trailer)

Third-party parts keep their own licenses (Luau and the VISE SDK, both MIT). This project is not affiliated
with the title's developer or publisher.
