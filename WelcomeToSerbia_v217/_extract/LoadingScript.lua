-- LoadingGui: zombie-airport art, never a black text screen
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
	local ok = pcall(function()
		local rf = game:GetService("ReplicatedFirst")
		local guiLoad = rf:FindFirstChild("LoadingGui")
		if not guiLoad then
			local plr = game:GetService("Players").LocalPlayer
			local pg = plr and plr:FindFirstChild("PlayerGui")
			guiLoad = pg and pg:FindFirstChild("LoadingGui")
		end
		local mod = guiLoad and guiLoad:FindFirstChild("LoadingArt")
		if not mod then return end
		local pack = require(mod)
		local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
		local map = {}
		for i = 1, #alphabet do map[string.byte(alphabet, i)] = i - 1 end
		local data = pack.b64
		local n = #data
		local outLen = math.floor(n * 3 / 4)
		local raw = buffer.create(outLen)
		local o = 0
		local i = 1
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
		local rgba = buffer.create(W * H * 4)
		for p = 0, W * H - 1 do
			local s = p * 3
			local d4 = p * 4
			buffer.writeu8(rgba, d4, buffer.readu8(raw, s))
			buffer.writeu8(rgba, d4 + 1, buffer.readu8(raw, s + 1))
			buffer.writeu8(rgba, d4 + 2, buffer.readu8(raw, s + 2))
			buffer.writeu8(rgba, d4 + 3, 255)
		end
		local AssetService = game:GetService("AssetService")
		local ei = AssetService:CreateEditableImage({ Size = Vector2.new(W, H) })
		ei:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), rgba)
		img.ImageContent = Content.fromObject(ei)
		img.BackgroundTransparency = 1
	end)
	if not ok then
		pcall(function()
			img.Image = "rbxasset://textures/WTS_v216_loading.png"
		end)
	end
	return ok
end

local art = gui:FindFirstChild("Art")
if art then
	art.Image = "rbxasset://textures/WTS_v216_loading.png"
	paintLoadingArt(art)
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
if art then paintLoadingArt(art) end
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
task.wait(0.25)
if gui.Parent then
	gui:Destroy()
end
