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
	o.BackgroundColor3, o.BackgroundTransparency, o.BorderSizePixel = BG, 0.55, 0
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

local touch = UserInputService.TouchEnabled -- иконки на любом тач-устройстве (в т.ч. Studio/планшет с клавиатурой)
local function isTouchIcon() return false end -- подписи вместо кружков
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
do -- на низком экране телефона список мельче, чтобы не наезжал на кнопки в центре
	local sc = Instance.new("UIScale")
	sc.Parent = panel
	local function fit()
		local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1000, 700)
		sc.Scale = (UserInputService.TouchEnabled and vp.Y < 520) and 0.78 or 1
	end
	fit()
	if workspace.CurrentCamera then workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit) end
end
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
	local inLobby = player:GetAttribute("FCInLobby") == true
	local menu = inLobby or player:GetAttribute("FCMenuOpen") == true
	bar.Visible = (not inLobby) and menu -- в лобби без чёрных плашек «спасено»
	local auto = (not inLobby) and onFoot and menu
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
	zombies = { "зомби", RED, "guards" },
	guards = { "охрана", YELLOW, "off" },
	off = { "выкл", GREEN, "zombies" },
}
local notice = box("TextLabel", UDim2.fromOffset(560, 56), UDim2.new(0.5, 0, 0, 250))
notice.AnchorPoint = Vector2.new(0.5, 0)
notice.Font, notice.TextSize, notice.TextColor3 = Enum.Font.GothamBlack, 18, TEXT
notice.TextWrapped = true
notice.Visible = false
notice.Parent = zGui
local function paintZombieBtn()
	local inLobby = player:GetAttribute("FCInLobby") == true
	zBtn.Visible = inLobby or player:GetAttribute("FCMenuOpen") == true
	local m = MODE[Net:GetAttribute("EnemyMode") or "zombies"] or MODE.zombies
	local stroke = zBtn:FindFirstChildOfClass("UIStroke")
	if stroke then stroke.Color = m[2] end
	-- компактно: без огромной чёрной плашки
	zBtn.BackgroundTransparency = 0.55
	local corner = zBtn:FindFirstChildOfClass("UICorner")
	if corner then corner.CornerRadius = UDim.new(1, 0) end
	if inLobby then
		local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1000, 700)
		if touch and vp.Y < 520 then
			zBtn.Size, zBtn.Position, zBtn.TextSize = UDim2.fromOffset(128, 30), UDim2.new(0.5, -64, 0, 88), 13
		else
			zBtn.Size, zBtn.Position, zBtn.TextSize = UDim2.fromOffset(132, 30), UDim2.new(0, 16, 0, 44), 13
		end
		zBtn.Text = "Враги: " .. m[1]
	else
		zBtn.Size, zBtn.Position, zBtn.TextSize = UDim2.fromOffset(120, 28), UDim2.new(0.5, 50, 0, 4), 12
		zBtn.Text = "Враги: " .. m[1]
	end
