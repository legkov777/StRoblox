# -*- coding: utf-8 -*-
import xml.etree.ElementTree as ET
from pathlib import Path
PLACE = Path(r"C:\stROBLOX\WelcomeToSerbia_v217\WelcomeToSerbia_v217.rbxlx")
OUT = Path(r"C:\stROBLOX\WelcomeToSerbia_v218\_extract")
WANT = {"FlyCrashClient", "BotRace", "ShopService", "MapFeatures", "ShopCatalog"}

def item_name(it):
    props = it.find("Properties")
    if props is None: return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None

print("parse", PLACE)
tree = ET.parse(PLACE)
found = {}
for it in tree.getroot().iter("Item"):
    if it.get("class") not in ("Script", "LocalScript", "ModuleScript"):
        continue
    n = item_name(it)
    if n in WANT and n not in found:
        for ps in it.find("Properties").findall("ProtectedString"):
            if ps.get("name") == "Source":
                found[n] = ps.text or ""
                break
missing = WANT - set(found)
if missing:
    raise SystemExit("missing " + str(missing))
for n, t in found.items():
    (OUT / f"{n}.lua").write_text(t, encoding="utf-8")
    print("wrote", n, len(t))
assert 'vl.Text = "v217"' in found["FlyCrashClient"]
assert "Взять еду в сумку" in found["MapFeatures"]
print("ok")
