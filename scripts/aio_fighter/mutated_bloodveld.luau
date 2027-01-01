--!strict
local BlackDemon = require("./black_demon")
local Bloodveld = require("./bloodveld")
local Monster = require("./monster")

local MutatedBloodveld: Monster.Monster = {
	setting = "Bloodvelds",
	pick = { field = "bloodveld_place", option = "Catacombs of Kourend (mutated)" },
	key = "mutated_bloodveld",
	npc = "Mutated Bloodveld",
	superior = "Insatiable mutated Bloodveld",
	styles = {},
	quest = nil,
	slayer = 50,
	task = 48,
	rivals = true,
	loot_by_worth = true,
	flick_every_tick = true,
	passive = true,
	spot = { x = 1630, y = 10032, plane = 0, reach = 8 },
	safespot = nil,
	refuge = nil,
	entrance = BlackDemon.entrance,
	legs = BlackDemon.legs,
	reserve = 0,
	hazards = {},
	notable = Bloodveld.notable,
	always_loot = BlackDemon.always_loot,
}

return MutatedBloodveld
