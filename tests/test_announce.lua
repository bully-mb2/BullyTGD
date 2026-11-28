local VICTIM = "Player-1-0000TINK"
local RANK_UP = "[TGD] Rank up! Congratulations Upstart Gnome Destroyer"

local function Scenario(options, kills, firstKill)
	local log = {}
	if (not firstKill) then
		log[1] = {50, PLAYER_GUID, VICTIM, 60}
	end

	Load({options = options}, {version = 3, kills = kills, log = log})
	Gnome(VICTIM, "Tinky", "MAGE")
	Clear()
	Kill(VICTIM)
	return Printed(), Popups()
end

local COMBINATIONS = {
	{report = true, popup = true},
	{report = true, popup = false},
	{report = false, popup = true},
	{report = false, popup = false}
}

for _, options in ipairs(COMBINATIONS) do
	local label = "report " .. tostring(options.report) .. ", popup " .. tostring(options.popup)

	Test("a kill with " .. label, function()
		local lines, popups = Scenario(options, 5)
		Eq(#lines, options.report and 1 or 0)
		Eq(#popups, options.popup and 1 or 0)
		if (options.report) then
			Has(lines, "Bully killed Tinky (total: 6)")
		end

		if (options.popup) then
			Has(popups, "[TGD] ")
			Has(popups, "Bully killed Tinky (total: 6)")
		end
	end)

	Test("a rank-up with " .. label, function()
		local lines, popups = Scenario(options, 9)
		Eq(#lines, options.report and 3 or 0)
		Eq(#popups, options.popup and 2 or 0)
		if (options.report) then
			Eq(lines[2], RANK_UP)
			Eq(lines[3], "[TGD] Next rank at 50 kills")
		end

		if (options.popup) then
			Eq(popups[2], RANK_UP)
		end
	end)

	Test("a first kill with " .. label, function()
		local lines, popups = Scenario(options, 5, true)
		Eq(#lines, options.report and 2 or 0)
		Eq(#popups, options.popup and 1 or 0)
		if (options.report) then
			Eq(lines[2], "[TGD] First time kill!")
		end
	end)
end

Test("the report option only silences chat, not the rank-up popup", function()
	local lines, popups = Scenario({report = false, popup = true}, 9, true)
	Eq(lines, {})
	Eq(#popups, 2)
	Eq(popups[2], RANK_UP)
end)

Test("popups are held back in an instance", function()
	SetInstance(true, "party")
	local lines, popups = Scenario({report = true, popup = true, instance = false}, 9)
	Eq(#lines, 3)
	Eq(popups, {})
end)

Test("the instance option shows popups in an instance", function()
	SetInstance(true, "raid")
	local _, popups = Scenario({report = true, popup = true, instance = true}, 9)
	Eq(#popups, 2)
end)

Test("the instance option does nothing while popups are off", function()
	SetInstance(true, "party")
	local lines, popups = Scenario({report = true, popup = false, instance = true}, 9)
	Eq(#lines, 3)
	Eq(popups, {})
end)

Test("outside an instance the instance option makes no difference", function()
	local _, popups = Scenario({popup = true, instance = false}, 5)
	Eq(#popups, 1)
	_, popups = Scenario({popup = true, instance = true}, 5)
	Eq(#popups, 1)
end)

Test("a secret instance state counts as being in an instance", function()
	SetInstance(Secret(), "party")
	local _, popups = Scenario({popup = true, instance = false}, 5)
	Eq(popups, {})
	_, popups = Scenario({popup = true, instance = true}, 5)
	Eq(#popups, 1)
end)

Test("the test command prints a sample kill and shows a popup", function()
	Load(nil, {version = 3, kills = 7, log = {}})
	Clear()
	Slash("test")
	local lines = Printed()
	Eq(#lines, 1)
	Has(lines, "(test) ")
	Has(lines, "Bully killed Testgnome (60) (total: 7)")
	Eq(#Popups(), 1)
	Has(Popups(), "[TGD] (test) ")
	Eq(BullyTGDCharDB.kills, 7)
end)

Test("the test command says so when popups are off", function()
	Load({options = {popup = false}})
	Clear()
	Slash("test")
	local lines = Printed()
	Eq(#lines, 2)
	Has(lines, "Bully killed Testgnome (60) (total: 0)")
	Eq(lines[2], "[TGD] Popups are off, so no popup was shown")
	Eq(Popups(), {})
end)

Test("the test command says so when popups are off in instances", function()
	SetInstance(true, "pvp")
	Load()
	Clear()
	Slash("test")
	local lines = Printed()
	Eq(#lines, 2)
	Eq(lines[2], "[TGD] Popups are off in instances, so no popup was shown")
	Eq(Popups(), {})
end)

Test("the test command shows its popup in an instance when that is allowed", function()
	SetInstance(true, "pvp")
	Load({options = {instance = true}})
	Clear()
	Slash("test")
	Eq(#Printed(), 1)
	Eq(#Popups(), 1)
end)

Test("the test command prints even with reporting off", function()
	Load({options = {report = false}})
	Clear()
	Slash("test")
	Eq(#Printed(), 1)
	Eq(#Popups(), 1)
end)
