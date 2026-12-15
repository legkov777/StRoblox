-- BotRace: табло «кто больше спас» (игроки и боты)
-- Куда: StarterPlayer > StarterPlayerScripts -> LocalScript с именем BotRace.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local player = Players.LocalPlayer
local Net = ReplicatedStorage:WaitForChild("FlyCrash")

local BG, LINE = Color3.fromRGB(12, 22, 38), Color3.fromRGB(70, 170, 255)
local TEXT, YELLOW, GREEN = Color3.fromRGB(236, 240, 245), Color3.fromRGB(255, 210, 60), Color3.fromRGB(80, 220, 130)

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
				rows[i][1].Text = i .. ". " .. f[1] .. (f[3] == "0" and " [бот]" or "")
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
