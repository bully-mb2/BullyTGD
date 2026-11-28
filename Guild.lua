local _, ns = ...
local Data = ns.Data
local Guild = ns.Guild

local SCOREBOARD_UPDATE_MAX_DELAY_SECONDS = 2
local SCOREBOARD_REFRESH_SECONDS = 30
local MAX_SCOREBOARD_KILL_DIGITS = 7

Guild.SCOREBOARD_UPDATE_MAX_DELAY_SECONDS = SCOREBOARD_UPDATE_MAX_DELAY_SECONDS
Guild.SCOREBOARD_REFRESH_SECONDS = SCOREBOARD_REFRESH_SECONDS

local TGD_ADDON_MESSAGES = {}
local ADDON_MESSAGE_SCOREBOARD_UPDATE = 1
local ADDON_MESSAGE_SCOREBOARD_REQUEST = 2

local LastScoreboardUpdateRequestTime = 0
local lastScoreboardRequest = nil
local fetchingScoreboard = false

local function TGDSendAddonMessage(messageType, message)
	C_ChatInfo.SendAddonMessage(ns.ADDON_PREFIX, messageType .. "," .. message, "GUILD")
end

local function SendScoreboardUpdate()
	if (Data.GetKills() < 1) then
		return
	end

	local _, class = UnitClass("player")
	TGDSendAddonMessage(ADDON_MESSAGE_SCOREBOARD_UPDATE, Data.GetKills() .. "," .. class)
	LastScoreboardUpdateRequestTime = time()
end

local function OnScoreboardUpdate(data, sender)
	if (data == nil) then
		return
	end

	local killsText, class = strsplit(",", data)
	if (not killsText:match("^%d+$") or #killsText > MAX_SCOREBOARD_KILL_DIGITS or not RAID_CLASS_COLORS[class]) then
		return
	end

	local name = strsplit("-", sender)
	if (Data.SetScoreboardEntry(sender, name, class, tonumber(killsText))) then
		ns.Notify("scoreboard")
	end
end

local function RequestScoreboardUpdate()
	TGDSendAddonMessage(ADDON_MESSAGE_SCOREBOARD_REQUEST, "r")
end

local function OnScoreboardRequest(data, sender)
	if (time() - LastScoreboardUpdateRequestTime < SCOREBOARD_REFRESH_SECONDS) then
		return
	end

	SendScoreboardUpdate()
end

local function OnChatMsgAddonEvent(prefix, message, channel, sender)
	prefix = ns.Readable(prefix)
	message = ns.Readable(message)
	channel = ns.Readable(channel)
	sender = ns.Readable(sender)
	if (prefix ~= ns.ADDON_PREFIX or channel ~= "GUILD" or message == nil or sender == nil) then
		return
	end

	local messageType, data = strsplit(",", message, 2)
	local handler = TGD_ADDON_MESSAGES[tonumber(messageType)]
	if (handler ~= nil) then
		handler(data, sender)
	end
end

function Guild.GetScoreboardCooldown()
	local last = lastScoreboardRequest
	if (last == nil) then
		return 0
	end

	return math.max(0, last + SCOREBOARD_REFRESH_SECONDS - GetTime())
end

local function NotifyWhenScoreboardCanRefresh()
	local wait = Guild.GetScoreboardCooldown()
	if (wait > 0) then
		C_Timer.After(wait, NotifyWhenScoreboardCanRefresh)
		return
	end

	ns.Notify("scoreboard")
end

function Guild.RequestScoreboard()
	if (not IsInGuild()) then
		return false
	end

	if (Guild.GetScoreboardCooldown() > 0) then
		return true, false
	end

	lastScoreboardRequest = GetTime()
	fetchingScoreboard = true
	RequestScoreboardUpdate()
	C_Timer.After(SCOREBOARD_UPDATE_MAX_DELAY_SECONDS, function()
		fetchingScoreboard = false
		ns.Notify("scoreboard")
	end)
	C_Timer.After(SCOREBOARD_REFRESH_SECONDS, NotifyWhenScoreboardCanRefresh)
	return true, true
end

function Guild.IsFetchingScoreboard()
	return fetchingScoreboard
end

-- Register addon messages
C_ChatInfo.RegisterAddonMessagePrefix(ns.ADDON_PREFIX)
TGD_ADDON_MESSAGES[ADDON_MESSAGE_SCOREBOARD_UPDATE] = OnScoreboardUpdate
TGD_ADDON_MESSAGES[ADDON_MESSAGE_SCOREBOARD_REQUEST] = OnScoreboardRequest
ns.RegisterEvent("CHAT_MSG_ADDON", OnChatMsgAddonEvent)
