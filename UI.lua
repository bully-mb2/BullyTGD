-- The BullyTGD window and minimap button. The data, the options and the
-- chat commands live in BullyTGD.lua, shared through the addon's private
-- table. Everything shown here is saved data that has already been checked for
-- secret values, and nothing here is a protected frame, so it works in combat.
local _, ns = ...

local WINDOW_NAME = "BullyTGDFrame"
local WINDOW_WIDTH = 640
local WINDOW_HEIGHT = 440
-- The list columns have fixed widths, so the window can grow but not get
-- narrower than they need. 380 high still fits the Options tab.
local MIN_WINDOW_WIDTH = WINDOW_WIDTH
local MIN_WINDOW_HEIGHT = 380
local MAX_WINDOW_WIDTH = 1200
local MAX_WINDOW_HEIGHT = 900
-- The chat window's resize grip
local RESIZE_TEXTURE = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"
local TAB_WIDTH = 150
local TAB_HEIGHT = 26
local ROW_HEIGHT = 20
local MINIMAP_BUTTON_NAME = "BullyTGDMinimapButton"
local DEFAULT_MINIMAP_ANGLE = 225
-- How far outside the minimap's edge the button sits, as LibDBIcon does
local MINIMAP_RADIUS_PADDING = 5
local DEFAULT_COLOR = "FFFFFFFF"
-- The rank list: your rank in gold, ranks you passed in green, the rest grey
local CURRENT_RANK_COLOR = "FFFFD100"
local REACHED_RANK_COLOR = "FF40C040"
local LOCKED_RANK_COLOR = "FF909090"

local window = nil
local tabs = {}
local selectedTab = 1
local minimapButton = nil

-- Helpers
local function ClassText(class, text)
	return ns.ColorMessage(ns.GetClassHexColor(class), text)
end

local function GnomesKilledText(kills)
	if (kills == 1) then
		return "1 gnome killed"
	end

	return kills .. " gnomes killed"
end

local function FormatLevel(level)
	if (type(level) == "number" and level > 0) then
		return tostring(level)
	end

	return ""
end

-- A time date() can show. Saved data from old or broken versions can hold
-- anything, and date() gives nil for numbers far out of range.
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

local function CreateText(parent, fontObject, justify, layer)
	local text = parent:CreateFontString(nil, layer or "ARTWORK", fontObject or "GameFontHighlight")
	text:SetJustifyH(justify or "LEFT")
	text:SetWordWrap(false)
	return text
end

-- A checkbox at the size BugSack uses on Forever, labelled with the template's
-- own text so clicking the label toggles it too
local function CreateCheck(parent, name, labelText, x, y)
	local check = CreateFrame("CheckButton", name, parent, "UICheckButtonTemplate")
	check:SetSize(26, 26)
	check:SetPoint("TOPLEFT", x, y)
	local label = check.Text
	if (label == nil) then
		label = CreateText(check, "GameFontHighlight")
		label:SetPoint("LEFT", check, "RIGHT", 4, 1)
	end

	label:SetFontObject("GameFontHighlight")
	label:SetText(labelText)
	check:SetHitRectInsets(0, -label:GetStringWidth() - 4, 0, 0)
	check.label = label
	return check
end

local function ShowTooltip(owner, title, text)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetText(title, 1, 1, 1)
	GameTooltip:AddLine(text, nil, nil, nil, true)
	GameTooltip:Show()
end

local function HideTooltip()
	GameTooltip:Hide()
end

local function WindowState()
	if (BullyTGDDB.window == nil) then
		BullyTGDDB.window = {}
	end

	return BullyTGDDB.window
end

