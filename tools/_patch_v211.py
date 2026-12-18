# -*- coding: utf-8 -*-
"""Patch extracted v210 scripts → v211 (mobile HUD icons + MUP), then bake place."""
from __future__ import annotations

import shutil
import uuid
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(r"C:\stROBLOX")
SCRIPTS = ROOT / "_tmp_v210_scripts"
SRC210 = ROOT / "WelcomeToSerbia_v210" / "WelcomeToSerbia_v210.rbxlx"
OUT_DIR = ROOT / "WelcomeToSerbia_v211"
OUT_FILE = OUT_DIR / "WelcomeToSerbia_v211.rbxlx"

ICON_HELPER = r"""
-- пиктограммы HUD: без emoji (в шрифтах Roblox часто квадраты). На телефоне — фигуры, иначе текст.
local function hudClearPic(btn)
	local old = btn:FindFirstChild("HudPic")
	if old then old:Destroy() end
end
local function hudBox(parent, size, pos, color, round)
	local q = Instance.new("Frame")
	q.AnchorPoint = Vector2.new(0.5, 0.5)
	q.Size, q.Position = size, pos
	q.BackgroundColor3, q.BorderSizePixel, q.ZIndex = color, 0, (parent.ZIndex or 1) + 1
	if round then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(round, 0)
		c.Parent = q
	end
	q.Parent = parent
	return q
end
local function hudPicRoot(btn)
	hudClearPic(btn)
	local root = Instance.new("Frame")
	root.Name, root.BackgroundTransparency = "HudPic", 1
	root.Size, root.Position = UDim2.fromScale(1, 1), UDim2.new()
	root.ZIndex = (btn.ZIndex or 1) + 1
	root.Parent = btn
	return root
end
local function hudIcon(btn, kind, useIcon, label)
	if not useIcon then
		hudClearPic(btn)
		btn.Text = label or btn.Text
		return
	end
	btn.Text = ""
	local root = hudPicRoot(btn)
	local ink = Color3.fromRGB(245, 248, 255)
	local dark = Color3.fromRGB(20, 24, 32)
	if kind == "taxi" then
		hudBox(root, UDim2.fromOffset(28, 12), UDim2.new(0.5, 0, 0.48, 0), Color3.fromRGB(255, 210, 40), 0.2)
		hudBox(root, UDim2.fromOffset(18, 8), UDim2.new(0.5, 0, 0.32, 0), Color3.fromRGB(255, 230, 120), 0.15)
		hudBox(root, UDim2.fromOffset(7, 7), UDim2.new(0.5, -10, 0.72, 0), dark, 1)
		hudBox(root, UDim2.fromOffset(7, 7), UDim2.new(0.5, 10, 0.72, 0), dark, 1)
	elseif kind == "map" then
		hudBox(root, UDim2.fromOffset(22, 26), UDim2.new(0.5, 0, 0.48, 0), Color3.fromRGB(90, 180, 255), 0.12)
		hudBox(root, UDim2.fromOffset(8, 8), UDim2.new(0.5, 0, 0.38, 0), Color3.fromRGB(220, 70, 70), 1)
		hudBox(root, UDim2.fromOffset(6, 8), UDim2.new(0.5, 0, 0.58, 0), Color3.fromRGB(220, 70, 70), 0)
	elseif kind == "hangar" then
		hudBox(root, UDim2.fromOffset(30, 10), UDim2.new(0.5, 0, 0.35, 0), Color3.fromRGB(255, 210, 60), 0.05)
		hudBox(root, UDim2.fromOffset(24, 16), UDim2.new(0.5, 0, 0.62, 0), Color3.fromRGB(70, 140, 220), 0.08)
		hudBox(root, UDim2.fromOffset(8, 10), UDim2.new(0.5, 0, 0.55, 0), Color3.fromRGB(240, 245, 255), 0.1)
	elseif kind == "more" then
		for _, dx in ipairs({ -10, 0, 10 }) do
			hudBox(root, UDim2.fromOffset(7, 7), UDim2.new(0.5, dx, 0.5, 0), ink, 1)
		end
	elseif kind == "close" then
		local a = hudBox(root, UDim2.fromOffset(22, 4), UDim2.new(0.5, 0, 0.5, 0), ink, 0.2)
		a.Rotation = 45
		local b = hudBox(root, UDim2.fromOffset(22, 4), UDim2.new(0.5, 0, 0.5, 0), ink, 0.2)
		b.Rotation = -45
	elseif kind == "bag" then
		hudBox(root, UDim2.fromOffset(22, 16), UDim2.new(0.5, 0, 0.58, 0), Color3.fromRGB(180, 140, 70), 0.15)
		hudBox(root, UDim2.fromOffset(14, 6), UDim2.new(0.5, 0, 0.32, 0), Color3.fromRGB(120, 90, 40), 0.3)
		hudBox(root, UDim2.fromOffset(8, 4), UDim2.new(0.5, 0, 0.55, 0), dark, 0.2)
	elseif kind == "mup" then
		hudBox(root, UDim2.fromOffset(22, 26), UDim2.new(0.5, 0, 0.5, 0), Color3.fromRGB(40, 70, 140), 0.2)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency, t.Size, t.Position = 1, UDim2.fromScale(1, 1), UDim2.new()
		t.Font, t.TextScaled, t.TextColor3, t.Text = Enum.Font.GothamBlack, true, ink, "M"
		t.ZIndex = root.ZIndex + 2
		t.Parent = root
	end
end
"""


