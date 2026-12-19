# -*- coding: utf-8 -*-
import hashlib
import xml.etree.ElementTree as ET
from pathlib import Path

def sha(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for c in iter(lambda: f.read(1 << 20), b""):
            h.update(c)
    return h.hexdigest()

def name(it):
    props = it.find("Properties")
    if props is None:
        return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text

v220 = Path(r"C:\stROBLOX\WelcomeToSerbia_v220\WelcomeToSerbia_v220.rbxlx")
v221 = Path(r"C:\stROBLOX\WelcomeToSerbia_v221\WelcomeToSerbia_v221.rbxlx")
print("v220", sha(v220), v220.stat().st_size)
print("v221", sha(v221), v221.stat().st_size)

tree = ET.parse(v221)
root = tree.getroot()
print("root", root.tag)
found = {}
art = None

def walk(it, path=""):
    global art
    n = name(it) or "?"
    here = path + "/" + n
    if n in ("FlyCrashClient", "LoadingScript", "BotPilots", "FlyCrashServer", "BotRace") and it.get("class") in ("Script", "LocalScript", "ModuleScript"):
        for ps in it.find("Properties").findall("ProtectedString"):
            if ps.get("name") == "Source":
                found[n] = ps.text or ""
    if n == "Art" and here.endswith("/LoadingGui/Art"):
        art = it
    for ch in it.findall("Item"):
        walk(ch, here)

for it in root.findall("Item"):
    walk(it)
print("scripts", sorted(found))
print("stamp", 'vl.Text = "v221"' in found["FlyCrashClient"])
print("cap1", "{ cap = 1, idle = 0, x = 40" in found["BotPilots"])
print("cap6", "{ cap = 6" in found["BotPilots"])
print("heli", 'f.isHeli and "Сесть"' in found["FlyCrashServer"])
print("load ui", "LoadText" in found["LoadingScript"], "spawn", "task.spawn" in found["LoadingScript"])
print("icons", "dressVeh" in found["FlyCrashClient"])
print("gear handler", 'FireServer("gear")' in found["FlyCrashClient"])
print("nitro handler", 'FireServer("nitro")' in found["FlyCrashClient"])
props = art.find("Properties")
for c in props:
    if c.get("name") in ("ImageTransparency", "BackgroundTransparency", "BackgroundColor3", "Image"):
        print(c.get("name"), ET.tostring(c, encoding="unicode")[:220])
