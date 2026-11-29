local VICTIM = "Player-1-0000TINK"
local PREFIX = "[TGD]"

local function Receive(message, sender)
	Fire("CHAT_MSG_ADDON", PREFIX, message, "GUILD", sender or "Bob-Realm")
end

local function Stored()
	local count = 0
	for _, board in pairs(BullyTGDDB.guildScoreboards) do
		for _ in pairs(board) do
			count = count + 1
		end
	end

	return count
end

local function WithKills(kills)
	Load(nil, {version = 3, kills = kills, log = {}})
	Clear()
end

Test("the addon registers the old addon's message prefix", function()
	Load()
	Has(Prefixes(), PREFIX)
end)

Test("a request gets the kill count and class back on the guild channel", function()
	WithKills(7)
	Receive("2,r")
	Eq(Sent(), {{PREFIX, "1,7,PALADIN", "GUILD"}})
end)

Test("replies are throttled to one per 30 seconds", function()
	WithKills(7)
	Receive("2,r")
	Eq(#Sent(), 1)
	Receive("2,r")
	Advance(29)
	Receive("2,r")
	Eq(#Sent(), 1)
	Advance(1)
	Receive("2,r")
	Eq(#Sent(), 2)
end)

Test("nobody gets a reply with no kills", function()
	WithKills(0)
	Receive("2,r")
	Eq(Sent(), {})
end)

Test("a skipped reply does not start the throttle", function()
	Load()
	Gnome(VICTIM, "Tinky", "MAGE")
	Clear()
	Receive("2,r")
	Eq(Sent(), {})
	Kill(VICTIM)
	Receive("2,r")
	Eq(Sent(), {{PREFIX, "1,1,PALADIN", "GUILD"}})
end)

Test("requests that arrive the wrong way get no reply", function()
	WithKills(7)
	Fire("CHAT_MSG_ADDON", PREFIX, "2,r", "PARTY", "Bob-Realm")
	Fire("CHAT_MSG_ADDON", PREFIX, "2,r", "RAID", "Bob-Realm")
	Fire("CHAT_MSG_ADDON", PREFIX, "2,r", nil, "Bob-Realm")
	Fire("CHAT_MSG_ADDON", "TGD", "2,r", "GUILD", "Bob-Realm")
	Fire("CHAT_MSG_ADDON", "[TGD]x", "2,r", "GUILD", "Bob-Realm")
	Fire("CHAT_MSG_ADDON", PREFIX, "2,r", "GUILD")
	Fire("CHAT_MSG_ADDON", PREFIX, nil, "GUILD", "Bob-Realm")
	Fire("CHAT_MSG_ADDON", PREFIX, Secret(), "GUILD", "Bob-Realm")
	Fire("CHAT_MSG_ADDON", PREFIX, "2,r", "GUILD", Secret())
	Fire("CHAT_MSG_ADDON", PREFIX, "2,r", Secret(), "Bob-Realm")
	Fire("CHAT_MSG_ADDON", Secret(), "2,r", "GUILD", "Bob-Realm")
	Receive("3,r")
	Receive("")
	Receive("x")
	Eq(Sent(), {})
end)

Test("/tgd hiscore asks the guild, waits two seconds and shows the board", function()
	Load()
	SetGuild("Alpha", "Home")
	Clear()
	Slash("hiscore")
	Eq(Sent(), {{PREFIX, "2,r", "GUILD"}})
	Eq(Printed(), {"[TGD] Fetching scoreboard data..."})
	Advance(1)
	Receive("1,42,MAGE", "Bob-Home")
	Advance(0.5)
	Eq(#Printed(), 1)
	Advance(0.5)
	Eq(Printed(), {
		"[TGD] Fetching scoreboard data...",
		"[TGD] Top 1 entries",
		"#1: Bob killed 42 gnomes (rank: Upstart Gnome Destroyer)"
	})
end)

Test("/tgd score is the same as /tgd hiscore", function()
	Load()
	SetGuild("Alpha", "Home")
	Clear()
	Slash("score")
	Eq(Sent(), {{PREFIX, "2,r", "GUILD"}})
end)

Test("/tgd hiscore says so when nobody has answered", function()
	Load()
	SetGuild("Alpha", "Home")
	Clear()
	Slash("hiscore")
	Advance(2)
	Eq(Printed(), {"[TGD] Fetching scoreboard data...", "[TGD] No scoreboard data to display!"})
end)

Test("/tgd hiscore outside a guild says so and sends nothing", function()
	Load()
	Clear()
	Slash("hiscore")
	Eq(Printed(), {"[TGD] You need to be in a guild to see the scoreboard"})
	Eq(Sent(), {})
	Advance(5)
	Eq(#Printed(), 1)
end)

Test("/tgd hiscore within 30 seconds shows the board without asking again", function()
	Load()
	SetGuild("Alpha", "Home")
	Slash("hiscore")
	Receive("1,42,MAGE", "Bob-Home")
	Advance(2)
	Clear()
	Advance(10)
	Slash("hiscore")
	Eq(Sent(), {})
	Eq(Printed(), {"[TGD] Top 1 entries", "#1: Bob killed 42 gnomes (rank: Upstart Gnome Destroyer)"})
end)

Test("/tgd hiscore while still fetching waits without asking again", function()
	Load()
	SetGuild("Alpha", "Home")
	Slash("hiscore")
	Clear()
	Advance(1)
	Slash("hiscore")
	Eq(Sent(), {})
	Eq(Printed(), {"[TGD] Fetching scoreboard data..."})
	Advance(1)
	Eq(#Printed(), 2)
end)

Test("/tgd hiscore asks again once 30 seconds have passed", function()
	Load()
	SetGuild("Alpha", "Home")
	Slash("hiscore")
	Advance(29)
	Clear()
	Slash("hiscore")
	Eq(Sent(), {})
	Advance(1)
	Clear()
	Slash("hiscore")
	Eq(Sent(), {{PREFIX, "2,r", "GUILD"}})
	Eq(Printed(), {"[TGD] Fetching scoreboard data..."})
end)

Test("an update from a guildmate is stored and notifies once", function()
	Load()
	SetGuild("Alpha", "Home")
	Receive("1,42,MAGE", "Bob-Home")
	Eq(NotifiedCount("scoreboard"), 1)
	Eq(Stored(), 1)
	local entry = BullyTGDDB.guildScoreboards["Alpha-Home"]["Bob-Home"]
	Eq(entry.name, "Bob")
	Eq(entry.class, "MAGE")
	Eq(entry.kills, 42)
end)

Test("a later update from the same guildmate replaces the earlier one", function()
	Load()
	SetGuild("Alpha", "Home")
	Receive("1,42,MAGE", "Bob-Home")
	Receive("1,50,MAGE", "Bob-Home")
	Eq(Stored(), 1)
	Eq(BullyTGDDB.guildScoreboards["Alpha-Home"]["Bob-Home"].kills, 50)
end)

Test("an update can carry up to seven digits", function()
	Load()
	SetGuild("Alpha", "Home")
	Receive("1,1234567,MAGE")
	Eq(BullyTGDDB.guildScoreboards["Alpha-Home"]["Bob-Realm"].kills, 1234567)
end)

local HOSTILE = {
	{"letters in the count", "1,abc,MAGE"},
	{"a negative count", "1,-5,MAGE"},
	{"a decimal count", "1,4.5,MAGE"},
	{"an empty count", "1,,MAGE"},
	{"eight digits", "1,12345678,MAGE"},
	{"an unknown class", "1,42,NOTACLASS"},
	{"a lowercase class", "1,42,mage"},
	{"no class", "1,42"},
	{"no data", "1"},
	{"an unknown message type", "9,42,MAGE"},
	{"a type that is not a number", "x,42,MAGE"}
}

for _, case in ipairs(HOSTILE) do
	Test("an update with " .. case[1] .. " is ignored", function()
		Load()
		SetGuild("Alpha", "Home")
		Receive(case[2])
		Eq(Stored(), 0)
		Eq(NotifiedCount("scoreboard"), 0)
	end)
end

Test("updates that arrive the wrong way are ignored", function()
	Load()
	SetGuild("Alpha", "Home")
	Fire("CHAT_MSG_ADDON", PREFIX, "1,42,MAGE", "PARTY", "Bob-Home")
	Fire("CHAT_MSG_ADDON", PREFIX, "1,42,MAGE", nil, "Bob-Home")
	Fire("CHAT_MSG_ADDON", "TGD", "1,42,MAGE", "GUILD", "Bob-Home")
	Fire("CHAT_MSG_ADDON", PREFIX, "1,42,MAGE", "GUILD")
	Fire("CHAT_MSG_ADDON", PREFIX, Secret(), "GUILD", "Bob-Home")
	Fire("CHAT_MSG_ADDON", PREFIX, "1,42,MAGE", "GUILD", Secret())
	Fire("CHAT_MSG_ADDON", PREFIX, "1,42,MAGE", Secret(), "Bob-Home")
	Fire("CHAT_MSG_ADDON", Secret(), "1,42,MAGE", "GUILD", "Bob-Home")
	Eq(Stored(), 0)
	Eq(NotifiedCount("scoreboard"), 0)
end)

Test("without a guild nothing is stored", function()
	Load()
	Receive("1,42,MAGE", "Bob-Home")
	Eq(Stored(), 0)
	Eq(BullyTGDDB.guildScoreboards, {})
	Eq(NotifiedCount("scoreboard"), 0)
end)

Test("each guild keeps its own scoreboard", function()
	Load()
	SetGuild("Alpha")
	Receive("1,42,MAGE", "Bob-Home")
	SetGuild("Beta", "Far")
	Clear()
	Slash("hiscore")
	Advance(2)
	Eq(Printed(), {"[TGD] Fetching scoreboard data...", "[TGD] No scoreboard data to display!"})
	Receive("1,7,WARRIOR", "Cy-Far")
	Advance(30)
	Clear()
	Slash("hiscore")
	Advance(2)
	Eq(Printed(), {"[TGD] Fetching scoreboard data...", "[TGD] Top 1 entries", "#1: Cy killed 7 gnomes (rank: Novice Gnome Killer)"})
	SetGuild("Alpha")
	Advance(30)
	Clear()
	Slash("hiscore")
	Advance(2)
	Eq(Printed(), {"[TGD] Fetching scoreboard data...", "[TGD] Top 1 entries", "#1: Bob killed 42 gnomes (rank: Upstart Gnome Destroyer)"})
end)

Test("a guild without its own realm is filed under the player's realm", function()
	Load()
	SetGuild("Alpha")
	Receive("1,42,MAGE", "Bob-Home")
	SetGuild("Alpha", "Far")
	Receive("1,9,MAGE", "Cy-Far")
	Eq(BullyTGDDB.guildScoreboards["Alpha-Home"]["Bob-Home"].kills, 42)
	Eq(BullyTGDDB.guildScoreboards["Alpha-Far"]["Cy-Far"].kills, 9)
	Eq(Stored(), 2)
end)

Test("with names unique across the region, an update is filed under the guild name alone", function()
	RegionalNames()
	Load()
	SetGuild("Alpha")
	Receive("1,42,MAGE", "Bob Smith")
	Eq(NotifiedCount("scoreboard"), 1)
	Eq(Stored(), 1)
	local entry = BullyTGDDB.guildScoreboards["Alpha"]["Bob Smith"]
	Eq(entry.name, "Bob Smith")
	Eq(entry.class, "MAGE")
	Eq(entry.kills, 42)
end)

Test("with names unique across the region, a realm from the guild info does not split the board", function()
	RegionalNames()
	Load()
	SetGuild("Alpha", "Far")
	Receive("1,42,MAGE", "Bob Smith")
	SetGuild("Alpha")
	Receive("1,9,MAGE", "Cy Jones")
	SetGuild("Beta")
	Receive("1,7,WARRIOR", "Dee Lane")
	Eq(Stored(), 3)
	Eq(BullyTGDDB.guildScoreboards["Alpha"]["Bob Smith"].kills, 42)
	Eq(BullyTGDDB.guildScoreboards["Alpha"]["Cy Jones"].kills, 9)
	Eq(BullyTGDDB.guildScoreboards["Beta"]["Dee Lane"].kills, 7)
end)

Test("with names unique across the region, /tgd hiscore lists the player and guildmates", function()
	RegionalNames()
	WithKills(38)
	SetGuild("Alpha")
	Slash("hiscore")
	Receive("2,r", "Bully Bully")
	Eq(Sent(), {{PREFIX, "2,r", "GUILD"}, {PREFIX, "1,38,PALADIN", "GUILD"}})
	Receive("1,38,PALADIN", "Bully Bully")
	Receive("1,42,MAGE", "Bob Smith")
	Advance(2)
	Eq(Printed(), {
		"[TGD] Fetching scoreboard data...",
		"[TGD] Top 2 entries",
		"#1: Bob Smith killed 42 gnomes (rank: Upstart Gnome Destroyer)",
		"#2: Bully Bully killed 38 gnomes (rank: Upstart Gnome Destroyer)"
	})
end)

Test("ties sort by name, then by sender", function()
	Load()
	SetGuild("Tie", "Home")
	Receive("1,9,PRIEST", "Dee-Home")
	Receive("1,9,PRIEST", "Abe-Home")
	Receive("1,9,PRIEST", "Cal-Away")
	Receive("1,9,SHAMAN", "Abe-Away")
	Receive("1,10,PRIEST", "Top-Home")
	Receive("1,8,PRIEST", "Low-Home")
	Clear()
	Slash("hiscore")
	Advance(2)
	local lines = Printed(true)
	Eq(#lines, 8)
	Has({lines[2]}, "Top 6 entries")
	Has({lines[3]}, Colored("PRIEST", "Top") .. " killed 10 gnomes")
	Has({lines[4]}, Colored("SHAMAN", "Abe") .. " killed 9 gnomes")
	Has({lines[5]}, Colored("PRIEST", "Abe") .. " killed 9 gnomes")
	Has({lines[6]}, Colored("PRIEST", "Cal") .. " killed 9 gnomes")
	Has({lines[7]}, Colored("PRIEST", "Dee") .. " killed 9 gnomes")
	Has({lines[8]}, Colored("PRIEST", "Low") .. " killed 8 gnomes")
end)

Test("the board shows at most 25 entries", function()
	Load()
	SetGuild("Big", "Home")
	for i = 1, 30 do
		Receive("1," .. i .. ",MAGE", "Gnome" .. i .. "-Home")
	end

	Clear()
	Slash("hiscore")
	Advance(2)
	local lines = Printed()
	Eq(#lines, 27)
	Eq(lines[2], "[TGD] Top 25 entries")
	Eq(lines[3], "#1: Gnome30 killed 30 gnomes (rank: Upstart Gnome Destroyer)")
end)