def must_replace(text: str, old: str, new: str, label: str) -> str:
    if old not in text:
        raise SystemExit(f"missing block: {label}")
    return text.replace(old, new, 1)


def patch_client() -> None:
    path = SCRIPTS / "FlyCrashClient.lua"
    text = path.read_text(encoding="utf-8")
    if "hudIcon(" not in text:
        marker = "---------------------------------------------------------------- «ЕЩЁ»: всё редкое спрятано за одной кнопкой"
        text = must_replace(text, marker, ICON_HELPER + "\n" + marker, "icon helper marker")
    text = text.replace('vl.Text = "v210"', 'vl.Text = "v211"', 1)
    text = must_replace(
        text,
        """\tlocal padNow = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad" and not Wg.everRideNow
\tWg.moreBtn.Text = (open and "СКРЫТЬ" or "ЕЩЁ") .. (padNow and "  ▼" or "") -- ▼ крестовина вниз (пешком)""",
        """\tlocal padNow = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad" and not Wg.everRideNow
\tlocal phoneIcon = UserInputService.TouchEnabled and camera.ViewportSize.X < 700
\tif phoneIcon then
\t\thudIcon(Wg.moreBtn, open and "close" or "more", true, "")
\t\thudIcon(menuBtn, "hangar", true, "")
\telse
\t\thudIcon(Wg.moreBtn, "more", false, (open and "СКРЫТЬ" or "ЕЩЁ") .. (padNow and "  ▼" or ""))
\t\thudIcon(menuBtn, "hangar", false, "АНГАР")
\tend""",
        "moreBtn tidy text",
    )
    text = must_replace(
        text,
        """\tif phone then
\t\ttopBtn.Size = UDim2.new(0, 64, 0, 30)
\t\ttopBtn.Position = UDim2.new(1, -278, 0, 40)
\t\ttopBtn.TextSize = 12
\t\tmenuBtn.Size = UDim2.new(0, 110, 0, 40)
\t\tmenuBtn.Position = UDim2.new(1, -230, 0, 40)
\t\tmenuBtn.TextSize = 16
\t\tmenuBtn.Text = "АНГАР"
\t\ttoggle.Size = UDim2.new(0, 80, 0, 40)
\t\ttoggle.Position = UDim2.new(1, -110, 0, 86)
\t\tWg.moreBtn.Size, Wg.moreBtn.Position, Wg.moreBtn.TextSize = UDim2.new(0, 80, 0, 40), UDim2.new(1, -110, 0, 40), 14
\t\ttoggle.TextSize = 14
\t\ttopBtn.Position = UDim2.new(1, -320, 0, 40)
\telse
\t\ttopBtn.Size = UDim2.new(0, 96, 0, 44)
\t\ttopBtn.Position = UDim2.new(1, -390, 0, 44)
\t\ttopBtn.TextSize = 15
\t\tmenuBtn.Size = UDim2.new(0, 140, 0, 44)
\t\tmenuBtn.Position = UDim2.new(1, -280, 0, 44)
\t\tmenuBtn.TextSize = 18
\t\tmenuBtn.Text = "АНГАР"
\t\ttoggle.Size = UDim2.new(0, 110, 0, 44)
\t\ttoggle.Position = UDim2.new(1, -752, 0, 44)
\t\tWg.moreBtn.Size, Wg.moreBtn.Position, Wg.moreBtn.TextSize = UDim2.new(0, 110, 0, 44), UDim2.new(1, -130, 0, 44), 15
\t\ttoggle.TextSize = 15
\tend""",
        """\tif phone then
\t\ttopBtn.Size = UDim2.new(0, 64, 0, 30)
\t\ttopBtn.Position = UDim2.new(1, -278, 0, 40)
\t\ttopBtn.TextSize = 12
\t\t-- квадратные пиктограммы: крупные тач-цели справа сверху
\t\tmenuBtn.Size = UDim2.new(0, 52, 0, 52)
\t\tmenuBtn.Position = UDim2.new(1, -116, 0, 36)
\t\tmenuBtn.TextSize = 1
\t\ttoggle.Size = UDim2.new(0, 80, 0, 40)
\t\ttoggle.Position = UDim2.new(1, -110, 0, 96)
\t\tWg.moreBtn.Size, Wg.moreBtn.Position, Wg.moreBtn.TextSize = UDim2.new(0, 52, 0, 52), UDim2.new(1, -60, 0, 36), 1
\t\ttoggle.TextSize = 14
\t\ttopBtn.Position = UDim2.new(1, -320, 0, 40)
\t\thudIcon(menuBtn, "hangar", true, "")
\t\thudIcon(Wg.moreBtn, Wg.menuOpen() and "close" or "more", true, "")
\telse
\t\ttopBtn.Size = UDim2.new(0, 96, 0, 44)
\t\ttopBtn.Position = UDim2.new(1, -390, 0, 44)
\t\ttopBtn.TextSize = 15
\t\tmenuBtn.Size = UDim2.new(0, 140, 0, 44)
\t\tmenuBtn.Position = UDim2.new(1, -280, 0, 44)
\t\tmenuBtn.TextSize = 18
\t\ttoggle.Size = UDim2.new(0, 110, 0, 44)
\t\ttoggle.Position = UDim2.new(1, -752, 0, 44)
\t\tWg.moreBtn.Size, Wg.moreBtn.Position, Wg.moreBtn.TextSize = UDim2.new(0, 110, 0, 44), UDim2.new(1, -130, 0, 44), 15
\t\ttoggle.TextSize = 15
\t\thudIcon(menuBtn, "hangar", false, "АНГАР")
\t\tlocal padNow = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad" and not Wg.everRideNow
\t\thudIcon(Wg.moreBtn, "more", false, (Wg.menuOpen() and "СКРЫТЬ" or "ЕЩЁ") .. (padNow and "  ▼" or ""))
\tend""",
        "layoutPilotUI phone/desktop",
    )
    path.write_text(text, encoding="utf-8")
    print("patched FlyCrashClient")


