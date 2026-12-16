-- BotRace: лобби у Spawn (подсказка + карточки), табло «кто больше спас», звук моторов, переключатель зомби.
-- Куда: StarterPlayer > StarterPlayerScripts -> LocalScript с именем BotRace.
-- Площадки 0/2 0/4 0/6 строит BotPilots в Workspace/LobbyPads — этот скрипт их не перекрывает.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")
local player = Players.LocalPlayer
local Net = ReplicatedStorage:WaitForChild("FlyCrash")
local ZombieMode = Net:WaitForChild("ZombieMode", 30)

local BG, LINE = Color3.fromRGB(12, 22, 38), Color3.fromRGB(70, 170, 255)
local TEXT, YELLOW, GREEN = Color3.fromRGB(236, 240, 245), Color3.fromRGB(255, 210, 60), Color3.fromRGB(80, 220, 130)
local RED = Color3.fromRGB(220, 90, 80)

local gui = Instance.new("ScreenGui")
gui.Name = "BotRace"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

local function box(class, size, pos)
	local o = Instance.new(class)
	o.Size, o.Position = size, pos
	o.BackgroundColor3, o.BackgroundTransparency, o.BorderSizePixel = BG, 0.15, 0
	Instance.new("UICorner").Parent = o
	local s = Instance.new("UIStroke")
	s.Color, s.ApplyStrokeMode = LINE, Enum.ApplyStrokeMode.Border
	s.Parent = o
	o.Parent = gui
	return o
end

-- кнопка в верхней полосе экрана: место игрока и реплики ботов
local bar = box("TextButton", UDim2.fromOffset(270, 30), UDim2.new(0.5, -135, 0, 5))
bar.Font, bar.TextSize, bar.TextColor3 = Enum.Font.GothamBold, 13, TEXT
bar.TextTruncate = Enum.TextTruncate.AtEnd
bar.Text = "ГОНКА СПАСАТЕЛЕЙ"

-- сам список: на компьютере слева, на телефоне под кнопкой (открывается нажатием)
local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local ROWS = 11
local panel = box("Frame", UDim2.fromOffset(220, 30 + ROWS * 17),
	touch and UDim2.new(0.5, -110, 0, 40) or UDim2.new(0, 16, 0, 272))
panel.Visible = not touch
local rows = {}
local function label(y, h, size, text)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position, l.Size = UDim2.new(0, 10, 0, y), UDim2.new(1, -20, 0, h)
	l.Font, l.TextSize, l.TextColor3 = Enum.Font.GothamBold, size, TEXT
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Text = text
	l.Parent = panel
	return l
end
label(5, 18, 13, "КТО БОЛЬШЕ СПАС").TextColor3 = YELLOW
for i = 1, ROWS do
	local name = label(8 + i * 17, 16, 13, "")
	name.Size = UDim2.new(1, -60, 0, 16)
	local val = label(8 + i * 17, 16, 13, "")
	val.TextXAlignment = Enum.TextXAlignment.Right
	rows[i] = { name, val }
end
bar.Activated:Connect(function() panel.Visible = not panel.Visible end)

-- переключатель зомби: справа от полоски гонки
local zBtn = box("TextButton", UDim2.fromOffset(148, 30), UDim2.new(0.5, 145, 0, 5))
zBtn.Font, zBtn.TextSize, zBtn.TextColor3 = Enum.Font.GothamBold, 12, TEXT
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
-- слышимая копия самолёта живёт в FlyCrashVisuals, звук вешаем на неё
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

---------------------------------------------------------------- ЛОББИ (компактный HUD — мир и Neon-пады у Spawn не перекрываем)
local lobby = Instance.new("ScreenGui")
lobby.Name = "PilotLobby"
lobby.ResetOnSpawn = false
lobby.IgnoreGuiInset = true
lobby.DisplayOrder = 140 -- ниже ангара/заставки, не блокирует «лететь»
lobby.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
lobby.Parent = player:WaitForChild("PlayerGui")

-- узкая плашка сверху: не полноэкранный оверлей, игрок ходит к падам
local frame = Instance.new("Frame")
frame.AnchorPoint, frame.Position = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 40)
frame.Size = UDim2.fromOffset(560, 128)
frame.BackgroundColor3 = Color3.fromRGB(9, 16, 28)
frame.BackgroundTransparency = 0.35
frame.BorderSizePixel = 0
frame.Parent = lobby
Instance.new("UICorner").Parent = frame
local edge = Instance.new("UIStroke")
edge.Color, edge.Thickness = LINE, 1.5
edge.Parent = frame
local scale = Instance.new("UIScale")
scale.Parent = frame
local function fit()
	local v = lobby.AbsoluteSize
	if v.X > 0 then scale.Scale = math.min(1.15, (v.X - 24) / 560) end
end
lobby:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
fit()

local function text(parent, pos, size, px, color, str)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency, l.Position, l.Size = 1, pos, size
	l.Font, l.TextSize, l.TextColor3, l.Text = Enum.Font.GothamBold, px, color, str
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Parent = parent
	return l
