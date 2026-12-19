# -*- coding: utf-8 -*-
"""Resize loading-art.jpg, write PNG + RGB pixel pack for Studio/EditableImage."""
from __future__ import annotations

import base64
from pathlib import Path

from PIL import Image

SRC = Path(
    r"C:\Users\glebo\AppData\Local\Cursor\AgentStores"
    r"\cursor_agent_stores\bc-04d95460-4a09-4a7e-9c65-0493b9fc0b05"
    r"\files\internal\refs\loading-art.jpg"
)
OUT_DIR = Path(r"C:\stROBLOX\WelcomeToSerbia_v216")
PNG_NAME = "WTS_v216_loading.png"
W, H = 640, 360


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    im = Image.open(SRC).convert("RGB").resize((W, H), Image.Resampling.LANCZOS)
    png = OUT_DIR / PNG_NAME
    im.save(png, "PNG", optimize=True)
    raw = im.tobytes()
    b64 = base64.b64encode(raw).decode("ascii")
    lua = (
        "-- RGB pixels of loading-art.jpg (zombie airport escape)\n"
        f"return {{ w = {W}, h = {H}, b64 = [[{b64}]] }}\n"
    )
    (OUT_DIR / "LoadingArt.lua").write_text(lua, encoding="utf-8")
    print("png", png, png.stat().st_size, "rgb", len(raw), "b64", len(b64))

    studio_versions = Path(r"C:\Users\glebo\AppData\Local\Roblox\Versions")
    copied = 0
    if studio_versions.exists():
        for ver in studio_versions.iterdir():
            tex = ver / "content" / "textures"
            if tex.is_dir():
                dest = tex / PNG_NAME
                dest.write_bytes(png.read_bytes())
                print("studio", dest)
                copied += 1
    print("studio copies", copied)


if __name__ == "__main__":
    main()