def patch_botrace() -> None:
    path = SCRIPTS / "BotRace.lua"
    text = path.read_text(encoding="utf-8")
    if "hudIcon(" not in text:
        marker = "---------------------------------------------------------------- ТАКСИ: телефон со списком мест"
        text = must_replace(text, marker, ICON_HELPER + "\n" + marker, "botrace icon helper")

    # taxi loop text + phone position/icons
    text = must_replace(
        text,
        """\twhile true do
\t\ttask.wait(0.25)
\t\tlocal ok = canCall()
\t\tif open and not ok then close() end
\t\tcall.Visible = ok
\t\tlocal pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
\t\tcall.Text = (pad and "LB · " or (touch and "" or "T · ")) .. "ТАКСИ"
\tend
end)""",
        """\twhile true do
\t\ttask.wait(0.25)
\t\tlocal ok = canCall()
\t\tif open and not ok then close() end
\t\tcall.Visible = ok
\t\tlocal pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
\t\tlocal phone = touch and workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X < 700
\t\tif phone then
\t\t\tcall.Size = UDim2.fromOffset(52, 52)
\t\t\tcall.Position = UDim2.new(1, -280, 0, 36)
\t\t\thudIcon(call, "taxi", true, "")
\t\telse
\t\t\tcall.Size = UDim2.fromOffset(130, 42)
\t\t\tcall.Position = UDim2.new(0, 190, 0, 58)
\t\t\thudIcon(call, "taxi", false, (pad and "LB · " or (touch and "" or "T · ")) .. "ТАКСИ")
\t\tend
\tend
end)""",
        "taxi button loop",
    )

    # map button text update inside slow loop
    text = must_replace(
        text,
        """\t\t\t\tbtn.Text = (pad and (seat and "▲ · " or "RB · ") or (touch and "" or "Tab · ")) .. "КАРТА\"""",
        """\t\t\t\tlocal phone = touch and workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X < 700
\t\t\t\tif phone then
\t\t\t\t\tbtn.Size = UDim2.fromOffset(52, 52)
\t\t\t\t\tbtn.Position = UDim2.new(1, -224, 0, 36)
\t\t\t\t\thudIcon(btn, "map", true, "")
\t\t\t\telse
\t\t\t\t\tbtn.Size = UDim2.fromOffset(130, 42)
\t\t\t\t\tbtn.Position = UDim2.new(0, 328, 0, 58)
\t\t\t\t\thudIcon(btn, "map", false, (pad and (seat and "▲ · " or "RB · ") or (touch and "" or "Tab · ")) .. "КАРТА")
\t\t\t\tend""",
        "map button icon",
    )

    # items button
    text = must_replace(
        text,
        """\t\tif ok then
\t\t\tlocal n = 0
\t\t\tfor _, v in pairs(state.c) do n += v end
\t\t\tbtn.Text = (isPad() and "LT · " or (touch and "" or "I · ")) .. "ВЕЩИ" .. (n > 0 and ("  " .. n) or "")
\t\tend""",
        """\t\tif ok then
\t\t\tlocal n = 0
\t\t\tfor _, v in pairs(state.c) do n += v end
\t\t\tlocal phone = touch and workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X < 700
\t\t\tif phone then
\t\t\t\tbtn.Size = UDim2.fromOffset(52, 52)
\t\t\t\tbtn.Position = UDim2.new(1, -168, 0, 36)
\t\t\t\thudIcon(btn, "bag", true, "")
\t\t\telse
\t\t\t\tbtn.Size = UDim2.fromOffset(130, 42)
\t\t\t\tbtn.Position = touch and UDim2.new(0, 190, 0, 106) or UDim2.new(0, 466, 0, 58)
\t\t\t\thudIcon(btn, "bag", false, (isPad() and "LT · " or (touch and "" or "I · ")) .. "ВЕЩИ" .. (n > 0 and ("  " .. n) or ""))
\t\t\tend
\t\tend""",
        "items button icon",
    )

    # map point for MUP
    if 'add("mup"' not in text:
        text = must_replace(
            text,
            """\t\tadd("hall", "Мэрия", "🏛", rgb(38, 84, 150), -2665, 2780)""",
            """\t\tadd("hall", "Мэрия", "🏛", rgb(38, 84, 150), -2665, 2780)
\t\tadd("mup", "МУП", "M", rgb(40, 70, 140), -2665, 2930)""",
            "map mup point",
        )

    # append MUP UI if missing
    if "MupDesk" not in text and 'Name = "MupPanel"' not in text:
        text += MUP_CLIENT
    path.write_text(text, encoding="utf-8")
    print("patched BotRace")


