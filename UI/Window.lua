local _, ns = ...
local Options, Data, Display, UI, Pages, Widgets = ns.Options, ns.Data, ns.Display, ns.UI, ns.Pages, ns.Widgets

local WINDOW_NAME, TAB_WIDTH = Widgets.WINDOW_NAME, Widgets.TAB_WIDTH
local WINDOW_WIDTH = 640
local WINDOW_HEIGHT = 440
local MIN_WINDOW_WIDTH = WINDOW_WIDTH
local MIN_WINDOW_HEIGHT = 380
local MAX_WINDOW_WIDTH = 1200
local MAX_WINDOW_HEIGHT = 900

local window = nil
local tabs = {}
local selectedTab = 1

local TABS = Pages.TABS
local GnomesKilledText = Display.GnomesKilledText
local CreateText, CreateTabButton = Widgets.CreateText, Widgets.CreateTabButton

local function WindowState()
	if (BullyTGDDB.window == nil) then
		BullyTGDDB.window = {}
	end

	return BullyTGDDB.window
end

local function TabIndex(key)
	for i, definition in ipairs(TABS) do
		if (definition.key == key) then
			return i
		end
	end

	return nil
end

local SelectTab

local function RefreshWindow()
	if (window == nil or not window:IsShown()) then
		return
	end

	local debugOn = Options.Get("debug") and true or false
	for i, tab in ipairs(tabs) do
		if (TABS[i].debugOnly) then
			tab.button:SetShown(debugOn)
		end
	end

	if (TABS[selectedTab].debugOnly and not debugOn) then
		SelectTab(TabIndex("options"))
		return
	end

	local summary = Data.GetSummary()
	window.subtitle:SetText(summary.rank.name .. ", " .. GnomesKilledText(summary.kills))
	tabs[selectedTab].Refresh()
end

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

local function Clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

local function SavedSize()
	local size = WindowState().size
	if (type(size) ~= "table" or type(size[1]) ~= "number" or type(size[2]) ~= "number") then
		return WINDOW_WIDTH, WINDOW_HEIGHT
	end

	return Clamp(size[1], MIN_WINDOW_WIDTH, MAX_WINDOW_WIDTH), Clamp(size[2], MIN_WINDOW_HEIGHT, MAX_WINDOW_HEIGHT)
end

local function SavePosition(frame)
	local point, _, relativePoint, x, y = frame:GetPoint()
	WindowState().point = {point, relativePoint, x, y}
end

local function CreateResizeGrip(frame)
	local grip = CreateFrame("Button", WINDOW_NAME .. "Resize", frame, "PanelResizeButtonTemplate")
	grip:SetPoint("BOTTOMRIGHT", -2, 2)
	grip:SetFrameLevel(frame:GetFrameLevel() + 10)
	frame:SetResizable(true)
	grip:Init(frame, MIN_WINDOW_WIDTH, MIN_WINDOW_HEIGHT, MAX_WINDOW_WIDTH, MAX_WINDOW_HEIGHT)
	grip:SetOnResizeStoppedCallback(function()
		SavePosition(frame)
		WindowState().size = {math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5)}
	end)
	frame:HookScript("OnHide", function()
		if (grip:IsActive()) then
			grip:OnMouseUp()
		end
	end)
end

local function CreateWindow()
	local frame = CreateFrame("Frame", WINDOW_NAME, UIParent, "PortraitFrameTemplate")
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

	SelectTab(TabIndex(WindowState().tab) or 1)
end

function UI.ToggleWindow()
	if (not ns.IsReady()) then
		return
	end

	if (window == nil) then
		CreateWindow()
	end

	window:SetShown(not window:IsShown())
end

function UI.OpenSettings()
	if (not Options.OpenSettings()) then
		Display.Print("The settings panel isn't available, use /tgd opt instead")
	end
end

function BullyTGD_OnAddonCompartmentClick(_, mouseButton)
	if (mouseButton == "RightButton") then
		UI.OpenSettings()
	else
		UI.ToggleWindow()
	end
end

ns.RegisterCallback(RefreshWindow)
