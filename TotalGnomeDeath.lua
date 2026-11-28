-- Constants
local ADDON_PREFIX = "[TGD]"
local ADDON_PREFIX_COLOR = "FFD12525"
local ADDON_VERSION = "1.2.1"
local DATABASE_VERSION = 2
local MAX_LINES = 25
local SCOREBOARD_UPDATE_MAX_DELAY_SECONDS = 2
local SCOREBOARD_UPDATE_REQUEST_TIMEOUT_SECONDS = 30
local CRINGE_ONELINERS = {
	"Gnome Killed!",
	"Rat Exterminated!",
	"Pest Controlled!",
	"Virmin Expelled!",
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

local RANKS = {
	[0] = {"Novice Gnome Killer", 10},
	[10] = {"Upstart Gnome Destroyer", 50},
	[50] = {"Part-time Gnome Demolisher", 100},
	[100] = {"Gnome Murdering Aspirant", 250},
	[250] = {"Gnome Killing Cultist", 500},
	[500] = {"Master Gnome Killer", 1000},
	[1000] = {"Total Gnome Death Enjoyer", 1500},
	[1500] = {"Gnome Eviscerating Machine", 2500},
	[2500] = {"Gnomist, Destroyer of Gnomes", 5000},
	[5000] = {"Gnome Murdering Massiah", 10000},
	[10000] = {"Sick in the head", 10000}
}

local CLASSES = {
	"WARRIOR",
	"PALADIN",
	"HUNTER",
	"ROGUE",
	"PRIEST",
	"SHAMAN",
	"MAGE",
	"WARLOCK",
	"DRUID"
}

local SCOREBOARD_RANK_DEFAULT_COLOR = "FFFFFFFF"
local SCOREBOARD_RANK_COLORS = {
	[1] = "FFD7D700",
	[2] = "FF999999",
	[3] = "FFCC9933"
}

local OPTION_DEFAULTS = {
	report = true,
	popup = true,
	instance = false
}

local TGD_SLASH_COMMANDS = {}
local TGD_ADDON_MESSAGES = {}
local ADDON_MESSAGE_SCOREBOARD_UPDATE = 1
local ADDON_MESSAGE_SCOREBOARD_REQUEST = 2

-- Set up persistent databases
if (TotalGnomeDeathDB == nil) then
    TotalGnomeDeathDB = {
		version = DATABASE_VERSION
	}
end

if (TotalGnomeDeathCharacterDB == nil) then
    TotalGnomeDeathCharacterDB = {
		version = DATABASE_VERSION
	}
end

-- Set up session database
local SessionDB = {
	LastScoreboardUpdateRequestTime = 0,
	cache = {}
}

-- General Functionality
local function AddKills(kills)
	TotalGnomeDeathCharacterDB.kills = TotalGnomeDeathCharacterDB.kills + kills
end

local function SetKills(kills)
	TotalGnomeDeathCharacterDB.kills = kills
end

local function GetKills()
	return TotalGnomeDeathCharacterDB.kills
end

local function ShouldReportKills() 
	return TotalGnomeDeathDB.options.report
end

local function ShouldShowPopup()
	inInstance, _ = IsInInstance()
	return TotalGnomeDeathDB.options.popup and (not inInstance or (inInstance and TotalGnomeDeathDB.options.instance))
end

local function IsReady()
	return SessionDB.init == true and TotalGnomeDeathDB.migrationConfirmation == nil
end

local function ClassNameExists(name)
	if (name == nil) then
		return false
	end

	for i, value in ipairs(CLASSES) do
		if (name == value) then
			return true
		end
	end

	return false
end

local function ColorMessage(hexColor, message)
	return "|c" .. hexColor .. message .. "|r"
end

local function TGDPrint(message) 
	print(ColorMessage(ADDON_PREFIX_COLOR, ADDON_PREFIX .. " " .. message))
end

local function TGDPopup(message)
	if (not ShouldShowPopup()) then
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

local function TGDSendAddonMessage(messageType, message)
	C_ChatInfo.SendAddonMessage(ADDON_PREFIX, messageType .. "," .. message, "GUILD")
end

local function CachePlayer(GUID, name, class, server)
	local entry = {
		name,
		class,
		server
	}

	TotalGnomeDeathDB.cache[GUID] = entry
end

local function GetCachedPlayer(GUID)
	local player = {}
	if (TotalGnomeDeathDB.cache[GUID] == nil) then
		player.name = "Unknown"
		player.class = "Warrior"
		player.server = "Unknown"
		return player
	end

	local entry = TotalGnomeDeathDB.cache[GUID]
	player.name = entry[1]
	player.class = entry[2]
	player.server = entry[3]
	return player
end

local function CacheLevel(guid, level)
	if (SessionDB.cache[guid] ~= nil) then
		return
	end

	SessionDB.cache[guid] = level
end

local function GetCachedLevel(guid)
	return SessionDB.cache[guid]
end

local function GetRank(kills)
	if (kills == nil) then
		kills = 0
	end

	local lastTreshold = 0
	local lastRank = RANKS[1]
	for treshold, rank in pairs(RANKS) do
		if (kills >= treshold and lastTreshold <= treshold) then
			lastTreshold = treshold
			lastRank = rank
		end
	end

	return lastRank
end

local function SendScoreboardUpdate()
	if (GetKills() < 1) then
		return
	end

	local _, class, _ = UnitClass("player")
	TGDSendAddonMessage(ADDON_MESSAGE_SCOREBOARD_UPDATE, GetKills() .. "," .. class)
	SessionDB.LastScoreboardUpdateRequestTime = time()
end

local function OnScoreboardUpdate(data, sender)
	local name, realm = strsplit("-", sender)
	local parts = {strsplit(",", data)}
	if (#parts < 2) then
		return
	end

	local kills = tonumber(parts[1])
	if (kills == nil) then
		return
	end

	local class = parts[2]
	if (not ClassNameExists(class)) then
		return
	end

	if (TotalGnomeDeathDB.Scoreboard == nil) then
		TotalGnomeDeathDB.Scoreboard = {}
	end

	TotalGnomeDeathDB.Scoreboard[sender] = {
		name = name,
		class = class,
		kills = kills,
		lastUpdate = time()
	}
end

local function RequestScoreboardUpdate()
	TGDSendAddonMessage(ADDON_MESSAGE_SCOREBOARD_REQUEST, "r")
end

local function OnScoreboardRequest(data, sender)
	if (time() - SessionDB.LastScoreboardUpdateRequestTime <= SCOREBOARD_UPDATE_REQUEST_TIMEOUT_SECONDS) then
		return
	end

	SendScoreboardUpdate()
end

local function LogKill(killerGUID, victimGUID, level)
	local entry = {
		time(),
		killerGUID,
		victimGUID,
		level
	}

	AddKills(1)
	table.insert(TotalGnomeDeathCharacterDB.log, entry)
end

local function OnKill(self, event, killerGUID, killerName, victimGUID, victimName)
	local _, victimClass, _, victimRace, _, _, victimServer = GetPlayerInfoByGUID(victimGUID)
	if victimRace ~= "Gnome" then
		return
	end

	local _, killerClass, _, _, _, _, killerServer = GetPlayerInfoByGUID(killerGUID)
	local _, _, _, killerClassColor = GetClassColor(killerClass)
	local _, _, _, victimClassColor = GetClassColor(victimClass)
	local isUnique = GetCachedPlayer(victimGUID).server == "Unknown"
	local lastRank = GetRank(GetKills())
	local level = GetCachedLevel(victimGUID)
	CachePlayer(killerGUID, killerName, killerClass, killerServer)
	CachePlayer(victimGUID, victimName, victimClass, victimServer)
	LogKill(killerGUID, victimGUID, level)
	if (not ShouldReportKills()) then
		return
	end

	local message = CRINGE_ONELINERS[math.random(#CRINGE_ONELINERS)] .. " " .. ColorMessage(killerClassColor, killerName) .. " killed " .. ColorMessage(victimClassColor, victimName)
	if (level == nil or level == -1) then
		message = message .. " (total: " .. GetKills() .. ")"
	else
		message = message .. "(" .. level .. ") (total: " .. GetKills() .. ")"
	end
	TGDPrint(message)
	TGDPopup(message)
	if (isUnique) then
		TGDPrint("First time kill!")
	end

	local rank = GetRank(GetKills())
	if (rank[1] ~= lastRank[1]) then
		local rankupMessage = "Rank up! Congratulations " .. rank[1]
		TGDPrint(rankupMessage)
		TGDPopup(rankupMessage)
		TGDPrint("Next rank at " .. rank[2] .. " kills")
	end
end

local function OnCombatLogEvent(self, event, ...)
	local _, subevent, _, sourceGUID, sourceName, _, _, destGUID, destName = CombatLogGetCurrentEventInfo()
	if (subevent == nil) then
		return
	end
	
	if (subevent ~= "PARTY_KILL") then
		return
	end

	if (destGUID:find("^Player") == nil) then
		return
	end
	
	OnKill(self, subevent, sourceGUID, sourceName, destGUID, destName)
end

local function OnChatMsgAddonEvent(self, event, ...)
	local prefix, message, messageType, sender = select(1, ...)
	if (prefix ~= ADDON_PREFIX) then
		return
	end

	if (messageType ~= "GUILD") then
		return
	end

	local parts = {strsplit(",", message, 2)}
	if (parts == nil or #parts < 1) then
		return
	end

	local tgdMessageType = tonumber(parts[1])
	if (tgdMessageType == nil) then
		return
	end

	if (tgdMessageType > #TGD_ADDON_MESSAGES or tgdMessageType < 1) then
		return
	end

	TGD_ADDON_MESSAGES[tgdMessageType](parts[2], sender)
end

local function MigrateDatabaseTo_v2()
	local targetVersion = 2
	if (TotalGnomeDeathDB.version ~= nil and TotalGnomeDeathDB.version >= targetVersion) then
		return true
	end

	local currentVersion = TotalGnomeDeathDB.version
	if (currentVersion == nil) then
		currentVersion = 1
	end

	TGDPrint("Migrating data from v" .. currentVersion .. " to v" .. targetVersion)
	if (TotalGnomeDeathDB.migrationConfirmation ~= true) then
		TotalGnomeDeathDB.migrationConfirmation = false
		TGDPrint("TotalGnomeDeath wants to transfer out of date kill data to a specific character, please log into the character you want to transfer your kills to and run `/tgd migrate` to complete this action")
		return false
	end

	TotalGnomeDeathDB.migrationConfirmation = nil
	TotalGnomeDeathCharacterDB.log = TotalGnomeDeathDB.log
	TotalGnomeDeathDB.log = nil
	TotalGnomeDeathCharacterDB.kills = TotalGnomeDeathDB.kills
	TotalGnomeDeathDB.kills = nil

	TotalGnomeDeathDB.options.report = TotalGnomeDeathDB.report
	TotalGnomeDeathDB.report = nil
	TotalGnomeDeathDB.options.popup = TotalGnomeDeathDB.popup
	TotalGnomeDeathDB.popup = nil
	TotalGnomeDeathDB.options.instance = TotalGnomeDeathDB.instance
	TotalGnomeDeathDB.instance = nil

	TotalGnomeDeathDB.version = targetVersion
	TotalGnomeDeathCharacterDB.version = targetVersion
	return true
end

local function MigrateDatabases()
	local startVersion = TotalGnomeDeathDB.version
	local startCharacterVersion = TotalGnomeDeathCharacterDB.version
	if (startVersion == DATABASE_VERSION and startCharacterVersion == DATABASE_VERSION) then
		return
	end

	TGDPrint("Data structure outdated, migrating database")
	if (not MigrateDatabaseTo_v2()) then
		return
	end

	TGDPrint("Data migration complete!")
end

local function OnPlayerEnteringWorld(self, event, ...)
	if (TotalGnomeDeathCharacterDB.log == nil) then
		TotalGnomeDeathCharacterDB.log = {}
	end

	if (TotalGnomeDeathDB.cache == nil) then
		TotalGnomeDeathDB.cache = {}
	end

	if (TotalGnomeDeathCharacterDB.kills == nil) then
		TotalGnomeDeathCharacterDB.kills = 0
	end

	if (TotalGnomeDeathDB.options == nil) then
		TotalGnomeDeathDB.options = {}
	end

	if (TotalGnomeDeathDB.options.report == nil) then
		TotalGnomeDeathDB.options.report = OPTION_DEFAULTS.report
	end

	if (TotalGnomeDeathDB.options.popup == nil) then
		TotalGnomeDeathDB.options.popup = OPTION_DEFAULTS.popup
	end

	if (TotalGnomeDeathDB.options.instance == nil) then
		TotalGnomeDeathDB.options.instance = OPTION_DEFAULTS.instance
	end

	MigrateDatabases()
	SessionDB.init = true
end

local function OnMouseoverUnitEvent(self, event, ...)
	local guid = UnitGUID("mouseover")
	if (guid == nil or guid:find("^Player") == nil) then
		return
	end

	local _, race, _ = UnitRace("mouseover")
	if race ~= "Gnome" then
		return
	end

	CacheLevel(guid, UnitLevel("mouseover"))
end

local function OnTargetUnitEvent(self, event, ...)
	local guid = UnitGUID("target")
	if (guid == nil or guid:find("^Player") == nil) then
		return
	end

	local _, race, _ = UnitRace("target")
	if race ~= "Gnome" then
		return
	end

	CacheLevel(guid, UnitLevel("target"))
end

local function OnEvent(self, event, ...)
	if (not IsReady()) then
		if (event == "PLAYER_ENTERING_WORLD") then
			OnPlayerEnteringWorld(self, event, ...)
		end

		return
	end

	if (event == "COMBAT_LOG_EVENT_UNFILTERED") then
		OnCombatLogEvent(self, event, ...)
	elseif (event == "CHAT_MSG_ADDON") then
		OnChatMsgAddonEvent(self, event, ...)
	elseif (event == "UPDATE_MOUSEOVER_UNIT") then
		OnMouseoverUnitEvent(self, event, ...)
	elseif (event == "PLAYER_TARGET_CHANGED") then
		OnTargetUnitEvent(self, event, ...)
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

-- Create Base Frame
local frame = CreateFrame("Frame", "TotalGnomeDeathFrame", UIParent, "BasicFrameTemplateWithInset")
frame:SetScript("OnEvent", OnEvent)
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
frame:RegisterEvent("PLAYER_TARGET_CHANGED")
frame:Hide()

-- Register slash commands
local function Slash_TotalGnomeDeath_Top()
	if (next(TotalGnomeDeathCharacterDB.log) == nil) then
		TGDPrint("No gnomes killed yet!")
		return
	end

	local aggregate = {}
	for i, line in ipairs(TotalGnomeDeathCharacterDB.log) do
		local victimGUID = line[3]
		if aggregate[victimGUID] == nil then
			aggregate[victimGUID] = 1
		else
			aggregate[victimGUID] = aggregate[victimGUID] + 1
		end
	end

	local i = 0
	local results = {}
	for k, v in pairs(aggregate) do
		table.insert(results, {guid = k, kills = v})
		i = i + 1
	end

	local max = MAX_LINES
	if (i < max) then
		max = i
	end

	sort(results, TopSort)
	TGDPrint("Top " .. max .. " Gnomes killed")
	for i, result in ipairs(results) do
		local player = GetCachedPlayer(result.guid)
		local _, _, _, classColor = GetClassColor(player.class)
		if (result.kills > 1) then
			print(i .. ": " .. ColorMessage(classColor, player.name) .. " killed " .. result.kills .. " times")
		else
			print(i .. ": " .. ColorMessage(classColor, player.name) .. " killed once")
		end

		if (i >= max) then
			break
		end
	end
end

local function Slash_TotalGnomeDeath_Log()
	if (next(TotalGnomeDeathCharacterDB.log) == nil) then
		TGDPrint("No gnomes killed yet!")
		return
	end

	local max = MAX_LINES
	local entries = TotalGnomeDeathCharacterDB.log
	table.sort(entries, LogSort)
	TGDPrint("Last " .. max .. " entries")
	for i, entry in ipairs(entries) do
		local killer = GetCachedPlayer(entry[2])
		local _, _, _, killerClassColor = GetClassColor(killer.class)
		local victim = GetCachedPlayer(entry[3])
		local _, _, _, victimClassColor = GetClassColor(victim.class)
		local message = "[" .. date("%d/%m/%y %H:%M:%S", entry[1]) .. "] " .. ColorMessage(killerClassColor, killer.name) .. " killed " .. ColorMessage(victimClassColor, victim.name)
		if (entry[4] == nil) then
			print(message)
		else
			print(message .. "(" .. entry[4] .. ")")
		end

		if (i >= max) then
			break
		end
	end
end

local function Slash_TotalGnomeDeath_Hiscore_Display()
	if (TotalGnomeDeathDB.Scoreboard == nil) then
		TGDPrint("No scoreboard data to display!")
		return
	end

	local i = 0
	local results = {}
	for k, v in pairs(TotalGnomeDeathDB.Scoreboard) do
		table.insert(results, v)
		i = i + 1
	end

	if (i < 1) then
		TGDPrint("No scoreboard data to display!")
		return
	end

	local max = MAX_LINES
	table.sort(results, ScoreboardSort)
	TGDPrint("Top " .. max .. " entries")
	for i, result in ipairs(results) do
		local _, _, _, classColor = GetClassColor(result.class)
		local rankColor = SCOREBOARD_RANK_COLORS[i]
		if (rankColor == nil) then
			rankColor = SCOREBOARD_RANK_DEFAULT_COLOR
		end

		print(ColorMessage(rankColor, "#" .. i) .. ": " .. ColorMessage(classColor, result.name) .. " killed " .. result.kills .. " gnomes (rank: " .. GetRank(result.kills)[1] .. ")")
		if (i >= max) then
			break
		end
	end
end

local function Slash_TotalGnomeDeath_Hiscore()
	RequestScoreboardUpdate()
	TGDPrint("Fetching scoreboard data...")
	C_Timer.After(SCOREBOARD_UPDATE_MAX_DELAY_SECONDS, Slash_TotalGnomeDeath_Hiscore_Display)
end

local function Slash_TotalGnomeDeath_Report()
	TotalGnomeDeathDB.options.report = not TotalGnomeDeathDB.options.report
	if (TotalGnomeDeathDB.options.report) then
		TGDPrint("Now reporting gnome kills")
	else
		TGDPrint("Now no longer reporting gnome kills")
	end
end

local function Slash_TotalGnomeDeath_Popup()
	TotalGnomeDeathDB.options.popup = not TotalGnomeDeathDB.options.popup
	if (TotalGnomeDeathDB.options.popup) then
		TGDPrint("Now showing popups")
	else
		TGDPrint("Now no longer showing popups")
	end
end

local function Slash_TotalGnomeDeath_Instance()
	TotalGnomeDeathDB.options.instance = not TotalGnomeDeathDB.options.instance
	if (TotalGnomeDeathDB.options.instance) then
		TGDPrint("Now showing popups in instances")
	else
		TGDPrint("Now no longer showing popups in instances")
	end
end

local function Slash_TotalGnomeDeath(message)
	if (not IsReady()) then
		if (TotalGnomeDeathDB.migrationConfirmation == false and message == "migrate") then
			TotalGnomeDeathDB.migrationConfirmation = true
		end

		OnPlayerEnteringWorld(nil, nil)
		return
	end

	for command, func in pairs(TGD_SLASH_COMMANDS) do
		if (message:find("^" .. command) ~= nil) then
			func()
			return
		end
	end

	TGDPrint("Total Gnome Death!")
	if (GetKills() < 1) then
		print("You haven't killed any gnomes yet!")
	else
		print("You have killed a total of " .. GetKills() .. " gnomes")
	end

	local rank = GetRank(GetKills())
	print("Current rank: " .. rank[1])
	print("Next rank at " .. rank[2] .. " kills")
	print("")
	print("Usage:")
	print("    /tgd top - Display the names of gnomes you killed the most")
	print("    /tgd log - Display your most recent gnome kills")
	print("    /tgd hiscore - Display your guilds gnome kill scoreboard")
	print("    /tgd opt report [" .. TGDPrintOption(TotalGnomeDeathDB.options.report) .. "] - Toggle kill messages")
	print("    /tgd opt popup [" .. TGDPrintOption(TotalGnomeDeathDB.options.popup) .. "] - Toggle popup messages everywhere")
	print("    /tgd opt instance [" .. TGDPrintOption(TotalGnomeDeathDB.options.instance) .. "] - Toggle popup messages in instances such as dungeons, raids and battlegrounds")
end

TGD_SLASH_COMMANDS["top"] = Slash_TotalGnomeDeath_Top
TGD_SLASH_COMMANDS["log"] = Slash_TotalGnomeDeath_Log
TGD_SLASH_COMMANDS["score"] = Slash_TotalGnomeDeath_Hiscore
TGD_SLASH_COMMANDS["hiscore"] = Slash_TotalGnomeDeath_Hiscore
TGD_SLASH_COMMANDS["opt report"] = Slash_TotalGnomeDeath_Report
TGD_SLASH_COMMANDS["opt popup"] = Slash_TotalGnomeDeath_Popup
TGD_SLASH_COMMANDS["opt instance"] = Slash_TotalGnomeDeath_Instance

SLASH_TGD1 = "/tgd"
SLASH_TGD2 = "/totalgnomedeath"
SlashCmdList["TGD"] = Slash_TotalGnomeDeath

-- Register addon messages
C_ChatInfo.RegisterAddonMessagePrefix(ADDON_PREFIX)
TGD_ADDON_MESSAGES[ADDON_MESSAGE_SCOREBOARD_UPDATE] = OnScoreboardUpdate
TGD_ADDON_MESSAGES[ADDON_MESSAGE_SCOREBOARD_REQUEST] = OnScoreboardRequest