MUP_CLIENT = r'''

---------------------------------------------------------------- МУП: прописка, гражданство, паспорт (мягкие ворота города)
task.spawn(function()
	local ev = Net:WaitForChild("Mup", 300)
	if not ev then return end
	local state = { res = 0, citizen = false, passport = false, homes = 0, addr = "" }
	local open = false

	local over = Instance.new("ScreenGui")
	over.Name, over.ResetOnSpawn, over.IgnoreGuiInset, over.DisplayOrder = "MupPanel", false, true, 199
	over.Parent = player:WaitForChild("PlayerGui")
	local win = box("Frame", UDim2.fromOffset(420, 320), UDim2.fromScale(0.5, 0.5))
	win.AnchorPoint, win.Visible = Vector2.new(0.5, 0.5), false
	win.Parent = over
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency, title.Size, title.Position = 1, UDim2.new(1, -24, 0, 36), UDim2.fromOffset(12, 8)
	title.Font, title.TextSize, title.TextColor3, title.TextXAlignment = Enum.Font.GothamBlack, 22, YELLOW, Enum.TextXAlignment.Left
	title.Text = "МУП"
	title.Parent = win
	local body = Instance.new("TextLabel")
	body.BackgroundTransparency, body.Size, body.Position = 1, UDim2.new(1, -24, 0, 120), UDim2.fromOffset(12, 48)
	body.Font, body.TextSize, body.TextColor3, body.TextXAlignment, body.TextYAlignment = Enum.Font.GothamBold, 16, TEXT, Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
	body.TextWrapped = true
	body.Parent = win
	local shut = Instance.new("TextButton")
	shut.AnchorPoint, shut.Position, shut.Size = Vector2.new(1, 0), UDim2.new(1, -10, 0, 8), UDim2.fromOffset(110, 32)
	shut.BackgroundColor3, shut.BorderSizePixel, shut.Font, shut.TextSize, shut.TextColor3, shut.Text = Color3.fromRGB(70, 40, 40), 0, Enum.Font.GothamBold, 15, TEXT, "ЗАКРЫТЬ"
	Instance.new("UICorner").Parent = shut
	shut.Parent = win
	local act = Instance.new("TextButton")
	act.Position, act.Size = UDim2.fromOffset(12, 190), UDim2.new(1, -24, 0, 48)
	act.BackgroundColor3, act.BorderSizePixel, act.Font, act.TextSize, act.TextColor3 = GREEN, 0, Enum.Font.GothamBlack, 18, Color3.fromRGB(16, 30, 20)
	act.Text = "Далее"
	Instance.new("UICorner").Parent = act
	act.Parent = win
	local tip = Instance.new("TextLabel")
	tip.BackgroundTransparency, tip.Size, tip.Position = 1, UDim2.new(1, -24, 0, 50), UDim2.fromOffset(12, 250)
	tip.Font, tip.TextSize, tip.TextColor3, tip.TextWrapped = Enum.Font.Gotham, 14, Color3.fromRGB(170, 190, 220), true
	tip.TextXAlignment = Enum.TextXAlignment.Left
	tip.Text = "В городе: здание МУП рядом с мэрией. Или эта кнопка."
	tip.Parent = win

	local function paint()
		local lines = {}
		table.insert(lines, state.res > 0 and ("Прописка: участок №" .. state.res .. (state.addr ~= "" and (" · " .. state.addr) or "")) or "Прописка: нет (нужен свой дом)")
		table.insert(lines, state.citizen and "Гражданство: есть" or "Гражданство: нет")
		table.insert(lines, state.passport and "Паспорт: на руках" or "Паспорт: ещё нет")
		body.Text = table.concat(lines, "\n")
		if state.res <= 0 then
			act.Text = state.homes > 0 and "Оформить прописку" or "Сначала купи дом"
			act.AutoButtonColor = state.homes > 0
		elseif not state.citizen then
			act.Text = "Получить гражданство"
			act.AutoButtonColor = true
		elseif not state.passport then
			act.Text = "Выдать паспорт"
			act.AutoButtonColor = true
		else
			act.Text = "Всё готово"
			act.AutoButtonColor = false
		end
	end
	local function close()
		open = false
		win.Visible = false
	end
	local function show()
		open = true
		win.Visible = true
		paint()
		ev:FireServer("get")
	end
	shut.Activated:Connect(close)
	act.Activated:Connect(function()
		if state.res <= 0 then
			if state.homes > 0 then ev:FireServer("residence") end
		elseif not state.citizen then
			ev:FireServer("citizen")
		elseif not state.passport then
			ev:FireServer("passport")
		end
	end)
	ev.OnClientEvent:Connect(function(kind, data)
		if kind == "state" and type(data) == "table" then
			state.res = tonumber(data.res) or 0
			state.citizen = data.citizen == true
			state.passport = data.passport == true
			state.homes = tonumber(data.homes) or 0
			state.addr = type(data.addr) == "string" and data.addr or ""
			if open then paint() end
		elseif kind == "open" then
			show()
		end
	end)

	local btn = box("TextButton", UDim2.fromOffset(130, 42), UDim2.new(0, 604, 0, 58))
	btn.Font, btn.TextSize, btn.TextColor3, btn.Selectable = Enum.Font.GothamBlack, 15, TEXT, false
	btn.BackgroundColor3 = Color3.fromRGB(40, 70, 140)
	btn.Activated:Connect(function() if open then close() else show() end end)

	while true do
		task.wait(0.25)
		local ok = player:GetAttribute("FCInLobby") ~= true and player:GetAttribute("FCHangarOpen") ~= true
		local c = player.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		ok = ok and h ~= nil and h.Health > 0 and not h.SeatPart
		btn.Visible = ok and not open
		local phone = touch and workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X < 700
		if phone then
			btn.Size = UDim2.fromOffset(52, 52)
			btn.Position = UDim2.new(1, -336, 0, 36)
			hudIcon(btn, "mup", true, "")
		else
			btn.Size = UDim2.fromOffset(110, 42)
			btn.Position = UDim2.new(0, 604, 0, 58)
			hudIcon(btn, "mup", false, "МУП")
		end
	end
end)
'''


