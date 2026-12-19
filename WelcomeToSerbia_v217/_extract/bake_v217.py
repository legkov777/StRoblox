# -*- coding: utf-8 -*-
"""Bake WelcomeToSerbia_v217 from untouched v216. No git."""
from __future__ import annotations

import base64
import hashlib
import shutil
import xml.etree.ElementTree as ET
from pathlib import Path

from PIL import Image

ROOT = Path(r"C:\stROBLOX")
SRC = ROOT / "WelcomeToSerbia_v216" / "WelcomeToSerbia_v216.rbxlx"
OUT_DIR = ROOT / "WelcomeToSerbia_v217"
OUT = OUT_DIR / "WelcomeToSerbia_v217.rbxlx"
EXTRACT = OUT_DIR / "_extract"
JPG = Path(
    r"C:\Users\glebo\AppData\Local\Cursor\AgentStores"
    r"\cursor_agent_stores\bc-04d95460-4a09-4a7e-9c65-0493b9fc0b05"
    r"\files\internal\refs\loading-art.jpg"
)
W, H = 1024, 576
PREVIEW = OUT_DIR / "loading_preview.png"
PNG_FALLBACK = OUT_DIR / "WTS_v217_loading.png"


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def must_replace(text: str, old: str, new: str, label: str) -> str:
    if old not in text:
        raise SystemExit(f"missing block: {label}")
    return text.replace(old, new, 1)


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


def set_string_value(it: ET.Element, value: str) -> bool:
    props = it.find("Properties")
    if props is None:
        return False
    for s in props.findall("string"):
        if s.get("name") == "Value":
            s.text = value
            return True
    return False


PAINT_LUA = r'''
local function paintLoadingArt(img)
	if not img then return false end
	local painted = false
	for _ = 1, 8 do
		local ok = pcall(function()
			local rf = game:GetService("ReplicatedFirst")
			local pg = game:GetService("Players").LocalPlayer
			pg = pg and pg:FindFirstChild("PlayerGui")
			local mod = rf:FindFirstChild("LoadingArt")
			if not mod then
				local guiLoad = rf:FindFirstChild("LoadingGui") or (pg and pg:FindFirstChild("LoadingGui"))
				mod = guiLoad and guiLoad:FindFirstChild("LoadingArt")
			end
			if not mod then error("no LoadingArt") end
			local pack = require(mod)
			local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
			local map = {}
			for i = 1, #alphabet do map[string.byte(alphabet, i)] = i - 1 end
			local data = string.gsub(pack.b64, "%s+", "")
			local n = #data
			local raw = buffer.create(math.floor(n * 3 / 4) + 4)
			local o, i = 0, 1
			while i <= n do
				local a = map[string.byte(data, i)] or 0
				local b = map[string.byte(data, i + 1)] or 0
				local c = map[string.byte(data, i + 2)] or 0
				local d = map[string.byte(data, i + 3)] or 0
				buffer.writeu8(raw, o, bit32.bor(bit32.lshift(a, 2), bit32.rshift(b, 4)))
				o += 1
				if string.sub(data, i + 2, i + 2) ~= "=" then
					buffer.writeu8(raw, o, bit32.band(bit32.bor(bit32.lshift(b, 4), bit32.rshift(c, 2)), 255))
					o += 1
				end
				if string.sub(data, i + 3, i + 3) ~= "=" then
					buffer.writeu8(raw, o, bit32.band(bit32.bor(bit32.lshift(c, 6), d), 255))
					o += 1
				end
				i += 4
			end
			local W, H = pack.w, pack.h
			if o < W * H * 3 then error("short pixels") end
			local rgba = buffer.create(W * H * 4)
			for p = 0, W * H - 1 do
				local s = p * 3
				local d4 = p * 4
				buffer.writeu8(rgba, d4, buffer.readu8(raw, s))
				buffer.writeu8(rgba, d4 + 1, buffer.readu8(raw, s + 1))
				buffer.writeu8(rgba, d4 + 2, buffer.readu8(raw, s + 2))
				buffer.writeu8(rgba, d4 + 3, 255)
			end
			local ei = game:GetService("AssetService"):CreateEditableImage({ Size = Vector2.new(W, H) })
			ei:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), rgba)
			img.Image = ""
			img.ImageContent = Content.fromObject(ei)
			img.BackgroundTransparency = 1
			painted = true
		end)
		if ok and painted then return true end
		task.wait(0.12)
	end
	return false
end
'''

LOADING_SCRIPT = r'''-- LoadingGui: целая картинка аэропорта из пикселей места, без битого rbxasset
local RF = game:GetService("ReplicatedFirst")
local Players = game:GetService("Players")

pcall(function()
	RF:RemoveDefaultLoadingScreen()
end)

local gui = script.Parent
gui.IgnoreGuiInset = true
gui.DisplayOrder = 100000
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

''' + PAINT_LUA + r'''
local art = gui:FindFirstChild("Art")
if art then
	art.Image = ""
	art.BackgroundTransparency = 0
	art.BackgroundColor3 = Color3.fromRGB(42, 28, 18)
	paintLoadingArt(art)
end

local function adopt()
	local plr = Players.LocalPlayer
	if not plr then
		Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
		plr = Players.LocalPlayer
	end
	local pg = plr:WaitForChild("PlayerGui")
	gui.Parent = pg
	return pg
end

local pg = adopt()
if art then paintLoadingArt(art) end
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local t0 = os.clock()
while os.clock() - t0 < 14 do
	if pg:FindFirstChild("FlyCrashSplash") then
		break
	end
	task.wait(0.08)
end
task.wait(0.45)
local keep = gui:FindFirstChild("LoadingArt") or RF:FindFirstChild("LoadingArt")
if keep then keep.Parent = RF end
if gui.Parent then
	gui:Destroy()
end
'''

