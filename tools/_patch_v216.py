# -*- coding: utf-8 -*-
"""Patch v215 → v216: real loading art, compact hunger, ChatGPT hangar/HUD.
Keeps v215.rbxlx untouched."""
from __future__ import annotations

import shutil
import uuid
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(r"C:\stROBLOX")
SCRIPTS = ROOT / "_tmp_v216_scripts"
SRC215 = ROOT / "WelcomeToSerbia_v215" / "WelcomeToSerbia_v215.rbxlx"
OUT_DIR = ROOT / "WelcomeToSerbia_v216"
OUT_FILE = OUT_DIR / "WelcomeToSerbia_v216.rbxlx"
ART_URI = "rbxasset://textures/WTS_v216_loading.png"
TITLE_ART = ART_URI


def must_replace(text: str, old: str, new: str, label: str) -> str:
    if old not in text:
        raise SystemExit(f"missing block: {label}")
    return text.replace(old, new, 1)


def uid() -> str:
    return uuid.uuid4().hex


def ref() -> str:
    return "RBX" + uuid.uuid4().hex.upper()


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


PAINT_ART = r'''
local function paintLoadingArt(img)
	if not img then return false end
	local ok = pcall(function()
		local rf = game:GetService("ReplicatedFirst")
		local guiLoad = rf:FindFirstChild("LoadingGui")
		if not guiLoad then
			local plr = game:GetService("Players").LocalPlayer
			local pg = plr and plr:FindFirstChild("PlayerGui")
			guiLoad = pg and pg:FindFirstChild("LoadingGui")
		end
		local mod = guiLoad and guiLoad:FindFirstChild("LoadingArt")
		if not mod then return end
		local pack = require(mod)
		local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
		local map = {}
		for i = 1, #alphabet do map[string.byte(alphabet, i)] = i - 1 end
		local data = pack.b64
		local n = #data
		local outLen = math.floor(n * 3 / 4)
		local raw = buffer.create(outLen)
		local o = 0
		local i = 1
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
		local rgba = buffer.create(W * H * 4)
		for p = 0, W * H - 1 do
			local s = p * 3
			local d4 = p * 4
			buffer.writeu8(rgba, d4, buffer.readu8(raw, s))
			buffer.writeu8(rgba, d4 + 1, buffer.readu8(raw, s + 1))
			buffer.writeu8(rgba, d4 + 2, buffer.readu8(raw, s + 2))
			buffer.writeu8(rgba, d4 + 3, 255)
		end
		local AssetService = game:GetService("AssetService")
		local ei = AssetService:CreateEditableImage({ Size = Vector2.new(W, H) })
		ei:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), rgba)
		img.ImageContent = Content.fromObject(ei)
		img.BackgroundTransparency = 1
	end)
	if not ok then
		pcall(function()
			img.Image = "rbxasset://textures/WTS_v216_loading.png"
		end)
	end
	return ok
end
'''

LOADING_SCRIPT = r'''-- LoadingGui: zombie-airport art, never a black text screen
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

''' + PAINT_ART + r'''
local art = gui:FindFirstChild("Art")
if art then
	art.Image = "rbxasset://textures/WTS_v216_loading.png"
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
task.wait(0.25)
if gui.Parent then
	gui:Destroy()
end
'''

HUNGER_UI = r'''---------------------------------------------------------------- ГОЛОД: компактный чип под деньгами + стрелка только когда голоден
task.spawn(function()
	local ORANGE = Color3.fromRGB(255, 150, 40)
	local WARN_AT = 35
	local chip = box("Frame", UDim2.fromOffset(118, 26), UDim2.new(0, 10, 0, 108))
	chip.Name = "HungerChip"
	chip.BackgroundTransparency = 0.18
	chip.ZIndex = 40
	local pct = Instance.new("TextLabel")
	pct.BackgroundTransparency = 1
	pct.Size, pct.Position = UDim2.new(1, -10, 1, 0), UDim2.fromOffset(8, 0)
	pct.Font, pct.TextSize, pct.TextColor3, pct.TextXAlignment = Enum.Font.GothamBold, 13, TEXT, Enum.TextXAlignment.Left
	pct.Text = "Сытость 100%"
	pct.ZIndex = 41
	pct.Parent = chip

	local FOOD = {
		{ "Макдоналдс", -289, 41 },
		{ "Бруно Бар", -2219, 2780 },
		{ "Продукты", -2525, 2640 },
	}
	local spot = Instance.new("Part")
	spot.Name, spot.Size, spot.Transparency = "HungerFoodArrow", Vector3.new(1, 1, 1), 1
	spot.Anchored, spot.CanCollide, spot.CanQuery, spot.CanTouch = true, false, false, false
	local bb = Instance.new("BillboardGui")
	bb.Size, bb.AlwaysOnTop, bb.MaxDistance = UDim2.fromOffset(56, 56), true, 20000
	bb.Parent = spot
	local arrow = Instance.new("TextLabel")
	arrow.Size, arrow.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	arrow.Font, arrow.TextScaled, arrow.TextColor3, arrow.TextStrokeTransparency = Enum.Font.GothamBlack, true, ORANGE, 0
	arrow.Text = "▼"
	arrow.Parent = bb
	local tag = Instance.new("TextLabel")
	tag.Size, tag.Position, tag.BackgroundTransparency = UDim2.new(1, 40, 0, 18), UDim2.new(0.5, -20, 1, 2), 1
	tag.AnchorPoint = Vector2.new(0.5, 0)
	tag.Font, tag.TextSize, tag.TextColor3, tag.TextStrokeTransparency = Enum.Font.GothamBold, 12, ORANGE, 0.2
	tag.Parent = bb

	local function nearestFood(at)
		local best, bd = nil, math.huge
		for _, f in ipairs(FOOD) do
			local d = (Vector3.new(f[2], 0, f[3]) - Vector3.new(at.X, 0, at.Z)).Magnitude
			if d < bd then best, bd = f, d end
		end
		return best, bd
	end

	while true do
		task.wait(0.2)
		local food = tonumber(player:GetAttribute("FCFood"))
		local inLobby = player:GetAttribute("FCInLobby") == true
		local hangar = player:GetAttribute("FCHangarOpen") == true
		local show = food ~= nil and not inLobby and not hangar
		chip.Visible = show == true
		if not show then
			if spot.Parent then spot.Parent = nil end
		else
			local f = math.clamp(food, 0, 100)
			local low = f <= WARN_AT
			pct.Text = ("Сытость %d%%"):format(math.floor(f))
			pct.TextColor3 = low and ORANGE or TEXT
			local st = chip:FindFirstChildOfClass("UIStroke")
			if st then st.Color = low and ORANGE or LINE end

			local ch = player.Character
			local root = ch and ch:FindFirstChild("HumanoidRootPart")
			local dest = root and nearestFood(root.Position)
			if low and dest and root then
				spot.CFrame = CFrame.new(dest[2], root.Position.Y + 10, dest[3])
				tag.Text = dest[1]
				if not spot.Parent then spot.Parent = workspace end
			else
				if spot.Parent then spot.Parent = nil end
			end
		end
	end
end)
'''


