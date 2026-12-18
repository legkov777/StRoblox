# -*- coding: utf-8 -*-
"""Patch v212 → v213: PUBG HUD, lobby, MUP doors/queue, airbase yaw, city parking. Keeps v212."""
from __future__ import annotations

import shutil
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(r"C:\stROBLOX")
SCRIPTS = ROOT / "_tmp_v210_scripts"
SRC212 = ROOT / "WelcomeToSerbia_v212" / "WelcomeToSerbia_v212.rbxlx"
OUT_DIR = ROOT / "WelcomeToSerbia_v213"
OUT_FILE = OUT_DIR / "WelcomeToSerbia_v213.rbxlx"


def must_replace(text: str, old: str, new: str, label: str) -> str:
    if old not in text:
        raise SystemExit(f"missing block: {label}")
    return text.replace(old, new, 1)


def replace_all(text: str, old: str, new: str, label: str, expect: int | None = None) -> str:
    n = text.count(old)
    if n == 0:
        raise SystemExit(f"missing block: {label}")
    if expect is not None and n != expect:
        raise SystemExit(f"{label}: expected {expect} hits, got {n}")
    return text.replace(old, new)


def patch_client() -> None:
    path = SCRIPTS / "FlyCrashClient.lua"
    text = path.read_text(encoding="utf-8")
    text = text.replace('vl.Text = "v212"', 'vl.Text = "v213"', 1)

    # PUBG-style: nearly clear plates (text + stroke carry the HUD)
    text = must_replace(
        text,
        "Size = UDim2.new(0, width, 1, 0), BackgroundColor3 = C.bg, BackgroundTransparency = 0.55,",
        "Size = UDim2.new(0, width, 1, 0), BackgroundColor3 = C.bg, BackgroundTransparency = 0.88,",
        "hud stat plate pubg",
    )
    text = must_replace(
        text,
        """\tSize = UDim2.new(0, 300, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(1, -310, 0, 92),
\tBackgroundColor3 = C.bg, BackgroundTransparency = 0.55, BorderSizePixel = 0, Visible = false, ZIndex = 18,""",
        """\tSize = UDim2.new(0, 300, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(1, -310, 0, 92),
\tBackgroundColor3 = C.bg, BackgroundTransparency = 0.88, BorderSizePixel = 0, Visible = false, ZIndex = 18,""",
        "mission plate pubg",
    )
    text = must_replace(
        text,
        """\tSize = UDim2.new(0, 170, 0, 46), Position = UDim2.new(0, 10, 0, 56), BackgroundTransparency = 0.55,
\tBackgroundColor3 = C.bg, Font = Enum.Font.GothamBlack, TextSize = 26, TextColor3 = GOLD,""",
        """\tSize = UDim2.new(0, 170, 0, 46), Position = UDim2.new(0, 10, 0, 56), BackgroundTransparency = 0.9,
\tBackgroundColor3 = C.bg, Font = Enum.Font.GothamBlack, TextSize = 26, TextColor3 = GOLD,""",
        "wallet pubg",
    )
    text = must_replace(
        text,
        """\tSize = UDim2.new(0, 300, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(0, 10, 0, 112),
\tBackgroundColor3 = C.bg, BackgroundTransparency = 0.55, BorderSizePixel = 0, ZIndex = 20,""",
        """\tSize = UDim2.new(0, 300, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(0, 10, 0, 112),
\tBackgroundColor3 = C.bg, BackgroundTransparency = 0.88, BorderSizePixel = 0, ZIndex = 20,""",
        "msgBox pubg",
    )
    text = must_replace(
        text,
        "\t\tmission.BackgroundTransparency = phone and 0.62 or 0.55",
        "\t\tmission.BackgroundTransparency = phone and 0.92 or 0.88",
        "mission phone pubg",
    )
    # hull / coach: less black fill
    text = must_replace(
        text,
        "\t\tBackgroundColor3 = C.bg, BackgroundTransparency = 0.1, BorderSizePixel = 0, Visible = false, ZIndex = 30,",
        "\t\tBackgroundColor3 = C.bg, BackgroundTransparency = 0.85, BorderSizePixel = 0, Visible = false, ZIndex = 30,",
        "hull pubg",
    )
    text = must_replace(
        text,
        """\tVisible = false, Size = UDim2.new(0, 520, 0, 92), Position = UDim2.new(0.5, -260, 0, 108),
\tBackgroundColor3 = C.bg, BackgroundTransparency = 0.1, BorderSizePixel = 0, ZIndex = 15,""",
        """\tVisible = false, Size = UDim2.new(0, 520, 0, 92), Position = UDim2.new(0.5, -260, 0, 108),
\tBackgroundColor3 = C.bg, BackgroundTransparency = 0.85, BorderSizePixel = 0, ZIndex = 15,""",
        "coach pubg",
    )

    # Exit-style icon buttons: round, high transparency, thin stroke
    text = must_replace(
        text,
        """local function hudIcon(btn, kind, useIcon, label)
\tif not useIcon then
\t\thudClearPic(btn)
\t\tbtn.Text = label or btn.Text
\t\treturn
\tend
\tbtn.Text = ""
\tlocal root = hudPicRoot(btn)""",
        """local function styleExitIcon(btn)
\t-- как кнопка Exit в Roblox: круг, почти прозрачный фон, тонкая обводка
\tbtn.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
\tbtn.BackgroundTransparency = 0.55
\tlocal c = btn:FindFirstChildOfClass("UICorner")
\tif not c then c = Instance.new("UICorner") c.Parent = btn end
\tc.CornerRadius = UDim.new(1, 0)
\tlocal s = btn:FindFirstChildOfClass("UIStroke")
\tif not s then s = Instance.new("UIStroke") s.Parent = btn end
\ts.Color, s.Thickness, s.Transparency = Color3.fromRGB(230, 235, 245), 1.5, 0.35
\ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
end
local function hudIcon(btn, kind, useIcon, label)
\tif not useIcon then
\t\thudClearPic(btn)
\t\tbtn.Text = label or btn.Text
\t\treturn
\tend
\tbtn.Text = ""
\tstyleExitIcon(btn)
\tlocal root = hudPicRoot(btn)""",
        "exit-style hudIcon",
    )

    path.write_text(text, encoding="utf-8")
    print("patched FlyCrashClient")


