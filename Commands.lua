local _, ns = ...
local Options, Data, Ranks, Guild, Debug, Display, UI = ns.Options, ns.Data, ns.Ranks, ns.Guild, ns.Debug, ns.Display, ns.UI

local ColorMessage, ClassText, KillPhrase = Display.ColorMessage, Display.ClassText, Display.KillPhrase
local TGDPrint = Display.Print

local MAX_LINES = 25

local function TGDPrintOption(option)
	if (option ~= false) then
		return ColorMessage("FF00FF00", "On")
	else
		return ColorMessage("FFFF0000", "Off")
	end
end

-- Register slash commands
local function Slash_BullyTGD_Top()
	local results = Data.GetTopVictims()
	if (#results == 0) then
		TGDPrint("No gnomes killed yet!")
		return
	end

	local count = math.min(#results, MAX_LINES)
	TGDPrint("Top " .. count .. " Gnomes killed")
	for i = 1, count do
		local result = results[i]
		local name = ClassText(result.class, result.name)
		if (result.kills > 1) then
			print(i .. ": " .. name .. " killed " .. result.kills .. " times")
		else
			print(i .. ": " .. name .. " killed once")
		end
	end
end

local function Slash_BullyTGD_Log()
	local entries = Data.GetLogEntries()
	if (#entries == 0) then
		TGDPrint("No gnomes killed yet!")
		return
	end

	local count = math.min(#entries, MAX_LINES)
	TGDPrint("Last " .. count .. " entries")
	for i = 1, count do
		local entry = entries[i]
		print("[" .. date("%d/%m/%y %H:%M:%S", entry.time) .. "] " .. KillPhrase(entry.killerName, entry.killerClass, entry.victimName, entry.victimClass, entry.level))
	end
end

local function Slash_BullyTGD_Hiscore_Display()
	local results = Data.GetScoreboard()
	if (#results < 1) then
		TGDPrint("No scoreboard data to display!")
		return
	end

	local count = math.min(#results, MAX_LINES)
	TGDPrint("Top " .. count .. " entries")
	for i = 1, count do
		local result = results[i]
		print(ColorMessage(Display.GetPlaceColor(i), "#" .. i) .. ": " .. ClassText(result.class, result.name) .. " killed " .. result.kills .. " gnomes (rank: " .. result.rank.name .. ")")
	end
end

local function Slash_BullyTGD_Hiscore()
	local inGuild, sent = Guild.RequestScoreboard()
	if (not inGuild) then
		TGDPrint("You need to be in a guild to see the scoreboard")
		return
	end

	if (not sent and not Guild.IsFetchingScoreboard()) then
		Slash_BullyTGD_Hiscore_Display()
		return
	end

	TGDPrint("Fetching scoreboard data...")
	C_Timer.After(Guild.SCOREBOARD_UPDATE_MAX_DELAY_SECONDS, Slash_BullyTGD_Hiscore_Display)
end

local function Slash_BullyTGD_ToggleOption(option)
	local value = not Options.Get(option.key)
	Options.Set(option.key, value)
	if (option.on == nil) then
		return
	end

	if (value) then
		TGDPrint(option.on)
	else
		TGDPrint(option.off)
	end

	if (option.parent ~= nil and not Options.Get(option.parent)) then
		TGDPrint("This only counts while " .. Options.OPTIONS_BY_KEY[option.parent].label .. " is on, see /tgd opt " .. option.parent)
	end
end

local function Slash_BullyTGD_Migrate()
	local kills = Data.ClaimOldKills()
	if (kills == nil) then
		TGDPrint("No kills from an older version are waiting to be moved")
		return
	end

	local rank = Ranks.ForKills(Data.GetKills())
	TGDPrint("Moved " .. kills .. " kills from an older version to this character. You now have " .. Data.GetKills() .. " kills, rank " .. rank.name)
end

local TGD_SLASH_COMMANDS = {
	["top"] = Slash_BullyTGD_Top,
	["log"] = Slash_BullyTGD_Log,
	["score"] = Slash_BullyTGD_Hiscore,
	["hiscore"] = Slash_BullyTGD_Hiscore,
	["options"] = UI.OpenSettings,
	["test"] = Display.RunTest,
	["debug clear"] = Debug.ClearLog,
	["migrate"] = Slash_BullyTGD_Migrate
}

for _, option in ipairs(Options.OPTIONS) do
	TGD_SLASH_COMMANDS["opt " .. option.key] = function()
		Slash_BullyTGD_ToggleOption(option)
	end
end

TGD_SLASH_COMMANDS["debug"] = TGD_SLASH_COMMANDS["opt debug"]

local function Slash_BullyTGD_Help()
	TGDPrint("BullyTGD v" .. ns.ADDON_VERSION)
	if (Data.GetKills() < 1) then
		print("You haven't killed any gnomes yet!")
	else
		print("You have killed a total of " .. Data.GetKills() .. " gnomes")
	end

	local rank, nextRank = Ranks.ForKills(Data.GetKills())
	print("Current rank: " .. rank.name)
	if (nextRank ~= nil) then
		print("Next rank at " .. nextRank.kills .. " kills")
	else
		print("You have reached the highest rank")
	end

	print("")
	print("Usage:")
	print("    /tgd - Open the BullyTGD window")
	print("    /tgd help - Show this help")
	print("    /tgd top - Display the names of gnomes you killed the most")
	print("    /tgd log - Display your most recent gnome kills")
	print("    /tgd hiscore - Display your guild's gnome kill scoreboard")
	print("    /tgd options - Open the settings panel")
	for _, option in ipairs(Options.OPTIONS) do
		if (not option.troubleshooting) then
			local indent = option.parent and "        " or "    "
			print(indent .. "/tgd opt " .. option.key .. " [" .. TGDPrintOption(Options.Get(option.key)) .. "] - " .. option.help)
		end
	end
	print("    /tgd test - Show a sample kill message and popup without counting it")
	local unclaimed = Data.GetUnclaimed()
	if (unclaimed ~= nil) then
		print("    /tgd migrate - Move the " .. (tonumber(unclaimed.kills) or 0) .. " kills from an older version to this character")
	end

	for _, option in ipairs(Options.OPTIONS) do
		if (option.troubleshooting) then
			print("    /tgd " .. option.key .. " [" .. TGDPrintOption(Options.Get(option.key)) .. "] - " .. option.help)
		end
	end

	print("    /tgd debug clear - Delete the saved debug lines")
end

TGD_SLASH_COMMANDS["help"] = Slash_BullyTGD_Help

local function Slash_BullyTGD(message)
	if (not ns.IsReady()) then
		TGDPrint("Still loading, try again in a moment")
		return
	end

	local command = strtrim(message or ""):lower():gsub("%s+", " ")
	if (command == "") then
		UI.ToggleWindow()
		return
	end

	local handler = TGD_SLASH_COMMANDS[command]
	if (handler ~= nil) then
		handler()
		return
	end

	Slash_BullyTGD_Help()
end

SLASH_BULLYTGD1 = "/tgd"
SLASH_BULLYTGD2 = "/bullytgd"
SLASH_BULLYTGD3 = "/totalgnomedeath"
SlashCmdList["BULLYTGD"] = Slash_BullyTGD
