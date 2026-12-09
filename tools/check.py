#!/usr/bin/env python3
"""Static checks for paws.fastscroll. This is not a Respawn Squirrel compiler: it catches the mistakes that would
break the Mod Settings menu in game (missing UI elements, removed-but-still-called functions, Ion-only symbols,
unbalanced braces, duplicate definitions, a changed public API).

Optionally compares against the installed Northstar.Client:  check.py --upstream /path/to/Northstar.Client/mod
"""
import argparse
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "mod/scripts/vscripts/ui/menu_mod_settings.nut"
SETTINGS = ROOT / "mod/scripts/vscripts/ui/paws_fastscroll_settings.nut"
MENU = ROOT / "mod/resource/ui/menus/mod_settings.menu"
RES = ROOT / "mod/resource/ui/menus/panels/mod_setting.res"

# Public API of Northstar.Client's menu_mod_settings.nut. Other mods call these, so they must all stay.
UPSTREAM_GLOBALS = {
    "AddModSettingsMenu", "ModSettings_AddSetting", "ModSettings_AddEnumSetting", "ModSettings_AddSliderSetting",
    "ModSettings_AddButton", "ModSettings_AddModTitle", "ModSettings_AddModCategory", "PureModulo",
    "ModSettings_AddColorSetting", "ModSettings_AddAlphaSetting", "TryUpdateModSettingLists",
    "AddConVarSetting", "AddConVarSettingEnum", "AddConVarSettingSlider", "AddModSettingsButton", "AddModTitle",
    "AddModCategory",
}
# the only addition: called by our copy of Ion's input dispatcher with wheel events
EXTRA_GLOBALS = {"PawsFastScroll_OnWheel"}
# Functions of the old scrollbar/scrolling code that were deliberately replaced.
REMOVED = {
    "UpdateMouseDeltaBuffer", "FlushMouseDeltaBuffer", "SliderBarUpdate", "UpdateListSliderHeight",
    "UpdateListSliderPosition", "OnScrollUp", "OnScrollDown", "OnAnalogueScroll",
}
ION_ONLY = re.compile(r"\b(InputEventType|AnalogCode|AddCallback_InputEvent)\b")

failures = []


def check(condition, message):
    if not condition:
        failures.append(message)


def lexical(source):
    """Source without comments and string literals."""
    return re.sub(r'//[^\n]*|/\*.*?\*/|\$?"(?:\\.|[^"\\])*"', '""', source, flags=re.S)


def strip_comments(source):
    """Source without comments, string literals kept."""
    return re.sub(r'//[^\n]*|/\*.*?\*/|("(?:\\.|[^"\\])*")', lambda m: m.group(1) or "", source, flags=re.S)


