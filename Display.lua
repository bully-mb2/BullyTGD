local _, ns = ...
local Options, Data, Ranks = ns.Options, ns.Data, ns.Ranks
local Display = ns.Display

local ADDON_PREFIX_COLOR = "FFD12525"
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

local PLACE_COLORS = {
	[1] = "FFD7D700",
	[2] = "FF999999",
	[3] = "FFCC9933"
}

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

function Display.GnomesKilledText(kills)
	if (kills == 1) then
		return "1 gnome killed"
	end

	return kills .. " gnomes killed"
end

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

function Display.KillPhrase(killerName, killerClass, victimName, victimClass, level)
	return ClassText(killerClass, killerName) .. " killed " .. ClassText(victimClass, victimName) .. LevelSuffix(level)
end

local KillPhrase = Display.KillPhrase

local function FormatKill(killerName, killerClass, victimName, victimClass, level, total)
	return CRINGE_ONELINERS[math.random(#CRINGE_ONELINERS)] .. " " .. KillPhrase(killerName, killerClass, victimName, victimClass, level) .. " (total: " .. total .. ")"
end

function Display.AnnounceKill(killer, victim, isFirstKill, previousRank)
	local killerName = killer.name or ns.UNKNOWN_NAME
	local victimName = victim.name or ns.UNKNOWN_NAME
	local message = FormatKill(killerName, killer.class, victimName, victim.class, victim.level, Data.GetKills())
	TGDReport(message)
	TGDPopup(message)
	if (isFirstKill) then
		TGDReport("First time kill!")
	end

	local rank, nextRank = Ranks.ForKills(Data.GetKills())
	if (rank ~= previousRank) then
		local rankupMessage = "Rank up! Congratulations " .. rank.name
		TGDReport(rankupMessage)
		TGDPopup(rankupMessage)
		if (nextRank ~= nil) then
			TGDReport("Next rank at " .. nextRank.kills .. " kills")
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
