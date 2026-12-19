-- LoadingGui: картинка аэропорта из пикселей места, без битого rbxasset.
-- Название и прогресс видны сразу. Картинка рисуется фоном, пока идёт загрузка.
-- Пустой ImageContent Roblox рисует клеткой: пока пикселей нет, остаётся однотонный фон.
local RF = game:GetService("ReplicatedFirst")
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")

pcall(function()
	RF:RemoveDefaultLoadingScreen()
end)

local gui = script.Parent
gui.IgnoreGuiInset = true
gui.DisplayOrder = 100000
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local FALLBACK = Color3.fromRGB(42, 28, 18)

local function hideBrokenArt(img)
	if not img then return end
	img.Image = ""
	img.ImageTransparency = 1
	img.BackgroundTransparency = 0
	img.BackgroundColor3 = FALLBACK
end

local painting = false
local function paintLoadingArt(img)
	if not img or painting then return img ~= nil and img.ImageTransparency < 0.05 end
	painting = true
	local painted = false
	for _ = 1, 8 do
		local ok = pcall(function()
			local rf = game:GetService("ReplicatedFirst")
			local pg = game:GetService("Players").LocalPlayer
			pg = pg and pg:FindFirstChild("PlayerGui")
			local mod = rf:FindFirstChild("LoadingArt")
			if not mod then
				local guiLoad = rf:FindFirstChild("LoadingGui") or (pg and pg:FindFirstChild("LoadingGui"))
				mod = guiLoad and guiLoad:FindFirstChild("LoadingArt")
			end
			if not mod then error("no LoadingArt") end
			local pack = require(mod)
			local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
			local map = {}
			for i = 1, #alphabet do map[string.byte(alphabet, i)] = i - 1 end
			local data = string.gsub(pack.b64, "%s+", "")
			local n = #data
			local raw = buffer.create(math.floor(n * 3 / 4) + 4)
			local o, i = 0, 1
			while i <= n do
				local a = map[string.byte(data, i)] or 0
				local b = map[string.byte(data, i + 1)] or 0
				local c = map[string.byte(data, i + 2)] or 0
				local d = map[string.byte(data, i + 3)] or 0
				buffer.writeu8(raw, o, bit32.bor(bit32.lshift(a, 2), bit32.rshift(b, 4)))
				o += 1
				if string.sub(data, i + 2, i + 2) ~= "=" then
					buffer.writeu8(raw, o, bit32.band(bit32.bor(bit32.lshift(b, 4), bit32.rshift(c, 2)), 255))
					o += 1
				end
				if string.sub(data, i + 3, i + 3) ~= "=" then
					buffer.writeu8(raw, o, bit32.band(bit32.bor(bit32.lshift(c, 6), d), 255))
					o += 1
				end
				i += 4
			end
			local W, H = pack.w, pack.h
			if o < W * H * 3 then error("short pixels") end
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
			if not ei then error("no editable image") end
			ei:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), rgba)
			img.Image = ""
			img.ImageContent = Content.fromObject(ei)
			img.ImageTransparency = 0
			img.BackgroundTransparency = 1
			painted = true
		end)
		if ok and painted then
			painting = false
			return true
		end
		hideBrokenArt(img)
		task.wait(0.12)
	end
	hideBrokenArt(img)
	painting = false
	return false
end

local art = gui:FindFirstChild("Art")
hideBrokenArt(art)
if art then
	art.Size = UDim2.fromScale(1, 1)
	art.Position = UDim2.fromScale(0, 0)
	art.ScaleType = Enum.ScaleType.Crop
	art.ZIndex = 1
end

local shade = Instance.new("Frame")
shade.Name = "LoadShade"
shade.Size = UDim2.fromScale(0.58, 1)
shade.BackgroundColor3 = Color3.new(0, 0, 0)
shade.BackgroundTransparency = 0.42
shade.BorderSizePixel = 0
shade.ZIndex = 2
shade.Parent = gui

local block = Instance.new("Frame")
block.Name = "LoadText"
block.BackgroundTransparency = 1
block.ZIndex = 3
block.Parent = gui

local function label(parent, props)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = Color3.fromRGB(236, 240, 245)
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextWrapped = true
	t.ZIndex = 4
	for k, v in pairs(props) do t[k] = v end
	t.Parent = parent
	return t
end

