-- LoadingGui: целая картинка аэропорта из пикселей места, без битого rbxasset
local RF = game:GetService("ReplicatedFirst")
local Players = game:GetService("Players")

pcall(function()
	RF:RemoveDefaultLoadingScreen()
end)

local gui = script.Parent
gui.IgnoreGuiInset = true
gui.DisplayOrder = 100000
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling


local function paintLoadingArt(img)
	if not img then return false end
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
			ei:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), rgba)
			img.Image = ""
			img.ImageContent = Content.fromObject(ei)
			img.ImageTransparency = 0
			img.BackgroundTransparency = 1
			painted = true
		end)
		if ok and painted then return true end
		task.wait(0.12)
	end
	return false
end

local art = gui:FindFirstChild("Art")
if art then
	-- пустой ImageContent у ImageLabel рисует бирюзово-фиолетовую клетку движка
	art.Image = ""
	art.ImageTransparency = 1
	art.BackgroundTransparency = 0
	art.BackgroundColor3 = Color3.fromRGB(42, 28, 18)
	if paintLoadingArt(art) then
		art.ImageTransparency = 0
	end
end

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
if art and paintLoadingArt(art) then art.ImageTransparency = 0 end
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local t0 = os.clock()
while os.clock() - t0 < 14 do
	if pg:FindFirstChild("FlyCrashSplash") then
		break
	end
	task.wait(0.08)
end
task.wait(0.45)
local keep = gui:FindFirstChild("LoadingArt") or RF:FindFirstChild("LoadingArt")
if keep then keep.Parent = RF end
if gui.Parent then
	gui:Destroy()
end
