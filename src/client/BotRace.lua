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
-- Список «В ИГРЕ»: игроки и пилоты-боты вместе. Встроенный список Roblox показывает только живых людей,
-- FlyCrashClient его прячет. Виден в лобби и пешком; в самолёте и ангаре открывается тапом по верхней полоске.
local ROWS = 10
local listGui = Instance.new("ScreenGui")
listGui.Name = "PilotList"
listGui.ResetOnSpawn = false
listGui.IgnoreGuiInset = true
listGui.DisplayOrder = 26
listGui.Parent = player:WaitForChild("PlayerGui")
local panel = box("Frame", UDim2.fromOffset(230, 34 + ROWS * 20), UDim2.new(1, -12, 0, 96))
panel.AnchorPoint = Vector2.new(1, 0)
panel.Visible = false
panel.Parent = listGui
local punchShown = false -- на телефоне список уступает место кнопке «УДАР»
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
local head = label(6, 18, 14, "В ИГРЕ")
head.TextColor3 = YELLOW
local headR = label(6, 18, 11, "спасено")
headR.TextXAlignment = Enum.TextXAlignment.Right
for i = 1, ROWS do
	local name = label(8 + i * 20, 19, 14, "")
	name.Size = UDim2.new(1, -56, 0, 19)
	local val = label(8 + i * 20, 19, 14, "")
	val.TextXAlignment = Enum.TextXAlignment.Right
	rows[i] = { name, val }
end
local forced, autoWas = nil, nil
local function listView()
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local cam = workspace.CurrentCamera
	local onFoot = h ~= nil and h.SeatPart == nil and cam ~= nil and cam.CameraType ~= Enum.CameraType.Scriptable
	local menu = player:GetAttribute("FCInLobby") == true or player:GetAttribute("FCMenuOpen") == true
	bar.Visible = menu -- место в гонке, враги, рация и список — в лобби и по кнопке «ЕЩЁ»
	local auto = player:GetAttribute("FCInLobby") == true or (onFoot and menu)
	if auto ~= autoWas then
		autoWas, forced = auto, nil
	end
	local on = auto
	if forced ~= nil then on = forced end
	panel.Visible = on and menu and not (touch and punchShown) and player:GetAttribute("FCChatOpen") ~= true
end
bar.Activated:Connect(function()
	forced = not panel.Visible
	listView()
end)
task.spawn(function()
	while true do
		listView()
		task.wait(0.3)
	end
end)

-- кто нападает: зомби, охрана или никто. Кнопка видна и в лобби; с геймпада — крестовина вправо (пешком), на клавиатуре — K
local zGui = Instance.new("ScreenGui")
zGui.Name = "EnemySwitch"
zGui.ResetOnSpawn = false
zGui.IgnoreGuiInset = true
zGui.DisplayOrder = 92
zGui.Parent = player:WaitForChild("PlayerGui")
local zBtn = box("TextButton", UDim2.fromOffset(132, 28), UDim2.new(0.5, 50, 0, 4))
zBtn.Font, zBtn.TextSize, zBtn.TextColor3 = Enum.Font.GothamBold, 12, TEXT
zBtn.Parent = zGui
local MODE = {
	zombies = { "ЗОМБИ", RED, "guards" },
	guards = { "ОХРАНА", YELLOW, "off" },
	off = { "НЕТ", GREEN, "zombies" },
}
local notice = box("TextLabel", UDim2.fromOffset(420, 40), UDim2.new(0.5, 0, 0, 250))
notice.AnchorPoint = Vector2.new(0.5, 0)
notice.Font, notice.TextSize, notice.TextColor3 = Enum.Font.GothamBlack, 18, TEXT
notice.Visible = false
notice.Parent = zGui
local function paintZombieBtn()
	zBtn.Visible = player:GetAttribute("FCInLobby") == true or player:GetAttribute("FCMenuOpen") == true
	local m = MODE[Net:GetAttribute("EnemyMode") or "zombies"] or MODE.zombies
	local stroke = zBtn:FindFirstChildOfClass("UIStroke")
	if stroke then stroke.Color = m[2] end
	if player:GetAttribute("FCInLobby") == true then -- в лобби крупно и с подсказкой
		local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
		zBtn.Size, zBtn.Position, zBtn.TextSize = UDim2.fromOffset(330, 40), UDim2.new(0.5, -165, 0, 96), 15
		zBtn.Text = "ВРАГИ: " .. m[1] .. (pad and "  (крестовина вправо)" or (touch and "  (нажми)" or "  (клавиша K)"))
	else
		zBtn.Size, zBtn.Position, zBtn.TextSize = UDim2.fromOffset(132, 28), UDim2.new(0.5, 50, 0, 4), 12
		zBtn.Text = "Враги: " .. m[1]
	end
end
paintZombieBtn()
local noticeN = 0
Net:GetAttributeChangedSignal("EnemyMode"):Connect(function()
	paintZombieBtn()
	local mode = Net:GetAttribute("EnemyMode")
	notice.Text = mode == "off" and "Врагов больше нет" or (mode == "guards" and "Теперь нападает охрана" or "Теперь нападают зомби")
	notice.Visible = true
	noticeN = noticeN + 1
	local mine = noticeN
	task.delay(3, function() if mine == noticeN then notice.Visible = false end end)
end)
player:GetAttributeChangedSignal("FCInLobby"):Connect(paintZombieBtn)
player:GetAttributeChangedSignal("FCMenuOpen"):Connect(paintZombieBtn)
UserInputService.LastInputTypeChanged:Connect(paintZombieBtn)
local function nextEnemy()
	if not ZombieMode then return end
	local m = MODE[Net:GetAttribute("EnemyMode") or "zombies"] or MODE.zombies
	ZombieMode:FireServer(m[3])
