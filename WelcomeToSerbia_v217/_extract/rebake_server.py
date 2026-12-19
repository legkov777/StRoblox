# -*- coding: utf-8 -*-
import hashlib
import xml.etree.ElementTree as ET
from pathlib import Path

SRC216 = Path(r"C:\stROBLOX\WelcomeToSerbia_v216\WelcomeToSerbia_v216.rbxlx")
PLACE = Path(r"C:\stROBLOX\WelcomeToSerbia_v217\WelcomeToSerbia_v217.rbxlx")
SERVER = Path(r"C:\stROBLOX\WelcomeToSerbia_v217\_extract\FlyCrashServer.lua").read_text(encoding="utf-8")
assert 'showSpend(p, price, "Покупка")' not in SERVER
assert 'showSpend(p, price, name)' in SERVER
assert "givePassportProp" in SERVER

def sha(p):
    h = hashlib.sha256()
    with p.open("rb") as f:
        for c in iter(lambda: f.read(1<<20), b""):
            h.update(c)
    return h.hexdigest()

before = sha(SRC216)
print("v216", before)

def item_name(it):
    props = it.find("Properties")
    if props is None: return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None

tree = ET.parse(PLACE)
n = 0
for it in tree.getroot().iter("Item"):
    if it.get("class") == "Script" and item_name(it) == "FlyCrashServer":
        for ps in it.find("Properties").findall("ProtectedString"):
            if ps.get("name") == "Source":
                ps.text = SERVER
                n += 1
print("updated FlyCrashServer", n)
assert n == 1
tree.write(PLACE, encoding="utf-8", xml_declaration=True)
assert sha(SRC216) == before
print("rewrote", PLACE, PLACE.stat().st_size)

# re-read stamp and hangar spend from place
tree = ET.parse(PLACE)
for it in tree.getroot().iter("Item"):
    if it.get("class") == "Script" and item_name(it) == "FlyCrashServer":
        for ps in it.find("Properties").findall("ProtectedString"):
            if ps.get("name") == "Source":
                src = ps.text or ""
                print("place hangar double", 'showSpend(p, price, "Покупка")' in src)
                print("place hangar spend", 'showSpend(p, price, name)' in src)
                print("place passport", "givePassportProp" in src)
print("xml root ok", ET.parse(PLACE).getroot().tag)
