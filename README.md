# Hide Anything

A World of Warcraft addon that hides any part of the UI with a simple toggle:
action bars, bag bar, micro menu, chat, unit frames, textures and decorations,
or any frame of another addon. Profiles, combat rules and a frame picker
included.

**Clients:** Retail · Classic Era · TBC Anniversary · MoP Classic · WoW Forever

## Download

- **Wago:** search for *Hide Anything* in the Wago app or on addons.wago.io.
- **GitHub:** the zip on the [Releases](../../releases) page. Unpack it into
  `World of Warcraft\_retail_\Interface\AddOns` (or the folder of your
  Classic client), so that it ends in `AddOns\HideAnything\`.

> Hide Anything is no longer published on CurseForge. The copy there is not
> updated any more - please switch to Wago or GitHub.

## What it does

- A list of 120+ UI frames, CVars and textures to hide with one click, with
  search, filters and a highlight on hover.
- **Picker and identifier:** click any frame to hide it, or `/hide id` to name
  every frame under the mouse - also frames of other addons.
- **Own frames:** add any frame by name (e.g. `TomTomCrazyArrow`).
- Opacity per frame, mouseover reveal, hide only in combat or only out of
  combat.
- **Profiles:** save, load, export and import; load a profile automatically in
  the open world, dungeons, raids, battlegrounds or arenas.
- **Safety copies** and `/hide peek`, so "show all" or a reset can be undone.
- Combat protection: nothing protected is touched in combat.
- Minimap button, LibDataBroker plugin, addon compartment entry.
- English, German, French, Spanish, Russian, Italian.

## Commands

`/hide` lists every command. The most used ones:

| Command | What it does |
| --- | --- |
| `/hide toggle` | Open or close the window |
| `/hide picker` | Click a frame to hide it (Ctrl+P) |
| `/hide id` | Name every frame under the mouse |
| `/hide showall` | Show everything that is hidden |
| `/hide peek` | Show everything for a few seconds |
| `/hide undo` / `/hide redo` | Undo / redo (Ctrl+Z / Ctrl+Y) |
| `/hide profile <name>` | Load a profile |
| `/hide doctor copy` | Diagnostic report for bug reports |

## Reporting a bug

Open an [issue](../../issues/new/choose) or leave a comment on the Wago page.
Please paste the output of `/hide doctor copy` - it shows the client, what is
hidden and how, and other addons that manage the same frames. English or
German is fine.

## License

Hide Anything is **not** open source: all rights reserved, see
[LICENSE.txt](LICENSE.txt). The code is public so it can be read and checked.
You may use and change it for yourself, but not re-upload or bundle it.
Pull requests can only be accepted with a separate written agreement - an
issue describing the change is always welcome.

The embedded libraries in `Libs/` (LibStub, CallbackHandler-1.0,
LibDataBroker-1.1, LibDBIcon-1.0) keep their own licenses.
