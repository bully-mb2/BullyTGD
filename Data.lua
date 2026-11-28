local _, ns = ...
local Data, Debug = ns.Data, ns.Debug

local DATABASE_VERSION = 2
local MIGRATION_LOG_MAX_ENTRIES = 20

local RANKS = {0, 10, 50, 100, 250, 500, 1000, 1500, 2500, 5000, 10000}

local OPTIONS = {
	{
		key = "report",
		default = true,
		label = "Report kills",
		tooltip = "Print a message in chat for every gnome you or your party kill.",
		help = "Toggle kill messages",
		on = "Now reporting gnome kills",
		off = "Now no longer reporting gnome kills"
	},
	{
		key = "popup",
		default = true,
		label = "Show popups",
		tooltip = "Show kills and rank-ups as a raid warning in the middle of the screen.",
		help = "Toggle popup messages everywhere",
		on = "Now showing popups",
		off = "Now no longer showing popups"
	},
	{
		key = "instance",
		default = false,
		label = "Popups in instances",
		tooltip = "Also show popups in dungeons, raids and battlegrounds.",
		help = "Toggle popup messages in instances such as dungeons, raids and battlegrounds",
		on = "Now showing popups in instances",
		off = "Now no longer showing popups in instances",
		parent = "popup"
	},
	{
		key = "minimap",
		default = false,
		label = "Minimap button",
		tooltip = "Show a BullyTGD button on the minimap. Left-click it to open the window, right-click it for these settings, and drag it to move it.",
		help = "Toggle the minimap button",
		on = "Now showing the minimap button",
		off = "Now hiding the minimap button"
	},
	{
		key = "debug",
		default = false,
		label = "Debug mode",
		tooltip = "Print the kill events the game sends, and save the ones for players so they can be read from the saved variables after a /reload. Mob kills are only printed. Stays on until you turn it off. The same as /tgd debug.",
		help = "Toggle debug mode",
		troubleshooting = true
	}
}

local OPTIONS_BY_KEY = {}
for _, option in ipairs(OPTIONS) do
	OPTIONS_BY_KEY[option.key] = option
end

Data.OPTIONS = OPTIONS
Data.OPTIONS_BY_KEY = OPTIONS_BY_KEY

local optionSettings = {}
local dataNotes = {}
local migrationEntries = {}
local newerData = false

local function MarkAccountWritten()
	BullyTGDDB.lastWrite = time()
end

Data.MarkAccountWritten = MarkAccountWritten

local function MarkCharacterWritten()
	BullyTGDCharDB.lastWrite = time()
end

-- General Functionality
local function AddKills(kills)
	BullyTGDCharDB.kills = BullyTGDCharDB.kills + kills
	MarkCharacterWritten()
end

function Data.GetKills()
	return BullyTGDCharDB.kills
end

function Data.GetOption(key)
	return BullyTGDDB.options[key]
end

function Data.OnOptionsChanged()
	MarkAccountWritten()
	Debug.Sync()
	ns.Notify("options")
end

function Data.SetOption(key, value)
	local setting = optionSettings[key]
	if (setting ~= nil) then
		setting:SetValue(value)
	else
		BullyTGDDB.options[key] = value
	end

	Data.OnOptionsChanged()
end

function Data.BindOptionSetting(key, setting)
	optionSettings[key] = setting
end

function Data.CachePlayer(guid, name, class, server)
	if (type(guid) ~= "string" or name == nil) then
		return
	end

	local existing = BullyTGDDB.cache[guid] or {}
	BullyTGDDB.cache[guid] = {
		name,
		class or existing[2],
		server or existing[3]
	}
	MarkAccountWritten()
end

function Data.GetCachedPlayer(guid)
	local player = {
		name = ns.UNKNOWN_NAME
	}

	local entry = type(guid) == "string" and BullyTGDDB.cache[guid]
	if (not entry) then
		return player
	end

	player.name = entry[1] or ns.UNKNOWN_NAME
	player.class = entry[2]
	player.server = entry[3]
	return player
end

function Data.IsCachedPlayer(guid)
	return type(guid) == "string" and BullyTGDDB.cache[guid] ~= nil
end

function Data.GetRank(kills)
	kills = kills or 0
	local index = 1
	for i, rankKills in ipairs(RANKS) do
		if (kills >= rankKills) then
			index = i
		end
	end

	return index, RANKS[index], RANKS[index + 1]
end

function Data.LogKill(killerGUID, victimGUID, level)
	local entry = {
		time(),
		killerGUID or false,
		victimGUID,
		level
	}

	AddKills(1)
	table.insert(BullyTGDCharDB.log, entry)
end

function Data.SetScoreboardEntry(sender, name, class, kills)
	BullyTGDDB.Scoreboard[sender] = {
		name = name,
		class = class,
		kills = kills,
		lastUpdate = time()
	}
	MarkAccountWritten()
end

