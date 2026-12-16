-- BotRace: табло гонки + зомби; лобби — только короткая подсказка (главное — Neon-пады у Spawn).
-- Куда: StarterPlayer > StarterPlayerScripts -> LocalScript с именем BotRace.
-- Площадки 0/2 0/4 0/6 строит BotPilots в Workspace/LobbyPads — этот UI их не перекрывает.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local player = Players.LocalPlayer
local Net = ReplicatedStorage:WaitForChild("FlyCrash")
local ZombieMode = Net:WaitForChild("ZombieMode", 30)

local BG, LINE = Color3.fromRGB(12, 22, 38), Color3.fromRGB(70, 170, 255)
local TEXT, YELLOW, GREEN = Color3.fromRGB(236, 240, 245), Color3.fromRGB(255, 210, 60), Color3.fromRGB(80, 220, 130)
local RED = Color3.fromRGB(220, 90, 80)

-- DisplayOrder низкий: ангар/заставка FlyCrash выше и не клипаются
local gui = Instance.new("ScreenGui")
gui.Name = "BotRace"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 25
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function box(class, size, pos)
	local o = Instance.new(class)
	o.Size, o.Position = size, pos
	o.BackgroundColor3, o.BackgroundTransparency, o.BorderSizePixel = BG, 0.2, 0
	Instance.new("UICorner").Parent = o
	local s = Instance.new("UIStroke")
	s.Color, s.ApplyStrokeMode = LINE, Enum.ApplyStrokeMode.Border
	s.Parent = o
	o.Parent = gui
	return o
end

-- верхняя полоска: место игрока / реплики ботов (не перекрывает «САМОЛЁТ» ангара)
local bar = box("TextButton", UDim2.fromOffset(240, 28), UDim2.new(0.5, -200, 0, 4))
bar.Font, bar.TextSize, bar.TextColor3 = Enum.Font.GothamBold, 12, TEXT
bar.TextTruncate = Enum.TextTruncate.AtEnd
bar.Text = "ГОНКА СПАСАТЕЛЕЙ"
bar.AutoButtonColor = true

local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local ROWS = 8
local panel = box("Frame", UDim2.fromOffset(200, 26 + ROWS * 16),
	touch and UDim2.new(0.5, -100, 0, 36) or UDim2.new(0, 12, 0, 300))
panel.Visible = false -- по умолчанию скрыт; открывается тапом по полоске
local rows = {}
local function label(y, h, size, text)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position, l.Size = UDim2.new(0, 8, 0, y), UDim2.new(1, -16, 0, h)
	l.Font, l.TextSize, l.TextColor3 = Enum.Font.GothamBold, size, TEXT
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Text = text
	l.Parent = panel
	return l
end
label(4, 16, 12, "КТО БОЛЬШЕ СПАС").TextColor3 = YELLOW
for i = 1, ROWS do
	local name = label(6 + i * 16, 15, 12, "")
	name.Size = UDim2.new(1, -52, 0, 15)
	local val = label(6 + i * 16, 15, 12, "")
	val.TextXAlignment = Enum.TextXAlignment.Right
	rows[i] = { name, val }
end
bar.Activated:Connect(function() panel.Visible = not panel.Visible end)

-- зомби: справа сверху, не над ангаром
local zBtn = box("TextButton", UDim2.fromOffset(132, 28), UDim2.new(0.5, 50, 0, 4))
zBtn.Font, zBtn.TextSize, zBtn.TextColor3 = Enum.Font.GothamBold, 11, TEXT
zBtn.TextTruncate = Enum.TextTruncate.AtEnd
local function paintZombieBtn()
	local on = Net:GetAttribute("ZombiesEnabled")
	if on == nil then on = true end
	if on then
		zBtn.Text = "Зомби: ВКЛ"
		zBtn.BackgroundColor3 = Color3.fromRGB(40, 28, 28)
		local stroke = zBtn:FindFirstChildOfClass("UIStroke")
		if stroke then stroke.Color = RED end
	else
		zBtn.Text = "Зомби: ВЫКЛ"
		zBtn.BackgroundColor3 = Color3.fromRGB(18, 32, 28)
		local stroke = zBtn:FindFirstChildOfClass("UIStroke")
		if stroke then stroke.Color = GREEN end
	end
end
paintZombieBtn()
Net:GetAttributeChangedSignal("ZombiesEnabled"):Connect(paintZombieBtn)
zBtn.Activated:Connect(function()
	local on = Net:GetAttribute("ZombiesEnabled")
	if on == nil then on = true end
	if ZombieMode then
		ZombieMode:FireServer(not on)
	else
		warn("BotRace: нет RemoteEvent ZombieMode")
	end
end)

