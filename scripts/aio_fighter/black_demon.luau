--!strict
local Monster = require("./monster")

local BlackDemon: Monster.Monster = {
	setting = "Black demons (Catacombs of Kourend)",
	creature = nil,
	key = "black_demon",
	npc = "Black demon",
	shooters = "Lesser demon",
	styles = {},
	quest = nil,
	slayer = 1,
	task = 30,
	rivals = true,
	loot_by_worth = true,
	flick_every_tick = true,
	spot = { x = 1720, y = 10085, plane = 0, reach = 9 },
	safespot = nil,
	refuge = nil,
	entrance = { id = 27785, option = "Investigate", x = 1639, y = 3673, plane = 0, near = 4 },
	legs = {
		{
			area = { x1 = 1590, y1 = 9980, x2 = 1745, y2 = 10115, plane = 0 },
			dangerous = true,
			onward = nil,
			back = { id = 28894, option = "Climb-up", x = 1666, y = 10050, plane = 0, near = 8 },
		},
	},
	reserve = 0,
	hazards = {},
	notable = { "dragon med helm", "shield left half", "dragon spear" },
	always_loot = { "ancient shard", "dark totem base", "dark totem middle", "dark totem top" },
}

return BlackDemon