def patch_client() -> None:
    path = SCRIPTS / "FlyCrashClient.lua"
    text = path.read_text(encoding="utf-8")
    text = must_replace(text, 'vl.Text = "v215"', 'vl.Text = "v216"', "version bump")

    text = must_replace(
        text,
        'local function isTouchIcon() return isTouch() end',
        'local function isTouchIcon() return false end -- подписи Карта/Такси/Ангар/Ещё, без кружков T / …',
        "labeled HUD icons",
    )
    text = must_replace(
        text,
        """	if UserInputService.TouchEnabled then
		hudIcon(Wg.moreBtn, open and "close" or "more", true, "")
		hudIcon(menuBtn, "hangar", true, "")
	else
		hudIcon(Wg.moreBtn, "more", false, (open and "СКРЫТЬ" or "ЕЩЁ") .. (padNow and "  ▼" or ""))
		hudIcon(menuBtn, "hangar", false, "АНГАР")
	end""",
        """	hudIcon(Wg.moreBtn, "more", false, open and "Ещё" or "Ещё")
	hudIcon(menuBtn, "hangar", false, "Ангар")
	if Wg.moreDrop then Wg.moreDrop.Visible = open and not hangarOpen end""",
        "tidy labeled more/hangar",
    )

    text = must_replace(
        text,
        """local menuBtn = make("TextButton", {
	Text = "АНГАР", Size = UDim2.new(0, 140, 0, 44), Position = UDim2.new(1, -270, 0, 44),
	BackgroundColor3 = C.blue, TextColor3 = C.bg, Font = Enum.Font.GothamBlack, TextSize = 18, ZIndex = 80,
}, gui)""",
        """local menuBtn = make("TextButton", {
	Text = "Ангар", Size = UDim2.new(0, 72, 0, 56), Position = UDim2.new(1, -160, 0, 8),
	BackgroundColor3 = Color3.fromRGB(22, 26, 34), TextColor3 = C.white, Font = Enum.Font.GothamBold, TextSize = 13, ZIndex = 80,
}, gui)""",
        "hangar top button",
    )
    text = must_replace(
        text,
        """Wg.moreBtn = make("TextButton", {
	Text = "ЕЩЁ", Size = UDim2.new(0, 110, 0, 44), Position = UDim2.new(1, -130, 0, 44),
	BackgroundColor3 = C.panel, TextColor3 = C.white, Font = Enum.Font.GothamBold, TextSize = 15, ZIndex = 80,
}, gui)""",
        """Wg.moreBtn = make("TextButton", {
	Text = "Ещё", Size = UDim2.new(0, 72, 0, 56), Position = UDim2.new(1, -84, 0, 8),
	BackgroundColor3 = Color3.fromRGB(22, 26, 34), TextColor3 = C.white, Font = Enum.Font.GothamBold, TextSize = 13, ZIndex = 80,
}, gui)
Wg.moreDrop = make("Frame", {
	Visible = false, Size = UDim2.fromOffset(168, 92), Position = UDim2.new(1, -180, 0, 70),
	BackgroundColor3 = Color3.fromRGB(18, 22, 30), BackgroundTransparency = 0.08, ZIndex = 90,
}, gui)
corner(Wg.moreDrop, 10)
Wg.dropItems = make("TextButton", {
	Text = "Вещи", Size = UDim2.new(1, -12, 0, 36), Position = UDim2.fromOffset(6, 6),
	BackgroundColor3 = Color3.fromRGB(28, 34, 44), TextColor3 = C.white, Font = Enum.Font.GothamBold, TextSize = 15, ZIndex = 91,
}, Wg.moreDrop)
corner(Wg.dropItems, 8)
Wg.dropHints = make("TextButton", {
	Text = "Подсказки", Size = UDim2.new(1, -12, 0, 36), Position = UDim2.fromOffset(6, 48),
	BackgroundColor3 = Color3.fromRGB(28, 34, 44), TextColor3 = C.white, Font = Enum.Font.GothamBold, TextSize = 15, ZIndex = 91,
}, Wg.moreDrop)
corner(Wg.dropHints, 8)
Wg.dropItems.MouseButton1Click:Connect(function()
	player:SetAttribute("FCOpenItems", os.clock())
	player:SetAttribute("FCMenuOpen", false)
end)
Wg.dropHints.MouseButton1Click:Connect(function()
	Wg.keysUntil = os.clock() + 20
	coach.Visible = true
	player:SetAttribute("FCMenuOpen", false)
end)""",
        "more button + dropdown",
    )

    text = must_replace(
        text,
        """	if isTouchIcon() then
		-- пиктограммы на любом тач-устройстве (телефон и планшет)
		local compact = phone
		topBtn.Size = UDim2.new(0, compact and 64 or 72, 0, compact and 30 or 36)
		topBtn.Position = UDim2.new(1, -278, 0, compact and 40 or 44)
		topBtn.TextSize = compact and 12 or 13
		menuBtn.Size = UDim2.new(0, 52, 0, 52)
		menuBtn.Position = UDim2.new(1, -116, 0, compact and 36 or 40)
		menuBtn.TextSize = 1
		toggle.Size = UDim2.new(0, 80, 0, 40)
		toggle.Position = UDim2.new(1, -110, 0, compact and 96 or 100)
		Wg.moreBtn.Size, Wg.moreBtn.Position, Wg.moreBtn.TextSize = UDim2.new(0, 52, 0, 52), UDim2.new(1, -60, 0, compact and 36 or 40), 1
		toggle.TextSize = 14
		topBtn.Position = UDim2.new(1, -320, 0, compact and 40 or 44)
		hudIcon(menuBtn, "hangar", true, "")
		hudIcon(Wg.moreBtn, Wg.menuOpen() and "close" or "more", true, "")
	else
		topBtn.Size = UDim2.new(0, 96, 0, 44)
		topBtn.Position = UDim2.new(1, -390, 0, 44)
		topBtn.TextSize = 15
		menuBtn.Size = UDim2.new(0, 140, 0, 44)
		menuBtn.Position = UDim2.new(1, -280, 0, 44)
		menuBtn.TextSize = 18
		toggle.Size = UDim2.new(0, 110, 0, 44)
		toggle.Position = UDim2.new(1, -752, 0, 44)
		Wg.moreBtn.Size, Wg.moreBtn.Position, Wg.moreBtn.TextSize = UDim2.new(0, 110, 0, 44), UDim2.new(1, -130, 0, 44), 15
		toggle.TextSize = 15
		hudIcon(menuBtn, "hangar", false, "АНГАР")
		local padNow = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad" and not Wg.everRideNow
		hudIcon(Wg.moreBtn, "more", false, (Wg.menuOpen() and "СКРЫТЬ" or "ЕЩЁ") .. (padNow and "  ▼" or ""))
	end""",
        """	topBtn.Size = UDim2.new(0, 72, 0, 36)
	topBtn.Position = UDim2.new(1, -400, 0, 18)
	topBtn.TextSize = 13
	menuBtn.Size = UDim2.new(0, 72, 0, 56)
	menuBtn.Position = UDim2.new(1, -160, 0, 8)
	menuBtn.TextSize = 13
	toggle.Size = UDim2.new(0, 72, 0, 36)
	toggle.Position = UDim2.new(1, -400, 0, 70)
	Wg.moreBtn.Size, Wg.moreBtn.Position, Wg.moreBtn.TextSize = UDim2.new(0, 72, 0, 56), UDim2.new(1, -84, 0, 8), 13
	toggle.TextSize = 13
	hudIcon(menuBtn, "hangar", false, "Ангар")
	hudIcon(Wg.moreBtn, "more", false, "Ещё")
	if Wg.moreDrop then
		Wg.moreDrop.Position = UDim2.new(1, -180, 0, 70)
		Wg.moreDrop.Visible = Wg.menuOpen() and not hangarOpen
	end
	Wg.moreBtn.BackgroundColor3 = Wg.menuOpen() and Color3.fromRGB(230, 170, 40) or Color3.fromRGB(22, 26, 34)
	Wg.moreBtn.TextColor3 = Wg.menuOpen() and Color3.fromRGB(20, 20, 20) or C.white""",
        "layout labeled HUD bar",
    )

    # Hangar mockup chrome
    text = must_replace(
        text,
        'label(hangarUI, { Position = UDim2.new(0.5, -150, 0, 50), Size = UDim2.new(0, 300, 0, 30), Font = Enum.Font.GothamBlack, TextSize = 26, TextXAlignment = Enum.TextXAlignment.Center, Text = "АНГАР" })\n'
        'Wg.countL = label(hangarUI, { Position = UDim2.new(0.5, -150, 0, 80), Size = UDim2.new(0, 300, 0, 16), Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Center })',
        'Wg.hangarTitle = label(hangarUI, { Position = UDim2.new(0, 72, 0, 16), Size = UDim2.new(0, 180, 0, 36), Font = Enum.Font.GothamBlack, TextSize = 28, TextXAlignment = Enum.TextXAlignment.Left, Text = "АНГАР" })\n'
        'Wg.countL = label(hangarUI, { Position = UDim2.new(0, 24, 0, 78), Size = UDim2.new(0, 220, 0, 18), Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Left })',
        "hangar title",
    )
    text = must_replace(
        text,
        'Wg.tabPlane = make("TextButton", { Position = UDim2.new(0, 380, 0, 112), Size = UDim2.new(0, 220, 0, 42), Font = Enum.Font.GothamBold, TextSize = 16, Text = "САМОЛЁТЫ", AutoButtonColor = true, ZIndex = 25, Selectable = true }, hangarUI)\n'
        'Wg.tabCar = make("TextButton", { Position = UDim2.new(0, 608, 0, 112), Size = UDim2.new(0, 220, 0, 42), Font = Enum.Font.GothamBold, TextSize = 16, Text = "АВТО", AutoButtonColor = true, ZIndex = 25, Selectable = true }, hangarUI)',
        'Wg.tabPlane = make("TextButton", { Position = UDim2.new(0.5, -168, 0, 16), Size = UDim2.new(0, 160, 0, 38), Font = Enum.Font.GothamBold, TextSize = 16, Text = "Авиация", AutoButtonColor = true, ZIndex = 25, Selectable = true }, hangarUI)\n'
        'Wg.tabCar = make("TextButton", { Position = UDim2.new(0.5, 8, 0, 16), Size = UDim2.new(0, 140, 0, 38), Font = Enum.Font.GothamBold, TextSize = 16, Text = "Авто", AutoButtonColor = true, ZIndex = 25, Selectable = true }, hangarUI)',
        "hangar tabs",
    )
    text = must_replace(
        text,
        """		pair[1].BackgroundColor3 = on and C.white or C.panel
		pair[1].TextColor3 = on and C.bg or C.text""",
        """		pair[1].BackgroundColor3 = on and Color3.fromRGB(255, 168, 32) or Color3.fromRGB(28, 32, 40)
		pair[1].TextColor3 = on and Color3.fromRGB(20, 20, 20) or C.text""",
        "tab orange selected",
    )
    text = must_replace(
        text,
        """local info = make("Frame", {
	Position = UDim2.new(0, 24, 0, 60), Size = UDim2.new(0, 340, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.12, BorderSizePixel = 0,
}, hangarUI)""",
        """local info = make("Frame", {
	Position = UDim2.new(0, 24, 0, 64), Size = UDim2.new(0, 240, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.18, BorderSizePixel = 0,
}, hangarUI)
Wg.hangarInfo = info""",
        "compact hangar info",
    )
    text = must_replace(
        text,
        """Wg.leftBtn = arrow("<", 0, 380)
Wg.rightBtn = arrow(">", 1, -80)""",
        """Wg.leftBtn = arrow("<", 0, 18)
Wg.rightBtn = arrow(">", 1, -74)
Wg.leftBtn.Visible = false
Wg.rightBtn.Visible = false""",
        "hide hangar arrows",
    )
    text = must_replace(
        text,
        """local liveryBox = make("Frame", {
	Size = UDim2.new(0, 680, 0, 92), AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 24, 1, -236),
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.12, BorderSizePixel = 0,
}, hangarUI)""",
        """local liveryBox = make("Frame", {
	Size = UDim2.new(0, 680, 0, 92), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -168),
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.12, BorderSizePixel = 0, Visible = false,
}, hangarUI)
Wg.liveryBox = liveryBox""",
        "livery box hidden",
    )
    text = must_replace(
        text,
        """local strip = make("ScrollingFrame", {
	Size = UDim2.new(1, -48, 0, 124), Position = UDim2.new(0, 24, 1, -142),
	BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
	CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X,
}, hangarUI)""",
        """local strip = make("ScrollingFrame", {
	Size = UDim2.new(1, -48, 0, 128), Position = UDim2.new(0, 24, 1, -144),
	BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
	CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X,
}, hangarUI)""",
        "card carousel",
    )
    text = must_replace(
        text,
        """Wg.flyDock = make("Frame", {
	BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 48, 1, -270), Size = UDim2.fromOffset(210, 220), ZIndex = 20,
}, hangarUI)""",
        """Wg.flyDock = make("Frame", {
	BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -16, 0, 12), Size = UDim2.fromOffset(280, 56), ZIndex = 20,
}, hangarUI)""",
        "fly dock header",
    )
    text = must_replace(
        text,
        """Wg.flyGrip = make("TextButton", {
	Text = "⋮⋮  двигать", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = C.cyan,
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.1, AutoButtonColor = false,
	Size = UDim2.fromOffset(120, 26), Position = UDim2.fromOffset(0, -32), ZIndex = 21,
}, Wg.flyDock)
corner(Wg.flyGrip, 8)
bindDrag(Wg.flyDock, Wg.flyGrip)
local moneyBox = label(Wg.flyDock, {
	Size = UDim2.new(0, 200, 0, 48), Position = UDim2.fromOffset(0, 48), BackgroundTransparency = 0.1,
	BackgroundColor3 = C.bg, Font = Enum.Font.GothamBlack, TextSize = 24, TextXAlignment = Enum.TextXAlignment.Center, Text = "$0", ZIndex = 21,
})
corner(moneyBox, 8)
Wg.flyBtn = make("TextButton", {
	Size = UDim2.new(0, 200, 0, 124), Position = UDim2.fromOffset(0, 104),
	BackgroundColor3 = C.white, TextColor3 = C.bg, Font = Enum.Font.GothamBlack, TextSize = 30, Text = "ЛЕТЕТЬ", ZIndex = 21,
}, Wg.flyDock)
corner(Wg.flyBtn, 8)
Wg.flyHint = label(Wg.flyBtn, { Position = UDim2.new(0, 0, 1, -30), Size = UDim2.new(1, 0, 0, 20), TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Center, Text = "Enter" })

-- промокоды
Wg.codesBtn = make("TextButton", {
	Text = "КОДЫ", Size = UDim2.new(0, 200, 0, 40), Position = UDim2.fromOffset(0, 0),
	BackgroundColor3 = C.panel, TextColor3 = C.yellow, Font = Enum.Font.GothamBold, TextSize = 16, ZIndex = 21,
}, Wg.flyDock)""",
        """Wg.flyGrip = make("TextButton", {
	Text = "", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = C.cyan,
	BackgroundTransparency = 1, AutoButtonColor = false,
	Size = UDim2.fromOffset(1, 1), Position = UDim2.fromOffset(0, 0), ZIndex = 21, Visible = false,
}, Wg.flyDock)
local moneyBox = label(Wg.flyDock, {
	Size = UDim2.new(0, 120, 0, 40), Position = UDim2.fromOffset(0, 4), BackgroundTransparency = 0.1,
	BackgroundColor3 = C.bg, Font = Enum.Font.GothamBlack, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Text = "$0", ZIndex = 21,
})
corner(moneyBox, 8)
Wg.codesBtn = make("TextButton", {
	Text = "Коды", Size = UDim2.new(0, 88, 0, 40), Position = UDim2.fromOffset(128, 4),
	BackgroundColor3 = C.panel, TextColor3 = C.yellow, Font = Enum.Font.GothamBold, TextSize = 16, ZIndex = 21,
}, Wg.flyDock)
corner(Wg.codesBtn, 8)
stroke(Wg.codesBtn, C.yellow, 1)
Wg.paintBtn = make("TextButton", {
	Text = "Окраска", Size = UDim2.fromOffset(140, 48), AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -248, 1, -156),
	BackgroundColor3 = Color3.fromRGB(40, 44, 54), TextColor3 = C.white, Font = Enum.Font.GothamBold, TextSize = 16, ZIndex = 24,
}, hangarUI)
corner(Wg.paintBtn, 10)
Wg.paintBtn.MouseButton1Click:Connect(function()
	if Wg.liveryBox then Wg.liveryBox.Visible = not Wg.liveryBox.Visible end
end)
Wg.flyBtn = make("TextButton", {
	Size = UDim2.fromOffset(220, 52), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -156),
	BackgroundColor3 = Color3.fromRGB(255, 168, 32), TextColor3 = Color3.fromRGB(20, 20, 20), Font = Enum.Font.GothamBlack, TextSize = 20, Text = "Сесть в самолёт", ZIndex = 24,
}, hangarUI)
corner(Wg.flyBtn, 10)
Wg.flyHint = label(Wg.flyBtn, { Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 1), TextSize = 1, Font = Enum.Font.GothamBold, TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Center, Text = "", Visible = false })
""",
        "hangar money codes cta",
    )
    # codesBtn corner/stroke were applied after old codesBtn — keep following corner/stroke if still present
    text = text.replace(
        """corner(Wg.codesBtn, 8)
stroke(Wg.codesBtn, C.yellow, 1)
Wg.codesPanel = make("Frame", {""",
        """Wg.codesPanel = make("Frame", {""",
        1,
    )

    text = must_replace(
        text,
        """Wg.closeBtn = make("TextButton", {
	Text = "НАЗАД", Size = UDim2.new(0, 110, 0, 36), Position = UDim2.new(1, -134, 0, 50),
	BackgroundColor3 = C.panel, TextColor3 = C.text, Font = Enum.Font.GothamBold, TextSize = 14,
}, hangarUI)""",
        """Wg.closeBtn = make("TextButton", {
	Text = "<", Size = UDim2.new(0, 44, 0, 44), Position = UDim2.new(0, 16, 0, 12),
	BackgroundColor3 = C.panel, TextColor3 = C.text, Font = Enum.Font.GothamBlack, TextSize = 22,
}, hangarUI)""",
        "hangar back",
    )
    text = must_replace(
        text,
        """Wg.flyDockHome = function()
	if Wg.isPhoneNow() then return Vector2.new(0, 1), UDim2.new(1, -224, 1, -150) end
	return Vector2.new(0, 1), UDim2.new(0, 48, 1, -270)
end
Wg.layoutHangar = function()
	local vp = camera.ViewportSize
	local phone = Wg.isPhoneNow()
	local k = phone and math.clamp(math.min(vp.X / 1110, vp.Y / 500), 0.5, 1) or 1
	Wg.hangarScale.Scale = k
	hangarUI.Size = UDim2.fromScale(1 / k, 1 / k)
	Wg.descL.Visible = not phone
	for _, b in pairs(statBars) do b.t.Parent.Visible = not phone end
	info.Position = UDim2.new(0, 24, 0, phone and 90 or 60) -- на телефоне ниже кнопок Roblox
	liveryBox.Position = UDim2.new(0, phone and 196 or 24, 1, -236) -- на телефоне не заезжает под «ЛЕТЕТЬ»
	Wg.flyBtn.Size = UDim2.new(0, 200, 0, phone and 70 or 124)
	Wg.rightBtn.Position = UDim2.new(1, phone and -300 or -80, 0.42, 0)
	if not Wg.flyDock:GetAttribute("UserMoved") then
		Wg.flyDock.AnchorPoint, Wg.flyDock.Position = Wg.flyDockHome()
	end
end""",
        """Wg.flyDockHome = function()
	return Vector2.new(1, 0), UDim2.new(1, -16, 0, 12)
end
Wg.layoutHangar = function()
	local vp = camera.ViewportSize
	local phone = Wg.isPhoneNow()
	local k = phone and math.clamp(math.min(vp.X / 1110, vp.Y / 500), 0.5, 1) or 1
	Wg.hangarScale.Scale = k
	hangarUI.Size = UDim2.fromScale(1 / k, 1 / k)
	Wg.descL.Visible = false
	for _, b in pairs(statBars) do b.t.Parent.Visible = false end
	info.Position = UDim2.new(0, 24, 0, 64)
	if Wg.liveryBox then
		Wg.liveryBox.AnchorPoint = Vector2.new(1, 1)
		Wg.liveryBox.Position = UDim2.new(1, -24, 1, -168)
	end
	Wg.flyBtn.Size = UDim2.fromOffset(phone and 180 or 220, 52)
	Wg.flyBtn.AnchorPoint = Vector2.new(1, 1)
	Wg.flyBtn.Position = UDim2.new(1, -20, 1, -156)
	if Wg.paintBtn then
		Wg.paintBtn.AnchorPoint = Vector2.new(1, 1)
		Wg.paintBtn.Position = UDim2.new(1, phone and -208 or -248, 1, -156)
	end
	Wg.flyDock.AnchorPoint, Wg.flyDock.Position = Wg.flyDockHome()
end""",
        "layout hangar mockup",
    )
    text = must_replace(
        text,
        'Wg.countL.Text = ("%s %d / %d"):format(Wg.hangarTab == "car" and "АВТО" or "САМОЛЁТ", sel, #names)',
        'Wg.countL.Text = ("%d из %d"):format(sel, #names)',
        "count iz",
    )
    text = must_replace(
        text,
        """		Wg.flyBtn.Text = "НА ВОЕННОЙ БАЗЕ"
		Wg.flyBtn.BackgroundColor3 = Color3.fromRGB(90, 70, 50)
		Wg.descL.Text = "Стоит на военной базе. Угони с площадки."
	elseif owned(name) then
		Wg.flyBtn.Text = t:GetAttribute("FCCar") == true and "ПОЕХАТЬ" or "ЛЕТЕТЬ"
		Wg.flyBtn.BackgroundColor3 = C.white
	else
		Wg.flyBtn.Text = "КУПИТЬ\\n$" .. price
		Wg.flyBtn.BackgroundColor3 = money() >= price and C.yellow or Color3.fromRGB(120, 120, 120)
	end""",
        """		Wg.flyBtn.Text = "На военной базе"
		Wg.flyBtn.BackgroundColor3 = Color3.fromRGB(90, 70, 50)
		Wg.descL.Text = "Стоит на военной базе. Угони с площадки."
	elseif owned(name) then
		Wg.flyBtn.Text = "Сесть в " .. name
		Wg.flyBtn.BackgroundColor3 = Color3.fromRGB(255, 168, 32)
		Wg.flyBtn.TextColor3 = Color3.fromRGB(20, 20, 20)
	else
		Wg.flyBtn.Text = "Купить $" .. price
		Wg.flyBtn.BackgroundColor3 = money() >= price and Color3.fromRGB(255, 168, 32) or Color3.fromRGB(120, 120, 120)
		Wg.flyBtn.TextColor3 = Color3.fromRGB(20, 20, 20)
	end""",
        "cta sit in vehicle",
    )
    text = must_replace(
        text,
        'Wg.tabPlane.Text = "САМОЛЁТЫ  " .. nPlane\n\tWg.tabCar.Text = "АВТО  " .. nCar',
        'Wg.tabPlane.Text = "Авиация  " .. nPlane\n\tWg.tabCar.Text = "Авто  " .. nCar',
        "tab counts",
    )
    text = must_replace(
        text,
        'local b = make("TextButton", { Size = UDim2.new(0, 170, 1, -8), BackgroundColor3 = C.panel, Text = "", LayoutOrder = i }, strip)',
        'local b = make("TextButton", { Size = UDim2.new(0, 168, 1, -8), BackgroundColor3 = Color3.fromRGB(28, 32, 40), Text = "", LayoutOrder = i }, strip)',
        "card size",
    )
    text = must_replace(
        text,
        'c.stroke.Color = (i == sel) and C.white or C.line\n\t\tc.stroke.Thickness = (i == sel) and 2 or 1',
        'c.stroke.Color = (i == sel) and Color3.fromRGB(255, 168, 32) or C.line\n\t\tc.stroke.Thickness = (i == sel) and 2 or 1',
        "card orange select",
    )

    # Splash uses embedded art, not the dead rbxassetid
    text = must_replace(
        text,
        'local TITLE_ART = "rbxassetid://124224968215092" -- Loading.png: cinematic zombie-airport escape',
        'local TITLE_ART = "rbxasset://textures/WTS_v216_loading.png" -- loading-art.jpg zombie airport',
        "title art uri",
    )
    text = must_replace(
        text,
        """	local tv = Net and Net:FindFirstChild("TitleImage")
	local img = (tv and tv:IsA("StringValue") and tv.Value ~= "" and tv.Value) or TITLE_ART
	local art = make("ImageLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = img,
		ScaleType = Enum.ScaleType.Crop, ZIndex = 2,
	}, splash)
	task.spawn(function()
		pcall(function() game:GetService("ContentProvider"):PreloadAsync({art}) end)
	end)""",
        """	local img = TITLE_ART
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
	end)""",
        "splash paint art",
    )

    path.write_text(text, encoding="utf-8")
    print("patched FlyCrashClient")


