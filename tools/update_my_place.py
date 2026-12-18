# -*- coding: utf-8 -*-
"""Вставить свежие скрипты из _src/src в .rbxlx (модели не трогает)."""
from __future__ import annotations

import copy
import shutil
import sys
import uuid
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
SCRIPTS = ("Script", "LocalScript", "ModuleScript")

# name -> (relative path, class)
MANIFEST = {
    "FlyCrashServer": ("server/FlyCrashServer.lua", "Script"),
    "OutbreakServer": ("server/OutbreakServer.lua", "Script"),
    "WorldBuilder": ("server/WorldBuilder.lua", "Script"),
    "TrafficServer": ("server/TrafficServer.lua", "Script"),
    "NaturalTerrain": ("server/NaturalTerrain.lua", "ModuleScript"),
    "BotPilots": ("server/BotPilots.lua", "Script"),
    "TaxiRoute": ("server/TaxiRoute.lua", "Script"),
    "MapFeatures": ("server/MapFeatures.lua", "ModuleScript"),
    "FlyCrashClient": ("client/FlyCrashClient.lua", "LocalScript"),
    "BotRace": ("client/BotRace.lua", "LocalScript"),
    "FlyCrashShared": ("shared/FlyCrashShared.lua", "ModuleScript"),
    "ShopCatalog": ("shared/ShopCatalog.lua", "ModuleScript"),
    "ShopService": ("server/ShopService.lua", "ModuleScript"),
}


def item_name(it: ET.Element) -> str | None:
    props = it.find("Properties")
    if props is None:
        return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None


def set_source(it: ET.Element, text: str) -> bool:
    props = it.find("Properties")
    if props is None:
        return False
    for ps in props.findall("ProtectedString"):
        if ps.get("name") == "Source":
            ps.text = text
            return True
    ps = ET.SubElement(props, "ProtectedString")
    ps.set("name", "Source")
    ps.text = text
    return True


def load_sources() -> dict[str, tuple[str, str]]:
    out = {}
    for name, (rel, cls) in MANIFEST.items():
        path = SRC / rel
        if not path.exists():
            print("нет файла", path)
            continue
        out[name] = (path.read_text(encoding="utf-8"), cls)
    return out


def make_module(name: str, source: str, cls: str = "ModuleScript") -> ET.Element:
    ref = "RBX" + uuid.uuid4().hex.upper()
    it = ET.Element("Item", {"class": cls, "referent": ref})
    props = ET.SubElement(it, "Properties")
    n = ET.SubElement(props, "string", {"name": "Name"})
    n.text = name
    src = ET.SubElement(props, "ProtectedString", {"name": "Source"})
    src.text = source
    return it


def find_sss(root: ET.Element) -> ET.Element | None:
    for it in root.iter("Item"):
        if it.get("class") == "ServerScriptService":
            return it
        if item_name(it) == "ServerScriptService":
            return it
    return None


def find_rs(root: ET.Element) -> ET.Element | None:
    for it in root.iter("Item"):
        if it.get("class") == "ReplicatedStorage":
            return it
        if item_name(it) == "ReplicatedStorage":
            return it
    return None


def find_sps(root: ET.Element) -> ET.Element | None:
    for it in root.iter("Item"):
        if it.get("class") == "StarterPlayerScripts":
            return it
        if item_name(it) == "StarterPlayerScripts":
            return it
    return None


def remove_legacy_bots(root: ET.Element) -> None:
    """Old ground Bots collide with player planes — delete if present."""
    victims = [
        it
        for it in root.iter("Item")
        if it.get("class") in SCRIPTS and item_name(it) == "Bots"
    ]
    if not victims:
        return
    for parent in root.iter("Item"):
        for child in list(parent):
            if child in victims:
                parent.remove(child)
                print("удалён legacy Bots")


def main(path: str) -> None:
    path = Path(path)
    if not path.exists():
        raise SystemExit(f"нет файла: {path}")
    sources = load_sources()
    if not sources:
        raise SystemExit("пустой src")

    bak = path.with_suffix(path.suffix + ".bak")
    # не затираем уже хороший bak нулями — если place не нулевой
    if path.stat().st_size > 1000:
        shutil.copy2(path, bak)
        print("bak →", bak.name)

    # huge XML — use iterparse-friendly ET
    tree = ET.parse(path)
    root = tree.getroot()
    updated = 0
    present = set()

    for it in root.iter("Item"):
        if it.get("class") not in SCRIPTS:
            continue
        n = item_name(it)
        if n in sources:
            set_source(it, sources[n][0])
            updated += 1
            present.add(n)
            print("обновлён", n)

    remove_legacy_bots(root)

    # add missing modules
    sss = find_sss(root)
    rs = find_rs(root)
    sps = find_sps(root)
    for name, (text, cls) in sources.items():
        if name in present:
            continue
        parent = None
        if MANIFEST[name][0].startswith("shared/"):
            parent = rs
        elif cls == "LocalScript":
            parent = sps
        elif cls == "ModuleScript" or cls == "Script":
            parent = sss
        if parent is None:
            print("некуда добавить", name)
            continue
        parent.append(make_module(name, text, cls))
        updated += 1
        print("добавлен", name, cls)

    # write without destroying XML declaration too badly
    tree.write(path, encoding="utf-8", xml_declaration=True)
    print(f"готово: {updated} скриптов → {path}")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit('usage: update_my_place.py "path/to/place.rbxlx"')
    main(sys.argv[1])
