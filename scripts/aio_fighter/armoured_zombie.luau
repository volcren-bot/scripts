--!strict
local Monster = require("./monster")

local ArmouredZombie: Monster.Monster = {
	setting = "Armoured zombie (Zemouregal's Base)",
	creature = nil,
	key = "armoured_zombie",
	npc = "Armoured zombie",
	styles = {
		melee = { 12720, 12721, 12722, 12723, 12724 },
		ranged = { 12725, 12726, 12727, 12728, 12729 },
	},
	quest = "Defender of Varrock",
	slayer = 1,
	task = 10,
	spot = { x = 3561, y = 4556, plane = 0, reach = 7 },
	safespot = nil,
	refuge = nil,
	entrance = { id = 50689, option = "Enter", x = 3343, y = 3515, plane = 0, near = 4 },
	legs = {
		{
			area = { x1 = 3515, y1 = 4545, x2 = 3580, y2 = 4612, plane = 0 },
			dangerous = true,
			onward = nil,
			back = { id = 50143, option = "Climb-up", x = 3559, y = 4552, plane = 0, near = 12 },
		},
	},
	reserve = 0,
	hazards = {},
	notable = { "broken zombie axe", "zombie champion scroll" },
}

return ArmouredZombie
