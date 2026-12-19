# -*- coding: utf-8 -*-
from __future__ import annotations

import xml.etree.ElementTree as ET
from pathlib import Path

PLACE = Path(r"C:\stROBLOX\WelcomeToSerbia_v216\WelcomeToSerbia_v216.rbxlx")
SRC = Path(r"C:\stROBLOX\_tmp_v216_scripts\FlyCrashClient.lua").read_text(encoding="utf-8")
assert 'vl.Text = "v216"' in SRC
assert 'Text = "АНГАР"' in SRC


def item_name(it):
    props = it.find("Properties")
    if props is None:
        return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None


def main() -> None:
    tree = ET.parse(PLACE)
    n = 0
    for it in tree.getroot().iter("Item"):
        if it.get("class") == "LocalScript" and item_name(it) == "FlyCrashClient":
            props = it.find("Properties")
            for ps in props.findall("ProtectedString"):
                if ps.get("name") == "Source":
                    ps.text = SRC
                    n += 1
    if n != 1:
        raise SystemExit(f"FlyCrashClient updates: {n}")
    tree.write(PLACE, encoding="utf-8", xml_declaration=True)
    print("rebaked FlyCrashClient", PLACE.stat().st_size)


if __name__ == "__main__":
    main()