-- A scrolling list with column headings, in the game's own scroll box.
-- columns: {title, width, justify}. format(row) returns one string per column.
local function CreateList(parent, columns, format)
	local x = 6
	for _, column in ipairs(columns) do
		local heading = CreateText(parent, "GameFontNormalSmall", column.justify)
		heading:SetPoint("TOPLEFT", x, -8)
		heading:SetWidth(column.width)
		heading:SetText(column.title)
		column.x = x
		x = x + column.width + 6
	end

	local scrollBox = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
	scrollBox:SetPoint("TOPLEFT", 0, -24)
	scrollBox:SetPoint("BOTTOMRIGHT", -20, 4)
	local scrollBar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
	scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 4, 0)
	scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 4, 0)
	scrollBar:SetHideIfUnscrollable(true)

	-- The scroll box reuses row frames, so the cells are made once per frame
	local function InitializeRow(row, data)
		if (row.cells == nil) then
			row.cells = {}
			for i, column in ipairs(columns) do
				local cell = CreateText(row, "GameFontHighlightSmall", column.justify)
				cell:SetPoint("LEFT", column.x, 0)
				cell:SetWidth(column.width)
				row.cells[i] = cell
			end

			local highlight = row:CreateTexture(nil, "HIGHLIGHT")
			highlight:SetAllPoints()
			highlight:SetColorTexture(1, 1, 1, 0.08)
		end

		local values = format(data)
		for i, cell in ipairs(row.cells) do
			cell:SetText(values[i] or "")
		end
	end

	local view = CreateScrollBoxListLinearView()
	view:SetElementExtentCalculator(function()
		return ROW_HEIGHT
	end)
	view:SetElementFactory(function(factory)
		factory("Button", InitializeRow)
	end)
	ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

	local empty = CreateText(parent, "GameFontDisable", "CENTER")
	empty:SetPoint("CENTER", scrollBox, "CENTER")

	local list = {}
	function list:SetRows(rows, emptyText)
		scrollBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
		empty:SetText(emptyText)
		empty:SetShown(#rows == 0)
	end

	return list
end

local function NumberRows(rows)
	for i, row in ipairs(rows) do
		row.position = i
	end

	return rows
end

-- Tabs. Each Build makes its panel's contents once and returns its Refresh.

-- Your rank, kill count and progress bar, at the top of the Overview and Ranks
-- tabs. It takes the top 76 pixels of the panel. Returns its Refresh.
local function CreateRankHeader(panel)
	local rank = CreateText(panel, "GameFontNormalLarge")
	-- Right edges use TOPRIGHT at the same height as TOPLEFT. A RIGHT point would
	-- also pin the middle to the panel's middle and stretch the text down there.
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
	-- OVERLAY, so the bar's fill can't draw over its text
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

-- The front page: your rank and progress, then the guild scoreboard. Opening
-- it asks guildmates for their counts (see TABS), at most every 30 seconds.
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
	-- The tooltip also shows while the button is greyed out, to say why
	refresh:SetMotionScriptsWhileDisabled(true)
	refresh:SetScript("OnEnter", function(self)
		ShowTooltip(self, "Refresh", "Ask guildmates who run BullyTGD or Total Gnome Death for their counts. This page also asks when you open it. At most once every " .. ns.SCOREBOARD_REFRESH_SECONDS .. " seconds.")
	end)
	refresh:SetScript("OnLeave", HideTooltip)

	local holder = CreateFrame("Frame", nil, panel)
	holder:SetPoint("TOPLEFT", 0, -128)
	holder:SetPoint("BOTTOMRIGHT")
	local list = CreateList(holder, {
		{title = "#", width = 26, justify = "RIGHT"},
		{title = "Player", width = 110},
		{title = "Gnomes", width = 50, justify = "RIGHT"},
		-- Wide enough for "Gnomist, Destroyer of Gnomes"
		{title = "Rank", width = 160},
		{title = "Updated", width = 66}
	}, function(row)
		local medal = ns.SCOREBOARD_RANK_COLORS[row.position] or DEFAULT_COLOR
		return {ns.ColorMessage(medal, row.position .. "."), ClassText(row.class, row.name), tostring(row.kills), row.rank.name, FormatAge(row.lastUpdate)}
	end)

	local function Refresh()
		RefreshHeader(ns.GetSummary())
		local inGuild = IsInGuild()
		local fetching = ns.IsFetchingScoreboard()
		if (not inGuild) then
			status:SetText("You need to be in a guild to see the scoreboard")
		elseif (fetching) then
			status:SetText("Fetching scoreboard data...")
		else
			status:SetText("Guildmates who run BullyTGD or Total Gnome Death")
		end

		refresh:SetEnabled(inGuild and not fetching and ns.GetScoreboardCooldown() == 0)
		list:SetRows(NumberRows(ns.GetScoreboard()), "No scoreboard data yet")
	end

	refresh:SetScript("OnClick", function()
		ns.RequestScoreboard()
		Refresh()
	end)

	return Refresh
end

-- Your rank in detail, and every rank there is
local function BuildRanks(panel)
	local RefreshHeader = CreateRankHeader(panel)

	local unique = CreateText(panel, "GameFontHighlight")
	unique:SetPoint("TOPLEFT", 16, -82)

	-- Both edges on the panel, so a long line is cut at its right edge
	local last = CreateText(panel, "GameFontHighlight")
	last:SetPoint("TOPLEFT", 16, -98)
	last:SetPoint("TOPRIGHT", -16, -98)

	-- Room for all 11 ranks without scrolling at the default window height: the
	-- panel is 366 high, and the list needs 24 for its headings, 220 for the
	-- rows and 4 below them
	local holder = CreateFrame("Frame", nil, panel)
	holder:SetPoint("TOPLEFT", 0, -116)
	holder:SetPoint("BOTTOMRIGHT")
	local list = CreateList(holder, {
		{title = "Rank", width = 230},
		{title = "Kills", width = 60, justify = "RIGHT"},
		{title = "Progress", width = 120}
	}, function(row)
		if (row.isCurrent) then
			return {ns.ColorMessage(CURRENT_RANK_COLOR, row.name), tostring(row.kills), ns.ColorMessage(CURRENT_RANK_COLOR, "Your rank")}
		elseif (row.isReached) then
			return {row.name, tostring(row.kills), ns.ColorMessage(REACHED_RANK_COLOR, "Reached")}
		end

		return {ns.ColorMessage(LOCKED_RANK_COLOR, row.name), tostring(row.kills), row.remaining .. " to go"}
	end)

	return function()
		local summary = ns.GetSummary()
		RefreshHeader(summary)
		list:SetRows(ns.GetRanks(), "")
		unique:SetText("Different gnomes killed: " .. summary.uniqueGnomes)
		local kill = summary.lastKill
		if (kill == nil) then
			last:SetText("No gnomes killed yet!")
		else
			local level = FormatLevel(kill.level)
			if (level ~= "") then
				level = " (" .. level .. ")"
			end

			last:SetText("Last kill: " .. ClassText(kill.victimClass, kill.victimName) .. level .. " by " .. ClassText(kill.killerClass, kill.killerName) .. ", " .. FormatAge(kill.time))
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
		list:SetRows(NumberRows(ns.GetTopVictims()), "No gnomes killed yet!")
	end
end

local function BuildLog(panel)
	local list = CreateList(panel, {
		{title = "When", width = 100},
		{title = "Killer", width = 130},
		{title = "Gnome", width = 130},
		{title = "Level", width = 40, justify = "RIGHT"}
	}, function(row)
		return {FormatDate(row.time), ClassText(row.killerClass, row.killerName), ClassText(row.victimClass, row.victimName), FormatLevel(row.level)}
	end)

	return function()
		list:SetRows(ns.GetLogEntries(), "No gnomes killed yet!")
	end
end

local function BuildOptions(panel)
	local heading = CreateText(panel, "GameFontNormalLarge")
	heading:SetPoint("TOPLEFT", 12, -12)
	heading:SetText("Options")

	local labels = {}
	for _, option in ipairs(ns.OPTIONS) do
		labels[option.key] = option.label
	end

	local checks = {}
	local function AddOptionCheck(option, index, y)
		-- A sub-option sits indented under its parent and is greyed out while the
		-- parent is off, as on the settings page
		local x = option.parent and 36 or 12
		local check = CreateCheck(panel, WINDOW_NAME .. "Option" .. index, option.label, x, y)
		check:SetScript("OnClick", function(self)
			ns.SetOption(option.key, self:GetChecked() and true or false)
		end)
		-- The tooltip also shows while the box is greyed out, to say why
		check:SetMotionScriptsWhileDisabled(true)
		check:SetScript("OnEnter", function(self)
			local text = option.tooltip
			if (not self:IsEnabled()) then
				text = text .. " Turn on " .. labels[option.parent] .. " to change this."
			end

			ShowTooltip(self, option.label, text)
		end)
		check:SetScript("OnLeave", HideTooltip)
		checks[option.key] = {check = check, parent = option.parent}
	end

	-- Troubleshooting options, such as debug mode, get their own section below
	local troubleshootingOptions = {}
	local y = -36
	for i, option in ipairs(ns.OPTIONS) do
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
		ns.RunTest()
	end)
	y = y - 46

	local troubleshooting = CreateText(panel, "GameFontNormalLarge")
	troubleshooting:SetPoint("TOPLEFT", 12, y)
	troubleshooting:SetText("Troubleshooting")
	y = y - 24

	for _, index in ipairs(troubleshootingOptions) do
		AddOptionCheck(ns.OPTIONS[index], index, y)
		y = y - 34
	end

	local lines = CreateText(panel, "GameFontHighlightSmall")
	lines:SetPoint("TOPLEFT", 18, y - 4)
	local clear = CreateFrame("Button", WINDOW_NAME .. "ClearDebug", panel, "UIPanelButtonTemplate")
	clear:SetSize(150, 22)
	clear:SetPoint("TOPLEFT", 200, y)
	clear:SetText("Delete saved lines")
	clear:SetScript("OnClick", function()
		ns.ClearDebugLog()
	end)

	return function()
		for key, entry in pairs(checks) do
			entry.check:SetChecked(ns.GetOption(key) and true or false)
			if (entry.parent ~= nil) then
				local usable = ns.GetOption(entry.parent) and true or false
				entry.check:SetEnabled(usable)
				entry.check.label:SetFontObject(usable and "GameFontHighlight" or "GameFontDisable")
			end
		end

		local count = ns.GetDebugLineCount()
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