local title = label(block, {
	Size = UDim2.new(1, 0, 0, 64),
	Font = Enum.Font.GothamBlack,
	TextSize = 42,
	TextScaled = true,
	Text = "WELCOME TO SERBIA",
})
local sub = label(block, {
	Size = UDim2.new(1, 0, 0, 36),
	Position = UDim2.fromOffset(0, 68),
	Font = Enum.Font.GothamBlack,
	TextSize = 28,
	TextScaled = true,
	TextColor3 = Color3.fromRGB(255, 128, 36),
	Text = "УЛЕТАЕМ В СЕРБИЮ",
})
local desc = label(block, {
	Size = UDim2.new(1, 0, 0, 52),
	Position = UDim2.fromOffset(0, 112),
	TextSize = 18,
	TextColor3 = Color3.fromRGB(214, 220, 228),
	Text = "Пришли тёмные времена. Забери выживших и улетай в прекрасную Сербию.",
})
local status = label(block, {
	Size = UDim2.new(0.7, 0, 0, 24),
	Position = UDim2.fromOffset(0, 176),
	TextSize = 18,
	TextColor3 = Color3.fromRGB(140, 196, 255),
	Text = "ЗАГРУЗКА РЕЙСА…",
})
local pct = label(block, {
	Size = UDim2.new(0.28, 0, 0, 24),
	Position = UDim2.new(0.72, 0, 0, 176),
	TextSize = 18,
	TextXAlignment = Enum.TextXAlignment.Right,
	TextColor3 = Color3.fromRGB(255, 186, 64),
	Text = "0%",
})
local track = Instance.new("Frame")
track.Name = "LoadTrack"
track.Position = UDim2.fromOffset(0, 208)
track.Size = UDim2.new(1, 0, 0, 14)
track.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
track.BorderSizePixel = 0
track.ZIndex = 4
track.Parent = block
local trackCorner = Instance.new("UICorner")
trackCorner.CornerRadius = UDim.new(0, 7)
trackCorner.Parent = track
local fill = Instance.new("Frame")
fill.Name = "LoadFill"
fill.Size = UDim2.new(0, 0, 1, 0)
fill.BackgroundColor3 = Color3.fromRGB(255, 168, 32)
fill.BorderSizePixel = 0
fill.ZIndex = 5
fill.Parent = track
local fillCorner = Instance.new("UICorner")
fillCorner.CornerRadius = UDim.new(0, 7)
fillCorner.Parent = fill

local function placeText()
	local inset = GuiService:GetGuiInset()
	local cam = workspace.CurrentCamera
	local vw = cam and cam.ViewportSize.X or 800
	local vh = cam and cam.ViewportSize.Y or 400
	local safeL = math.max(20, inset.X + 16)
	local safeT = math.max(16, inset.Y + 12)
	local safeB = 16
	block.Position = UDim2.fromOffset(safeL, safeT)
	block.Size = UDim2.new(0.46, -safeL, 1, -(safeT + safeB))
	local scale = math.clamp(vh / 460, 0.62, 1)
	title.TextSize = math.floor(42 * scale)
	sub.TextSize = math.floor(28 * scale)
	desc.TextSize = math.floor(18 * scale)
	if vw < 700 then
		block.Size = UDim2.new(0.62, -safeL, 1, -(safeT + safeB))
	end
end
placeText()

local function setProgress(p)
	p = math.clamp(p, 0, 1)
	fill.Size = UDim2.new(p, 0, 1, 0)
	pct.Text = tostring(math.floor(p * 100 + 0.5)) .. "%"
	status.Text = (p >= 1) and "РЕЙС ГОТОВ" or "ЗАГРУЗКА РЕЙСА…"
end
setProgress(0.04)

-- картинка не держит прогресс: фон рисуется отдельно
task.spawn(function()
	if art then paintLoadingArt(art) end
end)

local function adopt()
	local plr = Players.LocalPlayer
	if not plr then
		Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
		plr = Players.LocalPlayer
	end
	local pg = plr:WaitForChild("PlayerGui")
	gui.Parent = pg
	return pg
end

local pg = adopt()
placeText()
if art and art.ImageTransparency > 0.5 then
	task.spawn(function()
		paintLoadingArt(art)
	end)
end

local tLoad = os.clock()
while not game:IsLoaded() and os.clock() - tLoad < 20 do
	setProgress(math.clamp(0.08 + (os.clock() - tLoad) / 16, 0.08, 0.72))
	placeText()
	task.wait(0.05)
end
if not game:IsLoaded() then
	game.Loaded:Wait()
end
setProgress(0.78)

local t0 = os.clock()
while os.clock() - t0 < 14 do
	if pg:FindFirstChild("FlyCrashSplash") then
		break
	end
	setProgress(math.clamp(0.78 + (os.clock() - t0) / 20, 0.78, 0.96))
	placeText()
	task.wait(0.08)
end
setProgress(1)
task.wait(0.2)
local keep = gui:FindFirstChild("LoadingArt") or RF:FindFirstChild("LoadingArt")
if keep then keep.Parent = RF end
if gui.Parent then
	gui:Destroy()
end
