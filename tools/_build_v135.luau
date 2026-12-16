-- Build ПоследнийРейс_v135.rbxl from v134: fix BotPilots, zombie toggle, early Flights.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local ROOT = "C:/stROBLOX"
local SRC = ROOT .. "/ПоследнийРейс_v134.rbxl"
local DST = ROOT .. "/ПоследнийРейс_v135.rbxl"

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

local function patchFlyCrashServer(src: string): string
	local out = src
	-- 1) Early Flights folder (BotPilots used to time out waiting for late Flights)
	if not string.find(out, 'Flights сразу:', 1, true) and not string.find(out, "flightsEarly", 1, true) then
		local marker = 'hangarStore.Name = "FlyCrashHangar"'
		local i = string.find(out, marker, 1, true)
		assert(i, "FlyCrashHangar marker missing in place FCS")
		-- find end of "hangarStore.Parent = ReplicatedStorage..." line
		local lineEnd = string.find(out, "\n", i, true)
		assert(lineEnd, "no newline after hangarStore")
		-- skip one more line if Parent is next
		local after = string.sub(out, lineEnd + 1, lineEnd + 120)
		local parentLine = string.find(after, "hangarStore.Parent", 1, true)
		if parentLine then
			local pe = string.find(out, "\n", lineEnd + parentLine, true)
			if pe then
				lineEnd = pe
			end
		end
		local insert = "\n\n-- Flights сразу: BotPilots и клиент ждут эту папку, а prepPlane ангара может идти минуты\n"
			.. "do\n"
			.. "\tlocal flightsEarly = workspace:FindFirstChild(\"Flights\")\n"
			.. "\tif not flightsEarly then\n"
			.. "\t\tflightsEarly = Instance.new(\"Folder\")\n"
			.. "\t\tflightsEarly.Name = \"Flights\"\n"
			.. "\t\tflightsEarly.Parent = workspace\n"
			.. "\tend\n"
			.. "end\n"
		out = string.sub(out, 1, lineEnd) .. insert .. string.sub(out, lineEnd + 1)
		print("patched: early Flights")
	else
		print("early Flights already present")
	end

	-- 2) Late flightsFolder = Instance.new → reuse existing
	local late = 'local flightsFolder = Instance.new("Folder")\nflightsFolder.Name = "Flights"\nflightsFolder.Parent = workspace'
	local lateAlt = 'local flightsFolder = Instance.new("Folder")\r\nflightsFolder.Name = "Flights"\r\nflightsFolder.Parent = workspace'
	local repl = "local flightsFolder = workspace:FindFirstChild(\"Flights\")\n"
		.. "if not flightsFolder then\n"
		.. "\tflightsFolder = Instance.new(\"Folder\")\n"
		.. "\tflightsFolder.Name = \"Flights\"\n"
		.. "\tflightsFolder.Parent = workspace\n"
		.. "end"
	if string.find(out, late, 1, true) then
		out = (string.gsub(out, late, repl, 1))
		print("patched: late Flights reuse")
	elseif string.find(out, lateAlt, 1, true) then
		out = (string.gsub(out, lateAlt, repl, 1))
		print("patched: late Flights reuse (crlf)")
	elseif string.find(out, 'workspace:FindFirstChild("Flights")', 1, true) then
		print("late Flights already FindFirstChild")
	else
		warn("could not find late flightsFolder block — check manually")
	end

	-- 3) Gate horde on ZombiesEnabled (near hordeEvent:Fire only)
	if not string.find(out, "local zombiesOn = Net:GetAttribute(\"ZombiesEnabled\")", 1, true) then
		local fire = string.find(out, "hordeEvent:Fire", 1, true)
		local old2 = "if st.onGround and st.speed < 15 and not atSafeZone(st.pos) then"
		if fire then
			local searchFrom = math.max(1, fire - 400)
			local region = string.sub(out, searchFrom, fire)
			local rel = string.find(region, old2, 1, true)
			if rel then
				local abs = searchFrom + rel - 1
				local new2 = "local zombiesOn = Net:GetAttribute(\"ZombiesEnabled\")\n"
					.. "\t\t\tif zombiesOn == nil then zombiesOn = true end\n"
					.. "\t\t\tif st.onGround and st.speed < 15 and not atSafeZone(st.pos) and zombiesOn then"
				out = string.sub(out, 1, abs - 1) .. new2 .. string.sub(out, abs + #old2)
				print("patched: horde gate near Fire")
			else
				warn("could not patch horde gate")
			end
		else
			warn("no hordeEvent:Fire in FCS")
		end
	else
		print("horde gate already present")
	end

	return out
end

assert(fs.isFile(SRC), "missing v134")
print("reading", SRC)
local game = roblox.deserializePlace(read(SRC))

local sss = findService(game, "ServerScriptService")
local starterPlayer = findService(game, "StarterPlayer")
local sps = starterPlayer:FindFirstChild("StarterPlayerScripts")
assert(sps, "StarterPlayerScripts missing")

local botSrc = read(ROOT .. "/src/server/BotPilots.lua")
local raceSrc = read(ROOT .. "/src/client/BotRace.lua")
local outbreakSrc = read(ROOT .. "/src/server/OutbreakServer.lua")

-- BotPilots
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

-- BotRace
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

-- OutbreakServer (zombie toggle)
local outbreak = findDescendant(sss, "Script", "OutbreakServer")
assert(outbreak, "OutbreakServer missing in place")
outbreak.Source = outbreakSrc
outbreak.Disabled = false
print("updated SSS/OutbreakServer", #outbreakSrc)

-- FlyCrashServer surgical patches (keep place-specific FCS, don't replace from disk)
local fcs = findDescendant(sss, "Script", "FlyCrashServer")
assert(fcs, "FlyCrashServer missing")
local before = #fcs.Source
fcs.Source = patchFlyCrashServer(fcs.Source)
print("FlyCrashServer patched", before, "->", #fcs.Source)

-- verify markers
assert(string.find(bot.Source, "создал Workspace/Flights", 1, true) or string.find(bot.Source, "ensurePose", 1, true), "BotPilots fix missing")
assert(string.find(outbreak.Source, "ZombiesEnabled", 1, true), "ZombiesEnabled missing")
assert(string.find(race.Source, "Зомби:", 1, true), "zombie toggle UI missing")
assert(string.find(fcs.Source, "Flights сразу", 1, true) or string.find(fcs.Source, 'FindFirstChild("Flights")', 1, true), "early Flights missing")

print("writing", DST)
fs.writeFile(DST, roblox.serializePlace(game))
print("done bytes", #fs.readFile(DST))
print("v134 kept at", SRC, "size", #fs.readFile(SRC))
