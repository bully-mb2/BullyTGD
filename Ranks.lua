local _, ns = ...
local Ranks = ns.Ranks

local RANKS = {
	{kills = 0, name = "Novice Gnome Killer"},
	{kills = 10, name = "Upstart Gnome Destroyer"},
	{kills = 50, name = "Part-time Gnome Demolisher"},
	{kills = 100, name = "Gnome Murdering Aspirant"},
	{kills = 250, name = "Gnome Killing Cultist"},
	{kills = 500, name = "Master Gnome Killer"},
	{kills = 1000, name = "Total Gnome Death Enjoyer"},
	{kills = 1500, name = "Gnome Eviscerating Machine"},
	{kills = 2500, name = "Gnomist, Destroyer of Gnomes"},
	{kills = 5000, name = "Gnome Murdering Messiah"},
	{kills = 10000, name = "Sick in the head"}
}

function Ranks.ForKills(kills)
	local current = RANKS[1]
	for _, rank in ipairs(RANKS) do
		if (kills < rank.kills) then
			return current, rank
		end

		current = rank
	end

	return current, nil
end

function Ranks.GetAll()
	return RANKS
end
