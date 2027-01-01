--!strict
local Combat = require("@volcren/combat")
local EquipmentLayout = require("@volcren/equipment_layout")
local Host = require("@volcren/host")
local Inventory = require("@volcren/inventory")
local Log = require("@volcren/log")
local Magic = require("@volcren/magic")
local Monster = require("./monster")
local NpcHealth = require("@volcren/npc_health")
local Npcs = require("@volcren/npcs")
local Players = require("@volcren/players")
local Random = require("@volcren/random")
local Runepouch = require("@volcren/runepouch")
local SafeSpot = require("@volcren/safespot")
local Walker = require("@volcren/walker")
local Widgets = require("@volcren/widgets")

type Npc = Host.Npc
type Tile = Monster.Tile
type Area = Monster.Area
type Gear = EquipmentLayout.Layout
type Corner = { pile: Tile, ends: { Tile } }
type WallSpot = { tile: Tile, clear: number }

export type Step = "WEAR_TAGGING" | "TAG" | "WEAR_BURST" | "STACK" | "BURST" | "WAIT"

export type Fight = {
	tag: string,
	name: string,
	superior: string?,
	spec: Monster.Burst,
	gear: Gear,
	tagging: Gear,
	foes: () -> { Npc },
	killed: () -> (),
	walk: (to: Tile) -> boolean,
}

local Burst = {}

local CONST = {
	TAG_WAIT_MS = 3500,
	TAG_AGAIN_MS = 5000,
	TAG_LONGEST_MS = 45000,
	STACK_FULL_MS = 30000,
	STACK_LONGEST_MS = 60000,
	STEP_MS = 2200,
	STEP_POLL_MS = 40,
	STACK_NEAR_MS = 10000,
	STRAYS = 2,
	STRAY_TILES = 4,
	CHASE_TILES = 7,
	RETAGS = 2,
	WALL_REACH = 4,
	WALL_CHOICES = 3,
	RESPAWN_MS = 14000,
	FEWEST = 4,
	DROPS_MS = 3000,
	TAKEN_MS = 5000,
	STALLED_MS = 6500,
	CASTS_LEFT = 10,
	FEW = 2,
	HEALTHY = 50,
	LOOT_WITHIN_MS = 80000,
}

local S = {
	phase = "idle" :: "idle" | "tagging" | "stacking" | "casting",
	began_at = 0,
	tagged = {} :: { [number]: number },
	stacking_at = 0,
	round = {} :: { [number]: boolean },
	members = {} :: { [number]: boolean },
	dead = {} :: { [number]: boolean },
	killed_at = 0,
	drops_since = nil :: number?,
	finishing = false,
	wall_spots = {} :: { [string]: Tile },
	corner = nil :: Corner?,
	homes = {} :: { Tile },
	toward = 2,
	retags = 0,
	attacked_at = 0,
	taken_since = nil :: number?,
}

local time = Host.time

local function in_room(at: { x: number, y: number }, room: Area): boolean
	return at.x >= room.x1 and at.x <= room.x2 and at.y >= room.y1 and at.y <= room.y2
end

local function my_index(): number?
	local me = Players.me()
	return if me then me.index else nil
end

function Burst.reset()
	S.phase, S.taken_since, S.drops_since, S.finishing = "idle", nil, nil, false
	S.tagged, S.round, S.members, S.dead = {}, {}, {}, {}
end

function Burst.tagging(): boolean
	return S.phase == "tagging"
end

function Burst.fighting(): boolean
	return S.phase ~= "idle"
end

function Burst.settled(): boolean
	return time() - S.killed_at >= CONST.DROPS_MS
end

function Burst.pack(fight: Fight): { Npc }
	local mine = my_index()
	local pack: { Npc } = {}
	for _, npc in ipairs(fight.foes()) do
		if npc.interacting_player == mine and not S.dead[npc.index] then
			table.insert(pack, npc)
		end
	end
	return pack
end