local status, sayUntil = "ГОНКА СПАСАТЕЛЕЙ", 0
local function render()
	local list = string.split(Net:GetAttribute("BotRace") or "", "\n")
	for i = 1, ROWS do rows[i][1].Text, rows[i][2].Text = "", "" end
	for i, line in ipairs(list) do
		local f = string.split(line, "\t")
		if #f == 3 then
			local me = f[3] == tostring(player.UserId)
			if me then status = "Ты на " .. i .. " месте, спасено: " .. f[2] end
			if rows[i] then
				rows[i][1].Text = i .. ". " .. f[1]
				rows[i][2].Text = f[2]
				rows[i][1].TextColor3 = me and YELLOW or TEXT
				rows[i][2].TextColor3 = GREEN
			end
		end
	end
	if os.clock() > sayUntil then bar.Text = status end
end
Net:GetAttributeChangedSignal("BotRace"):Connect(render)
Net:GetAttributeChangedSignal("BotSay"):Connect(function()
	local f = string.split(Net:GetAttribute("BotSay") or "", "\t")
	if not f[2] then return end
	bar.Text = f[2]
	sayUntil = os.clock() + 5
	task.delay(5.1, function()
		if os.clock() > sayUntil then bar.Text = status end
	end)
end)
render()

---------------------------------------------------------------- ЗВУК МОТОРОВ
task.spawn(function()
	local flights = workspace:WaitForChild("Flights", 120)
	local lib = ReplicatedStorage:WaitForChild("FlyCrashSounds", 30)
	local src = lib and lib:WaitForChild("EngineSmall", 30)
	if not flights or not src then return end
	while true do
		task.wait(0.5)
		local vis = workspace:FindFirstChild("FlyCrashVisuals")
		for _, pl in ipairs(flights:GetChildren()) do
			local copy = vis and pl:GetAttribute("IsBot") and vis:FindFirstChild(pl.Name .. "_Vis")
			local core = copy and copy:FindFirstChild("Core")
			if core then
				local snd = core:FindFirstChild("BotEngine")
				if not snd then
					snd = src:Clone()
					snd.Name = "BotEngine"
					snd.Looped = true
					snd.Volume = 0.35
					snd.RollOffMinDistance = 25
					snd.RollOffMaxDistance = 500
					snd.Parent = core
				end
				local on = pl:GetAttribute("EngineOn") == true
				if on and not snd.IsPlaying then snd:Play() elseif not on and snd.IsPlaying then snd:Stop() end
			end
		end
	end
end)

---------------------------------------------------------------- ЛОББИ: крошечная подсказка — 3D Neon-пады у Spawn главные
local lobby = Instance.new("ScreenGui")
lobby.Name = "PilotLobby"
lobby.ResetOnSpawn = false
lobby.IgnoreGuiInset = true
lobby.DisplayOrder = 15 -- ниже FlyCrashUI / ангара / заставки
lobby.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
lobby.Parent = player:WaitForChild("PlayerGui")

local tip = Instance.new("Frame")
tip.AnchorPoint = Vector2.new(0.5, 0)
tip.Position = UDim2.new(0.5, 0, 0, 38)
tip.Size = UDim2.fromOffset(420, 52)
tip.BackgroundColor3 = Color3.fromRGB(9, 16, 28)
tip.BackgroundTransparency = 0.28
tip.BorderSizePixel = 0
tip.Parent = lobby
Instance.new("UICorner").Parent = tip
local edge = Instance.new("UIStroke")
edge.Color, edge.Thickness = LINE, 1.2
edge.Parent = tip

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(10, 4)
title.Size = UDim2.new(1, -100, 0, 18)
title.Font = Enum.Font.GothamBlack
title.TextSize = 14
title.TextColor3 = YELLOW
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextTruncate = Enum.TextTruncate.AtEnd
title.Text = "ЛОББИ: светящиеся пады у Spawn"
title.Parent = tip

local info = Instance.new("TextLabel")
info.BackgroundTransparency = 1
info.Position = UDim2.fromOffset(10, 24)
info.Size = UDim2.new(1, -100, 0, 22)
info.Font = Enum.Font.GothamBold
info.TextSize = 12
info.TextColor3 = TEXT
info.TextXAlignment = Enum.TextXAlignment.Left
info.TextTruncate = Enum.TextTruncate.AtEnd
info.Text = "2 / 4 / 6 мест — встань на Neon-пол"
info.Parent = tip

local go = Instance.new("TextButton")
go.AnchorPoint = Vector2.new(1, 0.5)
go.Position = UDim2.new(1, -8, 0.5, 0)
go.Size = UDim2.fromOffset(78, 36)
go.BackgroundColor3 = Color3.fromRGB(40, 180, 90)
go.TextColor3 = Color3.new(1, 1, 1)
go.Font = Enum.Font.GothamBlack
go.TextSize = 14
go.Text = "В ИГРУ"
go.Parent = tip
Instance.new("UICorner").Parent = go

