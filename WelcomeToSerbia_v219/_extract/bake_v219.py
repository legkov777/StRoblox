# -*- coding: utf-8 -*-
"""Bake WelcomeToSerbia_v219 from untouched v218."""
from __future__ import annotations

import hashlib
import shutil
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

ROOT = Path(r"C:\stROBLOX")
SRC = ROOT / "WelcomeToSerbia_v218" / "WelcomeToSerbia_v218.rbxlx"
OUT_DIR = ROOT / "WelcomeToSerbia_v219"
OUT = OUT_DIR / "WelcomeToSerbia_v219.rbxlx"
EXTRACT = OUT_DIR / "_extract"
V218_SHA = "80056fb10e2bc3883e1c1abd49b5035620397d8305832b03681dcd7838be3e81"
SCRIPTS = ("FlyCrashClient", "BotRace", "BotPilots", "WorldBuilder")


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def item_name(it: ET.Element) -> str | None:
    props = it.find("Properties")
    if props is None:
        return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None


def set_source(it: ET.Element, source: str) -> bool:
    props = it.find("Properties")
    if props is None:
        return False
    for ps in props.findall("ProtectedString"):
        if ps.get("name") == "Source":
            ps.text = source
            return True
    return False


def unique_ids(root: ET.Element) -> list[str]:
    ids = []
    for el in root.iter():
        uid = el.get("UniqueId") or el.get("uniqueId")
        if uid:
            ids.append(uid)
        props = el.find("Properties")
        if props is None:
            continue
        for child in props:
            if child.get("name") == "UniqueId" and child.text:
                ids.append(child.text)
    return ids


def move_spawn(root: ET.Element) -> int:
    moved = 0
    for it in root.iter("Item"):
        if it.get("class") != "SpawnLocation" or item_name(it) != "Spawn":
            continue
        props = it.find("Properties")
        cf = None
        for el in props.findall("CoordinateFrame"):
            if el.get("name") == "CFrame":
                cf = el
                break
        if cf is None:
            raise SystemExit("Spawn has no CFrame")
        cf.find("X").text = "-1668"
        cf.find("Y").text = "4.7"
        cf.find("Z").text = "2800"
        moved += 1
    return moved


def script_sources(root: ET.Element) -> dict[str, str]:
    scripts = {}
    for it in root.iter("Item"):
        n = item_name(it)
        if n in SCRIPTS:
            for ps in it.find("Properties").findall("ProtectedString"):
                if ps.get("name") == "Source":
                    scripts[n] = ps.text or ""
    return scripts


def spawn_pos(root: ET.Element):
    for it in root.iter("Item"):
        if it.get("class") == "SpawnLocation" and item_name(it) == "Spawn":
            for el in it.find("Properties").findall("CoordinateFrame"):
                if el.get("name") == "CFrame":
                    return el.find("X").text, el.find("Y").text, el.find("Z").text
    return None


def main() -> None:
    if OUT.resolve() == SRC.resolve():
        raise SystemExit("refusing to overwrite v218")
    before = sha256(SRC)
    if before != V218_SHA:
        raise SystemExit("v218 hash changed: " + before)
    sources = {n: (EXTRACT / f"{n}.lua").read_text(encoding="utf-8") for n in SCRIPTS}
    assert 'vl.Text = "v219"' in sources["FlyCrashClient"]
    assert 'vl.Text = "v218"' not in sources["FlyCrashClient"]
    assert "ПОЛОЖИТЬ" in sources["BotRace"]
    assert "it.icon" in sources["BotRace"]
    assert "АВТОПОСАДКА" in sources["FlyCrashClient"]
    assert "-1668, 4.7, 2800" in sources["BotPilots"]
    assert "городской аэропорт готов" in sources["WorldBuilder"]
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    shutil.copy2(SRC, OUT)
    print("parse rbxlx")
    tree = ET.parse(OUT)
    root = tree.getroot()
    updated = {k: 0 for k in sources}
    for it in root.iter("Item"):
        n = item_name(it)
        if it.get("class") in ("Script", "LocalScript", "ModuleScript") and n in sources:
            if set_source(it, sources[n]):
                updated[n] += 1
                print("updated", n)
    missing = [k for k, v in updated.items() if v < 1]
    if missing:
        raise SystemExit("not updated: " + ", ".join(missing))
    moved = move_spawn(root)
    if moved != 1:
        raise SystemExit("spawn moved " + str(moved))
    print("spawn moved", moved)
    tree.write(OUT, encoding="utf-8", xml_declaration=True)
    if sha256(SRC) != before:
        raise SystemExit("v218 changed")
    print("v218 untouched")
    print("wrote", OUT, OUT.stat().st_size)

    tree = ET.parse(OUT)
    root = tree.getroot()
    assert root.tag == "roblox"
    ids = unique_ids(root)
    dup = [k for k, n in Counter(ids).items() if n > 1]
    print("uniqueIds", len(ids), "dups", len(dup))
    if dup:
        raise SystemExit("duplicate UniqueId")
    scripts = script_sources(root)
    for name, src in sources.items():
        if scripts.get(name) != src:
            raise SystemExit("source mismatch: " + name)
        print("source ok", name, len(src))
    pos = spawn_pos(root)
    checks = {
        "stamp v219": 'vl.Text = "v219"' in scripts["FlyCrashClient"],
        "fridge icons": "it.icon" in scripts["BotRace"],
        "put font 11": "btn.TextSize, btn.TextColor3, btn.Text = Enum.Font.GothamBlack, 11" in scripts["BotRace"],
        "hint wraps": "hint.TextWrapped" in scripts["BotRace"],
        "hud below hangar": "кнопки полёта ниже" in scripts["FlyCrashClient"],
        "heli exit": "ВЫЙТИ ИЗ ВЕРТОЛЁТА" in scripts["FlyCrashClient"],
        "lobby city spawn": "-1668, 4.7, 2800" in scripts["BotPilots"],
        "worldbuilder moves spawn": "spawnPad.CFrame = CFrame.new(-1668, 4.7, 2800)" in scripts["WorldBuilder"],
        "spawn xml": pos == ("-1668", "4.7", "2800"),
        "fridge still opens": "Открыть холодильник" in (EXTRACT / "MapFeatures.lua").read_text(encoding="utf-8"),
    }
    ok = True
    for k, v in checks.items():
        print(("OK  " if v else "FAIL"), k)
        ok = ok and v
    print("spawn", pos, "root", root.tag, "size", OUT.stat().st_size)
    if not ok:
        raise SystemExit("VERIFY_FAILED")
    print("ALL_OK")


if __name__ == "__main__":
    main()
