local _, ns = ...
local Options, Data, Display, UI, Widgets = ns.Options, ns.Data, ns.Display, ns.UI, ns.Widgets

local MINIMAP_BUTTON_NAME = "BullyTGDMinimapButton"
local DEFAULT_MINIMAP_ANGLE = 225
local MINIMAP_RADIUS_PADDING = 5

local minimapButton = nil

local GnomesKilledText = Display.GnomesKilledText
local HideTooltip = Widgets.HideTooltip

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
	button:SetFrameStrata("MEDIUM")
	button:SetFixedFrameStrata(true)
	button:SetFrameLevel(8)
	button:SetFixedFrameLevel(true)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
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
			UI.OpenSettings()
		else
			UI.ToggleWindow()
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
		local summary = Data.GetSummary()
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
	local wanted = Options.Get("minimap") and true or false
	if (wanted and minimapButton == nil) then
		CreateMinimapButton()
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
end)