-- опциональный крошечный ростер: скрыт, открывается тапом по подсказке
local rosterBtn = Instance.new("TextButton")
rosterBtn.BackgroundTransparency = 1
rosterBtn.Size = UDim2.new(1, -90, 1, 0)
rosterBtn.Text = ""
rosterBtn.ZIndex = 2
rosterBtn.Parent = tip

local roster = Instance.new("Frame")
roster.Visible = false
roster.Position = UDim2.new(0.5, -150, 0, 96)
roster.AnchorPoint = Vector2.new(0.5, 0)
roster.Size = UDim2.fromOffset(300, 70)
roster.BackgroundColor3 = Color3.fromRGB(12, 20, 34)
roster.BackgroundTransparency = 0.25
roster.BorderSizePixel = 0
roster.Parent = lobby
Instance.new("UICorner").Parent = roster
local rStroke = Instance.new("UIStroke")
rStroke.Color = LINE
rStroke.Parent = roster
local rLayout = Instance.new("UIListLayout")
rLayout.FillDirection = Enum.FillDirection.Horizontal
rLayout.Padding = UDim.new(0, 4)
rLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
rLayout.VerticalAlignment = Enum.VerticalAlignment.Center
rLayout.Parent = roster
local rPad = Instance.new("UIPadding")
rPad.PaddingLeft = UDim.new(0, 6)
rPad.PaddingRight = UDim.new(0, 6)
rPad.Parent = roster

local cards, count = {}, 0
local function addChip(key, name, me)
	if cards[key] or count >= 6 then return end
	local c = Instance.new("TextLabel")
	c.Size = UDim2.fromOffset(44, 44)
	c.BackgroundColor3 = me and Color3.fromRGB(50, 70, 40) or Color3.fromRGB(24, 40, 66)
	c.BackgroundTransparency = 0.05
	c.Font = Enum.Font.GothamBold
	c.TextSize = 9
	c.TextColor3 = me and YELLOW or TEXT
	c.TextTruncate = Enum.TextTruncate.AtEnd
	c.Text = string.sub(name, 1, 6)
	c.Parent = roster
	Instance.new("UICorner").Parent = c
	cards[key] = c
	count += 1
end

rosterBtn.Activated:Connect(function()
	roster.Visible = not roster.Visible
end)

local closed = false
local SINK = "PilotLobbyKeys"
local function close()
	if closed then return end
	closed = true
	pcall(function() ContextActionService:UnbindAction(SINK) end)
	lobby:Destroy()
end
go.Activated:Connect(close)
ContextActionService:BindActionAtPriority(SINK, function(_, state)
	if state == Enum.UserInputState.Begin then task.defer(close) end
	return Enum.ContextActionResult.Sink
end, false, 2000, Enum.KeyCode.Escape, Enum.KeyCode.ButtonB)

task.spawn(function()
	local botRoster = ReplicatedStorage:WaitForChild("BotRoster", 20)
	local started, countdown = os.clock(), nil
	local hideRosterAt = nil
	while not closed do
		-- ангар/заставка выше по DisplayOrder; если ангар открыт — прячем подсказку совсем
		local pg = player:FindFirstChild("PlayerGui")
		local hangarOpen = player:GetAttribute("FCHangarOpen") == true
		tip.Visible = not hangarOpen
		if hangarOpen then roster.Visible = false end

		for _, p in ipairs(Players:GetPlayers()) do
			addChip(p, p.DisplayName, p == player)
		end
		for _, rig in ipairs(botRoster and botRoster:GetChildren() or {}) do
			addChip(rig, rig.Name, false)
		end
		for key, c in pairs(cards) do
			if typeof(key) == "Instance" and not key.Parent then
				c:Destroy()
				cards[key] = nil
				count = math.max(0, count - 1)
			end
		end
		local need = math.max(count, Net:GetAttribute("LobbyNeed") or 7)
		local splash = pg and pg:FindFirstChild("FlyCrashSplash")
		if splash then started = os.clock() end
		-- автозакрытие: LobbyFull → 1.5с, иначе ~7с после заставки; ростер гаснет через 4с
		if not countdown and not splash and (Net:GetAttribute("LobbyFull") or os.clock() - started > 7) then
			countdown = os.clock() + 1.5
		end
		if not hideRosterAt and not splash then
			hideRosterAt = os.clock() + 4
		end
		if hideRosterAt and os.clock() > hideRosterAt then
			roster.Visible = false
		end
		if countdown then
			local left = math.ceil(countdown - os.clock())
			info.Text = "Готово " .. count .. ". Старт через " .. math.max(0, left) .. " (или В ИГРУ)"
			if left <= 0 then close() end
		else
			info.Text = "Пилотов " .. count .. "/" .. need .. " · пады 2/4/6 у Spawn"
		end
		task.wait(0.25)
	end
end)
