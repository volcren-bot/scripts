--!strict
local Host = require("@volcren/host")
local Log = require("@volcren/log")
local Objects = require("@volcren/objects")
local Random = require("@volcren/random")
local Walker = require("@volcren/walker")

export type Tile = { x: number, y: number, plane: number }
export type Box = { x1: number, y1: number, x2: number, y2: number }
export type Walk = (tile: Tile, near: number?, stop: (() -> boolean)?) -> boolean
export type TripItem = { label: string, names: { string } }

export type Archaeologist = {
	setting: string,
	name: string,
	npc: string,
	loot_setting: string,
	special_text: string,
	kill_count_text: string,
	wilderness: boolean,
	arena: Box,
	arena_seed: { x: number, y: number },
	arena_centre: Tile,
	arena_radius: number,
	wait_tiles: { { x: number, y: number } },
	trip: { TripItem },
	walk_exclude: { [string]: boolean },
	inside: (p: Tile) -> boolean,
	on_route: (p: Tile) -> boolean,
	at_entrance: (p: Tile) -> boolean,
	travel: (walk: Walk) -> boolean,
	step: (me: Tile, walk: Walk) -> boolean,
	cross: () -> boolean,
}

local NAME = "Deranged Archaeologist"

local ARENA: Box = { x1 = 3676, y1 = 3700, x2 = 3690, y2 = 3712 }
local CORRIDOR: Box = { x1 = 3682, y1 = 3713, x2 = 3683, y2 = 3715 }
local SWAMP = {
	arrival = { x = 3676, y = 3754, plane = 0 },
	vine = {
		id = 30646,
		x = 3678,
		y = 3743,
		gap = { x = 3679, y = 3743 },
		side = { x = 3680, y = 3743, plane = 0 },
	},
	through = { x = 3674, y = 3735, plane = 0 },
	before_mushroom = { x = 3674, y = 3733, plane = 0 },
	past_mushroom = { x = 3677, y = 3727, plane = 0 },
	trunk_side = { x = 3682, y = 3717, plane = 0 },
	box = { x1 = 3660, y1 = 3716, x2 = 3700, y2 = 3770 },
	north_of_vine_y = 3742,
	north_of_mushroom_y = 3733,
	west_of_mushroom_x = 3676,
	entrance_reach = 2,
}
local TRUNK = { id = 31842, option = "Climb", inside_max_y = 3715, wait_ms = 8000 }
local VINE_WAIT_MS = 8000
local POLL_MS = 40

local function in_box(x: number, y: number, box: Box): boolean
	return x >= box.x1 and x <= box.x2 and y >= box.y1 and y <= box.y2
end

local function cheb(ax: number, ay: number, bx: number, by: number): number
	return math.max(math.abs(ax - bx), math.abs(ay - by))
end

local function position(): Tile?
	local pos = Host.game_state().position
	if pos == nil then
		return nil
	end
	return { x = pos.x, y = pos.y, plane = pos.plane or 0 }
end

local function wait_until(done: () -> boolean, timeout_ms: number): boolean
	local deadline = Host.time() + timeout_ms
	repeat
		if done() then
			return true
		end
		Host.sleep(POLL_MS)
	until Host.time() >= deadline
	return false
end

local function gap_open(): boolean
	local gap = SWAMP.vine.gap
	local c = Host.collision({ x1 = gap.x, y1 = gap.y, x2 = gap.x, y2 = gap.y })
	return c ~= nil and c.flags[1] == 0
end

local function vine(): Host.Loc?
	for _, loc in ipairs(Objects.find(SWAMP.vine.id) or {}) do
		if loc.x == SWAMP.vine.x and loc.y == SWAMP.vine.y then
			return loc
		end
	end
	return nil
end

local function cross_vine(walk: Walk): boolean
	if not walk(SWAMP.vine.side) then
		return false
	end
	if not gap_open() then
		local loc = vine()
		if loc == nil then
			Log.log(NAME, "The thick vine isn't in sight")
			return false
		end
		Log.log(NAME, "Chopping the thick vine")
		if not Objects.interact(loc, "Chop") then
			return false
		end
		if not wait_until(gap_open, VINE_WAIT_MS) then
			Log.log(NAME, "The thick vine didn't open")
			return false
		end
	end
	return walk(SWAMP.through)
end

local function pass_mushroom(): boolean
	if not Walker.walk_tile(SWAMP.before_mushroom) then
		return false
	end
	Random.sleep(300, 700)
	Log.log(NAME, "Running past the spine mushroom")
	return Walker.walk_tile(SWAMP.past_mushroom)
end

local Deranged: Archaeologist = {
	setting = "Deranged",
	name = NAME,
	npc = "Deranged archaeologist",
	loot_setting = "loot",
	special_text = "learn to read",
	wilderness = false,
	kill_count_text = "Your Deranged Archaeologist kill count is",
	arena = ARENA,
	arena_seed = { x = 3683, y = 3712 },
	arena_centre = { x = 3683, y = 3707, plane = 0 },
	arena_radius = 9,
	wait_tiles = { { x = 3683, y = 3711 }, { x = 3682, y = 3711 }, { x = 3684, y = 3710 }, { x = 3681, y = 3710 } },
	trip = {
		{
			label = "a digsite pendant",
			names = {
				"Digsite pendant (1)",
				"Digsite pendant (2)",
				"Digsite pendant (3)",
				"Digsite pendant (4)",
				"Digsite pendant (5)",
			},
		},
		{
			label = "an axe for the swamp vine",
			names = {
				"Dragon axe",
				"Crystal axe",
				"Infernal axe",
				"Rune axe",
				"Adamant axe",
				"Mithril axe",
				"Black axe",
				"Steel axe",
				"Iron axe",
				"Bronze axe",
			},
		},
	},
	walk_exclude = { ["Jump on Rubber cap mushroom"] = true },
	inside = function(p: Tile): boolean
		return p.plane == 0 and (in_box(p.x, p.y, ARENA) or in_box(p.x, p.y, CORRIDOR))
	end,
	on_route = function(p: Tile): boolean
		return p.plane == 0 and in_box(p.x, p.y, SWAMP.box)
	end,
	at_entrance = function(p: Tile): boolean
		local side = SWAMP.trunk_side
		return p.y <= side.y + 1 and cheb(p.x, p.y, side.x, side.y) <= SWAMP.entrance_reach
	end,
	travel = function(walk: Walk): boolean
		return walk(SWAMP.arrival, 2)
	end,
	step = function(me: Tile, walk: Walk): boolean
		if me.y >= SWAMP.north_of_vine_y then
			return cross_vine(walk)
		end
		if me.y >= SWAMP.north_of_mushroom_y and me.x <= SWAMP.west_of_mushroom_x then
			return pass_mushroom()
		end
		if cheb(me.x, me.y, SWAMP.trunk_side.x, SWAMP.trunk_side.y) > 0 then
			return walk(SWAMP.trunk_side)
		end
		return true
	end,
	cross = function(): boolean
		local trunk = (Objects.find(TRUNK.id) or {})[1]
		if trunk == nil then
			return false
		end
		local me = position()
		local was_inside = me ~= nil and me.y <= TRUNK.inside_max_y
		if not Objects.interact(trunk, TRUNK.option) then
			return false
		end
		return wait_until(function(): boolean
			local at = position()
			return at ~= nil and (at.y <= TRUNK.inside_max_y) ~= was_inside
		end, TRUNK.wait_ms)
	end,
}

return Deranged
