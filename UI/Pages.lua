local _, ns = ...
local Options, Data, Guild, Display, Debug, Pages, Widgets = ns.Options, ns.Data, ns.Guild, ns.Display, ns.Debug, ns.Pages, ns.Widgets

local WINDOW_NAME = Widgets.WINDOW_NAME
local CURRENT_RANK_COLOR = "FFFFD100"
local REACHED_RANK_COLOR = "FF40C040"
local LOCKED_RANK_COLOR = "FF909090"

local ClassText, GnomesKilledText = Display.ClassText, Display.GnomesKilledText
local CreateText, CreateCheck, ShowTooltip, HideTooltip, CreateList = Widgets.CreateText, Widgets.CreateCheck, Widgets.ShowTooltip, Widgets.HideTooltip, Widgets.CreateList

local function IsTimestamp(value)
	return type(value) == "number" and value > 0 and value < 4102444800
end

local function FormatDate(timestamp)
	if (not IsTimestamp(timestamp)) then
		return ""
	end

	return date("%d/%m/%y %H:%M", timestamp)
end

local function FormatAge(timestamp)
	if (type(timestamp) ~= "number") then
		return ""
	end

	local seconds = math.max(0, time() - timestamp)
	if (seconds < 60) then
		return "just now"
	elseif (seconds < 3600) then
		return math.floor(seconds / 60) .. " min ago"
	elseif (seconds < 86400) then
		return math.floor(seconds / 3600) .. " h ago"
	end

	local days = math.floor(seconds / 86400)
	if (days == 1) then
		return "1 day ago"
	end

	return days .. " days ago"
end

local function NumberRows(rows)
	for i, row in ipairs(rows) do
		row.position = i
	end

	return rows
end

local function CreateRankHeader(panel)
	local rank = CreateText(panel, "GameFontNormalLarge")
	rank:SetPoint("TOPLEFT", 16, -14)
	rank:SetPoint("TOPRIGHT", -150, -14)

	local kills = CreateText(panel, "GameFontHighlight", "RIGHT")
	kills:SetPoint("TOPRIGHT", -16, -16)

	local bar = CreateFrame("StatusBar", nil, panel)
	bar:SetPoint("TOPLEFT", 16, -40)
	bar:SetPoint("TOPRIGHT", -16, -40)
	bar:SetHeight(18)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetStatusBarColor(0.82, 0.15, 0.15)
	local barBackground = bar:CreateTexture(nil, "BACKGROUND")
	barBackground:SetAllPoints()
	barBackground:SetColorTexture(0, 0, 0, 0.5)
	local barText = CreateText(bar, "GameFontHighlightSmall", "CENTER", "OVERLAY")
	barText:SetPoint("CENTER")

	local nextRank = CreateText(panel, "GameFontHighlightSmall")
	nextRank:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -6)

	return function(summary)
		rank:SetText(summary.rank.name)
		kills:SetText(GnomesKilledText(summary.kills))
		if (summary.nextRank ~= nil) then
			bar:SetMinMaxValues(0, summary.nextRank.kills - summary.rank.kills)
			bar:SetValue(summary.kills - summary.rank.kills)
			barText:SetText(summary.kills .. " / " .. summary.nextRank.kills)
			nextRank:SetText("Next rank: " .. summary.nextRank.name .. " at " .. summary.nextRank.kills .. " kills")
		else
			bar:SetMinMaxValues(0, 1)
			bar:SetValue(1)
			barText:SetText(summary.kills .. " kills")
			nextRank:SetText("You have reached the highest rank")
		end
	end
end

