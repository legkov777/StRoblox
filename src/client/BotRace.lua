-- BotRace: табло гонки + кнопка зомби; в лобби — строка с подсказкой и кнопка «В ИГРУ».
-- Куда: StarterPlayer > StarterPlayerScripts -> LocalScript с именем BotRace.
-- Сам зал с площадками 2/4/6 строит BotPilots (Workspace/LobbyHall).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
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
					snd.SoundId = src:GetAttribute("SndId") or src.SoundId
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

---------------------------------------------------------------- УДАР ПО ЗОМБИ
-- Левая кнопка мыши, R2 на геймпаде или кнопка «УДАР» на экране. Попадание и очки считает сервер.
task.spawn(function()
	local punchEvent = Net:WaitForChild("ZombiePunch", 120)
	if not punchEvent then return end
	local btn = box("TextButton", UDim2.fromOffset(96, 96), UDim2.new(1, -24, 0.5, 0))
	btn.AnchorPoint = Vector2.new(1, 0.5)
	btn.Font, btn.TextSize, btn.TextColor3 = Enum.Font.GothamBlack, 20, Color3.new(1, 1, 1)
	btn.BackgroundColor3, btn.BackgroundTransparency = RED, 0.1
	btn.Text = "УДАР"
	btn.Visible = false
	btn:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0.5, 0)

	local swish = Instance.new("Sound")
	swish.SoundId = "rbxasset://sounds/swordslash.wav"
	swish.Volume = 0.5
	swish.Parent = gui

	local function fighter() -- персонаж, если он живой и стоит на ногах
		local c = player.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		local r = c and c:FindFirstChild("HumanoidRootPart")
		if h and r and h.Health > 0 and not h.SeatPart and player:GetAttribute("FCInLobby") ~= true then return h, r end
	end
	local function nearZombie(r, dist)
		local zf = workspace:FindFirstChild("ZombiesLive")
		for _, z in ipairs(zf and zf:GetChildren() or {}) do
			local h = z:FindFirstChildOfClass("Humanoid")
			local zr = z:FindFirstChild("HumanoidRootPart") or z:FindFirstChild("Torso")
			if h and zr and h.Health > 0 and (zr.Position - r.Position).Magnitude < dist then return true end
		end
		return false
	end

	local track, trackFor
	local last = 0
	local function punch()
		local h, r = fighter()
		if not h or os.clock() - last < 0.45 or not nearZombie(r, 30) then return end
		last = os.clock()
		if trackFor ~= h then
			trackFor, track = h, nil
			local animator = h:FindFirstChildOfClass("Animator")
			if animator then
				local a = Instance.new("Animation")
				a.AnimationId = h.RigType == Enum.HumanoidRigType.R15 and "rbxassetid://522635514" or "rbxassetid://129967390"
				local ok, t = pcall(function() return animator:LoadAnimation(a) end)
				if ok and t then
					t.Priority = Enum.AnimationPriority.Action
					t.Looped = false
					track = t
				end
			end
		end
		if track then track:Play(0.05) end
		swish:Play()
		punchEvent:FireServer()
	end

	btn.Activated:Connect(punch)
	UserInputService.InputBegan:Connect(function(io, processed)
		if processed then return end
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.KeyCode == Enum.KeyCode.ButtonR2 then punch() end
	end)
	while true do
		task.wait(0.2)
		local h, r = fighter()
		btn.Visible = h ~= nil and nearZombie(r, 30)
	end
end)

---------------------------------------------------------------- ЛОББИ: подсказка, отсчёт и «В ИГРУ»
local lobby = Instance.new("ScreenGui")
lobby.Name = "PilotLobby"
lobby.ResetOnSpawn = false
lobby.IgnoreGuiInset = true
lobby.DisplayOrder = 90 -- под заставкой
lobby.Parent = player:WaitForChild("PlayerGui")

local tip = Instance.new("TextLabel")
tip.AnchorPoint, tip.Position, tip.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 44), UDim2.fromOffset(330, 44)
tip.BackgroundColor3, tip.BackgroundTransparency = BG, 0.15
tip.Font, tip.TextSize, tip.TextColor3 = Enum.Font.GothamBlack, 20, TEXT
tip.Parent = lobby
Instance.new("UICorner").Parent = tip
local edge = Instance.new("UIStroke")
edge.Color, edge.Thickness, edge.ApplyStrokeMode = YELLOW, 2, Enum.ApplyStrokeMode.Border
edge.Parent = tip
-- сверху справа: внизу на телефоне джойстик и прыжок
local go = Instance.new("TextButton")
go.AnchorPoint, go.Position, go.Size = Vector2.new(1, 0), UDim2.new(1, -16, 0, 44), UDim2.fromOffset(120, 44)
go.BackgroundColor3, go.TextColor3 = Color3.fromRGB(40, 180, 90), Color3.new(1, 1, 1)
go.Font, go.TextSize, go.Text = Enum.Font.GothamBlack, 18, "В ИГРУ"
go.Parent = lobby
Instance.new("UICorner").Parent = go
go.Activated:Connect(function()
	local ev = Net:FindFirstChild("LobbyGo")
	if ev then ev:FireServer() end
end)

local Lighting = game:GetService("Lighting")
local outside = nil -- свет карты: в закрытом зале темнее, поэтому там свой
local function lobbyView()
	local inside = player:GetAttribute("FCInLobby") == true
	if inside and not outside then
		outside = Lighting.Ambient
		Lighting.Ambient = Color3.fromRGB(165, 152, 138)
	elseif not inside and outside then
		Lighting.Ambient = outside
		outside = nil
	end
	lobby.Enabled = inside
	gui.Enabled = not inside -- табло гонки в лобби не нужно
	if inside then
		tip.Text = player:GetAttribute("FCLobbyText") or "Встань на площадку"
	end
end
lobbyView()
player:GetAttributeChangedSignal("FCInLobby"):Connect(lobbyView)
player:GetAttributeChangedSignal("FCLobbyText"):Connect(lobbyView)
-- камера сразу за спиной игрока, лицом к площадкам
task.spawn(function()
	while player:GetAttribute("FCInLobby") == nil do task.wait(0.2) end
	if player:GetAttribute("FCInLobby") ~= true then return end
	local pg = player:FindFirstChild("PlayerGui")
	task.wait(0.8)
	while pg and pg:FindFirstChild("FlyCrashSplash") do task.wait(0.1) end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local cam = workspace.CurrentCamera
	if root and cam and player:GetAttribute("FCInLobby") == true then
		cam.CameraType = Enum.CameraType.Custom
		local at = root.Position + Vector3.new(0, 2, 0)
		cam.CFrame = CFrame.lookAt(at + Vector3.new(0, 5, 14), at)
	end
end)