def patch_botrace() -> None:
    path = SCRIPTS / "BotRace.lua"
    text = path.read_text(encoding="utf-8")
    text = must_replace(
        text,
        "local function isTouchIcon() return UserInputService.TouchEnabled end",
        "local function isTouchIcon() return false end -- подписи вместо кружков",
        "botrace labeled icons",
    )
    text = must_replace(
        text,
        """		if phone then
			call.Size = UDim2.fromOffset(52, 52)
			call.Position = UDim2.new(1, -280, 0, 36)
			hudIcon(call, "taxi", true, "")
		else
			call.Size = UDim2.fromOffset(130, 42)
			call.Position = UDim2.new(0, 190, 0, 58)
			hudIcon(call, "taxi", false, (pad and "LB · " or (touch and "" or "T · ")) .. "ТАКСИ")
		end""",
        """		call.Size = UDim2.fromOffset(72, 56)
		call.Position = UDim2.new(1, -236, 0, 8)
		hudIcon(call, "taxi", false, "Такси")""",
        "taxi labeled",
    )
    text = must_replace(
        text,
        """				if phone then
					btn.Size = UDim2.fromOffset(52, 52)
					btn.Position = UDim2.new(1, -224, 0, 36)
					hudIcon(btn, "map", true, "")
				else
					btn.Size = UDim2.fromOffset(130, 42)
					btn.Position = UDim2.new(0, 328, 0, 58)
					hudIcon(btn, "map", false, (pad and (seat and "▲ · " or "RB · ") or (touch and "" or "Tab · ")) .. "КАРТА")
				end""",
        """				btn.Size = UDim2.fromOffset(72, 56)
				btn.Position = UDim2.new(1, -312, 0, 8)
				hudIcon(btn, "map", false, "Карта")""",
        "map labeled",
    )

    # Hunger block: replace whole old UI
    start = text.find("---------------------------------------------------------------- ГОЛОД:")
    end = text.find("---------------------------------------------------------------- КАРТА: мини-карта")
    if start < 0 or end < 0 or end <= start:
        raise SystemExit("hunger/map anchors missing")
    text = text[:start] + HUNGER_UI.strip() + "\n\n" + text[end:]

    text = must_replace(
        text,
        """			if phone then
				btn.Size = UDim2.fromOffset(52, 52)
				btn.Position = UDim2.new(1, -168, 0, 36)
				hudIcon(btn, "bag", true, "")
			else
				btn.Size = UDim2.fromOffset(130, 42)
				btn.Position = touch and UDim2.new(0, 190, 0, 106) or UDim2.new(0, 466, 0, 58)
				hudIcon(btn, "bag", false, (isPad() and "LT · " or (touch and "" or "I · ")) .. "ВЕЩИ" .. (n > 0 and ("  " .. n) or ""))
			end""",
        """			btn.Visible = false -- Вещи открываются из «Ещё»
			btn.Size = UDim2.fromOffset(72, 56)
			btn.Position = UDim2.new(1, -180, 0, 70)""",
        "hide bag button",
    )
    text = must_replace(
        text,
        """		btn.Visible = ok and not open
		if ok then
			local n = 0
			for _, v in pairs(state.c) do n += v end
			local phone = isTouchIcon()
			btn.Visible = false -- Вещи открываются из «Ещё»""",
        """		btn.Visible = false
		if ok then
			local n = 0
			for _, v in pairs(state.c) do n += v end
			local phone = isTouchIcon()
			btn.Visible = false -- Вещи открываются из «Ещё»""",
        "bag visibility false",
    )
    # Open bag from dropdown attribute
    if "FCOpenItems" not in text:
        text = must_replace(
            text,
            "	ev:FireServer(\"get\")\n\n	-- кнопка на экране: на компьютере справа от «КАРТА», на планшете под «ТАКСИ»",
            "	ev:FireServer(\"get\")\n"
            "	player:GetAttributeChangedSignal(\"FCOpenItems\"):Connect(function()\n"
            "		if player:GetAttribute(\"FCOpenItems\") then show() end\n"
            "	end)\n\n"
            "	-- кнопка на экране: на компьютере справа от «КАРТА», на планшете под «ТАКСИ»",
            "open bag from dropdown",
        )

    text = must_replace(
        text,
        """		local phone = isTouchIcon()
		if phone then
			btn.Size = UDim2.fromOffset(52, 52)
			btn.Position = UDim2.new(1, -336, 0, 36)
			hudIcon(btn, "mup", true, "")
		else
			btn.Size = UDim2.fromOffset(110, 42)
			btn.Position = UDim2.new(0, 604, 0, 58)
			hudIcon(btn, "mup", false, "МУП")
		end""",
        """		btn.Visible = false -- МУП без кружка «M»; вход через двери здания
		btn.Size = UDim2.fromOffset(72, 56)""",
        "hide mup circle",
    )

    path.write_text(text, encoding="utf-8")
    print("patched BotRace")