-- The saved data in numbers, and the migration log. Only shown while debug
-- mode is on, see TABS.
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
		{"Debug lines", function(stats) return stats.debugLines .. " of " .. stats.debugLinesMax end},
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
		local stats = ns.GetDataStats()
		for i, row in ipairs(ROWS) do
			values[i]:SetText(row[2](stats))
		end

		list:SetRows(stats.migrations, "No migrations yet")
	end
end

-- onShow runs when the window opens on that tab and when the tab is picked.
-- debugOnly tabs only show while debug mode is on.
local TABS = {
	{key = "overview", label = "Overview", build = BuildOverview, onShow = function()
		-- Does nothing outside a guild or under 30 seconds after the last ask
		ns.RequestScoreboard()
	end},
	{key = "top", label = "Top gnomes", build = BuildTop},
	{key = "log", label = "Kill log", build = BuildLog},
	{key = "ranks", label = "Ranks", build = BuildRanks},
	{key = "options", label = "Options", build = BuildOptions},
	{key = "data", label = "Data", build = BuildData, debugOnly = true}
}

local function TabIndex(key)
	for i, definition in ipairs(TABS) do
		if (definition.key == key) then
			return i
		end
	end

	return nil
end

-- A text button for the tab column, with a highlight and a selected marker made
-- from plain colour textures, so it needs no art that Forever might lack.
local function CreateTabButton(parent, index, label)
	local button = CreateFrame("Button", WINDOW_NAME .. "Tab" .. index, parent)
	button:SetSize(TAB_WIDTH - 12, TAB_HEIGHT)
	button:SetPoint("TOPLEFT", 6, -6 - (index - 1) * (TAB_HEIGHT + 2))

	local selected = button:CreateTexture(nil, "BACKGROUND")
	selected:SetAllPoints()
	selected:SetColorTexture(1, 0.82, 0, 0.15)
	local marker = button:CreateTexture(nil, "ARTWORK")
	marker:SetPoint("TOPLEFT")
	marker:SetPoint("BOTTOMLEFT")
	marker:SetWidth(3)
	marker:SetColorTexture(1, 0.82, 0, 1)
	local highlight = button:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.08)

	local text = CreateText(button, "GameFontNormal")
	text:SetPoint("LEFT", 12, 0)
	text:SetText(label)

	function button:SetSelected(isSelected)
		selected:SetShown(isSelected)
		marker:SetShown(isSelected)
		if (isSelected) then
			text:SetFontObject("GameFontHighlight")
		else
			text:SetFontObject("GameFontNormal")
		end
	end

	return button