def patch_mapfeatures() -> None:
    path = SCRIPTS / "MapFeatures.lua"
    text = path.read_text(encoding="utf-8")
    if "function mupHouse" not in text:
        insert_at = "-- банк «Золотой рейс»:"
        assert insert_at in text
        text = text.replace(insert_at, MUP_BUILDING + "\n" + insert_at, 1)
    text = must_replace(
        text,
        """\tlocal okB, bank = pcall(bankHouse, root)
\tif not okB then warn("MapFeatures: банк не построился: " .. tostring(bank)) end
\tlocal okA, machines = pcall(atms, root)
\tif not okA then warn("MapFeatures: банкоматы: " .. tostring(machines)) end
\treturn list, okH and hall or nil, okB and bank or nil, okA and machines or {}
end""",
        """\tlocal okB, bank = pcall(bankHouse, root)
\tif not okB then warn("MapFeatures: банк не построился: " .. tostring(bank)) end
\tlocal okM, mup = pcall(mupHouse, root)
\tif not okM then warn("MapFeatures: МУП не построился: " .. tostring(mup)) end
\tlocal okA, machines = pcall(atms, root)
\tif not okA then warn("MapFeatures: банкоматы: " .. tostring(machines)) end
\treturn list, okH and hall or nil, okB and bank or nil, okA and machines or {}, okM and mup or nil
end""",
        "cottages return mup",
    )
    # clear city block under MUP lot
    text = must_replace(
        text,
        """\t\t\tif (i == HALL[1] and j == HALL[2]) or (i == BANK[1] and j == BANK[2]) then -- под мэрию и банк (MF.cottages)""",
        """\t\t\tif (i == HALL[1] and j == HALL[2]) or (i == BANK[1] and j == BANK[2]) or (i == MUP[1] and j == MUP[2]) then -- под мэрию, банк и МУП""",
        "city clear mup lot",
    )
    path.write_text(text, encoding="utf-8")
    print("patched MapFeatures")


