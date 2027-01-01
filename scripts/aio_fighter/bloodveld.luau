--!strict
local Hellhound = require("./hellhound")
local Monster = require("./monster")

local Bloodveld: Monster.Monster = {
	setting = "Bloodvelds",
	pick = { field = "bloodveld_place", option = "Stronghold Slayer Cave (slayer task)" },
	key = "bloodveld",
	npc = "Bloodveld",
	superior = "Insatiable Bloodveld",
	styles = {},
	quest = nil,
	slayer = 50,
	task = 48,
	task_only = true,
	loot_by_worth = true,
	flick_every_tick = true,
	passive = true,
	spot = { x = 2443, y = 9819, plane = 0, reach = 16 },
	safespot = nil,
	refuge = nil,
	entrance = Hellhound.entrance,
	legs = Hellhound.legs,
	reserve = 0,
	hazards = {},
	notable = {
		"mist battlestaff",
		"dust battlestaff",
		"eternal gem",
		"imbued heart",
		"shield left half",
		"dragon spear",
	},
}

local Safespotted: Monster.Monster = table.clone(Bloodveld)
Safespotted.safespot = {
	room = { x1 = 2428, y1 = 9813, x2 = 2456, y2 = 9832, plane = 0 },
	stands = {
		{ x = 2444, y = 9818, plane = 0 },
		{ x = 2444, y = 9819, plane = 0 },
		{ x = 2442, y = 9819, plane = 0 },
		{ x = 2441, y = 9818, plane = 0 },
		{ x = 2435, y = 9829, plane = 0 },
		{ x = 2449, y = 9828, plane = 0 },
	},
	lures = {},
	anywhere = true,
	lane = nil,
	range = 3,
	protection = nil,
}
Bloodveld.when_safespotting = Safespotted

return Bloodveld