end

local SelectTab

local function RefreshWindow()
	if (window == nil or not window:IsShown()) then
		return
	end

	-- Debug-only tabs come and go with debug mode. One that was open moves to
	-- Options, where debug mode is turned back on.
	local debugOn = ns.GetOption("debug") and true or false
	for i, tab in ipairs(tabs) do
		if (TABS[i].debugOnly) then
			tab.button:SetShown(debugOn)
		end
	end

	if (TABS[selectedTab].debugOnly and not debugOn) then
		-- Refreshes the window again on the new tab
		SelectTab(TabIndex("options"))
		return
	end

	local summary = ns.GetSummary()
	window.subtitle:SetText(summary.rank.name .. ", " .. GnomesKilledText(summary.kills))
	tabs[selectedTab].Refresh()
end

-- When the window opens and when a tab is picked
local function OnTabShown()
	if (window == nil or not window:IsShown()) then
		return
	end

	local onShow = TABS[selectedTab].onShow
	if (onShow ~= nil) then
		onShow()
	end

	RefreshWindow()
end

function SelectTab(index)
	selectedTab = index
	for i, tab in ipairs(tabs) do
		tab.button:SetSelected(i == index)
		tab.panel:SetShown(i == index)
	end

	WindowState().tab = TABS[index].key
	OnTabShown()
