local _, ns = ...
local Data, Ranks, Display, Debug = ns.Data, ns.Ranks, ns.Display, ns.Debug

local Readable = ns.Readable

local DUPLICATE_KILL_WINDOW_SECONDS = 1
local HIDDEN_KILL_DELAY_SECONDS = 0.2
local RACE_WAIT_SECONDS = 5
local GNOME_RACE_ID = 7
local NAMEPLATE_UNITS = 40
local RAID_UNITS = 40
local PARTY_UNITS = 4

local _, _, _, interfaceVersion = GetBuildInfo()
local isForever = interfaceVersion > 16000 and interfaceVersion < 20000
local SURNAME_SEPARATOR = isForever and " " or "-"

local gnomes = {}
local recentKills = {}
local hiddenKills = 0
local claimedCorpses = {}
local waitingForRace = {}

local function IsPlayerGUID(guid)
	guid = Readable(guid)
	return type(guid) == "string" and guid:sub(1, 7) == "Player-"
end

local function IsMob(guid)
	guid = Readable(guid)
	return type(guid) == "string" and guid ~= "" and not IsPlayerGUID(guid)
end

local function GnomeRaceName()
	local info = C_CreatureInfo ~= nil and C_CreatureInfo.GetRaceInfo ~= nil and C_CreatureInfo.GetRaceInfo(GNOME_RACE_ID)
	local name = type(info) == "table" and Readable(info.raceName)
	return type(name) == "string" and name or "Gnome"
end

local GNOME_RACE_NAME = GnomeRaceName()

local function ScannedUnits()
	local units = {"target", "focus", "mouseover"}
	for i = 1, PARTY_UNITS do
		table.insert(units, "party" .. i .. "target")
	end

	for i = 1, RAID_UNITS do
		table.insert(units, "raid" .. i .. "target")
	end

	for i = 1, NAMEPLATE_UNITS do
		table.insert(units, "nameplate" .. i)
	end

	return units
end

local SCANNED_UNITS = ScannedUnits()

local function FullName(unit)
	local name, surname = UnitName(unit)
	name, surname = Readable(name), Readable(surname)
	if (type(name) ~= "string" or name == "") then
		return nil
	end

	if (type(surname) ~= "string" or surname == "") then
		return name
	end

	return name .. SURNAME_SEPARATOR .. surname
end

local function IsEnemyPlayer(unit)
	return Readable(UnitExists(unit)) == true and Readable(UnitIsPlayer(unit)) == true and Readable(UnitIsEnemy("player", unit)) ~= false
end

local function RememberGnome(unit)
	local guid = Readable(UnitGUID(unit))
	if (not IsPlayerGUID(guid)) then
		return
	end

	local _, race = UnitRace(unit)
	if (Readable(race) ~= "Gnome") then
		return
	end

	local entry = gnomes[guid] or {}
	local name, realm = UnitName(unit)
	local _, class = UnitClass(unit)
	entry.name = Readable(name) or entry.name
	entry.realm = Readable(realm) or entry.realm
	entry.class = Readable(class) or entry.class
	entry.level = Readable(UnitLevel(unit)) or entry.level
	gnomes[guid] = entry
end

local function NoteAlive(unit)
	local name = IsEnemyPlayer(unit) and FullName(unit)
	if (name and Readable(UnitIsDead(unit)) == false) then
		claimedCorpses[name] = nil
	end
end

local function SeeUnit(unit)
	unit = Readable(unit)
	if (type(unit) ~= "string") then
		return
	end

	RememberGnome(unit)
	NoteAlive(unit)
end

local function ResolvePlayer(guid)
	guid = Readable(guid)
	local player = {}
	if (IsPlayerGUID(guid)) then
		local _, class, _, race, _, name, realm = GetPlayerInfoByGUID(guid)
		player.class = Readable(class)
		player.race = Readable(race)
		player.name = Readable(name)
		player.realm = Readable(realm)

		local seen = gnomes[guid]
		if (seen ~= nil) then
			player.race = player.race or "Gnome"
			player.name = player.name or seen.name
			player.realm = player.realm or seen.realm
			player.class = player.class or seen.class
			player.level = seen.level
		end
	end

	if (player.name == nil and guid ~= nil and UnitTokenFromGUID ~= nil) then
		local unit = Readable(UnitTokenFromGUID(guid))
		if (unit ~= nil) then
			player.name = Readable((UnitName(unit)))
		end
	end

	return player
