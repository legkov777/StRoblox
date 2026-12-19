-- FlyCrash: клиент — ангар-витрина, приборы, подсказки, пульт хаоса, управление
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local Wg = {} -- виджеты UI (лимит 200 локальных в Luau)

-- СРАЗУ кнопка АНГАР — до любых WaitForChild (если сервер тормозит, UI всё равно есть)
local bootGui = Instance.new("ScreenGui")
bootGui.Name = "FlyCrashBoot"
bootGui.ResetOnSpawn = false
bootGui.IgnoreGuiInset = true
bootGui.DisplayOrder = 100
bootGui.Parent = player:WaitForChild("PlayerGui")
Wg.bootBtn = Instance.new("TextButton")
Wg.bootBtn.Name = "BootHangar"
Wg.bootBtn.Size = UDim2.new(0, 420, 0, 72)
Wg.bootBtn.AnchorPoint = Vector2.new(0.5, 1)
Wg.bootBtn.Position = UDim2.new(0.5, 0, 1, -28)
Wg.bootBtn.BackgroundColor3 = Color3.fromRGB(40, 180, 90)
Wg.bootBtn.TextColor3 = Color3.new(1, 1, 1)
Wg.bootBtn.Font = Enum.Font.GothamBlack
Wg.bootBtn.TextSize = 26
Wg.bootBtn.Text = "АНГАР — ТРАНСПОРТ"
Wg.bootBtn.Parent = bootGui
if UserInputService.TouchEnabled then
	Wg.bootBtn.Visible = false -- на телефоне ангар открывается кнопкой «Ангар»
end
Instance.new("UICorner", Wg.bootBtn).CornerRadius = UDim.new(0, 14)
Wg.bootStroke = Instance.new("UIStroke", Wg.bootBtn)
Wg.bootStroke.Color = Color3.fromRGB(255, 210, 80)
Wg.bootStroke.Thickness = 4
local openHangarLater = nil
Wg.bootBtn.MouseButton1Click:Connect(function()
	if openHangarLater then
		openHangarLater()
	else
		Wg.bootBtn.Text = "Загрузка ангара…"
	end
end)

local Net = ReplicatedStorage:WaitForChild("FlyCrash", 60)
local ChaosEvent = Net and Net:WaitForChild("Chaos", 30)
local InputEvent = Net and Net:WaitForChild("PilotInput", 30)
local HangarEvent = Net and Net:WaitForChild("Hangar", 30)
local PoseEvent = Net and Net:WaitForChild("Pose", 10)
local DentEvent = Net and Net:WaitForChild("Dent", 10)
local Shared = require(ReplicatedStorage:WaitForChild("FlyCrashShared", 60))
local hangarRS = ReplicatedStorage:WaitForChild("FlyCrashHangar", 90)
local flightsFolder = workspace:WaitForChild("Flights", 60)
if not Net or not HangarEvent or not hangarRS then
	Wg.bootBtn.TextSize = 18
	Wg.bootBtn.Text = "Сервер игры не запустился (ошибка в скрипте)"
	warn("FlyCrashClient: нет Net/Hangar/HangarRS")
end

-- номер версии в углу: сразу видно, опубликована ли новая сборка
do
	local vg = Instance.new("ScreenGui")
	vg.Name = "FlyCrashVersion"
	vg.ResetOnSpawn = false
	vg.DisplayOrder = 100
	vg.IgnoreGuiInset = true
	local vl = Instance.new("TextLabel")
	vl.AnchorPoint = Vector2.new(1, 1)
	vl.Position = UDim2.new(1, -8, 1, -4)
	vl.Size = UDim2.fromOffset(120, 22)
	vl.BackgroundTransparency = 1
	vl.Font = Enum.Font.GothamBold
	vl.TextSize = 16
	vl.TextXAlignment = Enum.TextXAlignment.Right
	vl.TextColor3 = Color3.fromRGB(255, 230, 120)
	vl.TextStrokeTransparency = 0.4
	vl.Text = "v221"
	vl.Parent = vg
	vg.Parent = player:WaitForChild("PlayerGui")
end

-- фоновая музыка. Wg.musicVol крутит кнопка: норма / тихо / выкл
-- При входе музыка не играет и не качается: первая песня грузится после нажатия «МУЗЫКА».
Wg.musicVol = 0
-- звук-пустышка из библиотеки получает настоящий номер только перед воспроизведением
Wg.loadSound = function(s)
	if s and s.SoundId == "" and s:GetAttribute("SndId") then s.SoundId = s:GetAttribute("SndId") end
	return s
end
task.spawn(function()
	while (Wg.musicVol or 0) <= 0 do task.wait(0.3) end
	local lib = ReplicatedStorage:WaitForChild("FlyCrashSounds", 30)
	if not lib then return end
	local tracks = {}
	for _, name in ipairs({
		"Music6", "Music7", "Music8", "Music9", "Music10",
	}) do
		local src = lib:FindFirstChild(name) or lib:WaitForChild(name, 2)
		if src and src:IsA("Sound") and (src.SoundId ~= "" or src:GetAttribute("SndId")) and src:GetAttribute("SndId") ~= "rbxassetid://0" then
			table.insert(tracks, src)
		end
	end
	if #tracks == 0 then return end
	local i = 1
	local token = 0
	local function playNext()
		token += 1
		local mine = token
		local src = tracks[i]
		i = (i % #tracks) + 1
		local old = SoundService:FindFirstChild("FlyCrashMusic")
		if old then old:Destroy() end
		local bg = Wg.loadSound(src:Clone())
		bg.Name = "FlyCrashMusic"
		bg.Looped = false
		bg.Volume = Wg.musicVol or 0
		bg.Parent = SoundService
		local function advance()
			if token ~= mine or not bg.Parent then return end
			playNext()
		end
		bg.Ended:Connect(advance)
		task.spawn(function()
			local t0 = os.clock()
			while token == mine and bg.Parent do
				local paused = Wg.musicPaused == true or (Wg.musicVol or 0) <= 0
				if paused then
					if bg.IsPlaying then bg:Pause() end
				elseif bg.TimeLength == 0 and os.clock() - t0 > 6 then
					advance()
					return
				elseif bg.TimeLength > 1 and not bg.IsPlaying and bg.TimePosition >= bg.TimeLength - 0.2 then
					advance()
					return
				elseif not bg.IsPlaying then
					if bg.TimePosition > 0.05 then bg:Resume() else bg:Play() end
				end
				task.wait(0.4)
			end
		end)
		if not Wg.musicPaused and (Wg.musicVol or 0) > 0 then bg:Play() end
	end
	playNext()
end)

local C = {
	bg = Color3.fromRGB(12, 22, 38),
	panel = Color3.fromRGB(18, 32, 54),
	line = Color3.fromRGB(70, 170, 255), -- неон-обводка как в макете
	text = Color3.fromRGB(236, 240, 245),
	dim = Color3.fromRGB(140, 160, 180),
	accent = Color3.fromRGB(238, 104, 64),
	green = Color3.fromRGB(80, 220, 130),
	blue = Color3.fromRGB(80, 190, 255),
	red = Color3.fromRGB(255, 80, 70),
	yellow = Color3.fromRGB(255, 210, 60),
	white = Color3.new(1, 1, 1),
	cyan = Color3.fromRGB(90, 210, 255),
}

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(o, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o)
end
	local function stroke(o, color, th)
	return make("UIStroke", { Color = color or C.line, Thickness = th or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
end
local function label(parent, props)
	local base = {
		BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 14,
		TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left,
	}
	for k, v in pairs(props) do base[k] = v end
	return make("TextLabel", base, parent)
end

-- стандартная таблица игроков справа перекрывала панель эвакуации — деньги и так в кошельке
task.spawn(function()
	local SG = game:GetService("StarterGui")
	for _ = 1, 20 do
		local ok = pcall(function() SG:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false) end)
		if ok then break end
		task.wait(0.5)
	end
end)

local gui = make("ScreenGui", {
	Name = "FlyCrashUI", ResetOnSpawn = false, IgnoreGuiInset = true,
	DisplayOrder = 80, -- выше PilotLobby/BotRace, ниже заставки
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui"))

local flightUI = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1 }, gui)
local hangarUI = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = false }, gui)

-- режим «Охрана»: в надписях вместо зомби — охрана
Wg.FOE = {
	{ "Зомби убито", "Охраны побито" }, { "Сбит зомби", "Сбит охранник" }, { "Зомби убит", "Охранник побит" }, { "Зомби в салоне", "Охрана в салоне" },
	{ "Зомби разнесли", "Охрана разбила" }, { "зомби не разнесли", "охрана не разбила" }, { "Зомби ломают", "Охрана ломает" },
	{ "Толпа зомби бежит", "Отряд бежит" }, { "ОРДА ИДЁТ", "ОХРАНА ИДЁТ" }, { "ОРДА ЧЕРЕЗ", "ОХРАНА ЧЕРЕЗ" }, { "пришла орда", "пришла охрана" },
	{ "ЗОМБИ У САМОЛЁТА", "ОХРАНА У САМОЛЁТА" }, { "ЗОМБИ ЛОМАЮТ", "ОХРАНА ЛОМАЕТ" }, { "подпускай зомби", "подпускай охрану" },
	{ "дави зомби — за них", "сбивай охрану — за это" }, { "(%d) зомби", "%1 из охраны" }, { "зомби", "охрана" }, { "Зомби", "Охрана" },
}
Wg.foe = function(text)
	local mode = Net:GetAttribute("EnemyMode")
	if type(text) ~= "string" then return text end
	if mode == "off" then -- врагов нет: убираем советы про них
		text = string.gsub(text, " Не подпускай зомби!", "")
		text = string.gsub(text, ", пока не пришла орда", "")
		text = string.gsub(text, " и дави зомби — за них платят", "")
		return text
	end
	if mode ~= "guards" then return text end
	for _, r in ipairs(Wg.FOE) do text = string.gsub(text, r[1], r[2]) end
	return text
end

local function toast(text)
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

local function money()
	local ls = player:FindFirstChild("leaderstats")
	local m = ls and ls:FindFirstChild("Деньги")
	return m and m.Value or 0
end

local function owned(name)
	for _, n in ipairs(string.split(player:GetAttribute("Owned") or "", "|")) do
		if n == name then return true end
	end
	return false
end

---------------------------------------------------------------- ПРИБОРЫ
local hud = make("Frame", {
	BackgroundTransparency = 1, Size = UDim2.new(0, 780, 0, 56), Position = UDim2.new(0.5, 0, 0, 44),
	AnchorPoint = Vector2.new(0.5, 0),
}, flightUI)
make("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6),
	HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder,
}, hud)
local statOrder = 0
local function stat(title, width)
	statOrder += 1
	local f = make("Frame", {
		Size = UDim2.new(0, width, 1, 0), BackgroundColor3 = C.bg, BackgroundTransparency = 0.88,
		BorderSizePixel = 0, LayoutOrder = statOrder,
	}, hud)
	corner(f)
	label(f, { Position = UDim2.new(0, 10, 0, 4), Size = UDim2.new(1, -14, 0, 14), TextSize = 11, TextColor3 = C.dim, Text = title })
	return label(f, { Position = UDim2.new(0, 10, 0, 20), Size = UDim2.new(1, -14, 0, 30), Font = Enum.Font.GothamBold, TextSize = 20, Text = "0" })
end
Wg.speedL = stat("СКОРОСТЬ", 110)
Wg.stallNeedL = label(Wg.speedL.Parent, {
	Position = UDim2.new(0, 10, 0, 42), Size = UDim2.new(1, -14, 0, 14),
	TextSize = 11, TextColor3 = C.dim, Text = "", Font = Enum.Font.GothamBold,
})
-- чуть выше прибор, чтобы влезла строка «не ниже»
Wg.speedL.Parent.Size = UDim2.new(0, 110, 1, 8)
Wg.altL = stat("ВЫСОТА", 95)
Wg.thrL = stat("ГАЗ", 75)
Wg.pitchL = stat("ТАНГАЖ", 80)
Wg.vsL = stat("ВЕРТ. СКОРОСТЬ", 115)
Wg.gearL = stat("ШАССИ", 110)
-- на узком экране приборы уменьшаются, чтобы не залезать на другие панели
local hudScale = make("UIScale", { Scale = 1 }, hud)
local function fitHud()
	if UserInputService.TouchEnabled and camera.ViewportSize.Y < 520 then return end -- телефон настраивает layoutFlightPanels
	local w = camera.ViewportSize.X
	hudScale.Scale = math.clamp((w - 520) / 780, 0.5, 1)
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(fitHud)
fitHud()
Wg.stateL = stat("СОСТОЯНИЕ", 150)
hud.Visible = false

-- задание и пассажиры
local layoutFlightPanels -- объявим ниже: кошелёк / эвакуация / система без наложений
local mission = make("Frame", {
	Size = UDim2.new(0, 300, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(1, -310, 0, 92),
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.88, BorderSizePixel = 0, Visible = false, ZIndex = 18,
}, flightUI)
local missionScale = make("UIScale", { Scale = 1 }, mission)
corner(mission, 8)
make("UIStroke", { Color = C.green, Thickness = 2 }, mission)
make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 10) }, mission)
make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, mission)
label(mission, { Size = UDim2.new(1, 0, 0, 14), TextSize = 11, Font = Enum.Font.GothamBold, TextColor3 = C.green, Text = "ЭВАКУАЦИЯ", LayoutOrder = 1 })
Wg.paxL = label(mission, { Size = UDim2.new(1, 0, 0, 30), TextSize = 26, Font = Enum.Font.GothamBlack, Text = "0 / 0", LayoutOrder = 2 })
Wg.goalL = label(mission, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextSize = 14, TextWrapped = true, Font = Enum.Font.GothamMedium, LayoutOrder = 3 })
Wg.distL = label(mission, { Size = UDim2.new(1, 0, 0, 16), TextSize = 13, Font = Enum.Font.GothamBold, TextColor3 = C.yellow, LayoutOrder = 4 })
Wg.dangerL = label(mission, {
	Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextSize = 17, TextWrapped = true,
	Font = Enum.Font.GothamBlack, TextColor3 = C.red, LayoutOrder = 5, Text = "",
})
Wg.zombL = label(mission, { Size = UDim2.new(1, 0, 0, 18), TextSize = 14, Font = Enum.Font.GothamBold, TextColor3 = C.green, LayoutOrder = 6, Text = "" })

-- прочность корпуса: зомби ломают стоящий самолёт — видно заранее, до взрыва
do
	Wg.hullBox = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 110), Size = UDim2.fromOffset(340, 28),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.85, BorderSizePixel = 0, Visible = false, ZIndex = 30,
	}, flightUI)
	corner(Wg.hullBox, 8)
	Wg.hullStroke = make("UIStroke", { Color = C.red, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, Wg.hullBox)
	Wg.hullFill = make("Frame", {
		Position = UDim2.new(0, 4, 0, 4), Size = UDim2.new(1, -8, 1, -8), BackgroundColor3 = C.green, BorderSizePixel = 0, ZIndex = 31,
	}, Wg.hullBox)
	corner(Wg.hullFill, 6)
	Wg.hullL = label(Wg.hullBox, {
		Size = UDim2.new(1, 0, 1, 0), TextSize = 18, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3, Text = "", ZIndex = 32,
	})
end

-- указатель цели: с пассажирами — к УБЕЖИЩУ, без пассажиров — к ПАССАЖИРАМ в аэропорт
task.spawn(function()
	local safe, home
	local t0 = os.clock()
	repeat
		safe = workspace:FindFirstChild("SafeZone", true)
		home = workspace:FindFirstChild("PassengerZone", true)
		if not (safe and home) then task.wait(0.5) end
	until (safe and home) or os.clock() - t0 > 30
	if not (safe and home) then return end

	local bb = make("BillboardGui", {
		Adornee = safe, Size = UDim2.new(0, 170, 0, 32), AlwaysOnTop = true, MaxDistance = 100000,
		StudsOffsetWorldSpace = Vector3.new(0, 60, 0), Name = "TargetMarker",
	}, gui)
	local t = label(bb, {
		Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 0.25, Font = Enum.Font.GothamBlack, TextSize = 14,
		TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, Text = "",
	})
	corner(t, 8)
	local tStroke = make("UIStroke", { Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, t)
	-- цель прямо по курсу: плашка над целью закрыла бы самолёт, поэтому пишем внизу экрана
	local bottomTag = label(gui, {
		Size = UDim2.fromOffset(260, 30), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18),
		BackgroundTransparency = 0.2, Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = C.white,
		TextXAlignment = Enum.TextXAlignment.Center, Visible = false, Text = "",
	})
	corner(bottomTag, 8)
	local bStroke = make("UIStroke", { Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, bottomTag)
	local dot = make("BillboardGui", {
		Size = UDim2.fromOffset(14, 14), AlwaysOnTop = true, MaxDistance = 100000,
		StudsOffsetWorldSpace = Vector3.new(0, 60, 0), Name = "TargetDot", Enabled = false,
	}, gui)
	local dotF = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BorderSizePixel = 0, Rotation = 45 }, dot)

	-- стрелка у края экрана, когда цель не видна
	local arrow = make("Frame", { Size = UDim2.fromOffset(70, 70), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Visible = false }, gui)
	local arrowTxt = label(arrow, {
		Size = UDim2.new(1, 0, 1, 0), Font = Enum.Font.GothamBlack, TextSize = 64, Text = ">",
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 3 }, arrowTxt)
	local arrowDist = label(gui, {
		Size = UDim2.fromOffset(160, 22), AnchorPoint = Vector2.new(0.5, 0.5), Visible = false,
		Font = Enum.Font.GothamBold, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center,
	})
	make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2 }, arrowDist)

	local SAFE_COL = Color3.fromRGB(70, 220, 120)
	local HOME_COL = Color3.fromRGB(255, 150, 50)

	RunService.RenderStepped:Connect(function()
		local hide = hangarUI.Visible
		local own = flightsFolder:FindFirstChild(player.Name)
		local pax = own and own:GetAttribute("Passengers") or 0
		local toSafe = pax > 0
		local dealer = own and own:GetAttribute("Stolen") == true and workspace:FindFirstChild("DealerGarage")
		dealer = dealer and dealer:FindFirstChild("DealerPad")
		local ca = workspace:FindFirstChild("CityAirport")
		local city = ca and ca:FindFirstChild("CityTerminal")
		local from = own and own:GetAttribute("PickupZone")
		local camPos = camera.CFrame.Position
		local target, name = home, "ПАССАЖИРЫ"
		if toSafe then
			target, name = safe, "УБЕЖИЩЕ"
			local opts = {}
			if city and from ~= "city" then table.insert(opts, { city, "В ГОРОД" }) end
			if from ~= "airport" then table.insert(opts, { home, "В АЭРОПОРТ" }) end
			for _, o in ipairs(opts) do
				if (o[1].Position - camPos).Magnitude < (target.Position - camPos).Magnitude then target, name = o[1], o[2] end
			end
		elseif city and (city.Position - camPos).Magnitude < (home.Position - camPos).Magnitude then
			target = city
		end
		local jail = own and own:GetAttribute("FCJail") and workspace:FindFirstChild("PoliceStation")
		jail = jail and jail:FindFirstChild("StationPad")
		if jail then
			target, name, toSafe = jail, "УЧАСТОК", false
		elseif dealer then
			target, name, toSafe = dealer, "БАРЫГА", false
		elseif not own or (own:GetAttribute("FCCar") == true and not toSafe) then
			hide = true -- пешком и просто в машине метки не нужны
		end
		local col = toSafe and SAFE_COL or HOME_COL
		local km = (camera.CFrame.Position - target.Position).Magnitude * Shared.REAL_M / 1000 * 3

		local text = ("%s  %.1f км"):format(name, km)
		local bg = toSafe and Color3.fromRGB(20, 70, 40) or Color3.fromRGB(90, 45, 10)
		local vp = camera.ViewportSize
		local p = camera:WorldToViewportPoint(target.Position + Vector3.new(0, 60, 0))
		local ahead = own ~= nil and p.Z > 0
			and math.abs(p.X - vp.X / 2) < vp.X * 0.25 and math.abs(p.Y - vp.Y / 2) < vp.Y * 0.3

		bb.Adornee = target
		dot.Adornee = target
		bb.Enabled = not hide and not ahead
		dot.Enabled = not hide and ahead
		dotF.BackgroundColor3 = col
		local phoneNow = Wg.isPhoneNow and Wg.isPhoneNow()
		bottomTag.Visible = not hide and ahead and not (phoneNow and Wg.uiMode == "foot")
		bottomTag.Position = UDim2.new(0.5, 0, 1, -18)
		t.Text = text
		bottomTag.Text = text .. "  ·  прямо"
		t.BackgroundColor3 = bg
		bottomTag.BackgroundColor3 = bg
		tStroke.Color = col
		bStroke.Color = col

		-- стрелка: показываем, если цель за краем экрана или позади
		local margin = 90
		local visible = p.Z > 0 and p.X > margin and p.X < vp.X - margin and p.Y > margin and p.Y < vp.Y - margin
		if hide or visible or not own then
			arrow.Visible = false
			arrowDist.Visible = false
			return
		end
		local cx, cy = vp.X / 2, vp.Y / 2
		local dx, dy = p.X - cx, p.Y - cy
		if p.Z < 0 then dx, dy = -dx, -dy end
		if math.abs(dx) < 1 and math.abs(dy) < 1 then dy = -1 end
		local k = math.min((cx - margin) / math.max(math.abs(dx), 1), (cy - margin) / math.max(math.abs(dy), 1))
		local ax, ay = cx + dx * k, cy + dy * k
		arrow.Position = UDim2.fromOffset(ax, ay)
		arrow.Rotation = math.deg(math.atan2(dy, dx))
		arrowTxt.TextColor3 = col
		arrow.Visible = true
		arrowDist.Position = UDim2.fromOffset(math.clamp(ax - dx * k * 0.12, 90, vp.X - 90), math.clamp(ay - dy * k * 0.12 + 40, 60, vp.Y - 30))
		arrowDist.Text = ("%s %.1f км"):format(name, km)
		arrowDist.TextColor3 = col
		arrowDist.Visible = true
	end)
end)

-- кошелёк в полёте
local GOLD = Color3.fromRGB(255, 200, 50)
local wallet = label(flightUI, {
	Size = UDim2.new(0, 170, 0, 46), Position = UDim2.new(0, 10, 0, 56), BackgroundTransparency = 0.9,
	BackgroundColor3 = C.bg, Font = Enum.Font.GothamBlack, TextSize = 26, TextColor3 = GOLD,
	TextXAlignment = Enum.TextXAlignment.Center, Text = "$0", ZIndex = 25,
})
corner(wallet, 8)
make("UIStroke", { Color = GOLD, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, wallet)
local walletScale = make("UIScale", { Scale = 1 }, wallet)

local msgBox = make("Frame", {
	Size = UDim2.new(0, 300, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(0, 10, 0, 112),
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.88, BorderSizePixel = 0, ZIndex = 20,
}, flightUI)
corner(msgBox)
make("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 10) }, msgBox)
make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, msgBox)
label(msgBox, { Size = UDim2.new(1, 0, 0, 14), LayoutOrder = 1, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.blue, Text = "СИСТЕМА", ZIndex = 21 })
Wg.msgL = label(msgBox, {
	Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2,
	Font = Enum.Font.Gotham, TextSize = 15, TextWrapped = true, Text = "Жми АНГАР внизу экрана — выбрать транспорт.", ZIndex = 21,
}, msgBox)
player:GetAttributeChangedSignal("FCMessageT"):Connect(function()
	Wg.msgL.Text = Wg.foe(player:GetAttribute("FCMessage") or "")
	task.defer(function() layoutFlightPanels() end)
end)

-- подсказка по шагам
local coach = make("Frame", {
	Visible = false, Size = UDim2.new(0, 520, 0, 92), Position = UDim2.new(0.5, -260, 0, 108),
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.85, BorderSizePixel = 0, ZIndex = 15,
}, flightUI)
corner(coach, 8)
stroke(coach, C.yellow, 2)
local coachScale = make("UIScale", { Scale = 1 }, coach)
Wg.coachStep = label(coach, { Position = UDim2.new(0, 14, 0, 8), Size = UDim2.new(1, -28, 0, 16), Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = C.yellow })
Wg.coachText = label(coach, { Position = UDim2.new(0, 14, 0, 26), Size = UDim2.new(1, -28, 0, 40), Font = Enum.Font.GothamBold, TextSize = 19, TextWrapped = true })
Wg.barBg = make("Frame", { Position = UDim2.new(0, 14, 1, -18), Size = UDim2.new(1, -28, 0, 8), BackgroundColor3 = C.line, BorderSizePixel = 0 }, coach)
corner(Wg.barBg, 4)
local bar = make("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = C.green, BorderSizePixel = 0 }, Wg.barBg)
corner(bar, 4)
-- телефон за штурвалом или рулём: экран почти пустой — только приборы, стики и кнопки-значки
Wg.phoneRide = function()
	local vp = camera.ViewportSize
	return UserInputService.TouchEnabled and (vp.X < 700 or vp.Y < 520) and Wg.uiMode ~= nil and Wg.uiMode ~= "foot"
end
local function setCoach(step, text, progress)
	coach.Visible = not Wg.phoneRide() -- подсказки на телефоне в полёте не показываем: закрывали обзор
	Wg.coachStep.Text = step
	Wg.coachText.Text = text
	Wg.barBg.Visible = progress ~= nil
	if progress then bar.Size = UDim2.new(math.clamp(progress, 0, 1), 0, 1, 0) end
end

-- панель клавиш / геймпада
local controls = make("Frame", {
	Visible = false, Size = UDim2.new(0, 230, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
	Position = UDim2.new(0, 10, 1, -330), BackgroundColor3 = C.bg, BackgroundTransparency = 0.15, BorderSizePixel = 0,
}, flightUI)
corner(controls, 8)
make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, controls)
make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, controls)
Wg.controlsTitle = label(controls, { Size = UDim2.new(1, 0, 0, 16), TextSize = 11, TextColor3 = C.dim, Font = Enum.Font.GothamBold, Text = "УПРАВЛЕНИЕ", LayoutOrder = 0 })
local controlRows = {}
local function setControlRows(rows)
	for _, r in ipairs(controlRows) do r:Destroy() end
	controlRows = {}
	for i, row in ipairs(rows) do
		local r = make("Frame", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, LayoutOrder = i }, controls)
		local k = label(r, {
			Size = UDim2.new(0, 54, 1, 0), BackgroundTransparency = 0, BackgroundColor3 = C.text, TextColor3 = C.bg,
			Font = Enum.Font.GothamBold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, Text = row[1],
		})
		corner(k, 4)
		label(r, { Position = UDim2.new(0, 60, 0, 0), Size = UDim2.new(1, -60, 1, 0), TextSize = 13, Text = row[2] })
		table.insert(controlRows, r)
	end
end
local PC_ROWS = {
	{ "W", "Газ больше" }, { "S", "Газ меньше" }, { "A D", "Поворот" },
	{ "↑ ↓", "Нос вверх / вниз" }, { "G", "Шасси" }, { "V", "Камера" }, { "ПКМ", "Осмотр" }, { "R", "Заново" }, { "F", "Выйти" }, { "H", "Ангар" },
}
local PAD_ROWS = {
	{ "LS", "На себя — нос вверх" }, { "RS", "Осмотр камерой" }, { "RT", "Газ +" }, { "LT", "Газ −" },
	{ "B", "Шасси" }, { "LB", "Мигалка" }, { "A", "Выйти" }, { "Y", "Вид камеры" }, { "L3", "Камера ближе" }, { "Menu", "Ангар / ТОП" },
}
local PAD_ARMED = {
	{ "LS", "На себя — нос вверх" }, { "RS", "Камера" }, { "RT/LT", "Газ" },
	{ "✚ ◀▶ / RB", "Пулемёт" }, { "✚ ▼", "Бомба" }, { "✚ ▲", "Атомка" },
	{ "B", "Шасси" }, { "A", "Выйти" }, { "Y", "Вид камеры" }, { "L3", "Камера ближе" },
}
Wg.PAD_HELI = {
	{ "LS", "Лететь и поворот" }, { "RS", "Осмотр камерой" }, { "RT", "Вверх" }, { "LT", "Вниз" },
	{ "A", "Выйти" }, { "Y", "Вид камеры" }, { "L3", "Камера ближе" }, { "Menu", "Ангар / ТОП" },
}
setControlRows(PC_ROWS)

---------------------------------------------------------------- ВЕРХНИЕ КНОПКИ (на корне gui — всегда видны)
local menuBtn = make("TextButton", {
	Text = "Ангар", Size = UDim2.new(0, 72, 0, 56), Position = UDim2.new(1, -160, 0, 8),
	BackgroundColor3 = Color3.fromRGB(22, 26, 34), TextColor3 = C.white, Font = Enum.Font.GothamBold, TextSize = 13, ZIndex = 80,
}, gui)
corner(menuBtn, 10)
stroke(menuBtn, C.yellow, 3)
local toggle = make("TextButton", {
	Text = "ХАОС", Size = UDim2.new(0, 110, 0, 44), Position = UDim2.new(1, -120, 0, 44),
	BackgroundColor3 = C.accent, TextColor3 = C.white, Font = Enum.Font.GothamBold, TextSize = 15, ZIndex = 80,
}, gui)
corner(toggle)
local MUSIC_STEP = { 0.425, 0.14, 0 }
local MUSIC_NAME = { "МУЗЫКА", "ТИХО", "МУЗЫКА: ВЫКЛ" }
Wg.musicStep = 3
local musicBtn = make("TextButton", {
	Text = "МУЗЫКА: ВЫКЛ", Size = UDim2.new(0, 120, 0, 44), Position = UDim2.new(0, 16, 0, 220),
	BackgroundColor3 = Color3.fromRGB(50, 40, 40), TextColor3 = C.white, Font = Enum.Font.GothamBold, TextSize = 13, ZIndex = 80,
}, gui)
corner(musicBtn, 10)
stroke(musicBtn, C.line, 2)
local function applyMusic()
	local bg = SoundService:FindFirstChild("FlyCrashMusic")
	if not bg then return end
	bg.Volume = Wg.musicVol or 0
	if Wg.musicPaused or (Wg.musicVol or 0) <= 0 then
		if bg.IsPlaying then bg:Pause() end
	elseif not bg.IsPlaying then
		bg:Resume()
	end
end
local function cycleMusic()
	Wg.musicStep = (Wg.musicStep % #MUSIC_STEP) + 1
	Wg.musicVol = MUSIC_STEP[Wg.musicStep]
	musicBtn.Text = MUSIC_NAME[Wg.musicStep]
	musicBtn.BackgroundColor3 = (Wg.musicStep == 3) and Color3.fromRGB(50, 40, 40) or C.panel
	applyMusic()
end
musicBtn.MouseButton1Click:Connect(cycleMusic)
Wg.cycleMusic = cycleMusic
Wg.musicBtn = musicBtn
Wg.musicPaused = false
local pauseBtn = make("TextButton", {
	Text = "ПАУЗА", Size = UDim2.fromOffset(100, 44), Position = UDim2.new(1, -640, 0, 44),
	BackgroundColor3 = C.panel, TextColor3 = C.white, Font = Enum.Font.GothamBold, TextSize = 15, ZIndex = 80,
}, gui)
corner(pauseBtn, 10)
stroke(pauseBtn, C.line, 2)
local function toggleMusicPause()
	Wg.musicPaused = not Wg.musicPaused
	pauseBtn.Text = Wg.musicPaused and "ДАЛЬШЕ" or "ПАУЗА"
	pauseBtn.BackgroundColor3 = Wg.musicPaused and Color3.fromRGB(50, 40, 40) or C.panel
	applyMusic()
end
pauseBtn.MouseButton1Click:Connect(toggleMusicPause)
Wg.toggleMusicPause = toggleMusicPause
Wg.pauseBtn = pauseBtn

-- огромная кнопка ангара — ВСЕГДА когда ангар закрыт (даже в кресле / пассажиром)
Wg.hangarGate = make("TextButton", {
	Name = "HangarGate",
	Text = "АНГАР — ТРАНСПОРТ",
	Size = UDim2.new(0, 440, 0, 72),
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -24),
	BackgroundColor3 = Color3.fromRGB(40, 180, 90),
	TextColor3 = C.white,
	Font = Enum.Font.GothamBlack,
	TextSize = 26,
	AutoButtonColor = true,
	Visible = true,
	ZIndex = 90,
}, gui)
corner(Wg.hangarGate, 16)
stroke(Wg.hangarGate, C.yellow, 4)
Wg.hangarGateHint = label(gui, {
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
make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2 }, Wg.hangarGateHint)

local hangarPrompt = make("Frame", {
	Name = "HangarPrompt",
	Size = UDim2.new(0, 440, 0, 160),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.42, 0),
	BackgroundColor3 = C.bg,
	BackgroundTransparency = 0.05,
	Visible = false,
	ZIndex = 55,
}, gui)
corner(hangarPrompt, 14)
stroke(hangarPrompt, C.yellow, 3)
label(hangarPrompt, {
	Position = UDim2.new(0, 20, 0, 18), Size = UDim2.new(1, -40, 0, 28),
	Font = Enum.Font.GothamBlack, TextSize = 22, Text = "БОРТ ПОТЕРЯН",
	TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 56,
})
label(hangarPrompt, {
	Position = UDim2.new(0, 20, 0, 52), Size = UDim2.new(1, -40, 0, 40),
	Font = Enum.Font.Gotham, TextSize = 15, TextWrapped = true,
	Text = "Можешь гулять, сесть пассажиром или взять новый самолёт.",
	TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.dim, ZIndex = 56,
})
Wg.hangarPromptBtn = make("TextButton", {
	Text = "В АНГАР",
	Size = UDim2.new(0, 300, 0, 56),
	Position = UDim2.new(0.5, -150, 1, -70),
	BackgroundColor3 = C.green,
	TextColor3 = C.bg,
	Font = Enum.Font.GothamBlack,
	TextSize = 22,
	ZIndex = 56,
}, hangarPrompt)
corner(Wg.hangarPromptBtn, 12)
Wg.hangarPromptClose = make("TextButton", {
	Text = "ПОЗЖЕ",
	Size = UDim2.new(0, 120, 0, 36),
	Position = UDim2.new(0.5, -60, 1, -28),
	BackgroundTransparency = 1,
	TextColor3 = C.dim,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	ZIndex = 56,
}, hangarPrompt)