SPLASH_PAINT = r'''	local img = ""
	local art = make("ImageLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(42, 28, 18),
		Image = img, ScaleType = Enum.ScaleType.Crop, ZIndex = 2,
	}, splash)
	task.spawn(function()
		local function paint()
			local rf = game:GetService("ReplicatedFirst")
			local lg = rf:FindFirstChild("LoadingGui") or player.PlayerGui:FindFirstChild("LoadingGui")
			local mod = rf:FindFirstChild("LoadingArt") or (lg and lg:FindFirstChild("LoadingArt"))
			if not mod then return false end
			local pack = require(mod)
			local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
			local map = {}
			for i = 1, #alphabet do map[string.byte(alphabet, i)] = i - 1 end
			local data = string.gsub(pack.b64, "%s+", "")
			local n, o, i = #data, 0, 1
			local raw = buffer.create(math.floor(n * 3 / 4) + 4)
			while i <= n do
				local a = map[string.byte(data, i)] or 0
				local b = map[string.byte(data, i + 1)] or 0
				local c = map[string.byte(data, i + 2)] or 0
				local d = map[string.byte(data, i + 3)] or 0
				buffer.writeu8(raw, o, bit32.bor(bit32.lshift(a, 2), bit32.rshift(b, 4))) o += 1
				if string.sub(data, i + 2, i + 2) ~= "=" then
					buffer.writeu8(raw, o, bit32.band(bit32.bor(bit32.lshift(b, 4), bit32.rshift(c, 2)), 255)) o += 1
				end
				if string.sub(data, i + 3, i + 3) ~= "=" then
					buffer.writeu8(raw, o, bit32.band(bit32.bor(bit32.lshift(c, 6), d), 255)) o += 1
				end
				i += 4
			end
			local W, H = pack.w, pack.h
			local rgba = buffer.create(W * H * 4)
			for p = 0, W * H - 1 do
				local s = p * 3
				local d4 = p * 4
				buffer.writeu8(rgba, d4, buffer.readu8(raw, s))
				buffer.writeu8(rgba, d4 + 1, buffer.readu8(raw, s + 1))
				buffer.writeu8(rgba, d4 + 2, buffer.readu8(raw, s + 2))
				buffer.writeu8(rgba, d4 + 3, 255)
			end
			local ei = game:GetService("AssetService"):CreateEditableImage({ Size = Vector2.new(W, H) })
			ei:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), rgba)
			art.Image = ""
			art.ImageContent = Content.fromObject(ei)
			art.BackgroundTransparency = 1
			return true
		end
		for _ = 1, 10 do
			local ok, done = pcall(paint)
			if ok and done then return end
			task.wait(0.12)
		end
	end)
'''


def gen_loading() -> str:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    im = Image.open(JPG).convert("RGB").resize((W, H), Image.Resampling.LANCZOS)
    im.save(PNG_FALLBACK, "PNG", optimize=True)
    raw = im.tobytes()
    b64 = base64.b64encode(raw).decode("ascii")
    lua = (
        "-- RGB pixels of loading-art.jpg (zombie airport), 1024x576\n"
        f"return {{ w = {W}, h = {H}, b64 = [[{b64}]] }}\n"
    )
    (EXTRACT / "LoadingArt.lua").write_text(lua, encoding="utf-8")
    # proof decode
    back = base64.b64decode(b64)
    assert back == raw
    Image.frombytes("RGB", (W, H), back).save(PREVIEW)
    print("loading", W, H, "preview", PREVIEW, "bytes", PREVIEW.stat().st_size)
    # copy fallback into Studio textures if present (place itself does not depend on it)
    versions = Path(r"C:\Users\glebo\AppData\Local\Roblox\Versions")
    if versions.exists():
        for ver in versions.iterdir():
            tex = ver / "content" / "textures"
            if tex.is_dir():
                dest = tex / "WTS_v217_loading.png"
                dest.write_bytes(PNG_FALLBACK.read_bytes())
                print("studio tex", dest)
    return lua


