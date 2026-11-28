local VICTIM = "Player-1-0000TINK"

local DEFAULTS = {report = true, popup = true, instance = false, minimap = false, debug = false}

local TOGGLES = {
	{"report", true, "Now no longer reporting gnome kills", "Now reporting gnome kills"},
	{"popup", true, "Now no longer showing popups", "Now showing popups"},
	{"instance", false, "Now showing popups in instances", "Now no longer showing popups in instances"},
	{"minimap", false, "Now showing the minimap button", "Now hiding the minimap button"}
}

local KEYS = {"report", "popup", "instance", "minimap", "debug"}

local function LoadWith(withSettings)
	if (not withSettings) then
		WithoutSettings()
	end

	Load()
	Clear()
end

Test("a fresh install has the default options", function()
	Load()
	Eq(BullyTGDDB.options, DEFAULTS)
	Eq(Printed(), {})
end)

Test("options missing from saved data fall back to their defaults", function()
	Load({options = {report = false, popup = false}})
	Eq(BullyTGDDB.options, {report = false, popup = false, instance = false, minimap = false, debug = false})
end)

Test("the slash command has its three names", function()
	Load()
	Eq(SLASH_BULLYTGD1, "/tgd")
	Eq(SLASH_BULLYTGD2, "/bullytgd")
	Eq(SLASH_BULLYTGD3, "/totalgnomedeath")
end)

