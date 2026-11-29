local world = __world
local ADDON = "BullyTGD"

PLAYER_GUID = "Player-1-0000PLAY"

local cases = {}
local notified = {}
local guild = {}
local instance = {inside = false, kind = "none"}
local people = {}
local units = {player = PLAYER_GUID}
local scores = {}
local scoreRequests = 0
local settingsEnabled = true
local regionalNames = false

local function Strip(text)
	return (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function Copy(list, raw)
	local copy = {}
	for i, item in ipairs(list) do
		copy[i] = raw and item or Strip(item)
	end

	return copy
end

local function Dump(value)
	if (type(value) == "string") then
		return string.format("%q", value)
	end

	if (type(value) ~= "table") then
		return tostring(value)
	end

	local parts = {}
	for i, item in ipairs(value) do
		parts[i] = Dump(item)
	end

	local keys = {}
	for key in pairs(value) do
		if (type(key) ~= "number" or key < 1 or key > #value or key % 1 ~= 0) then
			table.insert(keys, key)
		end
	end

	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	for _, key in ipairs(keys) do
		table.insert(parts, tostring(key) .. " = " .. Dump(value[key]))
	end

	return "{" .. table.concat(parts, ", ") .. "}"
end

local function Same(a, b)
	if (type(a) ~= "table" or type(b) ~= "table") then
		return a == b
	end

	for key, value in pairs(a) do
		if (not Same(value, b[key])) then
			return false
		end
	end

	for key in pairs(b) do
		if (a[key] == nil) then
			return false
		end
	end

	return true
end

function Eq(actual, expected, message)
	if (not Same(actual, expected)) then
		error((message or "unexpected value") .. ": expected " .. Dump(expected) .. ", got " .. Dump(actual), 2)
	end
end

function Is(actual, expected, message)
	if (actual ~= expected) then
		error((message or "not the same value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
	end
end

function Find(lines, text)
	for i, line in ipairs(lines) do
		if (tostring(line):find(text, 1, true) ~= nil) then
			return i
		end
	end

	return nil
end

function CountOf(lines, text)
	local count = 0
	for _, line in ipairs(lines) do
		if (tostring(line):find(text, 1, true) ~= nil) then
			count = count + 1
		end
	end

	return count
end

function Has(lines, text, message)
	if (Find(lines, text) == nil) then
		error((message or "missing line") .. ": " .. Dump(text) .. " is not in " .. Dump(lines), 2)
	end
end

function Lacks(lines, text, message)
	if (Find(lines, text) ~= nil) then
		error((message or "unexpected line") .. ": " .. Dump(text) .. " is in " .. Dump(lines), 2)
	end
end

function Test(name, run)
	for _, case in ipairs(cases) do
		assert(case.name ~= name, "duplicate test name " .. name)
	end

	table.insert(cases, {name = name, run = run})
end

function CaseNames()
	local names = {}
	for i, case in ipairs(cases) do
		names[i] = case.name
	end

	return names
end

function RunCase(name)
	for _, case in ipairs(cases) do
		if (case.name == name) then
			case.run()
			return
		end
	end

	error("no test named " .. name, 0)
end

function Secret()
	local value = {}
	world.secrets[value] = true
	return value
end

function Tint(class)
	return "FF" .. world.classColors[class]
end

function Colored(class, text)
	return "|c" .. Tint(class) .. text .. "|r"
end

function Printed(raw)
	return Copy(world.printed, raw)
end

function Popups(raw)
	return Copy(world.popups, raw)
end

function Sent()
	local list = {}
	for i, message in ipairs(world.sent) do
		list[i] = {message[1], message[2], message[3], message[4]}
	end

	return list
end

function Prefixes()
	return Copy(world.prefixes, true)
end

function Clear()
	world.printed = {}
	world.popups = {}
	world.sent = {}
end

function Notified()
	return Copy(notified, true)
end

function NotifiedCount(what)
	return CountOf(notified, what)
end

function Advance(seconds)
	world.Advance(seconds)
end

function Client(interface, partyKillEvent)
	world.interface = interface
	world.invalidEvents["PARTY_KILL"] = not partyKillEvent
end

function SetGuild(name, realm)
	guild.name = name
	guild.realm = realm
end

function RegionalNames()
	regionalNames = true
end

function SetInstance(inside, kind)
	instance.inside = inside
	instance.kind = kind or "party"
end

function WithoutSettings()
	settingsEnabled = false
end

function Unset(name)
	world.Unset(name)
end

function Player(guid, name, class, level, race)
	people[guid] = {name = name, class = class, level = level or 0, race = race or "Human", visible = true}
end

function Gnome(guid, name, class, level)
	Player(guid, name, class, level, "Gnome")
end

function Hide(guid)
	people[guid].visible = false
end

function Dead(guid)
	people[guid].dead = true
end

function Revive(guid)
	people[guid].dead = false
end

function Surname(guid, surname)
	people[guid].surname = surname
end

function Friendly(guid)
	people[guid].friendly = true
end

function Masked(guid)
	people[guid].masked = true
end

function Score(name, race, class)
	table.insert(scores, {name = name, race = race, class = class})
end

function ScoreRequests()
	return scoreRequests
end

function FrameNamed(name)
	for _, frame in ipairs(world.frames) do
		if (frame.frameName == name) then
			return frame
		end
	end

	return nil
end

function ClickAll(prefix)
	local clicked = 0
	for _, frame in ipairs(world.frames) do
		local onClick = frame.scripts.OnClick
		if (onClick ~= nil and frame.frameName ~= nil and frame.frameName:sub(1, #prefix) == prefix) then
			onClick(frame, "LeftButton")
			clicked = clicked + 1
		end
	end

	return clicked
end

function Unit(token, guid)
	units[token] = guid
end

function Fire(event, ...)
	local count = 0
	for _, frame in ipairs(world.frames) do
		if (frame.events[event] and frame.scripts.OnEvent ~= nil) then
			count = count + 1
			frame.scripts.OnEvent(frame, event, ...)
		end
	end

	assert(count > 0, "no frame listens to " .. event)
end

function Listening(event)
	for _, frame in ipairs(world.frames) do
		if (frame.events[event] and frame.scripts.OnEvent ~= nil) then
			return true
		end
	end

	return false
end

function Target(guid)
	units["target"] = guid
	Fire("PLAYER_TARGET_CHANGED")
end

function Kill(victim, killer)
	killer = killer or PLAYER_GUID
	if (Listening("PARTY_KILL")) then
		Fire("PARTY_KILL", killer, victim)
		return
	end

	CombatLogGetCurrentEventInfo = function()
		return 0, "PARTY_KILL", false, killer, "", 0, 0, victim
	end
	Fire("COMBAT_LOG_EVENT_UNFILTERED")
end

function Slash(text)
	assert(SlashCmdList["BULLYTGD"] ~= nil, "the slash command is not registered")
	SlashCmdList["BULLYTGD"](text)
end

function MigrationNotes()
	local notes = {}
	for i, entry in ipairs(BullyTGDDB.migrationLog) do
		notes[i] = entry[2]
	end

	return notes
end

local function InstallSettings()
	if (not settingsEnabled) then
		world.Unset("Settings")
		world.Unset("CreateSettingsButtonInitializer")
		return
	end

	local fake = {categories = {}, registered = {}, settings = {}, checkboxes = {}, buttons = {}, opened = {}}

	local function NewCategory(name, parent)
		local category = {name = name, parent = parent, id = #fake.categories + 1}
		function category:GetID()
			return self.id
		end

		table.insert(fake.categories, category)
		return category, {}
	end

	function fake.RegisterVerticalLayoutCategory(name)
		return NewCategory(name)
	end

	function fake.RegisterVerticalLayoutSubcategory(parent, name)
		return NewCategory(name, parent)
	end

	function fake.RegisterAddOnCategory(category)
		table.insert(fake.registered, category)
	end

	function fake.RegisterAddOnSetting(category, variable, key, owner, valueType, label, default)
		local setting = {category = category, variable = variable, key = key, owner = owner, valueType = valueType, label = label, default = default}
		function setting:GetValue()
			return self.owner[self.key]
		end

		function setting:SetValueChangedCallback(callback)
			self.callback = callback
		end

		function setting:SetValue(value)
			self.owner[self.key] = value
			if (self.callback ~= nil) then
				self.callback(self, value)
			end
		end

		table.insert(fake.settings, setting)
		return setting
	end

	function fake.CreateCheckbox(category, setting, tooltip)
		local initializer = {category = category, setting = setting, tooltip = tooltip}
		function initializer:SetParentInitializer(parent, condition)
			self.parent = parent
			self.condition = condition
		end

		table.insert(fake.checkboxes, initializer)
		return initializer
	end

	function fake.RegisterInitializer(category, initializer)
		table.insert(fake.buttons, {category = category, initializer = initializer})
	end

	function fake.OpenToCategory(id)
		table.insert(fake.opened, id)
	end

	Settings = fake
	CreateSettingsButtonInitializer = function(label, buttonText, onClick, tooltip)
		return {label = label, buttonText = buttonText, onClick = onClick, tooltip = tooltip}
	end
end

function SettingFor(key)
	for _, setting in ipairs(Settings.settings) do
		if (setting.key == key) then
			return setting
		end
	end

	error("no setting registered for " .. key, 2)
end

function CheckboxFor(key)
	for _, checkbox in ipairs(Settings.checkboxes) do
		if (checkbox.setting.key == key) then
			return checkbox
		end
	end

	error("no checkbox registered for " .. key, 2)
end

function CategoryID(name)
	for _, category in ipairs(Settings.categories) do
		if (category.name == name) then
			return category.id
		end
	end

	error("no category named " .. name, 2)
end

GetPlayerInfoByGUID = function(guid)
	local person = people[guid]
	if (person == nil or not person.visible) then
		return
	end

	return person.class, person.class, person.race, person.race, 2, person.name, "Realm"
end

UnitTokenFromGUID = function()
	return nil
end

local function PersonOf(unit)
	return people[units[unit]]
end

UnitGUID = function(unit)
	local person = PersonOf(unit)
	if (person ~= nil and person.masked) then
		return Secret()
	end

	return units[unit]
end

UnitName = function(unit)
	if (unit == "player") then
		return "Bully"
	end

	local person = PersonOf(unit)
	if (person == nil) then
		return nil
	end

	return person.name, person.surname
end

UnitClass = function(unit)
	if (unit == "player") then
		return "Paladin", "PALADIN", 2
	end

	local person = PersonOf(unit)
	if (person == nil) then
		return
	end

	if (person.masked) then
		return Secret(), Secret(), Secret()
	end

	return person.class, person.class, 1
end

UnitRace = function(unit)
	local person = PersonOf(unit)
	if (person == nil) then
		return
	end

	if (person.masked) then
		return Secret(), Secret()
	end

	return person.race, person.race
end

UnitLevel = function(unit)
	if (unit == "player") then
		return 60
	end

	local person = PersonOf(unit)
	return person and person.level or 0
end

UnitExists = function(unit)
	return units[unit] ~= nil
end

UnitIsPlayer = function(unit)
	return PersonOf(unit) ~= nil
end

UnitIsDead = function(unit)
	local person = PersonOf(unit)
	return person ~= nil and person.dead == true
end

UnitIsEnemy = function(_, unit)
	local person = PersonOf(unit)
	return person ~= nil and not person.friendly and units[unit] ~= PLAYER_GUID
end

GetNumBattlefieldScores = function()
	return #scores
end

GetBattlefieldScore = function(index)
	local row = scores[index]
	if (row == nil) then
		return
	end

	return row.name, Secret(), Secret(), Secret(), Secret(), 1, row.race, row.class, row.class
end

RequestBattlefieldScoreData = function()
	scoreRequests = scoreRequests + 1
end

C_CreatureInfo = {
	GetRaceInfo = function(raceID)
		if (raceID == 7) then
			return {raceName = "Gnome", clientFileString = "Gnome", raceID = 7}
		end
	end
}

RegionalUniqueNamesEnabled = function()
	return regionalNames
end

GetRealmName = function()
	return regionalNames and "" or "Realm"
end

GetNormalizedRealmName = function()
	return regionalNames and "" or "Home"
end

IsInGuild = function()
	return guild.name ~= nil
end

GetGuildInfo = function()
	return guild.name, "Rank", 1, guild.realm
end

IsInInstance = function()
	return instance.inside, instance.kind
end

Player(PLAYER_GUID, "Bully", "PALADIN", 60)

function Boot()
	for name in pairs(world.owned) do
		world.Unset(name)
	end

	world.frames = {}
	SlashCmdList["BULLYTGD"] = nil
	notified = {}
	InstallSettings()
	local ns = {}
	for _, item in ipairs(__toc) do
		local chunk, err = loadstring(item.source, "@" .. item.name)
		if (not chunk) then
			error(err, 0)
		end

		setfenv(chunk, _G)
		chunk(ADDON, ns)
	end

	ns.RegisterCallback(function(what)
		table.insert(notified, what)
	end)
end

function Load(account, character)
	Boot()
	if (account ~= nil) then
		BullyTGDDB = account
	end

	if (character ~= nil) then
		BullyTGDCharDB = character
	end

	Fire("ADDON_LOADED", ADDON)
end