local function untagged(fight: Fight): { Npc }
	local free: { Npc } = {}
	for _, npc in ipairs(fight.foes()) do
		if npc.interacting_player == -1 and not S.dead[npc.index] and in_room(npc, fight.spec.room) then
			table.insert(free, npc)
		end
	end
	return free
end

local function normal(fight: Fight, pack: { Npc }): { Npc }
	local rest: { Npc } = {}
	for _, npc in ipairs(pack) do
		if npc.name ~= fight.superior then
			table.insert(rest, npc)
		end
	end
	return rest
end

local function next_tag(fight: Fight): Npc?
	local me = Walker.here()
	local best: Npc?, least = nil, math.huge
	for _, npc in ipairs(if me then untagged(fight) else {}) do
		local distance = Npcs.distance(npc, me :: Tile)
		local due = time() - (S.tagged[npc.index] or -math.huge) >= CONST.TAG_AGAIN_MS
		if due and npc.name == fight.superior then
			return npc
		end
		if due and distance < least then
			best, least = npc, distance
		end
	end
	return best
end

local function most_crowded(pack: { Npc }): Npc?
	local best: Npc?, most = nil, 0
	for _, npc in ipairs(pack) do
		local hit = 0
		for _, other in ipairs(pack) do
			if math.max(math.abs(npc.x - other.x), math.abs(npc.y - other.y)) <= 1 then
				hit += 1
			end
		end
		if hit > most then
			best, most = npc, hit
		end
	end
	return best
end

local function within_burst(pack: { Npc }): boolean
	for _, npc in ipairs(pack) do
		local reaches_all = true
		for _, other in ipairs(pack) do
			if math.max(math.abs(npc.x - other.x), math.abs(npc.y - other.y)) > 1 then
				reaches_all = false
				break
			end
		end
		if reaches_all then
			return true
		end
	end
	return false
end

local function nearly_stacked(pack: { Npc }): boolean
	for _, npc in ipairs(pack) do
		local same, near = 0, 0
		for _, other in ipairs(pack) do
			local apart = math.max(math.abs(npc.x - other.x), math.abs(npc.y - other.y))
			same += if apart == 0 then 1 else 0
			near += if apart <= 1 then 1 else 0
		end
		if near == #pack and same >= #pack - CONST.STRAYS then
			return true
		end
	end
	return false
end

local function stacked(pack: { Npc }): boolean
	for _, npc in ipairs(pack) do
		if npc.x ~= pack[1].x or npc.y ~= pack[1].y then
			return false
		end
	end
	return true
end

local function autocasting(spec: Monster.Burst): boolean
	local spell = Combat.autocast_spell()
	return spell ~= nil and spell.name == spec.spell
end

local function mark_dead(fight: Fight, index: number)
	S.dead[index], S.round[index] = true, nil
	S.killed_at = time()
	S.drops_since = S.drops_since or S.killed_at
	fight.killed()
end

function Burst.watch(fight: Fight)
	local foes = fight.foes()
	local present: { [number]: boolean } = {}
	local indices: { number } = {}
	for _, npc in ipairs(foes) do
		present[npc.index] = true
		table.insert(indices, npc.index)
	end
	NpcHealth.update(indices)
	for index in pairs(S.members) do
		if not present[index] and not S.dead[index] then
			mark_dead(fight, index)
		end
	end
	for index in pairs(S.dead) do
		if not present[index] then
			S.dead[index] = nil
		end
	end
	for _, npc in ipairs(foes) do
		local ours = S.members[npc.index] and not S.dead[npc.index] and npc.name ~= fight.superior
		if ours and NpcHealth.remaining(npc.index, fight.spec.hitpoints) <= 0 then
			mark_dead(fight, npc.index)
		end
	end
	for _, npc in ipairs(foes) do
		if S.members[npc.index] and npc.interacting_player == -1 then
			S.tagged[npc.index] = nil
		end
	end
	S.members = {}
	for _, npc in ipairs(Burst.pack(fight)) do
		S.members[npc.index] = true
	end