MUP_BUILDING = r'''
-- МУП: прописка, гражданство, паспорт. Рядом с мэрией (квартал 5,6).
local MUP = { 5, 6 }
local function mupHouse(root)
	local X0, ZC = lotAt(MUP[1], MUP[2])
	X0 = X0 - 10
	local model = folder("MupOffice", root)
	local BLUE, STONE, GOLD, WOOD = rgb(36, 64, 120), rgb(200, 196, 188), rgb(222, 178, 70), rgb(110, 74, 44)
	local function at(a, h, b) return Vector3.new(X0 - b, LOT_TOP + h, ZC + a) end
	local function B(name, a0, a1, h0, h1, b0, b1, col, mat, soft)
		return (soft and deco or P)(model, name, Vector3.new(b1 - b0, h1 - h0, a1 - a0),
			CFrame.new(at((a0 + a1) / 2, (h0 + h1) / 2, (b0 + b1) / 2)), col, mat)
	end
	B("Floor", -28, 28, -3, 0, -8, 40, STONE, Mat.Concrete)
	B("Wall", -28, 28, 0, 16, -8, -7, BLUE, Mat.SmoothPlastic)
	B("Wall", -28, 28, 0, 16, 39, 40, BLUE, Mat.SmoothPlastic)
	B("Wall", -28, -27, 0, 16, -7, 39, BLUE, Mat.SmoothPlastic)
	B("Wall", 27, 28, 0, 16, -7, 39, BLUE, Mat.SmoothPlastic)
	local door = B("DoorGap", -5, 5, 0, 10, -8, -7.2, rgb(20, 28, 48), Mat.Metal)
	door.Transparency = 0.35
	B("Roof", -29, 29, 16, 17.4, -9, 41, STONE, Mat.Concrete)
	local board = B("MupSign", -12, 12, 11, 15, -8.2, -7.6, GOLD)
	sign(board, Enum.NormalId.Right, "МУП", C_WHITE, BLUE)
	light(board, 28, 0.8)
	B("Carpet", -3, 3, 0, 0.08, 0, 28, rgb(150, 34, 40), Mat.Fabric, true)
	B("Desk", -10, 10, 0, 3.2, 28, 32, WOOD, Mat.Wood)
	B("DeskTop", -10.4, 10.4, 3.2, 3.6, 27.6, 32.4, rgb(40, 42, 50), Mat.Marble)
	local rules = B("MupRules", -12, 12, 5, 13, 38.6, 39.2, BLUE)
	sign(rules, Enum.NormalId.Right, "ПРОПИСКА · ГРАЖДАНСТВО · ПАСПОРТ", C_WHITE, BLUE)
	local spot = B("ClerkSpot", -0.5, 0.5, 0, 0.1, 34, 35, STONE, nil, true)
	spot.Transparency = 1
	local call = B("MupBell", -0.5, 0.5, 3.6, 4.2, 28.2, 29.2, GOLD, Mat.Metal, true)
	local pr = Instance.new("ProximityPrompt")
	pr.ObjectText, pr.ActionText = "МУП", "Документы"
	pr.MaxActivationDistance, pr.RequiresLineOfSight = 10, false
	pr.Parent = call
	local bb = Instance.new("BillboardGui")
	bb.Size, bb.StudsOffsetWorldSpace, bb.MaxDistance = UDim2.fromOffset(120, 34), Vector3.new(0, 24, 0), 700
	bb.Parent = board
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	l.Font, l.TextScaled, l.TextColor3, l.TextStrokeTransparency, l.Text = Enum.Font.GothamBlack, true, C_WHITE, 0.2, "МУП"
	l.Parent = bb
	return pr
end
'''


