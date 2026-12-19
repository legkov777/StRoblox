# -*- coding: utf-8 -*-
"""Bake WelcomeToSerbia_v221 from untouched v220."""
from __future__ import annotations

import hashlib
import shutil
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

ROOT = Path(r"C:\stROBLOX")
SRC = ROOT / "WelcomeToSerbia_v220" / "WelcomeToSerbia_v220.rbxlx"
OUT_DIR = ROOT / "WelcomeToSerbia_v221"
OUT = OUT_DIR / "WelcomeToSerbia_v221.rbxlx"
EXTRACT = OUT_DIR / "_extract"
V220_SHA = "b7375e213f2a4585a85dc4c076a70e52cee3fab21008cacf33f5688ef2f19b72"
SCRIPTS = ("FlyCrashClient", "BotRace", "LoadingScript", "BotPilots", "FlyCrashServer")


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
            props = it.find("Properties")
            if props is None:
                continue
            for ps in props.findall("ProtectedString"):
                if ps.get("name") == "Source":
                    scripts[n] = ps.text or ""
    return scripts


def patch_loading_art(root: ET.Element) -> bool:
    def walk(it: ET.Element, path: str) -> bool:
        n = item_name(it) or "?"
        here = path + "/" + n
        if n == "Art" and here.endswith("/LoadingGui/Art"):
            props = it.find("Properties")
            if props is None:
                return False
            for child in props:
                if child.get("name") == "ImageTransparency":
                    child.text = "1"
                if child.get("name") == "BackgroundTransparency":
                    child.text = "0"
                if child.get("name") == "BackgroundColor3":
                    r, g, b = child.find("R"), child.find("G"), child.find("B")
                    if r is not None:
                        r.text = str(42 / 255)
                    if g is not None:
                        g.text = str(28 / 255)
                    if b is not None:
                        b.text = str(18 / 255)
            return True
        for ch in it.findall("Item"):
            if walk(ch, here):
                return True
        return False

    for it in root.findall("Item"):
        if walk(it, ""):
            return True
    return False


def main() -> None:
    before = sha256(SRC)
    if before != V220_SHA:
        raise SystemExit("v220 hash changed: " + before)
    sources = {n: (EXTRACT / f"{n}.lua").read_text(encoding="utf-8") for n in SCRIPTS}
    assert 'vl.Text = "v221"' in sources["FlyCrashClient"]
    assert 'vl.Text = "v220"' not in sources["FlyCrashClient"]
    assert "{ cap = 1, idle = 0, x = 40" in sources["BotPilots"]
    assert "{ cap = 6, idle = 0, x = 40" not in sources["BotPilots"]
    assert 'prompt.ActionText = f.isHeli and "Сесть" or "Сесть пассажиром"' in sources["FlyCrashServer"]
    assert "ЗАГРУЗКА РЕЙСА" in sources["LoadingScript"]
    assert "dressVeh" in sources["FlyCrashClient"]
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
    if not patch_loading_art(root):
        raise SystemExit("LoadingGui/Art not patched")
    print("patched LoadingGui/Art")
    tree.write(OUT, encoding="utf-8", xml_declaration=True)
    if sha256(SRC) != before:
        raise SystemExit("v220 changed")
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
        "stamp": 'vl.Text = "v221"' in scripts["FlyCrashClient"],
        "lobby cap 1": "{ cap = 1, idle = 0, x = 40" in scripts["BotPilots"],
        "heli sit": 'f.isHeli and "Сесть"' in scripts["FlyCrashServer"],
        "loading progress": "ЗАГРУЗКА РЕЙСА" in scripts["LoadingScript"],
        "icons": "dressVeh" in scripts["FlyCrashClient"],
        "handlers kept": 'FireServer("gear")' in scripts["FlyCrashClient"] and 'FireServer("nitro")' in scripts["FlyCrashClient"],
    }
    ok = True
    for k, v in checks.items():
        print(("OK  " if v else "FAIL"), k)
        ok = ok and v
    print("v220 untouched", sha256(SRC) == before)
    print("wrote", OUT, OUT.stat().st_size)
    if not ok:
        raise SystemExit("VERIFY_FAILED")
    print("ALL_OK")


if __name__ == "__main__":
    main()