end

-- The saved size, kept within the limits in case they changed since
local function SavedSize()
	local size = WindowState().size
	if (type(size) ~= "table" or type(size[1]) ~= "number" or type(size[2]) ~= "number") then
		return WINDOW_WIDTH, WINDOW_HEIGHT
	end

	return math.max(MIN_WINDOW_WIDTH, math.min(MAX_WINDOW_WIDTH, size[1])), math.max(MIN_WINDOW_HEIGHT, math.min(MAX_WINDOW_HEIGHT, size[2]))
end

local function SavePosition(frame)
	local point, _, relativePoint, x, y = frame:GetPoint()
	WindowState().point = {point, relativePoint, x, y}
end

local function Clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

-- The grip in the bottom right corner that resizes the window. It sizes the
-- window itself instead of using StartSizing, which made the window jump
-- bigger at every click. The size changes by exactly how far the mouse moved
-- since the button went down, so a click without moving changes nothing.
local function CreateResizeGrip(frame)
	local grip = CreateFrame("Button", WINDOW_NAME .. "Resize", frame)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -2, 2)
	-- Above the lists, so a scroll bar next to the corner can't take its clicks
	grip:SetFrameLevel(frame:GetFrameLevel() + 10)
	grip:SetNormalTexture(RESIZE_TEXTURE .. "Up")
	grip:SetHighlightTexture(RESIZE_TEXTURE .. "Highlight")
	grip:SetPushedTexture(RESIZE_TEXTURE .. "Down")

	-- Where the mouse and the window were when the button went down, nil
	-- while not sizing
	local start

	-- The mouse position in the window's own units
	local function Cursor()
		local x, y = GetCursorPosition()
		local scale = frame:GetEffectiveScale()
		return x / scale, y / scale
	end

	local function StopSizing()
		if (start == nil) then
			return
		end

		start = nil
		grip:SetScript("OnUpdate", nil)
		-- Sizing pins the window by its top left corner, so its place is saved again too
		SavePosition(frame)
		WindowState().size = {math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5)}
	end

	local function FollowCursor()
		-- In case the button came up without OnMouseUp reaching the grip
		if (not IsMouseButtonDown("LeftButton")) then
			StopSizing()
			return
		end

		local x, y = Cursor()
		-- Within the limits, and not past the right or bottom edge of the screen
		local maxWidth = math.max(MIN_WINDOW_WIDTH, math.min(MAX_WINDOW_WIDTH, UIParent:GetRight() - start.left))
		local maxHeight = math.max(MIN_WINDOW_HEIGHT, math.min(MAX_WINDOW_HEIGHT, start.top - UIParent:GetBottom()))
		frame:SetSize(Clamp(start.width + x - start.x, MIN_WINDOW_WIDTH, maxWidth), Clamp(start.height + start.y - y, MIN_WINDOW_HEIGHT, maxHeight))
	end

	grip:SetScript("OnMouseDown", function(_, mouseButton)
		if (mouseButton ~= "LeftButton" or start ~= nil) then
			return
		end

		-- Pinned by its top left corner, so the window grows to the right and
		-- down. A window placed by its middle would grow on every side.
		local left, top = frame:GetLeft(), frame:GetTop()
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
		local x, y = Cursor()
		start = {x = x, y = y, left = left, top = top, width = frame:GetWidth(), height = frame:GetHeight()}
		grip:SetScript("OnUpdate", FollowCursor)
	end)
	grip:SetScript("OnMouseUp", function(_, mouseButton)
		if (mouseButton == "LeftButton") then
			StopSizing()
		end
	end)
	-- Escape can close the window while the mouse button is still down. Hooked,
	-- so a handler the window template may have keeps running.
	frame:HookScript("OnHide", StopSizing)
