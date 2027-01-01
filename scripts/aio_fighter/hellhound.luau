--!strict
local Monster = require("./monster")

local Hellhound: Monster.Monster = {
	setting = "Hellhounds",
	pick = { field = "hellhound_place", option = "Stronghold Slayer Cave (slayer task)" },
	key = "hellhound",
	npc = "Hellhound",
	styles = {},
	quest = nil,
	slayer = 1,
	task = 31,
	task_only = true,
	loot_by_worth = true,
	flick_every_tick = true,
	spot = { x = 2413, y = 9799, plane = 0, reach = 16 },
	safespot = nil,
	refuge = nil,
	entrance = { id = 26709, option = "Enter", x = 2430, y = 3424, plane = 0, near = 4 },
	legs = {
		{
			area = { x1 = 2385, y1 = 9765, x2 = 2480, y2 = 9845, plane = 0 },
			dangerous = true,
			onward = nil,
			back = { id = 27257, option = "Use", x = 2429, y = 9824, plane = 0, near = 8 },
		},
	},
	reserve = 0,
	hazards = {},
	notable = { "smouldering stone" },
}

local Safespotted: Monster.Monster = table.clone(Hellhound)
Safespotted.travel_protection = "protect_from_melee"
Safespotted.safespot = {
	room = { x1 = 2408, y1 = 9784, x2 = 2423, y2 = 9807, plane = 0 },
	stands = {
		{ x = 2421, y = 9804, plane = 0 },
		{ x = 2422, y = 9804, plane = 0 },
		{ x = 2409, y = 9793, plane = 0 },
		{ x = 2410, y = 9792, plane = 0 },
		{ x = 2410, y = 9791, plane = 0 },
		{ x = 2415, y = 9791, plane = 0 },
	},
	lures = {},
	anywhere = true,
	lane = nil,
	range = 3,
	protection = nil,
}
Hellhound.when_safespotting = Safespotted

return Hellhound
