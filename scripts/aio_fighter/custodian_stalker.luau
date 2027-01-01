--!strict
local Monster = require("./monster")

local CustodianStalker: Monster.Monster = {
	setting = "Custodian stalkers (Stalker Den)",
	key = "custodian_stalker",
	npc = "Juvenile custodian stalker",
	styles = {},
	quest = "Shadows of Custodia",
	slayer = 54,
	task = 126,
	rivals = true,
	loot_by_worth = true,
	flick_every_tick = true,
	finisher = { health = 45, protection = "protect_from_magic" },
	spot = { x = 1323, y = 9735, plane = 0, reach = 8 },
	safespot = nil,
	refuge = nil,
	entrance = { id = 56439, option = "Enter", x = 1296, y = 3375, plane = 0, near = 4 },
	shortcut = {
		agility = 59,
		passage = { id = 57279, option = "Squeeze-through", x = 1324, y = 3363, plane = 0, near = 3 },
	},
	legs = {
		{
			area = { x1 = 1240, y1 = 9725, x2 = 1345, y2 = 9830, plane = 0 },
			dangerous = true,
			onward = nil,
			back = { id = 56440, option = "Exit", x = 1296, y = 9767, plane = 0, near = 8 },
		},
	},
	reserve = 0,
	hazards = {},
	notable = {},
}

return CustodianStalker
