--!strict
local Monster = require("./monster")

local BlueDragon: Monster.Monster = {
	setting = "Blue dragons (Myths' Guild)",
	key = "blue_dragon",
	npc = "Blue dragon",
	styles = {},
	quest = "Dragon Slayer II",
	slayer = 1,
	task = 25,
	rivals = true,
	loot_by_worth = true,
	flick_every_tick = true,
	special = 50,
	prays_fighting = true,
	leave_hitpoints = 30,
	altar = { id = 31624, option = "Pray-at", x = 2456, y = 2842, plane = 2, near = 3 },
	altar_teleport = "Mythical cape",
	spot = { x = 1931, y = 8977, plane = 1, reach = 13 },
	safespot = nil,
	refuge = nil,
	entrance = { id = 31626, option = "Enter", x = 2457, y = 2849, plane = 0, near = 4 },
	legs = {
		{
			area = { x1 = 1900, y1 = 8950, x2 = 1965, y2 = 9020, plane = 1 },
			dangerous = true,
			onward = nil,
			back = { id = 32205, option = "Climb-up", x = 1936, y = 9009, plane = 1, near = 4 },
		},
	},
	reserve = 0,
	hazards = {},
	notable = { "shield left half", "dragon spear" },
	fills_a_slot = true,
	never_loot = { "coins", "water rune" },
	always_loot = { "blue dragonhide", "dragon bones" },
}

return BlueDragon
