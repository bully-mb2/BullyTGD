local _, ns = ...
local Data, Debug, Options = ns.Data, ns.Debug, ns.Options

local DATABASE_VERSION = 3
local MIGRATION_LOG_MAX_ENTRIES = 20

local RANKS = {0, 10, 50, 100, 250, 500, 1000, 1500, 2500, 5000, 10000}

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

function Data.HasKilled(guid)
	for _, entry in ipairs(BullyTGDCharDB.log) do
		if (entry[3] == guid) then
			return true
		end
	end

	return false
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

local function ReadableText(value)
	value = ns.Readable(value)
	if (type(value) ~= "string" or value == "") then
		return nil
	end

	return value
end

local function CurrentGuildKey()
	local guildName, _, _, guildRealm = GetGuildInfo("player")
	guildName = ReadableText(guildName)
	local realm = ReadableText(guildRealm) or ReadableText(GetNormalizedRealmName())
	if (guildName == nil or realm == nil) then
		return nil
	end

	return guildName .. "-" .. realm
end

local function CurrentGuildScoreboard()
	local key = CurrentGuildKey()
	return key ~= nil and BullyTGDDB.guildScoreboards[key] or {}
end

function Data.SetScoreboardEntry(sender, name, class, kills)
	local key = CurrentGuildKey()
	if (key == nil) then
		return false
	end

	local scoreboard = BullyTGDDB.guildScoreboards[key] or {}
	BullyTGDDB.guildScoreboards[key] = scoreboard
	scoreboard[sender] = {
		name = name,
		class = class,
		kills = kills,
		lastUpdate = time()
	}
	MarkAccountWritten()
	return true
end

local function IsLogEntry(entry)
	return type(entry) == "table" and type(entry[1]) == "number" and type(entry[3]) == "string"
end

local function CountEntries(list)
	local count = 0
	for _ in pairs(list) do
		count = count + 1
	end

	return count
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
				if (IsLogEntry(entry)) then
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
	end,
	[3] = function(db)
		local notes = {}
		local dropped = type(db.Scoreboard) == "table" and CountEntries(db.Scoreboard) or 0
		db.Scoreboard = nil
		if (dropped > 0) then
			table.insert(notes, "dropped " .. dropped .. " scoreboard entries saved before scoreboards were per guild, a Refresh fetches them again")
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
	db.guildScoreboards = type(db.guildScoreboards) == "table" and db.guildScoreboards or {}
	db.debugLog = type(db.debugLog) == "table" and db.debugLog or {}
	db.migrationLog = type(db.migrationLog) == "table" and db.migrationLog or {}
	db.options = type(db.options) == "table" and db.options or {}
	for _, option in ipairs(Options.OPTIONS) do
		if (db.options[option.key] == nil) then
			db.options[option.key] = option.default
		end
	end

	characterDB.kills = tonumber(characterDB.kills) or 0
	local savedLog = type(characterDB.log) == "table" and characterDB.log or {}
	local log = {}
	for _, entry in ipairs(savedLog) do
		if (IsLogEntry(entry)) then
			table.insert(log, entry)
		end
	end

	characterDB.log = log
	if (#savedLog > #log) then
		AddDataNote("dropped " .. (#savedLog - #log) .. " malformed log lines from " .. ns.PlayerFullName(), true)
		characterChanged = true
	end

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
	local moved = 0
	for _, entry in ipairs(log) do
		if (IsLogEntry(entry)) then
			table.insert(characterDB.log, entry)
			moved = moved + 1
		end
	end

	local position = {}
	for i, entry in ipairs(characterDB.log) do
		position[entry] = i
	end

	table.sort(characterDB.log, function(a, b)
		if (a[1] ~= b[1]) then
			return a[1] < b[1]
		end

		return position[a] < position[b]
	end)
	AddKills(kills)
	BullyTGDDB.unclaimed = nil
	local entry = kills .. " old kills, " .. moved .. " log lines moved to " .. ns.PlayerFullName()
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
		scoreboardEntries = CountEntries(CurrentGuildScoreboard()),
		debugLines = #db.debugLog,
		debugLinesMax = Debug.DEBUG_LOG_MAX_LINES,
		unclaimed = unclaimed ~= nil and {
			kills = tonumber(unclaimed.kills) or 0,
			logLines = type(unclaimed.log) == "table" and #unclaimed.log or 0
		} or nil,
		migrations = migrations
	}
end

local function RankingSort(a, b)
	if (a.kills ~= b.kills) then
		return a.kills > b.kills
	end

	if (a.name ~= b.name) then
		return a.name < b.name
	end

	return a.key < b.key
end

local function LogSort(a, b)
	if (a.entry[1] ~= b.entry[1]) then
		return a.entry[1] > b.entry[1]
	end

	return a.position > b.position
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
		table.insert(results, {key = guid, kills = kills, name = player.name, class = player.class})
	end

	table.sort(results, RankingSort)
	return results
end

function Data.GetLogEntries()
	local entries = {}
	for i, entry in ipairs(BullyTGDCharDB.log) do
		entries[i] = {entry = entry, position = i}
	end

	table.sort(entries, LogSort)
	local results = {}
	for i, item in ipairs(entries) do
		local entry = item.entry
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
	for sender, entry in pairs(CurrentGuildScoreboard()) do
		local rankIndex = Data.GetRank(entry.kills)
		table.insert(results, {key = sender, name = entry.name, class = entry.class, kills = entry.kills, rankIndex = rankIndex, lastUpdate = entry.lastUpdate})
	end

	table.sort(results, RankingSort)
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
