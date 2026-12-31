--!strict
local Monster = require("./monster")

local Kalphite: Monster.Monster = {
	setting = "Kalphite workers (Kalphite Cave, slayer task)",
	creature = nil,
	key = "kalphite",
	npc = "Kalphite Worker",
	styles = {},
	quest = nil,
	slayer = 1,
	task = 53,
	task_only = true,
	rivals = true,
	loot_by_worth = true,
	flick_every_tick = true,
	passive = true,
	spot = { x = 3324, y = 9503, plane = 0, reach = 10 },
	safespot = nil,
	refuge = nil,
	entrance = { id = 30180, option = "Enter", x = 3321, y = 3122, plane = 0, near = 4 },
	legs = {
		{
			area = { x1 = 3290, y1 = 9465, x2 = 3415, y2 = 9550, plane = 0 },
			dangerous = true,
			onward = nil,
			back = { id = 26712, option = "Use", x = 3305, y = 9497, plane = 0, near = 8 },
		},
	},
	reserve = 0,
	hazards = {},
	notable = {},
}

return Kalphite
