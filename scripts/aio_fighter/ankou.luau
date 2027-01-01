--!strict
local BlackDemon = require("./black_demon")
local Monster = require("./monster")

local Ankou: Monster.Monster = {
	setting = "Ankous",
	pick = { field = "ankou_place", option = "Catacombs of Kourend" },
	key = "ankou",
	npc = "Ankou",
	styles = {},
	quest = nil,
	slayer = 1,
	task = 79,
	rivals = true,
	loot_by_worth = true,
	flick_every_tick = true,
	spot = { x = 1642, y = 9994, plane = 0, reach = 9 },
	safespot = nil,
	refuge = nil,
	entrance = BlackDemon.entrance,
	legs = BlackDemon.legs,
	reserve = 0,
	hazards = {},
	notable = { "dragon med helm", "shield left half", "dragon spear" },
	always_loot = BlackDemon.always_loot,
}

return Ankou