end
paintZombieBtn()
local noticeN = 0
Net:GetAttributeChangedSignal("EnemyMode"):Connect(function()
	paintZombieBtn()
	local mode = Net:GetAttribute("EnemyMode")
	notice.Text = mode == "off" and "Врагов больше нет" or (mode == "guards" and "Теперь нападает охрана" or "Теперь нападают зомби")
	local extra = 48
	notice.Size = UDim2.fromOffset(math.max(560, #notice.Text * 12 + extra), 56)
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

---------------------------------------------------------------- ОБЩЕЕ УПРАВЛЕНИЕ СПИСКАМИ (такси, карта, банк)
-- Если кнопка на экране выделена («два квадрата»), Roblox сам забирает крестовину и A, и список их не получает.
-- Поэтому на время списка выделение снимаем и навигацию выключаем, а нажатия геймпада слушаем ещё и напрямую.
local padLast, padLists = {}, 0 -- когда кнопку последний раз получило действие; сколько списков открыто
local function padBackup(when, fn) -- запасной путь: нажатие есть, а до действия не дошло
	return UserInputService.InputBegan:Connect(function(input)
		local key = input.KeyCode
		if string.sub(input.UserInputType.Name, 1, 7) ~= "Gamepad" or not when(key) or game:GetService("GuiService").MenuIsOpen then return end
		local at = os.clock()
		task.delay(0.05, function()
			if (padLast[key] or 0) < at - 0.05 and when(key) then
				padLast[key] = os.clock()
				fn(key)
			end
		end)
	end)
end
local function padMenu(name, priority, binds) -- binds: { { что делать, клавиши… }, … }; возвращает «закрыть»
	local CAS, gs = game:GetService("ContextActionService"), game:GetService("GuiService")
	local does, keys, alive, born = {}, {}, true, os.clock()
	for _, d in ipairs(binds) do
		for i = 2, #d do
			does[d[i]] = d[1]
			table.insert(keys, d[i])
		end
	end
	local function nav(on)
		pcall(function()
			if not on then gs.SelectedObject = nil end
			gs.AutoSelectGuiEnabled = on
			gs.GuiNavigationEnabled = on
		end)
	end
	padLists += 1
	nav(false)
	CAS:BindActionAtPriority(name, function(_, state, input)
		if state == Enum.UserInputState.Begin and alive then
			padLast[input.KeyCode] = os.clock()
			does[input.KeyCode]()
		end
		return Enum.ContextActionResult.Sink
	end, false, priority, table.unpack(keys))
	local con = padBackup(function(key) return alive and does[key] ~= nil and os.clock() - born > 0.15 end, function(key) does[key]() end)
	return function()
		if not alive then return end
		alive = false
		con:Disconnect()
		CAS:UnbindAction(name)
		padLists -= 1
		if padLists == 0 then nav(true) end
	end
end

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
tip.AnchorPoint, tip.Position, tip.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 44), UDim2.fromOffset(360, 40)
tip.BackgroundColor3, tip.BackgroundTransparency = BG, 1 -- без чёрной плашки (PUBG / Exit)
tip.Font, tip.TextSize, tip.TextColor3 = Enum.Font.GothamBlack, 20, TEXT
tip.TextStrokeTransparency, tip.TextStrokeColor3 = 0.35, Color3.new(0, 0, 0)
tip.Parent = lobby
local edge = Instance.new("UIStroke")
edge.Color, edge.Thickness, edge.Transparency, edge.ApplyStrokeMode = YELLOW, 1.5, 0.55, Enum.ApplyStrokeMode.Border
edge.Parent = tip
-- сверху справа: внизу на телефоне джойстик и прыжок
local go = Instance.new("TextButton")
go.AnchorPoint, go.Position, go.Size = Vector2.new(1, 0), UDim2.new(1, -16, 0, 40), UDim2.fromOffset(148, 40)
go.BackgroundColor3, go.BackgroundTransparency = Color3.fromRGB(40, 180, 90), 0.35
go.TextColor3 = Color3.new(1, 1, 1)
go.Font, go.TextSize, go.Text = Enum.Font.GothamBlack, 14, "Быстрый вход"
go.Parent = lobby
local goCorner = Instance.new("UICorner")
goCorner.CornerRadius = UDim.new(1, 0)
goCorner.Parent = go
local goStroke = Instance.new("UIStroke")
goStroke.Color, goStroke.Thickness, goStroke.Transparency = Color3.fromRGB(200, 255, 210), 1.5, 0.4
goStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
goStroke.Parent = go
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
		local vp = workspace.CurrentCamera.ViewportSize
		if UserInputService.TouchEnabled and vp.Y < 520 then -- телефон: ниже кнопок Roblox и левее списка игроков
			tip.Position, tip.Size, tip.TextSize = UDim2.new(0.5, -60, 0, 58), UDim2.fromOffset(300, 36), 17
		else
			tip.Position, tip.Size, tip.TextSize = UDim2.new(0.5, 0, 0, 44), UDim2.fromOffset(330, 44), 20
		end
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
	local queue, cur, stop = {}, nil, nil
	local function close()
		cur = nil
		panel2.Visible = false
		if stop then stop() end
		stop = nil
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
				stop = padMenu("HouseAsk", 9000, {
					{ function() answer(true) end, Enum.KeyCode.DPadUp, Enum.KeyCode.Y },
					{ function() answer(false) end, Enum.KeyCode.DPadDown, Enum.KeyCode.N },
				})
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
	local stop
	local function close()
		if not open then return end
		open = false
		phone.Visible = false
		if stop then stop() end
		stop = nil
	end
	local function paint()
		local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
		title.Text = busy and "ТАКСИ УЖЕ ЕДЕТ" or (pad and "КУДА ЕДЕМ?  LB/RB · A" or "КУДА ЕДЕМ?")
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
		if stop then stop() end
		stop = padMenu("TaxiList", 9500, {
			{ function() pick = (pick - 2) % #list + 1 paint() end, Enum.KeyCode.DPadUp, Enum.KeyCode.ButtonL1, Enum.KeyCode.Up },
			{ function() pick = pick % #list + 1 paint() end, Enum.KeyCode.DPadDown, Enum.KeyCode.ButtonR1, Enum.KeyCode.Down },
			{ function() choose() end, Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonX, Enum.KeyCode.Return },
			{ close, Enum.KeyCode.ButtonB },
		})
	end)
	CAS:BindActionAtPriority("TaxiCall", function(_, state, input)
		if not open and not canCall() then return Enum.ContextActionResult.Pass end
		if state == Enum.UserInputState.Begin then
			padLast[input.KeyCode] = os.clock()
			flip()
		end
		return Enum.ContextActionResult.Sink
	end, false, 5500, Enum.KeyCode.DPadLeft, Enum.KeyCode.ButtonL1, Enum.KeyCode.T)
	padBackup(function(key)
		return (key == Enum.KeyCode.DPadLeft or key == Enum.KeyCode.ButtonL1) and padLists == 0 and canCall()
	end, flip)
	while true do
		task.wait(0.25)
		local ok = canCall()
		if open and not ok then close() end
		call.Visible = ok
		local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
		local phone = isTouchIcon()
		if UserInputService.TouchEnabled then
			call.Size = UDim2.fromOffset(64, 48)
			call.Position = UDim2.new(1, -148, 0, 10)
		else
			call.Size = UDim2.fromOffset(72, 56)
			call.Position = UDim2.new(1, -236, 0, 8)
		end
		hudIcon(call, "taxi", false, "Такси")
	end
end)

---------------------------------------------------------------- ГОЛОД: компактный чип под деньгами + стрелка только когда голоден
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
		if UserInputService.TouchEnabled then
			chip.Position = UDim2.new(0, 12, 0, 100)
			chip.Size = UDim2.fromOffset(124, 24)
		else
			chip.Position = UDim2.new(0, 10, 0, 108)
			chip.Size = UDim2.fromOffset(118, 26)
		end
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

---------------------------------------------------------------- КАРТА: мини-карта в углу и большая на весь экран
-- Точки сервер кладёт в атрибуты: Net.PtDealer / PtPolice, у игрока FCHomes («x,z;x,z»), FCPos, FCCarAt.
task.spawn(function()
	local CAS = game:GetService("ContextActionService")
	local WX0, WX1, WZ0, WZ1 = -3700, 5500, -3900, 4300
	local WW, WH = WX1 - WX0, WZ1 - WZ0
	local function rgb(...) return Color3.fromRGB(...) end
	local LAND, SEA, SAND, ROAD = rgb(92, 134, 70), rgb(46, 110, 158), rgb(214, 196, 132), rgb(52, 55, 62)
	local GRID = { -- улицы города: те же числа, что в MapFeatures.buildCity
		x = { -3350, -3200, -3050, -2900, -2750, -2600, -2450, -2300, -2150 }, z = {} }
	for i = 0, 10 do GRID.z[i + 1] = 2150 + 141 * i end
	local ROADS = "420,-1900,420,2600;-700,-1900,-700,1900;-2600,1900,420,1900;-1900,-1200,420,-1200;420,2600,1900,2600;420,1700,1900,1700;1900,1700,1900,2600;420,450,2250,450;420,-1500,2250,-1500;2250,-1500,2250,450;-700,900,-1300,900;-1300,900,-1300,1900;-700,-600,-1900,-600;-1900,-1200,-1900,-600;-450,-1200,-450,-2700;-700,-1900,420,-1900;-2300,1900,-2300,2130;-2150,1900,-2150,2130;-2130,2855,-1980,2855"
	local RIVER = { { -1330, -1960 }, { -1180, -2280 }, { -850, -2540 }, { -450, -2560 }, { -50, -2700 }, { 600, -2880 }, { 1250, -3120 }, { 1900, -3320 }, { 2500, -3420 }, { 3150, -3470 } }
	local CURVE = { { -1300, -600 }, { -1272, -418 }, { -1530, -262 }, { -1655, -23 }, { -1638, 217 }, { -1515, 386 }, { -1347, 452 }, { -1198, 429 }, { -1040, 410 }, { -940, 380 }, { -840, 330 }, { -760, 300 }, { -700, 300 } }

	-- полотно: всё в долях размера, поэтому масштаб меняется одним размером полотна
	local function canvas(parent)
		local c = Instance.new("Frame")
		c.BackgroundColor3, c.BorderSizePixel = SEA, 0
		c.Parent = parent
		local function rect(x0, x1, z0, z1, color, z, round, minPx)
			local f = Instance.new("Frame")
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.Position = UDim2.fromScale(((x0 + x1) / 2 - WX0) / WW, ((z0 + z1) / 2 - WZ0) / WH)
			f.Size = UDim2.fromScale((x1 - x0) / WW, (z1 - z0) / WH)
			f.BackgroundColor3, f.BorderSizePixel, f.ZIndex = color, 0, z
			if minPx then
				local k = Instance.new("UISizeConstraint")
				k.MinSize = Vector2.new(minPx, minPx)
				k.Parent = f
			end
			if round then
				local k = Instance.new("UICorner")
				k.CornerRadius = round == true and UDim.new(1, 0) or UDim.new(0, round)
				k.Parent = f
			end
			f.Parent = c
			return f
		end
		local function trail(pts, w, color, z)
			for i = 1, #pts - 1 do
				local a, b = pts[i], pts[i + 1]
				local n = math.ceil(math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) / (w * 0.6))
				for k = 0, n - 1 do
					local x, y = a[1] + (b[1] - a[1]) * k / n, a[2] + (b[2] - a[2]) * k / n
					rect(x - w / 2, x + w / 2, y - w / 2, y + w / 2, color, z, true, 2)
				end
			end
		end
		rect(WX0, 3080, WZ0, WZ1, SAND, 1)
		rect(WX0, 3000, WZ0, WZ1, LAND, 2)
		rect(4460, 5340, -1020, 1020, SAND, 2, 14)
		rect(4500, 5300, -980, 980, rgb(126, 168, 78), 3, 12)
		for _, l in ipairs({ { -3700, -2500, 180 }, { 1900, -4300, 170 }, { -200, 4000, 140 } }) do rect(l[1] - l[3], l[1] + l[3], l[2] - l[3], l[2] + l[3], SEA, 3, true) end
		trail(RIVER, 60, SEA, 3)
		trail(CURVE, 40, ROAD, 4)
		rect(-3372, -2128, 2128, 3582, rgb(150, 154, 150), 4)
		for _, x in ipairs(GRID.x) do rect(x - 12, x + 12, 2130, 3580, ROAD, 5, nil, 1) end
		for _, z in ipairs(GRID.z) do rect(-3370, -2130, z - 12, z + 12, ROAD, 5, nil, 1) end
		for a, b, x, z in string.gmatch(ROADS, "(-?%d+),(-?%d+),(-?%d+),(-?%d+)") do
			a, b, x, z = tonumber(a), tonumber(b), tonumber(x), tonumber(z)
			rect(math.min(a, x) - 12, math.max(a, x) + 12, math.min(b, z) - 12, math.max(b, z) + 12, ROAD, 5, nil, 2)
		end
		rect(-2650, -2150, -2540, -1860, rgb(96, 100, 70), 4, 4) -- база
		rect(-570, -270, 170, 430, rgb(128, 134, 142), 4)
		local strip = rgb(34, 36, 42)
		rect(-60, 60, -1200, 1200, strip, 6)
		rect(-1960, -1840, 2100, 4000, strip, 6)
		rect(4850, 4950, -700, 700, strip, 6)
		rect(-2256, -2181, 2743, 2817, rgb(244, 188, 4), 6) -- Бруно Бар
		rect(-331, -247, -3, 85, rgb(214, 52, 44), 6) -- Макдоналдс
		return c
	end
	local function marker(parent, icon, color, size)
		local m = Instance.new("TextLabel")
		m.AnchorPoint, m.Size = Vector2.new(0.5, 0.5), UDim2.fromOffset(size, size)
		m.BackgroundColor3, m.BorderSizePixel, m.ZIndex = color, 0, 20
		m.Font, m.TextScaled, m.Text, m.TextColor3 = Enum.Font.GothamBlack, true, icon, Color3.new(1, 1, 1)
		local r = Instance.new("UICorner")
		r.CornerRadius = UDim.new(1, 0)
		r.Parent = m
		local s = Instance.new("UIStroke")
		s.Color, s.Thickness, s.ApplyStrokeMode = Color3.new(1, 1, 1), 1.5, Enum.ApplyStrokeMode.Border
		s.Parent = m
		local p = Instance.new("UIPadding")
		p.PaddingTop, p.PaddingBottom = UDim.new(0.14, 0), UDim.new(0.14, 0)
		p.Parent = m
		m.Parent = parent
		return m
	end
	local function arrowOn(parent, size)
		local a = Instance.new("TextLabel")
		a.AnchorPoint, a.Size, a.BackgroundTransparency, a.ZIndex = Vector2.new(0.5, 0.5), UDim2.fromOffset(size, size), 1, 30
		a.Font, a.TextScaled, a.Text, a.TextColor3, a.TextStrokeTransparency = Enum.Font.GothamBlack, true, "▲", rgb(80, 230, 255), 0
		a.Parent = parent
		return a
	end

	---------------- точки
	local function points()
		local list = {}
		local function add(id, name, icon, color, x, z) table.insert(list, { id = id, name = name, icon = icon, color = color, x = x, z = z }) end
		local i = 0
		for x, z in string.gmatch(player:GetAttribute("FCHomes") or "", "(-?[%d%.]+),(-?[%d%.]+)") do
			i += 1
			add("home" .. i, i == 1 and "Мой дом" or "Мой дом №" .. i, "🏠", rgb(40, 150, 80), tonumber(x), tonumber(z))
		end
		local car = player:GetAttribute("FCCarAt")
		if car then add("car", "Моя машина", "🚗", rgb(40, 120, 200), car.X, car.Z) end
		for _, p in ipairs(Players:GetPlayers()) do
			local at = p ~= player and p:GetAttribute("FCPos")
			if at then add("p" .. p.UserId, p.DisplayName, "🙂", rgb(190, 70, 160), at.X, at.Z) end
		end
		add("bar", "Бруно Бар", "B", rgb(206, 150, 0), -2219, 2780)
		add("hall", "Мэрия", "🏛", rgb(38, 84, 150), -2665, 2780)
		add("mup", "МУП", "M", rgb(40, 70, 140), -2665, 2930)
		add("square", "Площадь", "⛲", rgb(70, 150, 200), -2525, 2780)
		add("grocery", "Продукты", "🛒", rgb(40, 140, 80), -2525, 2640)
		add("bank", "Банк", "🏦", rgb(24, 110, 76), -2515, 2930)
		add("mc", "Макдоналдс", "🍔", rgb(200, 50, 40), -289, 41)
		add("air", "Аэродром", "✈", rgb(70, 80, 95), -420, 300)
		add("city", "Городской аэропорт", "✈", rgb(70, 80, 95), -1800, 2800)
		local d, c = Net:GetAttribute("PtDealer"), Net:GetAttribute("PtPolice")
		if d then add("deal", "Барыга", "$", rgb(150, 110, 20), d.X, d.Z) end
		if c then add("cops", "Полиция", "🚓", rgb(30, 80, 180), c.X, c.Z) end
		add("base", "Военная база", "★", rgb(150, 50, 40), -2400, -2200)
		add("isle", "Остров-убежище", "🏝", rgb(30, 130, 130), 4900, 0)
		return list
	end
	local function me()
		local c = player.Character
		local r = c and c:FindFirstChild("HumanoidRootPart")
		if not r then return nil end
		local h = c:FindFirstChildOfClass("Humanoid")
		local seat = h and h.SeatPart
		local veh = seat and workspace:FindFirstChild("Flights") and seat:FindFirstAncestorWhichIsA("Model")
		while veh and veh.Parent ~= workspace.Flights and veh.Parent do veh = veh.Parent end
		if veh and veh.Parent ~= workspace.Flights then veh = nil end
		return r, seat, veh
	end
	local function far(x, z, at) -- как в полёте: километры игры
		return ("%.1f км"):format(math.sqrt((x - at.X) ^ 2 + (z - at.Z) ^ 2) * 0.28 / 1000 * 3)
	end

	---------------- мини-карта
	local K = 0.15 -- пикселей на студ
	local mini = box("Frame", UDim2.fromOffset(230, 190), UDim2.new(1, -22, 1, -26))
	mini.AnchorPoint, mini.ClipsDescendants, mini.BackgroundColor3, mini.BackgroundTransparency = Vector2.new(1, 1), true, SEA, 0
	mini.Visible = false
	local mc = canvas(mini)
	mc.Size = UDim2.fromOffset(WW * K, WH * K)
	local mArrow = arrowOn(mini, 24)
	mArrow.Position = UDim2.fromScale(0.5, 0.5)
	local mMarks = {}
	local goal = nil -- выбранная точка: { id, name, x, z }
	local hintL = Instance.new("TextLabel")
	hintL.Size, hintL.Position, hintL.ZIndex = UDim2.new(1, 0, 0, 20), UDim2.new(0, 0, 1, -20), 31
	hintL.BackgroundColor3, hintL.BackgroundTransparency, hintL.BorderSizePixel = BG, 0.25, 0
	hintL.Font, hintL.TextSize, hintL.TextColor3 = Enum.Font.GothamBold, 13, TEXT
	hintL.Parent = mini

	---------------- большая карта
	local over = Instance.new("ScreenGui")
	over.Name, over.ResetOnSpawn, over.IgnoreGuiInset, over.DisplayOrder, over.Enabled = "BigMap", false, true, 190, false
	over.Parent = player:WaitForChild("PlayerGui")
	local dim = Instance.new("TextButton")
	dim.Size, dim.BackgroundColor3, dim.BackgroundTransparency, dim.Text, dim.AutoButtonColor, dim.Selectable = UDim2.fromScale(1, 1), rgb(6, 10, 18), 0.15, "", false, false
	dim.Parent = over
	local view = Instance.new("Frame")
	view.AnchorPoint, view.Position, view.Size = Vector2.new(0, 0.5), UDim2.fromScale(0.04, 0.5), UDim2.fromScale(0.66, 0.86)
	view.BackgroundColor3, view.BorderSizePixel, view.ClipsDescendants = SEA, 0, true
	view.Parent = over
	local bc = canvas(view)
	local bArrow = arrowOn(bc, 30)
	local nameL = Instance.new("TextLabel")
	nameL.AnchorPoint, nameL.Size, nameL.ZIndex = Vector2.new(0.5, 1), UDim2.fromOffset(220, 26), 40
	nameL.BackgroundColor3, nameL.BackgroundTransparency, nameL.BorderSizePixel = BG, 0.1, 0
	nameL.Font, nameL.TextSize, nameL.TextColor3 = Enum.Font.GothamBlack, 16, YELLOW
	Instance.new("UICorner").Parent = nameL
	nameL.Parent = bc
	local side = Instance.new("Frame")
	side.AnchorPoint, side.Position, side.Size = Vector2.new(0, 0.5), UDim2.fromScale(0.715, 0.5), UDim2.fromScale(0.245, 0.86)
	side.BackgroundColor3, side.BorderSizePixel = BG, 0
	side.Parent = over
	Instance.new("UICorner").Parent = side
	local head = Instance.new("TextLabel")
	head.Size, head.BackgroundTransparency, head.Text = UDim2.new(1, 0, 0, 44), 1, "КАРТА"
	head.Font, head.TextSize, head.TextColor3 = Enum.Font.GothamBlack, 24, YELLOW
	head.Parent = side
	local help = Instance.new("TextLabel")
	help.AnchorPoint, help.Position, help.Size = Vector2.new(0, 1), UDim2.new(0, 10, 1, -6), UDim2.new(1, -20, 0, 84)
	help.BackgroundTransparency, help.TextWrapped, help.Font, help.TextSize, help.TextColor3 = 1, true, Enum.Font.GothamBold, 14, TEXT
	help.Parent = side
	local ROWS3 = 16
	local rows3, list, pick, zoom, open = {}, {}, 1, false, false
	local bMarks = {}

	local function setGoal(d)
		if not d or (goal and goal.id == d.id) then goal = nil else goal = { id = d.id, name = d.name, x = d.x, z = d.z } end
	end
	local function layout()
		local v = view.AbsoluteSize
		local k = math.min(v.X / WW, v.Y / WH) * (zoom and 3.2 or 1)
		bc.Size = UDim2.fromOffset(WW * k, WH * k)
		local d = list[pick]
		local ox, oy = (v.X - WW * k) / 2, (v.Y - WH * k) / 2
		if zoom and d then
			ox = math.clamp(v.X / 2 - (d.x - WX0) * k, v.X - WW * k, 0)
			oy = math.clamp(v.Y / 2 - (d.z - WZ0) * k, v.Y - WH * k, 0)
		end
		bc.Position = UDim2.fromOffset(ox, oy)
	end
	local function paint()
		local r, seat = me()
		local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
		for _, m in ipairs(bMarks) do m:Destroy() end
		bMarks = {}
		for i = 1, ROWS3 do
			local q, d = rows3[i], list[i]
			q.Visible = d ~= nil
			if d then
				local on = i == pick
				q.Text = "  " .. d.icon .. "  " .. d.name .. (r and ("   " .. far(d.x, d.z, r.Position)) or "") .. (goal and goal.id == d.id and "  ◎" or "")
				q.BackgroundColor3, q.TextColor3 = on and YELLOW or BG, on and rgb(20, 20, 20) or TEXT
				local m = marker(bc, d.icon, d.color, on and 40 or 26)
				m.Position = UDim2.fromScale((d.x - WX0) / WW, (d.z - WZ0) / WH)
				m.ZIndex = on and 25 or 20
				table.insert(bMarks, m)
				if on then
					nameL.Text = d.name
					nameL.Position = UDim2.new((d.x - WX0) / WW, 0, (d.z - WZ0) / WH, -24)
				end
			end
		end
		help.Text = pad and ("LB/RB или ▲▼ · A метка · Y крупнее" .. (seat and "" or " · X такси сюда") .. " · B закрыть")
			or (touch and "Нажми на место, чтобы поставить метку. Нажми на карту, чтобы закрыть" or ("↑↓ выбрать · Enter метка · Z крупнее" .. (seat and "" or " · T такси сюда") .. " · Tab закрыть"))
		layout()
	end
	local stop
	local function close()
		if not open then return end
		open = false
		over.Enabled = false
		if stop then stop() end
		stop = nil
	end
	local function usable()
		local r, seat, veh = me()
		if not r or player:GetAttribute("FCInLobby") == true or player:GetAttribute("FCHangarOpen") == true or player:GetAttribute("FCShift") ~= nil then return false end
		return true, seat, veh
	end
	local function show()
		if open or not usable() then return end
		list = points()
		while #list > ROWS3 do table.remove(list) end
		pick = math.clamp(pick, 1, #list)
		open = true
		over.Enabled = true
		paint()
		stop = padMenu("MapList", 9400, {
			{ function() pick = (pick - 2) % #list + 1 paint() end, Enum.KeyCode.DPadUp, Enum.KeyCode.ButtonL1, Enum.KeyCode.Up },
			{ function() pick = pick % #list + 1 paint() end, Enum.KeyCode.DPadDown, Enum.KeyCode.ButtonR1, Enum.KeyCode.Down },
			{ function() setGoal(list[pick]) paint() end, Enum.KeyCode.ButtonA, Enum.KeyCode.Return },
			{ function() zoom = not zoom paint() end, Enum.KeyCode.ButtonY, Enum.KeyCode.Z },
			{ function()
				local d = list[pick]
				local _, seat = me()
				local ev = Net:FindFirstChild("Taxi")
				if d and ev and not seat and d.id ~= "isle" and d.id ~= "car" then
					ev:FireServer("go", d.id)
					close()
				end
			end, Enum.KeyCode.ButtonX, Enum.KeyCode.T },
			{ close, Enum.KeyCode.ButtonB, Enum.KeyCode.Tab },
		})
	end
	for i = 1, ROWS3 do
		local q = Instance.new("TextButton")
		q.Size, q.Position = UDim2.new(1, -16, 0.047, 0), UDim2.new(0, 8, 0.075 + (i - 1) * 0.05, 0)
		q.BorderSizePixel, q.Selectable, q.Font, q.TextScaled = 0, false, Enum.Font.GothamBold, true
		q.TextXAlignment = Enum.TextXAlignment.Left
		local lim = Instance.new("UITextSizeConstraint")
		lim.MaxTextSize = 17
		lim.Parent = q
		Instance.new("UICorner").Parent = q
		q.Parent = side
		q.Activated:Connect(function()
			pick = i
			setGoal(list[i])
			paint()
		end)
		rows3[i] = q
	end
	dim.Activated:Connect(close)

	local btn = box("TextButton", UDim2.fromOffset(130, 42), UDim2.new(0, 328, 0, 58))
	btn.Font, btn.TextSize, btn.TextColor3 = Enum.Font.GothamBlack, 15, TEXT
	btn.Selectable = false
	btn.Activated:Connect(show)
	local function mapKey(key)
		local ok, seat, veh = usable()
		if not ok then return false end
		if key == Enum.KeyCode.ButtonR1 then return not seat end -- за рулём RB — это газ
		-- в вооружённой технике крестовина вверх занята оружием
		if key == Enum.KeyCode.DPadUp then return not (veh and (veh:GetAttribute("FCArmed") == true or veh:GetAttribute("FCTank") == true)) end
		return key == Enum.KeyCode.Tab
	end
	CAS:BindActionAtPriority("MapOpen", function(_, state, input)
		if not mapKey(input.KeyCode) then return Enum.ContextActionResult.Pass end
		if state == Enum.UserInputState.Begin then
			padLast[input.KeyCode] = os.clock()
			show()
		end
		return Enum.ContextActionResult.Sink
	end, false, 5400, Enum.KeyCode.DPadUp, Enum.KeyCode.ButtonR1, Enum.KeyCode.Tab)
	padBackup(function(key) return padLists == 0 and mapKey(key) end, show)

	---------------- метка в мире: видна сквозь всё, с расстоянием
	local post = Instance.new("Part")
	post.Name, post.Size, post.Transparency = "MapGoal", Vector3.new(1, 1, 1), 1
	post.Anchored, post.CanCollide, post.CanQuery, post.CanTouch = true, false, false, false
	local bb = Instance.new("BillboardGui")
	bb.Size, bb.AlwaysOnTop, bb.LightInfluence = UDim2.fromOffset(200, 54), true, 0
	bb.Parent = post
	local gl = Instance.new("TextLabel")
	gl.Size, gl.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	gl.Font, gl.TextSize, gl.TextColor3, gl.TextStrokeTransparency = Enum.Font.GothamBlack, 18, YELLOW, 0.1
	gl.Parent = bb

	local slowAt, pts = 0, {}
	while true do
		task.wait(0.05)
		local ok, seat, veh = usable()
		local r = ok and me()
		if open and not ok then close() end
		local flying = veh ~= nil and veh:GetAttribute("FCCar") ~= true -- в полёте своя карта
		mini.Visible = ok and not flying and not open and not touch
		btn.Visible = ok and not seat and not open
		if r then
			local at = r.Position
			if os.clock() > slowAt then
				slowAt = os.clock() + 1
				pts = points()
				local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
				local phone = isTouchIcon()
				if UserInputService.TouchEnabled then
					btn.Size = UDim2.fromOffset(64, 48)
					btn.Position = UDim2.new(1, -216, 0, 10)
				else
					btn.Size = UDim2.fromOffset(72, 56)
					btn.Position = UDim2.new(1, -312, 0, 8)
				end
				hudIcon(btn, "map", false, "Карта")
				for _, m in ipairs(mMarks) do m[1]:Destroy() end
				mMarks = {}
				for _, d in ipairs(pts) do
					local keep = goal and goal.id == d.id or string.sub(d.id, 1, 4) == "home" -- дом и метка видны у края, даже если далеко
					if d.id == (goal and goal.id) then goal.x, goal.z = d.x, d.z end
					table.insert(mMarks, { marker(mini, d.icon, d.color, (goal and goal.id == d.id) and 28 or 20), d, keep })
				end
				for x, z in string.gmatch(Net:GetAttribute("PtAtm") or "", "(-?[%d%.]+),(-?[%d%.]+)") do -- банкоматы: только на мини-карте
					table.insert(mMarks, { marker(mini, "$", rgb(24, 110, 76), 15), { id = "atm", x = tonumber(x), z = tonumber(z) }, false })
				end
				hintL.Text = goal and (goal.name .. "  " .. far(goal.x, goal.z, at)) or (pad and (seat and "▲ большая карта" or "RB — большая карта") or "Tab — большая карта")
				if open then
					local id = list[pick] and list[pick].id
					list = points()
					while #list > ROWS3 do table.remove(list) end
					pick = math.clamp(pick, 1, #list)
					for i, d in ipairs(list) do if d.id == id then pick = i end end
					paint()
				end
			end
			local look = (veh and veh:GetPivot() or r.CFrame).LookVector
			local yaw = math.deg(math.atan2(look.X, -look.Z))
			if mini.Visible then
				mc.Position = UDim2.fromOffset(115 - (at.X - WX0) * K, 95 - (at.Z - WZ0) * K)
				mArrow.Rotation = yaw
				for _, m in ipairs(mMarks) do
					local x, y = (m[2].x - at.X) * K, (m[2].z - at.Z) * K
					local out = math.max(math.abs(x) / 100, (y > 0 and y / 60 or -y / 80))
					m[1].Visible = out <= 1 or m[3]
					if out > 1 then x, y = x / out, y / out end
					m[1].Position = UDim2.fromOffset(115 + x, 95 + y)
				end
			end
			if open then
				bArrow.Rotation = yaw
				bArrow.Position = UDim2.fromScale(math.clamp((at.X - WX0) / WW, 0, 1), math.clamp((at.Z - WZ0) / WH, 0, 1))
			end
			if goal then
				if math.sqrt((goal.x - at.X) ^ 2 + (goal.z - at.Z) ^ 2) < 55 then goal = nil end
			end
			if goal then
				local dir = Vector3.new(goal.x - at.X, 0, goal.z - at.Z)
				local d = math.min(dir.Magnitude, 900) -- далёкую точку рисуем ближе, иначе её съедает туман и край видимости
				post.Position = at + dir.Unit * d + Vector3.new(0, 14 + d * 0.03, 0)
				gl.Text = goal.name .. "\n▼ " .. far(goal.x, goal.z, at)
				if not post.Parent then post.Parent = workspace end
			elseif post.Parent then
				post.Parent = nil
			end
		elseif post.Parent then
			post.Parent = nil
		end
	end
end)

---------------------------------------------------------------- БАНК: окно кассы и банкомата, таймер погони
task.spawn(function()
	local ev = Net:WaitForChild("Bank", 300)
	if not ev then return end
	local CAS = game:GetService("ContextActionService")
	local over = Instance.new("ScreenGui")
	over.Name, over.ResetOnSpawn, over.IgnoreGuiInset, over.DisplayOrder = "BankUI", false, true, 195
	over.Parent = player:WaitForChild("PlayerGui")
	local win = box("Frame", UDim2.fromOffset(440, 392), UDim2.fromScale(0.5, 0.5))
	win.AnchorPoint, win.BackgroundTransparency, win.Visible = Vector2.new(0.5, 0.5), 0, false
	win.Parent = over
	local function text(y, h, size, color)
		local l = Instance.new("TextLabel")
		l.Size, l.Position, l.BackgroundTransparency = UDim2.new(1, -20, 0, h), UDim2.fromOffset(10, y), 1
		l.Font, l.TextSize, l.TextColor3 = Enum.Font.GothamBlack, size, color
		l.Parent = win
		return l
	end
	text(8, 30, 20, YELLOW).Text = "БАНК «ЗОЛОТОЙ РЕЙС»"
	local cashL, bankL = text(42, 26, 18, TEXT), text(68, 28, 20, GREEN)
	local help = text(360, 24, 13, TEXT)
	local ITEMS = { { "Положить $100", 100 }, { "Положить $1000", 1000 }, { "Положить всё", 1e9 }, { "Снять $100", -100 }, { "Снять $1000", -1000 }, { "Снять всё", -1e9 } }
	local rows4, pick, open, from, stop = {}, 1, false, nil, nil
	local function paint()
		local pad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
		for i, r in ipairs(rows4) do
			r.BackgroundColor3 = i == pick and YELLOW or (ITEMS[i][2] > 0 and Color3.fromRGB(26, 70, 48) or Color3.fromRGB(30, 50, 84))
			r.TextColor3 = i == pick and Color3.fromRGB(20, 20, 20) or TEXT
		end
		help.Text = pad and "LB/RB или ▲▼ · A готово · B закрыть" or (touch and "Нажми кнопку. Отойди, чтобы закрыть" or "↑↓ выбрать · Enter готово · Q закрыть")
	end
	local function close()
		if not open then return end
		open = false
		win.Visible = false
		if stop then stop() end
		stop = nil
	end
	local function go(i)
		pick = i or pick
		paint()
		ev:FireServer(ITEMS[pick][2])
	end
	for i, d in ipairs(ITEMS) do
		local r = Instance.new("TextButton")
		r.Size, r.Position = UDim2.new(1, -24, 0, 38), UDim2.fromOffset(12, 102 + (i - 1) * 42)
		r.Font, r.TextSize, r.Text, r.Selectable, r.BorderSizePixel = Enum.Font.GothamBold, 18, d[1], false, 0
		Instance.new("UICorner").Parent = r
		r.Parent = win
		r.Activated:Connect(function() go(i) end)
		rows4[i] = r
	end
	ev.OnClientEvent:Connect(function(cash, bank)
		cashL.Text = "С собой: $" .. tostring(cash)
		bankL.Text = "На счёте: $" .. tostring(bank)
		if open then return end
		local c = player.Character
		from = c and c:GetPivot().Position
		open, pick = true, 1
		win.Visible = true
		paint()
		stop = padMenu("BankList", 9450, {
			{ function() pick = (pick - 2) % #ITEMS + 1 paint() end, Enum.KeyCode.DPadUp, Enum.KeyCode.ButtonL1, Enum.KeyCode.Up },
			{ function() pick = pick % #ITEMS + 1 paint() end, Enum.KeyCode.DPadDown, Enum.KeyCode.ButtonR1, Enum.KeyCode.Down },
			{ function() go() end, Enum.KeyCode.ButtonA, Enum.KeyCode.Return },
			{ close, Enum.KeyCode.ButtonB, Enum.KeyCode.Q },
		})
	end)

	local heist = box("TextLabel", UDim2.fromOffset(470, 50), UDim2.new(0.5, 0, 0, 108))
	heist.AnchorPoint, heist.BackgroundColor3, heist.BackgroundTransparency = Vector2.new(0.5, 0), Color3.fromRGB(150, 30, 30), 0.05
	heist.Font, heist.TextSize, heist.TextColor3, heist.Visible = Enum.Font.GothamBlack, 18, Color3.new(1, 1, 1), false
	while true do
		task.wait(0.2)
		local c = player.Character
		if open and (not c or not from or (c:GetPivot().Position - from).Magnitude > 12) then close() end
		local v = player:GetAttribute("FCHeist")
		heist.Visible = v ~= nil
		if v == "crack" then
			heist.Text = "ВСКРЫВАЕШЬ СЕЙФ — НЕ ОТХОДИ!"
		elseif v then
			local f = string.split(v, "|")
			heist.Text = "УХОДИ ОТ ПОЛИЦИИ: " .. f[1] .. " с" .. (f[2] ~= "0" and ("  ·  в мешке $" .. f[2]) or "")
		end
	end
end)

---------------------------------------------------------------- ЧАСЫ: день или ночь и сколько осталось
task.spawn(function()
	local clock = box("Frame", UDim2.fromOffset(230, 44), UDim2.new(1, -22, 1, -222)) -- над мини-картой
	clock.AnchorPoint, clock.BackgroundTransparency, clock.Visible = Vector2.new(1, 1), 0.92, false
	local clockStroke = clock:FindFirstChildOfClass("UIStroke")
	if clockStroke then clockStroke.Transparency = 0.85 end
	if touch then
		clock.AnchorPoint, clock.Position, clock.Size = Vector2.zero, UDim2.fromOffset(10, 8), UDim2.fromOffset(150, 36)
		clock.BackgroundTransparency = 1
	end
	local function label(y, h, size)
		local l = Instance.new("TextLabel")
		l.Size, l.Position, l.BackgroundTransparency = UDim2.new(1, -12, 0, h), UDim2.fromOffset(6, y), 1
		l.Font, l.TextSize, l.TextColor3 = Enum.Font.GothamBlack, size, TEXT
		l.Parent = clock
		return l
	end
	local top, sub = label(2, 20, 17), label(20, 16, 13)
	local line = Instance.new("Frame") -- полоска: сколько прошло дня или ночи
	line.Position, line.BorderSizePixel = UDim2.new(0, 6, 1, -6), 0
	line.Parent = clock
	local SUN, MOON, WARN = Color3.fromRGB(255, 214, 90), Color3.fromRGB(150, 185, 255), Color3.fromRGB(255, 150, 60)
	while true do
		task.wait(0.25)
		local t, left = workspace:GetAttribute("FCTime"), workspace:GetAttribute("FCTimeLeft")
		local c = player.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		local veh = h and h.SeatPart
		local fl = workspace:FindFirstChild("Flights")
		while veh and veh.Parent ~= fl do veh = veh.Parent end -- скамейка или стул — не транспорт
		clock.Visible = t ~= nil and left ~= nil and h ~= nil and player:GetAttribute("FCInLobby") ~= true and player:GetAttribute("FCHangarOpen") ~= true
			and (not veh or not touch and veh:GetAttribute("FCCar") == true)
		if clock.Visible then
			local day = t >= 6 and t < 18
			local color = day and (left <= 60 and WARN or SUN) or MOON
			top.Text = ("%s  %02d:%02d"):format(day and "ДЕНЬ" or "НОЧЬ", math.floor(t), math.floor(t % 1 * 6) * 10)
			top.TextColor3 = color
			sub.Text = ("%s через %d:%02d"):format(day and "ночь" or "утро", left // 60, left % 60)
			line.Size = UDim2.new(math.clamp(day and (t - 6) / 12 or (t - 18) % 24 / 12, 0, 1), -12, 0, 3)
			line.BackgroundColor3 = color
		end
	end
end)

---------------------------------------------------------------- МОИ ВЕЩИ: сумка игрока (покупки из магазинов)
-- Открыть: кнопка «ВЕЩИ», клавиша I, на геймпаде левый курок LT (пешком он свободен; кнопку «два квадрата» занимает сам Roblox).
-- Внутри: мышь и палец — нажать карточку и кнопку действия; геймпад — крестовина, A, LB/RB вкладки, B закрыть;
-- клавиатура — стрелки, Enter, Q или I закрыть. Что лежит в сумке и что можно сделать — решает сервер (ShopService).
task.spawn(function()
	local ev = Net:WaitForChild("Inventory", 300)
	local Catalog = ReplicatedStorage:WaitForChild("ShopCatalog", 60)
	if not ev or not Catalog then return end
	Catalog = require(Catalog)
	local CAS = game:GetService("ContextActionService")
	local cam = workspace.CurrentCamera

	local state = { c = {}, w = {} } -- что прислал сервер
	local TABS = { { "ВСЁ", nil }, { "ЕДА", "consumable" }, { "ВЕЩИ", "item" }, { "ВНЕШНОСТЬ", "look" } }
	local tab, pick, open, stop, list = 1, 1, false, nil, {}
	local COLS = 4

	local over = Instance.new("ScreenGui")
	over.Name, over.ResetOnSpawn, over.IgnoreGuiInset, over.DisplayOrder = "MyItems", false, true, 198
	over.Parent = player:WaitForChild("PlayerGui")
	local win = box("Frame", UDim2.fromOffset(600, 430), UDim2.fromScale(0.5, 0.5))
	win.AnchorPoint, win.BackgroundTransparency, win.Visible = Vector2.new(0.5, 0.5), 0, false
	win.Parent = over
	local fit = Instance.new("UIScale") -- на телефоне окно меньше, на большом экране не растёт
	fit.Parent = win

	local function text(parent, pos, size, ts, color, font)
		local l = Instance.new("TextLabel")
		l.Position, l.Size, l.BackgroundTransparency = pos, size, 1
		l.Font, l.TextSize, l.TextColor3 = font or Enum.Font.GothamBlack, ts, color
		l.TextWrapped = true
		l.Parent = parent
		return l
	end
	local title = text(win, UDim2.fromOffset(16, 8), UDim2.new(1, -150, 0, 32), 22, YELLOW)
	title.TextXAlignment, title.Text = Enum.TextXAlignment.Left, "МОИ ВЕЩИ"
	-- сила, выносливость и сытость (ShopService: атрибуты FCStr / FCSta / FCFood)
	local stats = text(win, UDim2.fromOffset(170, 12), UDim2.new(1, -310, 0, 24), 14, TEXT, Enum.Font.GothamBold)
	stats.TextXAlignment = Enum.TextXAlignment.Left
	local function showStats()
		local food = player:GetAttribute("FCFood") or 0
		stats.Text = ("💪 Сила %d   🏃 Выносливость %d   🍔 Сытость %d%%"):format(player:GetAttribute("FCStr") or 0, player:GetAttribute("FCSta") or 0, food)
		stats.TextColor3 = food <= 35 and Color3.fromRGB(255, 120, 100) or TEXT
	end
	for _, a in ipairs({ "FCStr", "FCSta", "FCFood" }) do player:GetAttributeChangedSignal(a):Connect(showStats) end
	showStats()
	local shut = Instance.new("TextButton")
	shut.AnchorPoint, shut.Position, shut.Size = Vector2.new(1, 0), UDim2.new(1, -10, 0, 8), UDim2.fromOffset(120, 32)
	shut.BackgroundColor3, shut.BorderSizePixel, shut.Selectable = Color3.fromRGB(70, 40, 40), 0, false
	shut.Font, shut.TextSize, shut.TextColor3, shut.Text = Enum.Font.GothamBold, 15, TEXT, "ЗАКРЫТЬ"
	Instance.new("UICorner").Parent = shut
	shut.Parent = win

	local tabBtns = {}
	for i, t in ipairs(TABS) do
		local b = Instance.new("TextButton")
		b.Position, b.Size = UDim2.fromOffset(16 + (i - 1) * 140, 46), UDim2.fromOffset(132, 30)
		b.BorderSizePixel, b.Selectable, b.Font, b.TextSize, b.Text = 0, false, Enum.Font.GothamBold, 14, t[1]
		Instance.new("UICorner").Parent = b
		b.Parent = win
		tabBtns[i] = b
	end

	-- сетка карточек слева, описание справа
	local grid = Instance.new("ScrollingFrame")
	grid.Position, grid.Size = UDim2.fromOffset(16, 84), UDim2.fromOffset(372, 300)
	grid.BackgroundTransparency, grid.BorderSizePixel, grid.ScrollBarThickness = 1, 0, 8
	grid.ScrollingDirection, grid.AutomaticCanvasSize, grid.CanvasSize = Enum.ScrollingDirection.Y, Enum.AutomaticSize.Y, UDim2.new()
	grid.Selectable = false
	grid.Parent = win
	local lay = Instance.new("UIGridLayout")
	lay.CellSize, lay.CellPadding, lay.SortOrder = UDim2.fromOffset(84, 96), UDim2.fromOffset(6, 6), Enum.SortOrder.LayoutOrder
	lay.Parent = grid
	local empty = text(win, UDim2.fromOffset(24, 140), UDim2.fromOffset(356, 120), 17, TEXT, Enum.Font.GothamBold)
	empty.Text = "Сумка пуста.\nКупи что-нибудь в бургерной у аэродрома или в Бруно Баре в городе: кнопка «В сумку»."

	local side = Instance.new("Frame")
	side.Position, side.Size = UDim2.fromOffset(398, 84), UDim2.fromOffset(186, 300)
	side.BackgroundColor3, side.BackgroundTransparency, side.BorderSizePixel = Color3.fromRGB(24, 36, 58), 0.1, 0
	Instance.new("UICorner").Parent = side
	side.Parent = win
	local bigIcon = text(side, UDim2.fromOffset(0, 6), UDim2.new(1, 0, 0, 64), 52, TEXT, Enum.Font.GothamBold)
	local nameL = text(side, UDim2.fromOffset(8, 72), UDim2.new(1, -16, 0, 44), 17, YELLOW)
	local kindL = text(side, UDim2.fromOffset(8, 116), UDim2.new(1, -16, 0, 20), 13, Color3.fromRGB(150, 190, 230), Enum.Font.GothamBold)
	local descL = text(side, UDim2.fromOffset(8, 138), UDim2.new(1, -16, 0, 96), 14, TEXT, Enum.Font.Gotham)
	descL.TextYAlignment = Enum.TextYAlignment.Top
	local act = Instance.new("TextButton")
	act.AnchorPoint, act.Position, act.Size = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -10), UDim2.new(1, -20, 0, 46)
	act.BackgroundColor3, act.BorderSizePixel, act.Selectable = GREEN, 0, false
	act.Font, act.TextSize, act.TextColor3 = Enum.Font.GothamBlack, 18, Color3.fromRGB(16, 30, 20)
	Instance.new("UICorner").Parent = act
	act.Parent = side
	local help = text(win, UDim2.new(0, 16, 1, -40), UDim2.new(1, -32, 0, 32), 13, TEXT, Enum.Font.GothamBold)

	local function isPad() return string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad" end
	local function actionOf(id)
		local it = Catalog.get(id)
		if not it then return nil end
		if it.kind == "consumable" then return state.e and "ЕШЬ…" or "СЪЕСТЬ" end
		if it.kind == "look" then return state.w[it.slot or "head"] == id and "СНЯТЬ" or "НАДЕТЬ" end
		if it.hand then return state.h == id and "УБРАТЬ ИЗ РУКИ" or "ВЗЯТЬ В РУКУ" end
		return nil
	end
	local function rebuild() -- список товаров текущей вкладки
		list = {}
		for id, n in pairs(state.c) do
			local it = Catalog.get(id)
			if it and n > 0 and (TABS[tab][2] == nil or it.kind == TABS[tab][2]) then table.insert(list, id) end
		end
		table.sort(list, function(a, b)
			local ia, ib = Catalog.get(a), Catalog.get(b)
			local ka, kb = Catalog.KINDS[ia.kind].order, Catalog.KINDS[ib.kind].order
			if ka ~= kb then return ka < kb end
			return ia.name < ib.name
		end)
		pick = math.clamp(pick, 1, math.max(1, #list))
	end
	local cards = {}
	local function paint()
		for i, b in ipairs(tabBtns) do
			b.BackgroundColor3 = i == tab and YELLOW or Color3.fromRGB(30, 50, 84)
			b.TextColor3 = i == tab and Color3.fromRGB(20, 20, 20) or TEXT
		end
		for i = #cards + 1, #list do -- карточек не хватает: доделать
			local c = Instance.new("TextButton")
			c.Text, c.AutoButtonColor, c.BorderSizePixel, c.Selectable = "", true, 0, false
			Instance.new("UICorner").Parent = c
			local s = Instance.new("UIStroke")
			s.ApplyStrokeMode, s.Thickness = Enum.ApplyStrokeMode.Border, 3
			s.Parent = c
			local ic = text(c, UDim2.fromOffset(0, 4), UDim2.new(1, 0, 0, 46), 36, TEXT, Enum.Font.GothamBold)
			local nm = text(c, UDim2.fromOffset(3, 50), UDim2.new(1, -6, 0, 28), 11, TEXT, Enum.Font.GothamBold)
			local ct = text(c, UDim2.new(0, 3, 1, -18), UDim2.new(1, -6, 0, 16), 12, YELLOW, Enum.Font.GothamBlack)
			ct.TextXAlignment = Enum.TextXAlignment.Right
			c.Parent = grid
			c.Activated:Connect(function()
				if pick == i then -- второе нажатие по той же карточке — действие
					if list[i] then ev:FireServer("use", list[i]) end
				end
				pick = i
				paint()
			end)
			cards[i] = { btn = c, stroke = s, icon = ic, name = nm, count = ct }
		end
		for i, c in ipairs(cards) do
			local id = list[i]
			c.btn.Visible = id ~= nil
			if id then
				local it = Catalog.get(id)
				local on = (it.kind == "look" and state.w[it.slot or "head"] == id) or state.h == id
				c.btn.LayoutOrder = i
				c.btn.BackgroundColor3 = i == pick and Color3.fromRGB(70, 62, 24) or Color3.fromRGB(24, 36, 58)
				c.stroke.Color = i == pick and YELLOW or (on and GREEN or LINE)
				c.icon.Text = it.icon or "?"
				c.name.Text = it.name
				c.count.Text = it.kind == "consumable" and ("×" .. (state.c[id] or 0)) or (on and (it.kind == "look" and "НАДЕТО" or "В РУКЕ") or "")
			end
		end
		empty.Visible = #list == 0
		empty.Text = next(state.c) == nil and "Сумка пуста.\nКупи что-нибудь в бургерной у аэродрома или в Бруно Баре в городе: кнопка «В сумку»."
			or "На этой вкладке пусто."
		local id = list[pick]
		local it = id and Catalog.get(id)
		side.Visible = it ~= nil
		if it then
			bigIcon.Text = it.icon or "?"
			nameL.Text = it.name
			kindL.Text = Catalog.KINDS[it.kind].name .. (it.kind == "consumable" and ("  ·  в сумке " .. (state.c[id] or 0)) or "")
			descL.Text = it.desc or ""
			local a = actionOf(id)
			act.Visible = a ~= nil
			act.Text = (isPad() and "A · " or "") .. (a or "")
			act.AutoButtonColor = not state.e
		end
		local cur = cards[pick] and cards[pick].btn -- держим выбранную карточку в видимой части
		if cur and cur.Visible then
			local k = math.max(fit.Scale, 0.01)
			local up = (cur.AbsolutePosition.Y - grid.AbsolutePosition.Y) / k
			local down = (cur.AbsolutePosition.Y + cur.AbsoluteSize.Y - grid.AbsolutePosition.Y - grid.AbsoluteSize.Y) / k
			if up < 0 then grid.CanvasPosition = Vector2.new(0, math.max(0, grid.CanvasPosition.Y + up))
			elseif down > 0 then grid.CanvasPosition = Vector2.new(0, grid.CanvasPosition.Y + down) end
		end
		help.Text = isPad() and "Крестовина — выбрать · A — действие · LB/RB — вкладки · B или LT — закрыть"
			or (touch and "Нажми на вещь, потом на зелёную кнопку" or "Стрелки — выбрать · Enter или двойной клик — действие · Q или I — закрыть")
	end
	local function useNow()
		local id = list[pick]
		if id and actionOf(id) and not state.e then ev:FireServer("use", id) end
	end
	act.Activated:Connect(useNow)
	for i, b in ipairs(tabBtns) do
		b.Activated:Connect(function()
			tab, pick = i, 1
			rebuild()
			paint()
		end)
	end

	local function usable()
		local c = player.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		return h ~= nil and h.Health > 0 and not h.SeatPart and player:GetAttribute("FCInLobby") ~= true
			and player:GetAttribute("FCHangarOpen") ~= true and player:GetAttribute("FCShift") == nil
	end
	local function close()
		if not open then return end
		open = false
		win.Visible = false
		if stop then stop() end
		stop = nil
	end
	local function move(dx, dy)
		if #list == 0 then return end
		local i = pick + dx + dy * COLS
		if dx ~= 0 then i = math.clamp(i, 1, #list) end
		if dy ~= 0 and (i < 1 or i > #list) then i = dy > 0 and #list or pick end
		pick = i
		paint()
	end
	local function show()
		if open or not usable() then return end
		open = true
		fit.Scale = math.clamp(math.min(cam.ViewportSize.X / 640, cam.ViewportSize.Y / 470), 0.5, 1.15)
		rebuild()
		win.Visible = true
		paint()
		ev:FireServer("get")
		stop = padMenu("MyItemsList", 9460, {
			{ function() move(-1, 0) end, Enum.KeyCode.DPadLeft, Enum.KeyCode.Left },
			{ function() move(1, 0) end, Enum.KeyCode.DPadRight, Enum.KeyCode.Right },
			{ function() move(0, -1) end, Enum.KeyCode.DPadUp, Enum.KeyCode.Up },
			{ function() move(0, 1) end, Enum.KeyCode.DPadDown, Enum.KeyCode.Down },
			{ useNow, Enum.KeyCode.ButtonA, Enum.KeyCode.Return },
			{ function() tab = (tab - 2) % #TABS + 1 pick = 1 rebuild() paint() end, Enum.KeyCode.ButtonL1 },
			{ function() tab = tab % #TABS + 1 pick = 1 rebuild() paint() end, Enum.KeyCode.ButtonR1 },
			{ close, Enum.KeyCode.ButtonB, Enum.KeyCode.Q, Enum.KeyCode.I, Enum.KeyCode.ButtonL2 },
		})
	end
	shut.Activated:Connect(close)

	ev.OnClientEvent:Connect(function(what, data)
		if what ~= "state" or type(data) ~= "table" then return end
		local keep = list[pick]
		state = { c = type(data.c) == "table" and data.c or {}, w = type(data.w) == "table" and data.w or {}, h = data.h, e = data.e == true }
		if open then
			rebuild()
			for i, id in ipairs(list) do if id == keep then pick = i end end
			paint()
		end
	end)
	ev:FireServer("get")
	player:GetAttributeChangedSignal("FCOpenItems"):Connect(function()
		if player:GetAttribute("FCOpenItems") then show() end
	end)

	-- кнопка на экране: на компьютере справа от «КАРТА», на планшете под «ТАКСИ»
	local btn = box("TextButton", UDim2.fromOffset(130, 42), touch and UDim2.new(0, 190, 0, 106) or UDim2.new(0, 466, 0, 58))
	btn.Font, btn.TextSize, btn.TextColor3, btn.Selectable = Enum.Font.GothamBlack, 15, TEXT, false
	btn.Activated:Connect(function() if open then close() else show() end end)
	CAS:BindActionAtPriority("MyItemsOpen", function(_, state2, input)
		if open or not usable() then return Enum.ContextActionResult.Pass end
		if state2 == Enum.UserInputState.Begin then
			padLast[input.KeyCode] = os.clock()
			show()
		end
		return Enum.ContextActionResult.Sink
	end, false, 5300, Enum.KeyCode.I, Enum.KeyCode.ButtonL2)
	padBackup(function(key) return key == Enum.KeyCode.ButtonL2 and padLists == 0 and not open and usable() end, show)

	while true do
		task.wait(0.25)
		local ok = usable()
		if open and not ok then close() end
		btn.Visible = false
		if ok then
			local n = 0
			for _, v in pairs(state.c) do n += v end
			local phone = isTouchIcon()
			btn.Visible = false -- Вещи открываются из «Ещё»
			btn.Size = UDim2.fromOffset(72, 56)
			btn.Position = UDim2.new(1, -180, 0, 70)
		end
		if open then paint() end
	end
end)

---------------------------------------------------------------- ДИСКОТЕКА в доме: пол переливается, шар крутится, играет музыка
-- Плитки и шар помечает сервер (MapFeatures, теги FCDance / FCDiscoBall). Всё здесь — только у этого игрока на экране.
task.spawn(function()
	local CS = game:GetService("CollectionService")
	local SoundService = game:GetService("SoundService")
	local TRACKS = { "Music7", "Music8", "Music9", "Music6", "Music10" }
	local lib = ReplicatedStorage:WaitForChild("FlyCrashSounds", 30)
	local disco, mainVol, ti = nil, nil, math.random(#TRACKS)
	local function startMusic()
		if disco or not lib then return end
		for _ = 1, #TRACKS do
			local src = lib:FindFirstChild(TRACKS[ti])
			ti = ti % #TRACKS + 1
			if src and src:IsA("Sound") then
				disco = src:Clone()
				if disco.SoundId == "" and disco:GetAttribute("SndId") then disco.SoundId = disco:GetAttribute("SndId") end
				disco.Name, disco.Looped, disco.Volume = "FlyCrashDisco", false, 0.6
				disco.Parent = SoundService
				disco.Ended:Connect(function()
					if disco then disco:Destroy() disco = nil end -- следующий трек на следующем шаге цикла
				end)
				disco:Play()
				break
			end
		end
		local main = SoundService:FindFirstChild("FlyCrashMusic") -- общая музыка игры замолкает, пока танцуешь
		if main and not mainVol then mainVol = main.Volume main.Volume = 0 end
	end
	local function stopMusic()
		if disco then disco:Destroy() disco = nil end
		local main = SoundService:FindFirstChild("FlyCrashMusic")
		if main and mainVol then main.Volume = mainVol end
		mainVol = nil
	end
	local spin = 0
	while true do
		local dt = task.wait(0.1)
		local ch = player.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		local pos = root and root.Position
		local inDisco, seeDisco = false, {}
		for _, ball in ipairs(CS:GetTagged("FCDiscoBall")) do
			if pos and ball:IsDescendantOf(workspace) then
				local d = ball.Position - pos
				if d.Magnitude < 220 then seeDisco[ball] = true end
				-- танцпол под шаром: ±32 по горизонтали, по высоте в пределах этажа
				if Vector2.new(d.X, d.Z).Magnitude < 32 and d.Y > 0 and d.Y < 14 then inDisco = true end
			end
		end
		if next(seeDisco) then
			local t = os.clock()
			local beat = math.floor(t * 2) -- два «удара» в секунду
			spin += dt * 1.5
			for ball in pairs(seeDisco) do
				ball.CFrame = CFrame.new(ball.Position) * CFrame.Angles(0, spin, 0)
				local l = ball:FindFirstChildOfClass("PointLight")
				if l then l.Color = Color3.fromHSV((t * 0.2) % 1, 0.6, 1) end
			end
			for _, tile in ipairs(CS:GetTagged("FCDance")) do
				if pos and (tile.Position - pos).Magnitude < 220 then
					local i, j = tile:GetAttribute("I") or 0, tile:GetAttribute("J") or 0
					local hue = ((i * 2 + j * 3) / 10 + beat * 0.13 + ((i + j + beat) % 3 == 0 and 0.5 or 0)) % 1
					local flash = (i + j + beat) % 4 == 0
					tile.Color = Color3.fromHSV(hue, 0.8, flash and 1 or 0.75)
				end
			end
		end
		if inDisco then startMusic() else stopMusic() end
	end
end)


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
		btn.Visible = false -- МУП без кружка «M»; вход через двери здания
		btn.Size = UDim2.fromOffset(72, 56)
	end
end)

---------------------------------------------------------------- ХОЛОДИЛЬНИК: список еды дома и в сумке
task.spawn(function()
	local ev = Net:WaitForChild("Inventory", 300)
	local CatalogMod = ReplicatedStorage:WaitForChild("ShopCatalog", 60)
	if not ev or not CatalogMod then return end
	local Catalog = require(CatalogMod)
	local open = false
	local snap = { fr = {}, bag = {}, total = 0, max = 80 }

	local over = Instance.new("ScreenGui")
	over.Name, over.ResetOnSpawn, over.IgnoreGuiInset, over.DisplayOrder = "HomeFridge", false, true, 199
	over.Parent = player:WaitForChild("PlayerGui")
	local win = box("Frame", UDim2.fromOffset(720, 470), UDim2.fromScale(0.5, 0.5))
	win.AnchorPoint, win.BackgroundTransparency, win.Visible = Vector2.new(0.5, 0.5), 0, false
	win.Parent = over
	local fit = Instance.new("UIScale")
	fit.Parent = win
	local function fitWin()
		local cam = workspace.CurrentCamera
		local vs = cam and cam.ViewportSize
		if vs then
			fit.Scale = math.clamp(math.min(vs.X / 760, vs.Y / 540), 0.5, 1)
		end
	end
	fitWin()
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency, title.Position, title.Size = 1, UDim2.fromOffset(16, 8), UDim2.new(1, -160, 0, 32)
	title.Font, title.TextSize, title.TextColor3, title.TextXAlignment = Enum.Font.GothamBlack, 22, YELLOW, Enum.TextXAlignment.Left
	title.Text = "ХОЛОДИЛЬНИК"
	title.Parent = win
	local shut = Instance.new("TextButton")
	shut.AnchorPoint, shut.Position, shut.Size = Vector2.new(1, 0), UDim2.new(1, -10, 0, 8), UDim2.fromOffset(120, 32)
	shut.BackgroundColor3, shut.BorderSizePixel, shut.Font, shut.TextSize, shut.TextColor3, shut.Text = Color3.fromRGB(70, 40, 40), 0, Enum.Font.GothamBold, 15, TEXT, "ЗАКРЫТЬ"
	Instance.new("UICorner").Parent = shut
	shut.Parent = win
	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency, hint.Position, hint.Size = 1, UDim2.fromOffset(16, 42), UDim2.new(1, -32, 0, 40)
	hint.Font, hint.TextSize, hint.TextColor3, hint.TextXAlignment = Enum.Font.GothamBold, 14, TEXT, Enum.TextXAlignment.Left
	hint.TextWrapped, hint.TextYAlignment = true, Enum.TextYAlignment.Top
	hint.Parent = win

	local function column(x, caption)
		local head = Instance.new("TextLabel")
		head.BackgroundTransparency, head.Position, head.Size = 1, UDim2.fromOffset(x, 88), UDim2.fromOffset(336, 24)
		head.Font, head.TextSize, head.TextColor3, head.TextXAlignment = Enum.Font.GothamBlack, 16, YELLOW, Enum.TextXAlignment.Left
		head.Text = caption
		head.Parent = win
		local list = Instance.new("ScrollingFrame")
		list.Position, list.Size = UDim2.fromOffset(x, 116), UDim2.fromOffset(336, 330)
		list.BackgroundColor3, list.BackgroundTransparency, list.BorderSizePixel = Color3.fromRGB(18, 28, 46), 0.15, 0
		list.ScrollBarThickness, list.AutomaticCanvasSize, list.CanvasSize = 6, Enum.AutomaticSize.Y, UDim2.new()
		list.Parent = win
		Instance.new("UICorner").Parent = list
		local lay = Instance.new("UIListLayout")
		lay.Padding, lay.SortOrder = UDim.new(0, 6), Enum.SortOrder.LayoutOrder
		lay.Parent = list
		local pad = Instance.new("UIPadding")
		pad.PaddingTop, pad.PaddingBottom, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 8)
		pad.Parent = list
		return list
	end
	local fridgeList = column(16, "В холодильнике")
	local bagList = column(368, "В сумке — можно положить")

	local function clear(list)
		for _, ch in ipairs(list:GetChildren()) do
			if ch:IsA("Frame") or ch:IsA("TextLabel") then ch:Destroy() end
		end
	end
	local function sortedIds(map)
		local ids = {}
		for id, n in pairs(map or {}) do
			if n and n > 0 and Catalog.get(id) then table.insert(ids, id) end
		end
		table.sort(ids, function(a, b)
			return (Catalog.get(a).name or a) < (Catalog.get(b).name or b)
		end)
		return ids
	end
	local function row(list, order, id, n, action, dir)
		local it = Catalog.get(id)
		local r = Instance.new("Frame")
		r.Size, r.BackgroundColor3, r.BorderSizePixel, r.LayoutOrder = UDim2.new(1, -8, 0, 48), Color3.fromRGB(24, 36, 58), 0, order
		r.Parent = list
		Instance.new("UICorner").Parent = r
		local icon = Instance.new("TextLabel")
		icon.BackgroundTransparency, icon.Position, icon.Size = 1, UDim2.fromOffset(4, 0), UDim2.fromOffset(36, 48)
		icon.Font, icon.TextSize, icon.TextColor3, icon.Text = Enum.Font.GothamBold, 26, TEXT, (it and it.icon) or "?"
		icon.Parent = r
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency, name.Position, name.Size = 1, UDim2.fromOffset(42, 0), UDim2.new(1, -164, 1, 0)
		name.Font, name.TextSize, name.TextColor3, name.TextXAlignment = Enum.Font.GothamBold, 15, TEXT, Enum.TextXAlignment.Left
		name.Text = (it and it.name or id) .. "  ×" .. n
		name.Parent = r
		local btn = Instance.new("TextButton")
		btn.AnchorPoint, btn.Position, btn.Size = Vector2.new(1, 0.5), UDim2.new(1, -8, 0.5, 0), UDim2.fromOffset(112, 32)
		btn.BackgroundColor3, btn.BorderSizePixel = dir == "take" and GREEN or Color3.fromRGB(215, 140, 40), 0
		btn.Font, btn.TextSize, btn.TextColor3, btn.Text = Enum.Font.GothamBlack, 11, Color3.fromRGB(16, 24, 18), action
		btn.TextWrapped, btn.TextScaled, btn.ClipsDescendants = false, false, false
		Instance.new("UICorner").Parent = btn
		btn.Parent = r
		btn.Activated:Connect(function()
			ev:FireServer(dir == "take" and "fridgeTake" or "fridgePut", id, 1)
		end)
	end
	local function paint()
		clear(fridgeList)
		clear(bagList)
		hint.Text = ("В холодильнике %d из %d. Еда не пропадает: положи из сумки или забери в сумку."):format(snap.total or 0, snap.max or 80)
		local fridgeIds = sortedIds(snap.fr)
		if #fridgeIds == 0 then
			local empty = Instance.new("TextLabel")
			empty.BackgroundTransparency, empty.Size = 1, UDim2.new(1, -8, 0, 60)
			empty.Font, empty.TextSize, empty.TextColor3, empty.TextWrapped = Enum.Font.GothamBold, 14, TEXT, true
			empty.Text = "Пусто. Купи еду и положи сюда из сумки."
			empty.Parent = fridgeList
		else
			for i, id in ipairs(fridgeIds) do
				row(fridgeList, i, id, snap.fr[id], "ВЗЯТЬ", "take")
			end
		end
		local bagIds = sortedIds(snap.bag)
		if #bagIds == 0 then
			local empty = Instance.new("TextLabel")
			empty.BackgroundTransparency, empty.Size = 1, UDim2.new(1, -8, 0, 60)
			empty.Font, empty.TextSize, empty.TextColor3, empty.TextWrapped = Enum.Font.GothamBold, 14, TEXT, true
			empty.Text = "В сумке нет еды."
			empty.Parent = bagList
		else
			for i, id in ipairs(bagIds) do
				row(bagList, i, id, snap.bag[id], "ПОЛОЖИТЬ", "put")
			end
		end
	end
	local function close()
		open = false
		win.Visible = false
	end
	local function show()
		open = true
		win.Visible = true
		fitWin()
		paint()
	end
	shut.Activated:Connect(close)
	ev.OnClientEvent:Connect(function(what, data)
		if what == "fridge" and type(data) == "table" then
			snap = {
				fr = type(data.fr) == "table" and data.fr or {},
				bag = type(data.bag) == "table" and data.bag or {},
				total = tonumber(data.total) or 0,
				max = tonumber(data.max) or 80,
			}
			show()
		elseif what == "state" and open and type(data) == "table" then
			local bag = {}
			for id, n in pairs(type(data.c) == "table" and data.c or {}) do
				local it = Catalog.get(id)
				if it and it.kind == "consumable" and n > 0 then bag[id] = n end
			end
			snap.bag = bag
			paint()
		end
	end)
	player:GetAttributeChangedSignal("FCInLobby"):Connect(function()
		if player:GetAttribute("FCInLobby") == true then close() end
	end)
end)
