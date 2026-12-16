-- Build ПоследнийРейс_v136.rbxl from v135: Claude lobby/names/cockpit + resilient start + zombie toggle.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local ROOT = "C:/stROBLOX"
local SRC = ROOT .. "/ПоследнийРейс_v135.rbxl"
local DST = ROOT .. "/ПоследнийРейс_v136.rbxl"

local function read(path: string): string
	assert(fs.isFile(path), "missing " .. path)
	return fs.readFile(path)
end

local function findService(game: any, className: string): any
	local s = game:FindFirstChildOfClass(className)
	if s then
		return s
	end
	for _, c in game:GetChildren() do
		if c.ClassName == className then
			return c
		end
	end
	error("missing service " .. className)
end

local function findDescendant(root: any, className: string, name: string): any?
	for _, d in root:GetDescendants() do
		if d.ClassName == className and d.Name == name then
			return d
		end
	end
	return nil
end

assert(fs.isFile(SRC), "missing v135")
print("reading", SRC)
local game = roblox.deserializePlace(read(SRC))

local sss = findService(game, "ServerScriptService")
local starterPlayer = findService(game, "StarterPlayer")
local sps = starterPlayer:FindFirstChild("StarterPlayerScripts")
assert(sps, "StarterPlayerScripts missing")

local botSrc = read(ROOT .. "/src/server/BotPilots.lua")
local raceSrc = read(ROOT .. "/src/client/BotRace.lua")

local bot = findDescendant(sss, "Script", "BotPilots")
if bot then
	bot.Source = botSrc
	bot.Disabled = false
	print("updated SSS/BotPilots", #botSrc)
else
	bot = roblox.Instance.new("Script")
	bot.Name = "BotPilots"
	bot.Source = botSrc
	bot.Parent = sss
	print("added SSS/BotPilots", #botSrc)
end

local race = findDescendant(sps, "LocalScript", "BotRace")
if race then
	race.Source = raceSrc
	race.Disabled = false
	print("updated SPS/BotRace", #raceSrc)
else
	race = roblox.Instance.new("LocalScript")
	race.Name = "BotRace"
	race.Source = raceSrc
	race.Parent = sps
	print("added SPS/BotRace", #raceSrc)
end

-- verify markers
assert(string.find(bot.Source, "ensurePose", 1, true) or string.find(bot.Source, "создал Workspace/Flights", 1, true), "resilient start missing")
assert(string.find(bot.Source, "Max_Flyer12", 1, true), "Claude names missing")
assert(string.find(bot.Source, "BotRoster", 1, true), "lobby roster missing")
assert(string.find(bot.Source, "IsBot", 1, true), "IsBot missing")
assert(string.find(race.Source, "НАБОР ПИЛОТОВ", 1, true), "lobby UI missing")
assert(string.find(race.Source, "Зомби:", 1, true), "zombie toggle UI missing")
assert(string.find(race.Source, "BotEngine", 1, true), "engine sound missing")

print("writing", DST)
fs.writeFile(DST, roblox.serializePlace(game))
print("done bytes", #fs.readFile(DST))
print("v135 kept at", SRC, "size", #fs.readFile(SRC))
