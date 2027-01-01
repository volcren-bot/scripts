--!strict
local Hellhound = require("./hellhound")
local Monster = require("./monster")

local AberrantSpectre: Monster.Monster = {
	setting = "Aberrant spectres",
	pick = { field = "aberrant_spectre_place", option = "Stronghold Slayer Cave (slayer task)" },
	key = "aberrant_spectre",
	npc = "Aberrant spectre",
	superior = "Abhorrent spectre",
	styles = {},
	quest = nil,
	slayer = 60,
	task = 41,
	task_only = true,
	rivals = true,
	loot_by_worth = true,
	flick_every_tick = true,
	spot = { x = 2452, y = 9787, plane = 0, reach = 14 },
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
		"mystic robe bottom (dark)",
		"shield left half",
		"dragon spear",
	},
}

return AberrantSpectre
