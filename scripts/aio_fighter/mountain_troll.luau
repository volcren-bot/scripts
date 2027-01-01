--!strict
local Monster = require("./monster")

local CAMP: Monster.Passage = { id = 0, option = "", x = 1243, y = 3511, plane = 0, near = 5 }

local MountainTroll: Monster.Monster = {
	setting = "Mountain trolls (Mount Quidamortem)",
	key = "mountain_troll",
	npc = "Mountain troll",
	styles = {},
	quest = nil,
	slayer = 1,
	task = 18,
	rivals = true,
	loot_by_worth = true,
	flick_every_tick = true,
	outdoors = true,
	special = 50,
	spot = { x = 1241, y = 3516, plane = 0, reach = 13 },
	safespot = nil,
	refuge = nil,
	bank = { x = 1255, y = 3571, plane = 0 },
	entrance = CAMP,
	legs = {
		{
			area = { x1 = 1224, y1 = 3500, x2 = 1256, y2 = 3532, plane = 0 },
			dangerous = true,
			onward = nil,
			back = CAMP,
		},
	},
	reserve = 0,
	hazards = {},
	notable = {},
}

return MountainTroll
