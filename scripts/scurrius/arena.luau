--!strict
local CombatSafeSpot = require("@volcren/combat_safespot")
local Host = require("@volcren/host")
local Objects = require("@volcren/objects")
local Player = require("@volcren/player")
local SafeSpot = require("@volcren/safespot")
local SpotAnims = require("@volcren/spot_anims")

export type Tile = { x: number, y: number, plane: number? }

local Arena = {}

Arena.ENTRANCE = { x = 3280, y = 9869, plane = 0 } :: Tile
Arena.BARS = 14203
Arena.WATER = 14204
Arena.FOOD_PILES = { 14205, 14206 }
Arena.BRICKS = 2644

local IN_SIGHT = 40
local LOOK_GAP_MS = 600
local SHORE = 2
local BARS_TO_WATER = 6
local RADIUS = 20
local LANDED_MS = 4500
local HOLD_FROM_MS = 2900
local LEAVE_BY_MS = 1800
local HOLD_RANGE = 4
local MAX_STEPS = 3
local CHOICES = 3
local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

local water: Tile? = nil
local looked_at = 0
local floor_grid: SafeSpot.Grid? = nil
local floor_key = ""

local function cheb(a: Tile, b: Tile): number
	return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
end

local function find_water(me: Tile): Tile?
	local known = water
	if known and cheb(known, me) <= IN_SIGHT then
		return known
	end
	water = nil
	if Host.time() - looked_at < LOOK_GAP_MS then
		return nil
	end
	looked_at = Host.time()
	local loc = Objects.nearest(Arena.WATER, me :: any)
	water = if loc and cheb(loc :: any, me) <= IN_SIGHT then { x = loc.x, y = loc.y, plane = loc.plane } else nil
	return water
end

function Arena.forget()
	water, looked_at = nil, 0
end

function Arena.inside(me: Tile): boolean
	local shore = find_water(me)
	return shore ~= nil and me.x >= shore.x + SHORE
end

function Arena.before_water(me: Tile): boolean
	local shore = find_water(me)
	return shore ~= nil and me.x < shore.x + SHORE and me.x > shore.x - BARS_TO_WATER
end

function Arena.is_private(): boolean
	return Player.in_instance()
end

local function grid(me: Tile): SafeSpot.Grid?
	local shore = find_water(me)
	if shore == nil then
		return nil
	end
	local key = `{shore.x},{shore.y}`
	if floor_grid == nil or key ~= floor_key then
		local made = SafeSpot.grid_around({ x = shore.x + 12, y = shore.y, plane = 0 } :: any, RADIUS)
		if made then
			made.occupied = {}
		end
		floor_grid, floor_key = made, key
	end
	return floor_grid
end

function Arena.bricks(): { [string]: boolean }
	local marked: { [string]: boolean } = {}
	for _, spot in ipairs(SpotAnims.find(Arena.BRICKS) or {}) do
		if SpotAnims.age_ms(spot) <= LANDED_MS then
			marked[`{spot.x},{spot.y}`] = true
		end
	end
	return marked
end

function Arena.over(me: Tile): { number }
	local waves: { number } = {}
	for _, spot in ipairs(SpotAnims.find(Arena.BRICKS) or {}) do
		if spot.x == me.x and spot.y == me.y and SpotAnims.age_ms(spot) <= LANDED_MS then
			table.insert(waves, spot.start_cycle)
		end
	end
	return waves
end

function Arena.due(me: Tile): boolean
	for _, spot in ipairs(SpotAnims.find(Arena.BRICKS) or {}) do
		local age = SpotAnims.age_ms(spot)
		if age >= LEAVE_BY_MS and age <= LANDED_MS and spot.x == me.x and spot.y == me.y then
			return true
		end
	end
	return false
end

function Arena.landing(me: Tile): boolean
	for _, spot in ipairs(SpotAnims.find(Arena.BRICKS) or {}) do
		local age = SpotAnims.age_ms(spot)
		if age >= HOLD_FROM_MS and age <= LANDED_MS and cheb(spot :: any, me) <= HOLD_RANGE then
			return true
		end
	end
	return false
end

function Arena.chaser(npc: Host.Npc): SafeSpot.Chaser
	return SafeSpot.chaser(npc, SafeSpot.size(npc))
end

function Arena.reaches(me: Tile, foe: SafeSpot.Chaser, range: number): boolean
	if SafeSpot.under(foe, me :: any) then
		return false
	end
	local near = CombatSafeSpot.nearest_tile(foe, me :: any)
	if range > 1 then
		return cheb(near :: any, me) <= range
	end
	return math.abs(near.x - me.x) + math.abs(near.y - me.y) == 1
end

function Arena.dodges(me: Tile, foe: Host.Npc?, marked: { [string]: boolean }, range: number): { Tile }
	local floor = grid(me)
	if floor == nil then
		return {}
	end
	local shore = find_water(me)
	local boss = if foe then Arena.chaser(foe) else nil
	local seen: { [string]: boolean } = { [`{me.x},{me.y}`] = true }
	local queue: { { x: number, y: number, steps: number } } = { { x = me.x, y = me.y, steps = 0 } }
	local found: { { tile: Tile, cost: number } } = {}
	local at = 1
	while at <= #queue do
		local from = queue[at]
		at += 1
		if from.steps >= MAX_STEPS then
			continue
		end
		for _, dir in ipairs(DIRS) do
			local x, y = from.x + dir[1], from.y + dir[2]
			local key = `{x},{y}`
			if seen[key] or not SafeSpot.can_step(floor, from.x, from.y, dir[1], dir[2]) then
				continue
			end
			seen[key] = true
			local tile: Tile = { x = x, y = y, plane = 0 }
			local steps = from.steps + 1
			table.insert(queue, { x = x, y = y, steps = steps })
			local under = boss ~= nil and SafeSpot.under(boss, tile :: any)
			local dry = shore == nil or x >= shore.x + SHORE
			if marked[key] or under or not dry then
				continue
			end
			local cost = steps * 10 + math.random() * 3
			if dir[1] ~= 0 and dir[2] ~= 0 then
				cost += 2
			end
			if boss and not Arena.reaches(tile, boss, range) then
				cost += 15
			end
			table.insert(found, { tile = tile, cost = cost })
		end
	end
	table.sort(found, function(a: { tile: Tile, cost: number }, b: { tile: Tile, cost: number }): boolean
		return a.cost < b.cost
	end)
	local tiles: { Tile } = {}
	for i = 1, math.min(CHOICES, #found) do
		table.insert(tiles, found[i].tile)
	end
	return tiles
end

function Arena.near(me: Tile, foe: Host.Npc): boolean
	local at = CombatSafeSpot.nearest_tile(Arena.chaser(foe), me :: any)
	return cheb(at :: any, me) <= MAX_STEPS
end

return table.freeze(Arena)