local function BuildOverview(panel)
	local RefreshHeader = CreateRankHeader(panel)

	local heading = CreateText(panel, "GameFontNormal")
	heading:SetPoint("TOPLEFT", 16, -96)
	heading:SetText("Guild scoreboard")

	local status = CreateText(panel, "GameFontHighlightSmall")
	status:SetPoint("TOPLEFT", 16, -112)
	status:SetPoint("TOPRIGHT", -110, -112)

	local refresh = CreateFrame("Button", WINDOW_NAME .. "Refresh", panel, "UIPanelButtonTemplate")
	refresh:SetSize(96, 22)
	refresh:SetPoint("TOPRIGHT", -6, -94)
	refresh:SetText("Refresh")
	refresh:SetMotionScriptsWhileDisabled(true)
	refresh:SetScript("OnEnter", function(self)
		ShowTooltip(self, "Refresh", "Ask guildmates who run BullyTGD or Total Gnome Death for their counts. This page also asks when you open it. At most once every " .. Guild.SCOREBOARD_REFRESH_SECONDS .. " seconds.")
	end)
	refresh:SetScript("OnLeave", HideTooltip)

	local holder = CreateFrame("Frame", nil, panel)
	holder:SetPoint("TOPLEFT", 0, -128)
	holder:SetPoint("BOTTOMRIGHT")
	local list = CreateList(holder, {
		{title = "#", width = 26, justify = "RIGHT"},
		{title = "Player", width = 110},
		{title = "Gnomes", width = 50, justify = "RIGHT"},
		{title = "Rank", width = 160},
		{title = "Updated", width = 66}
	}, function(row)
		return {Display.ColorMessage(Display.GetPlaceColor(row.position), row.position .. "."), ClassText(row.class, row.name), tostring(row.kills), row.rank.name, FormatAge(row.lastUpdate)}
	end)

	local function Refresh()
		RefreshHeader(Data.GetSummary())
		local inGuild = IsInGuild()
		local fetching = Guild.IsFetchingScoreboard()
		if (not inGuild) then
			status:SetText("You need to be in a guild to see the scoreboard")
		elseif (fetching) then
			status:SetText("Fetching scoreboard data...")
		else
			status:SetText("Guildmates who run BullyTGD or Total Gnome Death")
		end

		refresh:SetEnabled(inGuild and not fetching and Guild.GetScoreboardCooldown() == 0)
		list:SetRows(NumberRows(Data.GetScoreboard()), "No scoreboard data yet")
	end

	refresh:SetScript("OnClick", function()
		Guild.RequestScoreboard()
		Refresh()
	end)

	return Refresh
end

local function BuildRanks(panel)
	local RefreshHeader = CreateRankHeader(panel)

	local unique = CreateText(panel, "GameFontHighlight")
	unique:SetPoint("TOPLEFT", 16, -82)

	local last = CreateText(panel, "GameFontHighlight")
	last:SetPoint("TOPLEFT", 16, -98)
	last:SetPoint("TOPRIGHT", -16, -98)

	local holder = CreateFrame("Frame", nil, panel)
	holder:SetPoint("TOPLEFT", 0, -116)
	holder:SetPoint("BOTTOMRIGHT")
	local list = CreateList(holder, {
		{title = "Rank", width = 230},
		{title = "Kills", width = 60, justify = "RIGHT"},
		{title = "Progress", width = 120}
	}, function(row)
		local name = row.rank.name
		if (row.isCurrent) then
			return {Display.ColorMessage(CURRENT_RANK_COLOR, name), tostring(row.rank.kills), Display.ColorMessage(CURRENT_RANK_COLOR, "Your rank")}
		elseif (row.isReached) then
			return {name, tostring(row.rank.kills), Display.ColorMessage(REACHED_RANK_COLOR, "Reached")}
		end

		return {Display.ColorMessage(LOCKED_RANK_COLOR, name), tostring(row.rank.kills), row.remaining .. " to go"}
	end)

	return function()
		local summary = Data.GetSummary()
		RefreshHeader(summary)
		list:SetRows(Data.GetRanks(), "")
		unique:SetText("Different gnomes killed: " .. summary.uniqueGnomes)
		local kill = summary.lastKill
		if (kill == nil) then
			last:SetText("No gnomes killed yet!")
		else
			last:SetText("Last kill: " .. ClassText(kill.victimClass, kill.victimName) .. Display.LevelSuffix(kill.level) .. " by " .. ClassText(kill.killerClass, kill.killerName) .. ", " .. FormatAge(kill.time))
		end
	end
