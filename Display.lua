local _, ns = ...
local Options, Data, Guild, Debug, UI = ns.Options, ns.Data, ns.Guild, ns.Debug, ns.UI
local Display = ns.Display

local ADDON_PREFIX_COLOR = "FFD12525"
local MAX_LINES = 25
local DEFAULT_COLOR = "FFFFFFFF"

local CRINGE_ONELINERS = {
	"Gnome Killed!",
	"Rat Exterminated!",
	"Pest Controlled!",
	"Vermin Expelled!",
	"Disease Cured!",
	"World Bettered!",
	"One less problem in the world...",
	"Abomination Removed!",
	"Disgusting Freak Destroyed!",
	"Sickly Child Destroyed!",
	"Gnome Obliterated!",
	"Gnome Curb Stomped!",
	"Gnome Gut Punched!",
	"Gnome Eviscerated!",
	"Gnome Trashed!",
	"Gnome painted across the wall!",
	"Gnome Destroyed!",
	"Gnome Vaporized!",
	"Gnome Devastated!",
	"Gnome Pulverized!",
	"Gnome Banished!",
	"Gnome Exsanguinated!"
}

local RANK_NAMES = {
	"Novice Gnome Killer",
	"Upstart Gnome Destroyer",
	"Part-time Gnome Demolisher",
	"Gnome Murdering Aspirant",
	"Gnome Killing Cultist",
	"Master Gnome Killer",
	"Total Gnome Death Enjoyer",
	"Gnome Eviscerating Machine",
	"Gnomist, Destroyer of Gnomes",
	"Gnome Murdering Messiah",
	"Sick in the head"
}

local PLACE_COLORS = {
	[1] = "FFD7D700",
	[2] = "FF999999",
	[3] = "FFCC9933"
}

Display.RANK_NAMES = RANK_NAMES

local function ShouldShowPopup()
	if (not Options.Get("popup")) then
		return false
	end

	local inInstance = IsInInstance()
	if (ns.IsSecret(inInstance)) then
		inInstance = true
	end

	return not inInstance or Options.Get("instance")
end

function Display.ColorMessage(hexColor, message)
	return "|c" .. hexColor .. message .. "|r"
end

local ColorMessage = Display.ColorMessage

local function GetClassHexColor(class)
	if (class == nil) then
		return DEFAULT_COLOR
	end

	local _, _, _, hexColor = GetClassColor(class)
	return hexColor or DEFAULT_COLOR
end

function Display.ClassText(class, text)
	return ColorMessage(GetClassHexColor(class), text)
end

local ClassText = Display.ClassText

function Display.GetPlaceColor(position)
	return PLACE_COLORS[position] or DEFAULT_COLOR
end

function Display.LevelText(level)
	if (type(level) == "number" and level > 0) then
		return tostring(level)
	end

	return ""
end

function Display.LevelSuffix(level)
	local text = Display.LevelText(level)
	if (text == "") then
		return ""
	end

	return " (" .. text .. ")"
end

local LevelSuffix = Display.LevelSuffix

function Display.Print(message)
	print(ColorMessage(ADDON_PREFIX_COLOR, ns.ADDON_PREFIX .. " " .. message))
end

local TGDPrint = Display.Print

local function TGDReport(message)
	if (Options.Get("report")) then
		TGDPrint(message)
	end
end

local function TGDPopup(message)
	if (not ShouldShowPopup() or RaidNotice_AddMessage == nil or RaidWarningFrame == nil) then
		return
	end

	RaidNotice_AddMessage(RaidWarningFrame, ns.ADDON_PREFIX .. " " .. message, ChatTypeInfo["RAID_WARNING"])
end

local function TGDPrintOption(option)
	if (option ~= false) then
		return ColorMessage("FF00FF00", "On")
	else
		return ColorMessage("FFFF0000", "Off")
	end
end

local function KillPhrase(killerName, killerClass, victimName, victimClass, level)
	return ClassText(killerClass, killerName) .. " killed " .. ClassText(victimClass, victimName) .. LevelSuffix(level)
end

local function FormatKill(killerName, killerClass, victimName, victimClass, level, total)
	return CRINGE_ONELINERS[math.random(#CRINGE_ONELINERS)] .. " " .. KillPhrase(killerName, killerClass, victimName, victimClass, level) .. " (total: " .. total .. ")"
end

function Display.AnnounceKill(killer, victim, isFirstKill, lastRankIndex)
	local killerName = killer.name or ns.UNKNOWN_NAME
	local victimName = victim.name or ns.UNKNOWN_NAME
	local message = FormatKill(killerName, killer.class, victimName, victim.class, victim.level, Data.GetKills())
	TGDReport(message)
	TGDPopup(message)
	if (isFirstKill) then
		TGDReport("First time kill!")
	end

	local rankIndex, _, nextRankKills = Data.GetRank(Data.GetKills())
	if (rankIndex ~= lastRankIndex) then
		local rankupMessage = "Rank up! Congratulations " .. RANK_NAMES[rankIndex]
		TGDReport(rankupMessage)
		TGDPopup(rankupMessage)
		if (nextRankKills ~= nil) then
			TGDReport("Next rank at " .. nextRankKills .. " kills")
		end
	end
end

function Display.PrintDataNotices()
	local unclaimed = Data.GetUnclaimed()
	if (unclaimed ~= nil) then
		TGDPrint((tonumber(unclaimed.kills) or 0) .. " gnome kills from an older version of Total Gnome Death aren't on a character yet. Type /tgd migrate on the character they belong to")
	end

	if (Data.HasNewerData()) then
		TGDPrint("Your saved data is from a newer version of BullyTGD. Update the addon, this version may not read all of it")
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
		print(ColorMessage(Display.GetPlaceColor(i), "#" .. i) .. ": " .. ClassText(result.class, result.name) .. " killed " .. result.kills .. " gnomes (rank: " .. RANK_NAMES[result.rankIndex] .. ")")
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

function Display.RunTest()
	local name = UnitName("player")
	local _, class = UnitClass("player")
	local message = "(test) " .. FormatKill(name, class, "Testgnome", "MAGE", 60, Data.GetKills())
	TGDPrint(message)
	if (ShouldShowPopup()) then
		TGDPopup(message)
	elseif (not Options.Get("popup")) then
		TGDPrint("Popups are off, so no popup was shown")
	else
		TGDPrint("Popups are off in instances, so no popup was shown")
	end
end

local function Slash_BullyTGD_Migrate()
	local kills = Data.ClaimOldKills()
	if (kills == nil) then
		TGDPrint("No kills from an older version are waiting to be moved")
		return
	end

	local rankIndex = Data.GetRank(Data.GetKills())
	TGDPrint("Moved " .. kills .. " kills from an older version to this character. You now have " .. Data.GetKills() .. " kills, rank " .. RANK_NAMES[rankIndex])
end

local TGD_SLASH_COMMANDS = {
	["top"] = Slash_BullyTGD_Top,
	["log"] = Slash_BullyTGD_Log,
	["score"] = Slash_BullyTGD_Hiscore,
	["hiscore"] = Slash_BullyTGD_Hiscore,
	["options"] = function() UI.OpenSettings() end,
	["test"] = Display.RunTest,
	["debug clear"] = function() Debug.ClearLog() end,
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

	local rankIndex, _, nextRankKills = Data.GetRank(Data.GetKills())
	print("Current rank: " .. RANK_NAMES[rankIndex])
	if (nextRankKills ~= nil) then
		print("Next rank at " .. nextRankKills .. " kills")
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
	if (not ns.SessionDB.ready) then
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