end

function Burst.out_of_runes(spec: Monster.Burst): boolean
	local spell = Magic.spell(spec.spell, spec.book)
	for _, rune in ipairs(if spell then spell.runes else {}) do
		local held = (Inventory.count_ex(rune.item) or 0) + Runepouch.quantity(rune.item)
		if held < rune.amount * CONST.CASTS_LEFT then
			return true
		end
	end
	return false
end

function Burst.someone_here(spec: Monster.Burst): boolean
	local mine = my_index()
	for _, player in ipairs(Players.find() or {}) do
		if player.index ~= mine and in_room(player, spec.room) then
			return true
		end
	end
	return false
end

function Burst.crowded(spec: Monster.Burst): boolean
	if not Burst.someone_here(spec) then
		S.taken_since = nil
		return false
	end
	local since = S.taken_since or time()
	S.taken_since = since
	return time() - since >= CONST.TAKEN_MS
end

function Burst.begin(fight: Fight)
	local waiting = #untagged(fight) + #Burst.pack(fight)
	local respawned = time() - S.killed_at >= CONST.RESPAWN_MS and waiting >= CONST.FEWEST
	if waiting < fight.spec.pack and not respawned then
		return
	end
	S.phase, S.began_at, S.tagged, S.wall_spots = "tagging", time(), {}, {}
	S.corner, S.toward, S.homes, S.retags = nil, 2, {}, 0
	for _, npc in ipairs(untagged(fight)) do
		table.insert(S.homes, { x = npc.x, y = npc.y, plane = fight.spec.room.plane })
	end
	S.drops_since, S.finishing = nil, false
	Log.log(fight.tag, `Tagging {waiting} {fight.name}s`)
end

local function in_round(pack: { Npc }): { Npc }
	local round: { Npc } = {}
	for _, npc in ipairs(pack) do
		if S.round[npc.index] then
			table.insert(round, npc)
		end
	end
	return round
end

local function round_over(fight: Fight, pack: { Npc }): boolean
	local round = in_round(pack)
	if S.finishing then
		return #round == 0
	end
	if S.drops_since and time() - S.drops_since >= CONST.LOOT_WITHIN_MS then
		return true
	end
	local left = normal(fight, round)
	if #left > CONST.FEW then
		return false
	end
	for _, npc in ipairs(left) do
		if NpcHealth.remaining(npc.index, fight.spec.hitpoints) <= CONST.HEALTHY then
			return false
		end
	end
	return true
end

local function followers(pile: { Npc }): { Npc }
	local corner = S.corner
	local near: { Npc } = {}
	for _, npc in ipairs(if corner then pile else {}) do
		if Walker.distance(npc :: Tile, (corner :: Corner).pile) <= CONST.STRAY_TILES then
			table.insert(near, npc)
		end
	end
	return if #near >= #pile - CONST.STRAYS and #near > 0 then near else pile
end

local function begin_casting(fight: Fight, pack: { Npc }, together: boolean)
	S.phase, S.round = "casting", {}
	for _, npc in ipairs(pack) do
		S.round[npc.index] = true
	end
	Log.log(fight.tag, if together then `{#pack} are stacked, bursting` else `Bursting {#pack} without a full stack`)
end

function Burst.finish_superior(fight: Fight): boolean
	for _, npc in ipairs(Burst.pack(fight)) do
		if npc.name == fight.superior then
			S.phase, S.round, S.finishing = "casting", { [npc.index] = true }, true
			Log.log(fight.tag, `Finishing the {npc.name} before leaving`)
			return true
		end
	end
	return false
end

local function lost_some(fight: Fight): boolean
	return S.phase == "stacking"
		and S.retags < CONST.RETAGS
		and #normal(fight, Burst.pack(fight)) < fight.spec.pack
		and #untagged(fight) > 0
end