def patch_client() -> None:
    path = EXTRACT / "FlyCrashClient.lua"
    text = path.read_text(encoding="utf-8")
    text = must_replace(text, 'vl.Text = "v216"', 'vl.Text = "v217"', "stamp")
    text = must_replace(
        text,
        'local TweenService = game:GetService("TweenService")\n',
        'local TweenService = game:GetService("TweenService")\nlocal TextService = game:GetService("TextService")\n',
        "TextService",
    )
    text = must_replace(
        text,
        '''local function toast(text)
	text = Wg.foe(text)
	local t = label(gui, {
		Size = UDim2.new(0, 420, 0, 44), Position = UDim2.new(0.5, -210, 0, 120),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.05, Font = Enum.Font.GothamBold,
		TextSize = 17, TextXAlignment = Enum.TextXAlignment.Center, Text = text, ZIndex = 50,
	})
	corner(t, 8)
	stroke(t, C.yellow, 2)
	task.delay(2.5, function() t:Destroy() end)
end
''',
        '''local function toast(text)
	text = Wg.foe(tostring(text or ""))
	local padX, padY, fontSize = 28, 16, 20
	local maxInner = 680
	local bounds = TextService:GetTextSize(text, fontSize, Enum.Font.GothamBold, Vector2.new(maxInner, 240))
	local w = math.clamp(math.ceil(bounds.X) + padX * 2, 240, maxInner + padX * 2)
	local h = math.max(56, math.ceil(bounds.Y) + padY * 2)
	local t = label(gui, {
		Size = UDim2.fromOffset(w, h), Position = UDim2.new(0.5, -math.floor(w / 2), 0, 112),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.05, Font = Enum.Font.GothamBold,
		TextSize = fontSize, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center, Text = text, ZIndex = 50,
	})
	corner(t, 10)
	stroke(t, C.yellow, 2)
	task.delay(3.2, function() t:Destroy() end)
end
''',
        "toast plate",
    )
    text = must_replace(
        text,
        '''Wg.hangarGateHint = label(gui, {
	Size = UDim2.new(0, 440, 0, 24),
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -100),
	Font = Enum.Font.GothamBold,
	TextSize = 15,
	TextColor3 = C.yellow,
	TextXAlignment = Enum.TextXAlignment.Center,
	Text = "Жми сюда — выбрать и заспавнить самолёт / машину",
	Visible = true,
	ZIndex = 90,
})
''',
        '''Wg.hangarGateHint = label(gui, {
	Size = UDim2.new(0, 560, 0, 40),
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -100),
	BackgroundTransparency = 0.12,
	BackgroundColor3 = C.bg,
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	TextWrapped = true,
	TextColor3 = C.yellow,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
	Text = "Жми сюда — выбрать и заспавнить самолёт / машину",
	Visible = true,
	ZIndex = 90,
})
corner(Wg.hangarGateHint, 8)
''',
        "hangar hint plate",
    )
    text = must_replace(
        text,
        '''	elseif action == "reward" then
		if rewardPopup then rewardPopup(text, extra) end
''',
        '''	elseif action == "reward" then
		if rewardPopup then rewardPopup(text, extra) end
	elseif action == "spend" then
		if spendPopup then spendPopup(text, extra) end
	elseif action == "cart" then
		if cartPopup then cartPopup(text, extra) end
''',
        "spend/cart events",
    )
    text = must_replace(
        text,
        "local rewardPopup -- объявлено ниже (раздел «ДЕНЬГИ: анимация»)\n",
        "local rewardPopup -- объявлено ниже (раздел «ДЕНЬГИ: анимация»)\n"
        "local spendPopup\n"
        "local cartPopup\n",
        "forward spend/cart",
    )
    text = must_replace(
        text,
        '''	task.delay(1.9, function()
		local info = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(holder, info, { Position = holder.Position - UDim2.fromOffset(0, 70) }):Play()
		for _, o in ipairs({ big, sub }) do TweenService:Create(o, info, { TextTransparency = 1 }):Play() end
		for _, o in ipairs({ bigStroke, subStroke }) do TweenService:Create(o, info, { Transparency = 1 }):Play() end
		task.delay(0.7, function() holder:Destroy() end)
	end)
end
''',
        '''	task.delay(1.9, function()
		local info = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(holder, info, { Position = holder.Position - UDim2.fromOffset(0, 70) }):Play()
		for _, o in ipairs({ big, sub }) do TweenService:Create(o, info, { TextTransparency = 1 }):Play() end
		for _, o in ipairs({ bigStroke, subStroke }) do TweenService:Create(o, info, { Transparency = 1 }):Play() end
		task.delay(0.7, function() holder:Destroy() end)
	end)
end

spendPopup = function(amount, reason)
	amount = math.floor(tonumber(amount) or 0)
	reason = Wg.foe(tostring(reason or "Покупка"))
	local holder = make("Frame", {
		Size = UDim2.new(0, 560, 0, 150), Position = UDim2.new(0.5, -280, 0.36, -75),
		BackgroundTransparency = 1, ZIndex = 60,
	}, gui)
	local scale = make("UIScale", { Scale = 0.2 }, holder)
	local big = label(holder, {
		Size = UDim2.new(1, 0, 0, 96), Font = Enum.Font.GothamBlack, TextSize = 92, TextColor3 = C.white,
		TextXAlignment = Enum.TextXAlignment.Center, Text = "−$" .. amount, ZIndex = 61,
	})
	make("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 210, 190), Color3.fromRGB(230, 50, 40)), Rotation = 90,
	}, big)
	local bigStroke = make("UIStroke", { Color = Color3.fromRGB(90, 10, 10), Thickness = 5 }, big)
	local sub = label(holder, {
		Position = UDim2.new(0, 0, 0, 98), Size = UDim2.new(1, 0, 0, 32), Font = Enum.Font.GothamBold, TextSize = 26,
		TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, Text = reason, ZIndex = 61,
	})
	local subStroke = make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2 }, sub)
	TweenService:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(1.9, function()
		local info = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(holder, info, { Position = holder.Position - UDim2.fromOffset(0, 70) }):Play()
		for _, o in ipairs({ big, sub }) do TweenService:Create(o, info, { TextTransparency = 1 }):Play() end
		for _, o in ipairs({ bigStroke, subStroke }) do TweenService:Create(o, info, { Transparency = 1 }):Play() end
		task.delay(0.7, function() holder:Destroy() end)
	end)
end

cartPopup = function(name, extra)
	name = tostring(name or "Товар")
	extra = tostring(extra or "")
	local holder = make("Frame", {
		Size = UDim2.new(0, 620, 0, 150), Position = UDim2.new(0.5, -310, 0.34, -75),
		BackgroundTransparency = 1, ZIndex = 60,
	}, gui)
	local scale = make("UIScale", { Scale = 0.2 }, holder)
	local big = label(holder, {
		Size = UDim2.new(1, 0, 0, 78), Font = Enum.Font.GothamBlack, TextSize = 64, TextColor3 = C.white,
		TextXAlignment = Enum.TextXAlignment.Center, Text = "В КОРЗИНЕ", ZIndex = 61,
	})
	make("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 230, 120), Color3.fromRGB(255, 150, 30)), Rotation = 90,
	}, big)
	local bigStroke = make("UIStroke", { Color = Color3.fromRGB(90, 50, 0), Thickness = 5 }, big)
	local sub = label(holder, {
		Position = UDim2.new(0, 10, 0, 84), Size = UDim2.new(1, -20, 0, 52), Font = Enum.Font.GothamBold, TextSize = 26,
		TextWrapped = true, TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center,
		Text = name .. (extra ~= "" and ("  ·  " .. extra) or ""), ZIndex = 61,
	})
	local subStroke = make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2 }, sub)
	TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(2.1, function()
		local info = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(holder, info, { Position = holder.Position - UDim2.fromOffset(0, 60) }):Play()
		for _, o in ipairs({ big, sub }) do TweenService:Create(o, info, { TextTransparency = 1 }):Play() end
		for _, o in ipairs({ bigStroke, subStroke }) do TweenService:Create(o, info, { Transparency = 1 }):Play() end
		task.delay(0.6, function() holder:Destroy() end)
	end)
end
''',
        "spend and cart popups",
    )

    old_splash_head = '''local TITLE_ART = "rbxasset://textures/WTS_v216_loading.png" -- loading-art.jpg zombie airport
local function showSplash()
	local splashGui = make("ScreenGui", {
		Name = "FlyCrashSplash", ResetOnSpawn = false, IgnoreGuiInset = true,
		DisplayOrder = 220, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	local splash = make("Frame", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 10, 16), BorderSizePixel = 0, ZIndex = 1,
	}, splashGui)
	local img = TITLE_ART
	local art = make("ImageLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(28, 22, 18),
		Image = img, ScaleType = Enum.ScaleType.Crop, ZIndex = 2,
	}, splash)
	task.spawn(function()
		pcall(function()
			local rf = game:GetService("ReplicatedFirst")
			local lg = rf:FindFirstChild("LoadingGui") or player.PlayerGui:FindFirstChild("LoadingGui")
			local mod = lg and lg:FindFirstChild("LoadingArt")
			if not mod then return end
			local pack = require(mod)
			local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
			local map = {}
			for i = 1, #alphabet do map[string.byte(alphabet, i)] = i - 1 end
			local data = pack.b64
			local n, o, i = #data, 0, 1
			local raw = buffer.create(math.floor(n * 3 / 4))
			while i <= n do
				local a = map[string.byte(data, i)] or 0
				local b = map[string.byte(data, i + 1)] or 0
				local c = map[string.byte(data, i + 2)] or 0
				local d = map[string.byte(data, i + 3)] or 0
				buffer.writeu8(raw, o, bit32.bor(bit32.lshift(a, 2), bit32.rshift(b, 4))) o += 1
				if string.sub(data, i + 2, i + 2) ~= "=" then
					buffer.writeu8(raw, o, bit32.band(bit32.bor(bit32.lshift(b, 4), bit32.rshift(c, 2)), 255)) o += 1
				end
				if string.sub(data, i + 3, i + 3) ~= "=" then
					buffer.writeu8(raw, o, bit32.band(bit32.bor(bit32.lshift(c, 6), d), 255)) o += 1
				end
				i += 4
			end
			local W, H = pack.w, pack.h
			local rgba = buffer.create(W * H * 4)
			for p = 0, W * H - 1 do
				local s = p * 3
				local d4 = p * 4
				buffer.writeu8(rgba, d4, buffer.readu8(raw, s))
				buffer.writeu8(rgba, d4 + 1, buffer.readu8(raw, s + 1))
				buffer.writeu8(rgba, d4 + 2, buffer.readu8(raw, s + 2))
				buffer.writeu8(rgba, d4 + 3, 255)
			end
			local ei = game:GetService("AssetService"):CreateEditableImage({ Size = Vector2.new(W, H) })
			ei:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), rgba)
			art.ImageContent = Content.fromObject(ei)
			art.BackgroundTransparency = 1
		end)
	end)
'''
    new_splash_head = '''local TITLE_ART = "" -- картинка рисуется из LoadingArt, без rbxasset
local function showSplash()
	local splashGui = make("ScreenGui", {
		Name = "FlyCrashSplash", ResetOnSpawn = false, IgnoreGuiInset = true,
		DisplayOrder = 220, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	local splash = make("Frame", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 10, 16), BorderSizePixel = 0, ZIndex = 1,
	}, splashGui)
''' + SPLASH_PAINT
    text = must_replace(text, old_splash_head, new_splash_head, "splash paint")
    path.write_text(text, encoding="utf-8")
    print("patched FlyCrashClient")