Test("the slash command waits for the addon to load", function()
	Boot()
	Slash("opt report")
	Eq(Printed(), {"[TGD] Still loading, try again in a moment"})
	Fire("ADDON_LOADED", "SomeOtherAddon")
	Slash("opt report")
	Eq(#Printed(), 2)
	Eq(BullyTGDDB, nil)
end)

for _, withSettings in ipairs({true, false}) do
	local where = withSettings and " with the settings panel" or " without the settings panel"

	for _, toggle in ipairs(TOGGLES) do
		local key, default, firstText, secondText = toggle[1], toggle[2], toggle[3], toggle[4]

		Test("/tgd opt " .. key .. " toggles it and says so" .. where, function()
			LoadWith(withSettings)
			Slash("opt " .. key)
			Eq(BullyTGDDB.options[key], not default)
			Eq(Printed(), {"[TGD] " .. firstText})
			Clear()
			Slash("opt " .. key)
			Eq(BullyTGDDB.options[key], default)
			Eq(Printed(), {"[TGD] " .. secondText})
		end)
	end

	for _, key in ipairs(KEYS) do
		Test("changing " .. key .. " notifies once" .. where, function()
			LoadWith(withSettings)
			Eq(NotifiedCount("options"), 0)
			Slash("opt " .. key)
			Eq(NotifiedCount("options"), 1)
			Slash("opt " .. key)
			Eq(NotifiedCount("options"), 2)
		end)
	end

	Test("/tgd debug notifies once" .. where, function()
		LoadWith(withSettings)
		Slash("debug")
		Eq(NotifiedCount("options"), 1)
		Eq(BullyTGDDB.options.debug, true)
	end)
end

Test("a changed option marks the account data as written", function()
	Load({version = 3, lastWrite = 1})
	Slash("opt report")
	Eq(BullyTGDDB.lastWrite > 1, true)
end)

Test("the parent hint appears for instance while popups are off", function()
	Load({options = {popup = false}})
	Clear()
	Slash("opt instance")
	Eq(Printed(), {
		"[TGD] Now showing popups in instances",
		"[TGD] This only counts while Show popups is on, see /tgd opt popup"
	})
end)

Test("the parent hint stays away while popups are on", function()
	Load()
	Clear()
	Slash("opt instance")
	Eq(#Printed(), 1)
end)

Test("commands ignore case and extra spaces", function()
	Load()
	Slash("  OPT    Report ")
	Eq(BullyTGDDB.options.report, false)
end)

Test("/tgd debug turns debug on and off", function()
	Load()
	Clear()
	Slash("debug")
	Eq(BullyTGDDB.options.debug, true)
	Has(Printed(), "[TGD] Debug on, listening for kills through the PARTY_KILL event.")
	Has(BullyTGDDB.debugLog, "debug on: Bully-Realm")
	Clear()
	Slash("debug")
	Eq(BullyTGDDB.options.debug, false)
	Eq(Printed(), {"[TGD] Debug off"})
	Has(BullyTGDDB.debugLog, "debug off")
end)

Test("/tgd opt debug turns debug on and off the same way", function()
	Load()
	Clear()
	Slash("opt debug")
	Eq(BullyTGDDB.options.debug, true)
	Has(Printed(), "[TGD] Debug on, listening for kills through the PARTY_KILL event.")
	Clear()
	Slash("opt debug")
	Eq(BullyTGDDB.options.debug, false)
	Eq(Printed(), {"[TGD] Debug off"})
end)

Test("debug that was on at the last logout starts on again", function()
	Load({options = {debug = true}})
	Has(Printed(), "[TGD] Debug on, listening for kills through the PARTY_KILL event.")
	Eq(#BullyTGDDB.debugLog, 1)
end)

Test("debug saves player kills and only prints mob kills", function()
	Load({options = {debug = true}})
	Gnome(VICTIM, "Tinky", "MAGE")
	Clear()
	Kill("Creature-0-1-2-3-4-5")
	local lines = Printed()
	Has(lines, "debug PARTY_KILL:")
	Has(lines, "debug skipped: not a player")
	local saved = #BullyTGDDB.debugLog
	Eq(saved, 1)
	Kill(VICTIM)
	Has(BullyTGDDB.debugLog, "PARTY_KILL: " .. PLAYER_GUID .. ", " .. VICTIM)
	Has(BullyTGDDB.debugLog, "counted: total 1")
end)

Test("/tgd debug clear deletes the saved lines", function()
	Load({options = {debug = true}})
	Eq(#BullyTGDDB.debugLog, 1)
	Clear()
	Slash("debug clear")
	Eq(BullyTGDDB.debugLog, {})
	Eq(Printed(), {"[TGD] Saved debug lines deleted"})
end)

Test("the debug log keeps its newest 300 lines", function()
	local log = {}
	for i = 1, 305 do
		log[i] = "old line " .. i
	end

	Load({options = {debug = true}, debugLog = log})
	Eq(#BullyTGDDB.debugLog, 300)
	Eq(BullyTGDDB.debugLog[1], "old line 7")
	Has({BullyTGDDB.debugLog[300]}, "debug on:")
end)

Test("the settings panel registers one checkbox per option under the Bully category", function()
	Load()
	Eq(#Settings.settings, 5)
	for i, key in ipairs(KEYS) do
		Eq(Settings.settings[i].key, key)
		Is(Settings.settings[i].owner, BullyTGDDB.options)
		Eq(Settings.settings[i].default, DEFAULTS[key])
		Eq(Settings.settings[i]:GetValue(), DEFAULTS[key])
	end

	Eq(#Settings.checkboxes, 5)
	Eq(Settings.categories[1].name, "Bully")
	Is(BullySettingsCategory, Settings.categories[1])
	Eq(Settings.categories[2].name, "BullyTGD")
	Is(Settings.categories[2].parent, Settings.categories[1])
	Is(Settings.registered[1], Settings.categories[1])
	Is(Settings.registered[2], Settings.categories[2])
	Eq(#Settings.registered, 2)
end)

Test("the settings panel reuses a Bully category another addon registered", function()
	Boot()
	BullySettingsCategory = Settings.RegisterVerticalLayoutCategory("Bully")
	Fire("ADDON_LOADED", "BullyTGD")
	Eq(#Settings.categories, 2)
	Is(Settings.categories[2].parent, BullySettingsCategory)
end)

Test("the instance checkbox follows the popup checkbox", function()
	Load()
	local checkbox = CheckboxFor("instance")
	Is(checkbox.parent, CheckboxFor("popup"))
	Eq(checkbox.condition(), true)
	SettingFor("popup"):SetValue(false)
	Eq(checkbox.condition(), false)
	Eq(CheckboxFor("popup").parent, nil)
end)

Test("clicking a checkbox changes the option and notifies once", function()
	Load()
	SettingFor("report"):SetValue(false)
	Eq(BullyTGDDB.options.report, false)
	Eq(NotifiedCount("options"), 1)
	Clear()
	Slash("opt report")
	Eq(BullyTGDDB.options.report, true)
	Eq(SettingFor("report"):GetValue(), true)
	Eq(NotifiedCount("options"), 2)
end)

Test("clicking the debug checkbox turns debug on", function()
	Load()
	Clear()
	SettingFor("debug"):SetValue(true)
	Has(Printed(), "[TGD] Debug on")
	Eq(NotifiedCount("options"), 1)
end)

Test("the Open button on the Bully page opens the BullyTGD page", function()
	Load()
	Eq(#Settings.buttons, 1)
	Is(Settings.buttons[1].category, BullySettingsCategory)
	Eq(Settings.buttons[1].initializer.label, "BullyTGD")
	Eq(Settings.buttons[1].initializer.buttonText, "Open")
	Settings.buttons[1].initializer.onClick()
	Eq(Settings.opened, {CategoryID("BullyTGD")})
end)

Test("/tgd options opens the settings panel", function()
	Load()
	Slash("options")
	Eq(Settings.opened, {CategoryID("BullyTGD")})
end)

Test("the addon compartment right-click opens the settings panel", function()
	Load()
	BullyTGD_OnAddonCompartmentClick(nil, "RightButton")
	Eq(Settings.opened, {CategoryID("BullyTGD")})
end)

Test("/tgd options without the settings panel points at /tgd opt", function()
	WithoutSettings()
	Load()
	Clear()
	Slash("options")
	Eq(Printed(), {"[TGD] The settings panel isn't available, use /tgd opt instead"})
end)

Test("the minimap option creates the button once and shows or hides it", function()
	Load()
	Eq(FrameNamed("BullyTGDMinimapButton"), nil)
	Slash("opt minimap")
	local button = FrameNamed("BullyTGDMinimapButton")
	Eq(button ~= nil, true)
	Eq(button.shown, true)
	Slash("opt minimap")
	Eq(button.shown, false)
	Slash("opt minimap")
	Eq(button.shown, true)
	Is(FrameNamed("BullyTGDMinimapButton"), button)
	Advance(1)
end)

Test("the minimap button is there at login when the option was left on", function()
	Load({options = {minimap = true}})
	Eq(FrameNamed("BullyTGDMinimapButton").shown, true)
end)

Test("right-clicking the minimap button opens the settings panel", function()
	Load({options = {minimap = true}})
	local button = FrameNamed("BullyTGDMinimapButton")
	button.scripts.OnClick(button, "RightButton")
	Eq(Settings.opened, {CategoryID("BullyTGD")})
end)

Test("/tgd help lists every option with its state", function()
	Load()
	Clear()
	Slash("help")
	local lines = Printed()
	Has(lines, "[TGD] BullyTGD v" .. C_AddOns.GetAddOnMetadata("BullyTGD", "Version"))
	Has(lines, "You haven't killed any gnomes yet!")
	Has(lines, "Current rank: Novice Gnome Killer")
	Has(lines, "Next rank at 10 kills")
	Has(lines, "    /tgd opt report [On] - Toggle kill messages")
	Has(lines, "    /tgd opt popup [On] - Toggle popup messages everywhere")
	Has(lines, "        /tgd opt instance [Off] - Toggle popup messages in instances")
	Has(lines, "    /tgd opt minimap [Off] - Toggle the minimap button")
	Has(lines, "    /tgd debug [Off] - ")
	Lacks(lines, "/tgd opt debug")
	Lacks(lines, "/tgd migrate")
end)

Test("an unknown command shows the help", function()
	Load()
	Clear()
	Slash("nonsense")
	Has(Printed(), "Usage:")
end)

Test("/tgd help shows the current rank and kills", function()
	Load(nil, {version = 3, kills = 10000, log = {}})
	Clear()
	Slash("help")
	local lines = Printed()
	Has(lines, "You have killed a total of 10000 gnomes")
	Has(lines, "Current rank: Sick in the head")
	Has(lines, "You have reached the highest rank")
end)

Test("/tgd help follows toggled options", function()
	Load()
	Slash("opt report")
	Clear()
	Slash("help")
	Has(Printed(), "    /tgd opt report [Off] - Toggle kill messages")
end)
