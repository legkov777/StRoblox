# -*- coding: utf-8 -*-
"""Extract key scripts from WelcomeToSerbia_v214.rbxlx into _tmp_v210_scripts."""
from __future__ import annotations

import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(r"C:\stROBLOX")
PLACE = ROOT / "WelcomeToSerbia_v214" / "WelcomeToSerbia_v214.rbxlx"
OUT = ROOT / "_tmp_v210_scripts"
WANT = {"WorldBuilder", "FlyCrashServer", "ShopService", "BotRace", "FlyCrashClient"}


def main() -> None:
    print("parse", PLACE)
    tree = ET.parse(PLACE)
    found: dict[str, str] = {}
    for it in tree.getroot().iter("Item"):
        if it.get("class") not in ("Script", "LocalScript", "ModuleScript"):
            continue
        props = it.find("Properties")
        if props is None:
            continue
        name = None
        for s in props.findall("string"):
            if s.get("name") == "Name":
                name = s.text
                break
        if name in WANT and name not in found:
            for ps in props.findall("ProtectedString"):
                if ps.get("name") == "Source":
                    found[name] = ps.text or ""
                    break
    missing = WANT - set(found)
    if missing:
        raise SystemExit(f"missing scripts: {missing}")
    OUT.mkdir(parents=True, exist_ok=True)
    for n, t in found.items():
        path = OUT / f"{n}.lua"
        path.write_text(t, encoding="utf-8")
        print("wrote", path.name, len(t))
    assert 'vl.Text = "v214"' in found["FlyCrashClient"]
    assert "math.rad(45)" in found["FlyCrashServer"]
    assert "MilRunway" in found["WorldBuilder"]
    assert "TICK = 30" in found["ShopService"]
    print("sanity ok")


if __name__ == "__main__":
    main()