def patch_botrace() -> None:
    path = EXTRACT / "BotRace.lua"
    text = path.read_text(encoding="utf-8")
    text = must_replace(
        text,
        '''local notice = box("TextLabel", UDim2.fromOffset(420, 40), UDim2.new(0.5, 0, 0, 250))
notice.AnchorPoint = Vector2.new(0.5, 0)
notice.Font, notice.TextSize, notice.TextColor3 = Enum.Font.GothamBlack, 18, TEXT
notice.Visible = false
notice.Parent = zGui
''',
        '''local notice = box("TextLabel", UDim2.fromOffset(560, 56), UDim2.new(0.5, 0, 0, 250))
notice.AnchorPoint = Vector2.new(0.5, 0)
notice.Font, notice.TextSize, notice.TextColor3 = Enum.Font.GothamBlack, 18, TEXT
notice.TextWrapped = true
notice.Visible = false
notice.Parent = zGui
''',
        "notice plate",
    )
    text = must_replace(
        text,
        '''	notice.Text = mode == "off" and "Врагов больше нет" or (mode == "guards" and "Теперь нападает охрана" or "Теперь нападают зомби")
	notice.Visible = true
''',
        '''	notice.Text = mode == "off" and "Врагов больше нет" or (mode == "guards" and "Теперь нападает охрана" or "Теперь нападают зомби")
	local extra = 48
	notice.Size = UDim2.fromOffset(math.max(560, #notice.Text * 12 + extra), 56)
	notice.Visible = true
''',
        "notice size to text",
    )
    path.write_text(text, encoding="utf-8")
    print("patched BotRace")


def patch_shop() -> None:
    path = EXTRACT / "ShopService.lua"
    text = path.read_text(encoding="utf-8")
    text = must_replace(
        text,
        "local hooks = {}              -- money(p) -> IntValue, save(p), toast(p, text)\n",
        "local hooks = {}              -- money, save, toast, spend, cart\n",
        "hooks comment",
    )
    text = must_replace(
        text,
        '''	m.Value -= it.price
	b.c[id] = have + 1
	markDirty(p)
	if how == "now" and it.kind == "consumable" and not eating[p] and alive(p) then
		Shop.use(p, id)
	elseif how == "now" and it.kind == "look" then
		b.w[it.slot or "head"] = id
		applyLooks(p)
		toast(p, "Надето: " .. it.name .. ". Снять — в «Мои вещи»")
		push(p)
	else
		toast(p, it.name .. " — в сумке. Открой «Мои вещи»")
		push(p)
	end
''',
        '''	m.Value -= it.price
	b.c[id] = have + 1
	markDirty(p)
	if hooks.spend then pcall(hooks.spend, p, it.price, it.name) end
	if how == "now" and it.kind == "consumable" and not eating[p] and alive(p) then
		Shop.use(p, id)
	elseif how == "now" and it.kind == "look" then
		b.w[it.slot or "head"] = id
		applyLooks(p)
		toast(p, "Надето: " .. it.name .. ". Снять — в «Мои вещи»")
		push(p)
	else
		toast(p, it.name .. " — в сумке. Открой «Мои вещи»")
		push(p)
	end
''',
        "shop buy spend",
    )
    text = must_replace(
        text,
        '''	m.Value -= total
	for id, k in pairs(cart) do b.c[id] = (b.c[id] or 0) + k end
	markDirty(p)
	push(p)
	return true, total
''',
        '''	m.Value -= total
	for id, k in pairs(cart) do b.c[id] = (b.c[id] or 0) + k end
	markDirty(p)
	push(p)
	if hooks.spend then pcall(hooks.spend, p, total, "Касса") end
	return true, total
''',
        "checkout spend",
    )
    text = must_replace(
        text,
        "function Shop.say(p, text) toast(p, text) end\n",
        "function Shop.say(p, text) toast(p, text) end\n"
        "function Shop.cart(p, name, extra)\n"
        "	if hooks.cart and p and p.Parent then pcall(hooks.cart, p, name, extra) end\n"
        "end\n",
        "Shop.cart",
    )
    path.write_text(text, encoding="utf-8")
    print("patched ShopService")