def patch_botrace() -> None:
    path = SCRIPTS / "BotRace.lua"
    text = path.read_text(encoding="utf-8")

    # Lobby: no black tip plate — text + stroke only
    text = must_replace(
        text,
        """local tip = Instance.new("TextLabel")
tip.AnchorPoint, tip.Position, tip.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 44), UDim2.fromOffset(330, 44)
tip.BackgroundColor3, tip.BackgroundTransparency = BG, 0.15
tip.Font, tip.TextSize, tip.TextColor3 = Enum.Font.GothamBlack, 20, TEXT
tip.Parent = lobby
Instance.new("UICorner").Parent = tip
local edge = Instance.new("UIStroke")
edge.Color, edge.Thickness, edge.ApplyStrokeMode = YELLOW, 2, Enum.ApplyStrokeMode.Border
edge.Parent = tip""",
        """local tip = Instance.new("TextLabel")
tip.AnchorPoint, tip.Position, tip.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 44), UDim2.fromOffset(360, 40)
tip.BackgroundColor3, tip.BackgroundTransparency = BG, 1 -- без чёрной плашки (PUBG / Exit)
tip.Font, tip.TextSize, tip.TextColor3 = Enum.Font.GothamBlack, 20, TEXT
tip.TextStrokeTransparency, tip.TextStrokeColor3 = 0.35, Color3.new(0, 0, 0)
tip.Parent = lobby
local edge = Instance.new("UIStroke")
edge.Color, edge.Thickness, edge.Transparency, edge.ApplyStrokeMode = YELLOW, 1.5, 0.55, Enum.ApplyStrokeMode.Border
edge.Parent = tip""",
        "lobby tip clear",
    )
    # Go button: Exit-style round, not a solid plate
    text = must_replace(
        text,
        """local go = Instance.new("TextButton")
go.AnchorPoint, go.Position, go.Size = Vector2.new(1, 0), UDim2.new(1, -16, 0, 44), UDim2.fromOffset(120, 44)
go.BackgroundColor3, go.TextColor3 = Color3.fromRGB(40, 180, 90), Color3.new(1, 1, 1)
go.Font, go.TextSize, go.Text = Enum.Font.GothamBlack, 18, "В ИГРУ"
go.Parent = lobby
Instance.new("UICorner").Parent = go""",
        """local go = Instance.new("TextButton")
go.AnchorPoint, go.Position, go.Size = Vector2.new(1, 0), UDim2.new(1, -16, 0, 40), UDim2.fromOffset(108, 40)
go.BackgroundColor3, go.BackgroundTransparency = Color3.fromRGB(40, 180, 90), 0.35
go.TextColor3 = Color3.new(1, 1, 1)
go.Font, go.TextSize, go.Text = Enum.Font.GothamBlack, 16, "В ИГРУ"
go.Parent = lobby
local goCorner = Instance.new("UICorner")
goCorner.CornerRadius = UDim.new(1, 0)
goCorner.Parent = go
local goStroke = Instance.new("UIStroke")
goStroke.Color, goStroke.Thickness, goStroke.Transparency = Color3.fromRGB(200, 255, 210), 1.5, 0.4
goStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
goStroke.Parent = go""",
        "lobby go exit-style",
    )

    # Exit-style for touch HUD icons in BotRace (same helper as client idea)
    text = must_replace(
        text,
        """local function hudIcon(btn, kind, useIcon, label)
\tif not useIcon then
\t\thudClearPic(btn)
\t\tbtn.Text = label or btn.Text
\t\treturn
\tend
\tbtn.Text = ""
\tlocal root = hudPicRoot(btn)""",
        """local function styleExitIcon(btn)
\tbtn.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
\tbtn.BackgroundTransparency = 0.55
\tlocal c = btn:FindFirstChildOfClass("UICorner")
\tif not c then c = Instance.new("UICorner") c.Parent = btn end
\tc.CornerRadius = UDim.new(1, 0)
\tlocal s = btn:FindFirstChildOfClass("UIStroke")
\tif not s then s = Instance.new("UIStroke") s.Parent = btn end
\ts.Color, s.Thickness, s.Transparency = Color3.fromRGB(230, 235, 245), 1.5, 0.35
\ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
end
local function hudIcon(btn, kind, useIcon, label)
\tif not useIcon then
\t\thudClearPic(btn)
\t\tbtn.Text = label or btn.Text
\t\treturn
\tend
\tbtn.Text = ""
\tstyleExitIcon(btn)
\tlocal root = hudPicRoot(btn)""",
        "botrace exit-style icons",
    )

    path.write_text(text, encoding="utf-8")
    print("patched BotRace")


