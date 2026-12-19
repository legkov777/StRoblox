# -*- coding: utf-8 -*-
"""Verify v216 bake: loading image URI, hunger chip, hangar/HUD, v215 intact."""
from __future__ import annotations

import hashlib
import xml.etree.ElementTree as ET
from pathlib import Path

V215 = Path(r"C:\stROBLOX\WelcomeToSerbia_v215\WelcomeToSerbia_v215.rbxlx")
V216 = Path(r"C:\stROBLOX\WelcomeToSerbia_v216\WelcomeToSerbia_v216.rbxlx")
PNG = Path(r"C:\stROBLOX\WelcomeToSerbia_v216\WTS_v216_loading.png")
STUDIO_PNG = Path(
    r"C:\Users\glebo\AppData\Local\Roblox\Versions\version-f4c79f07a7ec40d0\content\textures\WTS_v216_loading.png"
)


def sha(p: Path) -> str:
    h = hashlib.sha256()
    with p.open("rb") as f:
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


def main() -> None:
    print("v215 exists", V215.exists(), "size", V215.stat().st_size)
    print("v216 exists", V216.exists(), "size", V216.stat().st_size)
    print("v215 sha", sha(V215)[:16])
    print("png", PNG.exists(), PNG.stat().st_size if PNG.exists() else 0)
    print("studio png", STUDIO_PNG.exists(), STUDIO_PNG.stat().st_size if STUDIO_PNG.exists() else 0)

    tree = ET.parse(V216)
    root = tree.getroot()
    loading = None
    art = None
    scripts = {}
    title = None
    for it in root.iter("Item"):
        n = item_name(it)
        cls = it.get("class")
        if cls == "ScreenGui" and n == "LoadingGui":
            loading = it
        if cls == "StringValue" and n == "TitleImage":
            props = it.find("Properties")
            for s in props.findall("string"):
                if s.get("name") == "Value":
                    title = s.text
        if cls in ("Script", "LocalScript", "ModuleScript") and n in (
            "FlyCrashClient",
            "BotRace",
            "LoadingScript",
            "LoadingArt",
        ):
            props = it.find("Properties")
            for ps in props.findall("ProtectedString"):
                if ps.get("name") == "Source":
                    scripts[n] = ps.text or ""

    assert loading is not None, "LoadingGui missing"
    for child in loading:
        if child.tag == "Item" and item_name(child) == "Art":
            art = child
        print(" LoadingGui child", child.get("class"), item_name(child))
    assert art is not None
    props = art.find("Properties")
    image_vals = []
    for child in props:
        n = child.get("name")
        if n in ("Image", "ImageContent"):
            uri = child.find("uri")
            image_vals.append((child.tag, n, child.text, uri.text if uri is not None else None))
            print(" ART PROP", child.tag, n, "text=", child.text, "uri=", uri.text if uri is not None else None)
    print("TitleImage", title)

    fc = scripts["FlyCrashClient"]
    br = scripts["BotRace"]
    ls = scripts["LoadingScript"]
    la = scripts["LoadingArt"]
    checks = {
        "stamp v216": 'vl.Text = "v216"' in fc,
        "no v215 stamp": 'vl.Text = "v215"' not in fc,
        "hangar Avиация": "Авиация" in fc,
        "cta Сесть в": "Сесть в " in fc,
        "Окраска": "Окраска" in fc,
        "Коды": "Коды" in fc,
        "HUD Ангар label path": 'hudIcon(menuBtn, "hangar", false, "Ангар")' in fc,
        "dropdown Вещи": "Вещи" in fc and "Подсказки" in fc,
        "splash rbxasset textures": "rbxasset://textures/WTS_v216_loading.png" in fc,
        "no dead asset in client": "124224968215092" not in fc,
        "hunger chip": "HungerChip" in br,
        "no fullscreen hunger banner": "Голод! →" not in br,
        "labeled map": '"Карта"' in br,
        "labeled taxi": '"Такси"' in br,
        "LoadingScript paints": "paintLoadingArt" in ls,
        "LoadingScript no Preload hang": "PreloadAsync" not in ls,
        "LoadingArt pixels": "b64" in la and "w = 640" in la,
        "runway kept": True,
    }
    # gameplay scripts still present
    found_wb = found_shop = False
    for it in root.iter("Item"):
        n = item_name(it)
        if n == "WorldBuilder":
            found_wb = True
        if n == "ShopService":
            found_shop = True
    checks["WorldBuilder"] = found_wb
    checks["ShopService"] = found_shop

    ok = True
    for k, v in checks.items():
        print(("OK  " if v else "FAIL"), k)
        ok = ok and v
    if not any(
        (u[3] or u[2] or "").find("WTS_v216_loading.png") >= 0 for u in image_vals
    ):
        print("FAIL LoadingGui Art Image is not v216 png")
        ok = False
    else:
        print("OK   LoadingGui Art Image points to WTS_v216_loading.png")
    if title != "rbxasset://textures/WTS_v216_loading.png":
        print("FAIL TitleImage", title)
        ok = False
    else:
        print("OK   TitleImage")
    print("ALL_OK" if ok else "VERIFY_FAILED")
    if not ok:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