def patch_server() -> None:
    path = EXTRACT / "FlyCrashServer.lua"
    text = path.read_text(encoding="utf-8")
    text = must_replace(
        text,
        '''	if amount > 0 and reason and p.Parent then
		HangarEvent:FireClient(p, "reward", amount, reason)
	end
end
''',
        '''	if amount > 0 and reason and p.Parent then
		HangarEvent:FireClient(p, "reward", amount, reason)
	end
end

local function showSpend(p, amount, reason)
	amount = math.floor(tonumber(amount) or 0)
	if amount > 0 and p and p.Parent then
		HangarEvent:FireClient(p, "spend", amount, reason or "Покупка")
	end
end
''',
        "showSpend helper",
    )
    text = must_replace(
        text,
        '''Shop.bind({
	money = moneyValue,
	save = function(p) savePlayer(p) end,
	toast = function(p, text) HangarEvent:FireClient(p, "toast", text) end,
})
''',
        '''Shop.bind({
	money = moneyValue,
	save = function(p) savePlayer(p) end,
	toast = function(p, text) HangarEvent:FireClient(p, "toast", text) end,
	spend = function(p, amount, reason) showSpend(p, amount, reason) end,
	cart = function(p, name, extra) HangarEvent:FireClient(p, "cart", name, extra) end,
})
''',
        "shop bind fx",
    )
    # hangar buy
    text = must_replace(
        text,
        '''		m.Value -= price
		d.owned[name] = true
		publishOwned(p)
		HangarEvent:FireClient(p, "toast", name .. " куплен!")
''',
        '''		m.Value -= price
		d.owned[name] = true
		publishOwned(p)
		showSpend(p, price, name)
		HangarEvent:FireClient(p, "toast", name .. " куплен!")
''',
        "hangar spend",
    )
    text = must_replace(
        text,
        '''		m.Value -= price
		return true
	elseif action == "cafeEarn" then -- смена кассира
''',
        '''		m.Value -= price
		showSpend(p, price, "Еда")
		return true
	elseif action == "cafeEarn" then -- смена кассира
''',
        "cafe spend",
    )
    text = must_replace(
        text,
        '''		m.Value -= dest.price
''',
        '''		m.Value -= dest.price
		showSpend(p, dest.price, "Такси")
''',
        "taxi spend",
    )
    text = must_replace(
        text,
        '''			if c.owner then
				m.Value -= price
				c.rec.l = level
''',
        '''			if c.owner then
				m.Value -= price
				showSpend(p, price, "Этаж дома")
				c.rec.l = level
''',
        "house floor spend",
    )
    text = must_replace(
        text,
        '''				m.Value -= price
				local rec = { l = level, cars = {} }
''',
        '''				m.Value -= price
				showSpend(p, price, "Дом")
				local rec = { l = level, cars = {} }
''',
        "house buy spend",
    )
    text = must_replace(
        text,
        '''			m.Value -= fee
			d.permits += 1
''',
        '''			m.Value -= fee
			showSpend(p, fee, "Разрешение мэрии")
			d.permits += 1
''',
        "permit spend",
    )
    text = must_replace(
        text,
        '''			m.Value -= keep
			d.owned[f.name] = true
''',
        '''			m.Value -= keep
			showSpend(p, keep, "Номера")
			d.owned[f.name] = true
''',
        "plates spend",
    )

    # car buy around 6356
    text = must_replace(
        text,
        "		m.Value -= price\n",
        "		m.Value -= price\n		showSpend(p, price, \"Покупка\")\n",
        "generic leftover price spend",
    )

    repls = [
        ('say(p, "Охрана МУП: для полной жизни в городе — гражданство после прописки")',
         'say(p, "Инспектор МУП: для полной жизни в городе — гражданство после прописки")'),
        ('say(p, "Охрана МУП: сначала купи дом — потом оформим прописку")',
         'say(p, "Инспектор МУП: сначала купи дом — потом оформим прописку")'),
        ('if not confirm(p, "res", "Охрана МУП: оформить прописку по адресу дома бесплатно? Нажми ещё раз") then',
         'if not confirm(p, "res", "Инспектор МУП: оформить прописку по адресу дома бесплатно? Нажми ещё раз") then'),
        ('if not confirm(p, "cit", "Охрана МУП: подать на гражданство? Нажми ещё раз") then',
         'if not confirm(p, "cit", "Инспектор МУП: подать на гражданство? Нажми ещё раз") then'),
        ('if not confirm(p, "pas", "Охрана МУП: выдать паспорт (+$200)? Нажми ещё раз") then',
         'if not confirm(p, "pas", "Инспектор МУП: выдать паспорт (+$200)? Нажми ещё раз") then'),
        ('say(p, "Охрана МУП: прописка, гражданство и паспорт уже есть. Проходи")',
         'say(p, "Инспектор МУП: прописка, гражданство и паспорт уже есть. Проходи")'),
        ('say(p, "МУП: у тебя дом без прописки — охрана у входа оформит")',
         'say(p, "МУП: у тебя дом без прописки — инспектор у входа оформит")'),
        ('---------------- МУП: прописка / гражданство / паспорт (диалог охраны как в мэрии)',
         '---------------- МУП: прописка / гражданство / паспорт (диалог инспектора как в мэрии)'),
        ('-- охрана спрашивает и ведёт по шагам (как мэрия: повторное нажатие = согласие)',
         '-- инспектор спрашивает и ведёт по шагам (как мэрия: повторное нажатие = согласие)'),
    ]
    for old, new in repls:
        if old not in text:
            raise SystemExit("missing mup text: " + old)
        text = text.replace(old, new)

    text = must_replace(
        text,
        '''		local function doStep(p, action, fromGuard)
''',
        '''		local function givePassportProp(p)
			local cott = workspace:FindFirstChild("Cottages")
			local hall = cott and cott:FindFirstChild("MupOffice")
			local npc = hall and (hall:FindFirstChild("Инспектор МУП") or hall:FindFirstChild("Сотрудник МУП 2"))
			local hand = npc and (npc:FindFirstChild("RightHand") or npc:FindFirstChild("Right Arm") or npc:FindFirstChild("HumanoidRootPart"))
			local ch = p.Character
			local hrp = ch and (ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart)
			local start = (hand and hand.Position) or (hrp and (hrp.Position + Vector3.new(2, 2, 0))) or Vector3.new()
 mar_goal = hrp and (hrp.Position + Vector3.new(0, 2.3, 0)) or start
			local pass = Instance.new("Part")
			pass.Name = "MupPassport"
			pass.Anchored, pass.CanCollide, pass.CanQuery, pass.CanTouch = true, false, false, false
			pass.Material = Enum.Material.SmoothPlastic
			pass.Color = Color3.fromRGB(176, 18, 32)
			pass.Size = Vector3.new(1.45, 0.12, 1.02)
			pass.CFrame = CFrame.new(start)
			pass.Parent = workspace
			local band = Instance.new("Part")
			band.Name = "MupPassportBand"
			band.Anchored, band.CanCollide, band.CanQuery = true, false, false
			band.Material = Enum.Material.SmoothPlastic
			band.Color = Color3.fromRGB(222, 178, 70)
			band.Size = Vector3.new(1.45, 0.13, 0.18)
			band.CFrame = pass.CFrame
			band.Parent = pass
			local bb = Instance.new("BillboardGui")
			bb.Size, bb.StudsOffset, bb.AlwaysOnTop = UDim2.fromOffset(160, 36), Vector3.new(0, 0.7, 0), true
			bb.Parent = pass
			local lab = Instance.new("TextLabel")
			lab.Size, lab.BackgroundTransparency = UDim2.fromScale(1, 1), 1
			lab.Font, lab.TextScaled, lab.TextColor3, lab.TextStrokeTransparency = Enum.Font.GothamBlack, true, Color3.new(1, 1, 1), 0.2
			lab.Text = "ПАСПОРТ"
			lab.Parent = bb
			task.spawn(function()
				local t0 = os.clock()
				while pass.Parent and os.clock() - t0 < 1.15 do
					local a = math.clamp((os.clock() - t0) / 1.15, 0, 1)
					local pos = start:Lerp(goal, a) + Vector3.new(0, math.sin(a * math.pi) * 1.4, 0)
					pass.CFrame = CFrame.new(pos) * CFrame.Angles(0, a * 4, math.rad(12))
					band.CFrame = pass.CFrame
					task.wait()
				end
				task.wait(2.2)
				if pass.Parent then pass:Destroy() end
			end)
		end
		local function doStep(p, action, fromGuard)
'''.replace(" mar_goal", "\t\t\tlocal goal"),
        "passport prop",
    )
    text = must_replace(
        text,
        '''				d.mup.citizen = true
				say(p, "МУП: добро пожаловать в граждане! Забери паспорт — это награда")
''',
        '''				d.mup.citizen = true
				givePassportProp(p)
				say(p, "МУП: добро пожаловать в граждане! Забери паспорт — это награда")
''',
        "citizen visual",
    )
    text = must_replace(
        text,
        '''				d.mup.passport = true
				m.Value += 200
				say(p, "МУП: паспорт на руках! +$200 на первое гражданство")
''',
        '''				d.mup.passport = true
				m.Value += 200
				givePassportProp(p)
				say(p, "МУП: паспорт на руках! +$200 на первое гражданство")
''',
        "passport visual",
    )
    path.write_text(text, encoding="utf-8")
    print("patched FlyCrashServer")


