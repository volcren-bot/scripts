--!strict
local AberrantSpectre = require("./aberrant_spectre")
local BlackDemon = require("./black_demon")
local Monster = require("./monster")

local DeviantSpectre: Monster.Monster = {
	setting = "Aberrant spectres",
	pick = { field = "aberrant_spectre_place", option = "Catacombs of Kourend (deviant)" },
	key = "deviant_spectre",
	npc = "Deviant spectre",
	superior = "Repugnant spectre",
	styles = {},
	quest = nil,
	slayer = 60,
	task = 41,
	rivals = true,
	loot_by_worth = true,
	flick_every_tick = true,
	spot = { x = 1606, y = 10011, plane = 0, reach = 8 },
	safespot = nil,
	refuge = nil,
	entrance = BlackDemon.entrance,
	legs = BlackDemon.legs,
	reserve = 0,
	hazards = {},
	notable = AberrantSpectre.notable,
	always_loot = BlackDemon.always_loot,
}

return DeviantSpectre
