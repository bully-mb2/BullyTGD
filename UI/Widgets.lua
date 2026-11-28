local _, ns = ...
local Widgets = ns.Widgets

local WINDOW_NAME = "BullyTGDFrame"
local TAB_WIDTH = 150
local TAB_HEIGHT = 26
local ROW_HEIGHT = 20

local function CreateText(parent, fontObject, justify, layer)
	local text = parent:CreateFontString(nil, layer or "ARTWORK", fontObject or "GameFontHighlight")
	text:SetJustifyH(justify or "LEFT")
	text:SetWordWrap(false)
	return text
end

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

Widgets.WINDOW_NAME = WINDOW_NAME
Widgets.TAB_WIDTH = TAB_WIDTH
Widgets.CreateText = CreateText
Widgets.CreateCheck = CreateCheck
Widgets.ShowTooltip = ShowTooltip
Widgets.HideTooltip = HideTooltip
Widgets.CreateList = CreateList
Widgets.CreateTabButton = CreateTabButton
