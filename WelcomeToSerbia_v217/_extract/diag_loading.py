# -*- coding: utf-8 -*-
"""Simulate v216 Lua LoadingArt decoder and compare to PNG; also nearest-upscale."""
from __future__ import annotations
import base64
from pathlib import Path
from PIL import Image

ART = Path(r"C:\stROBLOX\WelcomeToSerbia_v217\_extract\LoadingArt.lua").read_text(encoding="utf-8")
PNG = Path(r"C:\stROBLOX\WelcomeToSerbia_v216\WTS_v216_loading.png")
OUT = Path(r"C:\stROBLOX\WelcomeToSerbia_v217\_extract")

# parse pack like Lua
assert "w = 640" in ART and "h = 360" in ART
data = ART.split("b64 = [[", 1)[1].split("]]", 1)[0]
print("b64 len", len(data), "mod4", len(data) % 4)

alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
map_ = {ord(alphabet[i]): i for i in range(len(alphabet))}
n = len(data)
outLen = (n * 3) // 4
raw = bytearray(outLen)
o = 0
i = 0  # python 0-based
# Lua is 1-based; emulate
src = data.encode("ascii")
i = 1
while i <= n:
    def b(k):
        if 1 <= k <= n:
            return map_.get(src[k-1], 0)
        return 0
    a = b(i); bb = b(i+1); c = b(i+2); d = b(i+3)
    if o < outLen:
        raw[o] = ((a << 2) | (bb >> 4)) & 255
        o += 1
    ch2 = data[i+1:i+2] if i+1 <= n else ""  # Lua i+2 is 1-based index i+1 in 0-based? 
    # Lua: string.sub(data, i+2, i+2) with i 1-based → python index i+1
    lua_i = i
    sub2 = data[lua_i+1:lua_i+2]  # i+2 in 1-based = index lua_i+1
    sub3 = data[lua_i+2:lua_i+3]
    if sub2 != "=":
        if o < outLen:
            raw[o] = (((bb << 4) | (c >> 2)) & 255)
            o += 1
        else:
            o += 1
    if sub3 != "=":
        if o < outLen:
            raw[o] = (((c << 6) | d) & 255)
            o += 1
        else:
            o += 1
    i += 4

print("lua-sim wrote", o, "expected", 640*360*3)
py = base64.b64decode(data)
print("py decode len", len(py), "match lua", bytes(raw[:len(py)]) == py)
im_lua = Image.frombytes("RGB", (640, 360), bytes(raw[:640*360*3]))
im_png = Image.open(PNG).convert("RGB")
print("lua vs png", list(im_lua.getdata()) == list(im_png.getdata()))
im_lua.save(OUT / "v216_lua_decode.png")

# nearest-neighbor fullscreen: this is the "squares" look if ResampleMode were pixelated
nn = im_lua.resize((1920, 1080), Image.Resampling.NEAREST)
nn.save(OUT / "v216_nearest_1080.png")
bl = im_lua.resize((1920, 1080), Image.Resampling.BILINEAR)
bl.save(OUT / "v216_bilinear_1080.png")

# missing-image checkerboard mock
chk = Image.new("RGB", (1920, 1080), (40, 40, 40))
px = chk.load()
for y in range(1080):
    for x in range(1920):
        if ((x // 32) + (y // 32)) % 2 == 0:
            px[x, y] = (90, 90, 90)
        else:
            px[x, y] = (50, 50, 50)
chk.save(OUT / "missing_texture_checker.png")
print("samples lua", im_lua.getpixel((10,10)), im_lua.getpixel((320,180)), im_lua.getpixel((630,350)))
print("ok")
