-- Verify v138 place has restored lobby pads + ambient + hangar pilot titles.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local DST = "C:/stROBLOX/ПоследнийРейс_v138.rbxl"
assert(fs.isFile(DST), "missing v138")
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
local fcs = findDesc(sss, "Script", "FlyCrashServer")
local fcc = findDesc(sps, "LocalScript", "FlyCrashClient")

assert(string.find(bot.Source, "AmbientAir", 1, true))
assert(string.find(bot.Source, "МЕСТА", 1, true))
assert(string.find(bot.Source, "WorldReady", 1, true))
assert(string.find(race.Source, "Зомби:", 1, true))
assert(string.find(race.Source, "В ИГРУ", 1, true))
assert(not string.find(race.Source, "KeyCode.Return", 1, true))
assert(string.find(fcs.Source, "Transparency = 0.25", 1, true))
assert(string.find(fcc.Source, "АНГАР / ВЫЗОВ", 1, true))
assert(not string.find(fcc.Source, "ПЛОЩАДКА СПАВНА", 1, true))
print("OK v138 verified", #fs.readFile(DST), "bytes")