end

local function CreateWindow()
	local frame = CreateFrame("Frame", WINDOW_NAME, UIParent, "PortraitFrameTemplate")
	-- Escape closes it like Blizzard's own windows
	table.insert(UISpecialFrames, WINDOW_NAME)
	frame:Hide()
	frame:SetSize(SavedSize())
	frame:SetFrameStrata("DIALOG")
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		SavePosition(self)
	end)
	frame:SetTitle("BullyTGD")
	frame:GetPortrait():SetTexture(ns.ICON)

	local saved = WindowState().point
	frame:ClearAllPoints()
	if (saved ~= nil) then
		frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
	else
		frame:SetPoint("CENTER")
	end

	frame.subtitle = CreateText(frame, "GameFontNormal")
	frame.subtitle:SetPoint("TOPLEFT", 70, -34)
	frame.subtitle:SetPoint("TOPRIGHT", -16, -34)

	local tabInset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
	tabInset:SetPoint("TOPLEFT", 10, -64)
	tabInset:SetPoint("BOTTOMLEFT", 10, 10)
	tabInset:SetWidth(TAB_WIDTH)

	local contentInset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
	contentInset:SetPoint("TOPLEFT", tabInset, "TOPRIGHT", 6, 0)
	contentInset:SetPoint("BOTTOMRIGHT", -10, 10)

	for i, definition in ipairs(TABS) do
		local panel = CreateFrame("Frame", nil, contentInset)
		panel:SetAllPoints()
		panel:Hide()
		local button = CreateTabButton(tabInset, i, definition.label)
		button:SetScript("OnClick", function()
			SelectTab(i)
		end)
		tabs[i] = {button = button, panel = panel, Refresh = definition.build(panel)}
	end

	CreateResizeGrip(frame)
	frame:SetScript("OnShow", OnTabShown)
	window = frame

	local index = 1
	for i, definition in ipairs(TABS) do
		if (definition.key == WindowState().tab) then
			index = i
		end
	end

	SelectTab(index)
end

function ns.ToggleWindow()
	if (not ns.IsReady()) then
		return
	end

	if (window == nil) then
		CreateWindow()
	end

	window:SetShown(not window:IsShown())
end

-- Minimap button, positioned the way LibDBIcon does it, so it also sits right
-- on square and partly square minimaps.
local MINIMAP_SHAPES = {
	["ROUND"] = {true, true, true, true},
	["SQUARE"] = {false, false, false, false},
	["CORNER-TOPLEFT"] = {false, false, false, true},
	["CORNER-TOPRIGHT"] = {false, false, true, false},
	["CORNER-BOTTOMLEFT"] = {false, true, false, false},
	["CORNER-BOTTOMRIGHT"] = {true, false, false, false},
	["SIDE-LEFT"] = {false, true, false, true},
	["SIDE-RIGHT"] = {true, false, true, false},
	["SIDE-TOP"] = {false, false, true, true},
	["SIDE-BOTTOM"] = {true, true, false, false},
	["TRICORNER-TOPLEFT"] = {false, true, true, true},
	["TRICORNER-TOPRIGHT"] = {true, false, true, true},
	["TRICORNER-BOTTOMLEFT"] = {true, true, false, true},
	["TRICORNER-BOTTOMRIGHT"] = {true, true, true, false}
}