end

local function BuildTop(panel)
	local list = CreateList(panel, {
		{title = "#", width = 30, justify = "RIGHT"},
		{title = "Gnome", width = 300},
		{title = "Kills", width = 70, justify = "RIGHT"}
	}, function(row)
		return {row.position .. ".", ClassText(row.class, row.name), tostring(row.kills)}
	end)

	return function()
		list:SetRows(NumberRows(Data.GetTopVictims()), "No gnomes killed yet!")
	end
end

local function BuildLog(panel)
	local list = CreateList(panel, {
		{title = "When", width = 100},
		{title = "Killer", width = 130},
		{title = "Gnome", width = 130},
		{title = "Level", width = 40, justify = "RIGHT"}
	}, function(row)
		return {FormatDate(row.time), ClassText(row.killerClass, row.killerName), ClassText(row.victimClass, row.victimName), Display.LevelText(row.level)}
	end)

	return function()
		list:SetRows(Data.GetLogEntries(), "No gnomes killed yet!")
	end
end

local function BuildOptions(panel)
	local heading = CreateText(panel, "GameFontNormalLarge")
	heading:SetPoint("TOPLEFT", 12, -12)
	heading:SetText("Options")

	local checks = {}
	local function AddOptionCheck(option, index, y)
		local x = option.parent and 36 or 12
		local check = CreateCheck(panel, WINDOW_NAME .. "Option" .. index, option.label, x, y)
		check:SetScript("OnClick", function(self)
			Options.Set(option.key, self:GetChecked() and true or false)
		end)
		check:SetMotionScriptsWhileDisabled(true)
		check:SetScript("OnEnter", function(self)
			local text = option.tooltip
			if (not self:IsEnabled()) then
				text = text .. " Turn on " .. Options.OPTIONS_BY_KEY[option.parent].label .. " to change this."
			end

			ShowTooltip(self, option.label, text)
		end)
		check:SetScript("OnLeave", HideTooltip)
		checks[option.key] = {check = check, parent = option.parent}
	end

	local troubleshootingOptions = {}
	local y = -36
	for i, option in ipairs(Options.OPTIONS) do
		if (option.troubleshooting) then
			table.insert(troubleshootingOptions, i)
		else
			AddOptionCheck(option, i, y)
			y = y - 30
		end
	end

	local test = CreateFrame("Button", WINDOW_NAME .. "Test", panel, "UIPanelButtonTemplate")
	test:SetSize(150, 22)
	test:SetPoint("TOPLEFT", 16, y - 6)
	test:SetText("Show test popup")
	test:SetScript("OnClick", function()
		Display.RunTest()
	end)
	y = y - 46

	local troubleshooting = CreateText(panel, "GameFontNormalLarge")
	troubleshooting:SetPoint("TOPLEFT", 12, y)
	troubleshooting:SetText("Troubleshooting")
	y = y - 24

	for _, index in ipairs(troubleshootingOptions) do
		AddOptionCheck(Options.OPTIONS[index], index, y)
		y = y - 34
	end

	local lines = CreateText(panel, "GameFontHighlightSmall")
	lines:SetPoint("TOPLEFT", 18, y - 4)
	local clear = CreateFrame("Button", WINDOW_NAME .. "ClearDebug", panel, "UIPanelButtonTemplate")
	clear:SetSize(150, 22)
	clear:SetPoint("TOPLEFT", 200, y)
	clear:SetText("Delete saved lines")
	clear:SetScript("OnClick", function()
		Debug.ClearLog()
	end)

	return function()
		for key, entry in pairs(checks) do
			entry.check:SetChecked(Options.Get(key) and true or false)
			if (entry.parent ~= nil) then
				local usable = Options.Get(entry.parent) and true or false
				entry.check:SetEnabled(usable)
				entry.check.label:SetFontObject(usable and "GameFontHighlight" or "GameFontDisable")
			end
		end

		local count = Debug.GetLineCount()
		lines:SetText("Saved debug lines: " .. count)
		clear:SetEnabled(count > 0)
	end
