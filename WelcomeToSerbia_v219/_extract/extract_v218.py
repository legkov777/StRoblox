# -*- coding: utf-8 -*-
import hashlib
import xml.etree.ElementTree as ET
from pathlib import Path

PLACE = Path(r"C:\stROBLOX\WelcomeToSerbia_v218\WelcomeToSerbia_v218.rbxlx")
OUT = Path(r"C:\stROBLOX\WelcomeToSerbia_v219\_extract")
WANT = {
    "FlyCrashClient", "BotRace", "ShopService", "MapFeatures", "ShopCatalog",
    "FlyCrashServer", "BotPilots", "WorldBuilder",
}


def item_name(it):
    props = it.find("Properties")
    if props is None:
        return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None


def prop_text(props, tag, name):
    if props is None:
        return None
    for el in props.findall(tag):
        if el.get("name") == name:
            return el
    return None


print("sha", hashlib.sha256(PLACE.read_bytes()).hexdigest())
print("parse", PLACE)
tree = ET.parse(PLACE)
root = tree.getroot()
found = {}
spawns = []
for it in root.iter("Item"):
    n = item_name(it)
    cls = it.get("class")
    if cls in ("Script", "LocalScript", "ModuleScript") and n in WANT and n not in found:
        for ps in it.find("Properties").findall("ProtectedString"):
            if ps.get("name") == "Source":
                found[n] = ps.text or ""
                break
    if n in ("Spawn", "CityTerminal", "CityApron") or cls == "SpawnLocation":
        props = it.find("Properties")
        cf = prop_text(props, "CoordinateFrame", "CFrame")
        pos = None
        if cf is not None:
            x = cf.find("X")
            y = cf.find("Y")
            z = cf.find("Z")
            if x is not None:
                pos = (x.text, y.text, z.text)
        spawns.append((cls, n, pos))

missing = WANT - set(found)
if missing:
    raise SystemExit("missing " + str(missing))
OUT.mkdir(parents=True, exist_ok=True)
for n, t in found.items():
    (OUT / f"{n}.lua").write_text(t, encoding="utf-8")
    print("wrote", n, len(t))
assert 'vl.Text = "v218"' in found["FlyCrashClient"]
print("spawns:")
for row in spawns[:40]:
    print(row)
print("spawn count", len(spawns))
print("ok")