local function PositionMinimapButton()
	local angle = math.rad(BullyTGDDB.minimapAngle or DEFAULT_MINIMAP_ANGLE)
	local x, y, quadrant = math.cos(angle), math.sin(angle), 1
	if (x < 0) then
		quadrant = quadrant + 1
	end

	if (y > 0) then
		quadrant = quadrant + 2
	end

	local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
	local quadrants = MINIMAP_SHAPES[shape] or MINIMAP_SHAPES["ROUND"]
	local width = Minimap:GetWidth() / 2 + MINIMAP_RADIUS_PADDING
	local height = Minimap:GetHeight() / 2 + MINIMAP_RADIUS_PADDING
	if (quadrants[quadrant]) then
		x, y = x * width, y * height
	else
		local diagonalWidth = math.sqrt(2 * width ^ 2) - 10
		local diagonalHeight = math.sqrt(2 * height ^ 2) - 10
		x = math.max(-width, math.min(x * diagonalWidth, width))
		y = math.max(-height, math.min(y * diagonalHeight, height))
	end

	minimapButton:ClearAllPoints()
	minimapButton:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function OnMinimapButtonDragUpdate()
	local centerX, centerY = Minimap:GetCenter()
	local cursorX, cursorY = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	cursorX, cursorY = cursorX / scale, cursorY / scale
	BullyTGDDB.minimapAngle = math.deg(math.atan2(cursorY - centerY, cursorX - centerX)) % 360
	PositionMinimapButton()
end

local function CreateMinimapButton()
	local button = CreateFrame("Button", MINIMAP_BUTTON_NAME, Minimap)
	button:SetSize(31, 31)
	-- Fixed, as LibDBIcon does, so minimap addons that re-level its children
	-- can't push the button behind others
	button:SetFrameStrata("MEDIUM")
	button:SetFixedFrameStrata(true)
	button:SetFrameLevel(8)
	button:SetFixedFrameLevel(true)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	-- The same art LibDBIcon uses: highlight, border, background and icon
	button:SetHighlightTexture(136477)

	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetTexture(136430)
	border:SetSize(50, 50)
	border:SetPoint("TOPLEFT")
	local background = button:CreateTexture(nil, "BACKGROUND")
	background:SetTexture(136467)
	background:SetSize(24, 24)
	background:SetPoint("CENTER")
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(ns.ICON)
	icon:SetSize(18, 18)
	icon:SetPoint("CENTER")

	button:SetScript("OnClick", function(_, mouseButton)
		if (mouseButton == "RightButton") then
			ns.OpenSettings()
		else
			ns.ToggleWindow()
		end
	end)
	button:SetScript("OnDragStart", function(self)
		self:LockHighlight()
		self:SetScript("OnUpdate", OnMinimapButtonDragUpdate)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
		self:UnlockHighlight()
	end)
	button:SetScript("OnEnter", function(self)
		local summary = ns.GetSummary()
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText("BullyTGD", 1, 1, 1)
		GameTooltip:AddLine(GnomesKilledText(summary.kills) .. ", " .. summary.rank.name)
		GameTooltip:AddLine("Left-click to open, right-click for settings, drag to move", 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", HideTooltip)

	minimapButton = button
end

local function UpdateMinimapButton()
	local wanted = ns.GetOption("minimap") and true or false
	if (wanted and minimapButton == nil) then
		CreateMinimapButton()
		-- Again once everything has loaded, for addons that reshape the minimap
		C_Timer.After(1, PositionMinimapButton)
	end

	if (minimapButton ~= nil) then
		minimapButton:SetShown(wanted)
		if (wanted) then
			PositionMinimapButton()
		end
	end
end

ns.RegisterCallback(function(what)
	if (what == "loaded" or what == "options") then
		UpdateMinimapButton()
	end

	RefreshWindow()
end)