end

local function IsDuplicateKill(victimKey)
	local now = GetTime()
	local last = recentKills[victimKey]
	recentKills[victimKey] = now
	return last ~= nil and now - last < DUPLICATE_KILL_WINDOW_SECONDS
end

local function CountKill(killerGUID, victimKey, victim)
	if (IsDuplicateKill(victimKey)) then
		Debug.Print("skipped", "same kill reported again")
		return
	end

	local killer = ResolvePlayer(killerGUID)
	local isFirstKill = not Data.HasKilled(victimKey)
	local previousRank = Ranks.ForKills(Data.GetKills())
	Data.CachePlayer(killerGUID, killer.name, killer.class, killer.realm)
	Data.CachePlayer(victimKey, victim.name, victim.class, victim.realm)
	Data.LogKill(killerGUID, victimKey, victim.level)
	Debug.Print("counted", "total " .. Data.GetKills())
	ns.Notify("kills")
	Display.AnnounceKill(killer, victim, isFirstKill, previousRank)
end

local function ScoreboardRow(name)
	local count = GetNumBattlefieldScores ~= nil and Readable(GetNumBattlefieldScores())
	if (type(count) ~= "number" or GetBattlefieldScore == nil) then
		return nil
	end

	for i = 1, count do
		local rowName, _, _, _, _, _, race, _, class = GetBattlefieldScore(i)
		if (Readable(rowName) == name) then
			return {race = Readable(race), class = Readable(class)}
		end
	end

	return nil
end

local function FindCorpse(unit)
	local name = IsEnemyPlayer(unit) and FullName(unit)
	if (not name or claimedCorpses[name] or Readable(UnitIsDead(unit)) ~= true) then
		return nil
	end

	local guid = Readable(UnitGUID(unit))
	local _, race = UnitRace(unit)
	local _, class = UnitClass(unit)
	return {
		name = name,
		guid = IsPlayerGUID(guid) and guid or nil,
		race = Readable(race),
		class = Readable(class),
		level = Readable(UnitLevel(unit))
	}
end

local function ClaimCorpsesInView()
	local corpses = {}
	for _, unit in ipairs(SCANNED_UNITS) do
		NoteAlive(unit)
		local corpse = FindCorpse(unit)
		if (corpse ~= nil) then
			claimedCorpses[corpse.name] = true
			table.insert(corpses, corpse)
		end
	end

	return corpses
end

local function IsGnomeCorpse(corpse)
	if (corpse.race ~= nil) then
		return corpse.race == "Gnome"
	end

	local row = ScoreboardRow(corpse.name)
	if (row == nil or row.race == nil) then
		return nil
	end

	corpse.class = corpse.class or row.class
	return row.race == GNOME_RACE_NAME
end

local function SettleCorpse(corpse)
	local isGnome = IsGnomeCorpse(corpse)
	if (isGnome == nil) then
		return false
	end

	Debug.Print("victim", corpse.name, isGnome and "Gnome" or "another race", corpse.class, corpse.level)
	if (not isGnome) then
		Debug.Print("skipped", "not a gnome")
		return true
	end

	local key = corpse.guid or Data.FindCachedGUID(corpse.name) or corpse.name
	CountKill(nil, key, {name = corpse.name, class = corpse.class, level = corpse.level})
	return true
end

local function WaitForRace(corpse)
	corpse.since = GetTime()
	table.insert(waitingForRace, corpse)
	Debug.Print("waiting", "for the scoreboard to show the race of " .. corpse.name)
	if (RequestBattlefieldScoreData ~= nil) then
		RequestBattlefieldScoreData()
	end
