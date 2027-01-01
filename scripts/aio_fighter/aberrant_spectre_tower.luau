--!strict
local AberrantSpectre = require("./aberrant_spectre")
local Monster = require("./monster")

local AberrantSpectreTower: Monster.Monster = table.clone(AberrantSpectre)
AberrantSpectreTower.pick = { field = "aberrant_spectre_place", option = "Slayer Tower" }
AberrantSpectreTower.key = "aberrant_spectre_tower"
AberrantSpectreTower.task_only = nil
AberrantSpectreTower.spot = { x = 3415, y = 3543, plane = 1, reach = 8 }
AberrantSpectreTower.entrance = { id = 2114, option = "Climb-up", x = 3438, y = 3538, plane = 0, near = 2 }
AberrantSpectreTower.shortcut = {
	agility = 61,
	passage = { id = 16537, option = "Climb-up", x = 3422, y = 3549, plane = 0, near = 3 },
}
AberrantSpectreTower.legs = {
	{
		area = { x1 = 3405, y1 = 3531, x2 = 3447, y2 = 3554, plane = 1 },
		dangerous = true,
		onward = nil,
		back = { id = 2118, option = "Climb-down", x = 3434, y = 3537, plane = 1, near = 4 },
	},
}

return AberrantSpectreTower
