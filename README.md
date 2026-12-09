# paws.fastscroll

Client-only Northstar / Ion mod that improves **Mod Settings**:

- Faster wheel scrolling (3 rows per step, speeds up while you keep spinning).
- Draggable scrollbar.
- Chapters list on the right: one entry per mod, click to jump, wheel or scrollbar to scroll it.

## Install

Copy the `paws.fastscroll` folder (or extract the zip) into `R2Northstar/mods/`.
Options are in Mod Settings under `paws.fastscroll` (rows per step, acceleration, scrollbar position, chapters on/off).

## How it works

It overrides four `Northstar.Client` files (higher `LoadPriority` wins): `menu_mod_settings.nut`, `mod_settings.menu`,
`mod_setting.res` and, for Ion's wheel events, `_custom_codecallbacks_sh.gnut`. Public `ModSettings_*` functions are unchanged.
Based on Ion v1.31.15_1. Another mod overriding the same files will conflict, and after a Northstar/Ion update that changes
them this mod keeps the old copies until updated.

## Build

```
python3 tools/check.py [--upstream <R2Northstar>/mods/Northstar.Client/mod]   # static checks
python3 tools/package.py                                                       # dist/paws.fastscroll/ + .zip
```

MIT, derived from R2Northstar/NorthstarMods and r2ion/IonMods (see `LICENSE`).
