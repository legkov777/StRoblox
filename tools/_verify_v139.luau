-- Verify v139: compact lobby HUD, Neon pads+beacon, ambient Persistent, streaming.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local DST = "C:/stROBLOX/ПоследнийРейс_v139.rbxl"
assert(fs.isFile(DST), "missing v139")
local game = roblox.deserializePlace(fs.readFile(DST))

local function findService(className: string): any
	local s = game:FindFirstChildOfClass(className)
	if s then return s end
	for _, c in game:GetChildren() do
		if c.ClassName == className then return c end
	end
	error("missing " .. className)
end

local function findDesc(root: any, className: string, name: string): any
	for _, d in root:GetDescendants() do
		if d.ClassName == className and d.Name == name then return d end
	end
	error("missing " .. name)
end

local sss = findService("ServerScriptService")
local sps = findService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
local bot = findDesc(sss, "Script", "BotPilots")
local race = findDesc(sps, "LocalScript", "BotRace")
local fcc = findDesc(sps, "LocalScript", "FlyCrashClient")
local ws = findService("Workspace")

assert(string.find(bot.Source, "AmbientAir", 1, true))
assert(string.find(bot.Source, "МЕСТА", 1, true))
assert(string.find(bot.Source, "Beacon", 1, true))
assert(string.find(bot.Source, "ModelStreamingMode", 1, true))
assert(string.find(bot.Source, "StreamingEnabled", 1, true))
assert(string.find(bot.Source, "raiseLobbyPad", 1, true))
assert(string.find(race.Source, "Зомби:", 1, true))
assert(string.find(race.Source, "В ИГРУ", 1, true))
assert(string.find(race.Source, "FCHangarOpen", 1, true))
assert(not string.find(race.Source, "KeyCode.Return", 1, true))
assert(string.find(fcc.Source, 'Text = "v139"', 1, true))
assert(string.find(fcc.Source, "DisplayOrder = 80", 1, true))
assert(string.find(fcc.Source, "IsAmbient", 1, true))
assert(not string.find(fcc.Source, "ПЛОЩАДКА СПАВНА", 1, true))
print("Workspace.StreamingEnabled", tostring(ws.StreamingEnabled))
print("OK v139 verified", #fs.readFile(DST), "bytes")