end

local function KeepWaiting(corpse)
	if (GetTime() - corpse.since >= RACE_WAIT_SECONDS) then
		Debug.Print("skipped", "the scoreboard never showed the race of " .. corpse.name)
		return false
	end

	return not SettleCorpse(corpse)
end

local function OnScoreboardUpdate()
	local waiting = waitingForRace
	waitingForRace = {}
	for _, corpse in ipairs(waiting) do
		if (KeepWaiting(corpse)) then
			table.insert(waitingForRace, corpse)
		end
	end
end

local function ResolveHiddenKills()
	local kills = hiddenKills
	hiddenKills = 0
	local corpses = ClaimCorpsesInView()
	if (#corpses == 0) then
		Debug.Print("skipped", "no dead enemy player in view")
		return
	end

	if (#corpses > kills) then
		Debug.Print("skipped", "more dead enemy players in view (" .. #corpses .. ") than hidden kills (" .. kills .. ")")
		return
	end

	for _, corpse in ipairs(corpses) do
		if (not SettleCorpse(corpse)) then
			WaitForRace(corpse)
		end
	end
end

local function OnHiddenKill()
	hiddenKills = hiddenKills + 1
	if (hiddenKills == 1) then
		C_Timer.After(HIDDEN_KILL_DELAY_SECONDS, ResolveHiddenKills)
	end
end

local function ForgetHiddenKills()
	claimedCorpses = {}
	waitingForRace = {}
end

local function OnPartyKill(killerGUID, victimGUID)
	if (IsMob(victimGUID)) then
		Debug.Chat("skipped", "not a player")
		return
	end

	killerGUID = Readable(killerGUID)
	victimGUID = Readable(victimGUID)
	if (not IsPlayerGUID(victimGUID)) then
		Debug.Chat("victim hidden", "looking for a dead enemy player in view")
		OnHiddenKill()
		return
	end

	local victim = ResolvePlayer(victimGUID)
	Debug.Print("victim", victim.name, victim.race, victim.class, victim.level)
	if (victim.race ~= "Gnome") then
		Debug.Print("skipped", "not a gnome")
		return
	end

	CountKill(killerGUID, victimGUID, victim)
end

local function OnPartyKillEvent(...)
	local killerGUID, victimGUID = ...
	if (IsMob(victimGUID)) then
		Debug.Chat("PARTY_KILL", ...)
	else
		Debug.Print("PARTY_KILL", ...)
	end

	OnPartyKill(killerGUID, victimGUID)
end

local function OnCombatLogEvent()
	local _, subevent, _, sourceGUID, _, _, _, destGUID = CombatLogGetCurrentEventInfo()
	if (subevent ~= "PARTY_KILL") then
		return
	end

	if (IsMob(destGUID)) then
		Debug.Chat("combat log PARTY_KILL", sourceGUID, destGUID)
	else
		Debug.Print("combat log PARTY_KILL", sourceGUID, destGUID)
	end

	OnPartyKill(sourceGUID, destGUID)
end

ns.RegisterEvent("PLAYER_TARGET_CHANGED", function()
	SeeUnit("target")
end)

ns.RegisterEvent("UPDATE_MOUSEOVER_UNIT", function()
	SeeUnit("mouseover")
end)

ns.RegisterEvent("NAME_PLATE_UNIT_ADDED", SeeUnit)
ns.RegisterEvent("UPDATE_BATTLEFIELD_SCORE", OnScoreboardUpdate)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", ForgetHiddenKills)

if (isForever or (C_EventUtils ~= nil and C_EventUtils.IsEventValid ~= nil and C_EventUtils.IsEventValid("PARTY_KILL"))) then
	ns.KILL_SOURCE = "the PARTY_KILL event"
	ns.RegisterRequiredEvent("PARTY_KILL", OnPartyKillEvent)
else
	ns.KILL_SOURCE = "the combat log"
	ns.RegisterRequiredEvent("COMBAT_LOG_EVENT_UNFILTERED", OnCombatLogEvent)
end