MUP_BUILDING_NEW = r'''
-- МУП: стеклянное здание — очередь, стойки, распахивающиеся двери, охрана
local MUP = { 5, 6 }
local function mupHouse(root)
	local X0, ZC = lotAt(MUP[1], MUP[2])
	X0 = X0 - 10
	local model = folder("MupOffice", root)
	local WHITE, STONE, BLUE, WOOD = rgb(236, 240, 246), rgb(200, 204, 212), rgb(32, 72, 140), rgb(110, 74, 44)
	local GOLD, GLASS = rgb(222, 178, 70), rgb(150, 205, 230)
	local function at(a, h, b) return Vector3.new(X0 - b, LOT_TOP + h, ZC + a) end
	local function B(name, a0, a1, h0, h1, b0, b1, col, mat, soft)
		return (soft and deco or P)(model, name, Vector3.new(b1 - b0, h1 - h0, a1 - a0),
			CFrame.new(at((a0 + a1) / 2, (h0 + h1) / 2, (b0 + b1) / 2)), col, mat)
	end
	local function glassWin(name, a0, a1, h0, h1, b0, b1)
		local g = B(name, a0, a1, h0, h1, b0, b1, GLASS, Mat.Glass)
		g.Transparency = 0.48
		return g
	end
	local function wall(a0, a1, b0, b1)
		B("Wall", a0, a1, 0, 3.2, b0, b1, WHITE, Mat.SmoothPlastic)
		glassWin("Window", a0, a1, 3.2, 14, b0, b1)
		B("Wall", a0, a1, 14, 18, b0, b1, WHITE, Mat.SmoothPlastic)
	end

	B("Floor", -36, 36, -3, 0, -12, 52, STONE, Mat.Marble)
	wall(-36, -8, -12, -11.2)
	wall(8, 36, -12, -11.2)
	B("Wall", -8, 8, 12, 18, -12, -11.2, WHITE, Mat.SmoothPlastic)
	wall(-36, -35.2, -11.2, 51.2)
	wall(35.2, 36, -11.2, 51.2)
	B("Wall", -36, 36, 0, 18, 51.2, 52, WHITE, Mat.SmoothPlastic)
	B("Roof", -37, 37, 18, 19.5, -13, 53, STONE, Mat.Concrete)
	B("Canopy", -14, 14, 11.5, 12.4, -16, -11.5, WHITE, Mat.SmoothPlastic)
	for _, a in ipairs({ -12, -4, 4, 12 }) do
		B("Column", a - 0.7, a + 0.7, 0, 12.4, -15.2, -13.8, STONE, Mat.Marble)
	end
	-- проём без сплошного DoorGap: две створки с HouseDoor (MF.doors открывает по приближению)
	local gap, dh, T = 11.6, 11.0, 0.45
	local baseL = CFrame.new(at(-3, 0, -11.6))
	local baseR = CFrame.new(at(3, 0, -11.6))
	local shutL = baseL * CFrame.new(0, dh / 2, 0)
	local shutR = baseR * CFrame.new(0, dh / 2, 0)
	local ajarL = baseL * CFrame.new(-gap / 4, dh / 2, -gap / 3) * CFrame.Angles(0, math.rad(85), 0)
	local ajarR = baseR * CFrame.new(gap / 4, dh / 2, -gap / 3) * CFrame.Angles(0, math.rad(-85), 0)
	for _, it in ipairs({
		{ "MupDoorL", shutL, ajarL, Vector3.new(gap / 2 - 0.15, dh, T) },
		{ "MupDoorR", shutR, ajarR, Vector3.new(gap / 2 - 0.15, dh, T) },
	}) do
		local q = P(model, it[1], it[4], it[2], GLASS, Mat.Glass)
		q.Transparency = 0.35
		q.CanCollide, q.CanQuery = true, true
		q:SetAttribute("Shut", it[2])
		q:SetAttribute("Ajar", it[3])
		CollectionService:AddTag(q, "HouseDoor")
	end
	-- косяки по бокам проёма
	B("DoorJamb", -8, -6, 0, 11.2, -12, -11.2, WHITE, Mat.SmoothPlastic)
	B("DoorJamb", 6, 8, 0, 11.2, -12, -11.2, WHITE, Mat.SmoothPlastic)
	B("DoorHeader", -6, 6, 11.2, 12, -12, -11.2, WHITE, Mat.SmoothPlastic)

	local board = B("MupSign", -16, 16, 14.2, 17.8, -12.4, -11.6, BLUE)
	sign(board, Enum.NormalId.Right, "МУП", C_WHITE, BLUE)
	light(board, 32, 0.85)
	B("SignStrip", -16.4, 16.4, 17.8, 18.3, -12.5, -11.5, GOLD, Mat.Metal, true)

	B("Carpet", -2.8, 2.8, 0, 0.08, -8, 34, rgb(150, 34, 40), Mat.Fabric, true)
	for i, z in ipairs({ 2, 8, 14, 20, 26 }) do
		local side = (i % 2 == 1) and -1 or 1
		B("QueueRail", side * 10 - 0.2, side * 10 + 0.2, 0, 2.8, z, z + 5.5, GOLD, Mat.Metal, true)
		B("QueuePost", side * 10 - 0.35, side * 10 + 0.35, 0, 3.1, z - 0.35, z + 0.35, STONE, Mat.Metal, true)
	end
	for _, a in ipairs({ -22, -16, 16, 22 }) do
		for _, z in ipairs({ 6, 16 }) do
			B("Bench", a - 3.2, a + 3.2, 1.4, 2, z, z + 2.4, WOOD, Mat.Wood)
			B("BenchLeg", a - 2.6, a + 2.6, 0, 1.4, z + 0.7, z + 1.7, STONE, Mat.Marble)
		end
	end

	for i, a in ipairs({ -20, 0, 20 }) do
		B("Desk" .. i, a - 7, a + 7, 0, 3.2, 36, 40, WOOD, Mat.Wood)
		B("DeskTop" .. i, a - 7.3, a + 7.3, 3.2, 3.55, 35.6, 40.4, rgb(40, 44, 54), Mat.Marble)
		local g = glassWin("DeskGlass" .. i, a - 7, a + 7, 3.55, 8.2, 37.8, 38.2)
		g.Transparency = 0.55
		local num = B("DeskNum" .. i, a - 2.4, a + 2.4, 8.2, 10.2, 37.6, 38.4, BLUE)
		sign(num, Enum.NormalId.Right, "ОКНО " .. i, C_WHITE, BLUE)
		local spot = B("ClerkSpot" .. i, a - 0.5, a + 0.5, 0, 0.1, 43, 44, STONE, nil, true)
		spot.Transparency = 1
		if i == 2 then
			local main = B("ClerkSpot", -0.5, 0.5, 0, 0.1, 43, 44, STONE, nil, true)
			main.Transparency = 1
		end
	end
	local rules = B("MupRules", -18, 18, 6, 14, 50.4, 51, BLUE)
	sign(rules, Enum.NormalId.Right, "ПРОПИСКА · ГРАЖДАНСТВО · ПАСПОРТ\nОЧЕРЕДЬ К ОКНУ · ОХРАНА У ВХОДА", C_WHITE, BLUE)

	-- точки очереди (динамические NPC идут по ним)
	for i, z in ipairs({ 4, 10, 16, 22, 28, 32 }) do
		local q = B("QueueSpot" .. i, -0.4, 0.4, 0, 0.08, z, z + 0.8, STONE, nil, true)
		q.Transparency = 1
	end
	-- вход / выход для живой очереди
	local enter = B("QueueEnter", -0.5, 0.5, 0, 0.08, -18, -17, STONE, nil, true)
	enter.Transparency = 1
	local leave = B("QueueLeave", 12, 13, 0, 0.08, -18, -17, STONE, nil, true)
	leave.Transparency = 1

	local guardSpot = B("GuardSpot", -10.5, -9.5, 0, 0.1, -9, -8, STONE, nil, true)
	guardSpot.Transparency = 1
	-- промпты на неколлидящих частях (не блокируются створками)
	local call = deco(model, "MupBell", Vector3.new(1, 0.6, 0.8), CFrame.new(at(0, 3.85, 36.8)), GOLD, Mat.Metal)
	call.CanQuery = true
	local pr = Instance.new("ProximityPrompt")
	pr.ObjectText, pr.ActionText = "Охрана МУП", "Документы"
	pr.MaxActivationDistance, pr.RequiresLineOfSight = 14, false
	pr.Parent = call
	local gate = deco(model, "GuardBell", Vector3.new(1.2, 1, 0.8), CFrame.new(at(0, 1.7, -10.1)), GOLD, Mat.Metal)
	gate.CanQuery = true
	local pr2 = Instance.new("ProximityPrompt")
	pr2.ObjectText, pr2.ActionText = "Охрана МУП", "Поговорить"
	pr2.MaxActivationDistance, pr2.RequiresLineOfSight = 16, false
	pr2.Parent = gate
	pr:SetAttribute("MupLink", true)
	pr2:SetAttribute("MupLink", true)

	local bb = Instance.new("BillboardGui")
	bb.Size, bb.StudsOffsetWorldSpace, bb.MaxDistance = UDim2.fromOffset(140, 36), Vector3.new(0, 26, 0), 800
	bb.Parent = board
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	l.Font, l.TextScaled, l.TextColor3, l.TextStrokeTransparency, l.Text = Enum.Font.GothamBlack, true, C_WHITE, 0.2, "МУП"
	l.Parent = bb
	return { pr, pr2 }
end
'''

