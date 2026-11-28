-- ns is the addon's private table, shared with UI.lua
local ADDON_NAME, ns = ...

-- Constants
-- Also the prefix of the guild scoreboard's addon messages, so it stays [TGD]
-- for guildmates still on Total Gnome Death, as this addon was called before 2.6.0
local ADDON_PREFIX = "[TGD]"
local ADDON_PREFIX_COLOR = "FFD12525"
local ADDON_VERSION = "2.6.0"
-- The saved data's version. BullyTGDDB is for the whole account and
-- BullyTGDCharDB for each character, and each has its own version. Before
-- 2.6.0 they were TotalGnomeDeathDB and TotalGnomeDeathCharacterDB, with the
-- same contents.
--   1: Total Gnome Death 1.0 to 1.2.0. Everything was in the account data:
--      kills, log, cache and Scoreboard, with the report, popup and instance
--      options at the top. It had no version field and no character data.
--   2: 1.2.1 and later. Kills and the log are in the character data, and the
--      options in BullyTGDDB.options.
-- A new version needs its step in ACCOUNT_MIGRATIONS or CHARACTER_MIGRATIONS.
local DATABASE_VERSION = 2
local MAX_LINES = 25
-- How long guildmates get to answer a scoreboard request
local SCOREBOARD_UPDATE_MAX_DELAY_SECONDS = 2
-- How often the scoreboard can be asked for. Guildmates answer at most this
-- often too, so a refresh every 30 seconds still gets its answers.
local SCOREBOARD_REFRESH_SECONDS = 30
local MAX_SCOREBOARD_KILL_DIGITS = 7
-- The same gnome cannot die twice this quickly, so a second kill event for it
-- inside this window is the same kill reported again.
local DUPLICATE_KILL_WINDOW_SECONDS = 1
-- How many /tgd debug lines the saved variables keep, newest last
local DEBUG_LOG_MAX_LINES = 300
-- How many entries the migration log keeps, newest last
local MIGRATION_LOG_MAX_ENTRIES = 20
local UNKNOWN_NAME = "Unknown"
local DEFAULT_COLOR = "FFFFFFFF"

local CRINGE_ONELINERS = {
	"Gnome Killed!",
	"Rat Exterminated!",
	"Pest Controlled!",
	"Vermin Expelled!",
	"Disease Cured!",
	"World Bettered!",
	"One less problem in the world...",
	"Abomination Removed!",
	"Disgusting Freak Destroyed!",
	"Sickly Child Destroyed!",
	"Gnome Obliterated!",
	"Gnome Curb Stomped!",
	"Gnome Gut Punched!",
	"Gnome Eviscerated!",
	"Gnome Trashed!",
	"Gnome painted across the wall!",
	"Gnome Destroyed!",
	"Gnome Vaporized!",
	"Gnome Devastated!",
	"Gnome Pulverized!",
	"Gnome Banished!",
	"Gnome Exsanguinated!"
}

-- Each rank starts at its kill count. Keep them in ascending order.
local RANKS = {
	{kills = 0, name = "Novice Gnome Killer"},
	{kills = 10, name = "Upstart Gnome Destroyer"},
	{kills = 50, name = "Part-time Gnome Demolisher"},
	{kills = 100, name = "Gnome Murdering Aspirant"},
	{kills = 250, name = "Gnome Killing Cultist"},
	{kills = 500, name = "Master Gnome Killer"},
	{kills = 1000, name = "Total Gnome Death Enjoyer"},
	{kills = 1500, name = "Gnome Eviscerating Machine"},
	{kills = 2500, name = "Gnomist, Destroyer of Gnomes"},
	{kills = 5000, name = "Gnome Murdering Messiah"},
	{kills = 10000, name = "Sick in the head"}
}

local CLASSES = {
	WARRIOR = true,
	PALADIN = true,
	HUNTER = true,
	ROGUE = true,
	PRIEST = true,
	SHAMAN = true,
	MAGE = true,
	WARLOCK = true,
	DRUID = true
}

local SCOREBOARD_RANK_DEFAULT_COLOR = "FFFFFFFF"
local SCOREBOARD_RANK_COLORS = {
	[1] = "FFD7D700",
	[2] = "FF999999",
	[3] = "FFCC9933"
}

-- The toggles, shared by the settings panel, the window and the /tgd opt
-- commands. They are saved, so they stay as they are through /reload and logout.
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
		-- A sub-option: indented under Show popups, and only usable while it is on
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
		-- Listed under Troubleshooting in the window and as /tgd debug in the help.
		-- No on and off messages here, SyncDebug prints its own.
		troubleshooting = true
	}
}

local OPTIONS_BY_KEY = {}
for _, option in ipairs(OPTIONS) do
	OPTIONS_BY_KEY[option.key] = option
end

local TGD_ADDON_MESSAGES = {}
local ADDON_MESSAGE_SCOREBOARD_UPDATE = 1
local ADDON_MESSAGE_SCOREBOARD_REQUEST = 2

-- Session state, gone on logout or /reload
local SessionDB = {
	ready = false,
	-- Follows the debug option, see SyncDebug
	debug = false,
	killEvent = nil,
	LastScoreboardUpdateRequestTime = 0,
	-- GetTime() of our own last scoreboard request, and whether its answers are
	-- still coming in
	lastScoreboardRequest = nil,
	fetchingScoreboard = false,
	-- GUID -> {name, realm, class, level} for gnomes seen on target, mouseover or nameplates
	gnomes = {},
	-- victim GUID -> GetTime() of the last kill counted
	recentKills = {},
	-- What was done to the saved data at load, for the debug log. Written the
	-- first time debug mode is on this session, see SyncDebug.
	dataNotes = {},
	-- The ones of those that go into the saved migration log, once it exists
	migrationEntries = {},
	-- The saved data is from a newer version of the addon
	newerData = false
}

