# -*- coding: utf-8 -*-
import xml.etree.ElementTree as ET
from pathlib import Path
from collections import Counter

PLACE = Path(r"C:\stROBLOX\WelcomeToSerbia_v217\WelcomeToSerbia_v217.rbxlx")
tree = ET.parse(PLACE)
root = tree.getroot()
assert root.tag == "roblox"
uids = []
refs = []
for it in root.iter("Item"):
    refs.append(it.get("referent"))
    props = it.find("Properties")
    if props is None:
        continue
    for u in props.findall("UniqueId"):
        if u.get("name") == "UniqueId" and u.text and u.text != "00000000000000000000000000000000":
            uids.append(u.text)
dup_uid = [k for k,v in Counter(uids).items() if v>1]
dup_ref = [k for k,v in Counter(refs).items() if v>1]
print("items", len(refs), "uniqueids", len(uids), "dup_uid", len(dup_uid), "dup_ref", len(dup_ref))
if dup_uid[:5]:
    print("sample dup uid", dup_uid[:5])
if dup_ref[:5]:
    print("sample dup ref", dup_ref[:5])

def item_name(it):
    props = it.find("Properties")
    if props is None: return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None

# confirm baked LoadingScript
for it in root.iter("Item"):
    if it.get("class") == "LocalScript" and item_name(it) == "LoadingScript":
        src = None
        for ps in it.find("Properties").findall("ProtectedString"):
            if ps.get("name") == "Source":
                src = ps.text or ""
        print("LoadingScript has paint", "paintLoadingArt" in src)
        print("LoadingScript rbxasset", "rbxasset://textures" in src)
        print("LoadingScript empty Image", 'art.Image = ""' in src)
        break
print("file starts", PLACE.read_bytes()[:80])
print("size", PLACE.stat().st_size)