local hangarOpen = false
local needHangarBtn = false -- после крушения всегда показать «В АНГАР»
local refreshHangarGate -- заполняется ниже, рядом с openHangar

---------------------------------------------------------------- ЛУЧШИЕ ПИЛОТЫ
local topBtn = make("TextButton", {
	Text = "ТОП", Size = UDim2.new(0, 96, 0, 36), Position = UDim2.new(1, -356, 0, 44),
	BackgroundColor3 = C.yellow, TextColor3 = C.bg, Font = Enum.Font.GothamBold, TextSize = 15, ZIndex = 20,
}, gui)
corner(topBtn)
local topPanel = make("Frame", {
	-- справа под кнопками, не по центру поверх подсказок
	Size = UDim2.new(0, 300, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(1, -310, 0, 88),
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.05, BorderSizePixel = 0, Visible = false, ZIndex = 40,
}, gui)
corner(topPanel, 10)
make("UIStroke", { Color = C.yellow, Thickness = 2 }, topPanel)
make("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14), PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 12) }, topPanel)
make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, topPanel)
label(topPanel, {
	Size = UDim2.new(1, 0, 0, 26), Font = Enum.Font.GothamBlack, TextSize = 18, TextColor3 = C.yellow,
	Text = "ЛУЧШИЕ ПИЛОТЫ", LayoutOrder = 0, ZIndex = 41,
})
label(topPanel, {
	Size = UDim2.new(1, 0, 0, 16), TextSize = 12, TextColor3 = C.dim, Text = "по спасённым пассажирам", LayoutOrder = 1, ZIndex = 41,
})
local topRows = {}
local MEDAL = { Color3.fromRGB(255, 205, 60), Color3.fromRGB(200, 205, 215), Color3.fromRGB(215, 140, 80) }
for i = 1, 10 do
	local r = make("Frame", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, LayoutOrder = 1 + i, ZIndex = 41 }, topPanel)
	local place = label(r, { Size = UDim2.new(0, 30, 1, 0), Font = Enum.Font.GothamBlack, TextSize = 15, Text = i .. ".", TextColor3 = MEDAL[i] or C.dim, ZIndex = 41 })
	local name = label(r, { Position = UDim2.new(0, 32, 0, 0), Size = UDim2.new(1, -112, 1, 0), Font = Enum.Font.GothamBold, TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 41 })
	local val = label(r, { Position = UDim2.new(1, -80, 0, 0), Size = UDim2.new(0, 80, 1, 0), Font = Enum.Font.GothamBlack, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = C.green, ZIndex = 41 })
	topRows[i] = { frame = r, place = place, name = name, val = val }
end
Wg.topEmpty = label(topPanel, {
	Size = UDim2.new(1, 0, 0, 40), TextSize = 14, TextColor3 = C.dim, TextWrapped = true, LayoutOrder = 20, ZIndex = 41,
	Text = "Пока никто не довёз пассажиров до убежища. Будь первым!",
})
local function renderTop()
	local lines = string.split(Net:GetAttribute("TopPilots") or "", "\n")
	local n = 0
	for i = 1, 10 do
		local row = topRows[i]
		local nm, v = string.match(lines[i] or "", "^(.-)\t(%d+)$")
		if nm then
			n += 1
			row.frame.Visible = true
			row.name.Text = nm
			row.name.TextColor3 = (nm == player.DisplayName or nm == player.Name) and C.yellow or C.text
			row.val.Text = v .. " чел."
		else
			row.frame.Visible = false
		end
	end
	Wg.topEmpty.Visible = n == 0
end
renderTop()
Net:GetAttributeChangedSignal("TopPilots"):Connect(renderTop)
topBtn.MouseButton1Click:Connect(function()
	topPanel.Visible = not topPanel.Visible
	if topPanel.Visible then
		renderTop()
		coach.Visible = false
	end
	layoutFlightPanels()
end)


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
local function styleExitIcon(btn)
	-- как кнопка Exit в Roblox: круг, почти прозрачный фон, тонкая обводка
	btn.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
	btn.BackgroundTransparency = 0.55
	local c = btn:FindFirstChildOfClass("UICorner")
	if not c then c = Instance.new("UICorner") c.Parent = btn end
	c.CornerRadius = UDim.new(1, 0)
	local s = btn:FindFirstChildOfClass("UIStroke")
	if not s then s = Instance.new("UIStroke") s.Parent = btn end
	s.Color, s.Thickness, s.Transparency = Color3.fromRGB(230, 235, 245), 1.5, 0.35
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
end
local function hudIcon(btn, kind, useIcon, label)
	if not useIcon then
		hudClearPic(btn)
		btn.Text = label or btn.Text
		return
	end
	btn.Text = ""
	styleExitIcon(btn)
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

-- пиктограммы транспорта: иконка меньше кнопки, подпись короткая, обработчик тот же
local function vehCaption(btn, text)
	local cap = btn:FindFirstChild("VehCap")
	if not cap then
		cap = Instance.new("TextLabel")
		cap.Name = "VehCap"
		cap.BackgroundTransparency = 1
		cap.Font = Enum.Font.GothamBold
		cap.TextSize = 11
		cap.TextColor3 = Color3.fromRGB(236, 240, 245)
		cap.TextXAlignment = Enum.TextXAlignment.Center
		cap.ZIndex = (btn.ZIndex or 1) + 3
		cap.Parent = btn
	end
	cap.Size = UDim2.new(1, -4, 0, 14)
	cap.Position = UDim2.new(0, 2, 1, -16)
	cap.Text = text or ""
	cap.Visible = text ~= nil and text ~= ""
end
Wg.setVehCap = function(btn, text)
	if not btn then return end
	if Wg.iconUI then
		btn.Text = ""
		vehCaption(btn, text)
	else
		local cap = btn:FindFirstChild("VehCap")
		if cap then cap.Visible = false end
		btn.Text = text
	end
end
local function drawVehPic(btn, kind)
	if btn:GetAttribute("VehPic") == kind and btn:FindFirstChild("HudPic") then return end
	btn:SetAttribute("VehPic", kind)
	btn.Text = ""
	local root = hudPicRoot(btn)
	local ink = Color3.fromRGB(245, 248, 255)
	local dark = Color3.fromRGB(18, 22, 30)
	local accent = Color3.fromRGB(255, 196, 64)
	if kind == "cam" then
		hudBox(root, UDim2.fromOffset(28, 18), UDim2.new(0.5, 0, 0.38, 0), ink, 0.18)
		hudBox(root, UDim2.fromOffset(10, 10), UDim2.new(0.5, 0, 0.38, 0), dark, 1)
		hudBox(root, UDim2.fromOffset(8, 5), UDim2.new(0.5, 10, 0.22, 0), ink, 0.2)
	elseif kind == "exit" then
		hudBox(root, UDim2.fromOffset(16, 24), UDim2.new(0.5, -6, 0.38, 0), ink, 0.12)
		hudBox(root, UDim2.fromOffset(10, 18), UDim2.new(0.5, -6, 0.38, 0), dark, 0.1)
		local shaft = hudBox(root, UDim2.fromOffset(16, 3), UDim2.new(0.5, 8, 0.38, 0), accent, 0.2)
		shaft.Rotation = 0
		local head = hudBox(root, UDim2.fromOffset(8, 3), UDim2.new(0.5, 14, 0.32, 0), accent, 0.2)
		head.Rotation = 40
		local head2 = hudBox(root, UDim2.fromOffset(8, 3), UDim2.new(0.5, 14, 0.44, 0), accent, 0.2)
		head2.Rotation = -40
	elseif kind == "siren" then
		hudBox(root, UDim2.fromOffset(16, 12), UDim2.new(0.5, 0, 0.40, 0), accent, 0.4)
		hudBox(root, UDim2.fromOffset(22, 4), UDim2.new(0.5, 0, 0.52, 0), ink, 0.2)
		hudBox(root, UDim2.fromOffset(3, 8), UDim2.new(0.5, -12, 0.22, 0), accent, 0.2)
		hudBox(root, UDim2.fromOffset(3, 8), UDim2.new(0.5, 12, 0.22, 0), accent, 0.2)
		hudBox(root, UDim2.fromOffset(3, 8), UDim2.new(0.5, 0, 0.16, 0), accent, 0.2)
	elseif kind == "nitro" then
		local flame = hudBox(root, UDim2.fromOffset(14, 22), UDim2.new(0.5, 0, 0.36, 0), Color3.fromRGB(255, 150, 40), 0.45)
		flame.Rotation = 18
		hudBox(root, UDim2.fromOffset(8, 12), UDim2.new(0.5, 1, 0.40, 0), Color3.fromRGB(255, 220, 90), 0.45)
	elseif kind == "takeoff" then
		local body = hudBox(root, UDim2.fromOffset(26, 6), UDim2.new(0.5, 0, 0.34, 0), ink, 0.3)
		body.Rotation = -18
		hudBox(root, UDim2.fromOffset(10, 3), UDim2.new(0.5, -2, 0.42, 0), ink, 0.2)
		hudBox(root, UDim2.fromOffset(18, 3), UDim2.new(0.5, 0, 0.54, 0), accent, 0.2)
	elseif kind == "land" then
		local body = hudBox(root, UDim2.fromOffset(26, 6), UDim2.new(0.5, 0, 0.32, 0), ink, 0.3)
		body.Rotation = 18
		hudBox(root, UDim2.fromOffset(10, 3), UDim2.new(0.5, 2, 0.40, 0), ink, 0.2)
		hudBox(root, UDim2.fromOffset(18, 3), UDim2.new(0.5, 0, 0.54, 0), accent, 0.2)
	elseif kind == "gear" then
		hudBox(root, UDim2.fromOffset(4, 12), UDim2.new(0.5, 0, 0.28, 0), ink, 0.2)
		hudBox(root, UDim2.fromOffset(16, 16), UDim2.new(0.5, 0, 0.48, 0), ink, 1)
		hudBox(root, UDim2.fromOffset(7, 7), UDim2.new(0.5, 0, 0.48, 0), dark, 1)
	end
end
local function dressVeh(btn, kind, caption)
	drawVehPic(btn, kind)
	vehCaption(btn, caption)
end
Wg.clearVehPics = function()
	for _, b in ipairs({ Wg.autoBtn, Wg.landBtn, Wg.gearBtn, Wg.camBtn, Wg.exitBtn, Wg.lightsBtn, Wg.nitroBtn }) do
		if b then
			hudClearPic(b)
			b:SetAttribute("VehPic", nil)
			local cap = b:FindFirstChild("VehCap")
			if cap then cap.Visible = false end
		end
	end
	if Wg.nitroBtn then
		Wg.nitroBtn.Parent = gui
		Wg.nitroBtn.AnchorPoint = Vector2.new(1, 1)
		Wg.nitroBtn.Position = UDim2.new(1, -24, 1, -150)
		Wg.nitroBtn.Size = UDim2.fromOffset(132, 52)
	end
end

---------------------------------------------------------------- «ЕЩЁ»: всё редкое спрятано за одной кнопкой
-- ХАОС, ТОП, музыка, пауза, враги, рация и список игроков видны, только пока она нажата (атрибут FCMenuOpen).
Wg.menuOpen = function() return player:GetAttribute("FCMenuOpen") == true end
Wg.moreBtn = make("TextButton", {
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
Wg.dropCall = make("TextButton", {
	Text = "Вызвать транспорт", Size = UDim2.new(1, -12, 0, 36), Position = UDim2.fromOffset(6, 90),
	BackgroundColor3 = Color3.fromRGB(28, 34, 44), TextColor3 = C.yellow, Font = Enum.Font.GothamBold, TextSize = 14, ZIndex = 91,
	Visible = false,
}, Wg.moreDrop)
corner(Wg.dropHints, 8)
corner(Wg.dropCall, 8)
Wg.dropItems.MouseButton1Click:Connect(function()
	player:SetAttribute("FCOpenItems", os.clock())
	player:SetAttribute("FCMenuOpen", false)
end)
Wg.dropHints.MouseButton1Click:Connect(function()
	Wg.keysUntil = os.clock() + 20
	coach.Visible = true
	player:SetAttribute("FCMenuOpen", false)
end)
corner(Wg.moreBtn, 10)
stroke(Wg.moreBtn, C.line, 2)
Wg.flipMenu = function() player:SetAttribute("FCMenuOpen", not Wg.menuOpen()) end
Wg.moreBtn.MouseButton1Click:Connect(function() Wg.flipMenu() end)
Wg.msgAt, Wg.keysUntil, Wg.keysSeen = -100, 0, {}
player:GetAttributeChangedSignal("FCMessageT"):Connect(function() Wg.msgAt = os.clock() end)
Wg.tidy = function()
	local open = Wg.menuOpen()
	local row = open and not hangarOpen
	topBtn.Visible, musicBtn.Visible, pauseBtn.Visible, toggle.Visible = row, row, row, row
	Wg.moreBtn.Visible = not hangarOpen and player:GetAttribute("FCInLobby") ~= true
	local padNow = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad" and not Wg.everRideNow
	-- TouchEnabled: всегда пиктограммы (не ждать isTouchIcon ниже по файлу)
	hudIcon(Wg.moreBtn, "more", false, open and "Ещё" or "Ещё")
	hudIcon(menuBtn, "hangar", false, "Ангар")
	if Wg.moreDrop then
		local touchMenu = UserInputService.TouchEnabled
		Wg.moreDrop.Size = UDim2.fromOffset(188, touchMenu and 132 or 92)
		if Wg.dropCall then Wg.dropCall.Visible = touchMenu end
		Wg.moreDrop.Visible = open and not hangarOpen
	end
	if not open then
		topPanel.Visible = false
		if Wg.chaosPanel then Wg.chaosPanel.Visible = false end
	end
	msgBox.Visible = (open or os.clock() - Wg.msgAt < 2.5) and not Wg.phoneRide() -- системные: 2–3 сек и скрыть
	if Wg.phoneRide() then coach.Visible = false end
	local chatOn = not Wg.phoneRide() -- строки чата на телефоне за рулём прячем, пешком снова видны
	if Wg.chatShown ~= chatOn then
		Wg.chatShown = chatOn
		pcall(function() game:GetService("TextChatService").ChatWindowConfiguration.Enabled = chatOn end)
	end
end
task.spawn(function()
	while true do
		Wg.tidy()
		task.wait(0.15)
	end
end)
player:GetAttributeChangedSignal("FCMenuOpen"):Connect(function() Wg.tidy() end)

---------------------------------------------------------------- ПУЛЬТ ХАОСА
local panel = make("ScrollingFrame", {
	Name = "ChaosPanel",
	Size = UDim2.new(0, 236, 0.5, 0), Position = UDim2.new(1, -246, 0, 86),
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.08, BorderSizePixel = 0,
	ScrollBarThickness = 4, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	Visible = false,
}, flightUI)
corner(panel)
make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10) }, panel)
make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, panel)
toggle.MouseButton1Click:Connect(function() panel.Visible = not panel.Visible end)
Wg.chaosPanel = panel

local order = 0
local function nextOrder() order += 1 return order end
local function section(title)
	local t = label(panel, { Size = UDim2.new(1, 0, 0, 18), LayoutOrder = nextOrder(), Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.dim, Text = title })
	local grid = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = nextOrder() }, panel)
	make("UIGridLayout", { CellSize = UDim2.new(0.5, -4, 0, 38), CellPadding = UDim2.new(0, 8, 0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	return grid, t
end
local function pbutton(grid, text, color, onClick)
	local b = make("TextButton", {
		Text = text, BackgroundColor3 = C.panel, TextColor3 = color, Font = Enum.Font.GothamBold,
		TextSize = 13, LayoutOrder = nextOrder(), TextWrapped = true,
	}, grid)
	corner(b, 4)
	stroke(b)
	b.MouseButton1Click:Connect(onClick)
	return b
end
Wg.chaosHint = label(panel, {
	Size = UDim2.new(1, 0, 0, 30), LayoutOrder = nextOrder(), TextSize = 11, TextColor3 = C.dim, TextWrapped = true,
	Text = "Сидишь в самолёте — бьёт по тебе. Стоишь на земле — по всем самолётам.",
})
Wg.g1, Wg.t1 = section("01  ОТКАЗ ДВИГАТЕЛЕЙ")
local engineButtons = {}
for i = 1, 4 do
	engineButtons[i] = pbutton(Wg.g1, "Двигатель " .. i, C.accent, function() ChaosEvent:FireServer("engine", i) end)
end
local function showEngines(n)
	n = math.clamp(n or 0, 0, 4)
	for i = 1, 4 do
		engineButtons[i].Visible = i <= n
	end
end
showEngines(0)
Wg.g2, Wg.t2 = section("02  АВАРИЙНЫЕ СОБЫТИЯ")
for _, e in ipairs({ { "Пожар", "fire" }, { "Падение", "fall" }, { "Взрыв", "explosion" }, { "Гуси", "geese" }, { "Дрон", "drone" }, { "Встречный", "plane" }, { "Гроза", "weather" }, { "Шасси", "gear" } }) do
	pbutton(Wg.g2, e[1], C.accent, function() ChaosEvent:FireServer(e[2]) end)
end
Wg.g3, Wg.t3 = section("03  СВЯЗЬ И ЗВУКИ")
for _, e in ipairs({ { "Запуск двиг.", "EngineStart" }, { "Пилоты", "Pilots" }, { "Стюардесса", "Stewardess" }, { "Тревога", "Alarm" }, { "PULL UP", "PullUp" } }) do
	pbutton(Wg.g3, e[1], C.blue, function() ChaosEvent:FireServer("sound", e[2]) end)
end
Wg.gCar, Wg.tCar = section("АВАРИИ МАШИНЫ")
for _, e in ipairs({ { "1 колесо", 1 }, { "2 колеса", 2 }, { "3 колеса", 3 }, { "4 колеса", 4 } }) do
	pbutton(Wg.gCar, e[1], C.accent, function() ChaosEvent:FireServer("wheels", e[2]) end)
end
pbutton(Wg.gCar, "Пожар", C.red, function() ChaosEvent:FireServer("fire") end)
Wg.gCar.Visible = false
Wg.tCar.Visible = false
Wg.setChaosCar = function(on)
	local plane = not on
	Wg.t1.Visible = plane
	Wg.g1.Visible = plane
	Wg.t2.Visible = plane
	Wg.g2.Visible = plane
	Wg.t3.Visible = plane
	Wg.g3.Visible = plane
	Wg.tCar.Visible = on
	Wg.gCar.Visible = on
	Wg.chaosHint.Text = on
		and "Сидишь в машине — отваливаются колёса или начинается пожар."
		or "Сидишь в самолёте — бьёт по тебе. Стоишь на земле — по всем самолётам."
end

---------------------------------------------------------------- КНОПКИ ПИЛОТА — стиль макета (пешком / самолёт / авто)
Wg.leftPad = make("Frame", {
	Visible = false, BackgroundTransparency = 1, Size = UDim2.new(0, 160, 0, 220),
	Position = UDim2.new(0, 16, 1, -36), AnchorPoint = Vector2.new(0, 1),
}, flightUI)
Wg.rightPad = make("Frame", {
	Visible = false, BackgroundTransparency = 1, Size = UDim2.new(0, 280, 0, 320),
	Position = UDim2.new(1, -16, 1, -24), AnchorPoint = Vector2.new(1, 1),
}, flightUI)
local pilotUI = Wg.rightPad
local function padButton(parent, text, x, y, w, h, color, size, fill)
	local b = make("TextButton", {
		Text = text, Size = UDim2.new(0, w, 0, h), Position = UDim2.new(0, x, 0, y),
		BackgroundColor3 = fill or C.panel, BackgroundTransparency = 0.05, TextColor3 = color or C.white,
		Font = Enum.Font.GothamBlack, TextSize = size or 16, TextWrapped = true, AutoButtonColor = true,
	}, parent)
	corner(b, 12)
	stroke(b, C.cyan, 2)
	return b
end
-- круглый D-pad слева
Wg.dpad = make("Frame", {
	Size = UDim2.new(0, 148, 0, 148), Position = UDim2.new(0, 0, 1, -148),
	BackgroundColor3 = C.panel, BackgroundTransparency = 0.15, BorderSizePixel = 0,
}, Wg.leftPad)
corner(Wg.dpad, 74)
stroke(Wg.dpad, C.cyan, 3)
Wg.turnLeftBtn = padButton(Wg.dpad, "◀", 6, 48, 48, 52, C.white, 26)
Wg.turnRightBtn = padButton(Wg.dpad, "▶", 94, 48, 48, 52, C.white, 26)
Wg.upBtn = padButton(Wg.dpad, "▲", 50, 6, 48, 44, C.cyan, 22)
Wg.downBtn = padButton(Wg.dpad, "▼", 50, 98, 48, 44, C.cyan, 22)
Wg.gunBtn = padButton(Wg.leftPad, "ПУЛЕМЁТ", 0, 0, 148, 40, C.yellow, 14)
Wg.bombBtn = padButton(Wg.leftPad, "БОМБА", 0, -48, 70, 40, C.accent, 12)
Wg.nukeBtn = padButton(Wg.leftPad, "АТОМ", 78, -48, 70, 40, C.red, 12)
Wg.gunBtn.Visible = false
Wg.bombBtn.Visible = false
Wg.nukeBtn.Visible = false
-- правая колонка (общие + самолёт + авто)
Wg.thrUpBtn = padButton(Wg.rightPad, "ГАЗ +", 0, 120, 130, 70, C.bg, 20, C.yellow)
Wg.thrUpBtn.TextColor3 = C.bg
Wg.thrDownBtn = padButton(Wg.rightPad, "ТОРМОЗ / ГАЗ −", 0, 200, 130, 64, C.white, 15)
Wg.takeoffBtn = padButton(Wg.rightPad, "▲▲\nВЗЛЁТ / ВПЕРЁД", 140, 120, 130, 144, C.bg, 15, C.yellow)
Wg.takeoffBtn.TextColor3 = C.bg
Wg.autoBtn = padButton(Wg.rightPad, "АВТО\nВЗЛЁТ", 0, 50, 84, 58, C.yellow, 13)
Wg.landBtn = padButton(Wg.rightPad, "АВТО\nПОСАДКА", 92, 50, 84, 58, C.green, 12)
Wg.gearBtn = padButton(Wg.rightPad, "ШАССИ", 184, 50, 86, 58, C.white, 14)
Wg.gearBtn.MouseButton1Click:Connect(function() if HangarEvent then HangarEvent:FireServer("gear") end end)
Wg.camBtn = padButton(Wg.rightPad, "КАМЕРА", 184, 0, 86, 42, C.cyan, 13)
Wg.reverseBtn = padButton(Wg.rightPad, "РЕВЕРС", 92, 0, 84, 42, C.white, 13)
Wg.lightsBtn = padButton(Wg.rightPad, "МИГАЛКА", 0, 0, 84, 42, C.cyan, 13)
Wg.nitroBtn = padButton(gui, "НИТРО", 0, 0, 132, 52, C.yellow, 18)
Wg.nitroBtn.AnchorPoint = Vector2.new(1, 1)
Wg.nitroBtn.Position = UDim2.new(1, -24, 1, -150)
Wg.nitroBtn.Visible = false
Wg.nitroBtn.ZIndex = 40
Wg.nitroBtn.MouseButton1Click:Connect(function()
	if HangarEvent then HangarEvent:FireServer("nitro") end
end)
Wg.exitBtn = padButton(Wg.rightPad, "ВЫЙТИ ИЗ АВТО", 0, 274, 270, 44, C.white, 16, Color3.fromRGB(200, 90, 40))
Wg.exitBtn.MouseButton1Click:Connect(function()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then hum.Sit = false end
end)
-- перетаскивание плашки за ручку. Позицию потом не сбрасываем.
local function bindDrag(root, handle)
	handle.Active = true
	handle.Selectable = false
	local drag, grab = nil, Vector2.zero
	handle.InputBegan:Connect(function(io)
		if io.UserInputType ~= Enum.UserInputType.Touch and io.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		drag = io
		grab = Vector2.new(io.Position.X - root.AbsolutePosition.X, io.Position.Y - root.AbsolutePosition.Y)
	end)
	UserInputService.InputChanged:Connect(function(io)
		if io ~= drag or not root.Parent then return end
		local parent = root.Parent
		local x = io.Position.X - grab.X - parent.AbsolutePosition.X + root.AnchorPoint.X * root.AbsoluteSize.X
		local y = io.Position.Y - grab.Y - parent.AbsolutePosition.Y + root.AnchorPoint.Y * root.AbsoluteSize.Y
		x = math.clamp(x, 8, math.max(parent.AbsoluteSize.X - 8, 8))
		y = math.clamp(y, 8, math.max(parent.AbsoluteSize.Y - 8, 8))
		root.Position = UDim2.fromOffset(x, y)
		root:SetAttribute("UserMoved", true)
	end)
	UserInputService.InputEnded:Connect(function(io)
		if drag and (io == drag or io.UserInputType == Enum.UserInputType.MouseButton1) then drag = nil end
	end)
end

-- пешком: карточка «вызвать самолёт». Нужна, пока игрок ещё ни на чём не ездил, после крушения и в «ЕЩЁ»;
-- в остальное время хватает кнопки АНГАР сверху.
Wg.cardOn = function() return needHangarBtn or not Wg.everRode or Wg.menuOpen() end
Wg.callCard = make("Frame", {
	Size = UDim2.new(0, 340, 0, 120), AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -30), BackgroundColor3 = C.panel, BackgroundTransparency = 0.05,
	Visible = false, ZIndex = 70,
}, gui)
corner(Wg.callCard, 14)
stroke(Wg.callCard, C.cyan, 3)
label(Wg.callCard, {
	Position = UDim2.new(0, 70, 0, 12), Size = UDim2.new(1, -86, 0, 22),
	Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = C.dim, Text = "АНГАР / ВЫЗОВ", ZIndex = 71,
})
Wg.callBtn = make("TextButton", {
	Text = "ВЫЗВАТЬ ТРАНСПОРТ", Size = UDim2.new(1, -28, 0, 52), Position = UDim2.new(0, 14, 0, 40),
	BackgroundColor3 = C.yellow, TextColor3 = C.bg, Font = Enum.Font.GothamBlack, TextSize = 20, ZIndex = 71,
}, Wg.callCard)
corner(Wg.callBtn, 12)
label(Wg.callCard, {
	Position = UDim2.new(0, 14, 0, 94), Size = UDim2.new(1, -28, 0, 18),
	Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = C.dim,
	TextXAlignment = Enum.TextXAlignment.Center, Text = "Самолёт, вертолёт или машина", ZIndex = 71,
})
Wg.callGrip = make("TextButton", {
	Text = "=", Font = Enum.Font.GothamBlack, TextSize = 16, TextColor3 = C.cyan,
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.15, AutoButtonColor = false,
	Size = UDim2.fromOffset(40, 28), Position = UDim2.new(1, -50, 0, 8), ZIndex = 72,
}, Wg.callCard)
corner(Wg.callGrip, 8)
bindDrag(Wg.callCard, Wg.callGrip)
-- самолёт: панель «ШТУРВАЛ» (тангаж / крен)
Wg.yoke = make("Frame", {
	Visible = false, Size = UDim2.new(0, 330, 0, 250), AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 14, 1, -20), BackgroundColor3 = C.panel, BackgroundTransparency = 0.55,
}, flightUI)
corner(Wg.yoke, 16)
Wg.yokeScale = make("UIScale", { Scale = 1 }, Wg.yoke)
label(Wg.yoke, {
	Position = UDim2.new(0, 0, 0, 6), Size = UDim2.new(1, 0, 0, 24), Font = Enum.Font.GothamBlack,
	TextSize = 18, TextColor3 = C.cyan, Text = "ШТУРВАЛ", TextXAlignment = Enum.TextXAlignment.Center,
})
Wg.yokeArt = make("Frame", {
	Size = UDim2.new(0, 130, 0, 70), AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0, 140), BackgroundTransparency = 1,
}, Wg.yoke)
do
	local bar = make("Frame", {
		Size = UDim2.new(1, -24, 0, 16), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0),
		BackgroundColor3 = C.white, BorderSizePixel = 0,
	}, Wg.yokeArt)
	corner(bar, 8)
	for _, x in ipairs({ 0, 1 }) do
		local grip = make("Frame", {
			Size = UDim2.new(0, 22, 1, 0), AnchorPoint = Vector2.new(x, 0), Position = UDim2.new(x, 0, 0, 0),
			BackgroundColor3 = C.white, BorderSizePixel = 0,
		}, Wg.yokeArt)
		corner(grip, 10)
	end
	local hub = make("Frame", {
		Size = UDim2.new(0, 34, 0, 34), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0),
		BackgroundColor3 = C.yellow, BorderSizePixel = 0,
	}, Wg.yokeArt)
	corner(hub, 17)
end
Wg.pitchUpBtn = padButton(Wg.yoke, "▲  ТАНГАЖ", 95, 36, 140, 50, C.cyan, 16)
Wg.pitchDownBtn = padButton(Wg.yoke, "▼  ТАНГАЖ", 95, 192, 140, 50, C.cyan, 16)
Wg.rollLeftBtn = padButton(Wg.yoke, "◀\nКРЕН", 8, 100, 72, 80, C.white, 16)
Wg.rollRightBtn = padButton(Wg.yoke, "▶\nКРЕН", 250, 100, 72, 80, C.white, 16)
for _, b in ipairs({ Wg.pitchUpBtn, Wg.pitchDownBtn, Wg.rollLeftBtn, Wg.rollRightBtn }) do
	b.BackgroundTransparency = 0.5
	local s = b:FindFirstChildOfClass("UIStroke")
	if s then s:Destroy() end
end
Wg.weapRow = make("Frame", {
	Size = UDim2.new(1, 0, 0, 40), Position = UDim2.new(0, 0, 0, -48), BackgroundTransparency = 1,
}, Wg.yoke)

-- самолёт: вертикальный слайдер «ТЯГА ДВИГАТЕЛЯ»
Wg.thrPanel = make("Frame", {
	Visible = false, Size = UDim2.new(0, 220, 0, 290), AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -20), BackgroundColor3 = C.panel, BackgroundTransparency = 0.55,
}, flightUI)
corner(Wg.thrPanel, 16)
Wg.thrScale = make("UIScale", { Scale = 1 }, Wg.thrPanel)
label(Wg.thrPanel, {
	Position = UDim2.new(0, 0, 0, 6), Size = UDim2.new(1, 0, 0, 24), Font = Enum.Font.GothamBlack,
	TextSize = 16, TextColor3 = C.cyan, Text = "ТЯГА ДВИГАТЕЛЯ", TextXAlignment = Enum.TextXAlignment.Center,
})
Wg.thrTrack = make("TextButton", {
	Text = "", AutoButtonColor = false, Size = UDim2.new(0, 44, 0, 210), Position = UDim2.new(0, 30, 0, 40),
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.4, BorderSizePixel = 0,
}, Wg.thrPanel)
corner(Wg.thrTrack, 12)
Wg.thrFill = make("Frame", {
	Size = UDim2.new(1, 0, 0, 0), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0),
	BackgroundColor3 = C.yellow, BorderSizePixel = 0,
}, Wg.thrTrack)
corner(Wg.thrFill, 12)
Wg.thrKnob = make("Frame", {
	Size = UDim2.new(0, 66, 0, 22), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, 0),
	BackgroundColor3 = C.white, BorderSizePixel = 0, ZIndex = 3,
}, Wg.thrTrack)
corner(Wg.thrKnob, 8)
stroke(Wg.thrKnob, C.yellow, 3)
for _, t in ipairs({ { 0, "ПОЛНАЯ ТЯГА" }, { 0.5, "50%" }, { 1, "МАЛЫЙ ГАЗ" } }) do
	label(Wg.thrPanel, {
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 86, 0, 40 + 210 * t[1]),
		Size = UDim2.new(0, 130, 0, 20), Font = Enum.Font.GothamBold, TextSize = 13,
		TextColor3 = C.white, Text = t[2],
	})
end
Wg.thrPct = label(Wg.thrPanel, {
	Position = UDim2.new(0, 86, 0, 160), Size = UDim2.new(0, 120, 0, 36), Font = Enum.Font.GothamBlack,
	TextSize = 30, TextColor3 = C.yellow, Text = "0%",
})
local function thrFromInput(io)
	local tr = Wg.thrTrack
	local rel = 1 - (io.Position.Y - tr.AbsolutePosition.Y) / math.max(tr.AbsoluteSize.Y, 1)
	Wg.thrSet = math.clamp(math.floor(rel * 10 + 0.5) / 10, 0, 1)
end
Wg.thrTrack.InputBegan:Connect(function(io)
	if io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1 then
		Wg.thrDrag = io
		thrFromInput(io)
	end
end)
UserInputService.InputChanged:Connect(function(io)
	if not Wg.thrDrag then return end
	if io == Wg.thrDrag or (Wg.thrDrag.UserInputType == Enum.UserInputType.MouseButton1 and io.UserInputType == Enum.UserInputType.MouseMovement) then
		thrFromInput(io)
	end
end)
UserInputService.InputEnded:Connect(function(io)
	if Wg.thrDrag and (io == Wg.thrDrag or io.UserInputType == Enum.UserInputType.MouseButton1) then
		Wg.thrDrag = nil
	end
end)