end
zBtn.Activated:Connect(nextEnemy)
UserInputService.InputBegan:Connect(function(io, processed)
	if io.KeyCode == Enum.KeyCode.DPadRight then
		local c = player.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		if h and not h.SeatPart then nextEnemy() end -- в истребителе крестовина стреляет
	elseif io.KeyCode == Enum.KeyCode.K and not processed then
		nextEnemy()
	end
end)

local status, sayUntil = "ГОНКА СПАСАТЕЛЕЙ", 0
local function render()
	local list = string.split(Net:GetAttribute("BotRace") or "", "\n")
	for i = 1, ROWS do rows[i][1].Text, rows[i][2].Text = "", "" end
	local count = 0
	for i, line in ipairs(list) do
		local f = string.split(line, "\t")
		if #f == 3 then
			count = count + 1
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
	head.Text = count > 0 and ("В ИГРЕ: " .. count) or "В ИГРЕ"
	panel.Size = UDim2.fromOffset(230, 34 + math.max(1, math.min(count, ROWS)) * 20)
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

---------------------------------------------------------------- УДАР ПО ЗОМБИ И ПРОХОЖИМ
-- Левая кнопка мыши, R2 на геймпаде или кнопка «УДАР» на экране. Попадание и очки считает сервер.
task.spawn(function()
	local punchEvent = Net:WaitForChild("ZombiePunch", 120)
	if not punchEvent then return end
	local btn = box("TextButton", UDim2.fromOffset(96, 96), UDim2.new(1, -24, 0.5, 0))
	btn.AnchorPoint = Vector2.new(1, 0.5)
	if not touch then -- на большом экране — внизу, рядом с кнопкой ангара: справа чат
		btn.AnchorPoint, btn.Position = Vector2.new(0, 1), UDim2.new(0.5, 190, 1, -40)
	end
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
	local function nearAny(folderName, r, dist)
		local zf = workspace:FindFirstChild(folderName)
		for _, z in ipairs(zf and zf:GetChildren() or {}) do
			local h = z:FindFirstChildOfClass("Humanoid")
			local zr = z:FindFirstChild("HumanoidRootPart") or z:FindFirstChild("Torso")
			if h and zr and h.Health > 0 and (zr.Position - r.Position).Magnitude < dist then return true end
		end
		return false
	end

	local function canPunch(r) return nearAny("ZombiesLive", r, 30) or nearAny("Civilians", r, 13) end

	local track, trackFor
	local last = 0
	local function punch()
		local h, r = fighter()
		if not h or os.clock() - last < 0.45 or not canPunch(r) then return end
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
		btn.Visible = h ~= nil and canPunch(r)
		punchShown = btn.Visible
	end
end)

