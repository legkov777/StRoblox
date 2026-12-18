# -*- coding: utf-8 -*-
"""Patch v211 scripts → v212 (mobile HUD clarity + glass MUP), bake place. Keeps v211."""
from __future__ import annotations

import shutil
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(r"C:\stROBLOX")
SCRIPTS = ROOT / "_tmp_v210_scripts"
SRC211 = ROOT / "WelcomeToSerbia_v211" / "WelcomeToSerbia_v211.rbxlx"
OUT_DIR = ROOT / "WelcomeToSerbia_v212"
OUT_FILE = OUT_DIR / "WelcomeToSerbia_v212.rbxlx"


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
    text = text.replace('vl.Text = "v211"', 'vl.Text = "v212"', 1)

    # In-flight black plates: more transparent
    text = must_replace(
        text,
        "Size = UDim2.new(0, width, 1, 0), BackgroundColor3 = C.bg, BackgroundTransparency = 0.15,",
        "Size = UDim2.new(0, width, 1, 0), BackgroundColor3 = C.bg, BackgroundTransparency = 0.55,",
        "hud stat plate transparency",
    )
    text = must_replace(
        text,
        """\tSize = UDim2.new(0, 300, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(1, -310, 0, 92),
\tBackgroundColor3 = C.bg, BackgroundTransparency = 0.12, BorderSizePixel = 0, Visible = false, ZIndex = 18,""",
        """\tSize = UDim2.new(0, 300, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(1, -310, 0, 92),
\tBackgroundColor3 = C.bg, BackgroundTransparency = 0.55, BorderSizePixel = 0, Visible = false, ZIndex = 18,""",
        "mission plate transparency",
    )
    text = must_replace(
        text,
        """\tSize = UDim2.new(0, 170, 0, 46), Position = UDim2.new(0, 10, 0, 56), BackgroundTransparency = 0.1,
\tBackgroundColor3 = C.bg, Font = Enum.Font.GothamBlack, TextSize = 26, TextColor3 = GOLD,""",
        """\tSize = UDim2.new(0, 170, 0, 46), Position = UDim2.new(0, 10, 0, 56), BackgroundTransparency = 0.55,
\tBackgroundColor3 = C.bg, Font = Enum.Font.GothamBlack, TextSize = 26, TextColor3 = GOLD,""",
        "wallet transparency",
    )
    text = must_replace(
        text,
        """\tSize = UDim2.new(0, 300, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(0, 10, 0, 112),
\tBackgroundColor3 = C.bg, BackgroundTransparency = 0.12, BorderSizePixel = 0, ZIndex = 20,""",
        """\tSize = UDim2.new(0, 300, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(0, 10, 0, 112),
\tBackgroundColor3 = C.bg, BackgroundTransparency = 0.55, BorderSizePixel = 0, ZIndex = 20,""",
        "msgBox transparency",
    )

    # System messages: auto-hide after ~2.5s (was 7)
    text = must_replace(
        text,
        "msgBox.Visible = (open or os.clock() - Wg.msgAt < 7) and not Wg.phoneRide() -- сообщение повисело 7 секунд и ушло",
        "msgBox.Visible = (open or os.clock() - Wg.msgAt < 2.5) and not Wg.phoneRide() -- системные: 2–3 сек и скрыть",
        "msgBox autohide",
    )

    # Force icon mode on any TouchDevice (screens still showed text when width>=700 or keyboard present)
    text = must_replace(
        text,
        "-- телефон в горизонтальном положении бывает шире 850 точек, зато всегда низкий\nlocal function isPhone() return isTouch() and (camera.ViewportSize.X < 700 or camera.ViewportSize.Y < 520) end",
        "-- телефон / тач: иконки HUD всегда при TouchEnabled; isPhone — компактная вёрстка на узком/низком экране\nlocal function isPhone() return isTouch() and (camera.ViewportSize.X < 700 or camera.ViewportSize.Y < 520) end\nlocal function isTouchIcon() return isTouch() end",
        "isTouchIcon helper",
    )
    text = must_replace(
        text,
        "\tlocal phoneIcon = isPhone()\n\tif phoneIcon then\n\t\thudIcon(Wg.moreBtn, open and \"close\" or \"more\", true, \"\")\n\t\thudIcon(menuBtn, \"hangar\", true, \"\")\n\telse",
        "\tlocal phoneIcon = isTouchIcon()\n\tif phoneIcon then\n\t\thudIcon(Wg.moreBtn, open and \"close\" or \"more\", true, \"\")\n\t\thudIcon(menuBtn, \"hangar\", true, \"\")\n\telse",
        "tidy touch icons",
    )
    text = must_replace(
        text,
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
\telse""",
        """\tif isTouchIcon() then
\t\t-- пиктограммы на любом тач-устройстве (телефон и планшет)
\t\tlocal compact = phone
\t\ttopBtn.Size = UDim2.new(0, compact and 64 or 72, 0, compact and 30 or 36)
\t\ttopBtn.Position = UDim2.new(1, -278, 0, compact and 40 or 44)
\t\ttopBtn.TextSize = compact and 12 or 13
\t\tmenuBtn.Size = UDim2.new(0, 52, 0, 52)
\t\tmenuBtn.Position = UDim2.new(1, -116, 0, compact and 36 or 40)
\t\tmenuBtn.TextSize = 1
\t\ttoggle.Size = UDim2.new(0, 80, 0, 40)
\t\ttoggle.Position = UDim2.new(1, -110, 0, compact and 96 or 100)
\t\tWg.moreBtn.Size, Wg.moreBtn.Position, Wg.moreBtn.TextSize = UDim2.new(0, 52, 0, 52), UDim2.new(1, -60, 0, compact and 36 or 40), 1
\t\ttoggle.TextSize = 14
\t\ttopBtn.Position = UDim2.new(1, -320, 0, compact and 40 or 44)
\t\thudIcon(menuBtn, "hangar", true, "")
\t\thudIcon(Wg.moreBtn, Wg.menuOpen() and "close" or "more", true, "")
\telse""",
        "layoutPilotUI touch icons",
    )

    # Passenger / evac plate: smaller + more transparent on phone
    text = must_replace(
        text,
        """\tif mission.Visible and missionLeft then
\t\tmission.Size = UDim2.new(0, phone and 220 or 280, 0, 0)
\t\tmission.Position = UDim2.new(0, 10, 0, leftY)
\t\tmissionScale.Scale = phone and 0.72 or 1
\t\t-- AbsoluteSize может быть 0 в первый кадр — запас по высоте
\t\tlocal mh = math.max(mission.AbsoluteSize.Y, 110) * missionScale.Scale""",
        """\tif mission.Visible and missionLeft then
\t\tmission.Size = UDim2.new(0, phone and 168 or 260, 0, 0)
\t\tmission.Position = UDim2.new(0, 10, 0, leftY)
\t\tmissionScale.Scale = phone and 0.58 or 0.92
\t\tmission.BackgroundTransparency = phone and 0.62 or 0.55
\t\t-- AbsoluteSize может быть 0 в первый кадр — запас по высоте
\t\tlocal mh = math.max(mission.AbsoluteSize.Y, 90) * missionScale.Scale""",
        "mission smaller phone",
    )

    path.write_text(text, encoding="utf-8")
    print("patched FlyCrashClient")


def patch_botrace() -> None:
    path = SCRIPTS / "BotRace.lua"
    text = path.read_text(encoding="utf-8")

    # Force icon mode: any TouchEnabled (ignore KeyboardEnabled / width gate)
    text = must_replace(
        text,
        "local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled",
        "local touch = UserInputService.TouchEnabled -- иконки на любом тач-устройстве (в т.ч. Studio/планшет с клавиатурой)\nlocal function isTouchIcon() return UserInputService.TouchEnabled end",
        "touch icon force",
    )

    phone_old = "local phone = touch and workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X < 700"
    phone_new = "local phone = isTouchIcon()"
    if text.count(phone_old) < 4:
        raise SystemExit(f"phone icon gates: expected >=4, got {text.count(phone_old)}")
    text = text.replace(phone_old, phone_new)

    # Day/night: minimal / no background plate
    text = must_replace(
        text,
        "\tclock.AnchorPoint, clock.BackgroundTransparency, clock.Visible = Vector2.new(1, 1), 0.1, false\n"
        "\tif touch then clock.AnchorPoint, clock.Position, clock.Size = Vector2.zero, UDim2.fromOffset(466, 58), UDim2.fromOffset(200, 42) end",
        "\tclock.AnchorPoint, clock.BackgroundTransparency, clock.Visible = Vector2.new(1, 1), 0.92, false\n"
        "\tlocal clockStroke = clock:FindFirstChildOfClass(\"UIStroke\")\n"
        "\tif clockStroke then clockStroke.Transparency = 0.85 end\n"
        "\tif touch then\n"
        "\t\tclock.AnchorPoint, clock.Position, clock.Size = Vector2.zero, UDim2.fromOffset(10, 8), UDim2.fromOffset(150, 36)\n"
        "\t\tclock.BackgroundTransparency = 1\n"
        "\tend",
        "daynight transparency",
    )
    # Drop emoji glyphs that square out in Roblox fonts
    text = must_replace(
        text,
        'top.Text = ("%s  %02d:%02d"):format(day and "☀ ДЕНЬ" or "🌙 НОЧЬ", math.floor(t), math.floor(t % 1 * 6) * 10)',
        'top.Text = ("%s  %02d:%02d"):format(day and "ДЕНЬ" or "НОЧЬ", math.floor(t), math.floor(t % 1 * 6) * 10)',
        "daynight no emoji",
    )

    path.write_text(text, encoding="utf-8")
    print("patched BotRace")


MUP_BUILDING_NEW = r'''
-- МУП: стеклянное здание (как мэрия/аэропорт) — очередь, стойки, охрана у входа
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

	-- каркас: больше зала под очередь
	B("Floor", -36, 36, -3, 0, -12, 52, STONE, Mat.Marble)
	wall(-36, -8, -12, -11.2)
	wall(8, 36, -12, -11.2)
	B("Wall", -8, 8, 12, 18, -12, -11.2, WHITE, Mat.SmoothPlastic) -- над входом
	wall(-36, -35.2, -11.2, 51.2)
	wall(35.2, 36, -11.2, 51.2)
	B("Wall", -36, 36, 0, 18, 51.2, 52, WHITE, Mat.SmoothPlastic)
	B("Roof", -37, 37, 18, 19.5, -13, 53, STONE, Mat.Concrete)
	-- козырёк и колонны у входа (аэропорт / мэрия)
	B("Canopy", -14, 14, 11.5, 12.4, -16, -11.5, WHITE, Mat.SmoothPlastic)
	for _, a in ipairs({ -12, -4, 4, 12 }) do
		B("Column", a - 0.7, a + 0.7, 0, 12.4, -15.2, -13.8, STONE, Mat.Marble)
	end
	local door = glassWin("DoorGap", -6, 6, 0, 11.2, -12, -11.2)
	door.Transparency = 0.35
	local board = B("MupSign", -16, 16, 14.2, 17.8, -12.4, -11.6, BLUE)
	sign(board, Enum.NormalId.Right, "МУП", C_WHITE, BLUE)
	light(board, 32, 0.85)
	B("SignStrip", -16.4, 16.4, 17.8, 18.3, -12.5, -11.5, GOLD, Mat.Metal, true)

	-- ковёр / дорожка очереди
	B("Carpet", -2.8, 2.8, 0, 0.08, -8, 34, rgb(150, 34, 40), Mat.Fabric, true)
	-- ограждения очереди (змейка)
	for i, z in ipairs({ 2, 8, 14, 20, 26 }) do
		local side = (i % 2 == 1) and -1 or 1
		B("QueueRail", side * 10 - 0.2, side * 10 + 0.2, 0, 2.8, z, z + 5.5, GOLD, Mat.Metal, true)
		B("QueuePost", side * 10 - 0.35, side * 10 + 0.35, 0, 3.1, z - 0.35, z + 0.35, STONE, Mat.Metal, true)
	end
	-- скамейки для ожидающих
	for _, a in ipairs({ -22, -16, 16, 22 }) do
		for _, z in ipairs({ 6, 16 }) do
			B("Bench", a - 3.2, a + 3.2, 1.4, 2, z, z + 2.4, WOOD, Mat.Wood)
			B("BenchLeg", a - 2.6, a + 2.6, 0, 1.4, z + 0.7, z + 1.7, STONE, Mat.Marble)
		end
	end

	-- три стойки работников
	for i, a in ipairs({ -20, 0, 20 }) do
		B("Desk" .. i, a - 7, a + 7, 0, 3.2, 36, 40, WOOD, Mat.Wood)
		B("DeskTop" .. i, a - 7.3, a + 7.3, 3.2, 3.55, 35.6, 40.4, rgb(40, 44, 54), Mat.Marble)
		local g = glassWin("DeskGlass" .. i, a - 7, a + 7, 3.55, 8.2, 37.8, 38.2)
		g.Transparency = 0.55
		local num = B("DeskNum" .. i, a - 2.4, a + 2.4, 8.2, 10.2, 37.6, 38.4, BLUE)
		sign(num, Enum.NormalId.Right, "ОКНО " .. i, C_WHITE, BLUE)
		local spot = B("ClerkSpot" .. i, a - 0.5, a + 0.5, 0, 0.1, 43, 44, STONE, nil, true)
		spot.Transparency = 1
		if i == 2 then -- главный инспектор (совместимость с clerkAt)
			local main = B("ClerkSpot", -0.5, 0.5, 0, 0.1, 43, 44, STONE, nil, true)
			main.Transparency = 1
		end
	end
	local rules = B("MupRules", -18, 18, 6, 14, 50.4, 51, BLUE)
	sign(rules, Enum.NormalId.Right, "ПРОПИСКА · ГРАЖДАНСТВО · ПАСПОРТ\nОЧЕРЕДЬ К ОКНУ · ОХРАНА У ВХОДА", C_WHITE, BLUE)

	-- точки очереди (NPC ждут)
	for i, z in ipairs({ 4, 10, 16, 22, 28, 32 }) do
		local q = B("QueueSpot" .. i, -0.4, 0.4, 0, 0.08, z, z + 0.8, STONE, nil, true)
		q.Transparency = 1
	end

	-- охрана у входа + колокол документов (диалог как в мэрии)
	local guardSpot = B("GuardSpot", -10.5, -9.5, 0, 0.1, -9, -8, STONE, nil, true)
	guardSpot.Transparency = 1
	local call = B("MupBell", -0.5, 0.5, 3.55, 4.15, 36.4, 37.2, GOLD, Mat.Metal, true)
	local pr = Instance.new("ProximityPrompt")
	pr.ObjectText, pr.ActionText = "Охрана МУП", "Документы"
	pr.MaxActivationDistance, pr.RequiresLineOfSight = 12, false
	pr.Parent = call
	-- второй промпт у входа — удобнее с улицы
	local gate = B("GuardBell", -0.6, 0.6, 1.2, 2.2, -10.5, -9.7, GOLD, Mat.Metal, true)
	local pr2 = Instance.new("ProximityPrompt")
	pr2.ObjectText, pr2.ActionText = "Охрана МУП", "Поговорить"
	pr2.MaxActivationDistance, pr2.RequiresLineOfSight = 14, false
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
	-- вернём оба промпта: сервер подпишет оба
	return { pr, pr2 }
end
'''


def patch_mapfeatures() -> None:
    path = SCRIPTS / "MapFeatures.lua"
    text = path.read_text(encoding="utf-8")
    start = text.find("-- МУП: прописка, гражданство, паспорт. Рядом с мэрией (квартал 5,6).")
    end = text.find("-- банк «Золотой рейс»:")
    if start < 0 or end < 0 or end <= start:
        raise SystemExit("mupHouse block not found")
    text = text[:start] + MUP_BUILDING_NEW.strip() + "\n\n" + text[end:]

    # cottages() previously returned a single prompt; now mupHouse returns {pr, pr2}
    # FlyCrashServer already does `mupBell = ...` and `mupBell.Triggered` — need to adapt server.
    path.write_text(text, encoding="utf-8")
    print("patched MapFeatures")


def patch_server() -> None:
    path = SCRIPTS / "FlyCrashServer.lua"
    text = path.read_text(encoding="utf-8")

    # Replace MUP remote block: toast dialogue like мэрия + support multiple prompts
    old_start = "\t---------------- МУП: прописка / гражданство / паспорт\n\tdo\n"
    old_end = "\t---------------- мэрия: третий и четвёртый дом\n"
    i0 = text.find(old_start)
    i1 = text.find(old_end)
    if i0 < 0 or i1 < 0:
        raise SystemExit("MUP server block not found")

    new_block = r'''	---------------- МУП: прописка / гражданство / паспорт (диалог охраны как в мэрии)
	do
		local ev = Instance.new("RemoteEvent")
		ev.Name = "Mup"
		ev.Parent = Net
		local sure = {} -- повторное нажатие подтверждает шаг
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
			if d.mup.citizen or d.mup.gateSaid then return end
			d.mup.gateSaid = true
			say(p, "Охрана МУП: для полной жизни в городе — гражданство после прописки")
		end
		local function confirm(p, key, ask)
			local t = sure[p]
			if not t or t.key ~= key or os.clock() - t.at > 12 then
				sure[p] = { key = key, at = os.clock() }
				say(p, ask)
				return false
			end
			if os.clock() - t.at < 0.55 then return false end
			sure[p] = nil
			return true
		end
		local function doStep(p, action, fromGuard)
			local d, m = pdata[p], moneyValue(p)
			if not d or not m then return end
			d.mup = d.mup or { res = 0, citizen = false, passport = false }
			if action == "get" then
				push(p)
				return
			end
			if action == "talk" or action == "guard" then
				-- охрана спрашивает и ведёт по шагам (как мэрия: повторное нажатие = согласие)
				if #d.homes == 0 then
					say(p, "Охрана МУП: сначала купи дом — потом оформим прописку")
					push(p)
					return
				end
				if (d.mup.res or 0) <= 0 then
					if not confirm(p, "res", "Охрана МУП: оформить прописку по адресу дома бесплатно? Нажми ещё раз") then
						push(p)
						return
					end
					action = "residence"
				elseif not d.mup.citizen then
					if not confirm(p, "cit", "Охрана МУП: подать на гражданство? Нажми ещё раз") then
						push(p)
						return
					end
					action = "citizen"
				elseif not d.mup.passport then
					if not confirm(p, "pas", "Охрана МУП: выдать паспорт (+$200)? Нажми ещё раз") then
						push(p)
						return
					end
					action = "passport"
				else
					say(p, "Охрана МУП: прописка, гражданство и паспорт уже есть. Проходи")
					if fromGuard then ev:FireClient(p, "open") end
					push(p)
					return
				end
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
		end
		ev.OnServerEvent:Connect(function(p, action)
			if type(action) ~= "string" then return end
			doStep(p, action, false)
		end)
		local function wireBell(bell)
			if not bell then return end
			if typeof(bell) == "table" then
				for _, pr in ipairs(bell) do wireBell(pr) end
				return
			end
			if not bell:IsA("ProximityPrompt") then return end
			bell.Triggered:Connect(function(p)
				local d = pdata[p]
				if not d then return end
				push(p)
				doStep(p, "talk", true)
			end)
		end
		wireBell(mupBell)
		Players.PlayerRemoving:Connect(function(p) sure[p] = nil end)
		Players.PlayerAdded:Connect(function(p)
			task.delay(8, function()
				local d = pdata[p]
				if d and #d.homes > 0 and d.mup and (d.mup.res or 0) <= 0 and not d.mup.nudged then
					d.mup.nudged = true
					say(p, "МУП: у тебя дом без прописки — охрана у входа оформит")
				end
			end)
		end)
		for _, p in ipairs(Players:GetPlayers()) do
			task.spawn(function()
				task.wait(6)
				local d = pdata[p]
				if d and #d.homes > 0 and d.mup and (d.mup.res or 0) <= 0 and not d.mup.nudged then
					d.mup.nudged = true
					say(p, "МУП: у тебя дом без прописки — охрана у входа оформит")
				end
			end)
		end
	end

'''
    text = text[:i0] + new_block + text[i1:]
    path.write_text(text, encoding="utf-8")
    print("patched FlyCrashServer")


def patch_outbreak() -> None:
    path = SCRIPTS / "OutbreakServer.lua"
    text = path.read_text(encoding="utf-8")

    # Expand MUP staffing: several clerks + queue NPCs + entrance guard
    if "mupStaff" not in text:
        text = must_replace(
            text,
            """task.spawn(clerkAt, "CityHall", "Чиновник")
task.spawn(clerkAt, "Bank", "Кассир банка")
task.spawn(clerkAt, "MupOffice", "Инспектор МУП")""",
            """task.spawn(clerkAt, "CityHall", "Чиновник")
task.spawn(clerkAt, "Bank", "Кассир банка")
-- МУП: инспектор + сотрудники + очередь + охрана (не дублируем clerkAt на ClerkSpot)
task.spawn(function() -- МУП: ещё работники за окнами, очередь и охрана у входа
	local root = workspace:WaitForChild("Cottages", 300)
	local hall = root and root:WaitForChild("MupOffice", 120)
	if not hall then return end
	while #civTemplates == 0 or not richLooks and os.clock() < 60 do task.wait(0.5) end
	local function place(spotName, title, face)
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
		place("ClerkSpot" .. i, i == 2 and "Инспектор МУП" or ("Сотрудник МУП " .. i), Vector3.new(1, 0, 0))
	end
	for i = 1, 6 do
		place("QueueSpot" .. i, "Очередь", Vector3.new(0, 0, 1))
	end
	-- охрана у входа: солдат, если есть шаблон, иначе гражданский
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
end)""",
            "mup staff npcs",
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
    print("copy place from v211…")
    shutil.copy2(SRC211, OUT_FILE)
    sources = {
        "FlyCrashClient": (SCRIPTS / "FlyCrashClient.lua").read_text(encoding="utf-8"),
        "BotRace": (SCRIPTS / "BotRace.lua").read_text(encoding="utf-8"),
        "FlyCrashServer": (SCRIPTS / "FlyCrashServer.lua").read_text(encoding="utf-8"),
        "MapFeatures": (SCRIPTS / "MapFeatures.lua").read_text(encoding="utf-8"),
        "OutbreakServer": (SCRIPTS / "OutbreakServer.lua").read_text(encoding="utf-8"),
    }
    # sanity
    assert 'vl.Text = "v212"' in sources["FlyCrashClient"]
    assert "isTouchIcon" in sources["FlyCrashClient"]
    assert "isTouchIcon" in sources["BotRace"]
    assert "QueueSpot" in sources["MapFeatures"]
    assert "Охрана МУП" in sources["FlyCrashServer"]
    assert "mupStaff" in sources["OutbreakServer"] or "QueueSpot" in sources["OutbreakServer"]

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
    notes = """# WelcomeToSerbia_v212

Файл: `WelcomeToSerbia_v212.rbxlx`  
База: v211 (не перезаписана).

## Как открыть

1. Studio → File → Open → `C:\\stROBLOX\\WelcomeToSerbia_v212\\WelcomeToSerbia_v212.rbxlx`
2. Play. В углу должно быть **v212**.

## Мобильный HUD

1. **В полёте** — чёрные плашки (эвакуация, система, телеметрия, деньги) заметно прозрачнее.
2. **Системные сообщения** (вертолёт / пассажиры) сами скрываются через ~2.5 сек.
3. **Пешком** — Такси / КАРТА / ВЕЩИ / МУП / АНГАР / ЕЩЁ всегда пиктограммами на любом `TouchEnabled` (не только узкий экран).
4. **День / ночь** — почти без фона, текст поверх мира.
5. **Плашка пассажиров** — меньше и прозрачнее на телефоне.

## МУП

Стеклянное здание у мэрии: окна, козырёк, три стойки, змейка очереди, скамейки.

- Охрана у входа и колокол у стоек — диалог как в мэрии: спрашивает → повторное нажатие выдаёт прописку / гражданство / паспорт (+$200).
- NPC: инспектор + сотрудники за окнами, очередь из ожидающих, охранник у двери.
- Кнопка МУП в HUD по-прежнему открывает панель статуса.

Сохранение то же: DataStore `FlyCrash_v1`, поле `mup`.
"""
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / "NOTES.md").write_text(notes, encoding="utf-8")
    print("wrote NOTES.md")


def main() -> None:
    if not SRC211.exists():
        raise SystemExit(f"missing base: {SRC211}")
    patch_client()
    patch_botrace()
    patch_mapfeatures()
    patch_server()
    patch_outbreak()
    bake_place()
    write_notes()


if __name__ == "__main__":
    main()