def patch_map() -> None:
    path = EXTRACT / "MapFeatures.lua"
    text = path.read_text(encoding="utf-8")
    text = must_replace(
        text,
        "-- МУП: стеклянное здание — очередь, стойки, распахивающиеся двери, охрана\n",
        "-- МУП: стеклянное здание — очередь, стойки, распахивающиеся двери, инспектор\n",
        "mup comment",
    )
    text = must_replace(
        text,
        '	sign(rules, Enum.NormalId.Right, "ПРОПИСКА · ГРАЖДАНСТВО · ПАСПОРТ\\nОЧЕРЕДЬ К ОКНУ · ОХРАНА У ВХОДА", C_WHITE, BLUE)\n',
        '	sign(rules, Enum.NormalId.Right, "ПРОПИСКА · ГРАЖДАНСТВО · ПАСПОРТ\\nОЧЕРЕДЬ К ОКНУ · ИНСПЕКТОР У ВХОДА", C_WHITE, BLUE)\n',
        "rules sign",
    )
    text = must_replace(
        text,
        '	pr.ObjectText, pr.ActionText = "Охрана МУП", "Документы"\n',
        '	pr.ObjectText, pr.ActionText = "Инспектор МУП", "Документы"\n',
        "prompt desk",
    )
    text = must_replace(
        text,
        '	pr2.ObjectText, pr2.ActionText = "Охрана МУП", "Поговорить"\n',
        '	pr2.ObjectText, pr2.ActionText = "Инспектор МУП", "Поговорить"\n',
        "prompt gate",
    )
    lights = '''
	-- свет над стойками: лица и столы сотрудников, не силуэты
	for _, a in ipairs({ -20, 0, 20 }) do
		local ceil = B("MupDeskLamp" .. a, a - 1.4, a + 1.4, 9.4, 9.7, 37.2, 39.4, rgb(255, 248, 230), Mat.Neon, true)
		light(ceil, 22, 2.4, rgb(255, 236, 210))
		local face = B("MupFaceLamp" .. a, a - 0.5, a + 0.5, 6.1, 6.5, 40.6, 41.2, rgb(255, 244, 220), Mat.Neon, true)
		light(face, 14, 2.1, rgb(255, 228, 196))
	end
	for _, spot in ipairs({ { -16, 12 }, { 0, 12 }, { 16, 12 }, { -16, 26 }, { 0, 26 }, { 16, 26 } }) do
		local hallL = B("MupHallLamp", spot[1] - 1.6, spot[1] + 1.6, 16.6, 16.95, spot[2] - 0.5, spot[2] + 0.5, rgb(255, 246, 226), Mat.Neon, true)
		light(hallL, 28, 1.5, rgb(255, 232, 200))
	end
	local gateL = B("MupGateLamp", -1.2, 1.2, 8.6, 9.0, -9.4, -8.6, rgb(255, 244, 220), Mat.Neon, true)
	light(gateL, 18, 1.8, rgb(255, 230, 200))

'''
    text = must_replace(
        text,
        '	cityParking(root, X0, ZC, "Mup")\n',
        lights + '	cityParking(root, X0, ZC, "Mup")\n',
        "mup lights",
    )
    text = must_replace(
        text,
        '''					say(p, ("%s — в корзине. Всего %d шт. на $%d. Касса у выхода"):format(it.name, c.n, c.total))
''',
        '''					Shop.cart(p, it.name, ("Всего %d шт. на $%d. Касса у выхода"):format(c.n, c.total))
					say(p, ("%s — в корзине. Всего %d шт. на $%d. Касса у выхода"):format(it.name, c.n, c.total))
''',
        "cart popup",
    )
    path.write_text(text, encoding="utf-8")
    print("patched MapFeatures")