function Burst.step(fight: Fight): Step
	if lost_some(fight) then
		S.phase, S.began_at, S.retags = "tagging", time(), S.retags + 1
		Log.log(fight.tag, `{#untagged(fight)} got away, tagging again`)
	end
	if S.phase == "tagging" then
		if not EquipmentLayout.matches(fight.tagging) then
			return "WEAR_TAGGING"
		end
		local full = #normal(fight, Burst.pack(fight)) >= fight.spec.pack
		if not full and time() - S.began_at < CONST.TAG_LONGEST_MS and #untagged(fight) > 0 then
			return if next_tag(fight) then "TAG" else "WAIT"
		end
		S.phase, S.stacking_at = "stacking", time()
		Log.log(fight.tag, `{#Burst.pack(fight)} {fight.name}s are on us`)
	end
	local pack = Burst.pack(fight)
	if #pack == 0 or (S.phase == "casting" and round_over(fight, pack)) then
		S.phase = "idle"
		return "WAIT"
	end
	if S.phase == "casting" and #in_round(pack) == 1 then
		return if EquipmentLayout.matches(fight.tagging) then "BURST" else "WEAR_TAGGING"
	end
	if not EquipmentLayout.matches(fight.gear) or not autocasting(fight.spec) then
		return "WEAR_BURST"
	end
	if S.phase == "stacking" then
		local waited, pile = time() - S.stacking_at, normal(fight, pack)
		local together = stacked(pile)
			or (waited >= CONST.STACK_NEAR_MS and nearly_stacked(followers(pile)))
			or (waited >= CONST.STACK_FULL_MS and within_burst(pile))
		if not together and waited < CONST.STACK_LONGEST_MS then
			return "STACK"
		end
		begin_casting(fight, pack, together)
	end
	return "BURST"
end

function Burst.wear_tagging(fight: Fight): boolean
	return EquipmentLayout.equip(fight.tagging) == true
end

function Burst.wear_gear(fight: Fight): boolean
	if not EquipmentLayout.equip(fight.gear) then
		return false
	end
	return autocasting(fight.spec) or Combat.set_autocast(fight.spec.spell)
end

local function thrown_at(index: number): boolean
	for _, projectile in ipairs(Host.projectiles() or {}) do
		if projectile.target_npc == index then
			return true
		end
	end
	return false
end

function Burst.tag(fight: Fight)
	local npc = next_tag(fight)
	if npc == nil or not Npcs.interact(npc, "Attack", false) then
		return
	end
	S.tagged[npc.index] = time()
	local mine = my_index()
	Widgets.wait_within(function(): boolean
		local now = Npcs.refresh(npc)
		return now == nil or now.interacting_player == mine or thrown_at(npc.index)
	end, CONST.TAG_WAIT_MS, CONST.STEP_POLL_MS)
end

local function clear_of(npcs: { Npc }, tile: Tile): number
	local least = CONST.WALL_REACH
	for _, npc in ipairs(npcs) do
		least = math.min(least, Walker.distance(npc :: Tile, tile))
	end
	return least
end

