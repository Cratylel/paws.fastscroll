# paws.fastscroll

A Titanfall 2 **Northstar / Ion** client mod (Squirrel only) that improves the **Mod Settings** menu:

- **Faster scrolling**: 3 rows per wheel step instead of 1, and keeping the wheel turning accelerates up to x6.
  Scrolling no longer re-runs the search filter on every tick, and the redraw is coalesced to once per frame.
- **Working scrollbar**: drag the thumb on the right of the list. It is sized to the list and hidden when everything fits.
- **Chapters list**: every mod in the menu is a chapter (for example `marqueetags`, `marqueeswags`). Click one to jump to it.
  The current chapter is highlighted and the list follows you as you scroll. Put the mouse over the chapters and use the
  wheel or its own scrollbar to scroll the list when there are more than 15.
  It follows the search box.

## Install

Copy the `paws.fastscroll` folder into `R2Northstar/mods/` (or extract `paws.fastscroll.zip` there).
Client-only, nothing is required on servers.

Settings (Mod Settings -> `paws.fastscroll`): rows per wheel step, wheel acceleration, **move scrollbar left (px)** (if there is a gap
between the settings and the scrollbar, raise it until the scrollbar sits where you like), chapters list shown/hidden.
Console variables: `paws_fastscroll_wheel_rows`, `paws_fastscroll_accel`, `paws_fastscroll_bar_inset`, `paws_fastscroll_chapters`.

## How it works

Northstar and Ion implement Mod Settings in `Northstar.Client`, and its state is private to one script, so this mod
ships replacement copies of four of that mod's files (a higher `LoadPriority` wins):

| file | change |
| --- | --- |
| `scripts/vscripts/ui/menu_mod_settings.nut` | scrolling, scrollbar, chapters (based on Ion `v1.31.15_1`) |
| `resource/ui/menus/mod_settings.menu` | scrollbar and chapter buttons instead of the old scrollbar elements |
| `resource/ui/menus/panels/mod_setting.res` | unmodified Ion copy, so the row layout always matches the script |
| `scripts/vscripts/_custom_codecallbacks_sh.gnut` | Ion's input dispatcher plus a wheel forwarder (Ion only) |

Every public function (`ModSettings_AddModTitle`, `ModSettings_AddSetting`, `AddConVarSetting`, ...) is unchanged, so other
mods' settings keep working. The mouse wheel needs care: on Ion the `MOUSE_WHEEL_UP/DOWN` button callbacks drop notches while you keep spinning, so on Ion
the mod uses Ion's analog wheel events instead. Ion's dispatcher is a global script that isn't ours, so the mod ships a copy of
`_custom_codecallbacks_sh.gnut` with one added call that forwards wheel events to `PawsFastScroll_OnWheel`. Northstar never loads
that file, so there the button callbacks are used.

**Compatibility note:** because the files are overridden, another mod that also replaces `menu_mod_settings.nut` or
`mod_settings.menu` will conflict (the one with the higher `LoadPriority` wins), and after a Northstar/Ion update that
changes those files this mod keeps the older copy until it is updated. Disable it if Mod Settings ever looks wrong.

## Development

```
python3 tools/check.py [--upstream R2Northstar/mods/Northstar.Client/mod]   # static checks
python3 tools/package.py                                                     # -> dist/paws.fastscroll/ and dist/paws.fastscroll.zip
```

`check.py` is not a Squirrel compiler. Check `R2Northstar/logs` for script errors after installing.

Licence: MIT, derived from R2Northstar/NorthstarMods and r2ion/IonMods (see `LICENSE`).