-- PUBG: джойстик встаёт под палец на левой половине, справа палец крутит обзор
local function buildTouchSticks()
	local function stick()
		local root = make("Frame", {
			Visible = false, BackgroundTransparency = 1, Active = false, Selectable = false,
			AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(220, 220), ZIndex = 48,
		}, flightUI)
		local base = make("Frame", {
			Active = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(200, 200), BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.78, BorderSizePixel = 0, ZIndex = 48,
		}, root)
		corner(base, 100)
		local ring = stroke(base, Color3.new(1, 1, 1), 4)
		if ring then ring.Transparency = 0.15 end
		local knob = make("Frame", {
			Active = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(92, 92), BackgroundColor3 = Color3.fromRGB(245, 248, 252),
			BackgroundTransparency = 0.05, BorderSizePixel = 0, ZIndex = 49,
		}, base)
		corner(knob, 46)
		local cap = label(root, {
			AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -4),
			Size = UDim2.fromOffset(200, 22), Font = Enum.Font.GothamBlack, TextSize = 14,
			TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, Text = "", ZIndex = 50,
		})
		local top = label(base, {
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 14),
			Size = UDim2.fromOffset(160, 18), Font = Enum.Font.GothamBold, TextSize = 13,
			TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, Text = "", ZIndex = 50,
		})
		local mid = label(base, {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(90, 18), Font = Enum.Font.GothamBold, TextSize = 13,
			TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Center, Text = "", ZIndex = 50,
		})
		local bot = label(base, {
			AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14),
			Size = UDim2.fromOffset(160, 18), Font = Enum.Font.GothamBold, TextSize = 13,
			TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, Text = "", ZIndex = 50,
		})
		return { root = root, base = base, knob = knob, cap = cap, top = top, mid = mid, bot = bot, scale = make("UIScale", { Scale = 1 }, root) }
	end
	local function zone(x, w)
		return make("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Active = true, Selectable = false,
			Visible = false, Size = UDim2.new(w, 0, 0.75, 0), Position = UDim2.new(x, 0, 0.25, 0), ZIndex = 36,
		}, flightUI)
	end
	Wg.steerStick = stick()
	Wg.gasStick = stick()
	Wg.steerStick.home = UDim2.new(0, 180, 1, -200)
	Wg.gasStick.home = UDim2.new(1, -180, 1, -200)
	Wg.steerStick.root.Position = Wg.steerStick.home
	Wg.gasStick.root.Position = Wg.gasStick.home
	Wg.leftZone = zone(0, 0.5)
	Wg.rightZone = zone(0.5, 0.5)
	Wg.touchX, Wg.touchY, Wg.touchLookX, Wg.touchLookY = 0, 0, 0, 0
	Wg.touchSteerHeld, Wg.touchLookHeld = false, false
	Wg.lookDX, Wg.lookDY = 0, 0
	Wg.stickRadius = 120 -- на телефоне меньше (layoutPilotUI)
	local function jump(st, screenPos)
		local parent = st.root.Parent
		local x = screenPos.X - parent.AbsolutePosition.X
		local y = screenPos.Y - parent.AbsolutePosition.Y
		x = math.clamp(x, 8, math.max(8, parent.AbsoluteSize.X - 8))
		y = math.clamp(y, 8, math.max(8, parent.AbsoluteSize.Y - 8))
		st.root.Position = UDim2.fromOffset(x, y)
		st.knob.Position = UDim2.fromScale(0.5, 0.5)
	end
	local function drive(st, io, origin, kind)
		local dx = (io.Position.X - origin.X) / Wg.stickRadius
		local dy = (origin.Y - io.Position.Y) / Wg.stickRadius
		local mag = math.sqrt(dx * dx + dy * dy)
		if mag > 1 then
			dx, dy = dx / mag, dy / mag
		end
		if mag < 0.08 then dx, dy = 0, 0 end
		st.knob.Position = UDim2.new(0.5, dx * 78, 0.5, -dy * 78)
		if kind == "steer" then
			Wg.touchX, Wg.touchY, Wg.touchSteerHeld = dx, dy, true
		else
			Wg.touchLookX, Wg.touchLookY, Wg.touchLookHeld = dx, dy, true
		end
	end
	local function releaseStick(st, kind)
		st.knob.Position = UDim2.fromScale(0.5, 0.5)
		st.root.Position = st.home
		if kind == "steer" then
			Wg.touchX, Wg.touchY, Wg.touchSteerHeld = 0, 0, false
		else
			Wg.touchLookX, Wg.touchLookY, Wg.touchLookHeld = 0, 0, false
		end
	end
	local function isPress(io)
		return io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1
	end
	local function sameMove(drag, io)
		return drag and (io == drag or (drag.UserInputType == Enum.UserInputType.MouseButton1 and io.UserInputType == Enum.UserInputType.MouseMovement))
	end
	local steerDrag, steerOrigin
	local gasDrag, gasOrigin
	local camLast
	local function throttleCorner(io)
		if Wg.uiMode ~= "plane" then return false end
		local vs = camera.ViewportSize
		return io.Position.X > vs.X - 340 and io.Position.Y > vs.Y * 0.38
	end
	Wg.leftZone.InputBegan:Connect(function(io)
		if steerDrag or not isPress(io) then return end
		steerDrag = io
		steerOrigin = Vector2.new(io.Position.X, io.Position.Y)
		Wg.steerStick.root.Visible = true
		jump(Wg.steerStick, io.Position)
		drive(Wg.steerStick, io, steerOrigin, "steer")
	end)
	Wg.rightZone.InputBegan:Connect(function(io)
		if not isPress(io) then return end
		if Wg.tankAim and not gasDrag then
			gasDrag = io
			gasOrigin = Vector2.new(io.Position.X, io.Position.Y)
			Wg.gasStick.root.Visible = true
			jump(Wg.gasStick, io.Position)
			drive(Wg.gasStick, io, gasOrigin, "gas")
			return
		end
		if throttleCorner(io) and not gasDrag then
			gasDrag = io
			gasOrigin = Vector2.new(io.Position.X, io.Position.Y)
			Wg.gasStick.root.Visible = true
			jump(Wg.gasStick, io.Position)
			drive(Wg.gasStick, io, gasOrigin, "gas")
			return
		end
		if not Wg.camTouch then
			Wg.camTouch = io
			camLast = Vector2.new(io.Position.X, io.Position.Y)
		end
	end)
	UserInputService.InputChanged:Connect(function(io)
		if sameMove(steerDrag, io) then
			drive(Wg.steerStick, io, steerOrigin, "steer")
		elseif sameMove(gasDrag, io) then
			drive(Wg.gasStick, io, gasOrigin, "gas")
		elseif Wg.camTouch and (io == Wg.camTouch or (Wg.camTouch.UserInputType == Enum.UserInputType.MouseButton1 and io.UserInputType == Enum.UserInputType.MouseMovement)) and camLast then
			local nx, ny = io.Position.X, io.Position.Y
			if io.UserInputType == Enum.UserInputType.MouseMovement then
				nx, ny = camLast.X + io.Delta.X, camLast.Y + io.Delta.Y
			end
			Wg.lookDX = (Wg.lookDX or 0) + (nx - camLast.X)
			Wg.lookDY = (Wg.lookDY or 0) + (ny - camLast.Y)
			camLast = Vector2.new(nx, ny)
		end
	end)
	UserInputService.InputEnded:Connect(function(io)
		if steerDrag and (io == steerDrag or io.UserInputType == Enum.UserInputType.MouseButton1) then
			steerDrag = nil
			releaseStick(Wg.steerStick, "steer")
		end
		if gasDrag and (io == gasDrag or io.UserInputType == Enum.UserInputType.MouseButton1) then
			gasDrag = nil
			releaseStick(Wg.gasStick, "gas")
		end
		if Wg.camTouch and (io == Wg.camTouch or io.UserInputType == Enum.UserInputType.MouseButton1) then
			Wg.camTouch = nil
			camLast = nil
		end
	end)
end
buildTouchSticks()

local uiMode = "foot" -- foot | plane | car
local function applyControlMode(mode)
	uiMode = mode
	Wg.airShort = false
	local touch = UserInputService.TouchEnabled
	local isPlane = mode == "plane"
	-- с геймпада экранный штурвал/газ дублируют стики — прячем
	local gamepad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
		or (UserInputService.GamepadEnabled and not touch and not UserInputService.KeyboardEnabled)
	Wg.yoke.Visible = isPlane and not gamepad
	Wg.thrPanel.Visible = isPlane and not gamepad
	Wg.thrUpBtn.Visible = not isPlane
	Wg.thrDownBtn.Visible = not isPlane
	for _, b in ipairs({ Wg.gunBtn, Wg.bombBtn, Wg.nukeBtn }) do
		b.Parent = isPlane and Wg.weapRow or Wg.leftPad
	end
	if mode == "foot" then
		Wg.leftPad.Visible = false
		Wg.rightPad.Visible = false
		Wg.callCard.Visible = Wg.cardOn()
		hud.Visible = false
	elseif isPlane then
		Wg.callCard.Visible = false
		hud.Visible = true
		Wg.leftPad.Visible = false
		Wg.rightPad.Visible = not gamepad
		Wg.takeoffBtn.Visible = false
		Wg.reverseBtn.Visible = false
		Wg.lightsBtn.Visible = false
		Wg.autoBtn.Visible, Wg.landBtn.Visible, Wg.gearBtn.Visible = true, true, true
		Wg.gearBtn.Position, Wg.gearBtn.Size = UDim2.new(0, 140, 0, 100), UDim2.new(0, 130, 0, 70)
		Wg.camBtn.Position, Wg.camBtn.Size = UDim2.new(0, 140, 0, 180), UDim2.new(0, 130, 0, 70)
		Wg.autoBtn.Position, Wg.autoBtn.Size = UDim2.new(0, 0, 0, 100), UDim2.new(0, 130, 0, 70)
		Wg.landBtn.Position, Wg.landBtn.Size = UDim2.new(0, 0, 0, 180), UDim2.new(0, 130, 0, 70)
		Wg.autoBtn.TextSize, Wg.landBtn.TextSize, Wg.gearBtn.TextSize = 13, 12, 14
		Wg.autoBtn.TextWrapped, Wg.landBtn.TextWrapped, Wg.gearBtn.TextWrapped = false, false, false
		Wg.camBtn.TextWrapped, Wg.exitBtn.TextWrapped = false, false
		Wg.exitBtn.Text = "ВЫЙТИ ИЗ САМОЛЁТА"
		Wg.exitBtn.Visible = true
		Wg.exitBtn.Position = UDim2.new(0, 0, 0, 266)
		Wg.gunBtn.Position, Wg.gunBtn.Size = UDim2.new(0, 0, 0, 0), UDim2.new(0, 150, 0, 40)
		Wg.bombBtn.Position, Wg.bombBtn.Size = UDim2.new(0, 158, 0, 0), UDim2.new(0, 80, 0, 40)
		Wg.nukeBtn.Position, Wg.nukeBtn.Size = UDim2.new(0, 246, 0, 0), UDim2.new(0, 80, 0, 40)
	else -- car
		Wg.gearBtn.Position, Wg.gearBtn.Size = UDim2.new(0, 184, 0, 50), UDim2.new(0, 86, 0, 58)
		Wg.autoBtn.Position, Wg.autoBtn.Size = UDim2.new(0, 0, 0, 50), UDim2.new(0, 84, 0, 58)
		Wg.landBtn.Position, Wg.landBtn.Size = UDim2.new(0, 92, 0, 50), UDim2.new(0, 84, 0, 58)
		Wg.gunBtn.Position, Wg.gunBtn.Size = UDim2.new(0, 0, 0, 0), UDim2.new(0, 148, 0, 40)
		Wg.bombBtn.Position, Wg.bombBtn.Size = UDim2.new(0, 0, 0, -48), UDim2.new(0, 70, 0, 40)
		Wg.nukeBtn.Position, Wg.nukeBtn.Size = UDim2.new(0, 78, 0, -48), UDim2.new(0, 70, 0, 40)
		Wg.callCard.Visible = false
		hud.Visible = true
		Wg.leftPad.Visible = touch and not gamepad
		Wg.rightPad.Visible = not gamepad
		Wg.takeoffBtn.Visible = false
		Wg.autoBtn.Visible, Wg.landBtn.Visible, Wg.gearBtn.Visible = false, false, false
		Wg.reverseBtn.Visible = false
		Wg.lightsBtn.Visible = true
		Wg.thrUpBtn.Text = "ГАЗ"
		Wg.thrUpBtn.Size = UDim2.new(0, 270, 0, 78)
		Wg.thrUpBtn.Position = UDim2.new(0, 0, 0, 50)
		Wg.thrDownBtn.Text = "ТОРМОЗ / НАЗАД"
		Wg.thrDownBtn.Size = UDim2.new(0, 270, 0, 70)
		Wg.thrDownBtn.Position = UDim2.new(0, 0, 0, 138)
		Wg.lightsBtn.Position = UDim2.new(0, 0, 0, 220)
		Wg.camBtn.Position = UDim2.new(0, 140, 0, 220)
		Wg.camBtn.Size = UDim2.new(0, 130, 0, 42)
		Wg.lightsBtn.Size = UDim2.new(0, 130, 0, 42)
		Wg.exitBtn.Text = "ВЫЙТИ ИЗ АВТО"
		Wg.exitBtn.Visible = true
		Wg.exitBtn.Position = UDim2.new(0, 0, 0, 272)
		Wg.upBtn.Visible, Wg.downBtn.Visible = false, false
	end
	Wg.uiMode = mode
	local sticks = touch and mode ~= "foot" and not gamepad and Wg.steerStick ~= nil
	if Wg.steerStick then
		Wg.steerStick.root.Visible = sticks
		Wg.gasStick.root.Visible = sticks and isPlane
	end
	if Wg.leftZone then
		Wg.leftZone.Visible = sticks
		Wg.rightZone.Visible = sticks
	end
	if not sticks then
		Wg.rightPad.AnchorPoint = Vector2.new(1, 1)
		if Wg.iconUI and Wg.clearVehPics then
			Wg.iconUI = false
			Wg.clearVehPics()
		end
	end
	if sticks then
		Wg.yoke.Visible = false
		Wg.thrPanel.Visible = false
		Wg.leftPad.Visible = false
		Wg.dpad.Visible = false
		Wg.thrUpBtn.Visible = false
		Wg.thrDownBtn.Visible = false
		Wg.takeoffBtn.Visible = false
		Wg.rightPad.Visible = true
		-- кнопки полёта ниже «Ангар» / «Ещё», в два ряда, подписи целиком
		local phoneNow = touch and (camera.ViewportSize.X < 700 or camera.ViewportSize.Y < 520)
		if Wg.padScale then Wg.padScale.Scale = 1 end
		local insetTL, insetBR = game:GetService("GuiService"):GetGuiInset()
		local safeR = math.max(16, (insetBR and insetBR.X or 0) + 12)
		local safeT = math.max(76, (insetTL and insetTL.Y or 0) + 56)
		Wg.rightPad.AnchorPoint = Vector2.new(1, 0)
		Wg.rightPad.Position = UDim2.new(1, -safeR, 0, safeT)
		Wg.rightPad.ZIndex = 60
		Wg.iconUI = true
		Wg.airShort = phoneNow
		local bw = phoneNow and 64 or 72
		local gap = 8
		local function placeBtn(b, text, x, y, w, h, size)
			b.Text = ""
			b.TextSize = size
			b.TextWrapped = false
			b.Size = UDim2.fromOffset(w, h)
			b.Position = UDim2.fromOffset(x, y)
			b.ZIndex = 61
			b.Visible = true
		end
		if isPlane then
			Wg.lightsBtn.Visible = false
			if Wg.nitroBtn then Wg.nitroBtn.Visible = false end
			local mine = flightsFolder and flightsFolder:FindFirstChild(player.Name)
			local showGear = not mine or mine:GetAttribute("Gear") ~= "NONE"
			local row = { { Wg.autoBtn, "takeoff", "Взлёт" }, { Wg.landBtn, "land", "Посадка" } }
			if showGear then table.insert(row, { Wg.gearBtn, "gear", "Шасси" }) else Wg.gearBtn.Visible = false end
			table.insert(row, { Wg.camBtn, "cam", "Камера" })
			table.insert(row, { Wg.exitBtn, "exit", "Выйти" })
			local n = #row
			local total = n * bw + (n - 1) * gap
			local maxW = math.max(bw, camera.ViewportSize.X - safeR - 16)
			if total > maxW then
				bw = math.max(56, math.floor((maxW - (n - 1) * gap) / n))
				total = n * bw + (n - 1) * gap
			end
			Wg.rightPad.Size = UDim2.fromOffset(total, bw)
			for i, item in ipairs(row) do
				placeBtn(item[1], "", (i - 1) * (bw + gap), 0, bw, bw, 12)
				dressVeh(item[1], item[2], item[3])
			end
			Wg.steerStick.cap.Text = "НОС И КРЕН"
			Wg.steerStick.top.Text = "НОС ВНИЗ"
			Wg.steerStick.mid.Text = ""
			Wg.steerStick.bot.Text = "НОС ВВЕРХ"
			Wg.gasStick.cap.Text = "СКОРОСТЬ"
			Wg.gasStick.top.Text = "БОЛЬШЕ"
			Wg.gasStick.mid.Text = ""
			Wg.gasStick.bot.Text = "МЕНЬШЕ"
			for _, b in ipairs({ Wg.gunBtn, Wg.bombBtn, Wg.nukeBtn }) do
				b.Parent = flightUI
				b.ZIndex = 61
			end
			Wg.gunBtn.Position, Wg.gunBtn.Size = UDim2.new(0, 16, 0, 176), UDim2.fromOffset(120, 40)
			Wg.bombBtn.Position, Wg.bombBtn.Size = UDim2.new(0, 142, 0, 176), UDim2.fromOffset(70, 40)
			Wg.nukeBtn.Position, Wg.nukeBtn.Size = UDim2.new(0, 218, 0, 176), UDim2.fromOffset(70, 40)
		else
			Wg.autoBtn.Visible, Wg.landBtn.Visible, Wg.gearBtn.Visible = false, false, false
			Wg.lightsBtn.Visible = true
			local row = { { Wg.camBtn, "cam", "Камера" }, { Wg.exitBtn, "exit", "Выйти" }, { Wg.lightsBtn, "siren", "Мигалка" } }
			if Wg.nitroBtn then
				Wg.nitroBtn.Parent = Wg.rightPad
				Wg.nitroBtn.AnchorPoint = Vector2.new(0, 0)
				table.insert(row, { Wg.nitroBtn, "nitro", "Нитро" })
			end
			local n = #row
			local total = n * bw + (n - 1) * gap
			local maxW = math.max(bw, camera.ViewportSize.X - safeR - 16)
			if total > maxW then
				bw = math.max(56, math.floor((maxW - (n - 1) * gap) / n))
				total = n * bw + (n - 1) * gap
			end
			Wg.rightPad.Size = UDim2.fromOffset(total, bw)
			for i, item in ipairs(row) do
				placeBtn(item[1], "", (i - 1) * (bw + gap), 0, bw, bw, 12)
				dressVeh(item[1], item[2], item[3])
			end
			Wg.steerStick.cap.Text = "ГАЗ И РУЛЬ"
			Wg.steerStick.top.Text = "ГАЗ"
			Wg.steerStick.mid.Text = ""
			Wg.steerStick.bot.Text = "ТОРМОЗ"
			Wg.lightsBtn.ZIndex = 61
		end
	end
end

local held = {}
local function bindHold(btn, name)
	local function isPress(io)
		return io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1
	end
	btn.InputBegan:Connect(function(io) if isPress(io) then held[name] = true end end)
	btn.InputEnded:Connect(function(io) if isPress(io) then held[name] = false end end)
	btn.MouseLeave:Connect(function() held[name] = false end)
end
bindHold(Wg.upBtn, "up")
bindHold(Wg.downBtn, "down")
bindHold(Wg.turnLeftBtn, "left")
bindHold(Wg.turnRightBtn, "right")
bindHold(Wg.thrUpBtn, "thrUp")
bindHold(Wg.thrDownBtn, "thrDown")
bindHold(Wg.takeoffBtn, "takeoff")
bindHold(Wg.gunBtn, "gun")
bindHold(Wg.pitchUpBtn, "up")
bindHold(Wg.pitchDownBtn, "down")
bindHold(Wg.rollLeftBtn, "left")
bindHold(Wg.rollRightBtn, "right")
local auto = false
local autoLand = false
local gearReqT = 0
local gunTimer = 0
Wg.autoBtn.MouseButton1Click:Connect(function() auto = not auto autoLand = false end)
Wg.landBtn.MouseButton1Click:Connect(function() autoLand = not autoLand auto = false end)
Wg.bombBtn.MouseButton1Click:Connect(function() if HangarEvent then HangarEvent:FireServer("weapon", "bomb") end end)
Wg.nukeBtn.MouseButton1Click:Connect(function() if HangarEvent then HangarEvent:FireServer("weapon", "nuke") end end)
Wg.reverseBtn.MouseButton1Click:Connect(function()
	Wg.thrSet = 0
	toast("Реверс / газ сброшен")
end)
Wg.lightsBtn.MouseButton1Click:Connect(function()
	if HangarEvent then HangarEvent:FireServer("lights") end
end)
Wg.callBtn.MouseButton1Click:Connect(function()
	if hangarOpen and Wg.flyOrBuy then
		Wg.flyOrBuy()
	elseif openHangarLater then
		openHangarLater()
	end
end)
if Wg.dropCall then
	Wg.dropCall.MouseButton1Click:Connect(function()
		player:SetAttribute("FCMenuOpen", false)
		if openHangarLater then openHangarLater() end
	end)
end

-- геймпад: левый стик = нос/поворот, правый = камера, RT/LT = газ
local stickX, stickY, lookX, lookY, trigR, trigL = 0, 0, 0, 0, 0, 0
local function pollGamepad()
	local ok, states = pcall(function()
		return UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1)
	end)
	if not ok or not states then return end
	for _, io in ipairs(states) do
		if io.KeyCode == Enum.KeyCode.Thumbstick1 then
			stickX, stickY = io.Position.X, io.Position.Y
		elseif io.KeyCode == Enum.KeyCode.Thumbstick2 then
			lookX, lookY = io.Position.X, io.Position.Y
		elseif io.KeyCode == Enum.KeyCode.ButtonR2 then
			trigR = io.Position.Z
		elseif io.KeyCode == Enum.KeyCode.ButtonL2 then
			trigL = io.Position.Z
		end
	end
end
UserInputService.InputChanged:Connect(function(io)
	if io.KeyCode == Enum.KeyCode.Thumbstick1 then
		stickX, stickY = io.Position.X, io.Position.Y
	elseif io.KeyCode == Enum.KeyCode.Thumbstick2 then
		lookX, lookY = io.Position.X, io.Position.Y
	elseif io.KeyCode == Enum.KeyCode.ButtonR2 then
		trigR = io.Position.Z
	elseif io.KeyCode == Enum.KeyCode.ButtonL2 then
		trigL = io.Position.Z
	end
end)
-- в транспорте глушим прыжок (Space); A отдельно = выйти
local ContextActionService = game:GetService("ContextActionService")
local jumpBlocked = false
local function setJumpBlock(on)
	if on == jumpBlocked then return end
	jumpBlocked = on
	if on then
		ContextActionService:BindActionAtPriority("FCNoJump", function()
			return Enum.ContextActionResult.Sink
		end, false, 4000, Enum.PlayerActions.CharacterJump, Enum.KeyCode.Space)
	else
		pcall(function() ContextActionService:UnbindAction("FCNoJump") end)
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, not on)
		if on then hum.Jump = false end
	end
end
local function seatVehicleFlags(seat)
	local car, any = false, false
	local m = seat
	while m and m ~= workspace do
		if m:IsA("Model") then any = true end
		if m:GetAttribute("FCCar") == true or m:GetAttribute("FCTank") == true
			or m:GetAttribute("FCHeli") == true or m:GetAttribute("FCBoat") == true then
			car = m:GetAttribute("FCCar") == true or m:GetAttribute("FCTank") == true
			any = true
			break
		end
		m = m.Parent
	end
	return car, any
end
UserInputService.InputBegan:Connect(function(io, processed)
	if processed then return end
	if io.KeyCode == Enum.KeyCode.ButtonX then
		-- запасной выход (A — основной)
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.SeatPart then
			setJumpBlock(false)
			hum.Sit = false
		end
	elseif io.KeyCode == Enum.KeyCode.DPadDown then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.SeatPart then HangarEvent:FireServer("weapon", "bomb") else Wg.flipMenu() end
	elseif io.KeyCode == Enum.KeyCode.M or io.KeyCode == Enum.KeyCode.ButtonR3 then
		if Wg.cycleMusic then Wg.cycleMusic() end
	elseif io.KeyCode == Enum.KeyCode.P then
		if Wg.toggleMusicPause then Wg.toggleMusicPause() end
	elseif io.KeyCode == Enum.KeyCode.DPadUp then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.SeatPart then HangarEvent:FireServer("weapon", "nuke") end
	end
end)
-- LB (левая кнопка над курком) — мигалка в авто/танке
ContextActionService:BindActionAtPriority("FCSirenLB", function(_, state)
	if state ~= Enum.UserInputState.Begin or hangarOpen then
		return Enum.ContextActionResult.Pass
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if not (seat and HangarEvent) then return Enum.ContextActionResult.Pass end
	local car = seatVehicleFlags(seat)
	if not car then return Enum.ContextActionResult.Pass end
	HangarEvent:FireServer("lights")
	return Enum.ContextActionResult.Sink
end, false, 4000, Enum.KeyCode.ButtonL1)
-- B — шасси в самолёте (в авто мигалка уже на LB)
ContextActionService:BindActionAtPriority("FCGearB", function(_, state)
	if state ~= Enum.UserInputState.Begin or hangarOpen then
		return Enum.ContextActionResult.Pass
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if not (seat and HangarEvent) then return Enum.ContextActionResult.Pass end
	local car = seatVehicleFlags(seat)
	if car then return Enum.ContextActionResult.Pass end
	-- только что угнал самолёт и ещё по инерции жмёт B: шасси не трогаем
	if player:GetAttribute("FCStole") == true then return Enum.ContextActionResult.Sink end
	HangarEvent:FireServer("gear")
	return Enum.ContextActionResult.Sink
end, false, 4000, Enum.KeyCode.ButtonB)
-- A — выйти из любого транспорта
ContextActionService:BindActionAtPriority("FCExitA", function(_, state)
	if state ~= Enum.UserInputState.Begin or hangarOpen then
		return Enum.ContextActionResult.Pass
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not (hum and hum.SeatPart) then return Enum.ContextActionResult.Pass end
	setJumpBlock(false)
	hum.Sit = false
	return Enum.ContextActionResult.Sink
end, false, 5000, Enum.KeyCode.ButtonA)

-- планшет/телефон: экранные кнопки всегда при TouchEnabled (геймпад их не прячет)
local function isTouch() return UserInputService.TouchEnabled end
-- телефон / тач: иконки HUD всегда при TouchEnabled; isPhone — компактная вёрстка на узком/низком экране
local function isPhone() return isTouch() and (camera.ViewportSize.X < 700 or camera.ViewportSize.Y < 520) end
local function isTouchIcon() return false end -- подписи Карта/Такси/Ангар/Ещё, без кружков T / …
local function isPadUI()
	if UserInputService.TouchEnabled then return false end
	return string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
		or (UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled)
end

-- отключаем стандартный джойстик Roblox, пока сидим пилотом (иначе дубль со стиками слева)
local playerControls = nil
task.spawn(function()
	local ok, mod = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
	end)
	if ok and mod and mod.GetControls then
		playerControls = mod:GetControls()
	end
end)
local controlsDisabled = false
local function setPlayerControls(on)
	local wantOff = not on
	if wantOff == controlsDisabled then return end
	controlsDisabled = wantOff
	pcall(function()
		if playerControls then
			if wantOff then playerControls:Disable() else playerControls:Enable() end
		end
	end)
	local pg = player:FindFirstChild("PlayerGui")
	local tg = pg and pg:FindFirstChild("TouchGui")
	if tg then tg.Enabled = on end
end
layoutFlightPanels = function()
	local touch = isTouch()
	local phone = isPhone()
	local pad = isPadUI()
	local leftY = (touch or phone) and 58 or 56 -- ниже системных кнопок Roblox слева
	wallet.Position = UDim2.new(0, 12, 0, leftY)
	wallet.Size = UDim2.new(0, touch and 132 or (phone and 140 or 170), 0, touch and 36 or (phone and 40 or 46))
	wallet.BackgroundTransparency = touch and 0.25 or 0.9
	leftY += (touch and 36 or (phone and 40 or 46)) + 8
	if touch then leftY += 30 end -- место под чип сытости
	-- миссия: на тач/геймпаде слева под кошельком; на ПК справа
	local missionLeft = touch or pad
	if mission.Visible and missionLeft then
		mission.Size = UDim2.new(0, phone and 168 or 260, 0, 0)
		mission.Position = UDim2.new(0, 10, 0, leftY)
		missionScale.Scale = phone and 0.58 or 0.92
		mission.BackgroundTransparency = phone and 0.92 or 0.88
		-- AbsoluteSize может быть 0 в первый кадр — запас по высоте
		local mh = math.max(mission.AbsoluteSize.Y, 90) * missionScale.Scale
		leftY += mh + 8
	elseif not missionLeft then
		mission.Position = UDim2.new(1, -310, 0, 92)
		mission.Size = UDim2.new(0, 300, 0, 0)
		missionScale.Scale = 1
	end
	msgBox.Size = UDim2.new(0, phone and 220 or 300, 0, 0)
	msgBox.Position = UDim2.new(0, 10, 0, leftY)
	if Wg.musicBtn then
		-- рядом с ТОП, не над дорогой и приборами
		Wg.musicBtn.Size = UDim2.fromOffset(phone and 96 or 110, phone and 30 or 44)
		Wg.musicBtn.Position = UDim2.new(1, phone and -430 or -520, 0, phone and 40 or 44)
		Wg.musicBtn.TextSize = phone and 13 or 15
	end
	if Wg.pauseBtn then
		Wg.pauseBtn.Size = UDim2.fromOffset(phone and 84 or 100, phone and 30 or 44)
		Wg.pauseBtn.Position = UDim2.new(1, phone and -522 or -636, 0, phone and 40 or 44)
		Wg.pauseBtn.TextSize = phone and 13 or 15
	end
	-- топ не перекрывает центр
	topPanel.Name = "TopPanel"
	mission.Name = "Mission"
	topPanel.Position = UDim2.new(1, phone and -240 or -310, 0, phone and 78 or 88)
	topPanel.Size = UDim2.new(0, phone and 230 or 300, 0, 0)
	-- подсказка ниже HUD, не поверх топа
	if topPanel.Visible then
		coach.Visible = false
	end
	coach.Size = UDim2.new(0, 480, 0, 92) -- на телефоне та же ширина, но мельче: текст влезает в две строки
	coach.AnchorPoint = Vector2.new(0.5, 0)
	-- сверху вниз: скорость, прочность корпуса, подсказка — ничего не накрывает друг друга
	Wg.hullBox.Position = UDim2.new(0.5, 0, 0, phone and 76 or 110)
	coach.Position = UDim2.new(0.5, 0, 0, phone and 104 or 144)
	if Wg.landPanel and not touch then Wg.landPanel.Position = UDim2.new(0.5, -210, 0, phone and 108 or 144) end
	coachScale.Scale = phone and 0.6 or 1
	-- приборы: на сенсорном экране компактно под рядом кнопок, только скорость, высота, газ и шасси
	for _, l in ipairs({ Wg.pitchL, Wg.vsL, Wg.stateL }) do l.Parent.Visible = not (phone or touch) end
	hud.Position = UDim2.new(0.5, 0, 0, touch and 64 or 44)
	hudScale.Scale = (phone or touch) and 0.7 or math.clamp((camera.ViewportSize.X - 520) / 780, 0.5, 1)
	if Wg.landPanel and touch then
		Wg.landPanel.AnchorPoint = Vector2.new(0.5, 1)
		Wg.landPanel.Size = UDim2.new(0, 300, 0, 0)
		Wg.landPanel.Position = UDim2.new(0.5, 0, 1, -12)
		Wg.landPanel.BackgroundTransparency = 0.2
	elseif Wg.landPanel then
		Wg.landPanel.AnchorPoint = Vector2.new(0, 0)
	end
	walletScale.Scale = phone and 0.85 or 1
