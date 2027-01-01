--!strict
local Hellhound = require("./hellhound")
local Monster = require("./monster")

local FireGiant: Monster.Monster = {
	setting = "Fire giants",
	pick = { field = "fire_giant_place", option = "Stronghold Slayer Cave (slayer task)" },
	key = "fire_giant",
	npc = "Fire giant",
	styles = {},
	quest = nil,
	slayer = 1,
	task = 16,
	task_only = true,
	loot_by_worth = true,
	flick_every_tick = true,
	spot = { x = 2406, y = 9778, plane = 0, reach = 12 },
	safespot = nil,
	refuge = nil,
	entrance = Hellhound.entrance,
	legs = Hellhound.legs,
	reserve = 0,
	hazards = {},
	notable = { "giant champion scroll", "dragon med helm", "shield left half", "dragon spear" },
}

local Safespotted: Monster.Monster = table.clone(FireGiant)
Safespotted.travel_protection = "protect_from_melee"
Safespotted.safespot = {
	room = { x1 = 2397, y1 = 9769, x2 = 2418, y2 = 9786, plane = 0 },
	stands = {
		{ x = 2406, y = 9778, plane = 0 },
		{ x = 2405, y = 9778, plane = 0 },
		{ x = 2407, y = 9778, plane = 0 },
	},
	lures = {},
	anywhere = true,
	lane = nil,
	range = 3,
	protection = nil,
}
FireGiant.when_safespotting = Safespotted

return FireGiant