def patch_server() -> None:
    path = SCRIPTS / "FlyCrashServer.lua"
    text = path.read_text(encoding="utf-8")

    # load mup into pdata
    text = must_replace(
        text,
        """\tpdata[p] = { owned = owned, used = used, homes = homes, permits = math.clamp(saved and tonumber(saved.permits) or 0, 0, 2), bank = math.max(0, math.floor(saved and tonumber(saved.bank) or 0)), noSave = noSave }""",
        """\tlocal mupIn = type(saved) == "table" and type(saved.mup) == "table" and saved.mup or {}
\tpdata[p] = { owned = owned, used = used, homes = homes, permits = math.clamp(saved and tonumber(saved.permits) or 0, 0, 2), bank = math.max(0, math.floor(saved and tonumber(saved.bank) or 0)), noSave = noSave,
\t\tmup = {
\t\t\tres = math.max(0, math.floor(tonumber(mupIn.res) or 0)),
\t\t\tcitizen = mupIn.citizen == true,
\t\t\tpassport = mupIn.passport == true,
\t\t\tnudged = mupIn.nudged == true or nil,
\t\t} }""",
        "pdata mup load",
    )
    text = must_replace(
        text,
        """local SAVE_FIELDS = { "money", "owned", "rescued", "zombies", "codes", "homes", "permits", "bank", "house", "lot", "cars" }""",
        """local SAVE_FIELDS = { "money", "owned", "rescued", "zombies", "codes", "homes", "permits", "bank", "house", "lot", "cars", "mup" }""",
        "SAVE_FIELDS mup",
    )
    text = must_replace(
        text,
        """\tlocal data = { money = m.Value, owned = list, rescued = r and r.Value or 0,
\t\tzombies = zk and zk.Value or 0, codes = codes, homes = d.homes, permits = d.permits, bank = d.bank,
\t\thouse = h1.l, lot = h1.lot, cars = h1.cars }""",
        """\tlocal data = { money = m.Value, owned = list, rescued = r and r.Value or 0,
\t\tzombies = zk and zk.Value or 0, codes = codes, homes = d.homes, permits = d.permits, bank = d.bank,
\t\thouse = h1.l, lot = h1.lot, cars = h1.cars, mup = d.mup }""",
        "writeSave mup",
    )

    # taxi destination
    if 'add("mup"' not in text:
        text = must_replace(
            text,
            """\t\tadd("hall", "Мэрия", Vector3.new(-2600, 2.3, 2780)) -- улица между мэрией и центральной площадью""",
            """\t\tadd("hall", "Мэрия", Vector3.new(-2600, 2.3, 2780)) -- улица между мэрией и центральной площадью
\t\tadd("mup", "МУП", Vector3.new(-2600, 2.3, 2930))""",
            "taxi mup",
        )

    # cottages unpack mup + wire prompts / remote — insert before hall block after house purchase say
    if "RemoteEvent MUP" not in text and 'ev.Name = "Mup"' not in text:
        text = must_replace(
            text,
            """\tlocal ok, houses, hall, bank, atms = pcall(MF.cottages)
\tif not ok then
\t\twarn("FlyCrash: коттеджи не построились: " .. tostring(houses))
\t\treturn
\tend""",
            """\tlocal ok, houses, hall, bank, atms, mupBell = pcall(MF.cottages)
\tif not ok then
\t\twarn("FlyCrash: коттеджи не построились: " .. tostring(houses))
\t\treturn
\tend""",
            "cottages unpack",
        )
        # after house buy success — soft nudge
        text = must_replace(
            text,
            """\t\t\t\tsettle(c, p, rec)
\t\t\t\tsay(p, "Дом твой! Заезжай в гараж и выходи — машина останется дома")
\t\t\tend
\t\t\ttask.spawn(savePlayer, p)
\t\tend)""",
            """\t\t\t\tsettle(c, p, rec)
\t\t\t\tsay(p, "Дом твой! Заезжай в гараж и выходи — машина останется дома")
\t\t\t\tif d.mup and not d.mup.nudged and (d.mup.res or 0) <= 0 then
\t\t\t\t\td.mup.nudged = true
\t\t\t\t\ttask.delay(2.5, function()
\t\t\t\t\t\tif p.Parent then say(p, "МУП ждёт: оформи прописку по адресу дома — кнопка МУП или здание у мэрии") end
\t\t\t\t\tend)
\t\t\t\tend
\t\t\tend
\t\t\ttask.spawn(savePlayer, p)
\t\tend)""",
            "house buy mup nudge",
        )
        # append MUP remote block before мэрия section
        text = must_replace(
            text,
            """\t---------------- мэрия: третий и четвёртый дом
\tif hall then""",
            MUP_SERVER + """\t---------------- мэрия: третий и четвёртый дом
\tif hall then""",
            "insert mup server",
        )

    path.write_text(text, encoding="utf-8")
    print("patched FlyCrashServer")