def make_loading_art_module(source: str) -> ET.Element:
    ms = ET.Element("Item", {"class": "ModuleScript", "referent": ref()})
    lp = ET.SubElement(ms, "Properties")
    ps = ET.SubElement(lp, "ProtectedString", {"name": "Source"})
    ps.text = source
    linked = ET.SubElement(lp, "Content", {"name": "LinkedSource"})
    ET.SubElement(linked, "null")
    ET.SubElement(lp, "BinaryString", {"name": "AttributesSerialize"})
    ET.SubElement(lp, "SecurityCapabilities", {"name": "Capabilities"}).text = "0"
    ET.SubElement(lp, "bool", {"name": "DefinesCapabilities"}).text = "false"
    ET.SubElement(lp, "UniqueId", {"name": "HistoryId"}).text = "00000000000000000000000000000000"
    ET.SubElement(lp, "string", {"name": "Name"}).text = "LoadingArt"
    ET.SubElement(lp, "BinaryString", {"name": "SerializedOverrides"})
    ET.SubElement(lp, "int64", {"name": "SourceAssetId"}).text = "-1"
    ET.SubElement(lp, "SharedString", {"name": "Tags"}).text = "yuZpQdnvvUBOTYh1jqZ2cA=="
    ET.SubElement(lp, "UniqueId", {"name": "UniqueId"}).text = uid()
    return ms


