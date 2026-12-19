# -*- coding: utf-8 -*-
from __future__ import annotations

import xml.etree.ElementTree as ET
from pathlib import Path

PLACE = Path(r"C:\stROBLOX\WelcomeToSerbia_v216\WelcomeToSerbia_v216.rbxlx")
SRC = Path(r"C:\stROBLOX\_tmp_v216_scripts\BotRace.lua").read_text(encoding="utf-8")
assert "FCOpenItems" in SRC
assert "HungerChip" in SRC
# listener must not sit inside show()
idx_show = SRC.find("local function show()")
idx_conn = SRC.find('GetAttributeChangedSignal("FCOpenItems")')
idx_end_show = SRC.find("shut.Activated:Connect(close)")
assert idx_show < idx_conn < idx_end_show or idx_conn > idx_end_show
# stronger: connect after show function's closing
assert SRC.find('player:GetAttributeChangedSignal("FCOpenItems")') > SRC.find("shut.Activated:Connect(close)")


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
        if it.get("class") == "LocalScript" and item_name(it) == "BotRace":
            props = it.find("Properties")
            for ps in props.findall("ProtectedString"):
                if ps.get("name") == "Source":
                    ps.text = SRC
                    n += 1
    if n != 1:
        raise SystemExit(f"BotRace updates: {n}")
    tree.write(PLACE, encoding="utf-8", xml_declaration=True)
    print("rebaked BotRace", PLACE.stat().st_size)


if __name__ == "__main__":
    main()