PARKING_HELPER = r'''
-- парковка на несколько машин перед зданием (улица / фасад −b)
local function cityParking(parent, X0, ZC, tag)
	local pad = folder("Parking_" .. tag, parent)
	local function at(a, h, b) return Vector3.new(X0 - b, LOT_TOP + h, ZC + a) end
	-- асфальт: 4–5 мест вдоль фасада
	P(pad, "Lot", Vector3.new(28, 0.35, 52), CFrame.new(at(0, -0.05, -28)), C_ASPH, Mat.Asphalt)
	for i = -2, 2 do
		local a = i * 10
		deco(pad, "StallLine", Vector3.new(0.18, 0.08, 16), CFrame.new(at(a, 0.12, -28)), C_LINE, Mat.SmoothPlastic)
		deco(pad, "StallEnd", Vector3.new(8.5, 0.08, 0.18), CFrame.new(at(a, 0.12, -20)), C_YEL, Mat.SmoothPlastic)
	end
	deco(pad, "LotEdge", Vector3.new(0.25, 0.2, 52), CFrame.new(at(-26, 0.15, -28)), C_YEL, Mat.SmoothPlastic)
	deco(pad, "LotEdge", Vector3.new(0.25, 0.2, 52), CFrame.new(at(26, 0.15, -28)), C_YEL, Mat.SmoothPlastic)
	return pad
end

'''