local function leads_to(me: Tile, tile: Tile, goal: Tile): boolean
	local route = Walker.route(tile, me)
	local last = if route then route.tiles[#route.tiles] else nil
	return route ~= nil and not route.reached and last ~= nil and last.x == goal.x and last.y == goal.y
end

local function wall_spots(me: Tile, goal: Tile, npcs: { Npc }): { Tile }
	local spots: { WallSpot } = {}
	for dx = -CONST.WALL_REACH, CONST.WALL_REACH do
		for dy = -CONST.WALL_REACH, CONST.WALL_REACH do
			local tile = { x = goal.x + dx, y = goal.y + dy, plane = goal.plane }
			local clear = clear_of(npcs, tile)
			if clear > 0 and leads_to(me, tile, goal) then
				table.insert(spots, { tile = tile, clear = clear + math.random() })
			end
		end
	end
	table.sort(spots, function(a: WallSpot, b: WallSpot): boolean
		return a.clear > b.clear
	end)
	local tiles: { Tile } = {}
	for i = 1, math.min(#spots, CONST.WALL_CHOICES) do
		table.insert(tiles, spots[i].tile)
	end
	return tiles
end

local function click_towards(from: Tile, goal: Tile, ready: () -> boolean): boolean
	local key, npcs = `{goal.x},{goal.y}`, Npcs.find() or {}
	local known = S.wall_spots[key]
	local spots = if known
			and clear_of(npcs, known) > 0
			and leads_to(from, known, goal)
		then { known }
		else wall_spots(from, goal, npcs)
	if #spots == 0 then
		return Widgets.wait_within(ready, CONST.STEP_MS, CONST.STEP_POLL_MS) and Walker.tap_tile(goal, true)
	end
	if Walker.tap_tile_on(spots[1], ready, CONST.STEP_MS) then
		S.wall_spots[key] = spots[1]
		return true
	end
	S.wall_spots[key] = nil
	return false
end

local function out_of_reach(pile: Tile): number
	local farthest = CONST.CHASE_TILES
	for _, home in ipairs(S.homes) do
		farthest = math.max(farthest, Walker.distance(home, pile))
	end
	return farthest - CONST.CHASE_TILES
end

local function nearest_corner(me: Tile, room: Area): Corner?
	local grid = SafeSpot.grid({ x1 = room.x1 - 2, y1 = room.y1 - 2, x2 = room.x2 + 2, y2 = room.y2 + 2 })
	if grid == nil then
		return nil
	end
	local function open(x: number, y: number): boolean
		return bit32.band(SafeSpot.flags(grid, x, y), SafeSpot.FLAG.BLOCKED) == 0
	end
	local best: Corner?, least = nil, math.huge
	for x = room.x1, room.x2 do
		for y = room.y1, room.y2 do
			for _, dx in ipairs({ -1, 1 }) do
				for _, dy in ipairs({ -1, 1 }) do
					local ends_open = open(x, y) and open(x + dx, y) and open(x, y + dy)
					local walled = not (open(x + dx, y + dy) or open(x + 2 * dx, y) or open(x, y + 2 * dy))
					local pile = { x = x, y = y, plane = me.plane }
					local distance = Walker.distance(me, pile) + out_of_reach(pile) * 100
					if ends_open and walled and distance < least then
						least = distance
						best = {
							pile = pile,
							ends = {
								{ x = x, y = y + dy, plane = me.plane },
								{ x = x + dx, y = y, plane = me.plane },
							},
						}
					end
				end
			end
		end
	end
	return best
end

function Burst.stack(fight: Fight): boolean
	local me = Walker.here()
	local corner = S.corner or (if me then nearest_corner(me, fight.spec.room) else nil)
	if me == nil or corner == nil then
		return false
	end
	if S.corner == nil then
		S.corner = corner
		Log.log(fight.tag, `Stacking them at {corner.pile.x}, {corner.pile.y}`)
	end
	if Walker.distance(me, corner.pile) > 2 then
		return fight.walk(corner.ends[1])
	end
	local goal, from = corner.ends[S.toward], corner.ends[3 - S.toward]
	local crossed = click_towards(from, goal, function(): boolean
		local now = Host.server_tile()
		return now ~= nil and not (now.x == goal.x and now.y == goal.y)
	end)
	if crossed then
		S.toward = 3 - S.toward
		return true
	end
	local now = Host.server_tile()
	if now and now.x == goal.x and now.y == goal.y then
		S.toward = 3 - S.toward
	end
	return true
end

function Burst.cast(fight: Fight)
	local me, pack = Players.me(), in_round(Burst.pack(fight))
	local busy = time() - math.max(S.killed_at, S.attacked_at) < CONST.STALLED_MS
	for _, npc in ipairs(pack) do
		if me and npc.index == me.interacting_npc and busy then
			Random.sleep(100, 300)
			return
		end
	end
	local target = most_crowded(pack)
	if target and Npcs.interact(target, "Attack", false) then
		S.attacked_at = time()
		Random.sleep(300, 700)
	end
end

return Burst
