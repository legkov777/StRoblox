# -*- coding: utf-8 -*-
"""Bake WelcomeToSerbia_v220 from untouched v219."""
from __future__ import annotations

import hashlib
import shutil
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

ROOT = Path(r"C:\stROBLOX")
SRC = ROOT / "WelcomeToSerbia_v219" / "WelcomeToSerbia_v219.rbxlx"
OUT_DIR = ROOT / "WelcomeToSerbia_v220"
OUT = OUT_DIR / "WelcomeToSerbia_v220.rbxlx"
EXTRACT = OUT_DIR / "_extract"
V219_SHA = "2ad8199e15978cf60505b02c95bd742090ee02602e1126ad8854e4ef4283d963"
SCRIPTS = ("FlyCrashClient", "BotRace", "LoadingScript")


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def item_name(it: ET.Element) -> str | None:
    props = it.find("Properties")
    if props is None:
        return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None


def set_source(it: ET.Element, source: str) -> bool:
    props = it.find("Properties")
    if props is None:
        return False
    for ps in props.findall("ProtectedString"):
        if ps.get("name") == "Source":
            ps.text = source
            return True
    return False


def unique_ids(root: ET.Element) -> list[str]:
    ids = []
    for el in root.iter():
        uid = el.get("UniqueId") or el.get("uniqueId")
        if uid:
            ids.append(uid)
        props = el.find("Properties")
        if props is None:
            continue
        for child in props:
            if child.get("name") == "UniqueId" and child.text:
                ids.append(child.text)
    return ids


def script_sources(root: ET.Element) -> dict[str, str]:
    scripts = {}
    for it in root.iter("Item"):
        n = item_name(it)
        if n in SCRIPTS:
            for ps in it.find("Properties").findall("ProtectedString"):
                if ps.get("name") == "Source":
                    scripts[n] = ps.text or ""
    return scripts


def main() -> None:
    before = sha256(SRC)
    if before != V219_SHA:
        raise SystemExit("v219 hash changed: " + before)
    sources = {n: (EXTRACT / f"{n}.lua").read_text(encoding="utf-8") for n in SCRIPTS}
    assert 'vl.Text = "v220"' in sources["FlyCrashClient"]
    assert sources["FlyCrashClient"].count("local tapHint") == 1
    assert "Вызвать транспорт" in sources["FlyCrashClient"]
    assert "ImageTransparency = 1" in sources["LoadingScript"]
    assert "TouchEnabled" in sources["BotRace"]
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    shutil.copy2(SRC, OUT)
    print("parse")
    tree = ET.parse(OUT)
    root = tree.getroot()
    updated = {k: 0 for k in sources}
    for it in root.iter("Item"):
        n = item_name(it)
        if it.get("class") in ("Script", "LocalScript", "ModuleScript") and n in sources:
            if set_source(it, sources[n]):
                updated[n] += 1
                print("updated", n, updated[n])
    missing = [k for k, v in updated.items() if v < 1]
    if missing:
        raise SystemExit("not updated: " + ", ".join(missing))
    tree.write(OUT, encoding="utf-8", xml_declaration=True)
    if sha256(SRC) != before:
        raise SystemExit("v219 changed")
    tree = ET.parse(OUT)
    root = tree.getroot()
    assert root.tag == "roblox"
    ids = unique_ids(root)
    dup = [k for k, n in Counter(ids).items() if n > 1]
    print("uniqueIds", len(ids), "dups", len(dup))
    if dup:
        raise SystemExit("duplicate UniqueId")
    scripts = script_sources(root)
    for name, src in sources.items():
        if scripts.get(name) != src:
            raise SystemExit("source mismatch " + name)
        print("source ok", name)
    checks = {
        "stamp": 'vl.Text = "v220"' in scripts["FlyCrashClient"],
        "no v219 stamp": 'vl.Text = "v219"' not in scripts["FlyCrashClient"],
        "call kept in more": "Вызвать транспорт" in scripts["FlyCrashClient"],
        "hangar touch layout": "strip.Position = UDim2.new(0, 16, 1, -128)" in scripts["FlyCrashClient"],
        "tap only when ready": "if not ready then return end" in scripts["FlyCrashClient"],
        "loading hides checker": "art.ImageTransparency = 1" in scripts["LoadingScript"],
        "map touch": 'btn.Position = UDim2.new(1, -216, 0, 10)' in scripts["BotRace"],
        "taxi touch": 'call.Position = UDim2.new(1, -148, 0, 10)' in scripts["BotRace"],
    }
    ok = True
    for k, v in checks.items():
        print(("OK  " if v else "FAIL"), k)
        ok = ok and v
    print("v219 untouched", sha256(SRC) == before)
    print("wrote", OUT, OUT.stat().st_size)
    if not ok:
        raise SystemExit("VERIFY_FAILED")
    print("ALL_OK")


if __name__ == "__main__":
    main()