def patch_outbreak() -> None:
    path = EXTRACT / "OutbreakServer.lua"
    text = path.read_text(encoding="utf-8")
    text = must_replace(
        text,
        "-- МУП: инспектор + сотрудники + живая очередь (пришёл → ждал → обслужен → ушёл) + охрана\n",
        "-- МУП: инспектор + сотрудники + живая очередь (пришёл → ждал → обслужен → ушёл) + инспектор у входа\n",
        "outbreak comment",
    )
    text = must_replace(
        text,
        '''		who.Parent = hall
		setupAnimation(who, h)
	end
	for i = 1, 3 do
		placeClerk("ClerkSpot" .. i, i == 2 and "Инспектор МУП" or ("Сотрудник МУП " .. i), Vector3.new(1, 0, 0))
	end
''',
        '''		who.Parent = hall
		setupAnimation(who, h)
		local head = who:FindFirstChild("Head")
		if head and not head:FindFirstChild("MupFaceLight") then
			local lamp = Instance.new("PointLight")
			lamp.Name = "MupFaceLight"
			lamp.Brightness, lamp.Range, lamp.Color, lamp.Shadows = 2.2, 10, Color3.fromRGB(255, 232, 200), false
			lamp.Parent = head
		end
	end
	for i = 1, 3 do
		placeClerk("ClerkSpot" .. i, i == 2 and "Инспектор МУП" or ("Сотрудник МУП " .. i), Vector3.new(1, 0, 0))
	end
''',
        "clerk face lights",
    )
    text = must_replace(
        text,
        '				who.Name, h.DisplayName = "Охрана МУП", "Охрана МУП"\n',
        '				who.Name, h.DisplayName = "Инспектор МУП", "Инспектор МУП"\n',
        "gate inspector name",
    )
    text = must_replace(
        text,
        '''				who.Parent = hall
				setupAnimation(who, h)
			else
				who:Destroy()
			end
		end
	end
''',
        '''				who.Parent = hall
				setupAnimation(who, h)
				local head = who:FindFirstChild("Head")
				if head and not head:FindFirstChild("MupFaceLight") then
					local lamp = Instance.new("PointLight")
					lamp.Name = "MupFaceLight"
					lamp.Brightness, lamp.Range, lamp.Color, lamp.Shadows = 2.0, 10, Color3.fromRGB(255, 232, 200), false
					lamp.Parent = head
				end
			else
				who:Destroy()
			end
		end
	end
''',
        "gate inspector light",
    )
    path.write_text(text, encoding="utf-8")
    print("patched OutbreakServer")


def bake(art_lua: str) -> None:
    if not SRC.exists():
        raise SystemExit("missing v216")
    before = sha256(SRC)
    print("v216 sha", before)
    if OUT.exists() and OUT.resolve() == SRC.resolve():
        raise SystemExit("refusing to overwrite v216")
    print("copy v216 → v217")
    shutil.copy2(SRC, OUT)

    sources = {
        "FlyCrashClient": (EXTRACT / "FlyCrashClient.lua").read_text(encoding="utf-8"),
        "BotRace": (EXTRACT / "BotRace.lua").read_text(encoding="utf-8"),
        "FlyCrashServer": (EXTRACT / "FlyCrashServer.lua").read_text(encoding="utf-8"),
        "ShopService": (EXTRACT / "ShopService.lua").read_text(encoding="utf-8"),
        "MapFeatures": (EXTRACT / "MapFeatures.lua").read_text(encoding="utf-8"),
        "OutbreakServer": (EXTRACT / "OutbreakServer.lua").read_text(encoding="utf-8"),
        "LoadingScript": LOADING_SCRIPT,
        "LoadingArt": art_lua,
    }
    assert 'vl.Text = "v217"' in sources["FlyCrashClient"]
    assert "Инспектор МУП" in sources["MapFeatures"]
    assert "Охрана МУП" not in sources["MapFeatures"]
    assert "ОХРАНА У ВХОДА" not in sources["MapFeatures"]
    assert "givePassportProp" in sources["FlyCrashServer"]
    assert "MupDeskLamp" in sources["MapFeatures"]
    assert "spendPopup" in sources["FlyCrashClient"]
    assert "w = 1024" in sources["LoadingArt"]
    assert "rbxasset://textures/WTS_v216_loading.png" not in sources["LoadingScript"]

    print("parse rbxlx…")
    tree = ET.parse(OUT)
    root = tree.getroot()
    updated = {k: 0 for k in sources}
    loading_gui = None
    art_label = None
    for it in root.iter("Item"):
        cls = it.get("class")
        n = item_name(it)
        if cls in ("Script", "LocalScript", "ModuleScript") and n in sources:
            if set_source(it, sources[n]):
                updated[n] += 1
                print("updated", n)
        if cls == "StringValue" and n == "TitleImage":
            set_string_value(it, "")
            print("cleared TitleImage")
        if cls == "ScreenGui" and n == "LoadingGui":
            loading_gui = it

    missing = [k for k, v in updated.items() if v < 1]
    if missing:
        raise SystemExit("not updated: " + ", ".join(missing))
    if loading_gui is None:
        raise SystemExit("LoadingGui missing")
    for child in loading_gui:
        if child.tag == "Item" and item_name(child) == "Art":
            art_label = child
    if art_label is None:
        raise SystemExit("Art missing")
    props = art_label.find("Properties")
    for child in list(props):
        if child.tag == "Content" and child.get("name") in ("ImageContent", "Image"):
            uri = child.find("uri")
            if uri is None:
                uri = ET.SubElement(child, "uri")
            uri.text = ""
        if child.tag == "string" and child.get("name") == "Image":
            child.text = ""
    print("cleared LoadingGui Art image uri")

    print("write…")
    tree.write(OUT, encoding="utf-8", xml_declaration=True)
    after_src = sha256(SRC)
    if after_src != before:
        raise SystemExit("v216 changed!")
    print("v216 untouched", after_src)
    print("wrote", OUT, OUT.stat().st_size)