def patch_mapfeatures() -> None:
    path = SCRIPTS / "MapFeatures.lua"
    text = path.read_text(encoding="utf-8")

    # CollectionService: ensure one module-level binding for HouseDoor tags
    if "local CollectionService = game:GetService(\"CollectionService\")" not in text:
        text = must_replace(
            text,
            "local MF = {}\n\nlocal Terrain = workspace.Terrain",
            "local MF = {}\n\nlocal CollectionService = game:GetService(\"CollectionService\")\nlocal Terrain = workspace.Terrain",
            "CollectionService import",
        )

    # Insert parking helper before cityHall
    if "local function cityParking" not in text:
        text = must_replace(
            text,
            "-- мэрия: здесь просят разрешение на третий и четвёртый дом (условия проверяет FlyCrashServer)",
            PARKING_HELPER.strip() + "\n\n-- мэрия: здесь просят разрешение на третий и четвёртый дом (условия проверяет FlyCrashServer)",
            "parking helper",
        )

    # Replace mupHouse block
    start = text.find("-- МУП: стеклянное здание")
    end = text.find("-- банк «Золотой рейс»:")
    if start < 0 or end < 0 or end <= start:
        raise SystemExit("mupHouse block not found")
    text = text[:start] + MUP_BUILDING_NEW.strip() + "\n\n" + text[end:]

    # Add parking calls inside cityHall / bank / after mup build
    if "cityParking(root, X0, ZC, \"Hall\")" not in text:
        text = must_replace(
            text,
            """\tlocal spot = B(\"ClerkSpot\", -0.5, 0.5, 0, 0.1, 39, 40, STONE, nil, true) -- чиновника ставит OutbreakServer
\tspot.Transparency = 1
\tlocal call = B(\"HallBell\", -0.5, 0.5, 3.8, 4.4, 33.2, 34.2, GOLD, Mat.Metal, true)""",
            """\tcityParking(root, X0, ZC, \"Hall\")
\tlocal spot = B(\"ClerkSpot\", -0.5, 0.5, 0, 0.1, 39, 40, STONE, nil, true) -- чиновника ставит OutbreakServer
\tspot.Transparency = 1
\tlocal call = B(\"HallBell\", -0.5, 0.5, 3.8, 4.4, 33.2, 34.2, GOLD, Mat.Metal, true)""",
            "hall parking",
        )
    if "cityParking(root, X0, ZC, \"Bank\")" not in text:
        text = must_replace(
            text,
            """\tC.teller = prompt(call, \"Касса банка\", \"Положить или снять деньги\", 11)
\tlocal spot = B(\"ClerkSpot\", -8.5, -7.5, 0, 0.1, 31, 32, STONE, nil, true) -- кассира ставит OutbreakServer""",
            """\tcityParking(root, X0, ZC, \"Bank\")
\tC.teller = prompt(call, \"Касса банка\", \"Положить или снять деньги\", 11)
\tlocal spot = B(\"ClerkSpot\", -8.5, -7.5, 0, 0.1, 31, 32, STONE, nil, true) -- кассира ставит OutbreakServer""",
            "bank parking",
        )
    if "cityParking(root, X0, ZC, \"Mup\")" not in text:
        text = must_replace(
            text,
            """\tlocal guardSpot = B(\"GuardSpot\", -10.5, -9.5, 0, 0.1, -9, -8, STONE, nil, true)
\tguardSpot.Transparency = 1
\t-- промпты на неколлидящих частях (не блокируются створками)""",
            """\tcityParking(root, X0, ZC, \"Mup\")
\tlocal guardSpot = B(\"GuardSpot\", -10.5, -9.5, 0, 0.1, -9, -8, STONE, nil, true)
\tguardSpot.Transparency = 1
\t-- промпты на неколлидящих частях (не блокируются створками)""",
            "mup parking",
        )

    path.write_text(text, encoding="utf-8")
    print("patched MapFeatures")