---------------------------------------------------------------- УГОН САМОЛЁТА У БОТА
-- Рядом со стоящим самолётом бота: часто жать Б / B, на геймпаде B, на планшете — саму кнопку «СИЛА».
task.spawn(function()
	local ev = Net:WaitForChild("StealBot", 120)
	local flights = workspace:WaitForChild("Flights", 120)
	if not ev or not flights then return end
	local btn = box("TextButton", UDim2.fromOffset(300, 74), UDim2.new(0.5, 0, 0.5, 0))
	btn.AnchorPoint = Vector2.new(0.5, 1)
	btn.BackgroundColor3, btn.BackgroundTransparency = Color3.fromRGB(190, 70, 30), 0.05
	btn.Text = ""
	btn.Visible = false
	local function line(y, h, size, color)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position, l.Size = UDim2.new(0, 8, 0, y), UDim2.new(1, -16, 0, h)
		l.Font, l.TextSize, l.TextColor3 = Enum.Font.GothamBlack, size, color
		l.Parent = btn
		return l
	end
	local big = line(6, 28, 22, Color3.new(1, 1, 1))
	local small = line(34, 16, 13, YELLOW)
	local back = Instance.new("Frame")
	back.Position, back.Size = UDim2.new(0, 12, 1, -18), UDim2.new(1, -24, 0, 10)
	back.BackgroundColor3, back.BorderSizePixel = BG, 0
	back.Parent = btn
	Instance.new("UICorner").Parent = back
	local fill = Instance.new("Frame")
	fill.Size, fill.BackgroundColor3, fill.BorderSizePixel = UDim2.fromScale(0, 1), GREEN, 0
	fill.Parent = back
	Instance.new("UICorner").Parent = fill

	local function near()
		local c = player.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		local r = c and c:FindFirstChild("HumanoidRootPart")
		if not (h and r and h.Health > 0) or h.SeatPart or player:GetAttribute("FCInLobby") == true then return nil end
		for _, pl in ipairs(flights:GetChildren()) do
			if pl:GetAttribute("IsBot") == true and pl:GetAttribute("State") == "НА ЗЕМЛЕ" and (pl:GetAttribute("Speed") or 0) < 1 then
				local size = math.max(pl:GetAttribute("FCLength") or 40, pl:GetAttribute("FCSpan") or 40)
				if (pl:GetPivot().Position - r.Position).Magnitude < size / 2 + 11 then return pl, nil, "самолёт у " .. pl.Name end
			end
		end
		-- машины на дороге и техника на военной базе
		local best, bd, kind, name = nil, math.huge, nil, nil
		local traffic = workspace:FindFirstChild("Traffic")
		for _, q in ipairs(traffic and traffic:GetChildren() or {}) do
			if q:IsA("BasePart") and q.Name == "NPCCar" and q:GetAttribute("Taken") ~= true and q:GetAttribute("Broken") ~= true then
				local d = (q.Position - r.Position).Magnitude - q.Size.Z / 2
				if d < 10 and d < bd and not (q:GetAttribute("Type") == "Police" and q:GetAttribute("Siren") == true) then
					best, bd, kind, name = q, d, "car", q:GetAttribute("Source") or "машину"
				end
			end
		end
		local park = workspace:FindFirstChild("MilitaryPark")
		for _, m in ipairs(park and park:GetChildren() or {}) do
			local what = m:GetAttribute("Stealable")
			if what and m:GetAttribute("FCWrecked") ~= true then
				local size = math.max(m:GetAttribute("FCLength") or 24, m:GetAttribute("FCSpan") or 12)
				local d = (m:GetPivot().Position - r.Position).Magnitude - size / 2
				if d < 12 and d < bd then best, bd, kind, name = m, d, "parked", what end
			end
		end
		return best, kind, name
	end
	local goal, goalKind = nil, nil
	local function press()
		if not btn.Visible then return end
		if goalKind then ev:FireServer(goalKind, goal) else ev:FireServer() end
	end
	btn.Activated:Connect(press)
	UserInputService.InputBegan:Connect(function(io, processed)
		if processed then return end
		local k = io.KeyCode -- буква Б на русской клавиатуре — это клавиша с запятой
		if k == Enum.KeyCode.B or k == Enum.KeyCode.Comma or k == Enum.KeyCode.ButtonB then press() end
	end)
	player:GetAttributeChangedSignal("FCSteal"):Connect(function()
		fill.Size = UDim2.fromScale(math.min(1, player:GetAttribute("FCSteal") or 0), 1)
	end)
	while true do
		task.wait(0.2)
		local pl, kind, name = near()
		goal, goalKind = pl, kind
		btn.Visible = pl ~= nil
		if pl then
			local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
			big.Text = touch and "СИЛА!" or (pad and "ЖМИ B!" or "ЖМИ Б!")
			small.TextTruncate = Enum.TextTruncate.AtEnd
			small.Text = "часто-часто — и угонишь: " .. tostring(name)
		end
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

---------------------------------------------------------------- ЧАТ С ПИЛОТАМИ
-- Ответы ботов идут в обычный чат Roblox. Если чат у ребёнка выключен (до 9 лет это по умолчанию)
-- или экран маленький, те же строки видны поверх игры. Кнопка «РАЦИЯ» — готовые фразы, печатать не нужно.
task.spawn(function()
	local chatEvent = Net:WaitForChild("BotChat", 120)
	if not chatEvent then return end
	local TextChatService = game:GetService("TextChatService")
	local QUICK = { "Привет!", "Есть кто?", "Как дела?", "Летим вместе!", "Ты где?", "Помогите!", "Как взлететь?", "Пока!" } -- порядок как в BotPilots

	local radio = Instance.new("ScreenGui")
	radio.Name = "PilotRadio"
	radio.ResetOnSpawn = false
	radio.IgnoreGuiInset = true
	radio.DisplayOrder = 91 -- видно и в лобби
	radio.Parent = player:WaitForChild("PlayerGui")

	local open = box("TextButton", UDim2.fromOffset(84, 28), UDim2.new(0.5, 188, 0, 4))
	open.Font, open.TextSize, open.TextColor3, open.Text = Enum.Font.GothamBold, 12, TEXT, "РАЦИЯ"
	open.Parent = radio
	local menu = box("Frame", UDim2.fromOffset(250, 170), UDim2.new(0.5, 22, 0, 36))
	menu.BackgroundTransparency = 0.05
	menu.Visible = false
	menu.Parent = radio
	local function showRadio()
		local on = player:GetAttribute("FCInLobby") == true or player:GetAttribute("FCMenuOpen") == true
		open.Visible = on
		if not on then menu.Visible = false end
	end
	player:GetAttributeChangedSignal("FCInLobby"):Connect(showRadio)
	player:GetAttributeChangedSignal("FCMenuOpen"):Connect(showRadio)
	showRadio()

	local log = Instance.new("Frame")
	log.BackgroundTransparency = 1
	log.AnchorPoint, log.Position, log.Size = Vector2.new(1, 0), UDim2.new(1, -12, 0, 96), UDim2.fromOffset(380, 130)
	log.Parent = radio
	local stack = Instance.new("UIListLayout")
	stack.SortOrder, stack.HorizontalAlignment = Enum.SortOrder.LayoutOrder, Enum.HorizontalAlignment.Right
	stack.Padding = UDim.new(0, 3)
	stack.Parent = log

	-- Окно чата Roblox обычно свёрнуто: последние реплики показывает лента справа, она сама обходит панели.
	-- Открыл чат — окно встаёт справа, карта и список игроков на это время уходят.
	local StarterGui = game:GetService("StarterGui")
	local window = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	local inputBar = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
	if window then
		pcall(function()
			window.HorizontalAlignment = Enum.HorizontalAlignment.Right
			window.VerticalAlignment = Enum.VerticalAlignment.Center
			window.HeightScale = 0.8
		end)
	end
	local openSince = 0
	local function chatOpen()
		local ok, yes = pcall(function() return StarterGui:GetCore("ChatActive") end)
		return ok and yes == true
	end
	local function closeChat() return (pcall(function() StarterGui:SetCore("ChatActive", false) end)) end
	task.spawn(function()
		for _ = 1, 20 do
			if closeChat() then break end
			task.wait(0.5)
		end
		while true do
			task.wait(0.25)
			local on = chatOpen()
			if on ~= (player:GetAttribute("FCChatOpen") == true) then
				player:SetAttribute("FCChatOpen", on)
				openSince = os.clock()
			end
			if on then
				local ok, typing = pcall(function() return inputBar ~= nil and inputBar.IsFocused end)
				if ok and typing then openSince = os.clock() end
				if os.clock() - openSince > 25 then closeChat() end -- забыли закрыть — сворачиваем сами
			end
			log.Visible = not on
		end
	end)

	-- лента: справа, ниже всех открытых справа панелей; не помещается — встаёт левее них
	local function shownFrame(g)
		while g and g:IsA("GuiObject") do
			if not g.Visible then return false end
			g = g.Parent
		end
		return g ~= nil and g:IsA("ScreenGui") and g.Enabled
	end
	local function placeLog()
		local cam = workspace.CurrentCamera
		if not cam then return end
		local size = cam.ViewportSize
		local main = player.PlayerGui:FindFirstChild("FlyCrashUI")
		local boxes = {}
		for _, name in ipairs({ "Mission", "TopPanel", "ChaosPanel", "NavMap" }) do
			local g = main and main:FindFirstChild(name, true)
			if g and shownFrame(g) then table.insert(boxes, g) end
		end
		if shownFrame(panel) then table.insert(boxes, panel) end
		table.sort(boxes, function(a, b) return a.AbsolutePosition.Y < b.AbsolutePosition.Y end)
		local y, wide = 96, 0
		for _, g in ipairs(boxes) do
			local p, s = g.AbsolutePosition, g.AbsoluteSize
			local top = p.Y - radio.AbsolutePosition.Y
			if p.X > size.X * 0.5 and top < y + 130 then
				y = math.max(y, top + s.Y + 8)
				wide = math.max(wide, s.X + 12)
			end
		end
		if y + 130 > size.Y * 0.85 then
			log.Position = UDim2.new(1, -12 - wide, 0, 96)
		else
			log.Position = UDim2.new(1, -12, 0, y)
		end
	end
	task.spawn(function()
		while true do
			pcall(placeLog)
			task.wait(0.3)
		end
	end)

	local canChat = false
	task.spawn(function()
		local ok, yes = pcall(function() return TextChatService:CanUserChatAsync(player.UserId) end)
		canChat = ok and yes == true
	end)

	local COLORS = { "#FFB14A", "#5CC8FF", "#8BE36B", "#FF8FB1", "#C7A2FF", "#FFE066" }
	local function escape(s)
		s = string.gsub(s, "&", "&amp;")
		s = string.gsub(s, "<", "&lt;")
		s = string.gsub(s, ">", "&gt;")
		return s
	end
	local n = 0
	local lines = {}
	local function addLine(rich)
		n = n + 1
		local l = Instance.new("TextLabel")
		l.LayoutOrder = n
		l.AutomaticSize = Enum.AutomaticSize.XY
		l.BackgroundColor3, l.BackgroundTransparency = BG, 0.35
		l.Font, l.TextSize, l.TextColor3 = Enum.Font.GothamBold, 14, TEXT
		l.RichText = true
		l.TextWrapped = true
		l.Text = rich
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
		pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 3), UDim.new(0, 3)
		pad.Parent = l
		Instance.new("UICorner").Parent = l
		local limit = Instance.new("UISizeConstraint")
		limit.MaxSize = Vector2.new(380, 60)
		limit.Parent = l
		l.Parent = log
		table.insert(lines, l)
		if #lines > 4 then table.remove(lines, 1):Destroy() end
		task.delay(9, function()
			local i = table.find(lines, l)
			if i then
				table.remove(lines, i)
				l:Destroy()
			end
		end)
	end
	local function show(name, text)
		local sum = 0
		for i = 1, #name do sum = sum + string.byte(name, i) end
		local rich = ('<font color="%s"><b>%s:</b></font> %s'):format(COLORS[sum % #COLORS + 1], escape(name), escape(text))
		if canChat then -- в истории чата Roblox реплика тоже остаётся
			local channels = TextChatService:FindFirstChild("TextChannels")
			local general = channels and channels:FindFirstChild("RBXGeneral")
			if general then pcall(function() general:DisplaySystemMessage(rich) end) end
		end
		addLine(rich)
	end
	chatEvent.OnClientEvent:Connect(show)
	-- что пишут живые игроки, тоже видно в ленте
	TextChatService.MessageReceived:Connect(function(msg)
		if not msg.TextSource then return end
		local who = Players:GetPlayerByUserId(msg.TextSource.UserId)
		local clean = string.gsub(msg.Text, "<", "&lt;")
		addLine(('<font color="#FFFFFF"><b>%s:</b></font> %s'):format(escape(who and who.DisplayName or msg.TextSource.Name), clean))
	end)

	local opened = 0
	open.Activated:Connect(function()
		menu.Visible = not menu.Visible
		opened = opened + 1
		local mine = opened
		task.delay(8, function() -- забыли выбрать фразу — меню не закрывает приборы
			if mine == opened then menu.Visible = false end
		end)
	end)
	for i, phrase in ipairs(QUICK) do
		local b = box("TextButton", UDim2.fromOffset(117, 36), UDim2.fromOffset(6 + ((i - 1) % 2) * 121, 6 + math.floor((i - 1) / 2) * 40))
		b.Font, b.TextSize, b.TextColor3, b.Text = Enum.Font.GothamBold, 13, TEXT, phrase
		b.BackgroundTransparency = 0
		b.Parent = menu
		b.Activated:Connect(function()
			menu.Visible = false
			show(player.DisplayName, phrase)
			chatEvent:FireServer(i)
		end)
	end
end)

---------------------------------------------------------------- СМЕНА НА КАССЕ: заказ гостя и три кнопки
-- Сервер (OutbreakServer) пишет в атрибут FCShift: что осталось отдать | секунд | заработано | гостей | серия
task.spawn(function()
	local ev = Net:WaitForChild("CafeShift", 300)
	if not ev then return end
	local CAS = game:GetService("ContextActionService")
	local GOODS = {
		{ "burger", "🍔", "БУРГЕР", "X", Enum.KeyCode.ButtonX, Enum.KeyCode.One, Color3.fromRGB(60, 120, 220) },
		{ "fries", "🍟", "КАРТОШКА", "Y", Enum.KeyCode.ButtonY, Enum.KeyCode.Two, Color3.fromRGB(215, 165, 30) },
		{ "cola", "🥤", "КОЛА", "B", Enum.KeyCode.ButtonB, Enum.KeyCode.Three, Color3.fromRGB(200, 50, 50) },
	}
	local BAR = { -- те же кнопки в Бруно Баре
		{ "lemonade", "🍋", "ЛИМОНАД", "X", nil, nil, Color3.fromRGB(150, 160, 30) },
		{ "fries", "🍟", "КАРТОШКА", "Y", nil, nil, Color3.fromRGB(215, 165, 30) },
		{ "kvass", "🥤", "КВАС", "B", nil, nil, Color3.fromRGB(130, 70, 30) },
	}
	local ICON = {}
	for _, d in ipairs(GOODS) do ICON[d[1]] = d[2] end
	for _, d in ipairs(BAR) do ICON[d[1]] = d[2] end
	local function goods(i) -- что сейчас под кнопкой i
		local f = string.split(player:GetAttribute("FCShift") or "", "|")
		return (f[6] == "bar" and BAR or GOODS)[i]
	end
	local root = box("Frame", UDim2.fromOffset(540, 208), UDim2.new(0.5, 0, 1, -28))
	root.AnchorPoint = Vector2.new(0.5, 1)
	root.BackgroundTransparency = 0.1
	root.Visible = false
	local fit = Instance.new("UIScale") -- на телефоне панель меньше
	fit.Parent = root
	local function text(size, pos, ts, color, str)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency, l.Size, l.Position = 1, size, pos
		l.Font, l.TextSize, l.TextColor3, l.Text = Enum.Font.GothamBlack, ts, color, str
		l.Parent = root
		return l
	end
	local order = text(UDim2.new(1, -20, 0, 48), UDim2.fromOffset(10, 8), 38, TEXT, "")
	local info = text(UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 176), 15, YELLOW, "")
	local track = box("Frame", UDim2.new(1, -40, 0, 8), UDim2.fromOffset(20, 60))
	track.Parent = root
	local fill = box("Frame", UDim2.fromScale(1, 1), UDim2.new())
	fill.BackgroundColor3, fill.BackgroundTransparency = GREEN, 0
	fill.Parent = track
	local btns = {}
	for i, d in ipairs(GOODS) do
		local q = box("TextButton", UDim2.fromOffset(160, 92), UDim2.fromOffset(20 + (i - 1) * 170, 78))
		q.BackgroundColor3, q.BackgroundTransparency = d[7], 0.05
		q.Font, q.TextSize, q.TextColor3 = Enum.Font.GothamBlack, 18, Color3.new(1, 1, 1)
		q.Parent = root
		q.Activated:Connect(function() ev:FireServer(goods(i)[1]) end)
		btns[i] = q
	end
	local quit = box("TextButton", UDim2.fromOffset(190, 34), UDim2.new(1, 0, 0, -42))
	quit.AnchorPoint = Vector2.new(1, 0)
	quit.Font, quit.TextSize, quit.TextColor3 = Enum.Font.GothamBold, 15, TEXT
	quit.Parent = root
	quit.Activated:Connect(function() ev:FireServer("quit") end)

	local on, maxLeft, lastLeft = false, 1, 0
	local function act(name, fn, ...)
		CAS:BindActionAtPriority(name, function(_, state)
			if state == Enum.UserInputState.Begin then fn() end
			return Enum.ContextActionResult.Sink
		end, false, 8000, ...)
	end
	local function paint()
		local raw = player:GetAttribute("FCShift")
		local now = raw ~= nil
		root.Visible = now
		if now ~= on then
			on = now
			if on then
				for i, d in ipairs(GOODS) do act("Cafe_" .. d[1], function() ev:FireServer(goods(i)[1]) end, d[5], d[6]) end
				act("Cafe_quit", function() ev:FireServer("quit") end, Enum.KeyCode.DPadDown, Enum.KeyCode.Q)
				local cam = workspace.CurrentCamera -- один раз смотрим на гостей
				fit.Scale = math.clamp(cam.ViewportSize.Y / 620, 0.62, 1.25)
				local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if r then
					local eye = r.Position + Vector3.new(-9, 5.5, 0)
					pcall(function() cam.CFrame = CFrame.lookAt(eye, r.Position + Vector3.new(10, 0, 0)) end)
				end
			else
				for _, d in ipairs(GOODS) do CAS:UnbindAction("Cafe_" .. d[1]) end
				CAS:UnbindAction("Cafe_quit")
			end
		end
		if not now then return end
		local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
		for i = 1, #GOODS do
			local d = goods(i)
			btns[i].BackgroundColor3 = d[7]
			btns[i].Text = d[2] .. "\n" .. (pad and (d[4] .. " · ") or (touch and "" or (i .. " · "))) .. d[3]
		end
		quit.Text = pad and "▼ крестовина · ХВАТИТ" or (touch and "ХВАТИТ" or "Q · ХВАТИТ")
		local f = string.split(raw, "|")
		local left = tonumber(f[2]) or 0
		if f[1] == "" then
			order.Text = "Ждём гостя…"
			maxLeft, lastLeft = 1, 0
			fill.Size = UDim2.fromScale(0, 1)
		else
			local t = {}
			for k in string.gmatch(f[1], "%a+") do table.insert(t, ICON[k] or "?") end
			order.Text = "Отдай:  " .. table.concat(t, "  ")
			if left > lastLeft + 1 then maxLeft = left end -- новый гость — полоска снова полная
			lastLeft = left
			maxLeft = math.max(maxLeft, left, 1)
			fill.Size = UDim2.fromScale(math.clamp(left / maxLeft, 0, 1), 1)
			fill.BackgroundColor3 = left <= 4 and RED or GREEN
		end
		info.Text = ("Заработано: $%s     Гостей: %s     Подряд без ошибок: %s"):format(f[3] or "0", f[4] or "0", f[5] or "0")
	end
	player:GetAttributeChangedSignal("FCShift"):Connect(paint)
end)

---------------------------------------------------------------- КУХНЯ: подсказка повару, стрелка к нужному месту, «съесть»
-- Атрибуты от OutbreakServer: FCHold — что в руках, FCCook — подсказка|x|y|z|заказы.
task.spawn(function()
	local ev = Net:WaitForChild("CafeShift", 300)
	local shops = workspace:WaitForChild("Buildings", 120)
	if not ev or not shops then return end
	local CAS = game:GetService("ContextActionService")
	local FOOD = { burger = true, fries = true, cola = true }
	local hintBox = box("TextLabel", UDim2.fromOffset(520, 46), UDim2.new(0.5, 0, 0, 150))
	hintBox.AnchorPoint = Vector2.new(0.5, 0)
	hintBox.Font, hintBox.TextSize, hintBox.TextColor3 = Enum.Font.GothamBlack, 20, YELLOW
	hintBox.Visible = false
	local orders = box("TextLabel", UDim2.fromOffset(230, 34), UDim2.new(0.5, 0, 0, 202))
	orders.AnchorPoint = Vector2.new(0.5, 0)
	orders.Font, orders.TextSize, orders.TextColor3 = Enum.Font.GothamBold, 18, TEXT
	orders.Visible = false
	local eat = box("TextButton", UDim2.fromOffset(210, 50), UDim2.new(0.5, 0, 1, -110))
	eat.AnchorPoint = Vector2.new(0.5, 1)
	eat.BackgroundColor3, eat.BackgroundTransparency = Color3.fromRGB(215, 120, 30), 0.05
	eat.Font, eat.TextSize, eat.TextColor3 = Enum.Font.GothamBlack, 20, Color3.new(1, 1, 1)
	eat.Visible = false
	local function bite() ev:FireServer("eat") end
	eat.Activated:Connect(bite)

	local spot = Instance.new("Part")
	spot.Name, spot.Size, spot.Transparency = "CookArrow", Vector3.new(1, 1, 1), 1
	spot.Anchored, spot.CanCollide, spot.CanQuery, spot.CanTouch = true, false, false, false
	local bb = Instance.new("BillboardGui")
	bb.Size, bb.AlwaysOnTop = UDim2.fromOffset(64, 64), true
	bb.Parent = spot
	local arrow = Instance.new("TextLabel")
	arrow.Size, arrow.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	arrow.Font, arrow.TextScaled, arrow.TextColor3, arrow.TextStrokeTransparency = Enum.Font.GothamBlack, true, GREEN, 0
	arrow.Text = "▼"
	arrow.Parent = bb

	local prompts, scanAt = {}, 0
	local bound = false
	while true do
		task.wait(0.1)
		local held = player:GetAttribute("FCHold")
		local onShift = player:GetAttribute("FCShift") ~= nil
		if os.clock() > scanAt then
			scanAt = os.clock() + 3
			prompts = {}
			local places = shops:GetChildren()
			local city = workspace:FindFirstChild("City")
			local pub = city and city:FindFirstChild("BrunoBar", true)
			if pub then table.insert(places, pub) end
			for _, shop in ipairs(places) do
				if shop:GetAttribute("MapS") then
					for _, q in ipairs(shop:GetDescendants()) do
						if q:IsA("ProximityPrompt") and q:GetAttribute("Hold") then table.insert(prompts, q) end
					end
				end
			end
		end
		for _, q in ipairs(prompts) do -- видна только та кнопка, которая сейчас нужна
			local need = q:GetAttribute("Hold")
			local fits = need == (held or "none") or (need == "food" and FOOD[held or ""] == true)
			local on = fits and not onShift and q:GetAttribute("Off") ~= true
			if q.Enabled ~= on then q.Enabled = on end
		end

		local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
		local can = FOOD[held or ""] == true and not onShift
		eat.Visible = can
		eat.Text = (pad and "Y · " or (touch and "" or "F · ")) .. "СЪЕСТЬ"
		if can ~= bound then
			bound = can
			if can then
				CAS:BindActionAtPriority("CookEat", function(_, state)
					if state == Enum.UserInputState.Begin then bite() end
					return Enum.ContextActionResult.Sink
				end, false, 7000, Enum.KeyCode.ButtonY, Enum.KeyCode.F)
			else
				CAS:UnbindAction("CookEat")
			end
		end

		local raw = player:GetAttribute("FCCook")
		hintBox.Visible = raw ~= nil
		local f = raw and string.split(raw, "|") or {}
		hintBox.Text = f[1] or ""
		orders.Visible = raw ~= nil and (f[5] or "") ~= ""
		orders.Text = "Гости ждут:  " .. (f[5] or "")
		local x, y, z = tonumber(f[2] or ""), tonumber(f[3] or ""), tonumber(f[4] or "")
		if x and y and z then
			spot.CFrame = CFrame.new(x, y + 4.6 + math.sin(os.clock() * 5) * 0.4, z)
			if not spot.Parent then spot.Parent = workspace end
		elseif spot.Parent then
			spot.Parent = nil
		end
	end
end)

---------------------------------------------------------------- АРЕСТ: кнопка рядом с нарушителем, если ты полицейский
task.spawn(function()
	local ev = Net:WaitForChild("PoliceArrest", 300)
	if not ev then return end
	local CAS = game:GetService("ContextActionService")
	local btn = box("TextButton", UDim2.fromOffset(330, 60), UDim2.new(0.5, 0, 0.62, 0))
	btn.AnchorPoint = Vector2.new(0.5, 0.5)
	btn.BackgroundColor3, btn.BackgroundTransparency = Color3.fromRGB(30, 80, 180), 0.05
	btn.Font, btn.TextSize, btn.TextColor3 = Enum.Font.GothamBlack, 20, Color3.new(1, 1, 1)
	btn.Visible = false
	local target, bound = nil, false
	local function arrest()
		if target and target.Parent then ev:FireServer(target) end
	end
	btn.Activated:Connect(arrest)
	local function find()
		if not player:GetAttribute("FCCop") or player:GetAttribute("FCShift") then return nil end
		local c = player.Character
		local h, r = c and c:FindFirstChildOfClass("Humanoid"), c and c:FindFirstChild("HumanoidRootPart")
		if not h or not r or h.Health <= 0 or h.SeatPart then return nil end
		local best, score, text = nil, math.huge, nil
		local now = workspace:GetServerTimeNow()
		for _, p in ipairs(Players:GetPlayers()) do
			local pr = p ~= player and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			if pr and not pr.Anchored and not p:GetAttribute("FCCop") and not p:GetAttribute("FCJailed") and p:GetAttribute("FCInLobby") ~= true then
				local d = (pr.Position - r.Position).Magnitude
				if (p:GetAttribute("FCCrime") or 0) > now then
					if d < 16 and d - 20 < score then best, score, text = p, d - 20, "АРЕСТОВАТЬ: " .. p.DisplayName end
				elseif d < 10 and d - 5 < score then
					best, score, text = p, d - 5, "ПРОВЕРИТЬ: " .. p.DisplayName
				end
			end
		end
		local civ = workspace:FindFirstChild("Civilians")
		for _, m in ipairs(civ and civ:GetChildren() or {}) do
			local mr = m:FindFirstChild("HumanoidRootPart")
			if mr and not m:GetAttribute("Cuffed") then
				local d = (mr.Position - r.Position).Magnitude
				local thief = m:GetAttribute("Thief") == true
				if d < (thief and 12 or 7) then
					local s = d - (thief and 15 or 0) -- вор рядом важнее прохожего
					if s < score then best, score, text = m, s, thief and "АРЕСТОВАТЬ ВОРА" or "ЗАДЕРЖАТЬ" end
				end
			end
		end
		return best, text
	end
	while true do
		task.wait(0.12)
		local text
		target, text = find()
		btn.Visible = target ~= nil
		if target then
			local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
			btn.Text = (pad and "Y · " or (touch and "" or "F · ")) .. text
		end
		if (target ~= nil) ~= bound then
			bound = target ~= nil
			if bound then
				CAS:BindActionAtPriority("CopArrest", function(_, state)
					if state == Enum.UserInputState.Begin then arrest() end
					return Enum.ContextActionResult.Sink
				end, false, 6000, Enum.KeyCode.ButtonY, Enum.KeyCode.F)
			else
				CAS:UnbindAction("CopArrest")
			end
		end
	end
end)

---------------------------------------------------------------- ДОМ: «пустить в гости?» и кнопки звонка
task.spawn(function()
	local ev = Net:WaitForChild("HouseAsk", 300)
	if not ev then return end
	local CAS = game:GetService("ContextActionService")
	local panel2 = box("Frame", UDim2.fromOffset(440, 104), UDim2.new(0.5, 0, 0, 150))
	panel2.AnchorPoint, panel2.BackgroundTransparency, panel2.Visible = Vector2.new(0.5, 0), 0.05, false
	panel2.ZIndex = 5
	local ask = Instance.new("TextLabel")
	ask.Size, ask.Position, ask.BackgroundTransparency = UDim2.new(1, -20, 0, 44), UDim2.fromOffset(10, 4), 1
	ask.Font, ask.TextSize, ask.TextColor3, ask.TextWrapped = Enum.Font.GothamBlack, 19, YELLOW, true
	ask.ZIndex = 6
	ask.Parent = panel2
	local function button(x, color)
		local q = box("TextButton", UDim2.fromOffset(204, 42), UDim2.fromOffset(x, 52))
		q.Font, q.TextSize, q.TextColor3 = Enum.Font.GothamBlack, 17, Color3.new(1, 1, 1)
		q.BackgroundColor3, q.BackgroundTransparency, q.ZIndex = color, 0.05, 6
		q.Parent = panel2
		return q
	end
	local yes, no = button(10, Color3.fromRGB(30, 140, 80)), button(226, Color3.fromRGB(170, 60, 50))
	local queue, cur = {}, nil
	local function close()
		cur = nil
		panel2.Visible = false
		CAS:UnbindAction("HouseYes")
		CAS:UnbindAction("HouseNo")
	end
	local function answer(ok)
		if cur then
			ev:FireServer(cur.id, ok)
			close()
		end
	end
	yes.Activated:Connect(function() answer(true) end)
	no.Activated:Connect(function() answer(false) end)
	ev.OnClientEvent:Connect(function(id, name)
		table.insert(queue, { id = id, name = tostring(name), t = os.clock() })
	end)
	local function act(name, ok, ...)
		CAS:BindActionAtPriority(name, function(_, state)
			if state == Enum.UserInputState.Begin then answer(ok) end
			return Enum.ContextActionResult.Sink
		end, false, 9000, ...)
	end
	local prompts, scanAt = {}, 0
	while true do
		task.wait(0.2)
		if cur and os.clock() - cur.t > 20 then close() end
		if not cur then
			local q = table.remove(queue, 1)
			if q and os.clock() - q.t < 20 then
				cur = q
				ask.Text = q.name .. " просится к тебе в дом"
				local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
				yes.Text = (pad and "▲ · " or (touch and "" or "Y · ")) .. "ПУСТИТЬ"
				no.Text = (pad and "▼ · " or (touch and "" or "N · ")) .. "НЕТ"
				panel2.Visible = true
				act("HouseYes", true, Enum.KeyCode.DPadUp, Enum.KeyCode.Y)
				act("HouseNo", false, Enum.KeyCode.DPadDown, Enum.KeyCode.N)
			end
		end
		if os.clock() > scanAt then
			scanAt = os.clock() + 2
			prompts = {}
			local root = workspace:FindFirstChild("Cottages")
			for _, house in ipairs(root and root:GetChildren() or {}) do
				for _, name in ipairs({ "DoorBell", "DoorPanel" }) do
					local bell = house:FindFirstChild(name)
					for _, q in ipairs(bell and bell:GetChildren() or {}) do
						if q:IsA("ProximityPrompt") then table.insert(prompts, { q, house }) end
					end
				end
			end
		end
		for _, it in ipairs(prompts) do
			local owner = it[2]:GetAttribute("Owner")
			local on
			if it[1]:GetAttribute("For") == "owner" then on = owner == player.UserId else on = owner ~= nil and owner ~= player.UserId end
			if it[1].Enabled ~= on then it[1].Enabled = on end
		end
	end
end)

---------------------------------------------------------------- ТАКСИ: телефон со списком мест
task.spawn(function()
	local ev = Net:WaitForChild("Taxi", 300)
	if not ev then return end
	local CAS = game:GetService("ContextActionService")
	local open, list, pick, busy = false, {}, 1, false
	local call = box("TextButton", UDim2.fromOffset(130, 42), UDim2.new(0, 190, 0, 58)) -- справа от денег: под ними таблички задания
	call.Font, call.TextSize, call.TextColor3 = Enum.Font.GothamBlack, 15, Color3.fromRGB(20, 20, 20)
	call.BackgroundColor3, call.BackgroundTransparency = Color3.fromRGB(255, 205, 40), 0.05
	local ROWS2 = 12
	-- список поверх всего и посередине экрана, чтобы не ложился на другие таблички
	local over = Instance.new("ScreenGui")
	over.Name, over.ResetOnSpawn, over.IgnoreGuiInset, over.DisplayOrder = "TaxiPhone", false, true, 200
	over.Parent = player:WaitForChild("PlayerGui")
	local phone = box("Frame", UDim2.fromOffset(360, 84), UDim2.fromScale(0.5, 0.5))
	phone.AnchorPoint = Vector2.new(0.5, 0.5)
	phone.BackgroundTransparency, phone.Visible = 0, false
	phone.Parent = over
	local title = Instance.new("TextLabel")
	title.Size, title.Position, title.BackgroundTransparency = UDim2.new(1, -20, 0, 34), UDim2.fromOffset(10, 4), 1
	title.Font, title.TextSize, title.TextColor3 = Enum.Font.GothamBlack, 18, YELLOW
	title.Parent = phone
	local rows2 = {}
	local function close()
		if not open then return end
		open = false
		phone.Visible = false
		for _, n in ipairs({ "TaxiUp", "TaxiDown", "TaxiOk", "TaxiNo" }) do CAS:UnbindAction(n) end
	end
	local function paint()
		local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
		title.Text = busy and "ТАКСИ УЖЕ ЕДЕТ" or (pad and "КУДА ЕДЕМ?  A — вызвать" or "КУДА ЕДЕМ?")
		for i = 1, ROWS2 do
			local r, d = rows2[i], list[i]
			r.Visible = d ~= nil
			if d then
				r.Text = "  " .. d.name .. (d.price and ("   $" .. d.price) or "")
				r.BackgroundColor3 = i == pick and Color3.fromRGB(255, 205, 40) or BG
				r.TextColor3 = i == pick and Color3.fromRGB(20, 20, 20) or TEXT
			end
		end
		phone.Size = UDim2.fromOffset(360, 46 + math.min(#list, ROWS2) * 34)
	end
	local function choose(i)
		local d = list[i or pick]
		close()
		if not d then return end
		if d.id == "cancel" then ev:FireServer("cancel") else ev:FireServer("go", d.id) end
	end
	for i = 1, ROWS2 do
		local r = Instance.new("TextButton")
		r.Size, r.Position = UDim2.new(1, -16, 0, 30), UDim2.fromOffset(8, 40 + (i - 1) * 34)
		r.BackgroundTransparency, r.BorderSizePixel, r.AutoButtonColor, r.Selectable = 0, 0, true, false
		r.Font, r.TextSize, r.TextXAlignment = Enum.Font.GothamBold, 16, Enum.TextXAlignment.Left
		r.TextTruncate = Enum.TextTruncate.AtEnd
		Instance.new("UICorner").Parent = r
		r.Parent = phone
		r.Activated:Connect(function() choose(i) end)
		rows2[i] = r
	end
	local function act(name, fn, ...)
		CAS:BindActionAtPriority(name, function(_, state)
			if state == Enum.UserInputState.Begin then fn() end
			return Enum.ContextActionResult.Sink
		end, false, 9500, ...)
	end
	local function canCall()
		local c = player.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		return h ~= nil and h.Health > 0 and not h.SeatPart and player:GetAttribute("FCInLobby") ~= true
			and player:GetAttribute("FCHangarOpen") ~= true
			and player:GetAttribute("FCShift") == nil
	end
	local function flip()
		if open then close() elseif canCall() then ev:FireServer("menu") end
	end
	call.Activated:Connect(flip)
	ev.OnClientEvent:Connect(function(got, isBusy)
		busy = isBusy == true
		list = busy and { { id = "cancel", name = "Отменить такси" } } or (type(got) == "table" and got or {})
		while #list > ROWS2 do table.remove(list) end
		if #list == 0 or not canCall() then return end
		pick = 1
		open = true
		phone.Visible = true
		paint()
		act("TaxiUp", function() pick = (pick - 2) % #list + 1 paint() end, Enum.KeyCode.DPadUp, Enum.KeyCode.Up)
		act("TaxiDown", function() pick = pick % #list + 1 paint() end, Enum.KeyCode.DPadDown, Enum.KeyCode.Down)
		act("TaxiOk", function() choose() end, Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonX, Enum.KeyCode.Return)
		act("TaxiNo", close, Enum.KeyCode.ButtonB)
	end)
	CAS:BindActionAtPriority("TaxiCall", function(_, state)
		if not open and not canCall() then return Enum.ContextActionResult.Pass end
		if state == Enum.UserInputState.Begin then flip() end
		return Enum.ContextActionResult.Sink
	end, false, 5500, Enum.KeyCode.DPadLeft, Enum.KeyCode.T)
	while true do
		task.wait(0.25)
		local ok = canCall()
		if open and not ok then close() end
		call.Visible = ok
		local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
		call.Text = (pad and "◀ " or (touch and "" or "T · ")) .. "ТАКСИ"
	end
end)