MUP_SERVER = r'''
	---------------- МУП: прописка / гражданство / паспорт
	do
		local ev = Instance.new("RemoteEvent")
		ev.Name = "Mup"
		ev.Parent = Net
		local function push(p)
			local d = pdata[p]
			if not d or not d.mup then return end
			local addr = ""
			if (d.mup.res or 0) > 0 then
				for _, c in ipairs(houses) do
					if c.owner == p and c.index == d.mup.res then
						addr = "коттедж №" .. c.index
						break
					end
				end
				if addr == "" then addr = "участок №" .. d.mup.res end
			end
			ev:FireClient(p, "state", {
				res = d.mup.res or 0,
				citizen = d.mup.citizen == true,
				passport = d.mup.passport == true,
				homes = #d.homes,
				addr = addr,
			})
		end
		local function softCitizenGate(p, d)
			-- мягко: без гражданства город живёт, но раз в сессию напомним
			if d.mup.citizen or d.mup.gateSaid then return end
			d.mup.gateSaid = true
			say(p, "Чтобы жить в городе по полной — загляни в МУП за гражданством (после прописки)")
		end
		ev.OnServerEvent:Connect(function(p, action)
			local d, m = pdata[p], moneyValue(p)
			if not d or not m or type(action) ~= "string" then return end
			d.mup = d.mup or { res = 0, citizen = false, passport = false }
			if action == "get" then
				push(p)
				return
			end
			if action == "residence" then
				if #d.homes == 0 then say(p, "МУП: сначала купи дом — потом пропишем") push(p) return end
				if (d.mup.res or 0) > 0 then say(p, "МУП: ты уже прописан") push(p) return end
				local lot = nil
				for _, c in ipairs(houses) do
					if c.owner == p then lot = c.index break end
				end
				if not lot then say(p, "МУП: дом в реестре не найден, зайди чуть позже") push(p) return end
				d.mup.res = lot
				say(p, "МУП: прописка готова — коттедж №" .. lot .. ". Дальше можно гражданство")
				task.spawn(savePlayer, p)
				push(p)
				return
			end
			if action == "citizen" then
				if (d.mup.res or 0) <= 0 then say(p, "МУП: сначала прописка по адресу дома") push(p) return end
				if d.mup.citizen then say(p, "МУП: гражданство уже есть") push(p) return end
				d.mup.citizen = true
				say(p, "МУП: добро пожаловать в граждане! Забери паспорт — это награда")
				task.spawn(savePlayer, p)
				push(p)
				return
			end
			if action == "passport" then
				if not d.mup.citizen then say(p, "МУП: паспорт — после гражданства") softCitizenGate(p, d) push(p) return end
				if d.mup.passport then say(p, "МУП: паспорт уже выдан") push(p) return end
				d.mup.passport = true
				m.Value += 200
				say(p, "МУП: паспорт на руках! +$200 на первое гражданство")
				task.spawn(savePlayer, p)
				push(p)
				return
			end
		end)
		if mupBell then
			mupBell.Triggered:Connect(function(p)
				local d = pdata[p]
				if not d then return end
				push(p)
				ev:FireClient(p, "open")
			end)
		end
		-- мягкий гейт у мэрии: без гражданства напомним, но разрешение всё равно даём
		Players.PlayerAdded:Connect(function(p)
			task.delay(8, function()
				local d = pdata[p]
				if d and #d.homes > 0 and d.mup and (d.mup.res or 0) <= 0 and not d.mup.nudged then
					d.mup.nudged = true
					say(p, "МУП: у тебя дом без прописки — это быстро и бесплатно")
				end
			end)
		end)
		for _, p in ipairs(Players:GetPlayers()) do
			task.spawn(function()
				task.wait(6)
				local d = pdata[p]
				if d and #d.homes > 0 and d.mup and (d.mup.res or 0) <= 0 and not d.mup.nudged then
					d.mup.nudged = true
					say(p, "МУП: у тебя дом без прописки — это быстро и бесплатно")
				end
			end)
		end
	end

'''


def patch_outbreak() -> None:
    path = SCRIPTS / "OutbreakServer.lua"
    text = path.read_text(encoding="utf-8")
    if 'clerkAt, "MupOffice"' not in text:
        text = must_replace(
            text,
            """task.spawn(clerkAt, "CityHall", "Чиновник")
task.spawn(clerkAt, "Bank", "Кассир банка")""",
            """task.spawn(clerkAt, "CityHall", "Чиновник")
task.spawn(clerkAt, "Bank", "Кассир банка")
task.spawn(clerkAt, "MupOffice", "Инспектор МУП")""",
            "mup clerk",
        )
    path.write_text(text, encoding="utf-8")
    print("patched OutbreakServer")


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
    print("copy place…")
    shutil.copy2(SRC210, OUT_FILE)
    sources = {
        "FlyCrashClient": (SCRIPTS / "FlyCrashClient.lua").read_text(encoding="utf-8"),
        "BotRace": (SCRIPTS / "BotRace.lua").read_text(encoding="utf-8"),
        "FlyCrashServer": (SCRIPTS / "FlyCrashServer.lua").read_text(encoding="utf-8"),
        "MapFeatures": (SCRIPTS / "MapFeatures.lua").read_text(encoding="utf-8"),
        "OutbreakServer": (SCRIPTS / "OutbreakServer.lua").read_text(encoding="utf-8"),
    }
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
    # strip UniqueId duplicates risk: we only replaced Source text
    print("write…")
    tree.write(OUT_FILE, encoding="utf-8", xml_declaration=True)
    print(f"готово: {updated} → {OUT_FILE} ({OUT_FILE.stat().st_size // 1_000_000} MB)")


def main() -> None:
    patch_client()
    patch_botrace()
    patch_mapfeatures()
    patch_server()
    patch_outbreak()
    bake_place()


if __name__ == "__main__":
    main()
