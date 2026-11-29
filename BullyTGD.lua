local ADDON_NAME, ns = ...

ns.Options = {}
ns.Ranks = {}
ns.Data = {}
ns.Guild = {}
ns.Display = {}
ns.Debug = {}
ns.Widgets = {}
ns.Pages = {}
ns.UI = {}

local Options, Data, Display, Debug = ns.Options, ns.Data, ns.Display, ns.Debug

-- Constants
local ADDON_PREFIX = "[TGD]"
local ADDON_VERSION = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")
local UNKNOWN_NAME = "Unknown"

ns.ADDON_PREFIX = ADDON_PREFIX
ns.ADDON_VERSION = ADDON_VERSION
ns.ICON = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Textures\\Logo.png"
ns.UNKNOWN_NAME = UNKNOWN_NAME

local ready = false

function ns.IsReady()
	return ready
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

-- Create Base Frame
local frame = CreateFrame("Frame")
local EVENT_HANDLERS = {}

local function IsEventValid(event)
	if (C_EventUtils == nil or C_EventUtils.IsEventValid == nil) then
		return true
	end

	return C_EventUtils.IsEventValid(event)
end

function ns.RegisterEvent(event, handler)
	EVENT_HANDLERS[event] = handler
	if (IsEventValid(event)) then
		frame:RegisterEvent(event)
	end
end

function ns.RegisterRequiredEvent(event, handler)
	EVENT_HANDLERS[event] = handler
	frame:RegisterEvent(event)
end

ns.RegisterEvent("ADDON_LOADED", function(addonName)
	if (addonName ~= ADDON_NAME) then
		return
	end

	frame:UnregisterEvent("ADDON_LOADED")
	Data.Init()
	ready = true
	Debug.Sync()
	Display.PrintDataNotices()
	ns.Notify("loaded")
	Options.RegisterSettingsPanel()
end)

frame:SetScript("OnEvent", function(_, event, ...)
	if (event ~= "ADDON_LOADED" and not ready) then
		return
	end

	EVENT_HANDLERS[event](...)
end)
