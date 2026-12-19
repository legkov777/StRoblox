# -*- coding: utf-8 -*-
"""Inject patched fridge scripts into a fresh copy of v217. Does not touch v217."""
from __future__ import annotations

import hashlib
import shutil
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

ROOT = Path(r"C:\stROBLOX")
SRC = ROOT / "WelcomeToSerbia_v217" / "WelcomeToSerbia_v217.rbxlx"
OUT_DIR = ROOT / "WelcomeToSerbia_v218"
OUT = OUT_DIR / "WelcomeToSerbia_v218.rbxlx"
EXTRACT = OUT_DIR / "_extract"
V217_SHA = "5a33d7467e734481a8ff088c3065356f9ed63a3a5cb04081e816a21a6deae3f5"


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


def script_sources(root: ET.Element) -> dict[str, str]:
    scripts = {}
    for it in root.iter("Item"):
        n = item_name(it)
        if n in ("FlyCrashClient", "BotRace", "ShopService", "MapFeatures"):
            for ps in it.find("Properties").findall("ProtectedString"):
                if ps.get("name") == "Source":
                    scripts[n] = ps.text or ""
    return scripts


def main() -> None:
    if OUT.resolve() == SRC.resolve():
        raise SystemExit("refusing to overwrite v217")
    before = sha256(SRC)
    if before != V217_SHA:
        raise SystemExit("v217 hash changed: " + before)
    sources = {
        "FlyCrashClient": (EXTRACT / "FlyCrashClient.lua").read_text(encoding="utf-8"),
        "BotRace": (EXTRACT / "BotRace.lua").read_text(encoding="utf-8"),
        "ShopService": (EXTRACT / "ShopService.lua").read_text(encoding="utf-8"),
        "MapFeatures": (EXTRACT / "MapFeatures.lua").read_text(encoding="utf-8"),
    }
    assert 'vl.Text = "v218"' in sources["FlyCrashClient"]
    assert "Открыть холодильник" in sources["MapFeatures"]
    assert "Взять еду в сумку" not in sources["MapFeatures"]
    assert "function Shop.fridgeOpen" in sources["ShopService"]
    assert 'ev:FireServer("fridge")' not in sources["BotRace"]
    assert "ПОЛОЖИТЬ" in sources["BotRace"]
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    shutil.copy2(SRC, OUT)
    print("parse rbxlx")
    tree = ET.parse(OUT)
    updated = {k: 0 for k in sources}
    for it in tree.getroot().iter("Item"):
        n = item_name(it)
        if it.get("class") in ("Script", "LocalScript", "ModuleScript") and n in sources:
            if set_source(it, sources[n]):
                updated[n] += 1
                print("updated", n)
    missing = [k for k, v in updated.items() if v < 1]
    if missing:
        raise SystemExit("not updated: " + ", ".join(missing))
    tree.write(OUT, encoding="utf-8", xml_declaration=True)
    if sha256(SRC) != before:
        raise SystemExit("v217 changed")
    print("v217 untouched")
    print("wrote", OUT, OUT.stat().st_size)

    tree = ET.parse(OUT)
    root = tree.getroot()
    assert root.tag == "roblox"
    ids = unique_ids(root)
    dup = [k for k, n in Counter(ids).items() if n > 1]
    print("uniqueIds", len(ids), "dups", len(dup))
    if dup:
        raise SystemExit("duplicate UniqueId: " + dup[0])
    scripts = script_sources(root)
    for name, src in sources.items():
        if scripts.get(name) != src:
            raise SystemExit("source mismatch: " + name)
        print("source ok", name, len(src))
    checks = {
        "stamp v218": 'vl.Text = "v218"' in scripts["FlyCrashClient"],
        "no v217 stamp": 'vl.Text = "v217"' not in scripts["FlyCrashClient"],
        "prompt open": "Открыть холодильник" in scripts["MapFeatures"],
        "old take prompt gone": "Взять еду в сумку" not in scripts["MapFeatures"],
        "fridgeOpen": "function Shop.fridgeOpen" in scripts["ShopService"],
        "no open push loop": "Shop.fridgePush(p)\n\tpush(p)" not in scripts["ShopService"],
        "fridgeMove keeps remainder": "b.fr[id] = have - k > 0 and have - k or nil" in scripts["ShopService"],
        "client list": "В холодильнике" in scripts["BotRace"] and "ПОЛОЖИТЬ" in scripts["BotRace"],
        "no fridge re-request": 'ev:FireServer("fridge")' not in scripts["BotRace"],
        "dump still saves fr": "fr = fr" in scripts["ShopService"],
        "owner check": "nearOwnFridge" in scripts["ShopService"],
    }
    ok = True
    for k, v in checks.items():
        print(("OK  " if v else "FAIL"), k)
        ok = ok and v
    print("root", root.tag, "size", OUT.stat().st_size)
    if not ok:
        raise SystemExit("VERIFY_FAILED")
    print("ALL_OK")


if __name__ == "__main__":
    main()