end
local function layoutPilotUI()
	local touch = isTouch()
	local phone = isPhone()
	layoutFlightPanels()
	topBtn.Size = UDim2.new(0, 72, 0, 36)
	topBtn.Position = UDim2.new(1, -400, 0, 18)
	topBtn.TextSize = 13
	if touch then
		menuBtn.Size = UDim2.fromOffset(64, 48)
		menuBtn.Position = UDim2.new(1, -80, 0, 10)
		menuBtn.TextSize = 12
		Wg.moreBtn.Size, Wg.moreBtn.Position, Wg.moreBtn.TextSize = UDim2.fromOffset(64, 48), UDim2.new(1, -12, 0, 10), 12
	else
		menuBtn.Size = UDim2.new(0, 72, 0, 56)
		menuBtn.Position = UDim2.new(1, -160, 0, 8)
		menuBtn.TextSize = 13
		Wg.moreBtn.Size, Wg.moreBtn.Position, Wg.moreBtn.TextSize = UDim2.new(0, 72, 0, 56), UDim2.new(1, -84, 0, 8), 13
	end
	toggle.Size = UDim2.new(0, 72, 0, 36)
	toggle.Position = UDim2.new(1, -400, 0, 70)
	toggle.TextSize = 13
	hudIcon(menuBtn, "hangar", false, "Ангар")
	hudIcon(Wg.moreBtn, "more", false, "Ещё")
	if Wg.moreDrop then
		Wg.moreDrop.Position = UDim2.new(1, touch and -200 or -180, 0, touch and 64 or 70)
		Wg.moreDrop.Visible = Wg.menuOpen() and not hangarOpen
	end
	Wg.moreBtn.BackgroundColor3 = Wg.menuOpen() and Color3.fromRGB(230, 170, 40) or Color3.fromRGB(22, 26, 34)
	Wg.moreBtn.TextColor3 = Wg.menuOpen() and Color3.fromRGB(20, 20, 20) or C.white
	if refreshHangarGate then refreshHangarGate() end
	-- позиции панелей; видимость кнопок — applyControlMode
	Wg.leftPad.Position = UDim2.new(0, 12, 1, phone and -20 or -28)
	Wg.leftPad.Size = UDim2.new(0, phone and 140 or 160, 0, phone and 200 or 220)
	Wg.rightPad.Position = UDim2.new(1, -12, 1, phone and -16 or -20)
	Wg.rightPad.Size = UDim2.new(0, 280, 0, 330)
	Wg.callCard.Size = UDim2.new(0, phone and 300 or 340, 0, phone and 110 or 120)
	local vp = camera.ViewportSize
	local s = math.clamp(math.min(vp.X / 1150, vp.Y / 720), 0.55, 1)
	Wg.yokeScale.Scale = s * 0.7
	Wg.thrScale.Scale = s * 0.7
	Wg.padScale = Wg.padScale or make("UIScale", {}, Wg.rightPad)
	Wg.padScale.Scale = s
	controls.AnchorPoint = Vector2.new(0, 1)
	controls.Position = UDim2.new(0, 10, 1, -math.floor(250 * s * 0.7 + 70))
	-- экранные стики: на телефоне на треть меньше и ближе к углам
	if Wg.steerStick then
		local k = phone and 0.52 or 1
		Wg.stickRadius = 120 * k
		Wg.steerStick.scale.Scale, Wg.gasStick.scale.Scale = k, k
		Wg.steerStick.home = phone and UDim2.new(0, 92, 1, -82) or UDim2.new(0, 180, 1, -200)
		Wg.gasStick.home = phone and UDim2.new(1, -92, 1, -82) or UDim2.new(1, -180, 1, -200)
		Wg.steerStick.root.Position, Wg.gasStick.root.Position = Wg.steerStick.home, Wg.gasStick.home
	end
	Wg.armedHint = nil
	if isPadUI() then
		setControlRows(PAD_ROWS)
		Wg.controlsTitle.Text = "ГЕЙМПАД"
	elseif not touch then
		setControlRows(PC_ROWS)
		Wg.controlsTitle.Text = "УПРАВЛЕНИЕ"
	end
	applyControlMode(uiMode)
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(layoutPilotUI)
UserInputService.LastInputTypeChanged:Connect(layoutPilotUI)
mission:GetPropertyChangedSignal("Visible"):Connect(function() layoutFlightPanels() end)
mission:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if mission.Visible then layoutFlightPanels() end
end)
msgBox:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutFlightPanels)
task.defer(layoutPilotUI)

---------------------------------------------------------------- АНГАР
local names = {}
local sel = 1
local livery = 1
local preview = nil
local previewAngle = 0

-- детали витрины лежат внутри модели здания ангара — ищем вглубь
local function findDeep(name)
	local o = workspace:FindFirstChild(name, true)
	local t0 = os.clock()
	while not o do
		if os.clock() - t0 > 5 then warn("FlyCrash: жду деталь " .. name) t0 = os.clock() end
		task.wait(0.3)
		o = workspace:FindFirstChild(name, true)
	end
	return o
end
local displayPart = findDeep("HangarDisplay")
local camPart = findDeep("HangarCamera")
do
	local lamps = Instance.new("Folder")
	lamps.Name = "HangarLights"
	lamps.Parent = workspace
	local function lamp(offset, bright, range)
		local p = Instance.new("Part")
		p.Name = "HangarLamp"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Size = Vector3.new(1, 1, 1)
		p.CFrame = displayPart.CFrame * CFrame.new(offset)
		local light = Instance.new("PointLight")
		light.Brightness = bright
		light.Range = range
		light.Shadows = false
		light.Color = Color3.fromRGB(255, 246, 228)
		light.Parent = p
		p.Parent = lamps
	end
	lamp(Vector3.new(0, 14, 0), 0.85, 48)
	lamp(Vector3.new(-22, 10, 18), 0.5, 36)
	lamp(Vector3.new(22, 10, -18), 0.5, 36)
	lamp(Vector3.new(0, 8, 26), 0.35, 28)
	lamp(Vector3.new(0, 8, -26), 0.35, 28)
end

-- заголовок
Wg.hangarTitle = label(hangarUI, { Position = UDim2.new(0, 72, 0, 16), Size = UDim2.new(0, 180, 0, 36), Font = Enum.Font.GothamBlack, TextSize = 28, TextXAlignment = Enum.TextXAlignment.Left, Text = "АНГАР" })
Wg.countL = label(hangarUI, { Position = UDim2.new(0, 24, 0, 78), Size = UDim2.new(0, 220, 0, 18), Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Left })
-- вкладки: самолёты и машины отдельно (Q/E или LB/RB)
Wg.hangarTab = "plane"
Wg.tabPlane = make("TextButton", { Position = UDim2.new(0.5, -168, 0, 16), Size = UDim2.new(0, 160, 0, 38), Font = Enum.Font.GothamBold, TextSize = 16, Text = "Авиация", AutoButtonColor = true, ZIndex = 25, Selectable = true }, hangarUI)
Wg.tabCar = make("TextButton", { Position = UDim2.new(0.5, 8, 0, 16), Size = UDim2.new(0, 140, 0, 38), Font = Enum.Font.GothamBold, TextSize = 16, Text = "Авто", AutoButtonColor = true, ZIndex = 25, Selectable = true }, hangarUI)
Wg.tabPlane.NextSelectionRight = Wg.tabCar
Wg.tabCar.NextSelectionLeft = Wg.tabPlane
corner(Wg.tabPlane, 6)
corner(Wg.tabCar, 6)
Wg.paintTabs = function()
	for _, pair in ipairs({ { Wg.tabPlane, "plane" }, { Wg.tabCar, "car" } }) do
		local on = Wg.hangarTab == pair[2]
		pair[1].BackgroundColor3 = on and Color3.fromRGB(255, 168, 32) or Color3.fromRGB(28, 32, 40)
		pair[1].TextColor3 = on and Color3.fromRGB(20, 20, 20) or C.text
	end
end
Wg.paintTabs()

-- паспорт самолёта слева
local info = make("Frame", {
	Position = UDim2.new(0, 24, 0, 64), Size = UDim2.new(0, 240, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.18, BorderSizePixel = 0,
}, hangarUI)
Wg.hangarInfo = info
corner(info, 8)
make("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16), PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 14) }, info)
make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, info)
Wg.catL = label(info, { Size = UDim2.new(1, 0, 0, 14), TextSize = 11, Font = Enum.Font.GothamBold, TextColor3 = C.dim, LayoutOrder = 1 })
Wg.nameL = label(info, { Size = UDim2.new(1, 0, 0, 32), TextSize = 28, Font = Enum.Font.GothamBlack, LayoutOrder = 2, TextTruncate = Enum.TextTruncate.AtEnd })
Wg.descL = label(info, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextSize = 13, TextColor3 = C.dim, TextWrapped = true, LayoutOrder = 3, Font = Enum.Font.Gotham })
local statBars = {}
local function statRow(title, order)
	local r = make("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, LayoutOrder = order }, info)
	local tl = label(r, { Size = UDim2.new(0.6, 0, 0, 14), TextSize = 11, Font = Enum.Font.GothamBold, TextColor3 = C.dim, Text = title })
	local v = label(r, { Position = UDim2.new(0.6, 0, 0, 0), Size = UDim2.new(0.4, 0, 0, 14), TextSize = 12, Font = Enum.Font.Code, TextXAlignment = Enum.TextXAlignment.Right })
	local bg = make("Frame", { Position = UDim2.new(0, 0, 0, 20), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = C.line, BorderSizePixel = 0 }, r)
	local fill = make("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = C.text, BorderSizePixel = 0 }, bg)
	statBars[title] = { v = v, fill = fill, t = tl }
end
statRow("МАКС. СКОРОСТЬ", 4)
statRow("РАЗМАХ КРЫЛА", 5)
statRow("ДЛИНА", 6)
statRow("ВЫСОТА", 7)
local bottomRow = make("Frame", { Size = UDim2.new(1, 0, 0, 36), BackgroundTransparency = 1, LayoutOrder = 8 }, info)
label(bottomRow, { Size = UDim2.new(0.5, 0, 0, 14), TextSize = 11, Font = Enum.Font.GothamBold, TextColor3 = C.dim, Text = "ДВИГАТЕЛИ" })
Wg.engL = label(bottomRow, { Position = UDim2.new(0, 0, 0, 16), Size = UDim2.new(0.5, 0, 0, 18), TextSize = 13, Font = Enum.Font.GothamBold })
Wg.yearT = label(bottomRow, { Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.new(0.5, 0, 0, 14), TextSize = 11, Font = Enum.Font.GothamBold, TextColor3 = C.dim, Text = "ПЕРВЫЙ ПОЛЁТ" })
Wg.yearL = label(bottomRow, { Position = UDim2.new(0.5, 0, 0, 16), Size = UDim2.new(0.5, 0, 0, 18), TextSize = 13, Font = Enum.Font.GothamBold })

local function setBar(title, text, frac)
	statBars[title].v.Text = text
	statBars[title].fill.Size = UDim2.new(math.clamp(frac, 0.02, 1), 0, 1, 0)
end

-- стрелки
local function arrow(text, xScale, xOff)
	local b = make("TextButton", {
		Text = text, Size = UDim2.new(0, 56, 0, 56), Position = UDim2.new(xScale, xOff, 0.42, 0),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.1, TextColor3 = C.text, Font = Enum.Font.GothamBlack, TextSize = 26,
	}, hangarUI)
	corner(b, 28)
	return b
end
Wg.leftBtn = arrow("<", 0, 18)
Wg.rightBtn = arrow(">", 1, -74)
Wg.leftBtn.Visible = false
Wg.rightBtn.Visible = false

-- ливреи
local liveryBox = make("Frame", {
	Size = UDim2.new(0, 680, 0, 92), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -168),
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.12, BorderSizePixel = 0, Visible = false,
}, hangarUI)
Wg.liveryBox = liveryBox
corner(liveryBox, 8)
Wg.liveryTitle = label(liveryBox, { Position = UDim2.new(0, 12, 0, 6), Size = UDim2.new(1, -24, 0, 16), TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = C.dim })
Wg.liveryRow = make("Frame", { Position = UDim2.new(0, 10, 0, 26), Size = UDim2.new(1, -20, 0, 58), BackgroundTransparency = 1 }, liveryBox)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, Wg.liveryRow)
local liveryButtons = {}

-- лента самолётов
local strip = make("ScrollingFrame", {
	Size = UDim2.new(1, -48, 0, 128), Position = UDim2.new(0, 24, 1, -144),
	BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
	CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X,
}, hangarUI)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, strip)
local cards = {}