def kv_names(text, depth):
    """Names of the KeyValues blocks that sit at the given nesting depth (0 = outermost key)."""
    tokens = re.findall(r'"[^"]*"|[{}]|[^\s{}"]+', re.sub(r"//[^\n]*", "", text))
    names, level, previous = set(), 0, None
    for token in tokens:
        if token == "{":
            if level == depth and previous is not None:
                names.add(previous.strip('"'))
            level += 1
        elif token == "}":
            level -= 1
        previous = token
    return names


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--upstream", help="installed Northstar.Client/mod directory to compare against")
    args = parser.parse_args()

    manifest = json.loads((ROOT / "mod.json").read_text())
    check(manifest["Name"] == "paws.fastscroll", "mod.json Name")
    check(manifest["LoadPriority"] > 0, "LoadPriority must beat Northstar.Client (0) so the overrides win")
    check(manifest.get("RequiredOnClient") is False, "RequiredOnClient should be false (client UI only)")
    scripts = [entry["Path"] for entry in manifest["Scripts"]]
    check("ui/menu_mod_settings.nut" not in scripts,
          "must not re-register menu_mod_settings.nut, Northstar.Client already does and our copy overrides the file")
    convars = {entry["Name"] for entry in manifest["ConVars"]}

    source = SCRIPT.read_text()
    lex = lexical(source)

    # braces / parentheses balance
    for open_, close in ("{}", "()", "[]"):
        check(lex.count(open_) == lex.count(close), f"unbalanced {open_}{close}: {lex.count(open_)} vs {lex.count(close)}")

    # definitions
    definitions = re.findall(r"^[ \t]*(?:[\w<>\[\]]+(?: functionref\([^)]*\))?)\s+function\s+(\w+)\s*\(", lex, re.M)
    duplicates = {name for name in definitions if definitions.count(name) > 1}
    check(not duplicates, f"duplicate function definitions: {sorted(duplicates)}")
    defined = set(definitions)

    # public API
    exported = set(re.findall(r"^global function (\w+)", lex, re.M))
    check(exported == UPSTREAM_GLOBALS | EXTRA_GLOBALS, f"global functions differ from upstream: +{sorted(exported - UPSTREAM_GLOBALS - EXTRA_GLOBALS)} -{sorted((UPSTREAM_GLOBALS | EXTRA_GLOBALS) - exported)}")
    check(exported <= defined, f"exported but not defined: {sorted(exported - defined)}")

    # removed code must really be gone
    for name in sorted(REMOVED):
        check(name not in lex, f"{name} was removed but is still referenced")
    check("BtnModList" not in strip_comments(source), "old scrollbar element names are still used")

    # Ion-only symbols would stop the file compiling on Northstar
    check(not ION_ONLY.search(lex), "Ion-only symbol used outside a string literal")
    check(not re.search(r"\bION\b|#if", lex), "no launcher-specific preprocessing should be needed")
    check("AnalogCode" not in strip_comments(source) and "root[" not in lex, "no Ion-only enums or dynamic calls in the menu script")

    # every UI element the script looks up exists
    menu_text, res_text = MENU.read_text(), RES.read_text()
    menu_elements, res_elements = kv_names(menu_text, 2), kv_names(res_text, 1)
    code = strip_comments(source)
    for name in sorted(set(re.findall(r'Hud_GetChild\(\s*file\.menu,\s*"(\w+)"(?!\s*\+)', code))):
        check(name in menu_elements, f'script needs menu element "{name}" which mod_settings.menu does not define')
    panel_children = set(re.findall(r'Hud_GetChild\(\s*(?:panel|file\.modPanels\[[^\]]+\]|Hud_GetParent\([^)]*\)|slider),\s*"(\w+)"', code))
    for name in sorted(panel_children):
        check(name in res_elements or name == "BtnDropButton", f'script needs "{name}" which mod_setting.res does not define')
    # menu-level constants that must match the layout
    check(re.search(r'"FsTrack"[^}]*"tall"\s*"695"', menu_text, re.S) is not None, "FsTrack tall must be 695 (FS_TRACK_HEIGHT)")
    check("const float FS_TRACK_HEIGHT = 695.0" in source, "FS_TRACK_HEIGHT must be 695.0")
    for i in range(15):
        check(f'"BtnChapter{i}"' in menu_text, f"BtnChapter{i} missing in menu")
    check("BtnChapter15" not in menu_text, "more chapter buttons than CHAPTERS_PER_PAGE")
    check("const int CHAPTERS_PER_PAGE = 15" in source, "CHAPTERS_PER_PAGE must be 15")
    check(len(re.findall(r'"classname"\s*"ChapterButton"', menu_text)) == 15, "15 ChapterButton buttons expected")
    check(len([n for n in menu_elements if re.fullmatch(r"BtnMod\d+", n)]) == 15, "15 BtnModN rows expected")

    # convars used by scripts exist
    for path in (SCRIPT, SETTINGS):
        for name in set(re.findall(r'"(paws_fastscroll_\w+)"', path.read_text())):
            check(name in convars, f"{path.name} uses convar {name} not declared in mod.json")

    # settings script registers with the callback named in mod.json
    callback = manifest["Scripts"][0]["UICallback"]["Before"]
    check(re.search(rf"^global function {callback}\b", SETTINGS.read_text(), re.M) is not None, "settings callback not exported")

    # optional comparison with the installed client
    if args.upstream:
        upstream = lexical((Path(args.upstream) / "scripts/vscripts/ui/menu_mod_settings.nut").read_text())
        upstream_defs = set(re.findall(r"^[ \t]*(?:[\w<>\[\]]+(?: functionref\([^)]*\))?)\s+function\s+(\w+)\s*\(", upstream, re.M))
        missing = upstream_defs - defined
        check(missing <= REMOVED | {"UpdateList"} or not missing - REMOVED,
              f"upstream functions missing here and not listed as removed: {sorted(missing - REMOVED)}")
        installed = (Path(args.upstream) / "scripts/vscripts/_custom_codecallbacks_sh.gnut").read_text()
        ours = (ROOT / "mod/scripts/vscripts/_custom_codecallbacks_sh.gnut").read_text()
        stripped = re.sub(r"untyped[^\n]*\n\n", "", ours, count=1)
        stripped = re.sub(r"\t// paws\.fastscroll:.*?PawsFastScroll_ForwardWheel\( nData3 \)\n\n", "", stripped, flags=re.S)
        stripped = re.sub(r"void function PawsFastScroll_ForwardWheel.*?\n}\n\n", "", stripped, flags=re.S)
        check(stripped == installed, "_custom_codecallbacks_sh.gnut differs from the installed one by more than our forwarder")
        for relative in ("resource/ui/menus/panels/mod_setting.res",):
            check((Path(args.upstream) / relative).read_text() == (ROOT / "mod" / relative).read_text(),
                  f"{relative} differs from the installed client (it is meant to be an unmodified copy)")

    if failures:
        print("FAIL")
        for message in failures:
            print(" -", message)
        sys.exit(1)
    print(f"PASS: {len(defined)} functions, {len(exported)} public globals intact, "
          f"{len(menu_elements)} menu elements, all Hud_GetChild names resolve")


if __name__ == "__main__":
    main()