local ACCOUNT_MIGRATIONS = {
	[2] = function(db)
		db.options = type(db.options) == "table" and db.options or {}
		local moved = {}
		for _, key in ipairs({"report", "popup", "instance"}) do
			if (db[key] ~= nil) then
				db.options[key] = db[key] and true or false
				db[key] = nil
				table.insert(moved, key)
			end
		end

		local log = {}
		if (type(db.log) == "table") then
			for _, entry in ipairs(db.log) do
				if (type(entry) == "table" and type(entry[1]) == "number") then
					table.insert(log, entry)
				end
			end
		end

		local kills = tonumber(db.kills) or #log
		db.kills = nil
		db.log = nil
		db.migrationConfirmation = nil
		local notes = {}
		if (#moved > 0) then
			table.insert(notes, "moved options " .. table.concat(moved, ", "))
		end

		if (kills > 0 or #log > 0) then
			db.unclaimed = {kills = kills, log = log}
			table.insert(notes, kills .. " old kills, " .. #log .. " log lines wait for /tgd migrate")
		end

		return notes
	end
}

local CHARACTER_MIGRATIONS = {}

local function AddDataNote(text, keep)
	table.insert(dataNotes, text)
	if (keep) then
		table.insert(migrationEntries, text)
	end
end

local function SaveMigrationEntry(text)
	local log = BullyTGDDB.migrationLog
	table.insert(log, {time(), text})
	while (#log > MIGRATION_LOG_MAX_ENTRIES) do
		table.remove(log, 1)
	end

	MarkAccountWritten()
end

local function MigrateData(data, migrations, label, contentKeys, unversioned)
	local version = tonumber(data.version)
	if (version ~= nil) then
		version = math.max(1, math.floor(version))
	else
		for _, key in ipairs(contentKeys) do
			if (data[key] ~= nil) then
				version = unversioned
				AddDataNote(label .. " had no version, read as v" .. unversioned, true)
				break
			end
		end

		if (version == nil) then
			data.version = DATABASE_VERSION
			return true
		end
	end

	if (version > DATABASE_VERSION) then
		newerData = true
		AddDataNote(label .. " v" .. version .. " is newer than v" .. DATABASE_VERSION .. ", not migrated", false)
		return false
	end

	local changed = data.version ~= version
	while (version < DATABASE_VERSION) do
		local step = migrations[version + 1]
		local notes = step ~= nil and step(data) or {}
		version = version + 1
		data.version = version
		changed = true
		AddDataNote(label .. " v" .. (version - 1) .. " -> v" .. version, true)
		for _, note in ipairs(notes) do
			AddDataNote(note, true)
		end
	end

	data.version = version
	return changed
end

-- Set up persistent databases
function Data.Init()
	if (type(BullyTGDDB) ~= "table") then
		BullyTGDDB = {}
	end

	if (type(BullyTGDCharDB) ~= "table") then
		BullyTGDCharDB = {}
	end

	local db = BullyTGDDB
	local characterDB = BullyTGDCharDB
	local accountChanged = MigrateData(db, ACCOUNT_MIGRATIONS, "account data", {"kills", "log", "report", "popup", "instance", "migrationConfirmation"}, 1)
	local characterChanged = MigrateData(characterDB, CHARACTER_MIGRATIONS, "data of " .. ns.PlayerFullName(), {"kills", "log"}, 2)

	db.cache = type(db.cache) == "table" and db.cache or {}
	db.Scoreboard = type(db.Scoreboard) == "table" and db.Scoreboard or {}
	db.debugLog = type(db.debugLog) == "table" and db.debugLog or {}
	db.migrationLog = type(db.migrationLog) == "table" and db.migrationLog or {}
	db.options = type(db.options) == "table" and db.options or {}
	for _, option in ipairs(OPTIONS) do
		if (db.options[option.key] == nil) then
			db.options[option.key] = option.default
		end
	end

	characterDB.kills = tonumber(characterDB.kills) or 0
	characterDB.log = type(characterDB.log) == "table" and characterDB.log or {}

	for _, text in ipairs(migrationEntries) do
		SaveMigrationEntry(text)
	end

	migrationEntries = {}
	if (accountChanged) then
		MarkAccountWritten()
	end

	if (characterChanged) then
		MarkCharacterWritten()
	end
end

function Data.GetUnclaimed()
	local unclaimed = BullyTGDDB.unclaimed
	if (type(unclaimed) ~= "table") then
		return nil
	end

	return unclaimed
end

function Data.ClaimOldKills()
	local unclaimed = Data.GetUnclaimed()
	if (unclaimed == nil) then
		return nil
	end

	local kills = tonumber(unclaimed.kills) or 0
	local log = type(unclaimed.log) == "table" and unclaimed.log or {}
	local characterDB = BullyTGDCharDB
	for _, entry in ipairs(log) do
		table.insert(characterDB.log, entry)
	end

	local position = {}
	for i, entry in ipairs(characterDB.log) do
		position[entry] = i
	end

	table.sort(characterDB.log, function(a, b)
		local aTime = type(a[1]) == "number" and a[1] or 0
		local bTime = type(b[1]) == "number" and b[1] or 0
		if (aTime ~= bTime) then
			return aTime < bTime
		end

		return position[a] < position[b]
	end)
	AddKills(kills)
	BullyTGDDB.unclaimed = nil
	local entry = kills .. " old kills, " .. #log .. " log lines moved to " .. ns.PlayerFullName()
	SaveMigrationEntry(entry)
	Debug.Print("data", entry)
	ns.Notify("kills")
	return kills
end

function Data.TakeDataNotes()
	local notes = dataNotes
	dataNotes = {}
	return notes
end

function Data.HasNewerData()
	return newerData
end

local function CountEntries(list)
	local count = 0
	for _ in pairs(list) do
		count = count + 1
	end

	return count
end

function Data.GetDataStats()
	local db = BullyTGDDB
	local characterDB = BullyTGDCharDB
	local unclaimed = Data.GetUnclaimed()
	local migrations = {}
	for i = #db.migrationLog, 1, -1 do
		local entry = db.migrationLog[i]
		if (type(entry) == "table") then
			table.insert(migrations, {time = entry[1], text = tostring(entry[2])})
		end
	end

	return {
		latestVersion = DATABASE_VERSION,
		accountVersion = db.version,
		characterVersion = characterDB.version,
		accountWritten = db.lastWrite,
		characterWritten = characterDB.lastWrite,
		kills = Data.GetKills(),
		logLines = #characterDB.log,
		cachedPlayers = CountEntries(db.cache),
		scoreboardEntries = CountEntries(db.Scoreboard),
		debugLines = #db.debugLog,
		debugLinesMax = Debug.DEBUG_LOG_MAX_LINES,
		unclaimed = unclaimed ~= nil and {
			kills = tonumber(unclaimed.kills) or 0,
			logLines = type(unclaimed.log) == "table" and #unclaimed.log or 0
		} or nil,
		migrations = migrations
	}
end

local function TopSort(a, b)
	return a.kills > b.kills
end

local function LogSort(a, b)
	return a[1] > b[1]
end

local function ScoreboardSort(a, b)
	return a.kills > b.kills
end

function Data.GetSummary()
	local kills = Data.GetKills()
	local rankIndex, rankKills, nextRankKills = Data.GetRank(kills)
	local victims = {}
	local uniqueGnomes = 0
	local latest = nil
	for _, entry in ipairs(BullyTGDCharDB.log) do
		if (victims[entry[3]] == nil) then
			victims[entry[3]] = true
			uniqueGnomes = uniqueGnomes + 1
		end

		if (latest == nil or entry[1] >= latest[1]) then
			latest = entry
		end
	end

	local summary = {
		kills = kills,
		rankIndex = rankIndex,
		rankKills = rankKills,
		nextRankKills = nextRankKills,
		uniqueGnomes = uniqueGnomes
	}

	if (latest ~= nil) then
		local killer = Data.GetCachedPlayer(latest[2])
		local victim = Data.GetCachedPlayer(latest[3])
		summary.lastKill = {
			time = latest[1],
			killerName = killer.name,
			killerClass = killer.class,
			victimName = victim.name,
			victimClass = victim.class,
			level = latest[4]
		}
	end

	return summary
end

function Data.GetTopVictims()
	local counts = {}
	for _, entry in ipairs(BullyTGDCharDB.log) do
		counts[entry[3]] = (counts[entry[3]] or 0) + 1
	end

	local results = {}
	for guid, kills in pairs(counts) do
		local player = Data.GetCachedPlayer(guid)
		table.insert(results, {guid = guid, kills = kills, name = player.name, class = player.class})
	end

	table.sort(results, TopSort)
	return results
end

function Data.GetLogEntries()
	local entries = {}
	for i, entry in ipairs(BullyTGDCharDB.log) do
		entries[i] = entry
	end

	table.sort(entries, LogSort)
	local results = {}
	for i, entry in ipairs(entries) do
		local killer = Data.GetCachedPlayer(entry[2])
		local victim = Data.GetCachedPlayer(entry[3])
		results[i] = {
			time = entry[1],
			killerName = killer.name,
			killerClass = killer.class,
			victimName = victim.name,
			victimClass = victim.class,
			level = entry[4]
		}
	end

	return results
end

function Data.GetScoreboard()
	local results = {}
	for _, entry in pairs(BullyTGDDB.Scoreboard) do
		local rankIndex = Data.GetRank(entry.kills)
		table.insert(results, {name = entry.name, class = entry.class, kills = entry.kills, rankIndex = rankIndex, lastUpdate = entry.lastUpdate})
	end

	table.sort(results, ScoreboardSort)
	return results
end

function Data.GetRanks()
	local kills = Data.GetKills()
	local currentIndex = Data.GetRank(kills)
	local results = {}
	for i, rankKills in ipairs(RANKS) do
		results[i] = {
			index = i,
			kills = rankKills,
			isReached = i <= currentIndex,
			isCurrent = i == currentIndex,
			remaining = math.max(0, rankKills - kills)
		}
	end

	return results
end