-- Option key -> Settings object, filled once the settings panel is registered
local optionSettings = {}
local settingsCategory = nil

-- Secret values
-- Forever hides some combat and unit data from addons as "secret" values.
-- Comparing or joining a secret value throws an error, so every value read
-- from the game goes through Readable before anything else touches it.
local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

local function Readable(value)
	if IsSecret(value) then
		return nil
	end

	return value
end

local function IsPlayerGUID(guid)
	guid = Readable(guid)
	return type(guid) == "string" and guid:sub(1, 7) == "Player-"
end

-- When the addon last changed the saved data, for the Data tab. Window
-- placement and the minimap button's spot don't count.
local function MarkAccountWritten()
	BullyTGDDB.lastWrite = time()
end

local function MarkCharacterWritten()
	BullyTGDCharDB.lastWrite = time()
end

-- General Functionality
local function AddKills(kills)
	BullyTGDCharDB.kills = BullyTGDCharDB.kills + kills
	MarkCharacterWritten()
end

local function GetKills()
	return BullyTGDCharDB.kills
end

local function GetOption(key)
	return BullyTGDDB.options[key]
end

-- Change notices for UI.lua: "loaded", "kills", "scoreboard", "options" or
-- "debug". A listener's error goes to the error handler (BugSack), so a window
-- problem can never stop a kill from being counted.
local listeners = {}

function ns.RegisterCallback(callback)
	table.insert(listeners, callback)
end

local function Notify(what)
	for _, callback in ipairs(listeners) do
		local ok, err = pcall(callback, what)
		if (not ok) then
			geterrorhandler()(err)
		end
	end
end

local function ShouldShowPopup()
	if (not GetOption("popup")) then
		return false
	end

	-- A hidden answer most likely means restricted content, so count it as inside
	local inInstance = IsInInstance()
	if (IsSecret(inInstance)) then
		inInstance = true
	end

	return not inInstance or GetOption("instance")
end

local function ColorMessage(hexColor, message)
	return "|c" .. hexColor .. message .. "|r"
end

local function GetClassHexColor(class)
	if (class == nil) then
		return DEFAULT_COLOR
	end

	local _, _, _, hexColor = GetClassColor(class)
	return hexColor or DEFAULT_COLOR
end

local function TGDPrint(message)
	print(ColorMessage(ADDON_PREFIX_COLOR, ADDON_PREFIX .. " " .. message))
end

local function TGDPopup(message)
	if (not ShouldShowPopup() or RaidNotice_AddMessage == nil or RaidWarningFrame == nil) then
		return
	end

	RaidNotice_AddMessage(RaidWarningFrame, ADDON_PREFIX .. " " .. message, ChatTypeInfo["RAID_WARNING"])
end

local function TGDPrintOption(option)
	if (option ~= false) then
		return ColorMessage("FF00FF00", "On")
	else
		return ColorMessage("FFFF0000", "Off")
	end
end

local function Describe(value)
	if (IsSecret(value)) then
		return "<secret>"
	end

	return tostring(value)
end