-- деньги + кнопка ЛЕТЕТЬ: слева, выше кнопки прыжка. Ручка ⋮⋮ двигает всю стопку.
Wg.flyDock = make("Frame", {
	BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -16, 0, 12), Size = UDim2.fromOffset(280, 56), ZIndex = 20,
}, hangarUI)
Wg.flyGrip = make("TextButton", {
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

Wg.codesPanel = make("Frame", {
	Visible = false, Size = UDim2.new(0, 380, 0, 170), Position = UDim2.new(0.5, -190, 0.5, -85),
	BackgroundColor3 = C.bg, BorderSizePixel = 0, ZIndex = 30,
}, hangarUI)
corner(Wg.codesPanel, 10)
stroke(Wg.codesPanel, C.yellow, 2)
label(Wg.codesPanel, { Position = UDim2.new(0, 16, 0, 12), Size = UDim2.new(1, -32, 0, 24), Font = Enum.Font.GothamBlack, TextSize = 20, Text = "ПРОМОКОД", ZIndex = 31 })
Wg.codeBox = make("TextBox", {
	Position = UDim2.new(0, 16, 0, 48), Size = UDim2.new(1, -32, 0, 44), BackgroundColor3 = C.panel,
	TextColor3 = C.text, PlaceholderText = "Введи код, например 666", PlaceholderColor3 = C.dim,
	Font = Enum.Font.GothamBold, TextSize = 20, Text = "", ClearTextOnFocus = false, ZIndex = 31,
}, Wg.codesPanel)
corner(Wg.codeBox, 6)
Wg.redeemBtn = make("TextButton", {
	Position = UDim2.new(0, 16, 1, -60), Size = UDim2.new(0.6, -20, 0, 44), BackgroundColor3 = C.yellow,
	TextColor3 = C.bg, Font = Enum.Font.GothamBlack, TextSize = 16, Text = "АКТИВИРОВАТЬ", ZIndex = 31,
}, Wg.codesPanel)
corner(Wg.redeemBtn, 6)
Wg.codesClose = make("TextButton", {
	Position = UDim2.new(0.6, 4, 1, -60), Size = UDim2.new(0.4, -20, 0, 44), BackgroundColor3 = C.panel,
	TextColor3 = C.text, Font = Enum.Font.GothamBold, TextSize = 15, Text = "ЗАКРЫТЬ", ZIndex = 31,
}, Wg.codesPanel)
corner(Wg.codesClose, 6)
local function redeem()
	if Wg.codeBox.Text ~= "" then
		HangarEvent:FireServer("code", Wg.codeBox.Text)
		Wg.codeBox.Text = ""
		Wg.codesPanel.Visible = false
	end
end
Wg.codesBtn.MouseButton1Click:Connect(function()
	Wg.codesPanel.Visible = not Wg.codesPanel.Visible
	if Wg.codesPanel.Visible then Wg.codeBox:CaptureFocus() end
end)
Wg.redeemBtn.MouseButton1Click:Connect(redeem)
Wg.codesClose.MouseButton1Click:Connect(function() Wg.codesPanel.Visible = false end)
Wg.codeBox.FocusLost:Connect(function(enter) if enter then redeem() end end)

Wg.closeBtn = make("TextButton", {
	Text = "<", Size = UDim2.new(0, 44, 0, 44), Position = UDim2.new(0, 16, 0, 12),
	BackgroundColor3 = C.panel, TextColor3 = C.text, Font = Enum.Font.GothamBlack, TextSize = 22,
}, hangarUI)
corner(Wg.closeBtn)

-- Телефон: ангар рисуется на «большом» холсте и целиком уменьшается одним UIScale, чтобы ничего не наезжало.
-- Длинное описание и полоски характеристик на телефоне прячем, «ЛЕТЕТЬ» — справа над лентой.
Wg.hangarScale = make("UIScale", { Scale = 1 }, hangarUI)
Wg.isPhoneNow = function()
	local vp = camera.ViewportSize
	return UserInputService.TouchEnabled and (vp.X < 700 or vp.Y < 520)
end
Wg.flyDockHome = function()
	return Vector2.new(1, 0), UDim2.new(1, -16, 0, 12)
end
Wg.layoutHangar = function()
	local vp = camera.ViewportSize
	local phone = Wg.isPhoneNow()
	local touch = UserInputService.TouchEnabled
	local k = (phone or touch) and math.clamp(math.min(vp.X / 980, vp.Y / 460), 0.55, 1) or 1
	Wg.hangarScale.Scale = k
	hangarUI.Size = UDim2.fromScale(1 / k, 1 / k)
	Wg.descL.Visible = false
	for _, b in pairs(statBars) do b.t.Parent.Visible = touch end
	if touch then
		Wg.nameL.TextTruncate = Enum.TextTruncate.None
		Wg.nameL.TextWrapped = true
		Wg.nameL.Size = UDim2.new(1, 0, 0, 52)
		Wg.nameL.TextSize = 20
		info.Position = UDim2.new(0, 16, 0, 62)
		info.Size = UDim2.new(0, 220, 0, 0)
		Wg.tabPlane.Position = UDim2.new(0.5, -156, 0, 12)
		Wg.tabCar.Position = UDim2.new(0.5, 8, 0, 12)
		strip.Size = UDim2.new(1, -32, 0, 118)
		strip.Position = UDim2.new(0, 16, 1, -128)
		Wg.flyBtn.Size = UDim2.fromOffset(196, 44)
		Wg.flyBtn.TextWrapped = true
		Wg.flyBtn.AnchorPoint = Vector2.new(1, 1)
		Wg.flyBtn.Position = UDim2.new(1, -16, 1, -136)
		Wg.flyBtn.TextSize = 16
		if Wg.paintBtn then
			Wg.paintBtn.Size = UDim2.fromOffset(120, 44)
			Wg.paintBtn.AnchorPoint = Vector2.new(1, 1)
			Wg.paintBtn.Position = UDim2.new(1, -220, 1, -136)
		end
		if Wg.liveryBox then
			Wg.liveryBox.AnchorPoint = Vector2.new(1, 1)
			Wg.liveryBox.Position = UDim2.new(1, -16, 1, -188)
		end
		Wg.flyDock.AnchorPoint = Vector2.new(1, 0)
		Wg.flyDock.Position = UDim2.new(1, -12, 0, 10)
	else
		Wg.nameL.TextTruncate = Enum.TextTruncate.AtEnd
		Wg.nameL.TextWrapped = false
		Wg.nameL.Size = UDim2.new(1, 0, 0, 32)
		Wg.nameL.TextSize = 28
		info.Position = UDim2.new(0, 24, 0, 64)
		info.Size = UDim2.new(0, 240, 0, 0)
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
	end
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(Wg.layoutHangar)
task.defer(Wg.layoutHangar)

local function curTemplate()
	return hangarRS:FindFirstChild(names[sel] or "")
end

-- Карточка и витрина не тащат весь салон: у 737 MAX больше тысячи деталей,
-- полный клон в интерфейс вешает клиент. В полёт уходит исходная модель.
local function liteClone(model, limit)
	local clone = model:Clone()
	local drop = {}
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("LuaSourceContainer") then
			table.insert(drop, d)
		end
	end
	for _, d in ipairs(drop) do d:Destroy() end
	local parts = {}
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "Root" and d.Name ~= "Core" then
			local s = d.Size
			table.insert(parts, { d = d, a = s.X * s.Y + s.Y * s.Z + s.Z * s.X })
		end
	end
	if #parts > limit then
		table.sort(parts, function(x, y) return x.a < y.a end)
		for i = 1, #parts - limit do
			if parts[i].d.Parent then parts[i].d:Destroy() end
		end
	end
	return clone
end

local function buildPreview()
	if preview then preview:Destroy() preview = nil end
	local t = curTemplate()
	if not t then return end
	preview = liteClone(t, 900)
	Shared.applyLivery(preview, livery)
	for _, d in ipairs(preview:GetDescendants()) do
		if d:IsA("BasePart") then d.CanCollide = false d.CanQuery = false end
	end
	preview.PrimaryPart = preview:FindFirstChild("Root")
	preview.Parent = workspace
end

local function refreshInfo()
	local t = curTemplate()
	if not t then return end
	local name = names[sel]
	Wg.countL.Text = ("%d из %d"):format(sel, #names)
	Wg.catL.Text = t:GetAttribute("FCCategory") or ""
	Wg.nameL.Text = name
	Wg.descL.Text = t:GetAttribute("FCDescription") or ""
	local top = t:GetAttribute("FCTopSpeed") or 0
	local span = (t:GetAttribute("FCSpan") or 0) * Shared.REAL_M
	local len = (t:GetAttribute("FCLength") or 0) * Shared.REAL_M
	local h = (t:GetAttribute("FCHeight") or 0) * Shared.REAL_M
	setBar("МАКС. СКОРОСТЬ", top .. " км/ч", top / 1200)
	setBar("РАЗМАХ КРЫЛА", ("%.1f м"):format(span), span / 70)
	local onWheels = t:GetAttribute("FCCar") == true -- у машины не крылья и не полёт
	statBars["РАЗМАХ КРЫЛА"].t.Text = onWheels and "ШИРИНА" or "РАЗМАХ КРЫЛА"
	Wg.yearT.Text = onWheels and "ГОД ВЫПУСКА" or "ПЕРВЫЙ ПОЛЁТ"
	setBar("ДЛИНА", ("%.1f м"):format(len), len / 75)
	setBar("ВЫСОТА", ("%.1f м"):format(h), h / 20)
	Wg.engL.Text = tostring(t:GetAttribute("FCEngines") or "—")
	Wg.yearL.Text = tostring(t:GetAttribute("FCFirstFlight") or "—")
	Wg.liveryTitle.Text = "ОКРАСКА   " .. Shared.LIVERIES[livery].name
	for i, b in ipairs(liveryButtons) do
		b.stroke.Color = (i == livery) and C.white or C.line
		b.stroke.Thickness = (i == livery) and 2 or 1
	end
	for i, c in ipairs(cards) do
		c.stroke.Color = (i == sel) and Color3.fromRGB(255, 168, 32) or C.line
		c.stroke.Thickness = (i == sel) and 2 or 1
		if c.baseOnly then
			c.badge.Text = "БАЗА"
			c.badge.TextColor3 = C.yellow
		else
			c.badge.Text = owned(c.name) and "ЕСТЬ" or ("$" .. (c.price or 0))
			c.badge.TextColor3 = owned(c.name) and C.green or C.yellow
		end
	end
	local price = t:GetAttribute("FCPrice") or 0
	local baseOnly = t:GetAttribute("FCBaseOnly") == true
	if baseOnly then
		Wg.flyBtn.Text = "На военной базе"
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
	end
	moneyBox.Text = "$" .. money()
end

local function select(i)
	if #names == 0 then return end
	sel = ((i - 1) % #names) + 1
	buildPreview()
	refreshInfo()
	local c = cards[sel]
	if c then
		strip.CanvasPosition = Vector2.new(math.max(0, c.frame.AbsolutePosition.X - strip.AbsolutePosition.X + strip.CanvasPosition.X - 200), 0)
	end
end

local function buildLiveries()
	for _, b in ipairs(liveryButtons) do b.frame:Destroy() end
	liveryButtons = {}
	for i, L in ipairs(Shared.LIVERIES) do
		local b = make("TextButton", { Size = UDim2.new(0, 100, 1, 0), BackgroundColor3 = C.panel, Text = "", LayoutOrder = i }, Wg.liveryRow)
		corner(b, 6)
		local s = make("UIStroke", { Color = C.line, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		local ca, cb = L.a, L.b
		if not ca then
			local t = curTemplate()
			ca = t and t:GetAttribute("FCPrimary") or C.text
			cb = t and t:GetAttribute("FCSecondary") or C.dim
		end
		local sw = make("Frame", { Position = UDim2.new(0, 8, 0, 8), Size = UDim2.new(1, -16, 0, 24), BackgroundColor3 = ca, BorderSizePixel = 0, ClipsDescendants = true }, b)
		corner(sw, 4)
		if L.tex then
			make("ImageLabel", {
				Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = L.tex,
				ScaleType = Enum.ScaleType.Crop, ZIndex = 2,
			}, sw)
		else
			make("Frame", { Position = UDim2.new(0.6, 0, 0, 0), Size = UDim2.new(0.4, 0, 1, 0), BackgroundColor3 = cb, BorderSizePixel = 0 }, sw)
		end
		local colorName = L.name
		label(b, { Position = UDim2.new(0, 6, 1, -20), Size = UDim2.new(1, -12, 0, 16), TextSize = 11, TextColor3 = C.dim, Text = colorName, TextTruncate = Enum.TextTruncate.AtEnd })
		b.MouseButton1Click:Connect(function()
			livery = i
			buildPreview()
			refreshInfo()
		end)
		table.insert(liveryButtons, { frame = b, stroke = s })
	end
end

local function nameIsCar(n, t)
	if not t then return false end
	if t:GetAttribute("FCCar") == true then return true end
	local listed = Net:GetAttribute("Cars") or ""
	return string.find("|" .. listed .. "|", "|" .. n .. "|", 1, true) ~= nil
end

local function buildCards()
	for _, c in ipairs(cards) do c.frame:Destroy() end
	cards = {}
	names = {}
	local wantCar = Wg.hangarTab == "car"
	local nPlane, nCar = 0, 0
	for _, n in ipairs(string.split(Net:GetAttribute("Planes") or "", "|")) do
		local t = n ~= "" and hangarRS:FindFirstChild(n)
		if t then
			local car = nameIsCar(n, t)
			if car then nCar += 1 else nPlane += 1 end
			if car == wantCar then table.insert(names, n) end
		end
	end
	Wg.tabPlane.Text = "Авиация  " .. nPlane
	Wg.tabCar.Text = "Авто  " .. nCar
	for i, name in ipairs(names) do
		local t = hangarRS:FindFirstChild(name)
		local b = make("TextButton", { Size = UDim2.new(0, 168, 1, -8), BackgroundColor3 = Color3.fromRGB(28, 32, 40), Text = "", LayoutOrder = i }, strip)
		corner(b, 6)
		local s = make("UIStroke", { Color = C.line, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		local vp = make("ViewportFrame", {
			Position = UDim2.new(0, 4, 0, 4), Size = UDim2.new(1, -8, 0, 66), BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(180, 180, 190), LightColor = C.white, LightDirection = Vector3.new(-1, -2, -1),
		}, b)
		local clone = liteClone(t, 40)
		clone.Parent = vp
		local cf, size = clone:GetBoundingBox()
		local cam = Instance.new("Camera")
		cam.FieldOfView = 35
		cam.Parent = vp
		vp.CurrentCamera = cam
		local dist = size.Magnitude * 1.05
		cam.CFrame = CFrame.lookAt(cf.Position + (CFrame.Angles(0, math.rad(35), 0) * Vector3.new(0, dist * 0.45, dist)), cf.Position)
		local num = label(b, { Position = UDim2.new(0, 6, 0, 6), Size = UDim2.new(0, 20, 0, 20), BackgroundTransparency = 0, BackgroundColor3 = C.text, TextColor3 = C.bg, Font = Enum.Font.GothamBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Text = tostring(i) })
		corner(num, 4)
		local badge = label(b, { Position = UDim2.new(1, -76, 0, 6), Size = UDim2.new(0, 70, 0, 20), BackgroundTransparency = 0.2, BackgroundColor3 = C.bg, Font = Enum.Font.GothamBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center })
		corner(badge, 4)
		label(b, { Position = UDim2.new(0, 8, 1, -42), Size = UDim2.new(1, -16, 0, 18), Font = Enum.Font.GothamBold, TextSize = 14, Text = name, TextTruncate = Enum.TextTruncate.AtEnd })
		local baseOnly = t:GetAttribute("FCBaseOnly") == true
		label(b, {
			Position = UDim2.new(0, 8, 1, -22), Size = UDim2.new(1, -16, 0, 14), TextSize = 10,
			TextColor3 = baseOnly and C.yellow or C.dim,
			Text = baseOnly and "на военной базе" or (t:GetAttribute("FCCategory") or ""),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		if baseOnly then
			b.BackgroundColor3 = Color3.fromRGB(40, 42, 48)
		end
		b.MouseButton1Click:Connect(function() select(i) end)
		table.insert(cards, { frame = b, stroke = s, badge = badge, name = name, price = t:GetAttribute("FCPrice"), baseOnly = baseOnly })
	end
	if sel > #names then sel = 1 end
	if not Wg.emptyL then
		Wg.emptyL = label(hangarUI, {
			Position = UDim2.new(0, 24, 1, -130), Size = UDim2.new(0, 520, 0, 40),
			TextSize = 16, Font = Enum.Font.GothamBold, TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Left,
		})
	end
	Wg.emptyL.Visible = #names == 0
	Wg.emptyL.Text = wantCar and "В ангаре нет машин" or "В ангаре нет самолётов"
end

refreshHangarGate = function()
	if hangarOpen then
		Wg.hangarGate.Visible = false
		Wg.hangarGateHint.Visible = false
		-- карточка выше стопки «лететь», та стопка левее и выше кнопки прыжка
		if not Wg.callCard:GetAttribute("UserMoved") then
			Wg.callCard.AnchorPoint = Vector2.new(0, 1)
			Wg.callCard.Position = UDim2.new(0, 20, 1, -540)
		end
		if Wg.flyDock and not Wg.flyDock:GetAttribute("UserMoved") then
			Wg.flyDock.AnchorPoint, Wg.flyDock.Position = Wg.flyDockHome()
		end
		Wg.callCard.Visible = not UserInputService.TouchEnabled
		Wg.callBtn.Text = "ВЫЗВАТЬ ТРАНСПОРТ"
		menuBtn.Visible = false
		return
	end
	-- пешком: карточка «вызвать самолёт» как в макете; сверху АНГАР
	Wg.hangarGate.Visible = false
	Wg.hangarGateHint.Visible = false
	if not Wg.callCard:GetAttribute("UserMoved") then
		if Wg.isPhoneNow() then -- телефон: внизу по центру, наверху деньги, задание и кнопки такси/карта/вещи
			Wg.callCard.AnchorPoint = Vector2.new(0.5, 1)
			Wg.callCard.Position = UDim2.new(0.5, 0, 1, -8)
		else
			Wg.callCard.AnchorPoint = Vector2.new(0, 1)
			Wg.callCard.Position = UDim2.new(0, 20, 1, -220)
		end
	end
	-- на телефоне нижняя карточка «Ангар / вызов» не висит постоянно: ангар — кнопка «Ангар», вызов — в «Ещё»
	Wg.callCard.Visible = (uiMode == "foot") and Wg.cardOn() and not UserInputService.TouchEnabled
	if needHangarBtn then
		Wg.callBtn.Text = "✈  В АНГАР"
	else
		Wg.callBtn.Text = "ВЫЗВАТЬ ТРАНСПОРТ"
	end
	menuBtn.Visible = true
	menuBtn.ZIndex = 80
end

local function openHangar()
	if player:GetAttribute("FCInLobby") == true then return end -- сначала лобби, ангар откроется после вылета
	hangarOpen = true
	player:SetAttribute("FCHangarOpen", true) -- BotRace прячет лобби-подсказку
	pcall(function()
		local gs = game:GetService("GuiService")
		gs.GuiNavigationEnabled = true
		gs.AutoSelectGuiEnabled = true
	end)
	needHangarBtn = false
	if bootGui then bootGui.Enabled = false end
	Wg.layoutHangar()
	hangarUI.Visible = true
	flightUI.Visible = false
	hangarPrompt.Visible = false
	Wg.hangarGate.Visible = false
	Wg.hangarGateHint.Visible = false
	menuBtn.Visible = false
	refreshHangarGate()
	camera.CameraType = Enum.CameraType.Scriptable
	buildCards()
	buildLiveries()
	select(sel)
	if #names == 0 then
		toast("Ждём список транспорта…")
		task.delay(1, function()
			if hangarOpen then buildCards() buildLiveries() select(sel) end
		end)
	end
end
openHangarLater = openHangar

local function clearPadFocus()
	-- только снять подсветку с закрытого ангара. Кнопку «два квадрата» не трогаем:
	-- ею по-прежнему управляется меню, как в Roblox.
	local gs = game:GetService("GuiService")
	gs.SelectedObject = nil
	pcall(function()
		gs.GuiNavigationEnabled = true
		gs.AutoSelectGuiEnabled = true
	end)
end

local function closeHangar()
	hangarOpen = false
	player:SetAttribute("FCHangarOpen", false)
	clearPadFocus()
	hangarUI.Visible = false
	flightUI.Visible = true
	if bootGui then bootGui.Enabled = false end
	if preview then preview:Destroy() preview = nil end
	camera.CameraType = Enum.CameraType.Custom
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then camera.CameraSubject = hum end
	refreshHangarGate()
end

local function flyOrBuy()
	local name = names[sel]
	if not name then return end
	local t = hangarRS:FindFirstChild(name)
	if t and t:GetAttribute("FCBaseOnly") == true then
		toast("На военной базе — угони с площадки")
		return
	end
	if owned(name) then
		HangarEvent:FireServer("fly", name, livery)
		closeHangar()
	else
		HangarEvent:FireServer("buy", name)
	end
end

Wg.flyOrBuy = flyOrBuy
Wg.flyBtn.MouseButton1Click:Connect(flyOrBuy)
Wg.leftBtn.MouseButton1Click:Connect(function() select(sel - 1) end)
Wg.rightBtn.MouseButton1Click:Connect(function() select(sel + 1) end)
Wg.setTab = function(tab)
	if Wg.hangarTab == tab then return end
	Wg.hangarTab = tab
	Wg.paintTabs()
	sel = 1
	buildCards()
	select(1)
	game:GetService("GuiService").SelectedObject = tab == "car" and Wg.tabCar or Wg.tabPlane
end
Wg.tabPlane.MouseButton1Click:Connect(function() Wg.setTab("plane") end)
Wg.tabCar.MouseButton1Click:Connect(function() Wg.setTab("car") end)
Wg.closeBtn.MouseButton1Click:Connect(closeHangar)
menuBtn.MouseButton1Click:Connect(openHangar)
Wg.hangarGate.MouseButton1Click:Connect(openHangar)
Wg.hangarPromptBtn.MouseButton1Click:Connect(openHangar)
Wg.hangarPromptClose.MouseButton1Click:Connect(function()
	hangarPrompt.Visible = false
	refreshHangarGate()
end)
player:GetAttributeChangedSignal("Owned"):Connect(function() if hangarOpen then refreshInfo() end end)
Net:GetAttributeChangedSignal("Planes"):Connect(function() if hangarOpen then buildCards() select(sel) end end)
-- модели самолётов могут дойти до клиента позже списка — перестраиваем ленту
local rebuildQueued = false
hangarRS.ChildAdded:Connect(function()
	if rebuildQueued then return end
	rebuildQueued = true
	task.delay(0.5, function()
		rebuildQueued = false
		if hangarOpen then buildCards() buildLiveries() select(sel) end
	end)
end)
task.spawn(function()
	local ls = player:WaitForChild("leaderstats", 30)
	local m = ls and ls:WaitForChild("Деньги", 10)
	if m then m.Changed:Connect(function() if hangarOpen then refreshInfo() end end) end
end)

local rewardPopup -- объявлено ниже (раздел «ДЕНЬГИ: анимация»)
local spendPopup
local cartPopup
HangarEvent.OnClientEvent:Connect(function(action, text, extra)
	if action == "toast" then
		toast(text)
	elseif action == "open" then
		openHangar()
	elseif action == "reward" then
		if rewardPopup then rewardPopup(text, extra) end
	elseif action == "spend" then
		if spendPopup then spendPopup(text, extra) end
	elseif action == "cart" then
		if cartPopup then cartPopup(text, extra) end
	elseif action == "crashed" then
		toast("КРУШЕНИЕ: " .. tostring(text))
		needHangarBtn = true
		refreshHangarGate()
	end
end)

---------------------------------------------------------------- ПРИЦЕЛ ТАНКА: крестик там, куда прилетит снаряд
do
	local spot = Instance.new("Part")
	spot.Name = "TankAim"
	spot.Size, spot.Transparency = Vector3.new(0.2, 0.2, 0.2), 1
	spot.Anchored, spot.CanCollide, spot.CanQuery, spot.CanTouch = true, false, false, false
	spot.Parent = workspace
	local bb = Instance.new("BillboardGui")
	bb.Name = "TankAimGui"
	bb.Adornee, bb.Size, bb.AlwaysOnTop, bb.Enabled = spot, UDim2.fromOffset(72, 72), true, false
	bb.LightInfluence = 0
	bb.ResetOnSpawn = false
	bb.Parent = player:WaitForChild("PlayerGui")
	local bits = {}
	local function bar(x, y, w, h)
		local shade = Instance.new("Frame") -- тёмная кайма, чтобы было видно и на небе, и на траве
		shade.AnchorPoint, shade.Position = Vector2.new(0.5, 0.5), UDim2.new(0.5, x, 0.5, y)
		shade.Size, shade.BorderSizePixel = UDim2.fromOffset(w + 4, h + 4), 0
		shade.BackgroundColor3, shade.BackgroundTransparency = Color3.new(0, 0, 0), 0.35
		shade.Parent = bb
		local q = Instance.new("Frame")
		q.AnchorPoint, q.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
		q.Size, q.BorderSizePixel = UDim2.fromOffset(w, h), 0
		q.Parent = shade
		table.insert(bits, q)
	end
	bar(-22, 0, 18, 4)
	bar(22, 0, 18, 4)
	bar(0, -22, 4, 18)
	bar(0, 22, 4, 18)
	bar(0, 0, 5, 5)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local seenAt, nextAt, goal, hot, wasHot = 0, 0, nil, false, nil
	local FOE = { ZombiesLive = true, MilitaryPark = true, Flights = true, Traffic = true, Buildings = true }
	Wg.showAim = function(pl, pivot, yaw, pitch)
		local now = os.clock()
		if now >= nextAt then -- пересчитываем 25 раз в секунду, между ними точка плавно догоняет
			nextAt = now + 0.04
			local skip = { pl }
			if player.Character then table.insert(skip, player.Character) end
			for _, n in ipairs({ "FlyCrashVisuals", "NPCVisuals" }) do -- картинки поверх серверных моделей: для снаряда их нет
				local v = workspace:FindFirstChild(n)
				if v then table.insert(skip, v) end
			end
			params.FilterDescendantsInstances = skip
			local muzzle, dir, locked = Shared.tankShot(pl, pivot, yaw, pitch, params)
			local pos, part = Shared.shellHit(muzzle, dir, params)
			goal, hot = pos, locked
			if part and not hot then
				hot = part.Name == "FuelTank" or part.Name == "Fuel"
				local top = part
				while top.Parent and top.Parent ~= workspace do top = top.Parent end
				if FOE[top.Name] or part:GetAttribute("FCBreak") then hot = true end
			end
		end
		local jump = not bb.Enabled or (spot.Position - goal).Magnitude > 260
		spot.Position = jump and goal or spot.Position:Lerp(goal, 0.35)
		if hot ~= wasHot then
			wasHot = hot
			for _, q in ipairs(bits) do q.BackgroundColor3 = hot and Color3.fromRGB(255, 50, 40) or Color3.fromRGB(120, 255, 120) end
		end
		bb.Enabled = not hangarOpen
		seenAt = now
	end
	task.spawn(function()
		while true do
			task.wait(0.15)
			if bb.Enabled and os.clock() - seenAt > 0.25 then bb.Enabled = false end
		end
	end)
end

---------------------------------------------------------------- БАРЫГА: продать угнанную или оставить себе
do
	local CAS = game:GetService("ContextActionService")
	local box = make("Frame", {
		Size = UDim2.fromOffset(460, 150), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 150),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.05, Visible = false, ZIndex = 62,
	}, gui)
	corner(box, 12)
	stroke(box, C.yellow, 3)
	local title = label(box, {
		Position = UDim2.new(0, 16, 0, 10), Size = UDim2.new(1, -32, 0, 44), Font = Enum.Font.GothamBold, TextSize = 17,
		TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 63,
	})
	local function button(x, color)
		local q = make("TextButton", {
			Size = UDim2.fromOffset(208, 72), Position = UDim2.new(0, x, 0, 64), BackgroundColor3 = color, TextColor3 = C.bg,
			Font = Enum.Font.GothamBlack, TextSize = 18, TextWrapped = true, ZIndex = 63,
		}, box)
		corner(q, 10)
		return q
	end
	local sellB, keepB = button(16, C.green), button(236, C.yellow)
	local function send(what) HangarEvent:FireServer("deal", what) end
	sellB.MouseButton1Click:Connect(function() send("sell") end)
	keepB.MouseButton1Click:Connect(function() send("keep") end)
	local bound = false
	local function paint()
		local f = string.split(player:GetAttribute("FCDeal") or "", "|")
		local on = f[3] ~= nil
		box.Visible = on
		if on then
			local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
			local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
			local k1, k2 = pad and "X  ·  " or (touch and "" or "1  ·  "), pad and "B  ·  " or (touch and "" or "2  ·  ")
			title.Text = f[4] == "own" and ("Барыга: «" .. f[1] .. "» — твоя? Возьму. Купленную потом придётся покупать заново.")
				or ("Барыга: «" .. f[1] .. "»? Беру." .. (f[3] ~= "0" and " Или перебью номера — будет твоя." or ""))
			sellB.Text = k1 .. "ПРОДАТЬ\n+$" .. f[2]
			keepB.Visible = f[3] ~= "0"
			keepB.Text = k2 .. "ОСТАВИТЬ\n−$" .. f[3]
			sellB.Size = UDim2.fromOffset(keepB.Visible and 208 or 428, 72)
		end
		if on ~= bound then
			bound = on
			if on then
				CAS:BindActionAtPriority("FCDealSell", function(_, state)
					if state == Enum.UserInputState.Begin then send("sell") end
					return Enum.ContextActionResult.Sink
				end, false, 7000, Enum.KeyCode.ButtonX, Enum.KeyCode.One)
				CAS:BindActionAtPriority("FCDealKeep", function(_, state)
					if state == Enum.UserInputState.Begin then send("keep") end
					return Enum.ContextActionResult.Sink
				end, false, 7000, Enum.KeyCode.ButtonB, Enum.KeyCode.Two)
			else
				CAS:UnbindAction("FCDealSell")
				CAS:UnbindAction("FCDealKeep")
			end
		end
	end
	player:GetAttributeChangedSignal("FCDeal"):Connect(paint)
end

---------------------------------------------------------------- ДЕНЬГИ: анимация
local shownMoney = 0
local countToken = 0
local function setMoneyText(v)
	wallet.Text = "$" .. v
	moneyBox.Text = "$" .. v
end
-- счётчик плавно докручивается до новой суммы
local function animateMoney(target)
	countToken += 1
	local my = countToken
	local start = shownMoney
	local t0 = os.clock()
	local dur = math.clamp(math.abs(target - start) / 200, 0.4, 1.4)
	task.spawn(function()
		while my == countToken do
			local a = math.min(1, (os.clock() - t0) / dur)
			a = 1 - (1 - a) ^ 3
			shownMoney = math.floor(start + (target - start) * a + 0.5)
			setMoneyText(shownMoney)
			if a >= 1 then break end
			RunService.RenderStepped:Wait()
		end
	end)
	if target > start then
		walletScale.Scale = 1.25
		TweenService:Create(walletScale, TweenInfo.new(0.5, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end

local function playCoinSound()
	local lib = ReplicatedStorage:FindFirstChild("FlyCrashSounds")
	local s = lib and lib:FindFirstChild("Coin")
	if s and s:IsA("Sound") then
		local c2 = Wg.loadSound(s:Clone())
		c2.Parent = gui
		c2:Play()
		game:GetService("Debris"):AddItem(c2, 4)
	end
end

-- крупное «+$100» с подписью и разлетающимися монетками
rewardPopup = function(amount, reason)
	reason = Wg.foe(reason)
	playCoinSound()
	local holder = make("Frame", {
		Size = UDim2.new(0, 560, 0, 150), Position = UDim2.new(0.5, -280, 0.36, -75),
		BackgroundTransparency = 1, ZIndex = 60,
	}, gui)
	local scale = make("UIScale", { Scale = 0.2 }, holder)
	local big = label(holder, {
		Size = UDim2.new(1, 0, 0, 96), Font = Enum.Font.GothamBlack, TextSize = 92, TextColor3 = C.white,
		TextXAlignment = Enum.TextXAlignment.Center, Text = "+$" .. amount, ZIndex = 61,
	})
	make("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 245, 160), Color3.fromRGB(255, 165, 20)), Rotation = 90,
	}, big)
	local bigStroke = make("UIStroke", { Color = Color3.fromRGB(110, 60, 0), Thickness = 5 }, big)
	local sub = label(holder, {
		Position = UDim2.new(0, 0, 0, 98), Size = UDim2.new(1, 0, 0, 32), Font = Enum.Font.GothamBold, TextSize = 26,
		TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, Text = reason or "", ZIndex = 61,
	})
	local subStroke = make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2 }, sub)
	TweenService:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	-- лёгкое покачивание
	local rot = TweenService:Create(holder, TweenInfo.new(0.12, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 4, true), { Rotation = 4 })
	task.delay(0.35, function() rot:Play() end)

	-- монетки летят в кошелёк
	local target = hangarUI.Visible and moneyBox or wallet
	local n = math.clamp(math.floor(amount / 10), 5, 16)
	for i = 1, n do
		local coin = make("Frame", {
			Size = UDim2.fromOffset(26, 26), AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, math.random(-150, 150), 0.36, math.random(-50, 50)),
			BackgroundColor3 = GOLD, ZIndex = 59,
		}, gui)
		corner(coin, 13)
		make("UIStroke", { Color = Color3.fromRGB(150, 95, 0), Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, coin)
		label(coin, { Size = UDim2.new(1, 0, 1, 0), Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = Color3.fromRGB(150, 95, 0), TextXAlignment = Enum.TextXAlignment.Center, Text = "$", ZIndex = 60 })
		task.delay(0.3 + i * 0.06, function()
			local tp = target.AbsolutePosition + target.AbsoluteSize / 2
			local tw = TweenService:Create(coin, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = UDim2.fromOffset(tp.X, tp.Y), Size = UDim2.fromOffset(12, 12),
			})
			tw:Play()
			tw.Completed:Connect(function() coin:Destroy() end)
		end)
	end

	task.delay(1.9, function()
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

task.spawn(function()
	local ls = player:WaitForChild("leaderstats", 30)
	local m = ls and ls:WaitForChild("Деньги", 10)
	if not m then return end
	shownMoney = m.Value
	setMoneyText(m.Value)
	m.Changed:Connect(function(v) animateMoney(v) end)
end)

---------------------------------------------------------------- КЛАВИШИ
UserInputService.InputBegan:Connect(function(io, processed)
	if UserInputService:GetFocusedTextBox() then return end
	local k = io.KeyCode
	-- LB/RB переключают вкладку даже когда курсор геймпада сидит на кнопке
	if hangarOpen and (k == Enum.KeyCode.Q or k == Enum.KeyCode.ButtonL1) then
		Wg.setTab("plane")
		return
	end
	if hangarOpen and (k == Enum.KeyCode.E or k == Enum.KeyCode.ButtonR1) then
		Wg.setTab("car")
		return
	end
	if processed then return end
	if hangarOpen then
		if k == Enum.KeyCode.Left or k == Enum.KeyCode.A then
			select(sel - 1)
		elseif k == Enum.KeyCode.Right or k == Enum.KeyCode.D then
			select(sel + 1)
		elseif k == Enum.KeyCode.Return then
			flyOrBuy()
		elseif k == Enum.KeyCode.Escape or k == Enum.KeyCode.H then
			closeHangar()
		else
			local n = k.Value - Enum.KeyCode.One.Value + 1
			if n >= 1 and n <= 9 and n <= #names then select(n) end
		end
		return
	end
	if k == Enum.KeyCode.H then
		openHangar()
	elseif k == Enum.KeyCode.R then
		HangarEvent:FireServer("respawn")
	elseif k == Enum.KeyCode.L then -- фары в машине
		HangarEvent:FireServer("headlights")
	elseif k == Enum.KeyCode.G then
		local humG = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local seatG = humG and humG.SeatPart
		local carG = false
		local node = seatG
		while node and node ~= workspace do
			if node:GetAttribute("FCCar") == true then carG = true break end
			node = node.Parent
		end
		HangarEvent:FireServer(carG and "lights" or "gear")
	elseif k == Enum.KeyCode.B then
		HangarEvent:FireServer("weapon", "bomb")
	elseif k == Enum.KeyCode.N then
		HangarEvent:FireServer("weapon", "nuke")
	elseif k == Enum.KeyCode.F then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.SeatPart then hum.Sit = false end
	end
end)

---------------------------------------------------------------- ЦИКЛ
local throttle = 0
local THR_STEP = 0.1 -- газ ступенями по 10%, без сброса в ноль от зажатия
local thrDirWas = 0
local thrHoldT = 0
local wasPilot = false
local sendTimer = 0
local airTime = 0
---------------------------------------------------------------- КАМЕРА В ПОЛЁТЕ
-- V — сменить вид, правая кнопка мыши — осмотреться, колесо — приблизить/отдалить
local CAM_MODES = { "СЗАДИ", "ДАЛЬНИЙ ВИД", "КАБИНА", "СБОКУ", "БЛИЗКО" }
local camMode = 1
local orbitYaw, orbitPitch, zoom = 0, 0, 0
local camCF = nil
local inPlaneCam = false
local rmb = false

local function nextCam()
	-- в машине и танке: БЛИЗКО → СЗАДИ → ДАЛЬНИЙ ВИД (кабина и вид сбоку там не нужны)
	local humC = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seatC = humC and humC.SeatPart
	if seatC and seatVehicleFlags(seatC) then
		local order = { 5, 1, 2 }
		local i = table.find(order, camMode) or 0
		camMode = order[i % #order + 1]
	else
		camMode = camMode % #CAM_MODES + 1
	end
	orbitYaw, orbitPitch, zoom = 0, 0, 0
	camCF = nil
	toast("Камера: " .. CAM_MODES[camMode])
end
Wg.camBtn.MouseButton1Click:Connect(nextCam)

-- пешком камера у всех на одном расстоянии; нажатие левого стика — ближе / обычно, как в PUBG
Wg.maxZoom0 = math.max(player.CameraMaxZoomDistance, 60)
Wg.setFootZoom = function()
	local d = Wg.footClose and 7 or 14
	player.CameraMinZoomDistance = 0.5
	player.CameraMaxZoomDistance = d
	player.CameraMinZoomDistance = d
	Wg.zoomTick = (Wg.zoomTick or 0) + 1
	local tick0 = Wg.zoomTick
	task.delay(0.3, function()
		if Wg.zoomTick ~= tick0 then return end
		player.CameraMinZoomDistance = 0.5
		player.CameraMaxZoomDistance = Wg.maxZoom0
	end)
end
player.CharacterAdded:Connect(function() task.delay(0.5, Wg.setFootZoom) end)
if player.Character then task.defer(Wg.setFootZoom) end
UserInputService.InputBegan:Connect(function(io)
	if io.KeyCode ~= Enum.KeyCode.ButtonL3 or hangarUI.Visible then return end
	local humL = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humL and humL.SeatPart and seatVehicleFlags(humL.SeatPart) and HangarEvent then -- в машине нажатие левого стика — фары
		HangarEvent:FireServer("headlights")
		return
	end
	if inPlaneCam then
		camMode = camMode == 5 and 1 or 5
		orbitYaw, orbitPitch, zoom = 0, 0, 0
		toast(camMode == 5 and "Камера: БЛИЗКО" or "Камера: ОБЫЧНАЯ")
	else
		Wg.footClose = not Wg.footClose
		Wg.setFootZoom()
	end
end)

UserInputService.InputBegan:Connect(function(io, processed)
	if processed or hangarUI.Visible then return end
	if (io.KeyCode == Enum.KeyCode.V or io.KeyCode == Enum.KeyCode.ButtonY) and inPlaneCam then
		nextCam() -- Y / V — смена вида везде: самолёт, вертолёт, машина, танк
	elseif io.UserInputType == Enum.UserInputType.MouseButton2 and inPlaneCam then
		rmb = true
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
	end
end)
UserInputService.InputEnded:Connect(function(io)
	if io.UserInputType == Enum.UserInputType.MouseButton2 then
		rmb = false
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
end)
UserInputService.InputChanged:Connect(function(io, processed)
	if not inPlaneCam then return end
	if io.UserInputType == Enum.UserInputType.MouseMovement and rmb then
		orbitYaw -= io.Delta.X * 0.006
		orbitPitch = math.clamp(orbitPitch - io.Delta.Y * 0.004, -0.9, 0.9)
	elseif io.UserInputType == Enum.UserInputType.MouseWheel and not processed then
		zoom = math.clamp(zoom - io.Position.Z * 6, -40, 400)
	end
end)

local camRay = RaycastParams.new()
camRay.FilterType = Enum.RaycastFilterType.Exclude

-- объявим заранее: сглаженная поза заполняется ниже
local planeSmooth = {}
local visualsFolder
local function smoothPivot(pl)
	local c = planeSmooth[pl]
	return (c and c.shown) or pl:GetPivot()
end

local function updatePlaneCam(pl, dt)
	local pivot = smoothPivot(pl)
	local len = pl:GetAttribute("FCLength") or 50
	local h = pl:GetAttribute("FCHeight") or 12
	local speed = pl:GetAttribute("Speed") or 0
	local center = (pivot * CFrame.new(0, h * 0.5, 0)).Position
	local look = pivot.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) end
	flat = flat.Unit

	-- правый стик геймпада — осмотр; у танка этот стик крутит башню
	local tankCam = pl:GetAttribute("FCTank") == true
	local lookDead = 0.18
	local lx, ly = lookX, lookY
	local ldx, ldy = Wg.lookDX or 0, Wg.lookDY or 0
	local fingerLook = (not tankCam) and (Wg.camTouch ~= nil or math.abs(ldx) > 0.4 or math.abs(ldy) > 0.4)
	if fingerLook then
		orbitYaw -= ldx * 0.0042
		orbitPitch = math.clamp(orbitPitch - ldy * 0.003, -0.9, 0.9)
		Wg.lookDX, Wg.lookDY = 0, 0
	elseif tankCam then
		Wg.lookDX, Wg.lookDY = 0, 0
	end
	local looking = (not tankCam) and (math.abs(lx) > lookDead or math.abs(ly) > lookDead or fingerLook)
	if looking then
		lx = (math.abs(lx) > lookDead) and lx or 0
		ly = (math.abs(ly) > lookDead) and ly or 0
		orbitYaw -= lx * dt * 2.4
		orbitPitch = math.clamp(orbitPitch + ly * dt * 1.8, -0.9, 0.9)
	end
	-- если не крутим камеру мышью/стиком — плавно возвращаем её за хвост
	if not rmb and not looking and camMode ~= 3 then
		orbitYaw *= math.max(0, 1 - dt * 1.5)
		orbitPitch *= math.max(0, 1 - dt * 1.5)
	end

	if camMode == 3 then
		local eye = pivot * CFrame.new(0, h * 0.62, -len * 0.4)
		camera.CFrame = eye * CFrame.Angles(orbitPitch, orbitYaw, 0)
		camera.FieldOfView = 80
		camCF = nil
		return
	end

	-- одинаково близко у любой техники: от хвоста отступаем ровно столько, чтобы она занимала
	-- на экране одну и ту же долю. Раньше прибавка была общей, и маленькие машины стояли далеко.
	local wide = math.max(pl:GetAttribute("FCSpan") or 12, h * 2.2, 12)
	local dist, up, side = len * 0.5 + wide * 0.6, 0.24, 0
	if camMode == 5 then dist, up = len * 0.5 + wide * 0.32, 0.3 end
	if camMode == 2 then dist, up = len * 2.6 + 30, 0.32 end
	if camMode == 4 then side, up = math.rad(90), 0.12 end
	dist = math.max(8, dist + zoom)
	local base = CFrame.lookAt(center, center + flat)
	local boom = base * CFrame.Angles(0, orbitYaw + side, 0) * CFrame.Angles(-up + orbitPitch, 0, 0)
	local pos = (boom * CFrame.new(0, 0, dist)).Position
	-- не уходим под землю и сквозь здания
	local vis = planeSmooth[pl] and planeSmooth[pl].visual
	-- люди, зомби и техника — не стены: из-за сидящего рядом пассажира камеру втягивало в салон,
	-- а на скорости, где его персонаж чуть отстаёт, она дёргалась взад-вперёд
	if os.clock() > (Wg.camSkipAt or 0) then
		Wg.camSkipAt = os.clock() + 0.5
		local skip = { flightsFolder }
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character then table.insert(skip, p.Character) end
		end
		for _, n in ipairs({ "FlyCrashVisuals", "NPCVisuals", "Traffic", "TrafficWrecks", "Civilians", "ZombiesLive", "Guests", "Rescued",
			"BotPilots", "FelledTrees", "FelledHouses", "FlyCrashDebris", "Vegetation", "TireTracks", "WorldBounds" }) do
			local o = workspace:FindFirstChild(n)
			if o then table.insert(skip, o) end
		end
		camRay.FilterDescendantsInstances = skip
		camRay.RespectCanCollide = true
	end
	local hit = workspace:Raycast(center, pos - center, camRay)
	if hit then -- ближе середины кузова не подъезжаем: внутрь машины камере нельзя
		pos = center + (pos - center).Unit * math.max((hit.Position - center).Magnitude - 2, len * 0.5 + 3)
	end
	local aim = center + flat * len * 0.35
	local desired = CFrame.lookAt(pos, aim)
	-- сглаживаем положение относительно машины, а не мира: раньше отставание росло со скоростью
	-- и менялось с каждым кадром, на 400 км/ч это были рывки в несколько метров
	local rel = desired - center
	camCF = camCF and camCF:Lerp(rel, math.min(1, dt * 16)) or rel
	camera.CFrame = camCF + center
	local nitroKick = (pl:GetAttribute("Nitro") == "on") and 10 or 0
	camera.FieldOfView = 70 + math.clamp(speed / 60, 0, 14) + nitroKick
end

local stateColors = { ["НА ЗЕМЛЕ"] = C.green, ["В ВОЗДУХЕ"] = C.blue, ["СВАЛИВАНИЕ"] = C.accent, ["КРУШЕНИЕ"] = C.red }

local function key(k) return UserInputService:IsKeyDown(k) end
local function pad(k) return UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, k) end

local function myPlane(seat)
	if seat then
		local a = seat
		while a and a.Parent ~= flightsFolder do a = a.Parent end
		if a then return a end
	end
	return flightsFolder:FindFirstChild(player.Name)
end

---------------------------------------------------------------- ПРИБОРЫ ПОСАДКИ
local landPanel = make("Frame", {
	Visible = false, Size = UDim2.new(0, 420, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
	Position = UDim2.new(0.5, -210, 0, 108), BackgroundColor3 = C.bg, BackgroundTransparency = 0.08, BorderSizePixel = 0,
}, flightUI)
corner(landPanel, 8)
Wg.landPanel = landPanel
make("UIStroke", { Color = C.green, Thickness = 2 }, landPanel)
make("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 10) }, landPanel)
make("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, landPanel)
Wg.landTitle = label(landPanel, { Size = UDim2.new(1, 0, 0, 16), TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = C.green, Text = "ЗАХОД НА ПОСАДКУ", LayoutOrder = 0 })
local function landRow(title, order)
	local r = make("Frame", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, LayoutOrder = order }, landPanel)
	label(r, { Size = UDim2.new(0, 110, 1, 0), TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = C.dim, Text = title })
	local v = label(r, { Position = UDim2.new(0, 110, 0, 0), Size = UDim2.new(0, 120, 1, 0), TextSize = 19, Font = Enum.Font.GothamBlack })
	local need = label(r, { Position = UDim2.new(0, 232, 0, 0), Size = UDim2.new(1, -232, 1, 0), TextSize = 12, Font = Enum.Font.GothamMedium, TextColor3 = C.dim })
	return v, need
end
Wg.lSpeed, Wg.lSpeedNeed = landRow("СКОРОСТЬ", 1)
Wg.lVS, Wg.lVSNeed = landRow("СНИЖЕНИЕ", 2)
Wg.lRw, Wg.lRwNeed = landRow("ПОЛОСА", 3)
Wg.landHint = label(landPanel, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextSize = 15, Font = Enum.Font.GothamBold, TextWrapped = true, TextColor3 = C.yellow, LayoutOrder = 4 })
Wg.landOpen = true
landPanel.Active = true
landPanel.InputBegan:Connect(function(io)
	if not UserInputService.TouchEnabled then return end
	if io.UserInputType ~= Enum.UserInputType.Touch and io.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
	Wg.landOpen = not Wg.landOpen
	for _, ch in ipairs(landPanel:GetChildren()) do
		if ch:IsA("Frame") then ch.Visible = Wg.landOpen end
	end
end)

local runwaySegs = {}
task.spawn(function()
	local rw = workspace:WaitForChild("Runway", 30)
	if rw then
		for _, p in ipairs(rw:GetChildren()) do
			if p:IsA("BasePart") then table.insert(runwaySegs, p) end
		end
	end
end)
-- где ближайшая полоса: смещение от осевой, расстояние, угол к оси
local function runwayInfo(pos, look)
	local best, bd = nil, nil
	for _, p in ipairs(runwaySegs) do
		local lp = p.CFrame:PointToObjectSpace(pos)
		local dz = math.max(0, math.abs(lp.Z) - p.Size.Z / 2)
		local d = math.sqrt(lp.X * lp.X + dz * dz)
		if not bd or d < bd then best, bd = p, d end
	end
	if not best then return nil end
	local lp = best.CFrame:PointToObjectSpace(pos)
	local lf = best.CFrame:VectorToObjectSpace(look)
	local dir = (lf.Z < 0) and -1 or 1
	-- садимся на ПРАВУЮ половину полосы, если смотреть из кабины
	return { x = lp.X + dir * best.Size.X / 4, dist = bd, dir = dir, ang = math.atan2(dir * lf.X, math.abs(lf.Z)), halfW = best.Size.X / 4 }
end

local function updateLanding(pl, st, spd, alt, vs)
	if pl:GetAttribute("FCCar") == true or pl:GetAttribute("FCHeli") == true then -- вертолёту полоса не нужна
		landPanel.Visible = false
		return false
	end
	local takeoff = pl:GetAttribute("TakeoffKmh") or 175
	local safe = Net:GetAttribute("SafeVS") or -20
	local show = autoLand or (st ~= "НА ЗЕМЛЕ" and alt < 150 and airTime > 6 and (throttle < 0.6 or vs < -3))
	landPanel.Visible = show
	if not show then return false end
	Wg.landTitle.Text = autoLand and "АВТОПОСАДКА — самолёт садится сам" or "ЗАХОД НА ПОСАДКУ"
	local lo, hi = math.floor(takeoff * 1.1), math.floor(takeoff * 1.6)
	Wg.lSpeed.Text = spd .. " км/ч"
	Wg.lSpeedNeed.Text = ("нужно %d–%d"):format(lo, hi)
	Wg.lSpeed.TextColor3 = (spd < takeoff * 0.95) and C.red or ((spd >= lo and spd <= hi) and C.green or C.yellow)
	Wg.lVS.Text = ("%.1f м/с"):format(vs)
	Wg.lVSNeed.Text = ("не быстрее %d м/с"):format(math.abs(safe))
	Wg.lVS.TextColor3 = (vs < safe) and C.red or ((vs < safe * 0.5) and C.yellow or C.green)
	local info = (#runwaySegs > 0) and runwayInfo(pl:GetPivot().Position, pl:GetPivot().LookVector) or nil
	local hint
	if info then
		Wg.lRw.Text = ("%.1f км"):format(info.dist * Shared.REAL_M / 1000 * 3)
		if math.abs(info.ang) > math.rad(30) then
			Wg.lRwNeed.Text = "развернись вдоль полосы"
			Wg.lRw.TextColor3 = C.red
		elseif math.abs(info.x) < info.halfW * 0.6 then
			Wg.lRwNeed.Text = "на правой половине — отлично"
			Wg.lRw.TextColor3 = C.green
		else
			local right = info.x * info.dir > 0
			Wg.lRwNeed.Text = (right and "полоса правее на " or "полоса левее на ") .. math.floor(math.abs(info.x) * Shared.REAL_M * 3) .. " м"
			Wg.lRw.TextColor3 = C.yellow
		end
	end
	if pl:GetAttribute("Gear") == "UP" then
		hint = pl:GetAttribute("GearJam") and "ШАССИ ЗАКЛИНИЛО — не садись, уходи на круг!" or "ВЫПУСТИ ШАССИ — клавиша G!"
	elseif vs < safe then
		hint = "СЛИШКОМ БЫСТРО ПАДАЕШЬ! Стрелка вверх — подними нос."
	elseif spd < takeoff * 0.95 then
		hint = "Мало скорости — добавь газ (W), иначе свалишься."
	elseif spd > hi then
		hint = "Слишком быстро — сбрось газ (S)."
	elseif alt < 12 then
		hint = "Почти земля: чуть нос вверх, газ на 0 (S) — и тормози."
	else
		hint = "Держи цифры зелёными и плавно снижайся к полосе."
	end
	Wg.landHint.Text = autoLand and "Любая кнопка управления — отключить." or hint
	return true
end

local function updateCoach(pl, st, spd, alt)
	local takeoff = pl:GetAttribute("TakeoffKmh") or 175
	local flew = pl:GetAttribute("Flew") == true
	local padUI = isPadUI()
	local touch = isTouch()
	if st == "КРУШЕНИЕ" then
		setCoach("КРУШЕНИЕ", "Бывает! Сейчас откроется ангар.", nil)
	elseif pl:GetAttribute("FCCar") == true then
		if spd < 3 then
			setCoach("АВТО", padUI and (pl:GetAttribute("FCTank") == true and "Стик — езда, правый стик — башня, RT/RB — огонь, LT — назад, Y — вид, нажать стик — фары, A — выйти." or "RT — газ, LT — тормоз и назад, стик — руль, LB — мигалка, Y — вид, нажать стик — фары, A — выйти.") or (touch and "Слева джойстик под палец: вверх газ, вниз тормоз, в стороны руль. Справа веди палец — обзор." or "W — газ, S — тормоз и задний ход, A / D — руль, G — мигалка, L — фары, V — вид."), nil)
		else
			coach.Visible = false
		end
	elseif pl:GetAttribute("FCHeli") == true then
		if st == "НА ЗЕМЛЕ" or airTime < 8 then
			setCoach("ВЕРТОЛЁТ", padUI and "RT — вверх, LT — вниз. Левый стик — лететь вперёд, назад и поворачивать." or (touch and "Правый джойстик — вверх и вниз. Левый — лететь и поворачивать." or "W — вверх, S — вниз. Стрелки — лететь и поворачивать."), nil)
		else
			coach.Visible = false
		end
	elseif auto then
		setCoach("АВТОВЗЛЁТ", ("Самолёт взлетает сам... %d / %d км/ч. Любая кнопка — отменить."):format(spd, takeoff), spd / takeoff)
	elseif st == "НА ЗЕМЛЕ" and flew then
		setCoach("ПОСАДКА", padUI and "Отлично! Зажми LT — сбрось газ и остановись." or (touch and "Отлично! Правый нижний угол вниз — скорость на ноль." or "Отлично! Держи S — сбрось газ до 0 и остановись."), nil)
	elseif st == "НА ЗЕМЛЕ" and spd < takeoff then
		local stall = pl:GetAttribute("StallKmh") or math.floor(takeoff * 0.8)
		if throttle < 0.95 then
			setCoach("ШАГ 1 из 3", padUI and ("Зажми RT — полный газ. Взлёт от %d, в воздухе не ниже %d км/ч."):format(takeoff, stall) or (touch and ("Правый нижний угол вверх — скорость. Левый джойстик — нос. Взлёт от %d, в воздухе ≥ %d км/ч."):format(takeoff, stall) or ("Зажми W. Взлёт от %d км/ч, чтобы не упасть держи ≥ %d."):format(takeoff, stall)), throttle)
		else
			setCoach("ШАГ 2 из 3", ("Разгон... %d / %d км/ч (потом не ниже %d)"):format(spd, takeoff, stall), spd / takeoff)
		end
	elseif st == "НА ЗЕМЛЕ" then
		local stall = pl:GetAttribute("StallKmh") or math.floor(takeoff * 0.8)
		setCoach("ШАГ 3 из 3", padUI and ("Взлёт! Стик на себя. В воздухе держи ≥ %d км/ч."):format(stall) or (touch and ("Левый джойстик на себя — нос вверх. В воздухе не ниже %d км/ч."):format(stall) or ("Стрелка вверх! В воздухе не ниже %d км/ч."):format(stall)), 1)
	elseif st == "СВАЛИВАНИЕ" then
		local stall = pl:GetAttribute("StallKmh") or math.floor(takeoff * 0.8)
		setCoach("СВАЛИВАНИЕ", ("Скорость %d < %d км/ч! Полный газ и опусти нос — иначе упадёшь."):format(spd, stall), nil)
	elseif alt < 40 then
		local stall = pl:GetAttribute("StallKmh") or math.floor(takeoff * 0.8)
		setCoach("НАБОР ВЫСОТЫ", ("Держи нос вверх и газ. Не ниже %d км/ч! Высота %d м"):format(stall, alt), alt / 40)
	elseif airTime < 8 then
		local stall = pl:GetAttribute("StallKmh") or math.floor(takeoff * 0.8)
		setCoach("ЛЕТИМ!", ("Не падай: держи скорость ≥ %d км/ч. Сейчас %d."):format(stall, spd), math.clamp(spd / math.max(stall, 1), 0, 1))
	elseif airTime < 25 then
		setCoach("КАК СЕСТЬ", "Выйди на полосу, сбрось газ — появятся приборы посадки. Или жми АВТОПОСАДКА.", nil)
	else
		coach.Visible = false
	end
end

---------------------------------------------------------------- ПЛАВНЫЙ САМОЛЁТ (без «пинга»)
-- серверный PivotTo всё равно дёргается сетью. Прячем оригинал и двигаем локальную копию.
visualsFolder = Instance.new("Folder")
visualsFolder.Name = "FlyCrashVisuals"
visualsFolder.Parent = workspace

local function clearVisual(cache)
	if cache.visual then
		cache.visual:Destroy()
		cache.visual = nil
	end
	if cache.hidden then
		for _, p in ipairs(cache.hidden) do
			if p.Parent then p.LocalTransparencyModifier = 0 end
		end
		cache.hidden = nil
	end
	if cache.hiddenGui then
		for _, g in ipairs(cache.hiddenGui) do
			if g.Parent then g.Enabled = true end
		end
		cache.hiddenGui = nil
	end
	if cache.riders then
		for char in pairs(cache.riders) do
			for _, p in ipairs(char:GetDescendants()) do
				if p:IsA("BasePart") or p:IsA("Decal") then p.LocalTransparencyModifier = 0 end
			end
		end
		cache.riders = nil
	end
	cache.dummies = nil
	cache.hideAt = nil
	cache.building = false
end

local function hideServerPlane(pl, cache)
	-- полный перебор деталей раз в 0.4 с: каждый кадр по всем самолётам это съедало плавность
	if os.clock() < (cache.hideAt or 0) then return end
	cache.hideAt = os.clock() + 0.4
	cache.hidden = cache.hidden or {}
	cache.hiddenGui = cache.hiddenGui or {}
	local n = 0
	for _, d in ipairs(pl:GetDescendants()) do
		if d:IsA("BasePart") then n += 1 end
		if (d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture")) and d.LocalTransparencyModifier < 1 then
			d.LocalTransparencyModifier = 1
			table.insert(cache.hidden, d)
		elseif (d:IsA("SurfaceGui") or d:IsA("BillboardGui")) and d.Enabled then
			d.Enabled = false
			table.insert(cache.hiddenGui, d)
		end
	end
	-- модель доходит до игрока по частям: копию могли снять, когда колёса ещё не приехали,
	-- и машина так и ездила без них. Пришли новые детали — копию делаем заново
	if cache.visual and cache.srcN and n > cache.srcN and (cache.remade or 0) < 12 then
		cache.remade = (cache.remade or 0) + 1
		clearVisual(cache)
	end
end

local function ensureVisual(pl, cache)
	if cache.visual or cache.building then
		if cache.visual then hideServerPlane(pl, cache) end
		return
	end
	cache.building = true
	task.spawn(function()
		local ok, clone = pcall(function()
			return pl:Clone()
		end)
		cache.building = false
		local srcN = 0
		for _, d in ipairs(ok and clone and clone:GetDescendants() or {}) do
			if d:IsA("BasePart") then
				srcN += 1
				d.LocalTransparencyModifier = 0
			end
		end
		cache.srcN, cache.lostW = srcN, nil
		if not ok or not clone or not pl.Parent or pl:GetAttribute("State") == "КРУШЕНИЕ" then
			if clone then clone:Destroy() end
			return
		end
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("LuaSourceContainer") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") then
				d:Destroy()
			elseif (d:IsA("JointInstance") or d:IsA("WeldConstraint")) and (
				(d.Part0 and not d.Part0:IsDescendantOf(clone)) or (d.Part1 and not d.Part1:IsDescendantOf(clone))) then
				-- сварка кресла с персонажем: иначе персонажа тянут две копии машины и он мигает
				d:Destroy()
			elseif d:IsA("BasePart") and d:GetAttribute("FCBase") ~= nil then
				-- лопасти крутит отдельный PropVisual — в копии они статичные, убираем
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.CastShadow = true
			end
			if d:IsA("VehicleSeat") or d:IsA("Seat") then
				d.Disabled = true
			end
		end
		cache.gearVis = {}
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") and d:GetAttribute("FCGear") then
				table.insert(cache.gearVis, { d, d:GetAttribute("FCGearT") or d.Transparency })
			end
		end
		cache.gearShown = nil
		cache.wheels = {}
		cache.tracks = {}
		cache.wheelDist = 0
		cache.beacons = {}
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") and d:GetAttribute("FCBeacon") then
				table.insert(cache.beacons, { d, d.Transparency, d:FindFirstChildOfClass("PointLight"), d.Material })
			end
		end
		cache.sirenSnd = clone:FindFirstChild("FCSiren", true)
		local pv0 = clone:GetPivot()
		cache.turret, cache.gun = {}, {}
		local tpiv = pl:GetAttribute("TurretPivot")
		cache.turretPivot = typeof(tpiv) == "Vector3" and tpiv or nil
		local breech = pl:GetAttribute("GunBreech")
		cache.gunBreech = typeof(breech) == "Vector3" and breech or cache.turretPivot
		local mz = pl:GetAttribute("Muzzle")
		cache.muzzle = typeof(mz) == "Vector3" and mz or nil
		for _, d in ipairs(clone:GetDescendants()) do
			local hub = d:IsA("BasePart") and d:GetAttribute("FCWheelHub")
			if typeof(hub) == "Vector3" then
				table.insert(cache.wheels, { d, pv0:ToObjectSpace(d.CFrame), CFrame.new(hub), d:GetAttribute("FCWheelR") or 1.5 })
			elseif d:IsA("BasePart") and d:GetAttribute("FCTrack") == true and typeof(d:GetAttribute("FCTrackLoop")) == "string" then
				-- замкнутая гусеница: звено бежит по контуру катков/ленивца/звёздочки
				local path = Wg.trackPath(d:GetAttribute("FCTrackLoop"))
				if path then
					table.insert(cache.tracks, {
						d, d:GetAttribute("FCTrackX") or 0, 0, d:GetAttribute("FCTrackS0") or 0, 0, 0,
						loop = path, lift = d:GetAttribute("FCTrackLift") or 0,
					})
				end
			elseif d:IsA("BasePart") and d:GetAttribute("FCTrack") == true then
				table.insert(cache.tracks, {
					d,
					d:GetAttribute("FCTrackX") or 0,
					d:GetAttribute("FCTrackY") or 0,
					d:GetAttribute("FCTrackZ") or 0,
					d:GetAttribute("FCTrackMin") or -4,
					d:GetAttribute("FCTrackMax") or 4,
				})
			elseif d:IsA("BasePart") and cache.turretPivot then
				local localCF = pv0:ToObjectSpace(d.CFrame)
				if d:GetAttribute("FCGun") == true then
					table.insert(cache.gun, { d, localCF })
				elseif d:GetAttribute("FCTurret") == true then
					table.insert(cache.turret, { d, localCF })
				end
			end
		end
		clone.Name = pl.Name .. "_Vis"
		clone:PivotTo(cache.shown or pl:GetPivot())
		clone.Parent = visualsFolder
		cache.visual = clone
		cache.hideAt = nil
		hideServerPlane(pl, cache)
	end)
end

-- гусеница-петля: окружности (z, y, R) против часовой в плоскости ZY, нижняя ветвь идёт к корме (+Z)
Wg.trackPaths = Wg.trackPaths or {}
Wg.trackPath = function(spec)
	local cached = Wg.trackPaths[spec]
	if cached then return cached end
	local circ = {}
	for z, y, r in string.gmatch(spec, "([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)") do
		table.insert(circ, { tonumber(z), tonumber(y), tonumber(r) })
	end
	local n = #circ
	if n < 2 then return nil end
	local tang = {}
	for i = 1, n do
		local a, b = circ[i], circ[i % n + 1]
		local dz, dy = b[1] - a[1], b[2] - a[2]
		local L = math.sqrt(dz * dz + dy * dy)
		if L < 1e-4 then return nil end
		local ux, uy = dz / L, dy / L
		local vx, vy = uy, -ux
		local c = (a[3] - b[3]) / L
		local s = math.sqrt(math.max(0, 1 - c * c))
		local nx, ny = c * ux + s * vx, c * uy + s * vy
		tang[i] = { a[1] + nx * a[3], a[2] + ny * a[3], b[1] + nx * b[3], b[2] + ny * b[3], nx, ny }
	end
	local segs, total = {}, 0
	for i = 1, n do
		local t = tang[i]
		local len = math.sqrt((t[3] - t[1]) ^ 2 + (t[4] - t[2]) ^ 2)
		table.insert(segs, { line = true, z0 = t[1], y0 = t[2], z1 = t[3], y1 = t[4], len = len })
		total += len
		local cc = circ[i % n + 1]
		local nxt = tang[i % n + 1]
		local aIn = math.atan2(t[6], t[5])
		local aOut = math.atan2(nxt[6], nxt[5])
		local d = (aOut - aIn) % (2 * math.pi)
		table.insert(segs, { line = false, cz = cc[1], cy = cc[2], r = cc[3], a0 = aIn, len = cc[3] * d })
		total += cc[3] * d
	end
	local path = { segs = segs, total = total }
	Wg.trackPaths[spec] = path
	return path
end
Wg.trackCF = function(path, s, x, lift)
	s = s % path.total
	local pz, py, tz, ty
	for i, sg in ipairs(path.segs) do
		if s <= sg.len or i == #path.segs then
			if sg.line then
				local k = sg.len > 1e-6 and s / sg.len or 0
				pz = sg.z0 + (sg.z1 - sg.z0) * k
				py = sg.y0 + (sg.y1 - sg.y0) * k
				local inv = 1 / math.max(sg.len, 1e-6)
				tz, ty = (sg.z1 - sg.z0) * inv, (sg.y1 - sg.y0) * inv
			else
				local a = sg.a0 + s / sg.r
				pz = sg.cz + sg.r * math.cos(a)
				py = sg.cy + sg.r * math.sin(a)
				tz, ty = -math.sin(a), math.cos(a)
			end
			break
		end
		s -= sg.len
	end
	-- X — вправо, Y — внутрь петли, Z = X × Y
	local up = Vector3.new(0, tz, -ty)
	local pos = Vector3.new(x, py, pz) + up * (lift or 0)
	return CFrame.fromMatrix(pos, Vector3.xAxis, up)
end

Wg.setCharHidden = function(char, on)
	for _, p in ipairs(char:GetDescendants()) do
		if p:IsA("BasePart") or p:IsA("Decal") then p.LocalTransparencyModifier = on and 1 or 0 end
	end
end

-- Седок в полёте. Настоящий персонаж приварен к невидимому серверному самолёту и движется рывками сети,
-- поэтому прячем его, а в плавную копию самолёта сажаем его же копию — она движется вместе с ней.
Wg.seatDummy = function(char, seat, seatVis, visual)
	local was = char.Archivable
	char.Archivable = true
	local ok, m = pcall(function() return char:Clone() end)
	char.Archivable = was
	if not ok or not m then return nil end
	local delta = seatVis * seat.CFrame:Inverse()
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("JointInstance") or d:IsA("Constraint")
			or d:IsA("WeldConstraint") or d:IsA("ForceField") or d:IsA("BillboardGui") then
			d:Destroy()
		elseif d:IsA("Humanoid") then
			d.RequiresNeck = false
			d.BreakJointsOnDeath = false
			d.EvaluateStateMachine = false
			d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false
			d.CFrame = delta * d.CFrame
			d.LocalTransparencyModifier = 0
		end
	end
	m.Name = "Rider"
	m.Parent = visual
	return m
end

local function syncSeatedToVisual(pl, cache, shown)
	cache.riders = cache.riders or {}
	cache.dummies = cache.dummies or {}
	local seen = {}
	local isCar = pl:GetAttribute("FCCar") == true
	-- кресла ищем раз в полсекунды, а не перебираем все детали самолёта каждый кадр
	if not cache.seats or os.clock() > (cache.seatsAt or 0) then
		cache.seatsAt = os.clock() + 0.5
		cache.seats = {}
		for _, d in ipairs(pl:GetDescendants()) do
			if d:IsA("VehicleSeat") or d:IsA("Seat") then table.insert(cache.seats, d) end
		end
	end
	for _, d in ipairs(cache.seats) do
		local hum = d.Parent and d.Occupant
		local char = hum and hum.Parent
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp then
			seen[char] = true
			-- машина, вертолёт, открытая кабина: седока просто прячем
			local hideRider = d:GetAttribute("FCHideRider") == true or pl:GetAttribute("FCHeli") == true or isCar
			if hideRider then
				Wg.setCharHidden(char, true)
				cache.riders[char] = cache.riders[char] or os.clock()
			else
				cache.riders[char] = cache.riders[char] or os.clock()
				local dummy = cache.dummies[char]
				if dummy and dummy.Parent ~= cache.visual then dummy = nil end
				-- даём анимации посадки закончиться, чтобы копия уже сидела
				if not dummy and cache.visual and os.clock() - cache.riders[char] > 0.8 then
					dummy = Wg.seatDummy(char, d, shown * pl:GetPivot():ToObjectSpace(d.CFrame), cache.visual)
				end
				cache.dummies[char] = dummy
				if dummy then Wg.setCharHidden(char, true) end
			end
		end
	end
	for char in pairs(cache.riders) do
		if not seen[char] then
			cache.riders[char] = nil
			if cache.dummies[char] then
				cache.dummies[char]:Destroy()
				cache.dummies[char] = nil
			end
			if char.Parent then Wg.setCharHidden(char, false) end
		end
	end
end

local function onPose(pl, cf, vel)
	if typeof(pl) ~= "Instance" or typeof(cf) ~= "CFrame" then return end
	-- ambient в Workspace/AmbientAir двигается на сервере без визуал-клона — не прячем
	if pl:GetAttribute("IsAmbient") == true then return end
	if pl:GetAttribute("State") == "КРУШЕНИЕ" then
		local c = planeSmooth[pl]
		if c then clearVisual(c) end
		planeSmooth[pl] = nil
		return
	end
	local cache = planeSmooth[pl]
	if not cache then
		cache = { cf = cf, vel = Vector3.zero, at = os.clock(), shown = cf }
		planeSmooth[pl] = cache
	end
	cache.cf = cf
	cache.vel = typeof(vel) == "Vector3" and vel or Vector3.zero
	cache.at = os.clock()
	if (cache.shown.Position - cf.Position).Magnitude > 80 then
		cache.shown = cf
	end
	ensureVisual(pl, cache)
	-- копия не знает про шасси сервера: прячем/показываем колёса сами
	local down = pl:GetAttribute("Gear") ~= "UP"
	if cache.gearVis and cache.gearShown ~= down then
		cache.gearShown = down
		for _, g in ipairs(cache.gearVis) do
			if g[1].Parent then g[1].Transparency = down and g[2] or 1 end
		end
	end
end
if PoseEvent then
	PoseEvent.OnClientEvent:Connect(onPose)
end

-- вмятины: детали у места удара (в системе машины, начало — низ по центру) вдавливаются внутрь
Wg.dentCF = function(rel, p, s, part)
	local R = 3 + s * 3
	local d = (rel.Position - p).Magnitude
	if d >= R or not part or part.Transparency >= 0.95 then return nil end
	local k = 1 - d / R
	local n = (part:GetAttribute("FCDents") or 0)
	if n < 3 then
		part:SetAttribute("FCDents", n + 1)
		part.Color = part.Color:Lerp(Color3.fromRGB(35, 35, 35), 0.12 * k)
	end
	-- крупные панели и цельные меши не двигаем, только темнеют
	if math.max(part.Size.X, part.Size.Y, part.Size.Z) > R * 1.6 then return nil end
	local inward = Vector3.new(-p.X, 0, -p.Z)
	inward = inward.Magnitude > 0.1 and inward.Unit or Vector3.new(0, -1, 0)
	local depth = (0.3 + s * 0.8) * k
	local a = 0.25 * k
	return CFrame.new(rel.Position + inward * depth) * (rel - rel.Position)
		* CFrame.Angles((math.random() - 0.5) * a, (math.random() - 0.5) * a, (math.random() - 0.5) * a)
end

Wg.dentDebris = function(pos, s, ref)
	for _ = 1, math.floor(2 + s * 3) do
		local b = Instance.new("Part")
		b.Size = Vector3.new(0.3 + math.random() * 0.5, 0.15, 0.3 + math.random() * 0.5)
		b.Color = ref and ref.Color or Color3.fromRGB(90, 90, 90)
		b.Material = Enum.Material.Metal
		b.CanQuery, b.CanTouch = false, false
		b.CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		b.AssemblyLinearVelocity = Vector3.new(math.random(-14, 14), 10 + math.random() * 14, math.random(-14, 14))
		b.Parent = visualsFolder
		game:GetService("Debris"):AddItem(b, 3)
	end
end

if DentEvent then
	DentEvent.OnClientEvent:Connect(function(pl, p, s)
		if typeof(pl) ~= "Instance" or typeof(p) ~= "Vector3" or type(s) ~= "number" then return end
		local cache = planeSmooth[pl]
		local vis = cache and cache.visual
		if not (vis and vis.Parent) then return end
		local base = cache.shown
		local first
		for _, d in ipairs(vis:GetDescendants()) do
			if d:IsA("BasePart") and d:GetAttribute("FCWheelHub") == nil then
				local nc = Wg.dentCF(base:ToObjectSpace(d.CFrame), p, s, d)
				if nc then
					d.CFrame = base * nc
					first = first or d
				end
			end
		end
		Wg.dentDebris(base * p, s, first)
	end)
end

local function smoothPlanes(dt, integrate)
	for pl, cache in pairs(planeSmooth) do
		if not pl.Parent or pl:GetAttribute("State") == "КРУШЕНИЕ" then
			clearVisual(cache)
			planeSmooth[pl] = nil
			continue
		end
		ensureVisual(pl, cache)
		if integrate and dt > 0 then
			local coast = cache.shown + cache.vel * dt
			local age = math.clamp(os.clock() - cache.at, 0, 0.2)
			local target = cache.cf + cache.vel * age
			local err = (coast.Position - target.Position).Magnitude
			local isCar = pl:GetAttribute("FCCar") == true
			-- у машин мягче догоняем позу — меньше дёрганья кузова
			local rate = isCar and ((err > 16) and 11 or 5.5) or ((err > 20) and 14 or 8)
			cache.shown = coast:Lerp(target, 1 - math.exp(-rate * dt))
		end
		if cache.visual and cache.visual.Parent then
			cache.visual:PivotTo(cache.shown)
			-- колёса катятся: угол = пройденный путь / радиус
			local rolling = (cache.wheels and #cache.wheels > 0) or (cache.tracks and #cache.tracks > 0)
			if rolling then
				local lost = pl:GetAttribute("FCLostWheels") or ""
				if lost ~= cache.lostW then
					cache.lostW = lost
					cache.dropped = cache.dropped or {}
					local set = {}
					for id in string.gmatch(lost, "%d+") do set[tonumber(id)] = true end
					for _, w in ipairs(cache.wheels) do
						local id = w[1]:GetAttribute("FCWheel")
						if set[id] then
							w.gone = true
							w[1].Transparency = 1
							if not cache.dropped[id] then
								cache.dropped[id] = true
								local debris = Instance.new("Part")
								debris.Name = "LostWheel"
								debris.Shape = Enum.PartType.Cylinder
								debris.Size = Vector3.new(0.7, (w[4] or 1.5) * 2, (w[4] or 1.5) * 2)
								debris.Color = Color3.fromRGB(25, 25, 28)
								debris.Material = Enum.Material.SmoothPlastic
								debris.CFrame = w[1].CFrame
								debris.CanCollide = true
								debris.Parent = workspace
								debris.AssemblyLinearVelocity = (cache.vel or Vector3.zero) + Vector3.new(math.random(-8, 8), 20, math.random(-8, 8))
								debris.AssemblyAngularVelocity = Vector3.new(math.random(-6, 6), 2, math.random(-6, 6))
								game:GetService("Debris"):AddItem(debris, 5)
							end
						end
					end
				end
				if dt > 0 then
					cache.wheelDist += cache.vel:Dot(cache.shown.LookVector) * dt
				end
				local wp, wc = {}, {}
				for _, w in ipairs(cache.wheels) do
					if not w.gone then
						table.insert(wp, w[1])
						table.insert(wc, cache.shown * w[3] * CFrame.Angles(-cache.wheelDist / w[4], 0, 0) * w[3]:Inverse() * w[2])
					end
				end
				if #wp > 0 then
					workspace:BulkMoveTo(wp, wc, Enum.BulkMoveMode.FireCFrameChanged)
				end
				if cache.tracks and #cache.tracks > 0 then
					local tp2, tc2 = {}, {}
					local shift = cache.wheelDist or 0
					for _, t in ipairs(cache.tracks) do
						table.insert(tp2, t[1])
						if t.loop then
							table.insert(tc2, cache.shown * Wg.trackCF(t.loop, t[4] + shift, t[2], t.lift))
						else
							local span = t[6] - t[5]
							if span < 1 then span = 1 end
							local z = t[5] + (t[4] - t[5] + shift) % span
							table.insert(tc2, cache.shown * CFrame.new(t[2], t[3], z))
						end
					end
					workspace:BulkMoveTo(tp2, tc2, Enum.BulkMoveMode.FireCFrameChanged)
				end
			end
			local tp = cache.turretPivot
			if tp and cache.visual then
				local yawT, pitchT
				if pl.Name == player.Name and Wg.tankYaw then
					yawT, pitchT = Wg.tankYaw, Wg.tankPitch or 0
				else
					yawT = pl:GetAttribute("TurretYaw") or 0
					pitchT = pl:GetAttribute("TurretPitch") or 0
				end
				local yawCF = CFrame.new(tp) * CFrame.Angles(0, yawT, 0) * CFrame.new(-tp)
				local br = cache.gunBreech or tp
				local axis = Vector3.xAxis
				if cache.muzzle then
					local fwd = Vector3.new(cache.muzzle.X - br.X, 0, cache.muzzle.Z - br.Z)
					if fwd.Magnitude > 0.2 then
						local ax = fwd.Unit:Cross(Vector3.yAxis)
						if ax.Magnitude > 0.1 then axis = ax.Unit end
					end
				end
				local gunCF = yawCF * CFrame.new(br) * CFrame.fromAxisAngle(axis, pitchT) * CFrame.new(-br)
				local mp, mc = {}, {}
				for _, t in ipairs(cache.turret or {}) do
					table.insert(mp, t[1])
					table.insert(mc, cache.shown * yawCF * t[2])
				end
				for _, t in ipairs(cache.gun or {}) do
					table.insert(mp, t[1])
					table.insert(mc, cache.shown * gunCF * t[2])
				end
				if #mp > 0 then
					workspace:BulkMoveTo(mp, mc, Enum.BulkMoveMode.FireCFrameChanged)
				end
				if pl.Name == player.Name and Wg.tankAim and Wg.showAim then Wg.showAim(pl, cache.shown, yawT, pitchT) end
			end
			hideServerPlane(pl, cache)
			syncSeatedToVisual(pl, cache, cache.shown)
			-- фары: сервер ставит атрибут FCHeadlights, два прожектора рисуем на копии спереди
			if cache.visual and (pl:GetAttribute("FCHeadlights") == true or cache.lamps) then
				if not cache.lamps then
					cache.lamps = {}
					local piv = cache.visual:GetPivot()
					local bcf, bsz = cache.visual:GetBoundingBox()
					local minZ, maxX, minY, maxY = math.huge, 0, math.huge, -math.huge
					for _, cx in ipairs({ -1, 1 }) do
						for _, cy in ipairs({ -1, 1 }) do
							for _, cz in ipairs({ -1, 1 }) do
								local lp = piv:PointToObjectSpace((bcf * CFrame.new(cx * bsz.X / 2, cy * bsz.Y / 2, cz * bsz.Z / 2)).Position)
								minZ, maxX = math.min(minZ, lp.Z), math.max(maxX, math.abs(lp.X))
								minY, maxY = math.min(minY, lp.Y), math.max(maxY, lp.Y)
							end
						end
					end
					for _, sx in ipairs({ -1, 1 }) do
						local q = Instance.new("Part")
						q.Name = "Headlamp"
						q.Size = Vector3.new(0.9, 0.5, 0.2)
						q.Material, q.Color = Enum.Material.Neon, Color3.fromRGB(255, 248, 220)
						q.Anchored, q.CanCollide, q.CanQuery, q.CanTouch, q.CastShadow = true, false, false, false, false
						q.CFrame = piv * CFrame.new(sx * maxX * 0.62, minY + (maxY - minY) * 0.33, minZ - 0.05)
						local spot = Instance.new("SpotLight")
						spot.Face, spot.Range, spot.Angle, spot.Brightness, spot.Shadows = Enum.NormalId.Front, 70, 55, 5, false
						spot.Color = Color3.fromRGB(255, 244, 214)
						spot.Parent = q
						q.Parent = cache.visual
						table.insert(cache.lamps, { q, spot })
					end
				end
				local lit = pl:GetAttribute("FCHeadlights") == true
				for _, l in ipairs(cache.lamps) do
					l[1].Transparency = lit and 0 or 1
					l[2].Enabled = lit
				end
			end
			local on = pl:GetAttribute("Siren") == true
			local drivingVis = pl:GetAttribute("FCCar") == true
			local wantBars = drivingVis or pl:GetAttribute("FCHasLights") == true
			local hasBar = false
			if cache.beacons then
				for _, b in ipairs(cache.beacons) do
					if b[1].Name == "Lightbar" then hasBar = true break end
				end
			end
			if wantBars and cache.visual and not cache.barMade and not hasBar then
				cache.barMade = true
				cache.beacons = cache.beacons or {}
				local boxCF, boxSize = cache.visual:GetBoundingBox()
				for n, col0 in ipairs({ Color3.fromRGB(30, 80, 255), Color3.fromRGB(255, 30, 40) }) do
					local bar = Instance.new("Part")
					bar.Name = "Lightbar"
					bar.Size = Vector3.new(0.85, 0.4, 1.1)
					bar.Material = Enum.Material.Neon
					bar.Color = col0
					bar.Anchored = true
					bar.CanCollide = false
					bar.CanQuery = false
					bar.CanTouch = false
					bar.Transparency = 1
					bar.CFrame = boxCF * CFrame.new((n == 1 and -1 or 1) * 0.95, boxSize.Y * 0.5 + 0.35, 0)
					local lamp = Instance.new("PointLight")
					lamp.Brightness = 5
					lamp.Range = 26
					lamp.Color = col0
					lamp.Enabled = false
					lamp.Parent = bar
					bar.Parent = cache.visual
					table.insert(cache.beacons, { bar, 1, lamp, Enum.Material.Neon })
				end
			elseif wantBars then
				cache.barMade = true
			end
			if cache.beacons and #cache.beacons > 0 then
				local ph = math.floor(os.clock() * 4)
				local RED = Color3.fromRGB(255, 30, 40)
				local BLUE = Color3.fromRGB(30, 80, 255)
				for i, b in ipairs(cache.beacons) do
					local lit = on and ((i + ph) % 2 == 0)
					local col = (i % 2 == 0) and RED or BLUE
					if b[1].Parent then
						b[1].Transparency = lit and 0 or math.max(b[2], 0.82)
						b[1].Material = lit and Enum.Material.Neon or (b[4] or b[1].Material)
						if lit then b[1].Color = col end
					end
					if b[3] then
						b[3].Color = col
						b[3].Brightness = 5
						b[3].Range = 26
						b[3].Enabled = lit
					end
				end
			end
			if on and not cache.sirenSnd and cache.visual then
				local src = pl:FindFirstChild("FCSiren", true)
				if src then
					local c = src:Clone()
					c.Parent = cache.visual
					cache.sirenSnd = c
				end
			end
			if cache.sirenSnd then
				if on and not cache.sirenSnd.IsPlaying then Wg.loadSound(cache.sirenSnd):Play()
				elseif not on and cache.sirenSnd.IsPlaying then cache.sirenSnd:Stop() end
			end
		else
			-- пока копия строится — хотя бы двигаем оригинал
			pl:PivotTo(cache.shown)
		end
	end
end

RunService:BindToRenderStep("FlyCrashSmooth", Enum.RenderPriority.Camera.Value - 1, function(dt)
	smoothPlanes(dt, true)
end)
RunService:BindToRenderStep("FlyCrashSmoothLast", Enum.RenderPriority.Last.Value, function()
	smoothPlanes(0, false)
end)

do
	local RANGE = 6500
	local ISLE = Vector3.new(4900, 0, 0)
	local COAST = 3000
	local map = make("Frame", {
		Visible = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.55, 0),
		Size = UDim2.fromOffset(240, 270), BackgroundTransparency = 1, ZIndex = 24,
	}, gui)
	-- на телефоне компас мельче и внизу по центру, между стиками: справа его закрывали кнопки
	do -- отдельный блок: в этой части файла локальных переменных почти предел (200)
		local mapScale = make("UIScale", { Scale = 1 }, map)
		local function placeMap()
			local vp = camera.ViewportSize
			local phone = UserInputService.TouchEnabled and (vp.X < 700 or vp.Y < 520)
			mapScale.Scale = phone and 0.52 or 1
			map.AnchorPoint = phone and Vector2.new(0.5, 1) or Vector2.new(1, 0.5)
			map.Position = phone and UDim2.new(0.5, 0, 1, -4) or UDim2.new(1, -18, 0.55, 0)
		end
		placeMap()
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(placeMap)
	end
	local head = label(map, {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(80, 18),
		Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center,
		Text = "0", ZIndex = 26,
	})
	local disc = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 20), Size = UDim2.fromOffset(220, 220),
		BackgroundColor3 = Color3.fromRGB(18, 22, 18), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 24,
	}, map)
	corner(disc, 110)
	local chart = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.74, 0.74), BackgroundColor3 = Color3.fromRGB(34, 98, 142),
		BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 25,
	}, disc)
	corner(chart, 90)
	local land = make("Frame", {
		AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = Color3.fromRGB(78, 118, 52),
		BorderSizePixel = 0, ZIndex = 25,
	}, chart)
	local shore = make("Frame", {
		AnchorPoint = Vector2.new(0, 0.5), BackgroundColor3 = Color3.fromRGB(214, 196, 132),
		BorderSizePixel = 0, ZIndex = 26,
	}, chart)
	local isle = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(126, 168, 78),
		BorderSizePixel = 0, ZIndex = 26,
	}, chart)
	corner(isle, 40)
	local city = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(168, 150, 112),
		BorderSizePixel = 0, ZIndex = 27,
	}, chart)
	corner(city, 2)
	local function strip()
		return make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(46, 48, 52),
			BorderSizePixel = 0, ZIndex = 28,
		}, chart)
	end
	local homeRun, cityRun = strip(), strip()
	local function tag(text, color)
		local t = label(chart, {
			AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(76, 14),
			Font = Enum.Font.GothamBlack, TextSize = 11, TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Center, Text = text, ZIndex = 29,
		})
		make("UIStroke", { Color = Color3.fromRGB(8, 14, 10), Thickness = 1, Transparency = 0.15 }, t)
		return t
	end
	local cityTag = tag("ГОРОД", Color3.fromRGB(255, 214, 90))
	local isleTag = tag("ОСТРОВ", Color3.fromRGB(226, 242, 186))
	local baseTag = tag("БАЗА", Color3.fromRGB(255, 90, 70))
	local basePad = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(90, 96, 70),
		BorderSizePixel = 0, ZIndex = 27,
	}, chart)
	local function pin(parent, size)
		local f = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1, ZIndex = 31,
		}, parent)
		return f
	end
	local flag = pin(chart, 12)
	make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(8, 8), BackgroundColor3 = Color3.fromRGB(255, 220, 80),
		BorderSizePixel = 0, ZIndex = 27,
	}, flag)
	local home = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(8, 12),
		BackgroundColor3 = Color3.fromRGB(230, 230, 230), BorderSizePixel = 0, ZIndex = 31,
	}, chart)
	local arrow = label(disc, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(28, 28),
		Font = Enum.Font.GothamBlack, TextSize = 22, 		TextColor3 = Color3.fromRGB(80, 230, 255),
		TextXAlignment = Enum.TextXAlignment.Center, Text = "▲", ZIndex = 32,
	})
	make("ImageLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Image = "rbxassetid://77422533019514", ScaleType = Enum.ScaleType.Stretch, ZIndex = 30,
	}, disc)
	local cap = label(map, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.new(1, 0, 0, 18),
		Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = C.yellow,
		TextXAlignment = Enum.TextXAlignment.Center, Text = "", ZIndex = 26,
	})
	local function spot(frame, world, px, pz, half, ox, oy)
		local sx = (world.X - px) / RANGE * half
		local sy = (world.Z - pz) / RANGE * half
		local mag = math.sqrt(sx * sx + sy * sy)
		local rim = half * 0.9
		if mag > rim then
			sx, sy = sx / mag * rim, sy / mag * rim
		end
		frame.Position = UDim2.new(0.5, sx + (ox or 0), 0.5, sy + (oy or 0))
	end
	Wg.navMap = map
	map.Name = "NavMap"
	function Wg.updateNav(pivot, pax)
		local pos = pivot.Position
		local look = pivot.LookVector
		local half = chart.AbsoluteSize.X * 0.5
		if half < 20 then half = 80 end
		local yaw = math.deg(math.atan2(look.X, -look.Z))
		arrow.Rotation = yaw
		head.Text = tostring(math.floor((yaw % 360 + 360) % 360 + 0.5))
		local function px(studs)
			return (studs / RANGE) * half
		end
		local coast = (COAST - pos.X) / RANGE * half
		land.Position = UDim2.new(0.5, coast, 0.5, 0)
		land.Size = UDim2.fromOffset(half * 5, half * 5)
		shore.Position = UDim2.new(0.5, coast, 0.5, 0)
		shore.Size = UDim2.fromOffset(3, half * 5)
		local iw = math.max(12, px(820))
		local ih = math.max(16, px(1980))
		isle.Size = UDim2.fromOffset(iw, ih)
		spot(isle, ISLE, pos.X, pos.Z, half)
		spot(isleTag, ISLE, pos.X, pos.Z, half, 0, -ih * 0.5 - 1)
		local cw, ch = math.max(10, px(1200)), math.max(12, px(1400))
		city.Size = UDim2.fromOffset(cw, ch)
		local cityAt = Vector3.new(-2750, 0, 2855)
		spot(city, cityAt, pos.X, pos.Z, half)
		spot(cityTag, cityAt, pos.X, pos.Z, half, 0, -ch * 0.5 - 1)
		local bw, bh = math.max(8, px(500)), math.max(10, px(680))
		basePad.Size = UDim2.fromOffset(bw, bh)
		local baseAt = Vector3.new(-2400, 0, -2200)
		spot(basePad, baseAt, pos.X, pos.Z, half)
		spot(baseTag, baseAt, pos.X, pos.Z, half, 0, -bh * 0.5 - 1)
		homeRun.Size = UDim2.fromOffset(3, math.max(8, px(1100)))
		spot(homeRun, Vector3.new(20, 0, 250), pos.X, pos.Z, half)
		cityRun.Size = UDim2.fromOffset(3, math.max(10, px(1600)))
		spot(cityRun, Vector3.new(-1900, 0, 3050), pos.X, pos.Z, half)
		local safe = workspace:FindFirstChild("SafeZone", true)
		local port = workspace:FindFirstChild("PassengerZone", true)
		local goal = (pax > 0 and safe) or port or safe
		local other = (goal == safe) and port or safe
		if goal then spot(flag, goal.Position, pos.X, pos.Z, half) end
		flag.Visible = goal ~= nil
		if other and other ~= goal then
			spot(home, other.Position, pos.X, pos.Z, half)
			home.Visible = true
		else
			home.Visible = false
		end
		if goal then
			local d = (Vector3.new(goal.Position.X, 0, goal.Position.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude
			local km = d * Shared.REAL_M / 1000 * 3
			cap.Text = (pax > 0 and "ОСТРОВ  " or "АЭРОПОРТ  ") .. ("%.1f км"):format(km)
		else
			cap.Text = ""
		end
	end
end

RunService.RenderStepped:Connect(function(dt)
	-- ангар: вращаем самолёт и ставим камеру
	if hangarOpen then
		if Wg.navMap then Wg.navMap.Visible = false end
		local t = curTemplate()
		previewAngle += dt * 0.25
		if preview and t then
			local heliLift = (t:GetAttribute("FCHeli") == true) and 4 or 0
			local base = displayPart.CFrame * CFrame.new(0, displayPart.Size.Y / 2 + heliLift, 0)
			preview:PivotTo(base * CFrame.Angles(0, previewAngle, 0))
			local size = math.max(t:GetAttribute("FCLength") or 40, t:GetAttribute("FCSpan") or 40)
			local h = t:GetAttribute("FCHeight") or 10
			local target = base.Position + Vector3.new(0, h * 0.45, 0)
			local dir = (camPart.Position - displayPart.Position).Unit
			camera.CFrame = CFrame.lookAt(target + dir * (size * 0.95 + 12), target)
		else
			camera.CFrame = camPart.CFrame
		end
		return
	end

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	local pl = myPlane(seat)
	local isPilot = seat ~= nil and seat:IsA("VehicleSeat") and seat:GetAttribute("FCPilot") == true
	local seatedInPlane = seat ~= nil and seat:IsDescendantOf(flightsFolder) and pl ~= nil

	hud.Visible = seatedInPlane
	local engN = 0
	if pl then
		engN = pl:GetAttribute("FCEngineCount") or 1
	else
		for _, other in ipairs(flightsFolder:GetChildren()) do
			engN = math.max(engN, other:GetAttribute("FCEngineCount") or 0)
		end
	end
	showEngines(engN)
	local carChaos = pl ~= nil and pl:GetAttribute("FCCar") == true
	if Wg.chaosIsCar ~= carChaos then
		Wg.chaosIsCar = carChaos
		if Wg.setChaosCar then Wg.setChaosCar(carChaos) end
	end
	Wg.everRideNow = seatedInPlane
	-- кто сидит в самолёте, тому подсказки «Сесть пассажиром» не нужны
	ProximityPromptService.Enabled = not seatedInPlane
	if seatedInPlane then
		if not inPlaneCam or camera.CameraType ~= Enum.CameraType.Scriptable then
			inPlaneCam = true
			camCF = nil
			camera.CameraType = Enum.CameraType.Scriptable
		end
		updatePlaneCam(pl, dt)
	elseif inPlaneCam then
		inPlaneCam = false
		rmb = false
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
		if hum then camera.CameraSubject = hum end
		Wg.setFootZoom()
	end
	if seatedInPlane and pl then
		local spd = pl:GetAttribute("Speed") or 0
		local alt = pl:GetAttribute("Altitude") or 0
		local st = pl:GetAttribute("State") or "НА ЗЕМЛЕ"
		local stall = pl:GetAttribute("StallKmh") or 0
		local carNow = pl:GetAttribute("FCCar") == true
		if Wg.carHud ~= carNow then
			Wg.carHud = carNow
			for _, w in ipairs({ Wg.altL, Wg.thrL, Wg.gearL }) do
				w.Parent.Visible = not carNow
			end
			-- тангаж, вертикальная скорость и состояние ребёнку не нужны: посадку ведёт своя табличка
			for _, w in ipairs({ Wg.pitchL, Wg.vsL, Wg.stateL }) do w.Parent.Visible = false end
			Wg.stallNeedL.Visible = not carNow
			if carNow then
				hud.Size = UDim2.fromOffset(280, 72)
				hud.Position = UDim2.new(0.5, -140, 0, 36)
				Wg.speedL.Parent.Size = UDim2.fromOffset(260, 68)
				Wg.speedL.TextSize = 42
				Wg.speedL.Position = UDim2.new(0, 12, 0, 18)
			else
				hud.Size = UDim2.new(0, 780, 0, 56)
				hud.Position = UDim2.new(0.5, -390, 0, 44)
				Wg.speedL.Parent.Size = UDim2.new(0, 110, 1, 8)
				Wg.speedL.TextSize = 20
				Wg.speedL.Position = UDim2.new(0, 10, 0, 20)
			end
		end
		Wg.speedL.Text = spd .. " км/ч"
		if stall > 0 then
			Wg.stallNeedL.Text = ("не ниже %d"):format(stall)
			if st == "СВАЛИВАНИЕ" or (not (st == "НА ЗЕМЛЕ") and spd < stall) then
				Wg.speedL.TextColor3 = C.red
				Wg.stallNeedL.TextColor3 = C.red
			elseif st ~= "НА ЗЕМЛЕ" and spd < stall * 1.15 then
				Wg.speedL.TextColor3 = C.yellow
				Wg.stallNeedL.TextColor3 = C.yellow
			else
				Wg.speedL.TextColor3 = C.text
				Wg.stallNeedL.TextColor3 = C.dim
			end
		else
			Wg.stallNeedL.Text = ""
			Wg.speedL.TextColor3 = C.text
		end
		Wg.altL.Text = alt .. " м"
		Wg.pitchL.Text = tostring(pl:GetAttribute("Pitch") or 0) .. "°"
		Wg.stateL.Text = st
		Wg.stateL.TextColor3 = stateColors[st] or C.text
		if not isPilot then Wg.thrL.Text = tostring(pl:GetAttribute("Throttle") or 0) .. "%" end
		local pax, cap = pl:GetAttribute("Passengers") or 0, pl:GetAttribute("Capacity") or 0
		local wasMission = mission.Visible
		local stolen = pl:GetAttribute("Stolen") == true
		mission.Visible = (not carNow or pax > 0 or stolen or pl:GetAttribute("TaxiChase") == true)
			and not (isPhone() and uiMode ~= "foot") -- на телефоне за штурвалом место у стика; куда лететь — плашка над компасом
		if mission.Visible ~= wasMission then task.defer(layoutFlightPanels) end
		Wg.paxL.Text = ("%d / %d пассажиров"):format(pax, cap)
		Wg.paxL.TextColor3 = pax >= cap and C.green or C.text
		local safe = workspace:FindFirstChild("SafeZone", true)
		local dist = safe and (Vector3.new(safe.Position.X, 0, safe.Position.Z) - Vector3.new(pl:GetPivot().Position.X, 0, pl:GetPivot().Position.Z)).Magnitude or 0
		local km = dist * Shared.REAL_M / 1000 * 3
		local carNow = pl:GetAttribute("FCCar") == true
		if carNow then
			local where = pl:GetAttribute("TaxiWhere") or ""
			local chase = pl:GetAttribute("TaxiChase") == true
			if chase then
				Wg.goalL.Text = "В салоне преступник. Полиция сзади — не стой, пока не оторвёшься, или ссади его на остановке."
			elseif pax > 0 then
				Wg.goalL.Text = where ~= "" and ("Вези на остановку «" .. where .. "» и остановись.") or "Вези пассажиров до их остановки и остановись."
			elseif stolen and pl:GetAttribute("Wanted") then
				local red = math.floor(os.clock() * 4) % 2 == 0
				local bust = pl:GetAttribute("Busting") or 0
				Wg.paxL.Text = "ПОЛИЦИЯ!"
				Wg.paxL.TextColor3 = red and C.red or C.blue
				Wg.goalL.Text = bust > 0 and ("ЛОВЯТ: %d%% — ЖМИ ГАЗ!"):format(bust * 100)
					or ("Оторвись или продержись ещё %d с. Не останавливайся!"):format(pl:GetAttribute("Wanted"))
			elseif stolen then
				Wg.paxL.Text = "УГНАНА"
				Wg.paxL.TextColor3 = C.yellow
				Wg.goalL.Text = "Вези к барыге: жёлтая площадка у гаража. Целую берёт дороже."
			else
				Wg.goalL.Text = ""
			end
		elseif dist < 900 then
			Wg.goalL.Text = pax > 0 and "Ты в убежище! Сядь и остановись — пассажиры выйдут и заплатят." or "Ты в убежище. Лети обратно в аэропорт за новыми пассажирами."
		elseif pax == 0 then
			Wg.goalL.Text = (st == "НА ЗЕМЛЕ") and "Стой на месте — пассажиры бегут к самолёту. Не подпускай зомби!" or "Вернись в аэропорт и сядь — там ждут пассажиры."
		elseif pax < cap and st == "НА ЗЕМЛЕ" then
			Wg.goalL.Text = "Пассажиры садятся. Ждать ещё или взлетать, пока не пришла орда?"
		else
			Wg.goalL.Text = "Лети на остров-убежище на востоке (зелёный маяк) и сядь там."
		end
		Wg.goalL.Text = Wg.foe(Wg.goalL.Text)
		-- опасность: орда и зомби у самолёта
		local zn = pl:GetAttribute("ZombiesNear") or 0
		local hin = pl:GetAttribute("HordeIn") or -1
		local blink = (math.floor(os.clock() * 3) % 2 == 0)
		if zn > 0 and st == "НА ЗЕМЛЕ" then
			Wg.dangerL.Text = Wg.foe(("ЗОМБИ У САМОЛЁТА: %d — ВЗЛЕТАЙ!"):format(zn))
			Wg.dangerL.TextColor3 = blink and C.red or C.white
		elseif hin >= 0 then
			Wg.dangerL.Text = Wg.foe(("ОРДА ЧЕРЕЗ %d С"):format(hin))
			Wg.dangerL.TextColor3 = (hin <= 10 and blink) and C.red or C.yellow
		else
			Wg.dangerL.Text = ""
		end
		do
			local ls = player:FindFirstChild("leaderstats")
			local zk = ls and ls:FindFirstChild("Зомби")
			local zl = workspace:FindFirstChild("ZombiesLive")
			local gN = workspace:GetAttribute("BaseGuardCount") or 0
			local gMax = workspace:GetAttribute("BaseGuardMax") or 0
			local gIn = workspace:GetAttribute("BaseGuardIn") or -1
			local baseTxt = ""
			if gMax > 0 then
				if gIn >= 0 then
					baseTxt = ("  ·  база %d/%d через %dс"):format(gN, gMax, gIn)
				else
					baseTxt = ("  ·  база %d/%d"):format(gN, gMax)
				end
			end
			Wg.zombL.Visible = Wg.menuOpen()
			Wg.zombL.Text = Wg.foe(("Зомби убито: %d  ·  на карте: %d%s"):format(zk and zk.Value or 0, zl and #zl:GetChildren() or 0, baseTxt))
		end
		local hull = pl:GetAttribute("Hull") or 100
		Wg.hullBox.Visible = hull < 100 and hull > 0 -- 0% — самолёт уже разбит, плашка не нужна
		if hull < 100 then
			local k = math.clamp(hull / 100, 0, 1)
			Wg.hullFill.Size = UDim2.new(k, -8 * k, 1, -8)
			Wg.hullFill.BackgroundColor3 = k > 0.5 and C.green or (k > 0.25 and C.yellow or C.red)
			local hit = zn > 0 and st == "НА ЗЕМЛЕ"
			Wg.hullL.Text = hit and Wg.foe(("КОРПУС %d%% — ЗОМБИ ЛОМАЮТ!"):format(hull)) or ("КОРПУС %d%%"):format(hull)
			Wg.hullL.TextColor3 = C.white
			Wg.hullStroke.Color = (hit and blink) and C.red or C.line
		end
		if pl:GetAttribute("FCCar") == true then
			if pl:GetAttribute("TaxiChase") == true then
				Wg.distL.Text = "ПОЛИЦИЯ СЗАДИ"
				Wg.distL.TextColor3 = C.red
			elseif pax > 0 then
				Wg.distL.Text = ("В салоне: %d"):format(pax)
				Wg.distL.TextColor3 = C.yellow
			else
				Wg.distL.Text = ""
			end
		elseif pax > 0 then
			Wg.distL.Text = ("До убежища: %.1f км"):format(km)
			Wg.distL.TextColor3 = C.text
		else
			local home = workspace:FindFirstChild("PassengerZone", true)
			local hd = home and (Vector3.new(home.Position.X, 0, home.Position.Z) - Vector3.new(pl:GetPivot().Position.X, 0, pl:GetPivot().Position.Z)).Magnitude or 0
			Wg.distL.Text = ("До пассажиров: %.1f км"):format(hd * Shared.REAL_M / 1000 * 3)
			Wg.distL.TextColor3 = C.text
		end
		if Wg.navMap then
			local carNow = pl:GetAttribute("FCCar") == true
			Wg.navMap.Visible = not carNow and player:GetAttribute("FCChatOpen") ~= true -- открытый чат стоит на месте карты
				and not Wg.isPhoneNow() -- на телефоне компаса нет: куда лететь, показывает плашка внизу
			if not carNow then Wg.updateNav(pl:GetPivot(), pax) end
		end
	else
		Wg.hullBox.Visible = false
		if Wg.navMap then Wg.navMap.Visible = false end
		if mission.Visible then
			mission.Visible = false
			task.defer(layoutFlightPanels)
		end
		if Wg.landPanel then Wg.landPanel.Visible = false end
	end

	if isPilot ~= wasPilot then
		wasPilot = isPilot
		coach.Visible = false
		auto = false
		layoutPilotUI()
		Wg.rightPad.Visible = isPilot and (Wg.rightPad.Visible or not isTouch())
		Wg.leftPad.Visible = isPilot and isTouch()
		controls.Visible = isPilot and not isTouch()
		setJumpBlock(isPilot)
		for k in pairs(held) do held[k] = false end -- кнопка, зажатая при выходе, не остаётся нажатой до следующей посадки
		Wg.touchSteerHeld, Wg.touchLookHeld = false, false
		Wg.touchX, Wg.touchY = 0, 0
		if isPilot then
			pollGamepad()
			throttle = (pl and pl:GetAttribute("Throttle") or 0) / 100
			throttle = math.clamp(math.floor(throttle / THR_STEP + 0.5) * THR_STEP, 0, 1)
			thrDirWas, thrHoldT = 0, 0
			setPlayerControls(false)
		else
			Wg.leftPad.Visible = false
			Wg.rightPad.Visible = false
			Wg.yoke.Visible = false
			Wg.thrPanel.Visible = false
			if Wg.steerStick then
				Wg.steerStick.root.Visible = false
				Wg.gasStick.root.Visible = false
			end
			Wg.gunBtn.Visible = false
			Wg.bombBtn.Visible = false
			Wg.nukeBtn.Visible = false
			Wg.tankAim = false
			Wg.tankYaw, Wg.tankPitch = 0, 0
			setPlayerControls(true)
			refreshHangarGate()
		end
	end
	if not isPilot or not pl then
		Wg.landPanel.Visible = false -- после крушения табличка посадки оставалась на экране
		if not isPilot then
			coach.Visible = false
			if Wg.nitroBtn then Wg.nitroBtn.Visible = false end
			Wg.gunBtn.Visible = false
			Wg.bombBtn.Visible = false
			Wg.nukeBtn.Visible = false
			setJumpBlock(false)
			setPlayerControls(true)
			if not hangarOpen then applyControlMode("foot") end
			refreshHangarGate()
		end
		return
	end
	setPlayerControls(false)
	local driving = pl:GetAttribute("FCCar") == true
	local tankNow = pl:GetAttribute("FCTank") == true
	local tankTurret = tankNow and pl:GetAttribute("FCNoTurret") ~= true
	applyControlMode(driving and "car" or "plane")
	if not driving and pl:GetAttribute("FCHeli") == true then
		if not Wg.iconUI then
			Wg.exitBtn.Text = (Wg.exitBtn.AbsoluteSize.X < 160) and "ВЫЙТИ" or "ВЫЙТИ ИЗ ВЕРТОЛЁТА"
		end
	end
	if pl:GetAttribute("FCHeli") == true and Wg.steerStick and Wg.steerStick.root.Visible then
		Wg.steerStick.cap.Text = "ХОД"
		Wg.steerStick.top.Text = "ВПЕРЁД"
		Wg.steerStick.bot.Text = "НАЗАД"
		Wg.gasStick.cap.Text = "ВЫСОТА"
		Wg.gasStick.top.Text = "ВВЕРХ"
		Wg.gasStick.bot.Text = "ВНИЗ"
	end
	Wg.tankAim = tankTurret
	if tankTurret then
		if not Wg.tankTold then
			Wg.tankTold = true
			toast("Правый стик — башня. ОГОНЬ / RT / RB — выстрел.")
		end
		if Wg.gasStick and Wg.steerStick and Wg.steerStick.root.Visible then
			Wg.gasStick.root.Visible = true
			Wg.gasStick.cap.Text = "БАШНЯ"
			Wg.gasStick.top.Text = "ДУЛО ВВЕРХ"
			Wg.gasStick.mid.Text = ""
			Wg.gasStick.bot.Text = "ДУЛО ВНИЗ"
		end
	elseif tankNow then
		Wg.tankTold = false
		Wg.tankYaw, Wg.tankPitch = 0, 0
	else
		Wg.tankTold = false
	end
	if driving then
		local hasL = pl:GetAttribute("FCCar") == true or pl:GetAttribute("FCHasLights") == true
		Wg.lightsBtn.Visible = hasL and not isPadUI()
		local sirenOn = pl:GetAttribute("Siren") == true
		if Wg.iconUI and Wg.setVehCap then
			Wg.setVehCap(Wg.lightsBtn, sirenOn and "Вкл" or "Мигалка")
		else
			Wg.lightsBtn.Text = sirenOn and "МИГАЛКА ВКЛ" or "МИГАЛКА"
		end
		if Wg.nitroBtn then
			Wg.nitroBtn.Visible = isTouch()
			local mode = pl:GetAttribute("Nitro")
			local left = pl:GetAttribute("NitroLeft") or 0
			if Wg.iconUI and Wg.setVehCap then
				Wg.setVehCap(Wg.nitroBtn, (mode == "cd") and tostring(left) or "Нитро")
			else
				Wg.nitroBtn.Text = (mode == "cd") and ("НИТРО " .. left) or "НИТРО"
			end
		end
	elseif Wg.nitroBtn then
		Wg.nitroBtn.Visible = false
	end
	do -- подсказка по кнопкам: первые 12 секунд в каждом виде техники, потом только через «ЕЩЁ»
		local kind = tankNow and "tank" or (driving and "car" or (pl:GetAttribute("FCHeli") == true and "heli" or "plane"))
		if not Wg.keysSeen[kind] then
			Wg.keysSeen[kind] = true
			Wg.keysUntil = os.clock() + 12
		end
		Wg.everRode = true
	end
	controls.Visible = not isTouch() and (Wg.menuOpen() or os.clock() < Wg.keysUntil)
	if not hangarOpen then
		menuBtn.Visible = true
	end

	local st = pl:GetAttribute("State") or "НА ЗЕМЛЕ"
	local spd = pl:GetAttribute("Speed") or 0
	local alt = pl:GetAttribute("Altitude") or 0
	local pitchDeg = pl:GetAttribute("Pitch") or 0
	local vs = pl:GetAttribute("VSpeed") or 0
	Wg.vsL.Text = ("%+.1f м/с"):format(vs)
	Wg.vsL.TextColor3 = (vs < (Net:GetAttribute("SafeVS") or -20)) and C.red or C.text
	local gear = pl:GetAttribute("Gear") or "DOWN"
	local jam = pl:GetAttribute("GearJam") == true
	if pl:GetAttribute("FCCar") == true then
		local rev = pl:GetAttribute("Reverse") == true
		local lamp = pl:GetAttribute("Siren") == true and " · МИГАЛКА" or ""
		local mode = pl:GetAttribute("Nitro")
		local ntxt = (mode == "on") and " · НИТРО" or ((mode == "cd") and (" · " .. (pl:GetAttribute("NitroLeft") or 0) .. "с") or "")
		Wg.gearL.Text = (rev and "R · ЗАДНИЙ" or "D · ВПЕРЁД") .. lamp .. ntxt
		Wg.gearL.TextColor3 = rev and C.yellow or C.green
	else
		Wg.gearL.Text = jam and "ЗАКЛИНИЛО" or (gear == "DOWN" and "ВЫПУЩЕНЫ" or (gear == "UP" and "УБРАНЫ" or "—"))
		Wg.gearL.TextColor3 = jam and C.red or (gear == "DOWN" and C.green or (gear == "UP" and C.yellow or C.dim))
	end
	if st == "В ВОЗДУХЕ" or st == "СВАЛИВАНИЕ" then airTime += dt else airTime = 0 end

	local typing = UserInputService:GetFocusedTextBox() ~= nil
	local dead = 0.22
	local pitch = 0
	local thrDir = 0
	local steer = 0
	-- геймпад: левый стик = нос (Y) и поворот (X), RT/LT = газ ступенями
	-- самолёт: стик на себя — нос вверх, от себя — вниз. Вертолёт и машина: от себя — вперёд
	local stickSign = (not driving and pl:GetAttribute("FCHeli") ~= true) and -1 or 1
	if math.abs(stickY) > dead then
		pitch = stickY * stickSign
	elseif held.takeoff or held.up or (not typing and key(Enum.KeyCode.Up)) then
		pitch = 1
	elseif held.down or (not typing and key(Enum.KeyCode.Down)) then
		pitch = -1
	end
	if held.takeoff then
		thrDir = 1
	end
	local armed = pl:GetAttribute("FCArmed") == true
	local showWeap = armed and (isTouch() or not driving) and not tankNow
	Wg.gunBtn.Visible = showWeap
	Wg.bombBtn.Visible = showWeap
	Wg.nukeBtn.Visible = showWeap
	if tankNow and isTouch() then
		Wg.gunBtn.Visible = true
		Wg.gunBtn.Text = "ОГОНЬ"
		Wg.gunBtn.Parent = flightUI
		Wg.gunBtn.ZIndex = 80
		Wg.gunBtn.Position = UDim2.new(0.5, -80, 0.68, 0)
		Wg.gunBtn.Size = UDim2.fromOffset(160, 76)
	end
	local hint = pl:GetAttribute("FCHeli") == true and "heli" or armed
	if Wg.armedHint ~= hint then
		Wg.armedHint = hint
		if isPadUI() then
			setControlRows(hint == "heli" and Wg.PAD_HELI or (armed and PAD_ARMED or PAD_ROWS))
		elseif not isTouch() then
			-- подсказка на ПК: B бомба, N атомка, пробел пулемёт
		end
	end
	if trigR > 0.55 then
		thrDir = 1
	elseif trigL > 0.55 then
		thrDir = -1
	elseif held.thrUp or (not typing and key(Enum.KeyCode.W)) or (not armed and pad(Enum.KeyCode.ButtonR1)) then
		thrDir = 1
	elseif held.thrDown or (not typing and key(Enum.KeyCode.S)) or (not armed and pad(Enum.KeyCode.ButtonL1)) then
		thrDir = -1
	end
	-- ThrottleFloat / SteerFloat кресла не читаем: стик и клавиши опрошены выше, а кресло помнит положение стика
	-- на момент посадки. Сел второй раз на ходу — и машину всё время уводило в сторону
	if math.abs(stickX) > dead then
		steer = stickX
	elseif held.right then
		steer = 1
	elseif held.left then
		steer = -1
	elseif not typing then
		if key(Enum.KeyCode.D) or key(Enum.KeyCode.Right) then
			steer = 1
		elseif key(Enum.KeyCode.A) or key(Enum.KeyCode.Left) then
			steer = -1
		end
	end
	if Wg.steerStick and Wg.leftZone and Wg.leftZone.Visible and Wg.touchSteerHeld then
		steer = Wg.touchX or 0
		if not driving then pitch = (Wg.touchY or 0) * stickSign end
	end
	-- режим plane/car уже выставлен в applyControlMode
	-- пулемёт: удержание кнопки / RB / пробел
	if armed then
		local fireGun = held.gun or pad(Enum.KeyCode.ButtonR1) or pad(Enum.KeyCode.DPadLeft) or pad(Enum.KeyCode.DPadRight)
			or (not typing and key(Enum.KeyCode.Space))
		if fireGun then
			gunTimer += dt
			if gunTimer >= 0.08 then
				gunTimer = 0
				HangarEvent:FireServer("weapon", "gun")
			end
		else
			gunTimer = 0
		end
	elseif tankNow and held.gun then
		if gunTimer <= 0 and HangarEvent then
			HangarEvent:FireServer("weapon", "shell")
		end
		gunTimer += dt
		if gunTimer >= 1.05 then gunTimer = 0 end
	else
		gunTimer = 0
	end

	if Wg.thrSet then
		throttle = Wg.thrSet
		Wg.thrSet = nil
		auto, autoLand = false, false
		thrDirWas, thrHoldT = 0, 0
	end

	if auto then
		if pitch ~= 0 or thrDir ~= 0 or st == "КРУШЕНИЕ" then
			auto = false
		else
			throttle = 1
			local takeoff = pl:GetAttribute("TakeoffKmh") or 175
			if spd >= takeoff - 2 or st ~= "НА ЗЕМЛЕ" then
				pitch = (pitchDeg < 12) and 1 or 0
			end
			if alt >= 60 then
				auto = false
				if pl:GetAttribute("Gear") == "DOWN" then HangarEvent:FireServer("gear") end
			end
		end
	end
	if Wg.iconUI and Wg.setVehCap then
		Wg.setVehCap(Wg.autoBtn, auto and "Вкл" or "Взлёт")
	else
		Wg.autoBtn.Text = auto and "ВЗЛЁТ: ВКЛ" or (Wg.airShort and "ВЗЛЁТ" or "АВТОВЗЛЁТ")
	end
	Wg.autoBtn.BackgroundColor3 = (Wg.iconUI and auto) and C.yellow or C.panel

	-- автопосадка: держит скорость захода, плавное снижение, выравнивание на полосу, тормоз
	if autoLand then
		local userThr = thrDir ~= 0
		if pitch ~= 0 or userThr or st == "КРУШЕНИЕ" then
			autoLand = false
		elseif st == "НА ЗЕМЛЕ" then
			throttle = 0
			pitch = 0
			if spd < 2 then
				autoLand = false
				toast("Посадка завершена!")
			end
		else
			local takeoff = pl:GetAttribute("TakeoffKmh") or 175
			local tgt = takeoff * 1.3
			if pl:GetAttribute("Gear") == "UP" and not pl:GetAttribute("GearJam") and os.clock() - (gearReqT or 0) > 1.5 then
				gearReqT = os.clock()
				HangarEvent:FireServer("gear")
			end
			-- автогаз: держим ~55% ступенями
			local want = 0.55
			if spd < tgt * 0.9 then want = 0.7 elseif spd > tgt * 1.1 then want = 0.4 end
			if math.abs(throttle - want) >= THR_STEP * 0.5 then
				throttle = math.clamp(throttle + (throttle < want and THR_STEP or -THR_STEP), 0.1, 1)
			end
			local spStuds = math.max(spd / Shared.KMH, 1)
			local tvs = (alt > 100) and -12 or ((alt > 40) and -6 or ((alt > 12) and -3 or -1.2))
			-- глиссада: если полоса впереди, снижаемся так, чтобы коснуться у её начала
			local g = runwayInfo(pl:GetPivot().Position, pl:GetPivot().LookVector)
			if g and g.dist > 60 and math.abs(g.ang) < math.rad(40) and alt > 12 then
				local timeTo = (g.dist / spStuds)
				tvs = math.clamp(-alt / math.max(timeTo, 1), -12, -1.5)
			end
			local dp = math.deg(math.asin(math.clamp((tvs / Shared.ALT) / spStuds, -0.3, 0.3))) + (tvs - vs) * 0.6
			dp = math.clamp(dp, -12, 12)
			pitch = math.clamp((dp - pitchDeg) * 0.35, -1, 1)
			local info = runwayInfo(pl:GetPivot().Position, pl:GetPivot().LookVector)
			if info and info.dist < 6000 then
				local desired = math.clamp(-info.dir * info.x * 0.004, -0.6, 0.6)
				steer = math.clamp((info.ang - desired) * 2.5, -1, 1)
			end
		end
	end
	if Wg.iconUI and Wg.setVehCap then
		Wg.setVehCap(Wg.landBtn, autoLand and "Вкл" or "Посадка")
	else
		Wg.landBtn.Text = autoLand and "ПОСАДКА: ВКЛ" or (Wg.airShort and "ПОСАДКА" or "АВТОПОСАДКА")
	end
	Wg.landBtn.BackgroundColor3 = (Wg.iconUI and autoLand) and C.green or C.panel

	-- газ: одно нажатие = ±10%, удержание — шаг раз в 0.3 с (не улетает в 0)
	if not auto and not autoLand then
		if thrDir ~= 0 then
			if thrDirWas ~= thrDir then
				local snapped = math.floor(throttle / THR_STEP + 0.5) * THR_STEP
				throttle = math.clamp(snapped + thrDir * THR_STEP, 0, 1)
				thrHoldT = 0
			else
				thrHoldT += dt
				while thrHoldT >= 0.3 do
					thrHoldT -= 0.3
					throttle = math.clamp(throttle + thrDir * THR_STEP, 0, 1)
				end
			end
		else
			thrHoldT = 0
		end
		thrDirWas = thrDir
		throttle = math.clamp(math.floor(throttle / THR_STEP + 0.5) * THR_STEP, 0, 1)
	end
	if not driving and Wg.gasStick and Wg.gasStick.root.Visible and Wg.touchLookHeld then
		local y = Wg.touchLookY or 0
		if y > 0.12 then
			throttle = math.clamp(y, 0, 1)
		elseif y < -0.12 then
			throttle = 0
		end
		auto, autoLand = false, false
	end
	local heliVert = 0
	if pl:GetAttribute("FCHeli") == true and not driving then
		-- правый рычаг (RT) — вверх, нижний (LT) — вниз. Левый стик отдельно: ход.
		local up, down = 0, 0
		if trigR > 0.08 then up = trigR end
		if trigL > 0.08 then down = trigL end
		if held.thrUp or (not typing and key(Enum.KeyCode.W)) then up = 1 end
		if held.thrDown or (not typing and key(Enum.KeyCode.S)) then down = 1 end
		if Wg.gasStick and Wg.gasStick.root.Visible and Wg.touchLookHeld then
			local y = Wg.touchLookY or 0
			if y > 0.08 then up = math.max(up, y) elseif y < -0.08 then down = math.max(down, -y) end
		end
		local thrust = math.clamp(math.abs(pitch), 0, 1)
		throttle = math.clamp(math.max(up, down, thrust > 0.08 and math.max(0.45, thrust) or 0), 0, 1)
		heliVert = math.clamp(up - down, -1, 1)
		auto, autoLand = false, false
	end
	if driving then
		-- машина: левый джойстик сразу газ и руль, правая половина только обзор
		local pedal = 0
		if Wg.leftZone and Wg.leftZone.Visible then
			pedal = Wg.touchSteerHeld and (Wg.touchY or 0) or 0
		elseif ((not tankNow) and trigR > 0.1) or trigL > 0.1 then
			pedal = (tankNow and 0 or trigR) - trigL
		elseif held.thrUp or (not typing and (key(Enum.KeyCode.W) or key(Enum.KeyCode.Up))) or (not armed and pad(Enum.KeyCode.ButtonR1)) then
			pedal = 1
		elseif held.thrDown or (not typing and (key(Enum.KeyCode.S) or key(Enum.KeyCode.Down))) then
			pedal = -1
		elseif math.abs(stickY) > 0.5 then
			pedal = stickY
		end
		pitch = math.clamp(pedal, -1, 1)
		throttle = math.max(pitch, 0)
		auto, autoLand = false, false
	end
	Wg.thrL.Text = math.floor(throttle * 100 + 0.5) .. "%"
	Wg.thrFill.Size = UDim2.new(1, 0, throttle, 0)
	Wg.thrKnob.Position = UDim2.new(0.5, 0, 1 - throttle, 0)
	Wg.thrPct.Text = math.floor(throttle * 100 + 0.5) .. "%"
	Wg.yokeArt.Rotation = steer * 25
	Wg.yokeArt.Position = UDim2.new(0.5, 0, 0, 140 - pitch * 10)
	if updateLanding(pl, st, spd, alt, vs) then
		coach.Visible = false
	else
		updateCoach(pl, st, spd, alt)
	end

	pollGamepad()
	if tankNow then
		if tankTurret then
			local tx, ty = 0, 0
			if math.abs(lookX) > 0.18 then tx = lookX end
			if math.abs(lookY) > 0.18 then ty = -lookY end -- стик от себя — дуло вверх, на себя — вниз
			if Wg.touchLookHeld then
				tx, ty = Wg.touchLookX or 0, -(Wg.touchLookY or 0)
			end
			Wg.tankYaw = (Wg.tankYaw or 0) - tx * 1.8 * dt -- стик влево — башня влево
			Wg.tankPitch = math.clamp((Wg.tankPitch or 0) + (-ty) * 0.7 * dt, -0.35, 0.55)
		end
		-- Xbox: RT / RB = выстрел (GetGamepadState — InputChanged на консоли молчит)
		local padFire = trigR > 0.45 or pad(Enum.KeyCode.ButtonR1)
		if padFire and HangarEvent and os.clock() > (Wg.tankFireAt or 0) then
			Wg.tankFireAt = os.clock() + 1.15
			HangarEvent:FireServer("weapon", "shell")
		end
	end
	sendTimer += dt
	if sendTimer >= 1 / 15 then
		sendTimer = 0
		InputEvent:FireServer(pitch, steer, throttle, heliVert, Wg.tankYaw or 0, Wg.tankPitch or 0)
	end
end)


-- Классические R15 walk/run, как у «нарисованных» человечков на обложке.
local CLASSIC_HUMAN_ANIMS = {
	walk = "rbxassetid://507777826",
	run = "rbxassetid://507767714",
	jump = "rbxassetid://507765000",
	idle = "rbxassetid://507766666",
}
local classicAnimDone = setmetatable({}, { __mode = "k" })
local function ensureClassicHumanAnims(hum)
	if not hum or classicAnimDone[hum] then return end
	local char = hum.Parent
	if not char or not char:IsA("Model") then return end
	-- только обычный человек (R15/R6), не техника и не кастомные пакеты без Animate
	local animate = char:FindFirstChild("Animate")
	if not animate then
		classicAnimDone[hum] = true
		return
	end
	for name, id in pairs(CLASSIC_HUMAN_ANIMS) do
		local folder = animate:FindFirstChild(name)
		if folder then
			for _, ch in ipairs(folder:GetChildren()) do
				if ch:IsA("Animation") then
					ch.AnimationId = id
				elseif ch:IsA("StringValue") and string.find(string.lower(ch.Name), "anim", 1, true) then
					ch.Value = id
				end
			end
			local anim = folder:FindFirstChildOfClass("Animation")
			if anim then anim.AnimationId = id end
		end
	end
	classicAnimDone[hum] = true
end

-- пешком: левый стик снова двигает персонажа; полный стик / Shift — бег (нажатие стика — камера)
RunService.Heartbeat:Connect(function()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	if hum.SeatPart then return end
	-- вне транспорта всегда включаем стандартное управление (иначе стик «мёртвый»)
	if controlsDisabled then setPlayerControls(true) end
	pollGamepad()
	local mag = math.sqrt(stickX * stickX + stickY * stickY)
	local sprint = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or mag > 0.72
	-- классический Roblox human: ходьба 16 / бег 24 (как на рисунках заставки)
	hum.WalkSpeed = sprint and 24 or 16
	ensureClassicHumanAnims(hum)
end)

---------------------------------------------------------------- ПРОПЕЛЛЕРЫ (крутим у себя, каждый кадр)
-- Сервер записал каждой лопасти FCBase (как стоит относительно самолёта), FCHub (втулка) и FCGroup.
local propCache = {}

local function makeDisc(r)
	local disc = Instance.new("Part")
	disc.Name = "PropBlur"
	disc.Shape = Enum.PartType.Cylinder
	disc.Size = Vector3.new(0.15, r * 2, r * 2)
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Material = Enum.Material.SmoothPlastic
	disc.Color = Color3.fromRGB(70, 72, 78)
	disc.Transparency = 1
	disc.Parent = camera
	return disc
end

-- Сервер каждый кадр ставит самолёт целиком и затирает поворот лопастей.
-- Поэтому крутим местные копии, а настоящие лопасти прячем только у себя.
local function scanProps(pl, cache)
	for _, d in ipairs(pl:GetDescendants()) do
		if d:IsA("BasePart") and not cache.known[d] then
			local base = d:GetAttribute("FCBase")
			local hub = d:GetAttribute("FCHub")
			local key = d:GetAttribute("FCGroup")
			if typeof(base) == "CFrame" and typeof(hub) == "Vector3" and key then
				cache.known[d] = true
				local axis = d:GetAttribute("FCSpin") or "Z"
				local g = cache.groups[key]
				if not g then
					g = { parts = {}, hub = hub, angle = 0, r = 1, axis = axis }
					cache.groups[key] = g
					cache.count += 1
				end
				d.LocalTransparencyModifier = 1
				local vis = d:Clone()
				for _, ch in ipairs(vis:GetDescendants()) do
					if ch:IsA("LuaSourceContainer") then ch:Destroy() end
				end
				vis.Anchored = true
				vis.CanCollide = false
				vis.CanQuery = false
				vis.CanTouch = false
				vis.LocalTransparencyModifier = 0
				vis.Parent = cache.folder
				table.insert(g.parts, { p = vis, src = d, base = base })
				local off = base.Position - hub
				local flat = (g.axis == "Y") and Vector3.new(off.X, 0, off.Z)
					or (g.axis == "X") and Vector3.new(0, off.Y, off.Z)
					or Vector3.new(off.X, off.Y, 0)
				local r = math.clamp(flat.Magnitude + math.max(d.Size.X, d.Size.Y, d.Size.Z) * 0.5, 1.5, 36)
				if r > g.r or not g.disc then
					g.r = math.max(g.r, r)
					if g.disc then g.disc:Destroy() end
					g.disc = makeDisc(g.r)
				end
			end
		end
	end
end

RunService.RenderStepped:Connect(function(dt)
	for pl, cache in pairs(propCache) do
		if not pl.Parent then
			for _, g in pairs(cache.groups) do
				if g.disc then g.disc:Destroy() end
			end
			if cache.folder then cache.folder:Destroy() end
			propCache[pl] = nil
		end
	end
	local now = os.clock()
	for _, pl in ipairs(flightsFolder:GetChildren()) do
		local cache = propCache[pl]
		if not cache then
			local folder = Instance.new("Folder")
			folder.Name = "FlyCrashPropVisual"
			folder.Parent = workspace
			cache = { groups = {}, known = {}, count = 0, scanT = 0, reported = false, folder = folder }
			propCache[pl] = cache
		end
		if now - cache.scanT > 0.4 then
			cache.scanT = now
			scanProps(pl, cache)
			if not cache.reported and cache.count > 0 and pl.Name == player.Name then
				cache.reported = true
				print(("FlyCrash (клиент): у твоего самолёта найдено винтов: %d"):format(cache.count))
			end
		end
		local root = pl.PrimaryPart or pl:FindFirstChild("Root")
		if root and cache.count > 0 then
			local thr = (pl:GetAttribute("Throttle") or 0) / 100
			local on = pl:GetAttribute("State") ~= "КРУШЕНИЕ" and (pl:GetAttribute("EngineOn") == true or thr > 0.02)
			-- вертолёт на висении держит обороты, а не крутит винт вхолостую
			local spin = (pl:GetAttribute("FCHeli") == true) and (on and 56 or 0) or (on and (14 + thr * 48) or 0)
			local rcf = smoothPivot(pl)
			for _, g in pairs(cache.groups) do
				if on then
					g.angle = (g.angle + spin * dt) % (math.pi * 2)
				end
				local ang = (g.axis == "Y") and CFrame.Angles(0, g.angle, 0)
					or (g.axis == "X") and CFrame.Angles(g.angle, 0, 0)
					or CFrame.Angles(0, 0, g.angle)
				local turn = CFrame.new(g.hub) * ang * CFrame.new(-g.hub)
				local alive = false
				for _, e in ipairs(g.parts) do
					if e.p.Parent then
						alive = true
						e.p.CFrame = rcf * turn * e.base
					end
				end
				if g.disc then
					g.disc.Transparency = (alive and on and spin > 28) and 0.72 or 1
					local discRot = (g.axis == "Y") and CFrame.Angles(0, 0, math.rad(90))
						or (g.axis == "X") and CFrame.new()
						or CFrame.Angles(0, math.rad(90), 0)
					g.disc.CFrame = rcf * CFrame.new(g.hub) * discRot
				end
			end
		end
	end
end)

---------------------------------------------------------------- ЗАСТАВКА «WELCOME TO SERBIA»
-- TitleImage в ReplicatedStorage, если задан, перекрывает вшитую обложку.
local TITLE_ART = "" -- картинка рисуется из LoadingArt, без rbxasset
local function showSplash()
	local splashGui = make("ScreenGui", {
		Name = "FlyCrashSplash", ResetOnSpawn = false, IgnoreGuiInset = true,
		DisplayOrder = 220, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	local splash = make("Frame", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 10, 16), BorderSizePixel = 0, ZIndex = 1,
	}, splashGui)
	local img = ""
	local art = make("ImageLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(42, 28, 18),
		Image = img, ImageTransparency = 1, ScaleType = Enum.ScaleType.Crop, ZIndex = 2,
	}, splash)
	task.spawn(function()
		local function paint()
			local rf = game:GetService("ReplicatedFirst")
			local lg = rf:FindFirstChild("LoadingGui") or player.PlayerGui:FindFirstChild("LoadingGui")
			local srcArt = lg and lg:FindFirstChild("Art")
			if srcArt and srcArt:IsA("ImageLabel") and srcArt.ImageTransparency < 0.05 then
				local copied = pcall(function()
					art.Image = ""
					art.ImageContent = srcArt.ImageContent
					art.ImageTransparency = 0
					art.BackgroundTransparency = 1
				end)
				if copied then return true end
			end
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
			if not ei then return false end
			ei:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), rgba)
			art.Image = ""
			art.ImageContent = Content.fromObject(ei)
			art.ImageTransparency = 0
			art.BackgroundTransparency = 1
			return true
		end
		for _ = 1, 10 do
			local ok, done = pcall(paint)
			if ok and done then return end
			task.wait(0.12)
		end
	end)
	local shade = make("Frame", {
		Size = UDim2.fromScale(0.55, 1), BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45, BorderSizePixel = 0, ZIndex = 3,
	}, splash)
	make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.7, 0.75),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, shade)
	local inset = game:GetService("GuiService"):GetGuiInset()
	local safeL = math.max(20, inset.X + 16)
	local block = make("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, safeL, 0.5, 0), Size = UDim2.new(0.46, -safeL, 0, 390), ZIndex = 4,
	}, splash)
	block.ClipsDescendants = false
	local splashFit = Instance.new("UIScale")
	splashFit.Parent = block
	splashFit.Scale = math.clamp(camera.ViewportSize.Y / 460, 0.62, 1)
	local t1 = label(block, {
		Size = UDim2.new(1, 0, 0, 92), Position = UDim2.fromOffset(0, 0), Font = Enum.Font.GothamBlack,
		TextSize = 72, TextScaled = true, TextColor3 = C.white, Text = "WELCOME TO SERBIA", ZIndex = 5,
	})
	make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 4 }, t1)
	local t2 = label(block, {
		Size = UDim2.new(0.92, 0, 0, 58), Position = UDim2.fromOffset(4, 96), Font = Enum.Font.GothamBlack,
		TextSize = 46, TextScaled = true, TextColor3 = Color3.fromRGB(255, 128, 36), Text = "УЛЕТАЕМ В СЕРБИЮ", ZIndex = 5,
	})
	make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 3 }, t2)
	label(block, {
		Size = UDim2.new(0.92, 0, 0, 72), Position = UDim2.fromOffset(4, 166), Font = Enum.Font.GothamBold,
		TextSize = 20, TextWrapped = true, TextScaled = true, TextColor3 = Color3.fromRGB(214, 220, 228), ZIndex = 5,
		Text = "Пришли тёмные времена. Забери выживших и улетай в прекрасную Сербию.",
	})
	local status = label(block, {
		Size = UDim2.new(0.7, 0, 0, 26), Position = UDim2.fromOffset(4, 246), Font = Enum.Font.GothamBold,
		TextSize = 18, TextColor3 = Color3.fromRGB(140, 196, 255), Text = "ЗАГРУЗКА РЕЙСА…", ZIndex = 5,
	})
	local pct = label(block, {
		Size = UDim2.new(0.28, 0, 0, 26), Position = UDim2.new(0.7, 0, 0, 246), Font = Enum.Font.GothamBold,
		TextSize = 18, TextColor3 = Color3.fromRGB(255, 186, 64),
		TextXAlignment = Enum.TextXAlignment.Right, Text = "0%", ZIndex = 5,
	})
	local tapHint = label(block, {
		Size = UDim2.new(0.96, 0, 0, 24), Position = UDim2.fromOffset(4, 314), Font = Enum.Font.Gotham,
		TextSize = 16, TextColor3 = Color3.fromRGB(180, 188, 198), Text = "Нажми, чтобы начать", ZIndex = 5,
		Visible = false,
	})
	local track = make("Frame", {
		Position = UDim2.fromOffset(4, 286), Size = UDim2.new(0.96, 0, 0, 14),
		BackgroundColor3 = Color3.fromRGB(16, 20, 28), BackgroundTransparency = 0.15,
		BorderSizePixel = 0, ZIndex = 5,
	}, block)
	corner(track, 7)
	stroke(track, Color3.fromRGB(255, 170, 48), 2)
	local fill = make("Frame", {
		Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(255, 168, 32),
		BorderSizePixel = 0, ZIndex = 6,
	}, track)
	corner(fill, 7)

	local function setProgress(p)
		p = math.clamp(p, 0, 1)
		fill.Size = UDim2.new(p, 0, 1, 0)
		pct.Text = tostring(math.floor(p * 100 + 0.5)) .. "%"
		status.Text = (p >= 1) and "РЕЙС ГОТОВ" or "ЗАГРУЗКА РЕЙСА…"
		tapHint.Visible = p >= 1
	end
	local ready = false
	local done = false
	local conn = UserInputService.InputBegan:Connect(function(io)
		if not ready then return end
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch
			or io.UserInputType == Enum.UserInputType.Keyboard or io.UserInputType == Enum.UserInputType.Gamepad1 then
			done = true
		end
	end)
	local t0 = os.clock()
	local dur = 5.2
	while os.clock() - t0 < dur do
		local t = math.clamp((os.clock() - t0) / dur, 0, 1)
		setProgress(t * t * (3 - 2 * t))
		task.wait(0.03)
	end
	setProgress(1)
	ready = true
	local waitTap = os.clock()
	while not done and os.clock() - waitTap < 8 do
		task.wait(0.05)
	end
	conn:Disconnect()
	task.wait(0.12)
	local info = TweenInfo.new(0.5)
	TweenService:Create(splash, info, { BackgroundTransparency = 1 }):Play()
	for _, d in ipairs(splash:GetDescendants()) do
		if d:IsA("TextLabel") then TweenService:Create(d, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play() end
		if d:IsA("ImageLabel") then TweenService:Create(d, info, { ImageTransparency = 1 }):Play() end
		if d:IsA("Frame") then TweenService:Create(d, info, { BackgroundTransparency = 1 }):Play() end
		if d:IsA("UIStroke") then TweenService:Create(d, info, { Transparency = 1 }):Play() end
	end
	task.delay(0.6, function() splashGui:Destroy() end)
end

---------------------------------------------------------------- ВОРОТА ГЛИССАДЫ
-- Рамки в воздухе по 3° и огни подхода на земле. Лети сквозь рамки — коснёшься начала полосы.
-- Огни видны издалека, даже если сам асфальт теряется в траве.
do
	local GLIDE = math.rad(3)
	local DISTS = { 160, 380, 680, 1050, 1500, 2050, 2700 }
	local folder = Instance.new("Folder")
	folder.Name = "FlyCrashGlide"
	folder.Parent = workspace
	local function part(sz, color)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Size = sz
		p.Transparency = 1
		p.Parent = folder
		return p
	end
	local gates = {}
	for i = 1, #DISTS do
		local w, h, t = 78 + i * 6, 36, 2.2
		gates[i] = {
			part(Vector3.new(w, t, t), Color3.new(1, 1, 1)),
			part(Vector3.new(w, t, t), Color3.new(1, 1, 1)),
			part(Vector3.new(t, h, t), Color3.new(1, 1, 1)),
			part(Vector3.new(t, h, t), Color3.new(1, 1, 1)),
			w = w, h = h,
		}
	end
	local lights = {}
	for i = 1, 18 do
		lights[i] = {
			part(Vector3.new(2.2, 2.2, 2.2), Color3.fromRGB(255, 210, 60)),
			part(Vector3.new(2.2, 2.2, 2.2), Color3.fromRGB(255, 210, 60)),
		}
	end
	local thresh = part(Vector3.new(52, 1.4, 3), Color3.fromRGB(80, 255, 140))
	local glideReadout = label(gui, {
		Size = UDim2.new(0, 460, 0, 26), Position = UDim2.new(0.5, -230, 0, 64),
		Font = Enum.Font.GothamBold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Color3.fromRGB(140, 255, 170), Text = "", Visible = false, ZIndex = 30,
	})
	local function hideAll()
		for _, g in ipairs(gates) do
			for k = 1, 4 do g[k].Transparency = 1 end
		end
		for _, pair in ipairs(lights) do
			pair[1].Transparency = 1
			pair[2].Transparency = 1
		end
		thresh.Transparency = 1
		glideReadout.Visible = false
	end
	local function runways()
		local groups = {}
		local src = workspace:FindFirstChild("Runway")
		if not src then return groups end
		for _, p in ipairs(src:GetDescendants()) do
			if p:IsA("BasePart") and (p.Name == "RunwaySeg" or p.Name == "SafeRunwaySeg") then
				local along = (p.Size.Z >= p.Size.X) and p.CFrame.ZVector or p.CFrame.XVector
				along = Vector3.new(along.X, 0, along.Z)
				if along.Magnitude > 0.05 then
					along = along.Unit
					local half = math.max(p.Size.X, p.Size.Z) / 2
					local top = p.Position + Vector3.new(0, p.Size.Y / 2 + 0.4, 0)
					-- полоса острова лежит вдоль X: её куски собираем по Z, иначе рамки встанут посреди полосы
					local key = math.abs(along.X) > 0.7 and ("x" .. math.floor(p.Position.Z / 120 + 0.5)) or math.floor(p.Position.X / 120 + 0.5)
					local g = groups[key]
					local function pull(grp, pt)
						if (pt - grp.a):Dot(grp.axis) < 0 then grp.a = grp.a + grp.axis * (pt - grp.a):Dot(grp.axis) end
						if (pt - grp.b):Dot(grp.axis) > 0 then grp.b = grp.b + grp.axis * (pt - grp.b):Dot(grp.axis) end
						grp.y = math.max(grp.y, pt.Y)
					end
					if not g then
						groups[key] = { axis = along, a = top - along * half, b = top + along * half, y = top.Y, w = math.min(p.Size.X, p.Size.Z) }
					else
						pull(g, top - along * half)
						pull(g, top + along * half)
					end
				end
			end
		end
		return groups
	end
	task.spawn(function()
		while true do
			task.wait(0.12)
			local ok = pcall(function()
				local char = player.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local seat = hum and hum.SeatPart
				local pl = seat and myPlane(seat)
				local st = pl and pl:GetAttribute("State")
				if not pl or st == "НА ЗЕМЛЕ" or st == "КРУШЕНИЕ" or (pl:GetAttribute("Altitude") or 0) < 4 then
					hideAll()
					return
				end
				local pos, look = pl:GetPivot().Position, pl:GetPivot().LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.zAxis
				local best, bestScore
				for _, g in pairs(runways()) do
					local ends = { { g.a, -g.axis }, { g.b, g.axis } }
					for _, e in ipairs(ends) do
						local thr, out = e[1], e[2]
						if out.Magnitude > 0.1 then
							out = Vector3.new(out.X, 0, out.Z).Unit
							local rel = Vector3.new(pos.X - thr.X, 0, pos.Z - thr.Z)
							local along = rel:Dot(out)
							local side = math.abs(rel:Dot(Vector3.new(-out.Z, 0, out.X)))
							local facing = flat:Dot(-out)
							if along > 50 and along < 6000 and side < 1100 and facing > -0.15 then
								local score = along + side * 0.5 + (facing > 0.2 and 0 or 800)
								if not bestScore or score < bestScore then
									bestScore = score
									best = { thr = Vector3.new(thr.X, g.y, thr.Z) + Vector3.new(out.Z, 0, -out.X) * (g.w / 4), out = out, along = along, facing = facing }
								end
							end
						end
					end
				end
				if not best then hideAll() return end
				local right = Vector3.new(-best.out.Z, 0, best.out.X)
				thresh.Transparency = 0.05
				thresh.CFrame = CFrame.lookAt(best.thr + Vector3.new(0, 1.2, 0), best.thr + best.out + Vector3.new(0, 1.2, 0))
				for i, pair in ipairs(lights) do
					local d = 40 + (i - 1) * 55
					local base = best.thr + best.out * d + Vector3.new(0, 1.1, 0)
					pair[1].CFrame = CFrame.new(base + right * 26)
					pair[2].CFrame = CFrame.new(base - right * 26)
					local tr = (best.along + 80 < d) and 1 or 0.05
					pair[1].Transparency = tr
					pair[2].Transparency = tr
				end
				local showGates = best.facing > 0.35
				for i, g in ipairs(gates) do
					local d = DISTS[i]
					local passed = best.along < d - 20
					local tr = (not showGates or passed) and 1 or 0.08
					local gh = math.clamp(16 + d * 0.008, 16, 34)
					local gw = gh * 2.2
					local centerH = math.max(d * math.tan(GLIDE), gh / 2 + 3)
					local c = best.thr + best.out * d + Vector3.new(0, centerH, 0)
					local face = CFrame.lookAt(c, c - best.out)
					local col = (i % 2 == 0) and Color3.fromRGB(90, 255, 150) or Color3.fromRGB(255, 220, 70)
					g[1].Size = Vector3.new(gw, 2.2, 2.2)
					g[2].Size = Vector3.new(gw, 2.2, 2.2)
					g[3].Size = Vector3.new(2.2, gh, 2.2)
					g[4].Size = Vector3.new(2.2, gh, 2.2)
					g[1].CFrame = face * CFrame.new(0, gh / 2, 0)
					g[2].CFrame = face * CFrame.new(0, -gh / 2, 0)
					g[3].CFrame = face * CFrame.new(-gw / 2, 0, 0)
					g[4].CFrame = face * CFrame.new(gw / 2, 0, 0)
					for k = 1, 4 do g[k].Transparency = tr; g[k].Color = col end
				end
				glideReadout.Visible = true
				local meters = math.floor(best.along * Shared.REAL_M)
				glideReadout.Text = showGates
					and ("ГЛИССАДА 3°  ·  до порога %d м  ·  лети сквозь рамки"):format(meters)
					or ("ПОЛОСА ВПЕРЕДИ  ·  %d м  ·  развернись на огни"):format(meters)
			end)
			if not ok then hideAll() end
		end
	end)
end


-- при входе: заставка, затем ангар (и ещё раз через секунду — если UI не успел)
showSplash()
-- пока игрок в зале-лобби, экран чистый; сервер снимает FCInLobby — открываем ангар
Wg.lobbyView = function()
	local inside = player:GetAttribute("FCInLobby") == true
	gui.Enabled = not inside
	if bootGui then bootGui.Enabled = false end
	if not inside then
		refreshHangarGate()
		openHangar()
	end
end
Wg.lobbyView()
player:GetAttributeChangedSignal("FCInLobby"):Connect(Wg.lobbyView)
-- сервер просит снова показать ангар (например, после полёта в космос)
player:GetAttributeChangedSignal("FCOpenHangar"):Connect(function()
	task.wait(0.6)
	refreshHangarGate()
	openHangar()
end)
task.delay(1.2, function()
	if not hangarOpen and player:GetAttribute("FCInLobby") ~= true then
		refreshHangarGate()
		openHangar()
	end
end)
task.delay(3, function()
	if not hangarOpen then refreshHangarGate() end
end)

-- NPC-трафик: сервер двигает невидимые «призраки» NPCCar, здесь рисуем поверх них модели из гаража
do
	task.spawn(function()
		local lib = ReplicatedStorage:WaitForChild("NPCVehicles", 300)
		local traffic = workspace:WaitForChild("Traffic", 60)
		if not (lib and traffic) then return end
		local visFolder = Instance.new("Folder")
		visFolder.Name = "NPCVisuals"
		visFolder.Parent = workspace
		local VIEW = 900
		local vis = {}
		local cfs = {}

		local function build(g)
			local t = lib:FindFirstChild(g:GetAttribute("Model") or "")
			if not t or not t.PrimaryPart then return nil end
			local m = t:Clone()
			local rcf = m.PrimaryPart.CFrame
			local parts, offs, beacons = {}, {}, {}
			local minY = math.huge
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then
					table.insert(parts, d)
					local rel = rcf:ToObjectSpace(d.CFrame)
					local hub = d:GetAttribute("FCWheelHub")
					if d:GetAttribute("FCWheel") and typeof(hub) == "Vector3" then
						table.insert(offs, { rel, CFrame.new(hub), d:GetAttribute("FCWheelR") or 1 })
					else
						table.insert(offs, { rel })
					end
					if d.Name == "NPCBeaconA" or d.Name == "NPCBeaconB" then
						table.insert(beacons, d)
					elseif d.Transparency < 0.95 then
						local h = d.Size / 2
						local ey = math.abs(rel.RightVector.Y) * h.X + math.abs(rel.UpVector.Y) * h.Y + math.abs(rel.LookVector.Y) * h.Z
						minY = math.min(minY, rel.Y - ey)
					end
				end
			end
			m.Parent = visFolder
			-- передние колёса — те, что ближе к носу (нос модели смотрит в −Z)
			local zLo, zHi = math.huge, -math.huge
			for _, o in ipairs(offs) do
				if o[2] then
					local z = o[2].Position.Z
					if z < zLo then zLo = z end
					if z > zHi then zHi = z end
				end
			end
			if zHi - zLo > 2 then
				local mid = (zLo + zHi) * 0.5
				for _, o in ipairs(offs) do
					if o[2] and o[2].Position.Z < mid - 0.3 then o[4] = true end
				end
			end
			-- низ колёс — ровно на асфальт, даже если опорная деталь модели не внизу
			local lift = CFrame.new(0, (minY < math.huge) and math.clamp(-minY, -4, 8) or 0, 0)
			return { m = m, parts = parts, offs = offs, beacons = beacons, siren = m:FindFirstChild("NPCSiren", true),
				model = g:GetAttribute("Model"), cf = g.CFrame * lift, lift = lift, dist = 0, sirenOn = false, dentN = 0, broken = false }
		end

		local function dentNPC(v, g)
			local at = g:GetAttribute("DentAt")
			if typeof(at) ~= "Vector3" then return end
			local p = v.lift:PointToObjectSpace(at)
			local s = g:GetAttribute("DentS") or 0.5
			for i, o in ipairs(v.offs) do
				if not o[2] then
					local d = v.parts[i]
					local nc = Wg.dentCF(o[1], p, s, d)
					if nc then o[1] = nc end
				end
			end
			Wg.dentDebris(v.cf * p, s, v.parts[1])
		end

		RunService.RenderStepped:Connect(function(dt)
			local cam = camera.CFrame.Position
			local seen = {}
			for _, g in ipairs(traffic:GetChildren()) do
				if g.Name == "NPCCar" and g:IsA("BasePart") then
					local near = (g.Position - cam).Magnitude < VIEW
					local v = vis[g]
					-- призрак вернулся из запаса уже другой машиной: старую картинку убираем.
					-- Раньше она оставалась, и при угоне вместо видимой машины доставалась другая
					if v and v.model ~= g:GetAttribute("Model") then
						v.m:Destroy()
						vis[g] = nil
						v = nil
					end
					if near and not v then
						v = build(g)
						vis[g] = v
					elseif v and not near then
						v.m:Destroy()
						vis[g] = nil
						v = nil
					end
					if v and g:GetAttribute("Taken") ~= true then
						seen[g] = true
						local dn = g:GetAttribute("DentN") or 0
						if dn > v.dentN then
							v.dentN = dn
							dentNPC(v, g)
						end
						if g:GetAttribute("Broken") == true and not v.broken and v.m.PrimaryPart then
							v.broken = true
							local sm = Instance.new("Smoke")
							sm.Color = Color3.fromRGB(60, 60, 60)
							sm.Size = 4
							sm.RiseVelocity = 6
							sm.Parent = v.m.PrimaryPart
						end
						local target = g.CFrame * v.lift
						local prev = v.cf
						if (target.Position - prev.Position).Magnitude > 60 then
							v.cf = target
						else
							v.cf = prev:Lerp(target, 1 - math.exp(-10 * dt))
						end
						v.dist += (v.cf.Position - prev.Position):Dot(v.cf.LookVector)
						local steer = math.clamp(g:GetAttribute("Steer") or 0, -1, 1) * math.rad(34)
						local yaw = CFrame.Angles(0, steer, 0)
						table.clear(cfs)
						for i, o in ipairs(v.offs) do
							if o[2] then
								local spin = CFrame.Angles(-v.dist / o[3], 0, 0)
								if o[4] then
									cfs[i] = v.cf * o[2] * yaw * spin * yaw:Inverse() * o[2]:Inverse() * o[1]
								else
									cfs[i] = v.cf * o[2] * spin * o[2]:Inverse() * o[1]
								end
							else
								cfs[i] = v.cf * o[1]
							end
						end
						workspace:BulkMoveTo(v.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
						-- мигалки и сирена — только когда едут на вызов или работают
						local kind = g:GetAttribute("Type")
						local soundOn = g:GetAttribute("Siren") == true
						local on = soundOn or kind == "Police" or kind == "Fire" or kind == "Rescue"
						if #v.beacons > 0 then
							local ph = math.floor(os.clock() * 4) % 2
							for i, b in ipairs(v.beacons) do
								local lit = on and ((i + ph) % 2 == 0)
								b.Transparency = lit and 0 or 0.85
								b.Material = Enum.Material.Neon
								local l = b:FindFirstChildOfClass("PointLight")
								if l then l.Enabled = lit end
							end
						end
						if v.siren and soundOn ~= v.sirenOn then
							v.sirenOn = soundOn
							if soundOn then Wg.loadSound(v.siren):Play() else v.siren:Stop() end
						end
					end
				end
			end
			for g, v in pairs(vis) do
				if not seen[g] then
					v.m:Destroy()
					vis[g] = nil
				end
			end
		end)
	end)
end

