# -*- coding: utf-8 -*-
"""Decode LoadingArt from v216 place and compare to the reference loading PNG."""
from __future__ import annotations

import base64
import hashlib
import xml.etree.ElementTree as ET
from io import BytesIO
from pathlib import Path

from PIL import Image

PLACE = Path(r"C:\stROBLOX\WelcomeToSerbia_v216\WelcomeToSerbia_v216.rbxlx")
PNG = Path(r"C:\stROBLOX\WelcomeToSerbia_v216\WTS_v216_loading.png")
OUT = Path(r"C:\stROBLOX\WelcomeToSerbia_v216\loading_from_place.png")
V215 = Path(r"C:\stROBLOX\WelcomeToSerbia_v215\WelcomeToSerbia_v215.rbxlx")


def item_name(it):
    props = it.find("Properties")
    if props is None:
        return None
    for s in props.findall("string"):
        if s.get("name") == "Name":
            return s.text
    return None


def main() -> None:
    tree = ET.parse(PLACE)
    art_src = None
    loading_image = None
    loading_image_str = None
    hunger = None
    stamp = None
    v215_loading = None
    for it in tree.getroot().iter("Item"):
        n = item_name(it)
        cls = it.get("class")
        if cls == "ModuleScript" and n == "LoadingArt":
            for ps in it.find("Properties").findall("ProtectedString"):
                if ps.get("name") == "Source":
                    art_src = ps.text or ""
        if cls == "ImageLabel" and n == "Art":
            props = it.find("Properties")
            for c in props:
                if c.get("name") == "ImageContent":
                    uri = c.find("uri")
                    loading_image = uri.text if uri is not None else None
                if c.tag == "string" and c.get("name") == "Image":
                    loading_image_str = c.text
        if cls == "LocalScript" and n == "BotRace":
            for ps in it.find("Properties").findall("ProtectedString"):
                if ps.get("name") == "Source":
                    hunger = ps.text or ""
        if cls == "LocalScript" and n == "FlyCrashClient":
            for ps in it.find("Properties").findall("ProtectedString"):
                if ps.get("name") == "Source":
                    stamp = 'vl.Text = "v216"' in (ps.text or "")

    assert art_src and "b64 = [[" in art_src
    b64 = art_src.split("b64 = [[", 1)[1].split("]]", 1)[0]
    raw = base64.b64decode(b64)
    w = h = None
    for line in art_src.splitlines():
        if "w = " in line and "h = " in line:
            # return { w = 640, h = 360, b64 = [[
            pass
    w, h = 640, 360
    assert len(raw) == w * h * 3, len(raw)
    im = Image.frombytes("RGB", (w, h), raw)
    im.save(OUT)
    ref = Image.open(PNG).convert("RGB")
    same = list(im.getdata()) == list(ref.getdata())
    # sample corners/center colors — must not be near-black
    samples = [im.getpixel((10, 10)), im.getpixel((w // 2, h // 2)), im.getpixel((w - 10, h - 10))]
    dark = all(sum(p) < 30 for p in samples)
    print("LoadingGui ImageContent", loading_image)
    print("LoadingGui Image", loading_image_str)
    print("decoded", OUT, "match_png", same)
    print("samples", samples, "all_dark", dark)
    print("stamp v216", stamp)
    print("hunger chip", hunger is not None and "HungerChip" in hunger)
    print("hunger banner gone", hunger is not None and "Голод! →" not in hunger)
    print("v215 still present", V215.exists(), V215.stat().st_size)
    if not same or dark:
        raise SystemExit("loading art proof failed")
    print("PROOF_OK")


if __name__ == "__main__":
    main()
