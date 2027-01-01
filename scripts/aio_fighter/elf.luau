--!strict
local Monster = require("./monster")

local GROVE: Monster.Passage = { id = 0, option = "", x = 2337, y = 3176, plane = 0, near = 4 }

local Elf: Monster.Monster = {
	setting = "Elf warriors (Lletya)",
	key = "elf",
	npc = "Elf Warrior",
	styles = {},
	quest = "Mourning's End Part I",
	slayer = 1,
	task = 56,
	rivals = true,
	loot_by_worth = true,
	flick_every_tick = true,
	passive = true,
	outdoors = true,
	spot = { x = 2337, y = 3177, plane = 0, reach = 14 },
	safespot = nil,
	refuge = nil,
	bank = { x = 2353, y = 3164, plane = 0 },
	entrance = GROVE,
	legs = {
		{
			area = { x1 = 2318, y1 = 3158, x2 = 2347, y2 = 3190, plane = 0 },
			dangerous = false,
			onward = nil,
			back = GROVE,
		},
		{
			area = { x1 = 2348, y1 = 3168, x2 = 2352, y2 = 3190, plane = 0 },
			dangerous = false,
			onward = nil,
			back = GROVE,
		},
	},
	reserve = 0,
	hazards = {},
	notable = { "enhanced crystal teleport seed" },
	always_loot = { "crystal teleport seed", "teleport crystal (1)" },
}

return Elf
