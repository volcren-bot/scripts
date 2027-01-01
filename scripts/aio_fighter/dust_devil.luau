--!strict
local BlackDemon = require("./black_demon")
local Monster = require("./monster")

local DustDevil: Monster.Monster = {
	setting = "Dust devils (Catacombs of Kourend)",
	key = "dust_devil",
	npc = "Dust devil",
	superior = "Choke devil",
	styles = {},
	quest = nil,
	slayer = 65,
	task = 49,
	rivals = true,
	loot_by_worth = true,
	passive = true,
	burst = {
		book = "ancient",
		spell = "Ice Burst",
		room = { x1 = 1701, y1 = 10003, x2 = 1722, y2 = 10025, plane = 0 },
		pack = 8,
		hitpoints = 130,
	},
	drops = {
		alch = 2000,
		skipped = { "black knife", "fire rune", "earth rune", "black d'hide vambraces", "red d'hide vambraces" },
	},
	spot = { x = 1712, y = 10016, plane = 0, reach = 10 },
	safespot = nil,
	refuge = nil,
	entrance = BlackDemon.entrance,
	legs = BlackDemon.legs,
	reserve = 0,
	hazards = {},
	notable = { "dragon chainbody", "dust battlestaff", "dragon med helm", "shield left half", "dragon spear" },
	always_loot = BlackDemon.always_loot,
}

return DustDevil
