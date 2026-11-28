local ADDON_NAME, ns = ...

ns.Options = {}
ns.Ranks = {}
ns.Data = {}
ns.Guild = {}
ns.Display = {}
ns.Debug = {}
ns.UI = {}

local Data, Ranks, Display, Debug, UI = ns.Data, ns.Ranks, ns.Display, ns.Debug, ns.UI

-- Constants
local ADDON_PREFIX = "[TGD]"
local ADDON_VERSION = "2.6.0"
local DUPLICATE_KILL_WINDOW_SECONDS = 1
local UNKNOWN_NAME = "Unknown"

ns.ADDON_PREFIX = ADDON_PREFIX
ns.ADDON_VERSION = ADDON_VERSION
ns.ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
ns.UNKNOWN_NAME = UNKNOWN_NAME

-- Set up session database
local SessionDB = {
	ready = false,
	killEvent = nil
}

ns.SessionDB = SessionDB

local gnomes = {}
local recentKills = {}

function ns.IsReady()
	return SessionDB.ready
end

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

local function Readable(value)
	if IsSecret(value) then
		return nil
	end

	return value
end

ns.IsSecret = IsSecret
ns.Readable = Readable

local function IsPlayerGUID(guid)
	guid = Readable(guid)
	return type(guid) == "string" and guid:sub(1, 7) == "Player-"
end

local listeners = {}

function ns.RegisterCallback(callback)
	table.insert(listeners, callback)
end

function ns.Notify(what)
	for _, callback in ipairs(listeners) do
		local ok, err = pcall(callback, what)
		if (not ok) then
			geterrorhandler()(err)
		end
	end
end

function ns.PlayerFullName()
	local name = Readable(UnitName("player")) or UNKNOWN_NAME
	local realm = Readable(GetRealmName()) or ""
	return name .. "-" .. realm
end

local function IsMob(guid)
	guid = Readable(guid)
	return type(guid) == "string" and guid ~= "" and not IsPlayerGUID(guid)
end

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

	local entry = gnomes[guid] or {}
	local name, realm = UnitName(unit)
	local _, class = UnitClass(unit)
	entry.name = Readable(name) or entry.name
	entry.realm = Readable(realm) or entry.realm
	entry.class = Readable(class) or entry.class
	entry.level = Readable(UnitLevel(unit)) or entry.level
	gnomes[guid] = entry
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

local function IsDuplicateKill(victimGUID)
	local now = GetTime()
	local last = recentKills[victimGUID]
	recentKills[victimGUID] = now
	return last ~= nil and now - last < DUPLICATE_KILL_WINDOW_SECONDS
end

local function OnPartyKill(killerGUID, victimGUID)
	if (IsMob(victimGUID)) then
		Debug.Chat("skipped", "not a player")
		return
	end

	killerGUID = Readable(killerGUID)
	victimGUID = Readable(victimGUID)
	if (not IsPlayerGUID(victimGUID)) then
		Debug.Print("skipped", "victim is hidden")
		return
	end

	local victim = ResolvePlayer(victimGUID)
	Debug.Print("victim", victim.name, victim.race, victim.class, victim.level)
	if (victim.race ~= "Gnome") then
		Debug.Print("skipped", "not a gnome")
		return
	end

	if (IsDuplicateKill(victimGUID)) then
		Debug.Print("skipped", "same kill reported again")
		return
	end

	local killer = ResolvePlayer(killerGUID)
	local isFirstKill = not Data.HasKilled(victimGUID)
	local previousRank = Ranks.ForKills(Data.GetKills())
	Data.CachePlayer(killerGUID, killer.name, killer.class, killer.realm)
	Data.CachePlayer(victimGUID, victim.name, victim.class, victim.realm)
	Data.LogKill(killerGUID, victimGUID, victim.level)
	Debug.Print("counted", "total " .. Data.GetKills())
	ns.Notify("kills")
	Display.AnnounceKill(killer, victim, isFirstKill, previousRank)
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

-- Create Base Frame
local frame = CreateFrame("Frame")
local EVENT_HANDLERS = {}

local function IsEventValid(event)
	if (C_EventUtils == nil or C_EventUtils.IsEventValid == nil) then
		return true
	end

	return C_EventUtils.IsEventValid(event)
end

local _, _, _, interfaceVersion = GetBuildInfo()
local isForever = interfaceVersion > 16000 and interfaceVersion < 20000
local killEvent
local killHandler
if (isForever or (C_EventUtils ~= nil and C_EventUtils.IsEventValid ~= nil and C_EventUtils.IsEventValid("PARTY_KILL"))) then
	killEvent = "PARTY_KILL"
	killHandler = OnPartyKillEvent
	SessionDB.killEvent = "the PARTY_KILL event"
else
	killEvent = "COMBAT_LOG_EVENT_UNFILTERED"
	killHandler = OnCombatLogEvent
	SessionDB.killEvent = "the combat log"
end

function ns.RegisterEvent(event, handler)
	EVENT_HANDLERS[event] = handler
	if (event == killEvent or IsEventValid(event)) then
		frame:RegisterEvent(event)
	end
end

ns.RegisterEvent("ADDON_LOADED", function(addonName)
	if (addonName ~= ADDON_NAME) then
		return
	end

	frame:UnregisterEvent("ADDON_LOADED")
	Data.Init()
	SessionDB.ready = true
	Debug.Sync()
	Display.PrintDataNotices()
	ns.Notify("loaded")
	UI.RegisterSettingsPanel()
end)

ns.RegisterEvent("PLAYER_TARGET_CHANGED", function()
	RememberGnome("target")
end)

ns.RegisterEvent("UPDATE_MOUSEOVER_UNIT", function()
	RememberGnome("mouseover")
end)

ns.RegisterEvent("NAME_PLATE_UNIT_ADDED", function(unit)
	RememberGnome(unit)
end)

ns.RegisterEvent(killEvent, killHandler)

frame:SetScript("OnEvent", function(_, event, ...)
	if (event ~= "ADDON_LOADED" and not SessionDB.ready) then
		return
	end

	EVENT_HANDLERS[event](...)
end)