end

local function Plural(count, word)
	if (count == 1) then
		return "1 " .. word
	end

	return count .. " " .. word .. "s"
end

local function FormatWritten(timestamp)
	if (not IsTimestamp(timestamp)) then
		return "not recorded yet"
	end

	return FormatDate(timestamp) .. " (" .. FormatAge(timestamp) .. ")"
end

local function DataVersionText(stats)
	if (stats.accountVersion == stats.latestVersion and stats.characterVersion == stats.latestVersion) then
		return "v" .. stats.latestVersion .. ", the latest"
	end

	return "account v" .. tostring(stats.accountVersion) .. ", this character v" .. tostring(stats.characterVersion) .. ", the latest is v" .. stats.latestVersion
end

local function BuildData(panel)
	local heading = CreateText(panel, "GameFontNormalLarge")
	heading:SetPoint("TOPLEFT", 12, -12)
	heading:SetText("Saved data")

	local ROWS = {
		{"Data version", DataVersionText},
		{"Account data written", function(stats) return FormatWritten(stats.accountWritten) end},
		{"Character data written", function(stats) return FormatWritten(stats.characterWritten) end},
		{"Kill log", function(stats) return Plural(stats.logLines, "line") .. ", " .. Plural(stats.kills, "kill") .. " counted" end},
		{"Player cache", function(stats) return Plural(stats.cachedPlayers, "player") end},
		{"Guild scoreboard", function(stats) return Plural(stats.scoreboardEntries, "guildmate") end},
		{"Debug lines", function() return Debug.GetLineCount() .. " of " .. Debug.DEBUG_LOG_MAX_LINES end},
		{"Old kills waiting", function(stats)
			if (stats.unclaimed == nil) then
				return "none"
			end

			return Plural(stats.unclaimed.kills, "kill") .. ", " .. Plural(stats.unclaimed.logLines, "log line") .. ", see /tgd migrate"
		end}
	}

	local values = {}
	for i, row in ipairs(ROWS) do
		local y = -40 - (i - 1) * 18
		local label = CreateText(panel, "GameFontNormalSmall")
		label:SetPoint("TOPLEFT", 16, y)
		label:SetWidth(150)
		label:SetText(row[1])
		local value = CreateText(panel, "GameFontHighlightSmall")
		value:SetPoint("TOPLEFT", 172, y)
		value:SetPoint("TOPRIGHT", -16, y)
		values[i] = value
	end

	local logHeading = CreateText(panel, "GameFontNormal")
	logHeading:SetPoint("TOPLEFT", 12, -190)
	logHeading:SetText("Migration log")

	local holder = CreateFrame("Frame", nil, panel)
	holder:SetPoint("TOPLEFT", 0, -200)
	holder:SetPoint("BOTTOMRIGHT")
	local list = CreateList(holder, {
		{title = "When", width = 90},
		{title = "Change", width = 330}
	}, function(row)
		return {FormatDate(row.time), row.text}
	end)

	return function()
		local stats = Data.GetDataStats()
		for i, row in ipairs(ROWS) do
			values[i]:SetText(row[2](stats))
		end

		list:SetRows(stats.migrations, "No migrations yet")
	end
end

local TABS = {
	{key = "overview", label = "Overview", build = BuildOverview, onShow = function()
		Guild.RequestScoreboard()
	end},
	{key = "top", label = "Top gnomes", build = BuildTop},
	{key = "log", label = "Kill log", build = BuildLog},
	{key = "ranks", label = "Ranks", build = BuildRanks},
	{key = "options", label = "Options", build = BuildOptions},
	{key = "data", label = "Data", build = BuildData, debugOnly = true}
}

Pages.TABS = TABS