def set_image_label_uri(it: ET.Element, uri: str) -> None:
    props = it.find("Properties")
    if props is None:
        return
    found_content = False
    for child in list(props):
        if child.tag == "Content" and child.get("name") in ("ImageContent", "Image"):
            uri_el = child.find("uri")
            if uri_el is None:
                uri_el = ET.SubElement(child, "uri")
            uri_el.text = uri
            found_content = True
        if child.tag == "string" and child.get("name") == "Image":
            child.text = uri
    if not found_content:
        ic = ET.SubElement(props, "Content", {"name": "ImageContent"})
        ET.SubElement(ic, "uri").text = uri
    # also keep legacy Image string for older Studio
    has_image_str = any(c.tag == "string" and c.get("name") == "Image" for c in props)
    if not has_image_str:
        el = ET.Element("string", {"name": "Image"})
        el.text = uri
        props.append(el)


def bake_place() -> None:
    if OUT_FILE.exists() and OUT_FILE.resolve() == SRC215.resolve():
        raise SystemExit("refusing to overwrite v215")
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    print("copy place from v215…")
    shutil.copy2(SRC215, OUT_FILE)

    thumb = OUT_DIR / "WTS_v216_loading.png"
    if thumb.exists():
        shutil.copy2(thumb, OUT_DIR / "thumbnail_loading.png")

    sources = {
        "FlyCrashClient": (SCRIPTS / "FlyCrashClient.lua").read_text(encoding="utf-8"),
        "BotRace": (SCRIPTS / "BotRace.lua").read_text(encoding="utf-8"),
    }
    assert 'vl.Text = "v216"' in sources["FlyCrashClient"]
    assert "HungerChip" in sources["BotRace"]
    assert "Голод! →" not in sources["BotRace"]
    assert "Авиация" in sources["FlyCrashClient"]
    assert "Сесть в " in sources["FlyCrashClient"]
    art_lua = (OUT_DIR / "LoadingArt.lua").read_text(encoding="utf-8")
    assert "b64" in art_lua

    print("parse rbxlx…")
    tree = ET.parse(OUT_FILE)
    root = tree.getroot()
    updated = 0
    loading_gui = None
    loading_script = None
    art_label = None
    for it in root.iter("Item"):
        cls = it.get("class")
        n = item_name(it)
        if cls in ("Script", "LocalScript", "ModuleScript") and n in sources:
            if set_source(it, sources[n]):
                updated += 1
                print("updated", n)
        if cls == "StringValue" and n == "TitleImage":
            set_string_value(it, TITLE_ART)
            print("set TitleImage", TITLE_ART)
        if cls == "ScreenGui" and n == "LoadingGui":
            loading_gui = it
        if cls == "LocalScript" and n == "LoadingScript":
            loading_script = it
        if cls == "ImageLabel" and n == "Art":
            # only LoadingGui art: parent check via later
            art_label = it

    if updated < 2:
        raise SystemExit(f"updated only {updated} scripts")
    if loading_gui is None or loading_script is None:
        raise SystemExit("LoadingGui/LoadingScript missing")

    # Art is child of LoadingGui
    art_label = None
    for child in loading_gui:
        if child.tag == "Item" and item_name(child) == "Art":
            art_label = child
        if child.tag == "Item" and item_name(child) == "LoadingArt":
            loading_gui.remove(child)
    if art_label is None:
        raise SystemExit("LoadingGui/Art missing")
    set_image_label_uri(art_label, ART_URI)
    print("set LoadingGui Art", ART_URI)

    if not set_source(loading_script, LOADING_SCRIPT):
        raise SystemExit("could not set LoadingScript")
    print("updated LoadingScript")
    loading_gui.append(make_loading_art_module(art_lua))
    print("injected LoadingArt module")

    print("write…")
    tree.write(OUT_FILE, encoding="utf-8", xml_declaration=True)
    print(f"готово: {OUT_FILE} ({OUT_FILE.stat().st_size // 1_000_000} MB)")


