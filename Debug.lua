local _, ns = ...
local Options, Data, Display = ns.Options, ns.Data, ns.Display
local Debug = ns.Debug

local DEBUG_LOG_MAX_LINES = 300

Debug.DEBUG_LOG_MAX_LINES = DEBUG_LOG_MAX_LINES

local debugOn = false

local function Describe(value)
	if (ns.IsSecret(value)) then
		return "<secret>"
	end

	return tostring(value)
end

local function SaveDebugLine(text)
	local log = BullyTGDDB.debugLog
	table.insert(log, date("%Y-%m-%d %H:%M:%S") .. " " .. text)
	while (#log > DEBUG_LOG_MAX_LINES) do
		table.remove(log, 1)
	end

	Data.MarkAccountWritten()
	ns.Notify("debug")
end

local function WriteDebugText(save, text)
	Display.Print("debug " .. text)
	if (not save) then
		return
	end

	local _, instanceType = IsInInstance()
	SaveDebugLine("[" .. Describe(instanceType) .. "] " .. text)
end

local function DataVersionText()
	local account = BullyTGDDB.version
	local character = BullyTGDCharDB.version
	if (account == character) then
		return "data v" .. Describe(account)
	end

	return "data v" .. Describe(account) .. " (account), v" .. Describe(character) .. " (character)"
end

function Debug.Sync()
	local on = Options.Get("debug") and true or false
	if (on == debugOn) then
		return
	end

	debugOn = on
	if (on) then
		local killEventName = ns.KILL_SOURCE or "nothing"
		local version, build, _, interfaceVersion = GetBuildInfo()
		SaveDebugLine("debug on: " .. ns.PlayerFullName() .. ", BullyTGD " .. ns.ADDON_VERSION .. ", " .. DataVersionText() .. ", client " .. version .. "." .. build .. " (" .. interfaceVersion .. "), kills through " .. killEventName)
		Display.Print("Debug on, listening for kills through " .. killEventName .. ". It stays on until you run /tgd debug again. Player kills are saved too, mob kills only show here. /tgd debug clear deletes the saved lines")
		local notes = Data.TakeDataNotes()
		for _, note in ipairs(notes) do
			WriteDebugText(true, "data: " .. note)
		end
	else
		SaveDebugLine("debug off")
		Display.Print("Debug off")
	end
end

local function WriteDebug(save, label, ...)
	if (not debugOn) then
		return
	end

	local parts = {}
	for i = 1, select("#", ...) do
		parts[i] = Describe((select(i, ...)))
	end

	WriteDebugText(save, label .. ": " .. table.concat(parts, ", "))
end

function Debug.Print(label, ...)
	WriteDebug(true, label, ...)
end

function Debug.Chat(label, ...)
	WriteDebug(false, label, ...)
end

function Debug.ClearLog()
	BullyTGDDB.debugLog = {}
	Data.MarkAccountWritten()
	Display.Print("Saved debug lines deleted")
	ns.Notify("debug")
end

function Debug.GetLineCount()
	return #BullyTGDDB.debugLog
end

ns.RegisterCallback(function(what)
	if (what == "options") then
		Debug.Sync()
	end
end)
