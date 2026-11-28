local _, ns = ...
local Data, Debug, Options = ns.Data, ns.Debug, ns.Options

local OPTIONS = {
	{
		key = "report",
		default = true,
		label = "Report kills",
		tooltip = "Print a message in chat for every gnome you or your party kill.",
		help = "Toggle kill messages",
		on = "Now reporting gnome kills",
		off = "Now no longer reporting gnome kills"
	},
	{
		key = "popup",
		default = true,
		label = "Show popups",
		tooltip = "Show kills and rank-ups as a raid warning in the middle of the screen.",
		help = "Toggle popup messages everywhere",
		on = "Now showing popups",
		off = "Now no longer showing popups"
	},
	{
		key = "instance",
		default = false,
		label = "Popups in instances",
		tooltip = "Also show popups in dungeons, raids and battlegrounds.",
		help = "Toggle popup messages in instances such as dungeons, raids and battlegrounds",
		on = "Now showing popups in instances",
		off = "Now no longer showing popups in instances",
		parent = "popup"
	},
	{
		key = "minimap",
		default = false,
		label = "Minimap button",
		tooltip = "Show a BullyTGD button on the minimap. Left-click it to open the window, right-click it for these settings, and drag it to move it.",
		help = "Toggle the minimap button",
		on = "Now showing the minimap button",
		off = "Now hiding the minimap button"
	},
	{
		key = "debug",
		default = false,
		label = "Debug mode",
		tooltip = "Print the kill events the game sends, and save the ones for players so they can be read from the saved variables after a /reload. Mob kills are only printed. Stays on until you turn it off. The same as /tgd debug.",
		help = "Print the kill events the game sends and save the ones for players, for troubleshooting. Stays on until you turn it off",
		troubleshooting = true
	}
}

local OPTIONS_BY_KEY = {}
for _, option in ipairs(OPTIONS) do
	OPTIONS_BY_KEY[option.key] = option
end

Options.OPTIONS = OPTIONS
Options.OPTIONS_BY_KEY = OPTIONS_BY_KEY

local optionSettings = {}

function Options.Get(key)
	return BullyTGDDB.options[key]
end

function Options.OnChanged()
	Data.MarkAccountWritten()
	Debug.Sync()
	ns.Notify("options")
end

function Options.Set(key, value)
	local setting = optionSettings[key]
	if (setting ~= nil) then
		setting:SetValue(value)
		return
	end

	BullyTGDDB.options[key] = value
	Options.OnChanged()
end

function Options.BindSetting(key, setting)
	optionSettings[key] = setting
end