MUP_QUEUE_NPC = r'''
-- МУП: инспектор + сотрудники + живая очередь (пришёл → ждал → обслужен → ушёл) + охрана
task.spawn(function()
	local root = workspace:WaitForChild("Cottages", 300)
	local hall = root and root:WaitForChild("MupOffice", 120)
	if not hall then return end
	while #civTemplates == 0 or not richLooks and os.clock() < 60 do task.wait(0.5) end
	pcall(function()
		local PS = game:GetService("PhysicsService")
		PS:RegisterCollisionGroup("MupGuests")
		PS:CollisionGroupSetCollidable("MupGuests", "MupGuests", false)
	end)
	local function placeClerk(spotName, title, face)
		local spot = hall:FindFirstChild(spotName)
		if not spot then return end
		local who = civTemplates[math.random(#civTemplates)]:Clone()
		local h = who:FindFirstChildOfClass("Humanoid")
		local r = who:FindFirstChild("HumanoidRootPart") or who.PrimaryPart
		if not h or not r then who:Destroy() return end
		who.Name, h.DisplayName = title, title
		r.Anchored = true
		standOn(who, spot.Position, face or Vector3.new(1, 0, 0))
		who.Parent = hall
		setupAnimation(who, h)
	end
	for i = 1, 3 do
		placeClerk("ClerkSpot" .. i, i == 2 and "Инспектор МУП" or ("Сотрудник МУП " .. i), Vector3.new(1, 0, 0))
	end
	do
		local spot = hall:FindFirstChild("GuardSpot")
		if spot then
			local src = (#guardStore:GetChildren() > 0 and guardStore:GetChildren()[math.random(#guardStore:GetChildren())])
				or civTemplates[math.random(#civTemplates)]
			local who = src:Clone()
			local h = who:FindFirstChildOfClass("Humanoid")
			local r = who:FindFirstChild("HumanoidRootPart") or who.PrimaryPart
			if h and r then
				who.Name, h.DisplayName = "Охрана МУП", "Охрана МУП"
				r.Anchored = true
				standOn(who, spot.Position, Vector3.new(0, 0, -1))
				who.Parent = hall
				setupAnimation(who, h)
			else
				who:Destroy()
			end
		end
	end

	-- живая очередь как в Макдоналдсе: приходят с улицы, встают в змейку, у окна «получают» бумагу, уходят
	local spots = {}
	for i = 1, 6 do
		local q = hall:FindFirstChild("QueueSpot" .. i)
		if q then table.insert(spots, q.Position) end
	end
	local enter = hall:FindFirstChild("QueueEnter")
	local leaveP = hall:FindFirstChild("QueueLeave")
	local desk = hall:FindFirstChild("ClerkSpot2") or hall:FindFirstChild("ClerkSpot")
	if #spots == 0 or not enter or not leaveP then return end
	local folderG = Instance.new("Folder")
	folderG.Name = "MupQueue"
	folderG.Parent = hall
	local line = {}
	local function go(gst, goal, limit)
		local t0 = os.clock()
		while gst.m.Parent do
			local d = Vector3.new(goal.X - gst.root.Position.X, 0, goal.Z - gst.root.Position.Z).Magnitude
			if d < 2.2 then return true end
			if os.clock() - t0 > (limit or 14) then
				gst.m:PivotTo(CFrame.new(goal + Vector3.new(0, 3, 0)))
				return true
			end
			gst.hum:MoveTo(Vector3.new(goal.X, gst.root.Position.Y, goal.Z))
			task.wait(0.25)
		end
		return false
	end
	local function guest()
		if #civTemplates == 0 then return end
		local m = civTemplates[math.random(#civTemplates)]:Clone()
		local hum, rootP = m:FindFirstChildOfClass("Humanoid"), rootOf(m)
		if not hum or not rootP then m:Destroy() return end
		for _, q in ipairs(m:GetDescendants()) do
			if q:IsA("BasePart") then pcall(function() q.CollisionGroup = "MupGuests" end) end
		end
		hum.DisplayName = NAMES[math.random(#NAMES)]
		hum.NameDisplayDistance = 22
		hum.WalkSpeed = 12
		local spawn = enter.Position + Vector3.new(math.random(-6, 6), 0, -8)
		m:PivotTo(CFrame.new(groundPos(spawn.X, spawn.Z)))
		m.Parent = folderG
		pcall(function() rootP:SetNetworkOwner(nil) end)
		setupAnimation(m, hum)
		local gst = { m = m, hum = hum, root = rootP }
		table.insert(line, gst)
		local ok = go(gst, enter.Position, 16)
		local at = 0
		local served = false
		while ok and m.Parent and not served do
			local i = table.find(line, gst) or 1
			if i ~= at then
				local slot = spots[math.min(i, #spots)]
				ok = go(gst, slot, 12)
				at = i
				if i == 1 and desk then
					gst.hum:MoveTo(desk.Position)
				end
			end
			task.wait(0.2)
			if ok and (table.find(line, gst) or 1) == 1 then
				task.wait(math.random(35, 55) / 10) -- обслуживание у окна
				served = true
			end
			ok = ok and m.Parent ~= nil
		end
		local ix = table.find(line, gst)
		if ix then table.remove(line, ix) end
		if not m.Parent then return end
		go(gst, leaveP.Position, 12)
		go(gst, leaveP.Position + Vector3.new(18, 0, -12), 10)
		m:Destroy()
	end
	-- держим 3–5 человек в очереди
	while hall.Parent do
		while #line < 4 and #civTemplates > 0 do
			task.spawn(guest)
			task.wait(math.random(25, 55) / 10)
		end
		task.wait(1.2)
	end
end)
'''


