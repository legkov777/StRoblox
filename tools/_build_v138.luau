-- Build ПоследнийРейс_v138.rbxl from v137: real lobby pads, ambient air, hangar/pilot restore.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local ROOT = "C:/stROBLOX"
local SRC = ROOT .. "/ПоследнийРейс_v137.rbxl"
local DST = ROOT .. "/ПоследнийРейс_v138.rbxl"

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

assert(fs.isFile(SRC), "missing v137")
print("reading", SRC)
local game = roblox.deserializePlace(read(SRC))

local sss = findService(game, "ServerScriptService")
local starterPlayer = findService(game, "StarterPlayer")
local sps = starterPlayer:FindFirstChild("StarterPlayerScripts")
assert(sps, "StarterPlayerScripts missing")

local patches = {
	{ sss, "Script", "BotPilots", ROOT .. "/src/server/BotPilots.lua" },
	{ sss, "Script", "FlyCrashServer", ROOT .. "/src/server/FlyCrashServer.lua" },
	{ sps, "LocalScript", "BotRace", ROOT .. "/src/client/BotRace.lua" },
	{ sps, "LocalScript", "FlyCrashClient", ROOT .. "/src/client/FlyCrashClient.lua" },
}

for _, p in patches do
	local parent, className, name, path = p[1], p[2], p[3], p[4]
	local src = read(path)
	local inst = findDescendant(parent, className, name)
	if inst then
		inst.Source = src
		inst.Disabled = false
		print("updated", name, #src)
	else
		inst = roblox.Instance.new(className)
		inst.Name = name
		inst.Source = src
		inst.Parent = parent
		print("added", name, #src)
	end
end

local bot = findDescendant(sss, "Script", "BotPilots")
local race = findDescendant(sps, "LocalScript", "BotRace")
local fcs = findDescendant(sss, "Script", "FlyCrashServer")
local fcc = findDescendant(sps, "LocalScript", "FlyCrashClient")
assert(bot and race and fcs and fcc, "scripts missing after patch")

assert(string.find(bot.Source, "LobbyPads", 1, true), "LobbyPads missing")
assert(string.find(bot.Source, "МЕСТА", 1, true), "pad cap tag missing")
assert(string.find(bot.Source, "AmbientAir", 1, true), "ambient air missing")
assert(string.find(bot.Source, "IsAmbient", 1, true), "IsAmbient missing")
assert(string.find(bot.Source, "ensurePose", 1, true) or string.find(bot.Source, "создал Workspace/Flights", 1, true), "resilient start missing")
assert(string.find(race.Source, "НАБОР ПИЛОТОВ", 1, true), "lobby UI missing")
assert(string.find(race.Source, "Зомби:", 1, true), "zombie toggle UI missing")
assert(string.find(race.Source, "ButtonB", 1, true) or string.find(race.Source, "Escape", 1, true), "fast dismiss missing")
assert(not string.find(race.Source, "KeyCode.Return", 1, true), "must not sink Return (breaks hangar fly)")
assert(string.find(fcs.Source, "Neon-полы оставляем", 1, true) or string.find(fcs.Source, "Transparency = 0.25", 1, true), "PlaneSpawn visibility missing")
assert(string.find(fcc.Source, "АНГАР / ВЫЗОВ", 1, true), "callCard retitle missing")
assert(not string.find(fcc.Source, "ПЛОЩАДКА СПАВНА", 1, true), "old fake spawn pad title still present")

print("writing", DST)
fs.writeFile(DST, roblox.serializePlace(game))
print("done bytes", #fs.readFile(DST))
print("v137 kept at", SRC, "size", #fs.readFile(SRC))