def write_notes() -> None:
    notes = """# WelcomeToSerbia_v216

Файл: `WelcomeToSerbia_v216.rbxlx`  
База: v215 (не перезаписана).

## Как открыть

1. Studio → File → Open → `C:\\stROBLOX\\WelcomeToSerbia_v216\\WelcomeToSerbia_v216.rbxlx`
2. Play. В углу должно быть **v216**.

## Загрузка

1. Фон — картинка побега из аэропорта (зомби, трап), не чёрный экран.
2. `LoadingGui/Art` Image = `rbxasset://textures/WTS_v216_loading.png` плюс пиксели в `LoadingArt`.
3. Файл картинки: `WTS_v216_loading.png` (скопирован в content/textures Studio).

## Голод

Маленький чип «Сытость N%» под деньгами. Стрелка в мире только когда сытость ≤ 35%. Плашки «Голод! → Макдоналдс» на весь экран нет.

## Ангар и HUD

Ангар как макет: Ангар, Авиация / Авто, деньги, Коды, Окраска, оранжевая «Сесть в …», карусель карточек.
Верхняя полоса: Карта, Такси, Ангар, Ещё (Вещи / Подсказки).

Геймплей v215 (ВПП, МУП, лобби) сохранён.
"""
    (OUT_DIR / "NOTES.md").write_text(notes, encoding="utf-8")
    print("wrote NOTES.md")


def main() -> None:
    if not SRC215.exists():
        raise SystemExit(f"missing base: {SRC215}")
    patch_client()
    patch_botrace()
    bake_place()
    write_notes()


if __name__ == "__main__":
    main()
