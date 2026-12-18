# -*- coding: utf-8 -*-
from pathlib import Path
import xml.etree.ElementTree as ET

ROOT = Path(r"C:\stROBLOX")
src = (ROOT / "_tmp_v210_scripts" / "FlyCrashClient.lua").read_text(encoding="utf-8")
assert src.find("local seatedInPlane = seat") < src.find("hud.Visible = seatedInPlane")
assert "ensureClassicHumanAnims" in src
out = ROOT / "WelcomeToSerbia_v214" / "WelcomeToSerbia_v214.rbxlx"
tree = ET.parse(out)
root = tree.getroot()


def item_name(it):
    props = it.find("Properties")
    if props is None:
        return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None


n = 0
for it in root.iter("Item"):
    if it.get("class") == "LocalScript" and item_name(it) == "FlyCrashClient":
        props = it.find("Properties")
        for ps in props.findall("ProtectedString"):
            if ps.get("name") == "Source":
                ps.text = src
                n += 1
                print("updated FlyCrashClient")
tree.write(out, encoding="utf-8", xml_declaration=True)
print("done", n, "size", out.stat().st_size)
