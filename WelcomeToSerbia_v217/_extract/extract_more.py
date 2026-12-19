# -*- coding: utf-8 -*-
from __future__ import annotations
import xml.etree.ElementTree as ET
from pathlib import Path
PLACE = Path(r"C:\stROBLOX\WelcomeToSerbia_v216\WelcomeToSerbia_v216.rbxlx")
OUT = Path(r"C:\stROBLOX\WelcomeToSerbia_v217\_extract")

def item_name(it):
    props = it.find("Properties")
    if props is None: return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None

tree = ET.parse(PLACE)
want = {"MapFeatures", "NaturalTerrain", "MapGenerator", "ShopCatalog", "FlyCrashShared"}
for it in tree.getroot().iter("Item"):
    if it.get("class") not in ("Script", "LocalScript", "ModuleScript"):
        continue
    n = item_name(it)
    if n not in want:
        continue
    for ps in it.find("Properties").findall("ProtectedString"):
        if ps.get("name") == "Source":
            (OUT / f"{n}.lua").write_text(ps.text or "", encoding="utf-8")
            print("wrote", n, len(ps.text or ""))
            break

# LoadingArt diagnostics
la = (OUT / "LoadingArt.lua").read_text(encoding="utf-8")
print("LoadingArt newlines", la.count("\n"), "starts", repr(la[:80]))
print("LoadingArt ends", repr(la[-40:]))
print("b64 has newline", "\n" in la.split("b64 = [[",1)[-1].split("]]",1)[0])
print("b64 has space", " " in la.split("b64 = [[",1)[-1].split("]]",1)[0])
print("b64 len", len(la.split("b64 = [[",1)[-1].split("]]",1)[0]))
