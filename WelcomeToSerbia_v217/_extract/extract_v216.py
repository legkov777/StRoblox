# -*- coding: utf-8 -*-
from __future__ import annotations
import xml.etree.ElementTree as ET
from pathlib import Path

PLACE = Path(r"C:\stROBLOX\WelcomeToSerbia_v216\WelcomeToSerbia_v216.rbxlx")
OUT = Path(r"C:\stROBLOX\WelcomeToSerbia_v217\_extract")
WANT = {
    "FlyCrashClient", "BotRace", "FlyCrashServer", "ShopService", "WorldBuilder",
    "OutbreakServer", "LoadingScript", "LoadingArt", "BotPilots", "TrafficServer",
}

def item_name(it):
    props = it.find("Properties")
    if props is None:
        return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None

print("parse", PLACE)
tree = ET.parse(PLACE)
root = tree.getroot()
scripts = []
for it in root.iter("Item"):
    cls = it.get("class")
    if cls not in ("Script", "LocalScript", "ModuleScript"):
        continue
    n = item_name(it)
    scripts.append((cls, n))
    if n in WANT:
        props = it.find("Properties")
        src = None
        for ps in props.findall("ProtectedString"):
            if ps.get("name") == "Source":
                src = ps.text or ""
                break
        if src is not None:
            path = OUT / f"{n}.lua"
            # keep first occurrence unless later is longer
            if path.exists() and path.stat().st_size > len(src.encode("utf-8")):
                print("skip shorter", n, len(src))
                continue
            path.write_text(src, encoding="utf-8")
            print("wrote", n, "chars", len(src))

print("--- scripts ---")
for cls, n in scripts:
    print(cls, n)

# LoadingGui structure
for it in root.iter("Item"):
    if it.get("class") == "ScreenGui" and item_name(it) == "LoadingGui":
        print("--- LoadingGui children ---")
        for child in it:
            if child.tag != "Item":
                continue
            print(child.get("class"), item_name(child))
            if item_name(child) == "Art":
                props = child.find("Properties")
                for c in props:
                    n = c.get("name")
                    if n in ("Image", "ImageContent", "ResampleMode", "ResamplerMode", "ScaleType", "Size", "BackgroundTransparency"):
                        uri = c.find("uri")
                        print("  ", c.tag, n, "text=", (c.text or "")[:80], "uri=", uri.text if uri is not None else None)
                        for sub in list(c):
                            print("     sub", sub.tag, sub.get("name"), sub.text)
