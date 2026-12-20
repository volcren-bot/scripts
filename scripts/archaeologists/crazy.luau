--!strict
local Deranged = require("./deranged")

type Tile = Deranged.Tile
type Box = Deranged.Box

local NAME = "Crazy Archaeologist"

local SPAWN: Tile = { x = 2977, y = 3702, plane = 0 }
local ARENA: Box = { x1 = 2965, y1 = 3690, x2 = 2990, y2 = 3714 }
local ARRIVE_NEAR = 3

local function in_box(x: number, y: number, box: Box): boolean
	return x >= box.x1 and x <= box.x2 and y >= box.y1 and y <= box.y2
end

local Crazy: Deranged.Archaeologist = {
	setting = "Crazy",
	name = NAME,
	npc = "Crazy archaeologist",
	loot_setting = "crazy_loot",
	special_text = "rain of knowledge",
	kill_count_text = "Your Crazy Archaeologist kill count is",
	wilderness = true,
	arena = ARENA,
	arena_seed = { x = SPAWN.x, y = SPAWN.y },
	arena_centre = SPAWN,
	arena_radius = 12,
	wait_tiles = {
		{ x = 2972, y = 3702 },
		{ x = 2982, y = 3702 },
		{ x = 2977, y = 3697 },
		{ x = 2977, y = 3707 },
		{ x = 2972, y = 3698 },
		{ x = 2982, y = 3706 },
		{ x = 2972, y = 3706 },
		{ x = 2982, y = 3698 },
	},
	trip = {},
	walk_exclude = {},
	inside = function(p: Tile): boolean
		return p.plane == 0 and in_box(p.x, p.y, ARENA)
	end,
	on_route = function(_p: Tile): boolean
		return false
	end,
	at_entrance = function(_p: Tile): boolean
		return false
	end,
	travel = function(walk: Deranged.Walk): boolean
		return walk(SPAWN, ARRIVE_NEAR)
	end,
	step = function(_me: Tile, walk: Deranged.Walk): boolean
		return walk(SPAWN, ARRIVE_NEAR)
	end,
	cross = function(): boolean
		return false
	end,
}

return Crazy
