# -*- coding: utf-8 -*-
import hashlib
import xml.etree.ElementTree as ET
from pathlib import Path

PLACE = Path(r"C:\stROBLOX\WelcomeToSerbia_v220\WelcomeToSerbia_v220.rbxlx")
OUT = Path(r"C:\stROBLOX\WelcomeToSerbia_v221\_extract")
WANT = {
    "FlyCrashClient", "BotRace", "LoadingScript", "BotPilots", "FlyCrashServer",
    "OutbreakServer", "TrafficServer", "WorldBuilder", "MapFeatures",
}


def item_name(it):
    props = it.find("Properties")
    if props is None:
        return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None


print("sha", hashlib.sha256(PLACE.read_bytes()).hexdigest())
print("size", PLACE.stat().st_size)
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
OUT.mkdir(parents=True, exist_ok=True)
for n, t in found.items():
    (OUT / f"{n}.lua").write_text(t, encoding="utf-8")
    print("wrote", n, len(t))
assert 'vl.Text = "v220"' in found["FlyCrashClient"]
print("ok")