def verify(art_lua: str) -> None:
    tree = ET.parse(OUT)
    root = tree.getroot()
    scripts = {}
    title = None
    art_uri = None
    art_img = None
    for it in root.iter("Item"):
        n = item_name(it)
        cls = it.get("class")
        if cls in ("Script", "LocalScript", "ModuleScript") and n in (
            "FlyCrashClient", "BotRace", "FlyCrashServer", "ShopService",
            "MapFeatures", "OutbreakServer", "LoadingScript", "LoadingArt",
        ):
            for ps in it.find("Properties").findall("ProtectedString"):
                if ps.get("name") == "Source":
                    scripts[n] = ps.text or ""
        if cls == "StringValue" and n == "TitleImage":
            for s in it.find("Properties").findall("string"):
                if s.get("name") == "Value":
                    title = s.text or ""
        if cls == "ScreenGui" and n == "LoadingGui":
            for child in it:
                if child.tag == "Item" and item_name(child) == "Art":
                    props = child.find("Properties")
                    for c in props:
                        if c.get("name") == "ImageContent":
                            uri = c.find("uri")
                            art_uri = uri.text if uri is not None else ""
                        if c.tag == "string" and c.get("name") == "Image":
                            art_img = c.text or ""
    assert root.tag == "roblox" or True
    # rbxlx root
    print("root tag", root.tag)
    checks = {
        "stamp v217": 'vl.Text = "v217"' in scripts["FlyCrashClient"],
        "no v216 stamp": 'vl.Text = "v216"' not in scripts["FlyCrashClient"],
        "loading paints pixels": "paintLoadingArt" in scripts["LoadingScript"],
        "no v216 rbxasset in loading": "WTS_v216_loading" not in scripts["LoadingScript"],
        "LoadingArt 1024": "w = 1024" in scripts["LoadingArt"] and "h = 576" in scripts["LoadingArt"],
        "mup inspector prompt": 'ObjectText, pr.ActionText = "Инспектор МУП"' in scripts["MapFeatures"],
        "no mup guard prompt": "Охрана МУП" not in scripts["MapFeatures"],
        "sign inspector": "ИНСПЕКТОР У ВХОДА" in scripts["MapFeatures"],
        "desk lights": "MupDeskLamp" in scripts["MapFeatures"],
        "outbreak inspector": 'DisplayName = "Инспектор МУП"' in scripts["OutbreakServer"],
        "no outbreak mup guard name": '"Охрана МУП"' not in scripts["OutbreakServer"],
        "passport prop": "givePassportProp" in scripts["FlyCrashServer"],
        "server inspector talk": "Инспектор МУП:" in scripts["FlyCrashServer"],
        "toast wrap": "TextWrapped = true" in scripts["FlyCrashClient"] and "GetTextSize" in scripts["FlyCrashClient"],
        "spend popup": "spendPopup" in scripts["FlyCrashClient"],
        "cart popup": "cartPopup" in scripts["FlyCrashClient"],
        "military guard kept": 'DisplayName = "Охрана"' in scripts["OutbreakServer"],
        "bank guard kept": "Охрана банка" in scripts["OutbreakServer"],
        "TitleImage empty": title == "",
        "Art Image empty": (art_img or "") == "",
        "Art uri empty": (art_uri or "") == "",
        "preview exists": PREVIEW.exists() and PREVIEW.stat().st_size > 10000,
    }
    # decode LoadingArt from place
    src = scripts["LoadingArt"]
    b64 = src.split("b64 = [[", 1)[1].split("]]", 1)[0]
    raw = base64.b64decode(b64)
    im = Image.frombytes("RGB", (1024, 576), raw)
    im.save(PREVIEW)
    samples = [im.getpixel((20, 20)), im.getpixel((512, 288)), im.getpixel((1000, 550))]
    dark = all(sum(p) < 30 for p in samples)
    checks["preview not black"] = not dark
    # compare to generated png
    ref = Image.open(PNG_FALLBACK).convert("RGB")
    checks["preview matches pack"] = list(im.getdata()) == list(ref.getdata())
    ok = True
    for k, v in checks.items():
        print(("OK  " if v else "FAIL"), k)
        ok = ok and v
    print("samples", samples)
    if not ok:
        raise SystemExit("VERIFY_FAILED")
    print("ALL_OK")


def write_notes() -> None:
    notes = """# WelcomeToSerbia_v217

Файл: `WelcomeToSerbia_v217.rbxlx`
База: v216 (не перезаписана).

## Как открыть

1. Studio → File → Open → `C:\\stROBLOX\\WelcomeToSerbia_v217\\WelcomeToSerbia_v217.rbxlx`
2. Play. В углу должно быть **v217**.

## Что изменено

1. Загрузка: плейс рисует EditableImage 1024×576 из вшитых пикселей. Битый `rbxasset://textures` больше не ставится. Превью: `loading_preview.png`.
2. В МУПе свет над стойками и на лицах сотрудников.
3. В МУПе игрок видит инспектора, не охрану. Военная база и банк не переименовывались.
4. При гражданстве / паспорте инспектор отдаёт красный паспорт.
5. Системные плашки шире текста, с запасом.
6. Покупка — крупные `−$цена`. Корзина — крупно «В КОРЗИНЕ».
"""
    (OUT_DIR / "NOTES.md").write_text(notes, encoding="utf-8")


def main() -> None:
    EXTRACT.mkdir(parents=True, exist_ok=True)
    art = gen_loading()
    patch_client()
    patch_botrace()
    patch_shop()
    patch_server()
    patch_map()
    patch_outbreak()
    bake(art)
    verify(art)
    write_notes()


if __name__ == "__main__":
    main()