def patch_outbreak() -> None:
    path = SCRIPTS / "OutbreakServer.lua"
    text = path.read_text(encoding="utf-8")

    old_start = "-- МУП: инспектор + сотрудники + очередь + охрана (не дублируем clerkAt на ClerkSpot)"
    old_end = "---------------------------------------------------------------- ОХРАНА БАНКА:"
    i0 = text.find(old_start)
    i1 = text.find(old_end)
    if i0 < 0 or i1 < 0:
        # try alternate marker from v212
        old_start2 = "task.spawn(function() -- МУП: ещё работники за окнами"
        i0 = text.find(old_start2)
        if i0 < 0:
            raise SystemExit("MUP outbreak block not found")
        # include the comment line above if present
        prev = text.rfind("\n", 0, i0)
        # find start of comment
        cmt = text.rfind("-- МУП:", 0, i0)
        if cmt > 0:
            i0 = cmt
        i1 = text.find(old_end)
        if i1 < 0:
            raise SystemExit("bank guard marker not found")

    text = text[:i0] + MUP_QUEUE_NPC.strip() + "\n" + text[i1:]
    path.write_text(text, encoding="utf-8")
    print("patched OutbreakServer")


def patch_server() -> None:
    path = SCRIPTS / "FlyCrashServer.lua"
    text = path.read_text(encoding="utf-8")

    # Airbase jets: ~45° so they are not nose-to-tail along the apron
    text = must_replace(
        text,
        """\t\t{ jet or filler, -50, -180, 0 },
\t\t{ jet or filler, -50, -110, 0 },
\t\t{ jet or filler, -50, -40, 0 },
\t\t{ jet or filler, -50, 30, 0 },""",
        """\t\t{ jet or filler, -50, -180, math.rad(45) },
\t\t{ jet or filler, -10, -110, math.rad(45) },
\t\t{ jet or filler, -50, -40, math.rad(45) },
\t\t{ jet or filler, -10, 30, math.rad(45) },""",
        "airbase jet yaw 45",
    )
    path.write_text(text, encoding="utf-8")
    print("patched FlyCrashServer")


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