end
text(frame, UDim2.fromOffset(12, 4), UDim2.new(1, -120, 0, 22), 18, YELLOW, "НАБОР ПИЛОТОВ").Font = Enum.Font.GothamBlack
local info = text(frame, UDim2.fromOffset(12, 26), UDim2.new(1, -120, 0, 18), 13, TEXT, "Светящиеся площадки у Spawn — встань на Neon-пол")
local grid = Instance.new("Frame")
grid.BackgroundTransparency, grid.Position, grid.Size = 1, UDim2.fromOffset(8, 48), UDim2.new(1, -100, 0, 72)
grid.Parent = frame
local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.Padding = UDim.new(0, 6)
layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = grid
local go = Instance.new("TextButton")
go.AnchorPoint, go.Position, go.Size = Vector2.new(1, 0.5), UDim2.new(1, -10, 0.5, 0), UDim2.fromOffset(88, 56)
go.BackgroundColor3, go.TextColor3 = Color3.fromRGB(40, 180, 90), Color3.new(1, 1, 1)
go.Font, go.TextSize, go.Text = Enum.Font.GothamBlack, 16, "В ИГРУ"
Instance.new("UICorner").Parent = go
go.Parent = frame

local cards, count = {}, 0
local function card(key, name, order, me)
	local c = Instance.new("Frame")
	c.Size = UDim2.fromOffset(56, 68)
	c.BackgroundColor3, c.LayoutOrder = Color3.fromRGB(24, 40, 66), order
	c.BackgroundTransparency = 0.1
	Instance.new("UICorner").Parent = c
	local stroke = Instance.new("UIStroke")
	stroke.Color, stroke.Thickness = me and YELLOW or LINE, me and 2 or 1
	stroke.Parent = c
	text(c, UDim2.new(0, 2, 1, -22), UDim2.new(1, -4, 0, 12), 9, me and YELLOW or TEXT, name)
	text(c, UDim2.new(0, 2, 1, -10), UDim2.new(1, -4, 0, 10), 9, GREEN, "на паде")
	local pop = Instance.new("UIScale")
	pop.Scale = 0.4
	pop.Parent = c
	c.Parent = grid
	TweenService:Create(pop, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	cards[key] = c
	count = count + 1
	return c
end
local PIC_POS, PIC_SIZE = UDim2.new(0.5, -18, 0, 2), UDim2.fromOffset(36, 36)
local function addPlayer(p)
	if cards[p] then return end
	local c = card(p, p.DisplayName, p == player and 0 or 1, p == player)
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency, img.Position, img.Size = 1, PIC_POS, PIC_SIZE
	img.Parent = c
	task.spawn(function()
		local ok, url = pcall(function()
			return Players:GetUserThumbnailAsync(p.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
		end)
		if ok then img.Image = url end
	end)
end
local function addPilot(rig)
	if cards[rig] then return end
	-- не раздуваем плашку: только первые карточки видны
	if count >= 8 then return end
	local c = card(rig, rig.Name, 10 + (rig:GetAttribute("Order") or 0), false)
	local view = Instance.new("ViewportFrame")
	view.BackgroundTransparency, view.Position, view.Size = 1, PIC_POS, PIC_SIZE
	view.Ambient, view.LightColor = Color3.fromRGB(190, 190, 200), Color3.fromRGB(255, 255, 255)
	local world = Instance.new("WorldModel")
	world.Parent = view
	local copy = rig:Clone()
	copy.Parent = world
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	local head = copy:FindFirstChild("Head")
	if head then
		local at = head.Position + Vector3.new(0, 0.1, 0)
		cam.CFrame = CFrame.lookAt(at + head.CFrame.LookVector * 6 + Vector3.new(1.2, 0.5, 0), at)
	end
	cam.Parent = view
	view.CurrentCamera = cam
	view.Parent = c
end

local closed = false
local SINK = "PilotLobbyKeys"
local function close()
	if closed then return end
	closed = true
	pcall(function() ContextActionService:UnbindAction(SINK) end)
	lobby:Destroy()
end
go.Activated:Connect(close)
-- Esc / B — сразу в игру; Enter не глотаем навсегда (ломало «лететь» в ангаре)
ContextActionService:BindActionAtPriority(SINK, function(_, state)
	if state == Enum.UserInputState.Begin then task.defer(close) end
	return Enum.ContextActionResult.Sink
end, false, 2000, Enum.KeyCode.Escape, Enum.KeyCode.ButtonB)

task.spawn(function()
	local roster = ReplicatedStorage:WaitForChild("BotRoster", 20)
	local started, countdown = os.clock(), nil
	while not closed do
		for _, p in ipairs(Players:GetPlayers()) do addPlayer(p) end
		for _, rig in ipairs(roster and roster:GetChildren() or {}) do addPilot(rig) end
		for key, c in pairs(cards) do
			if typeof(key) == "Instance" and not key.Parent then
				c:Destroy()
				cards[key] = nil
				count = count - 1
			end
		end
		local need = math.max(count, Net:GetAttribute("LobbyNeed") or 7)
		local splash = player.PlayerGui:FindFirstChild("FlyCrashSplash")
		if splash then started = os.clock() end
		-- не держим игрока: LobbyFull → 2с, иначе максимум ~12с после заставки
		if not countdown and not splash and (Net:GetAttribute("LobbyFull") or os.clock() - started > 12) then
			countdown = os.clock() + 2
		end
		if countdown then
			local left = math.ceil(countdown - os.clock())
			info.Text = "Готово: " .. count .. ". Игра через " .. math.max(0, left) .. " — или жми В ИГРУ"
			if left <= 0 then close() end
		else
			info.Text = "Пилотов " .. count .. "/" .. need .. ". Neon-пады у Spawn (не кнопка «вызвать»)"
		end
		task.wait(0.2)
	end
end)
