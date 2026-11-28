local allowed, writes, mockmt = ...

local CLASS_COLORS = {
	WARRIOR = "C69B6D",
	PALADIN = "F48CBA",
	HUNTER = "AAD372",
	ROGUE = "FFF468",
	PRIEST = "FFFFFF",
	SHAMAN = "0070DD",
	MAGE = "3FC7EB",
	WARLOCK = "8788EE",
	DRUID = "FF7C0A"
}

local world = {
	start = os.time(),
	clock = 1000,
	interface = 16001,
	timers = {},
	frames = {},
	printed = {},
	popups = {},
	sent = {},
	prefixes = {},
	secrets = {},
	invalidEvents = {},
	metadata = {},
	absent = {},
	owned = allowed,
	classColors = CLASS_COLORS
}

for name in pairs(allowed) do
	world.absent[name] = true
end

local function NewMock(name)
	return setmetatable({__mockname = name}, mockmt)
end

mockmt.__index = function(self, key)
	local mock = NewMock(tostring(rawget(self, "__mockname")) .. "." .. tostring(key))
	rawset(self, key, mock)
	return mock
end
mockmt.__call = function(self)
	return NewMock(tostring(rawget(self, "__mockname")) .. "()")
end
mockmt.__concat = function(a, b)
	return tostring(a) .. tostring(b)
end
mockmt.__tostring = function(self)
	return "<mock " .. tostring(rawget(self, "__mockname")) .. ">"
end
for _, event in ipairs({"__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm", "__len"}) do
	mockmt[event] = function()
		return 0
	end
end

local real = {}
for _, name in ipairs({"pairs", "ipairs", "next", "type", "tostring", "tonumber", "select", "unpack", "pcall", "xpcall", "error", "assert", "rawget", "rawset", "rawequal", "setmetatable", "getmetatable", "setfenv", "getfenv", "loadstring", "string", "table", "math"}) do
	real[name] = _G[name]
end

real.format = string.format
real.strlower = string.lower
real.strupper = string.upper
real.tinsert = table.insert
real.tremove = table.remove
real.wipe = function(list)
	for key in pairs(list) do
		list[key] = nil
	end

	return list
end

real.strtrim = function(text)
	return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

real.strsplit = function(separator, text, limit)
	local pattern = "[" .. (separator:gsub("%p", "%%%0")) .. "]"
	local parts = {}
	local start = 1
	while (true) do
		if (limit ~= nil and #parts == limit - 1) then
			parts[#parts + 1] = text:sub(start)
			break
		end

		local first = text:find(pattern, start)
		if (first == nil) then
			parts[#parts + 1] = text:sub(start)
			break
		end

		parts[#parts + 1] = text:sub(start, first - 1)
		start = first + 1
	end

	return unpack(parts)
end

real.time = function()
	return world.start + math.floor(world.clock - 1000)
end
real.date = os.date
real.GetTime = function()
	return world.clock
end

function world.Advance(seconds)
	local target = world.clock + seconds
	while (true) do
		local best
		for i, timer in ipairs(world.timers) do
			if (timer.due <= target and (best == nil or timer.due < world.timers[best].due)) then
				best = i
			end
		end

		if (best == nil) then
			break
		end

		local timer = table.remove(world.timers, best)
		world.clock = math.max(world.clock, timer.due)
		timer.callback()
	end

	world.clock = target
end

function world.Unset(name)
	rawset(world.G, name, nil)
	world.absent[name] = true
end

real.C_Timer = {
	After = function(seconds, callback)
		table.insert(world.timers, {due = world.clock + seconds, callback = callback})
	end
}

real.print = function(...)
	local parts = {}
	for i = 1, select("#", ...) do
		parts[i] = tostring((select(i, ...)))
	end

	table.insert(world.printed, table.concat(parts, " "))
end

real.C_ChatInfo = {
	RegisterAddonMessagePrefix = function(prefix)
		table.insert(world.prefixes, prefix)
		return true
	end,
	SendAddonMessage = function(prefix, message, channel, target)
		table.insert(world.sent, {prefix, message, channel, target})
	end
}

real.CreateFrame = function(kind, name)
	local frame = NewMock("frame:" .. tostring(name or kind))
	frame.frameName = name
	frame.shown = true
	frame.scripts = {}
	frame.events = {}
	function frame:Show()
		self.shown = true
	end

	function frame:Hide()
		self.shown = false
	end

	function frame:SetShown(shown)
		self.shown = shown and true or false
	end

	function frame:IsShown()
		return self.shown
	end

	function frame:SetScript(script, handler)
		self.scripts[script] = handler
	end

	function frame:GetScript(script)
		return self.scripts[script]
	end

	function frame:RegisterEvent(event)
		self.events[event] = true
	end

	function frame:UnregisterEvent(event)
		self.events[event] = nil
	end

	function frame:IsEventRegistered(event)
		return self.events[event] == true
	end

	table.insert(world.frames, frame)
	return frame
end

real.C_AddOns = {
	GetAddOnMetadata = function(addon, field)
		local fields = world.metadata[addon]
		return fields and fields[field]
	end
}

real.C_EventUtils = {
	IsEventValid = function(event)
		return not world.invalidEvents[event]
	end
}

real.GetBuildInfo = function()
	return "1.60.1", "70790", "Nov 1 2026", world.interface
end

real.issecretvalue = function(value)
	return world.secrets[value] == true
end

real.geterrorhandler = function()
	return function(message)
		error(message, 0)
	end
end

real.UISpecialFrames = {}
real.SlashCmdList = {}
real.ChatTypeInfo = {RAID_WARNING = {r = 1, g = 0.28, b = 0}}
real.RaidWarningFrame = {}
real.RaidNotice_AddMessage = function(_, text)
	table.insert(world.popups, text)
end

real.RAID_CLASS_COLORS = {}
for class in pairs(CLASS_COLORS) do
	real.RAID_CLASS_COLORS[class] = {r = 1, g = 1, b = 1}
end

real.GetClassColor = function(class)
	local hex = CLASS_COLORS[class]
	if (hex == nil) then
		return 1, 1, 1, "FFFFFFFF"
	end

	return 1, 1, 1, "FF" .. hex
end

real.__world = world

local G = {}
world.G = G
setmetatable(G, {
	__index = function(self, key)
		if (world.absent[key]) then
			return nil
		end

		local value = real[key]
		if (value ~= nil) then
			return value
		end

		local mock = NewMock(tostring(key))
		rawset(self, key, mock)
		return mock
	end,
	__newindex = function(self, key, value)
		if (not allowed[key]) then
			writes[#writes + 1] = key
		end

		if (value == nil) then
			world.absent[key] = true
		else
			world.absent[key] = nil
			rawset(self, key, value)
		end
	end
})
rawset(G, "_G", G)

return G