-- Debug lines are also kept in BullyTGDDB.debugLog, so they can be read
-- from the SavedVariables file after a /reload or logout.
local function SaveDebugLine(text)
	local log = BullyTGDDB.debugLog
	table.insert(log, date("%Y-%m-%d %H:%M:%S") .. " " .. text)
	while (#log > DEBUG_LOG_MAX_LINES) do
		table.remove(log, 1)
	end

	MarkAccountWritten()
	Notify("debug")
end

-- Prints a debug line in chat, and saves it too if save is true
local function WriteDebugText(save, text)
	TGDPrint("debug " .. text)
	if (not save) then
		return
	end

	-- The saved copy also records the instance type, such as "none" or "pvp"
	local _, instanceType = IsInInstance()
	SaveDebugLine("[" .. Describe(instanceType) .. "] " .. text)
end

-- Name-Realm of the character playing
local function PlayerFullName()
	local name = Readable(UnitName("player")) or UNKNOWN_NAME
	local realm = Readable(GetRealmName()) or ""
	return name .. "-" .. realm
end

-- The saved data's version for the debug header, such as "data v2"
local function DataVersionText()
	local account = BullyTGDDB.version
	local character = BullyTGDCharDB.version
	if (account == character) then
		return "data v" .. Describe(account)
	end

	return "data v" .. Describe(account) .. " (account), v" .. Describe(character) .. " (character)"
end

-- Debug mode is a saved option, so it stays on through /reload and logout until
-- it is turned off. SessionDB.debug follows the option, so the on and off lines
-- are saved once per change, whichever way it changed: chat, the window or the
-- settings page. At load, a debug mode left on saves a header for the session.
local function SyncDebug()
	local on = GetOption("debug") and true or false
	if (on == SessionDB.debug) then
		return
	end

	SessionDB.debug = on
	if (on) then
		local killEventName = SessionDB.killEvent or "nothing"
		local version, build, _, interfaceVersion = GetBuildInfo()
		SaveDebugLine("debug on: " .. PlayerFullName() .. ", BullyTGD " .. ADDON_VERSION .. ", " .. DataVersionText() .. ", client " .. version .. "." .. build .. " (" .. interfaceVersion .. "), kills through " .. killEventName)
		TGDPrint("Debug on, listening for kills through " .. killEventName .. ". It stays on until you run /tgd debug again. Player kills are saved too, mob kills only show here. /tgd debug clear deletes the saved lines")
		-- What the load did to the saved data, once a session
		local notes = SessionDB.dataNotes
		SessionDB.dataNotes = {}
		for _, note in ipairs(notes) do
			WriteDebugText(true, "data: " .. note)
		end
	else
		SaveDebugLine("debug off")
		TGDPrint("Debug off")
	end
end

local function WriteDebug(save, label, ...)
	-- Also catches a change on the settings page that came without a callback
	SyncDebug()
	if (not SessionDB.debug) then
		return
	end

	local parts = {}
	for i = 1, select("#", ...) do
		parts[i] = Describe((select(i, ...)))
	end

	WriteDebugText(save, label .. ": " .. table.concat(parts, ", "))
end

-- Prints a debug line in chat and saves it
local function DebugPrint(label, ...)
	WriteDebug(true, label, ...)
end

-- Prints a debug line in chat only. Mob kills use this, so they can't push
-- gnome kills out of the saved lines.
local function DebugChat(label, ...)
	WriteDebug(false, label, ...)
end

-- A victim the game names and that isn't a player, such as a creature or a pet.
-- A hidden or empty victim isn't one, it could be a gnome.
local function IsMob(guid)
	guid = Readable(guid)
	return type(guid) == "string" and guid ~= "" and not IsPlayerGUID(guid)
end

-- Runs after any option changes, from chat, the window or the settings page
local function OnOptionsChanged()
	MarkAccountWritten()
	SyncDebug()
	Notify("options")
end

local function SetOption(key, value)
	local setting = optionSettings[key]
	if (setting ~= nil) then
		-- Goes through the settings panel so its checkbox stays in step
		setting:SetValue(value)
	else
		BullyTGDDB.options[key] = value
	end

	OnOptionsChanged()
end

local function TGDSendAddonMessage(messageType, message)
	C_ChatInfo.SendAddonMessage(ADDON_PREFIX, messageType .. "," .. message, "GUILD")
end

-- Account-wide player cache, keyed by GUID
local function CachePlayer(guid, name, class, server)
	if (type(guid) ~= "string" or name == nil) then
		return
	end

	-- Keep what we already know when the game hides some of it this time
	local existing = BullyTGDDB.cache[guid] or {}
	BullyTGDDB.cache[guid] = {
		name,
		class or existing[2],
		server or existing[3]
	}
	MarkAccountWritten()
end

local function GetCachedPlayer(guid)
	local player = {
		name = UNKNOWN_NAME
	}

	local entry = type(guid) == "string" and BullyTGDDB.cache[guid]
	if (not entry) then
		return player
	end

	player.name = entry[1] or UNKNOWN_NAME
	player.class = entry[2]
	player.server = entry[3]
	return player
end

-- Remember a gnome we can see, so a kill can still be named if the game
-- later hides that player's details.
local function RememberGnome(unit)
	unit = Readable(unit)
	if (type(unit) ~= "string") then
		return
	end

	local guid = Readable(UnitGUID(unit))
	if (not IsPlayerGUID(guid)) then
		return
	end

	local _, race = UnitRace(unit)
	if (Readable(race) ~= "Gnome") then
		return
	end

	local entry = SessionDB.gnomes[guid] or {}
	local name, realm = UnitName(unit)
	local _, class = UnitClass(unit)
	entry.name = Readable(name) or entry.name
	entry.realm = Readable(realm) or entry.realm
	entry.class = Readable(class) or entry.class
	entry.level = Readable(UnitLevel(unit)) or entry.level
	SessionDB.gnomes[guid] = entry
end

-- Name, class, race and level of whoever is behind a GUID: from the game when
-- it will say, otherwise from what RememberGnome saw of them.
local function ResolvePlayer(guid)
	guid = Readable(guid)
	local player = {}
	if (IsPlayerGUID(guid)) then
		local _, class, _, race, _, name, realm = GetPlayerInfoByGUID(guid)
		player.class = Readable(class)
		player.race = Readable(race)
		player.name = Readable(name)
		player.realm = Readable(realm)

		local seen = SessionDB.gnomes[guid]
		if (seen ~= nil) then
			player.race = player.race or "Gnome"
			player.name = player.name or seen.name
			player.realm = player.realm or seen.realm
			player.class = player.class or seen.class
			player.level = seen.level
		end
	end

	-- Pets and party members the game knows by unit token
	if (player.name == nil and guid ~= nil and UnitTokenFromGUID ~= nil) then
		local unit = Readable(UnitTokenFromGUID(guid))
		if (unit ~= nil) then
			player.name = Readable((UnitName(unit)))
		end
	end

	return player
end

-- Returns the index of the rank for this many kills, that rank, and the next
-- rank (nil at the top).
local function GetRank(kills)
	kills = kills or 0
	local index = 1
	for i, rank in ipairs(RANKS) do
		if (kills >= rank.kills) then
			index = i
		end
	end

	return index, RANKS[index], RANKS[index + 1]
end

local function FormatKill(killerName, killerClass, victimName, victimClass, level, total)
	local message = CRINGE_ONELINERS[math.random(#CRINGE_ONELINERS)] .. " " .. ColorMessage(GetClassHexColor(killerClass), killerName) .. " killed " .. ColorMessage(GetClassHexColor(victimClass), victimName)
	if (type(level) == "number" and level > 0) then
		message = message .. " (" .. level .. ")"
	end

	return message .. " (total: " .. total .. ")"
end

local function SendScoreboardUpdate()
	if (GetKills() < 1) then
		return
	end

	local _, class = UnitClass("player")
	TGDSendAddonMessage(ADDON_MESSAGE_SCOREBOARD_UPDATE, GetKills() .. "," .. class)
	SessionDB.LastScoreboardUpdateRequestTime = time()
end

local function OnScoreboardUpdate(data, sender)
	if (data == nil) then
		return
	end

	-- Other players send this, so accept only a plain count of sane size and a known class
	local killsText, class = strsplit(",", data)
	if (not killsText:match("^%d+$") or #killsText > MAX_SCOREBOARD_KILL_DIGITS or not CLASSES[class]) then
		return
	end

	local name = strsplit("-", sender)
	BullyTGDDB.Scoreboard[sender] = {
		name = name,
		class = class,
		kills = tonumber(killsText),
		lastUpdate = time()
	}
	MarkAccountWritten()
	Notify("scoreboard")
end

local function RequestScoreboardUpdate()
	TGDSendAddonMessage(ADDON_MESSAGE_SCOREBOARD_REQUEST, "r")
end

local function OnScoreboardRequest(data, sender)
	if (time() - SessionDB.LastScoreboardUpdateRequestTime < SCOREBOARD_REFRESH_SECONDS) then
		return
	end

	SendScoreboardUpdate()
end

local function LogKill(killerGUID, victimGUID, level)
	-- false rather than nil for a hidden killer, so the entry has no hole
	local entry = {
		time(),
		killerGUID or false,
		victimGUID,
		level
	}

	AddKills(1)
	table.insert(BullyTGDCharDB.log, entry)
end

local function IsDuplicateKill(victimGUID)
	local now = GetTime()
	local last = SessionDB.recentKills[victimGUID]
	SessionDB.recentKills[victimGUID] = now
	return last ~= nil and now - last < DUPLICATE_KILL_WINDOW_SECONDS
end

-- Called for every killing blow by you or your party, from either kill event.
local function OnPartyKill(killerGUID, victimGUID)
	if (IsMob(victimGUID)) then
		DebugChat("skipped", "not a player")
		return
	end

	killerGUID = Readable(killerGUID)
	victimGUID = Readable(victimGUID)
	if (not IsPlayerGUID(victimGUID)) then
		DebugPrint("skipped", "victim is hidden")
		return
	end

	local victim = ResolvePlayer(victimGUID)
	DebugPrint("victim", victim.name, victim.race, victim.class, victim.level)
	if (victim.race ~= "Gnome") then
		DebugPrint("skipped", "not a gnome")
		return
	end

	if (IsDuplicateKill(victimGUID)) then
		DebugPrint("skipped", "same kill reported again")
		return
	end

	local killer = ResolvePlayer(killerGUID)
	local killerName = killer.name or UNKNOWN_NAME
	local victimName = victim.name or UNKNOWN_NAME
	local isFirstKill = BullyTGDDB.cache[victimGUID] == nil
	local lastRankIndex = GetRank(GetKills())
	CachePlayer(killerGUID, killer.name, killer.class, killer.realm)
	CachePlayer(victimGUID, victim.name, victim.class, victim.realm)
	LogKill(killerGUID, victimGUID, victim.level)
	DebugPrint("counted", "total " .. GetKills())
	Notify("kills")
	if (not GetOption("report")) then
		return
	end

	local message = FormatKill(killerName, killer.class, victimName, victim.class, victim.level, GetKills())
	TGDPrint(message)
	TGDPopup(message)
	if (isFirstKill) then
		TGDPrint("First time kill!")
	end

	local rankIndex, rank, nextRank = GetRank(GetKills())
	if (rankIndex ~= lastRankIndex) then
		local rankupMessage = "Rank up! Congratulations " .. rank.name
		TGDPrint(rankupMessage)
		TGDPopup(rankupMessage)
		if (nextRank ~= nil) then
			TGDPrint("Next rank at " .. nextRank.kills .. " kills")
		end
	end
end

-- Forever: the game sends kills as their own event
local function OnPartyKillEvent(...)
	local killerGUID, victimGUID = ...
	if (IsMob(victimGUID)) then
		DebugChat("PARTY_KILL", ...)
	else
		DebugPrint("PARTY_KILL", ...)
	end

	OnPartyKill(killerGUID, victimGUID)
end

-- Classic Era: kills only arrive through the combat log
local function OnCombatLogEvent()
	local _, subevent, _, sourceGUID, _, _, _, destGUID = CombatLogGetCurrentEventInfo()
	if (subevent ~= "PARTY_KILL") then
		return
	end

	if (IsMob(destGUID)) then
		DebugChat("combat log PARTY_KILL", sourceGUID, destGUID)
	else
		DebugPrint("combat log PARTY_KILL", sourceGUID, destGUID)
	end

	OnPartyKill(sourceGUID, destGUID)
end

local function OnChatMsgAddonEvent(prefix, message, channel, sender)
	prefix = Readable(prefix)
	message = Readable(message)
	channel = Readable(channel)
	sender = Readable(sender)
	if (prefix ~= ADDON_PREFIX or channel ~= "GUILD" or message == nil or sender == nil) then
		return
	end

	local messageType, data = strsplit(",", message, 2)
	local handler = TGD_ADDON_MESSAGES[tonumber(messageType)]
	if (handler ~= nil) then
		handler(data, sender)
	end
end

-- Saved data migrations

-- Each step takes the data from the version before it to its own version, and
-- returns short notes on what it did, for the migration log
local ACCOUNT_MIGRATIONS = {
	[2] = function(db)
		-- The options moved into their own table. The old value wins: 1.2.1 already
		-- filled that table with defaults while it waited for /tgd migrate, and
		-- couldn't change them until it was run.
		db.options = type(db.options) == "table" and db.options or {}
		local moved = {}
		for _, key in ipairs({"report", "popup", "instance"}) do
			if (db[key] ~= nil) then
				db.options[key] = db[key] and true or false
				db[key] = nil
				table.insert(moved, key)
			end
		end

		-- Kills and the log moved to the character. Version 1 kept them for the
		-- whole account, so which character they belong to can't be known: they
		-- wait in unclaimed until /tgd migrate on that character.
		-- Entries without a time would break the kill log and the summary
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
		-- 1.2.1 asked for /tgd migrate with this flag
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

-- Character data started at version 2, so it has no steps yet
local CHARACTER_MIGRATIONS = {}

-- A note on what the load did to the saved data, for the debug log. With keep,
-- it also goes into the saved migration log once that exists.
local function AddDataNote(text, keep)
	table.insert(SessionDB.dataNotes, text)
	if (keep) then
		table.insert(SessionDB.migrationEntries, text)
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

-- Brings one saved table up to DATABASE_VERSION. Data saved without a version
-- is read as unversioned if it holds any of contentKeys, and is new otherwise.
-- Data from a newer addon version is not migrated. Returns whether it changed,
-- which new data counts as.
local function MigrateData(data, migrations, label, contentKeys, unversioned)
	local version = tonumber(data.version)
	if (version ~= nil) then
		-- A version below 1 never existed, and must not make the steps below loop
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

	-- Noted every load while it lasts, so not kept in the migration log
	if (version > DATABASE_VERSION) then
		SessionDB.newerData = true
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

local function InitDatabases()
	if (type(BullyTGDDB) ~= "table") then
		BullyTGDDB = {}
	end

	if (type(BullyTGDCharDB) ~= "table") then
		BullyTGDCharDB = {}
	end

	-- Migrations first, so they see the data as it was saved, before any
	-- defaults below are filled in
	local db = BullyTGDDB
	local characterDB = BullyTGDCharDB
	local accountChanged = MigrateData(db, ACCOUNT_MIGRATIONS, "account data", {"kills", "log", "report", "popup", "instance", "migrationConfirmation"}, 1)
	local characterChanged = MigrateData(characterDB, CHARACTER_MIGRATIONS, "data of " .. PlayerFullName(), {"kills", "log"}, 2)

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

	-- What the migrations did goes into the migration log, now that it exists
	for _, text in ipairs(SessionDB.migrationEntries) do
		SaveMigrationEntry(text)
	end

	SessionDB.migrationEntries = {}
	if (accountChanged) then
		MarkAccountWritten()
	end

	if (characterChanged) then
		MarkCharacterWritten()
	end
end

-- Kills from version 1 that wait for /tgd migrate, or nil
local function GetUnclaimed()
	local unclaimed = BullyTGDDB.unclaimed
	if (type(unclaimed) ~= "table") then
		return nil
	end

	return unclaimed
end

-- Moves the version 1 kills to the character this is run on
local function ClaimOldKills()
	local unclaimed = GetUnclaimed()
	if (unclaimed == nil) then
		TGDPrint("No kills from an older version are waiting to be moved")
		return
	end

	local kills = tonumber(unclaimed.kills) or 0
	local log = type(unclaimed.log) == "table" and unclaimed.log or {}
	local characterDB = BullyTGDCharDB
	for _, entry in ipairs(log) do
		table.insert(characterDB.log, entry)
	end

	-- The saved log stays in the order the kills happened. Kills in the same
	-- second keep the order they were logged in, as table.sort may swap them.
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
	local entry = kills .. " old kills, " .. #log .. " log lines moved to " .. PlayerFullName()
	SaveMigrationEntry(entry)
	local _, rank = GetRank(GetKills())
	TGDPrint("Moved " .. kills .. " kills from an older version to this character. You now have " .. GetKills() .. " kills, rank " .. rank.name)
	DebugPrint("data", entry)
	Notify("kills")
end

local function CountEntries(list)
	local count = 0
	for _ in pairs(list) do
		count = count + 1
	end

	return count
end

-- Versions, sizes and write times of the saved data, and the migration log
-- newest first, for the Data tab
local function GetDataStats()
	local db = BullyTGDDB
	local characterDB = BullyTGDCharDB
	local unclaimed = GetUnclaimed()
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
		kills = GetKills(),
		logLines = #characterDB.log,
		cachedPlayers = CountEntries(db.cache),
		scoreboardEntries = CountEntries(db.Scoreboard),
		debugLines = #db.debugLog,
		debugLinesMax = DEBUG_LOG_MAX_LINES,
		-- nil, or the kills and log lines waiting for /tgd migrate
		unclaimed = unclaimed ~= nil and {
			kills = tonumber(unclaimed.kills) or 0,
			logLines = type(unclaimed.log) == "table" and #unclaimed.log or 0
		} or nil,
		migrations = migrations
	}
end

-- Chat notices at load about the saved data
local function PrintDataNotices()
	local unclaimed = GetUnclaimed()
	if (unclaimed ~= nil) then
		TGDPrint((tonumber(unclaimed.kills) or 0) .. " gnome kills from an older version of Total Gnome Death aren't on a character yet. Type /tgd migrate on the character they belong to")
	end

	if (SessionDB.newerData) then
		TGDPrint("Your saved data is from a newer version of BullyTGD. Update the addon, this version may not read all of it")
	end
end

-- The Bully addons share one "Bully" entry in Options > AddOns, with each addon's page nested under
-- it. Whichever loads first registers the parent and leaves it in the BullySettingsCategory global.
-- Each one then adds its own page, and a row with an Open button on the parent's page. BullyBIS,
-- BullyChat, BullyPaladin and BullyTGD all carry this same function, so change them together.
local function RegisterBullyCategory(name)
	if (Settings.RegisterVerticalLayoutSubcategory == nil) then
		return Settings.RegisterVerticalLayoutCategory(name)
	end

	local parent = BullySettingsCategory
	if (parent == nil) then
		parent = Settings.RegisterVerticalLayoutCategory("Bully")
		Settings.RegisterAddOnCategory(parent)
		BullySettingsCategory = parent
	end

	local category, layout = Settings.RegisterVerticalLayoutSubcategory(parent, name)
	if (CreateSettingsButtonInitializer ~= nil and Settings.RegisterInitializer ~= nil) then
		local notes = C_AddOns and C_AddOns.GetAddOnMetadata(name, "Notes")
		-- No search tags (the last argument): tags added from addon code taint the Options search
		Settings.RegisterInitializer(parent, CreateSettingsButtonInitializer(name, "Open", function()
			Settings.OpenToCategory(category:GetID())
		end, notes, false))
	end

	return category, layout
end

-- Settings panel (Esc > Options > AddOns > Bully > BullyTGD)
local function RegisterSettingsPanel()
	if (Settings == nil or Settings.RegisterVerticalLayoutCategory == nil or Settings.RegisterAddOnSetting == nil) then
		return
	end

	local category = RegisterBullyCategory("BullyTGD")
	local initializers = {}
	for _, option in ipairs(OPTIONS) do
		local setting = Settings.RegisterAddOnSetting(category, "BullyTGD_" .. option.key, option.key, BullyTGDDB.options, type(option.default), option.label, option.default)
		-- Ticking a box on the settings page updates the window and minimap button too
		if (setting.SetValueChangedCallback ~= nil) then
			setting:SetValueChangedCallback(OnOptionsChanged)
		end

		local initializer = Settings.CreateCheckbox(category, setting, option.tooltip)
		initializers[option.key] = initializer
		-- The settings page indents a sub-option under its parent, and greys it out
		-- while the parent is off
		local parentInitializer = option.parent and initializers[option.parent]
		if (initializer ~= nil and parentInitializer ~= nil and initializer.SetParentInitializer ~= nil) then
			initializer:SetParentInitializer(parentInitializer, function()
				return GetOption(option.parent) and true or false
			end)
		end

		optionSettings[option.key] = setting
	end

	-- For a page under Bully this only redraws the category list, so the new page shows in it
	Settings.RegisterAddOnCategory(category)
	settingsCategory = category
end

local function OpenSettings()
	if (settingsCategory == nil) then
		TGDPrint("The settings panel isn't available, use /tgd opt instead")
		return
	end

	Settings.OpenToCategory(settingsCategory:GetID())
end

-- Addon compartment (the addon menu by the minimap), named in the TOC.
-- Left-click opens the window, right-click the settings page.
function BullyTGD_OnAddonCompartmentClick(_, mouseButton)
	if (mouseButton == "RightButton" or ns.ToggleWindow == nil) then
		OpenSettings()
	else
		ns.ToggleWindow()
	end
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

-- Data for the chat commands and the window, so the two always agree

-- Kill total, rank, next rank (nil at the top), different gnomes killed, and
-- the latest kill (nil before the first)
local function GetSummary()
	local kills = GetKills()
	local _, rank, nextRank = GetRank(kills)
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
		rank = rank,
		nextRank = nextRank,
		uniqueGnomes = uniqueGnomes
	}

	if (latest ~= nil) then
		local killer = GetCachedPlayer(latest[2])
		local victim = GetCachedPlayer(latest[3])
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

-- Every gnome killed, most kills first
local function GetTopVictims()
	local counts = {}
	for _, entry in ipairs(BullyTGDCharDB.log) do
		counts[entry[3]] = (counts[entry[3]] or 0) + 1
	end

	local results = {}
	for guid, kills in pairs(counts) do
		local player = GetCachedPlayer(guid)
		table.insert(results, {guid = guid, kills = kills, name = player.name, class = player.class})
	end

	table.sort(results, TopSort)
	return results
end

-- Every kill, newest first. Sorts a copy, so the saved log keeps the order the
-- kills happened in.
local function GetLogEntries()
	local entries = {}
	for i, entry in ipairs(BullyTGDCharDB.log) do
		entries[i] = entry
	end

	table.sort(entries, LogSort)
	local results = {}
	for i, entry in ipairs(entries) do
		local killer = GetCachedPlayer(entry[2])
		local victim = GetCachedPlayer(entry[3])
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

-- The guild scoreboard, most kills first
local function GetScoreboard()
	local results = {}
	for _, entry in pairs(BullyTGDDB.Scoreboard) do
		local _, rank = GetRank(entry.kills)
		table.insert(results, {name = entry.name, class = entry.class, kills = entry.kills, rank = rank, lastUpdate = entry.lastUpdate})
	end

	table.sort(results, ScoreboardSort)
	return results
end

-- Every rank in order, marking the ones reached and the current one, with the
-- kills still needed for each rank not reached yet
local function GetRanks()
	local kills = GetKills()
	local currentIndex = GetRank(kills)
	local results = {}
	for i, rank in ipairs(RANKS) do
		results[i] = {
			name = rank.name,
			kills = rank.kills,
			isReached = i <= currentIndex,
			isCurrent = i == currentIndex,
			remaining = math.max(0, rank.kills - kills)
		}
	end

	return results
end

-- Seconds until the scoreboard can be asked for again, 0 when it can be now
local function GetScoreboardCooldown()
	local last = SessionDB.lastScoreboardRequest
	if (last == nil) then
		return 0
	end

	return math.max(0, last + SCOREBOARD_REFRESH_SECONDS - GetTime())
end

-- Tells the window it can ask again. Waits a little longer if the timer came a
-- moment early, so the Refresh button can't stay greyed out.
local function NotifyWhenScoreboardCanRefresh()
	local wait = GetScoreboardCooldown()
	if (wait > 0) then
		C_Timer.After(wait, NotifyWhenScoreboardCanRefresh)
		return
	end

	Notify("scoreboard")
end

-- Asks guildmates for their counts, at most once every 30 seconds. Returns
-- false when not in a guild. Otherwise returns true and whether a request went
-- out, which it doesn't while the last one is under 30 seconds old.
local function RequestScoreboard()
	if (not IsInGuild()) then
		return false
	end

	if (GetScoreboardCooldown() > 0) then
		return true, false
	end

	SessionDB.lastScoreboardRequest = GetTime()
	SessionDB.fetchingScoreboard = true
	RequestScoreboardUpdate()
	C_Timer.After(SCOREBOARD_UPDATE_MAX_DELAY_SECONDS, function()
		SessionDB.fetchingScoreboard = false
		Notify("scoreboard")
	end)
	C_Timer.After(SCOREBOARD_REFRESH_SECONDS, NotifyWhenScoreboardCanRefresh)
	return true, true
end

-- Slash commands
local function Slash_BullyTGD_Top()
	local results = GetTopVictims()
	if (#results == 0) then
		TGDPrint("No gnomes killed yet!")
		return
	end

	local count = math.min(#results, MAX_LINES)
	TGDPrint("Top " .. count .. " Gnomes killed")
	for i = 1, count do
		local result = results[i]
		local name = ColorMessage(GetClassHexColor(result.class), result.name)
		if (result.kills > 1) then
			print(i .. ": " .. name .. " killed " .. result.kills .. " times")
		else
			print(i .. ": " .. name .. " killed once")
		end
	end
end

local function Slash_BullyTGD_Log()
	local entries = GetLogEntries()
	if (#entries == 0) then
		TGDPrint("No gnomes killed yet!")
		return
	end

	local count = math.min(#entries, MAX_LINES)
	TGDPrint("Last " .. count .. " entries")
	for i = 1, count do
		local entry = entries[i]
		local level = entry.level
		local message = "[" .. date("%d/%m/%y %H:%M:%S", entry.time) .. "] " .. ColorMessage(GetClassHexColor(entry.killerClass), entry.killerName) .. " killed " .. ColorMessage(GetClassHexColor(entry.victimClass), entry.victimName)
		if (type(level) == "number" and level > 0) then
			message = message .. " (" .. level .. ")"
		end

		print(message)
	end
end

local function Slash_BullyTGD_Hiscore_Display()
	local results = GetScoreboard()
	if (#results < 1) then
		TGDPrint("No scoreboard data to display!")
		return
	end

	local count = math.min(#results, MAX_LINES)
	TGDPrint("Top " .. count .. " entries")
	for i = 1, count do
		local result = results[i]
		local rankColor = SCOREBOARD_RANK_COLORS[i] or SCOREBOARD_RANK_DEFAULT_COLOR
		print(ColorMessage(rankColor, "#" .. i) .. ": " .. ColorMessage(GetClassHexColor(result.class), result.name) .. " killed " .. result.kills .. " gnomes (rank: " .. result.rank.name .. ")")
	end
end

local function Slash_BullyTGD_Hiscore()
	local inGuild, sent = RequestScoreboard()
	if (not inGuild) then
		TGDPrint("You need to be in a guild to see the scoreboard")
		return
	end

	-- Asked under 30 seconds ago and the answers are in, so show those
	if (not sent and not SessionDB.fetchingScoreboard) then
		Slash_BullyTGD_Hiscore_Display()
		return
	end

	TGDPrint("Fetching scoreboard data...")
	C_Timer.After(SCOREBOARD_UPDATE_MAX_DELAY_SECONDS, Slash_BullyTGD_Hiscore_Display)
end

local function Slash_BullyTGD_ToggleOption(option)
	local value = not GetOption(option.key)
	SetOption(option.key, value)
	-- Debug mode prints its own message, whichever way it was changed
	if (option.on == nil) then
		return
	end

	if (value) then
		TGDPrint(option.on)
	else
		TGDPrint(option.off)
	end

	if (option.parent ~= nil and not GetOption(option.parent)) then
		TGDPrint("This only counts while " .. OPTIONS_BY_KEY[option.parent].label .. " is on, see /tgd opt " .. option.parent)
	end
end

local function Slash_BullyTGD_Test()
	local name = UnitName("player")
	local _, class = UnitClass("player")
	local message = "(test) " .. FormatKill(name, class, "Testgnome", "MAGE", 60, GetKills())
	TGDPrint(message)
	if (ShouldShowPopup()) then
		TGDPopup(message)
	elseif (not GetOption("popup")) then
		TGDPrint("Popups are off, so no popup was shown")
	else
		TGDPrint("Popups are off in instances, so no popup was shown")
	end
end

local function Slash_BullyTGD_Debug()
	SetOption("debug", not GetOption("debug"))
end

local function Slash_BullyTGD_DebugClear()
	BullyTGDDB.debugLog = {}
	MarkAccountWritten()
	TGDPrint("Saved debug lines deleted")
	Notify("debug")
end

local TGD_SLASH_COMMANDS = {
	["top"] = Slash_BullyTGD_Top,
	["log"] = Slash_BullyTGD_Log,
	["score"] = Slash_BullyTGD_Hiscore,
	["hiscore"] = Slash_BullyTGD_Hiscore,
	["options"] = OpenSettings,
	["test"] = Slash_BullyTGD_Test,
	["debug"] = Slash_BullyTGD_Debug,
	["debug clear"] = Slash_BullyTGD_DebugClear,
	["migrate"] = ClaimOldKills
}

for _, option in ipairs(OPTIONS) do
	TGD_SLASH_COMMANDS["opt " .. option.key] = function()
		Slash_BullyTGD_ToggleOption(option)
	end
end

local function Slash_BullyTGD_Help()
	TGDPrint("BullyTGD v" .. ADDON_VERSION)
	if (GetKills() < 1) then
		print("You haven't killed any gnomes yet!")
	else
		print("You have killed a total of " .. GetKills() .. " gnomes")
	end

	local _, rank, nextRank = GetRank(GetKills())
	print("Current rank: " .. rank.name)
	if (nextRank ~= nil) then
		print("Next rank at " .. nextRank.kills .. " kills")
	else
		print("You have reached the highest rank")
	end

	print("")
	print("Usage:")
	print("    /tgd - Open the BullyTGD window")
	print("    /tgd help - Show this help")
	print("    /tgd top - Display the names of gnomes you killed the most")
	print("    /tgd log - Display your most recent gnome kills")
	print("    /tgd hiscore - Display your guild's gnome kill scoreboard")
	print("    /tgd options - Open the settings panel")
	for _, option in ipairs(OPTIONS) do
		if (not option.troubleshooting) then
			-- Sub-options are indented under their parent, as in the window
			local indent = option.parent and "        " or "    "
			print(indent .. "/tgd opt " .. option.key .. " [" .. TGDPrintOption(GetOption(option.key)) .. "] - " .. option.help)
		end
	end
	print("    /tgd test - Show a sample kill message and popup without counting it")
	local unclaimed = GetUnclaimed()
	if (unclaimed ~= nil) then
		print("    /tgd migrate - Move the " .. (tonumber(unclaimed.kills) or 0) .. " kills from an older version to this character")
	end

	print("    /tgd debug [" .. TGDPrintOption(GetOption("debug")) .. "] - Print the kill events the game sends and save the ones for players, for troubleshooting. Stays on until you turn it off")
	print("    /tgd debug clear - Delete the saved debug lines")
end

TGD_SLASH_COMMANDS["help"] = Slash_BullyTGD_Help

local function Slash_BullyTGD(message)
	if (not SessionDB.ready) then
		TGDPrint("Still loading, try again in a moment")
		return
	end

	local command = strtrim(message or ""):lower():gsub("%s+", " ")
	-- A bare /tgd opens the window, or prints the help if the window isn't loaded
	if (command == "" and ns.ToggleWindow ~= nil) then
		ns.ToggleWindow()
		return
	end

	local handler = TGD_SLASH_COMMANDS[command]
	if (handler ~= nil) then
		handler()
		return
	end

	Slash_BullyTGD_Help()
end

SLASH_BULLYTGD1 = "/tgd"
SLASH_BULLYTGD2 = "/bullytgd"
-- The addon was called Total Gnome Death before 2.6.0, so the old command still works
SLASH_BULLYTGD3 = "/totalgnomedeath"
SlashCmdList["BULLYTGD"] = Slash_BullyTGD

-- What UI.lua uses. It only reads saved data that has already been checked, so
-- no secret values reach the window.
ns.ADDON_VERSION = ADDON_VERSION
ns.ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
ns.OPTIONS = OPTIONS
ns.SCOREBOARD_RANK_COLORS = SCOREBOARD_RANK_COLORS
ns.SCOREBOARD_REFRESH_SECONDS = SCOREBOARD_REFRESH_SECONDS
ns.IsReady = function() return SessionDB.ready end
ns.GetOption = GetOption
ns.SetOption = SetOption
ns.ColorMessage = ColorMessage
ns.GetClassHexColor = GetClassHexColor
ns.GetSummary = GetSummary
ns.GetTopVictims = GetTopVictims
ns.GetLogEntries = GetLogEntries
ns.GetScoreboard = GetScoreboard
ns.GetRanks = GetRanks
ns.RequestScoreboard = RequestScoreboard
ns.GetScoreboardCooldown = GetScoreboardCooldown
ns.IsFetchingScoreboard = function() return SessionDB.fetchingScoreboard end
ns.OpenSettings = OpenSettings
ns.RunTest = Slash_BullyTGD_Test
ns.ClearDebugLog = Slash_BullyTGD_DebugClear
ns.GetDebugLineCount = function() return #BullyTGDDB.debugLog end
ns.GetDataStats = GetDataStats

-- Register addon messages
C_ChatInfo.RegisterAddonMessagePrefix(ADDON_PREFIX)
TGD_ADDON_MESSAGES[ADDON_MESSAGE_SCOREBOARD_UPDATE] = OnScoreboardUpdate
TGD_ADDON_MESSAGES[ADDON_MESSAGE_SCOREBOARD_REQUEST] = OnScoreboardRequest

-- Events
local frame = CreateFrame("Frame")
local EVENT_HANDLERS = {}

-- Old clients without C_EventUtils only know the events they have, so assume yes
local function IsEventValid(event)
	if (C_EventUtils == nil or C_EventUtils.IsEventValid == nil) then
		return true
	end

	return C_EventUtils.IsEventValid(event)
end

EVENT_HANDLERS.ADDON_LOADED = function(addonName)
	if (addonName ~= ADDON_NAME) then
		return
	end

	frame:UnregisterEvent("ADDON_LOADED")
	InitDatabases()
	-- Ready before the settings panel, so a panel error can't stop kill tracking
	SessionDB.ready = true
	-- Debug mode left on last session saves its header line for this one, and
	-- what the load did to the saved data
	SyncDebug()
	PrintDataNotices()
	Notify("loaded")
	RegisterSettingsPanel()
end

EVENT_HANDLERS.CHAT_MSG_ADDON = OnChatMsgAddonEvent

EVENT_HANDLERS.PLAYER_TARGET_CHANGED = function()
	RememberGnome("target")
end

EVENT_HANDLERS.UPDATE_MOUSEOVER_UNIT = function()
	RememberGnome("mouseover")
end

EVENT_HANDLERS.NAME_PLATE_UNIT_ADDED = function(unit)
	RememberGnome(unit)
end

-- Forever has no combat log for addons and sends PARTY_KILL as its own event.
-- Forever is detected by interface version, as AutoBiographer and Details do,
-- so a wrong answer from IsEventValid can't switch kill tracking off there.
-- Other clients use PARTY_KILL if they have it, and the combat log if not.
local _, _, _, interfaceVersion = GetBuildInfo()
local isForever = interfaceVersion > 16000 and interfaceVersion < 20000
local killEvent
if (isForever or (C_EventUtils ~= nil and C_EventUtils.IsEventValid ~= nil and C_EventUtils.IsEventValid("PARTY_KILL"))) then
	killEvent = "PARTY_KILL"
	EVENT_HANDLERS.PARTY_KILL = OnPartyKillEvent
	SessionDB.killEvent = "the PARTY_KILL event"
else
	killEvent = "COMBAT_LOG_EVENT_UNFILTERED"
	EVENT_HANDLERS.COMBAT_LOG_EVENT_UNFILTERED = OnCombatLogEvent
	SessionDB.killEvent = "the combat log"
end

for event in pairs(EVENT_HANDLERS) do
	if (event == killEvent or IsEventValid(event)) then
		frame:RegisterEvent(event)
	end
end

frame:SetScript("OnEvent", function(_, event, ...)
	if (event ~= "ADDON_LOADED" and not SessionDB.ready) then
		return
	end

	EVENT_HANDLERS[event](...)
end)