def bake_place() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    print("copy place from v212…")
    shutil.copy2(SRC212, OUT_FILE)
    sources = {
        "FlyCrashClient": (SCRIPTS / "FlyCrashClient.lua").read_text(encoding="utf-8"),
        "BotRace": (SCRIPTS / "BotRace.lua").read_text(encoding="utf-8"),
        "FlyCrashServer": (SCRIPTS / "FlyCrashServer.lua").read_text(encoding="utf-8"),
        "MapFeatures": (SCRIPTS / "MapFeatures.lua").read_text(encoding="utf-8"),
        "OutbreakServer": (SCRIPTS / "OutbreakServer.lua").read_text(encoding="utf-8"),
    }
    assert 'vl.Text = "v213"' in sources["FlyCrashClient"]
    assert "styleExitIcon" in sources["FlyCrashClient"]
    assert "BackgroundTransparency = 0.88" in sources["FlyCrashClient"]
    assert "styleExitIcon" in sources["BotRace"]
    assert "tip.BackgroundTransparency = BG, 1" in sources["BotRace"] or "tip.BackgroundTransparency = BG, 1" in sources["BotRace"].replace(" ", "")
    assert "MupDoorL" in sources["MapFeatures"]
    assert "cityParking" in sources["MapFeatures"]
    assert "MupQueue" in sources["OutbreakServer"]
    assert "math.rad(45)" in sources["FlyCrashServer"]

    print("parse rbxlx…")
    tree = ET.parse(OUT_FILE)
    root = tree.getroot()
    updated = 0
    for it in root.iter("Item"):
        if it.get("class") not in ("Script", "LocalScript", "ModuleScript"):
            continue
        n = item_name(it)
        if n in sources:
            if set_source(it, sources[n]):
                updated += 1
                print("updated", n)
    print("write…")
    tree.write(OUT_FILE, encoding="utf-8", xml_declaration=True)
    print(f"готово: {updated} → {OUT_FILE} ({OUT_FILE.stat().st_size // 1_000_000} MB)")


def write_notes() -> None:
    notes = """# WelcomeToSerbia_v213

Файл: `WelcomeToSerbia_v213.rbxlx`  
База: v212 (не перезаписана).

## Как открыть

1. Studio → File → Open → `C:\\stROBLOX\\WelcomeToSerbia_v213\\WelcomeToSerbia_v213.rbxlx`
2. Play. В углу должно быть **v213**.

## HUD (PUBG)

1. Плашки приборов / эвакуации / системы / денег почти прозрачные (~0.88–0.9).
2. Иконки Такси / Карта / Вещи / МУП / Ангар / Ещё — стиль Exit: круг, полупрозрачный фон, тонкая обводка.

## Лобби

Подсказка без чёрной плашки (только текст + лёгкий stroke). «В ИГРУ» — круглая полупрозрачная.

## МУП

1. Двери: две створки с `HouseDoor` (открываются при приближении, CanCollide снимается).
2. Промпты на deco-частях (не блокируются створками).
3. Очередь: NPC приходят с улицы, ждут в змейке, обслуживаются у окна, уходят.

## Военная база

Самолёты на перроне повёрнуты ~45° и чуть разнесены по X — не нос в хвост.

## Парковки

Асфальтовые площадки на 5 машин у мэрии, банка и МУП.
"""
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / "NOTES.md").write_text(notes, encoding="utf-8")
    print("wrote NOTES.md")


def main() -> None:
    if not SRC212.exists():
        raise SystemExit(f"missing base: {SRC212}")
    patch_client()
    patch_botrace()
    patch_mapfeatures()
    patch_outbreak()
    patch_server()
    bake_place()
    write_notes()


if __name__ == "__main__":
    main()
