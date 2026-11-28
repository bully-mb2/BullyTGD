local NEWER_NOTICE = "[TGD] Your saved data is from a newer version of BullyTGD. Update the addon, this version may not read all of it"
local DROPPED = "dropped 2 scoreboard entries saved before scoreboards were per guild, a Refresh fetches them again"

local function OldAccount()
	return {
		kills = 12,
		log = {{100, false, "Player-A", 50}, {90, false, "Player-B", 49}, "junk", {"x", false, "Player-C", 1}, {101, false, nil, 1}},
		report = false,
		popup = false,
		instance = true,
		migrationConfirmation = true,
		Scoreboard = {a = {kills = 1}, b = {kills = 2}}
	}
end

local function LogLine(line)
	return line:match("%((%d+)%)$")
end

local function Levels(lines)
	local levels = {}
	for i = 2, #lines do
		levels[#levels + 1] = LogLine(lines[i])
	end

	return table.concat(levels, ",")
end

Test("a fresh install lands on the latest data version without notes", function()
	Load()
	Eq(BullyTGDDB.version, 3)
	Eq(BullyTGDCharDB.version, 3)
	Eq(BullyTGDDB.migrationLog, {})
	Eq(BullyTGDDB.Scoreboard, nil)
	Eq(BullyTGDDB.guildScoreboards, {})
	Eq(BullyTGDDB.cache, {})
	Eq(BullyTGDCharDB.kills, 0)
	Eq(BullyTGDCharDB.log, {})
	Eq(Printed(), {})
end)

Test("current data loads untouched", function()
	local account = {version = 3, options = {report = false}, cache = {G1 = {"Zed", "MAGE", "Realm"}}}
	local character = {version = 3, kills = 2, log = {{10, false, "G1", 5}, {20, false, "G1", 6}}}
	Load(account, character)
	Eq(BullyTGDDB.cache, {G1 = {"Zed", "MAGE", "Realm"}})
	Eq(BullyTGDDB.options.report, false)
	Eq(BullyTGDCharDB.kills, 2)
	Eq(#BullyTGDCharDB.log, 2)
	Eq(MigrationNotes(), {})
	Eq(Printed(), {})
end)

Test("old account data moves its options and parks its kills", function()
	Load(OldAccount())
	Eq(BullyTGDDB.version, 3)
	Eq(BullyTGDDB.options, {report = false, popup = false, instance = true, minimap = false, debug = false})
	Eq(BullyTGDDB.report, nil)
	Eq(BullyTGDDB.popup, nil)
	Eq(BullyTGDDB.instance, nil)
	Eq(BullyTGDDB.kills, nil)
	Eq(BullyTGDDB.log, nil)
	Eq(BullyTGDDB.migrationConfirmation, nil)
	Eq(BullyTGDDB.unclaimed, {kills = 12, log = {{100, false, "Player-A", 50}, {90, false, "Player-B", 49}}})
	Eq(BullyTGDCharDB.kills, 0)
	Eq(BullyTGDCharDB.version, 3)
end)

Test("old account data drops the old scoreboard and writes its notes", function()
	Load(OldAccount())
	Eq(BullyTGDDB.Scoreboard, nil)
	Eq(MigrationNotes(), {
		"account data had no version, read as v1",
		"account data v1 -> v2",
		"moved options report, popup, instance",
		"12 old kills, 2 log lines wait for /tgd migrate",
		"account data v2 -> v3",
		DROPPED
	})
end)

Test("old account kills without a log are parked too", function()
	Load({kills = 5})
	Eq(BullyTGDDB.unclaimed, {kills = 5, log = {}})
	Has(MigrationNotes(), "5 old kills, 0 log lines wait for /tgd migrate")
end)

Test("old account data without kills parks nothing", function()
	Load({popup = false})
	Eq(BullyTGDDB.unclaimed, nil)
	Eq(BullyTGDDB.options.popup, false)
end)

Test("the notice about parked kills prints at load", function()
	Load(OldAccount())
	Eq(Printed(), {"[TGD] 12 gnome kills from an older version of Total Gnome Death aren't on a character yet. Type /tgd migrate on the character they belong to"})
end)

Test("/tgd help offers migrate while kills are parked", function()
	Load(OldAccount())
	Clear()
	Slash("help")
	Has(Printed(), "    /tgd migrate - Move the 12 kills from an older version to this character")
end)

Test("/tgd migrate claims the parked kills and merges the log in time order", function()
	Load(OldAccount(), {version = 3, kills = 2, log = {{95, false, "Player-C", 50}, {100, false, "Player-D", 50}}})
	Clear()
	Slash("migrate")
	Eq(Printed(), {"[TGD] Moved 12 kills from an older version to this character. You now have 14 kills, rank Upstart Gnome Destroyer"})
	Eq(BullyTGDCharDB.kills, 14)
	Eq(BullyTGDDB.unclaimed, nil)
	local guids = {}
	for i, entry in ipairs(BullyTGDCharDB.log) do
		guids[i] = entry[3]
	end

	Eq(guids, {"Player-B", "Player-C", "Player-D", "Player-A"})
	Eq(NotifiedCount("kills"), 1)
	Eq(MigrationNotes()[7], "12 old kills, 2 log lines moved to Bully-Realm")
end)

Test("a second /tgd migrate says nothing is waiting", function()
	Load(OldAccount())
	Slash("migrate")
	Clear()
	Slash("migrate")
	Eq(Printed(), {"[TGD] No kills from an older version are waiting to be moved"})
	Eq(BullyTGDCharDB.kills, 12)
end)

Test("/tgd migrate with nothing parked says so", function()
	Load()
	Clear()
	Slash("migrate")
	Eq(Printed(), {"[TGD] No kills from an older version are waiting to be moved"})
	Eq(NotifiedCount("kills"), 0)
end)

Test("claimed kills survive a reload without being claimed again", function()
	local account = OldAccount()
	local character = {version = 3, kills = 0, log = {}}
	Load(account, character)
	Slash("migrate")
	Load(account, character)
	Eq(BullyTGDCharDB.kills, 12)
	Eq(#BullyTGDCharDB.log, 2)
	Eq(Printed()[#Printed()], "[TGD] Moved 12 kills from an older version to this character. You now have 12 kills, rank Upstart Gnome Destroyer")
end)

Test("data from before the second version drops its scoreboard with a note", function()
	Load({version = 2, Scoreboard = {a = {kills = 1}, b = {kills = 2}}, options = {}}, {version = 2, kills = 0, log = {}})
	Eq(BullyTGDDB.version, 3)
	Eq(BullyTGDCharDB.version, 3)
	Eq(BullyTGDDB.Scoreboard, nil)
	Eq(MigrationNotes(), {"account data v2 -> v3", DROPPED, "data of Bully-Realm v2 -> v3"})
	Eq(Printed(), {})
end)

Test("an empty old scoreboard gives no note about dropping it", function()
	Load({version = 2, Scoreboard = {}, options = {}}, {version = 2, kills = 0, log = {}})
	Eq(MigrationNotes(), {"account data v2 -> v3", "data of Bully-Realm v2 -> v3"})
end)

Test("unversioned character data is read as the second version", function()
	Load(nil, {kills = 3, log = {{10, false, "G1", 5}}})
	Eq(BullyTGDCharDB.version, 3)
	Eq(BullyTGDCharDB.kills, 3)
	Eq(MigrationNotes(), {"data of Bully-Realm had no version, read as v2", "data of Bully-Realm v2 -> v3"})
end)

Test("data from a newer version is left alone and flagged", function()
	local account = {version = 9, Scoreboard = {x = {kills = 3}}, options = {}}
	local character = {version = 9, kills = 4, log = {{10, false, "G1", 5}}}
	Load(account, character)
	Eq(BullyTGDDB.version, 9)
	Eq(BullyTGDCharDB.version, 9)
	Eq(BullyTGDDB.Scoreboard, {x = {kills = 3}})
	Eq(MigrationNotes(), {})
	Eq(Printed(), {NEWER_NOTICE})
	Eq(type(BullyTGDDB.guildScoreboards), "table")
end)

Test("newer character data alone prints the notice too", function()
	Load(nil, {version = 4, kills = 1, log = {}})
	Eq(Printed(), {NEWER_NOTICE})
	Eq(BullyTGDCharDB.version, 4)
	Eq(BullyTGDDB.version, 3)
end)

Test("newer data still counts kills", function()
	Load({version = 9, options = {}}, {version = 9, kills = 4, log = {}})
	Gnome("Player-1-0000TINK", "Tinky", "MAGE")
	Kill("Player-1-0000TINK")
	Eq(BullyTGDCharDB.kills, 5)
end)

Test("malformed character log lines are dropped at load with a note", function()
	local character = {version = 3, kills = 4, log = {
		{100, false, "G1", 11}, {"x", false, "G2", 1}, {101, false, nil, 1}, "junk", {102, false, "G3", 33}
	}}
	Load(nil, character)
	Eq(#BullyTGDCharDB.log, 2)
	Eq(BullyTGDCharDB.log[1][3], "G1")
	Eq(BullyTGDCharDB.log[2][3], "G3")
	Eq(BullyTGDCharDB.kills, 4)
	Eq(MigrationNotes(), {"dropped 3 malformed log lines from Bully-Realm"})
end)

Test("/tgd top and /tgd log still work after malformed lines were dropped", function()
	Load(nil, {version = 3, kills = 4, log = {
		{100, false, "G1", 11}, {"x", false, "G2", 1}, {101, false, nil, 1}, "junk", {102, false, "G3", 33}
	}})
	Clear()
	Slash("top")
	Eq(Printed(), {"[TGD] Top 2 Gnomes killed", "1: Unknown killed once", "2: Unknown killed once"})
	Clear()
	Slash("log")
	local lines = Printed()
	Eq(lines[1], "[TGD] Last 2 entries")
	Eq(lines[2], "[" .. date("%d/%m/%y %H:%M:%S", 102) .. "] Unknown killed Unknown (33)")
	Eq(lines[3], "[" .. date("%d/%m/%y %H:%M:%S", 100) .. "] Unknown killed Unknown (11)")
end)

Test("debug on at load writes the migration notes to the debug log", function()
	local account = OldAccount()
	account.options = {debug = true}
	Load(account)
	Has(BullyTGDDB.debugLog, "data: account data v1 -> v2")
	Has(BullyTGDDB.debugLog, "data: " .. DROPPED)
end)

Test("/tgd top and /tgd log say so with no kills", function()
	Load()
	Clear()
	Slash("top")
	Slash("log")
	Eq(Printed(), {"[TGD] No gnomes killed yet!", "[TGD] No gnomes killed yet!"})
end)

Test("/tgd top counts kills per gnome and breaks ties by name, then GUID", function()
	local cache = {
		G1 = {"Zed", "MAGE", "Realm"},
		G2 = {"Amy", "MAGE", "Realm"},
		G3 = {"Mia", "MAGE", "Realm"},
		G4 = {"Amy", "WARRIOR", "Realm"},
		G5 = {"Kay", "MAGE", "Realm"},
		G6 = {"Bob", "MAGE", "Realm"}
	}
	local log = {
		{10, false, "G1", 1}, {10, false, "G2", 1}, {10, false, "G3", 1}, {10, false, "G4", 1}, {5, false, "G5", 1},
		{20, false, "G1", 1}, {20, false, "G2", 1}, {20, false, "G3", 1}, {20, false, "G4", 1}, {20, false, "G5", 1},
		{30, false, "G6", 1}, {31, false, "G6", 1}, {32, false, "G6", 1}
	}
	Load({cache = cache}, {version = 3, kills = 13, log = log})
	Clear()
	Slash("top")
	local lines = Printed(true)
	Eq(#lines, 7)
	Has({lines[1]}, "Top 6 Gnomes killed")
	Eq(lines[2], "1: " .. Colored("MAGE", "Bob") .. " killed 3 times")
	Eq(lines[3], "2: " .. Colored("MAGE", "Amy") .. " killed 2 times")
	Eq(lines[4], "3: " .. Colored("WARRIOR", "Amy") .. " killed 2 times")
	Eq(lines[5], "4: " .. Colored("MAGE", "Kay") .. " killed 2 times")
	Eq(lines[6], "5: " .. Colored("MAGE", "Mia") .. " killed 2 times")
	Eq(lines[7], "6: " .. Colored("MAGE", "Zed") .. " killed 2 times")
end)

Test("/tgd top says killed once for a single kill", function()
	Load({cache = {G1 = {"Zed", "MAGE", "Realm"}}}, {version = 3, kills = 1, log = {{10, false, "G1", 1}}})
	Clear()
	Slash("top")
	Eq(Printed(), {"[TGD] Top 1 Gnomes killed", "1: Zed killed once"})
end)

Test("/tgd log lists the newest first and breaks time ties by later position", function()
	local log = {
		{10, false, "G1", 1}, {10, false, "G2", 2}, {30, false, "G3", 3}, {10, false, "G4", 4}, {20, false, "G5", 5}, {30, false, "G1", 6}
	}
	Load(nil, {version = 3, kills = 6, log = log})
	Clear()
	Slash("log")
	local lines = Printed()
	Eq(lines[1], "[TGD] Last 6 entries")
	Eq(Levels(lines), "6,3,5,4,2,1")
end)

Test("/tgd log shows names, classes and levels, and leaves out a missing level", function()
	local cache = {
		K1 = {"Bully", "PALADIN", "Realm"},
		G1 = {"Tinky", "MAGE", "Realm"}
	}
	Load({cache = cache}, {version = 3, kills = 2, log = {{50, "K1", "G1", 60}, {60, "K1", "G1", 0}}})
	Clear()
	Slash("log")
	local lines = Printed(true)
	Eq(lines[2], "[" .. date("%d/%m/%y %H:%M:%S", 60) .. "] " .. Colored("PALADIN", "Bully") .. " killed " .. Colored("MAGE", "Tinky"))
	Eq(lines[3], "[" .. date("%d/%m/%y %H:%M:%S", 50) .. "] " .. Colored("PALADIN", "Bully") .. " killed " .. Colored("MAGE", "Tinky") .. " (60)")
end)

Test("/tgd top and /tgd log show at most 25 lines", function()
	local log = {}
	for i = 1, 30 do
		log[i] = {i, false, "G" .. i, i}
	end

	Load(nil, {version = 3, kills = 30, log = log})
	Clear()
	Slash("top")
	Eq(#Printed(), 26)
	Eq(Printed()[1], "[TGD] Top 25 Gnomes killed")
	Clear()
	Slash("log")
	Eq(#Printed(), 26)
	Eq(Printed()[1], "[TGD] Last 25 entries")
	Eq(Levels(Printed()):sub(1, 8), "30,29,28")
end)

Test("claiming merges parked log lines with equal times after the existing ones", function()
	Load({version = 3, options = {}, unclaimed = {kills = 3, log = {{50, false, "G9", 1}, {60, false, nil, 1}, {1}, {100, false, "G7", 1}}}}, {version = 3, kills = 0, log = {{55, false, "G8", 1}, {100, false, "G6", 1}}})
	Slash("migrate")
	local guids = {}
	for i, entry in ipairs(BullyTGDCharDB.log) do
		guids[i] = entry[3]
	end

	Eq(guids, {"G9", "G8", "G6", "G7"})
	Eq(BullyTGDCharDB.kills, 3)
	Eq(MigrationNotes()[1], "3 old kills, 2 log lines moved to Bully-Realm")
end)
