--!strict
local Monster = require("./monster")

local LIGHTS = {
	32,
	33,
	594,
	4524,
	4531,
	4534,
	4539,
	4550,
	4702,
	9065,
	5013,
	9804,
	9805,
	13137,
	13138,
	13139,
	13140,
	13280,
	13342,
	20720,
	29777,
	26824,
	26826,
	26828,
	26830,
	26832,
	26834,
	26836,
	26838,
	26840,
	26842,
	26844,
	26846,
	26848,
}

local CaveHorror: Monster.Monster = {
	setting = "Cave horrors (Mos Le'Harmless Cave)",
	creature = nil,
	key = "cave_horror",
	npc = "Cave horror",
	superior = "Cave abomination",
	styles = {},
	quest = "Cabin Fever",
	slayer = 58,
	task = 80,
	loot_by_worth = true,
	flick_every_tick = true,
	carried = { ids = LIGHTS, name = "lit light source" },
	spot = { x = 3724, y = 9391, plane = 0, reach = 14 },
	safespot = nil,
	refuge = nil,
	bank = { x = 3680, y = 2982, plane = 0 },
	entrance = {
		id = 3650,
		option = "Enter",
		x = 3749,
		y = 2973,
		plane = 0,
		near = 4,
		confirm = "Yes, I am not afraid to be killed in nasty ways.",
	},
	legs = {
		{
			area = { x1 = 3712, y1 = 9344, x2 = 3839, y2 = 9471, plane = 0 },
			dangerous = true,
			onward = nil,
			back = { id = 5553, option = "Exit", x = 3748, y = 9373, plane = 0, near = 8 },
		},
	},
	reserve = 0,
	hazards = {},
	notable = { "mist battlestaff", "dust battlestaff", "eternal gem", "imbued heart", "black mask (10)" },
	always_loot = { "teak logs", "limpwurt root" },
}

local Safespotted: Monster.Monster = table.clone(CaveHorror)
Safespotted.travel_protection = "protect_from_melee"
Safespotted.safespot = {
	room = { x1 = 3796, y1 = 9426, x2 = 3834, y2 = 9462, plane = 0 },
	stands = {
		{ x = 3816, y = 9444, plane = 0 },
		{ x = 3815, y = 9449, plane = 0 },
		{ x = 3815, y = 9448, plane = 0 },
	},
	lures = {},
	anywhere = true,
	lane = nil,
	range = 3,
	protection = nil,
}
CaveHorror.when_safespotting = Safespotted

return CaveHorror
