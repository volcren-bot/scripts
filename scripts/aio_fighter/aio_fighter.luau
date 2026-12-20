--!strict
local Host = require("@volcren/host")
local game_state = Host.game_state
local sleep = Host.sleep
local time = Host.time
type ClientState = Host.ClientState
local Antiban = require("@volcren/antiban")
local AntibanTasks = require("@volcren/antiban_tasks")
local ArmouredZombie = require("./armoured_zombie")
local Bankmain = require("@volcren/bankmain")
local Biometrics = require("@volcren/biometrics")
local Chat = require("@volcren/chat")
local ChatTabs = require("@volcren/chat_tabs")
local Combat = require("@volcren/combat")
local CombatSafeSpot = require("@volcren/combat_safespot")
local Consumables = require("@volcren/consumables")
local EquipmentLayout = require("@volcren/equipment_layout")
local GameState = require("@volcren/game_state")
local GroundItems = require("@volcren/ground_items")
local Handoff = require("@volcren/handoff")
local Inventory = require("@volcren/inventory")
local InventoryLayout = require("@volcren/inventory_layout")
local ItemData = require("@volcren/item_data")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local Magic = require("@volcren/magic")
local Monster = require("./monster")
local Notify = require("@volcren/notify")
local NpcHealth = require("@volcren/npc_health")
local Npcs = require("@volcren/npcs")
local Objects = require("@volcren/objects")
local Player = require("@volcren/player")
local Players = require("@volcren/players")
local Prayer = require("@volcren/prayer")
local PrayerFlick = require("@volcren/prayer_flick")
local PrayerLayout = require("@volcren/prayer_layout")
local Quests = require("@volcren/quests")
local Random = require("@volcren/random")
local SafeSpot = require("@volcren/safespot")
local Stats = require("@volcren/stats")
local StatsReport = require("@volcren/stats_report")
local Toplevel = require("@volcren/toplevel")
local Walker = require("@volcren/walker")
local WarpedCreatures = require("./warped_creatures")
local Wornitems = require("@volcren/wornitems")
type GroundItem = Host.GroundItem
type Npc = Host.Npc

local NAME = "AIO Fighter"

type Tile = Monster.Tile
type Style = Monster.Style
type Monster = Monster.Monster
type Safespot = Monster.Safespot
type Passage = Monster.Passage
type Leg = Monster.Leg
type Area = Monster.Area
type Range = { mode: number, min: number, max: number }

local MONSTERS: { Monster } = { ArmouredZombie, WarpedCreatures.tortoise, WarpedCreatures.terrorbird }

local CONST = {
	REPORT = { counters_key = "" },
	OVERHEADS = {
		protect_from_melee = "melee",
		protect_from_missiles = "ranged",
		protect_from_magic = "magic",
	} :: { [string]: Style },
	BOOSTED = { "Attack", "Strength", "Defence", "Ranged", "Magic" },
	EAT_PERCENT = { mode = 50, min = 42, max = 60 },
	RESTORE_AT = { mode = 20, min = 16, max = 28 },
	BOOST_LEFT_PERCENT = { mode = 50, min = 30, max = 70 },
	UNLISTED_WORTH = 1000,
	AMMO_SLOTS = { 3, 13 },
	AMMO_TILES = 4,
	ALCH = { spell = "High Level Alchemy", wait_ms = 3600, max_misses = 2 },
	LEFTOVERS = {
		"vial",
		"butterfly jar",
		"pie dish",
		"jug",
		"bowl",
		"bucket",
		"beer glass",
		"cocktail glass",
		"empty cup",
	},
	OPEN_HERB_SACKS = { "Open silklined herb sack", "Open herb sack" } :: { number | string },
	CLOSED_HERB_SACKS = { "Silklined herb sack", "Herb sack" } :: { number | string },
	GRIMY = "^grimy ",
	SACK_MS = 2400,
	EMPTY_PAUSE_MS = { 300, 700 },
	DEATH_TEXT = "Oh dear, you are dead",
	SPOT_NEAR = 2,
	LEASH = 4,
	ROUTED = 6,
	CALM = { tiles = 3, ms = 6000 },
	FLICK_MS = 10000,
	RETALIATE_MS = 8000,
	CROSS_MS = 8000,
	CROSSED_TILES = 30,
	LOW_AMMO = 100,
	STACK_LEFT = 0.2,
	THREAT = { tiles = 12, close = 4, calm_ms = 2000, look_ms = 300, retry_ms = 1500 },
	NOTABLE_FIRST = 1000,
	GRID_PADDING = 4,
	STAND_CHOICES = 4,
	UNSEEN_MS = 1500,
	MELEED_MS = 1000,
	STRAY_MS = 8000,
	RELURE_WAIT_MS = { 700, 1500 },
	MAX_LURES = 4,
	REPEL_TILES = 12,
	SETTLED_MS = 1300,
	MAX_REPEL_WALKS = 5,
	DODGE_MS = { 15000, 22000 },
	BYSTANDER = { tiles = 3, clear_ms = 1800 },
	LOOT_HOLD_MS = { mode = 40000, min = 25000, max = 55000 },
	CONSUME_MS = 2400,
	CONSUME_GAP_MS = 1900,
	ENGAGE_MS = 3000,
	ATTACK_GAP_MS = 4000,
	DEATH_MS = 6000,
	DROP_SETTLE_MS = { 700, 1300 },
	CLIMB_OUT_STEPS = 40,
	SWEEP_STEPS = 16,
	LOOT_RETRY_MS = { 3000, 6000 },
	FULL_RETRY_MS = 60000,
	TAKE_ONE_MS = { base = 2400, per_tile = 600, pause = { 60, 250 } },
	PRAYERS_OFF_MS = 6000,
	POLL_MS = 100,
}

local Read, Game, Loop, Handler = {}, {}, {}, {}

local CONFIG = {
	monster = nil :: Monster?,
	loot = {} :: { [string]: string },
	max_kills = 0,
	equipment = nil :: EquipmentLayout.Layout?,
	inventory = nil :: InventoryLayout.Layout?,
	prayers = nil :: PrayerLayout.Layout?,
	flick_prayers = false,
	safespot = nil :: Safespot?,
	timeouts = { idle_minutes = 5, max_failures = 4 },
}

local stats = { kills = 0, failures = 0 }

type RunState = {
	finished: boolean,
	blocked: string?,
	antiban_began_at: number,
	last_progress_at: number,
	last_xp: number,
	failures_in_row: number,
	checked: boolean,
	restock: string?,
	stop_after_bank: string?,
	eat_percent: number,
	restore_at: number,
	boost_left_percent: number,
	consumed_at: number,
	attacked_at: number,
	fought_at: number,
	chosen: number,
	target_alive: boolean,
	dead: { index: number, at: number },
	threat_at: number,
	shot_at: number,
	gathering: boolean,
	repel_walks: number,
	resting: { [number]: { x: number, y: number, since: number } },
	lures: number,
	tend_at: number,
	calm: boolean,
	calm_since: { [number]: number },
	provoked: { [number]: boolean },
	hunters: { [number]: boolean },
	flicking: boolean,
	skipped_loot: { [string]: number },
	loot_seen_at: number?,
	loot_hold_ms: number,
	stand: Tile?,
	range: number,
	meleed_at: number?,
	sack_refused: boolean,
	alch_misses: { [number]: number },
	chat_seen: number,
}

function Read.picked_monster(values: { [string]: any }): Monster?
	for _, monster in ipairs(MONSTERS) do
		local creature = monster.creature == nil or monster.creature == values.warped_creature
		if monster.setting == values.monster and creature then
			return monster
		end
	end
	return nil
end

function Read.with_spendable_stacks(layout: InventoryLayout.Layout?): InventoryLayout.Layout?
	if layout == nil then
		return nil
	end
	local function loosen<T>(items: { T }): { T }
		local copies: { T } = {}
		for _, item in ipairs(items) do
			local copy: any = table.clone(item :: any)
			if copy.stackable and copy.min > 1 then
				copy.min = math.max(1, math.floor(copy.min * CONST.STACK_LEFT))
			end
			table.insert(copies, copy)
		end
		return copies
	end
	local loosened = table.clone(layout)
	loosened.slots = loosen(layout.slots)
	if layout.pouch then
		loosened.pouch = loosen(layout.pouch)
	end
	return loosened
end

function Read.with_spendable_ammo(layout: EquipmentLayout.Layout?): EquipmentLayout.Layout?
	if layout == nil then
		return nil
	end
	local loosened = table.clone(layout)
	loosened.slots = {}
	for _, slot in ipairs(layout.slots) do
		local copy = table.clone(slot)
		if copy.mode == "item" and copy.stackable then
			copy.min = math.min(copy.min or 0, CONST.LOW_AMMO)
		end
		table.insert(loosened.slots, copy)
	end
	return loosened
end

function Game.apply_settings(values: { [string]: any })
	local picked = Read.picked_monster(values)
	local safespotting = values.safespotting == true
	local monster = if picked and safespotting then picked.when_safespotting or picked else picked
	local key = if monster then monster.key else ""
	CONFIG.monster = monster
	CONFIG.loot = values[`loot_{key}`] or {}
	CONFIG.max_kills = values.max_kills or CONFIG.max_kills
	CONFIG.equipment = Read.with_spendable_ammo(values[`equipment_{key}`])
	CONFIG.inventory = Read.with_spendable_stacks(values[`inventory_{key}`])
	CONFIG.prayers = values[`prayers_{key}`]
	CONFIG.flick_prayers = values.flick_prayers == true
	CONFIG.safespot = if monster and safespotting then monster.safespot else nil
end

local S: RunState = {
	finished = false,
	blocked = nil,
	antiban_began_at = 0,
	last_progress_at = 0,
	last_xp = 0,
	failures_in_row = 0,
	checked = false,
	restock = nil,
	stop_after_bank = nil,
	eat_percent = CONST.EAT_PERCENT.mode,
	restore_at = CONST.RESTORE_AT.mode,
	boost_left_percent = CONST.BOOST_LEFT_PERCENT.mode,
	consumed_at = 0,
	attacked_at = 0,
	fought_at = 0,
	chosen = -1,
	target_alive = false,
	dead = { index = -1, at = 0 },
	threat_at = 0,
	shot_at = 0,
	gathering = false,
	repel_walks = 0,
	resting = {},
	lures = 0,
	tend_at = 0,
	calm = false,
	calm_since = {},
	provoked = {},
	hunters = {},
	flicking = false,
	skipped_loot = {},
	loot_seen_at = nil,
	loot_hold_ms = CONST.LOOT_HOLD_MS.mode,
	stand = nil,
	range = 0,
	meleed_at = nil,
	sack_refused = false,
	alch_misses = {},
	chat_seen = -1,
}

function Game.poll_settings()
	local values = Host.form_update()
	if values then
		Game.apply_settings(values)
		S.checked, S.stand = false, nil
		Log.log(NAME, "Settings updated")
	end
end

type State =
	"LOADING"
	| "LOGIN"
	| "UNPRAY"
	| "SET_QUICK_PRAYERS"
	| "BANK"
	| "TRAVEL"
	| "ENTER"
	| "LEAVE"
	| "EAT"
	| "PRAY"
	| "SET_RETALIATE"
	| "DRINK"
	| "BOOST"
	| "TIDY"
	| "OPEN_SACK"
	| "LOOT"
	| "ALCH"
	| "RETURN"
	| "TAKE_COVER"
	| "REPEL"
	| "RELURE"
	| "ATTACK"
	| "FIGHT"

local report = StatsReport.new()

function Read.monster(): Monster
	return assert(CONFIG.monster, "no monster picked")
end

function Read.position(): Tile?
	local pos = game_state().position
	if pos == nil then
		return nil
	end
	return { x = pos.x, y = pos.y, plane = pos.plane or 0 }
end

function Read.leg(me: Tile): Leg?
	for _, leg in ipairs(Read.monster().legs) do
		if Read.inside_area(me, leg.area) then
			return leg
		end
	end
	return nil
end

function Read.in_area(at: Tile): boolean
	local leg = Read.leg(at)
	return leg ~= nil and leg.onward == nil
end

function Read.inside(): boolean
	local me = Read.position()
	return me ~= nil and Read.in_area(me)
end

function Read.underground(): boolean
	local me = Read.position()
	return me ~= nil and Read.leg(me) ~= nil
end

function Read.threatened(): boolean
	local me = Read.position()
	local monster = Read.monster()
	if me == nil or #monster.legs == 1 then
		return true
	end
	local leg = Read.leg(me)
	if leg and leg.always_pray then
		return true
	end
	local mine, threat = Read.my_index(), CONST.THREAT
	local grid: SafeSpot.Grid? = nil
	for _, npc in ipairs(Npcs.find(monster.shooters or monster.npc) or {}) do
		local distance = Npcs.distance(npc, me)
		if distance > threat.tiles then
			continue
		end
		local dangerous = distance <= threat.close or npc.interacting_player == mine
		if not dangerous then
			grid = grid or SafeSpot.grid_around(me, threat.tiles)
			local chaser = SafeSpot.chaser(npc, SafeSpot.size(npc))
			dangerous = grid ~= nil and CombatSafeSpot.can_attack(grid, me, chaser, threat.tiles)
		end
		if dangerous then
			S.threat_at = time()
			return true
		end
	end
	return time() - S.threat_at < CONST.THREAT.calm_ms
end

function Read.inside_area(at: Tile, area: Area): boolean
	return at.plane == area.plane and at.x >= area.x1 and at.x <= area.x2 and at.y >= area.y1 and at.y <= area.y2
end

function Read.tiles_to_avoid(): { Host.NavTile }
	local tiles = Read.hazard_tiles()
	local lane = CONFIG.safespot and CONFIG.safespot.lane
	if lane then
		for x = lane.x1, lane.x2 do
			for y = lane.y1, lane.y2 do
				table.insert(tiles, { x = x, y = y, plane = lane.plane })
			end
		end
	end
	return tiles
end

function Read.hazard_tiles(): { Host.NavTile }
	local hazards = Read.monster().hazards
	local tiles: { Host.NavTile } = {}
	if next(hazards) == nil then
		return tiles
	end
	for _, loc in ipairs(Host.locs() or {}) do
		if hazards[loc.id] then
			table.insert(tiles, { x = loc.x, y = loc.y, plane = loc.plane })
		end
	end
	return tiles
end

function Read.crossed(from: Tile): boolean
	local me = Read.position()
	return me ~= nil and (me.plane ~= from.plane or Walker.distance(me, from) > CONST.CROSSED_TILES)
end

function Read.roll(range: Range): number
	return Biometrics.random_mode_integer(range.mode, range.min, range.max)
end

function Read.ids_raising(stat: string, at: number): { [number]: boolean }
	local ids = {}
	for _, consumable in ipairs(Consumables.raising(stat, at)) do
		for _, id in ipairs(consumable.ids) do
			ids[id] = true
		end
	end
	return ids
end

function Read.is_food(id: number, healing: { [number]: boolean }): boolean
	local consumable = Consumables.get(id)
	return healing[id] == true and consumable ~= nil and consumable.option == "Eat"
end

function Read.food(): number?
	local healing = Read.ids_raising("Hitpoints", 1)
	for _, item in ipairs(Inventory.items() or {}) do
		if Read.is_food(item.id, healing) then
			return item.slot
		end
	end
	return nil
end

function Read.restore(): number?
	local restoring = Read.ids_raising("Prayer", 0)
	for _, item in ipairs(Inventory.items() or {}) do
		if restoring[item.id] then
			return item.slot
		end
	end
	return nil
end

function Read.layout_has(accepts: (number) -> boolean): boolean
	local layout = CONFIG.inventory
	for _, slot in ipairs(if layout then layout.slots else {}) do
		if accepts(slot.id) then
			return true
		end
		for _, id in ipairs(slot.ids) do
			if accepts(id) then
				return true
			end
		end
	end
	return false
end

function Read.layout_has_food(): boolean
	local healing = Read.ids_raising("Hitpoints", 1)
	return Read.layout_has(function(id: number): boolean
		return Read.is_food(id, healing)
	end)
end

function Read.restores_left(): number
	local restoring = Read.ids_raising("Prayer", 0)
	local left = 0
	for _, item in ipairs(Inventory.items() or {}) do
		if restoring[item.id] then
			left += 1
		end
	end
	return left
end

function Read.layout_restores(): number
	local restoring = Read.ids_raising("Prayer", 0)
	local layout = CONFIG.inventory
	local found = 0
	for _, slot in ipairs(if layout then layout.slots else {}) do
		if restoring[slot.id] then
			found += 1
		end
	end
	return found
end

function Read.layout_has_restores(): boolean
	local restoring = Read.ids_raising("Prayer", 0)
	return Read.layout_has(function(id: number): boolean
		return restoring[id] == true
	end)
end

function Read.out_of_ammo(): boolean
	local layout = CONFIG.equipment
	local worn = Wornitems.slots()
	if layout == nil or worn == nil then
		return false
	end
	for _, slot in ipairs(layout.slots) do
		if slot.mode == "item" and slot.stackable and slot.slot ~= Wornitems.SECONDARY_AMMO then
			local left = 0
			for _, item in ipairs(worn) do
				if item.slot == slot.slot and item.id ~= -1 then
					left = item.quantity
				end
			end
			if left == 0 then
				return true
			end
		end
	end
	return false
end

function Read.leftovers(): { number | string }
	local ids: { number | string } = {}
	for _, item in ipairs(Inventory.items() or {}) do
		local leftover = table.find(CONST.LEFTOVERS, string.lower(item.name or "")) ~= nil
		local kept = leftover and Read.layout_has(function(id: number): boolean
			return id == item.id
		end)
		if leftover and not kept and not table.find(ids, item.id) then
			table.insert(ids, item.id)
		end
	end
	return ids
end

type Boost = { slot: number, stat: string }

function Read.boost(): Boost?
	local levels = Consumables.levels()
	if levels == nil then
		return nil
	end
	for _, item in ipairs(Inventory.items() or {}) do
		local consumable = Consumables.get(item.id)
		for _, change in ipairs(if consumable then consumable.changes else {}) do
			local level = levels[change.stat]
			if change.boost and level ~= nil and table.find(CONST.BOOSTED, change.stat) then
				local fresh = table.clone(levels)
				fresh[change.stat] = { level = level.real, real = level.real }
				local outcome = Consumables.result(item.id, fresh)
				local full = if outcome and outcome[change.stat] then outcome[change.stat].low - level.real else 0
				if full > 0 and (level.level - level.real) * 100 < full * S.boost_left_percent then
					return { slot = item.slot, stat = change.stat }
				end
			end
		end
	end
	return nil
end

function Read.low_hitpoints(): boolean
	local hp, max = Player.hitpoints()
	return hp ~= nil and max ~= nil and hp * 100 <= max * S.eat_percent
end

function Read.needs_prayers(): boolean
	local layout = CONFIG.prayers
	return layout ~= nil and #layout.prayers > 0
end

function Read.shot_at(): boolean
	local shooters, mine = Read.monster().shooters, Read.my_index()
	for _, npc in ipairs(if shooters and mine then Npcs.find(shooters) or {} else {}) do
		if npc.interacting_player == mine then
			S.shot_at = time()
			return true
		end
	end
	return time() - S.shot_at < CONST.THREAT.calm_ms
end

function Read.sheltered(): boolean
	local safespot = CONFIG.safespot
	return safespot ~= nil and safespot.protection == nil and Read.inside()
end

function Read.prays_here(): boolean
	return Read.needs_prayers() and (not Read.sheltered() or Read.shot_at())
end

function Read.watched(tile: Tile): boolean
	local safespot, shooters, grid = CONFIG.safespot, Read.monster().shooters, Read.cover()
	if safespot == nil or safespot.protection ~= nil or shooters == nil or grid == nil then
		return false
	end
	for _, npc in ipairs(Npcs.find(shooters) or {}) do
		local from = CombatSafeSpot.nearest_tile(SafeSpot.chaser(npc, SafeSpot.size(npc)), tile)
		if Npcs.distance(from, tile) <= CONST.THREAT.tiles and CombatSafeSpot.line_of_sight(grid, from, tile) then
			return true
		end
	end
	return false
end

function Read.quick_prayers_due(): boolean
	local layout = CONFIG.prayers
	return layout ~= nil and Read.needs_prayers() and not PrayerLayout.is_quick(layout)
end

function Read.can_flick(): boolean
	local layout = CONFIG.prayers
	if not CONFIG.flick_prayers or layout == nil or (Prayer.points() or 0) <= 0 then
		return false
	end
	return Read.prays_here() and PrayerLayout.is_quick(layout)
end

function Read.layouts_ready(): boolean
	local equipment, inventory = CONFIG.equipment, CONFIG.inventory
	if equipment == nil or inventory == nil then
		return false
	end
	return EquipmentLayout.matches(equipment) == true and InventoryLayout.matches(inventory) == true
end

function Read.blocked_style(): Style?
	local layout = CONFIG.prayers
	for _, key in ipairs(if layout then layout.prayers else {}) do
		local style = CONST.OVERHEADS[key]
		if style ~= nil then
			return style
		end
	end
	return nil
end

function Read.retaliates(): boolean
	return CONFIG.flick_prayers and CONFIG.safespot == nil
end

function Read.yields(npc: Npc): boolean
	return not Read.retaliates() and Read.prayed_against(npc)
end

function Read.prayed_against(npc: Npc): boolean
	local style = Read.blocked_style()
	local ids = if style then Read.monster().styles[style] else nil
	return ids ~= nil and table.find(ids, npc.id) ~= nil
end

function Read.fighting(): Npc?
	local foe = Player.attacking()
	if foe and foe.name == Read.monster().npc then
		return foe
	end
	return nil
end

function Read.is_intruder(npc: Npc): boolean
	local shooters = Read.monster().shooters
	return CONFIG.safespot ~= nil
		and shooters ~= nil
		and npc.name == shooters
		and npc.interacting_player == Read.my_index()
		and not Read.dying(npc)
end

function Read.intruder(me: Tile): Npc?
	local shooters, grid = Read.monster().shooters, Read.cover()
	local closest: Npc? = nil
	for _, npc in ipairs(if shooters and grid then Npcs.find(shooters) or {} else {}) do
		local closer = closest == nil or Npcs.distance(npc, me) < Npcs.distance(closest, me)
		if grid and closer and Read.is_intruder(npc) then
			local chaser = SafeSpot.chaser(npc, SafeSpot.size(npc))
			if CombatSafeSpot.can_attack(grid, me, chaser, S.range) then
				closest = npc
			end
		end
	end
	return closest
end

function Read.closest(npcs: { Npc }, me: Tile): Npc?
	table.sort(npcs, function(a: Npc, b: Npc): boolean
		return Npcs.distance(a, me) < Npcs.distance(b, me)
	end)
	local best: Npc? = nil
	local best_steps = math.huge
	for i = 1, math.min(#npcs, CONST.ROUTED) do
		local route = Host.reach_route({ x = me.x, y = me.y }, Npcs.reach(npcs[i]))
		if route and route.reached and #route.tiles < best_steps then
			best, best_steps = npcs[i], #route.tiles
		end
	end
	return best
end

function Read.hidden(npc: Npc, npcs: { Npc }, me: Tile): boolean
	local shared = npc.x == me.x and npc.y == me.y
	for _, other in ipairs(npcs) do
		shared = shared or (other.index ~= npc.index and other.x == npc.x and other.y == npc.y)
	end
	return shared and Npcs.model(npc) == nil
end

function Read.my_index(): number?
	local player = Players.me()
	return if player then player.index else nil
end

function Read.in_room(npc: Npc): boolean
	local safespot = CONFIG.safespot
	if safespot == nil then
		return true
	end
	local room = safespot.room
	return npc.x >= room.x1 and npc.x <= room.x2 and npc.y >= room.y1 and npc.y <= room.y2
end

function Read.attackers(): number
	local mine = Read.my_index()
	local attackers = 0
	for _, npc in ipairs(Npcs.find(Read.monster().npc) or {}) do
		if npc.interacting_player == mine and Read.in_room(npc) and not Read.dying(npc) then
			attackers += 1
		end
	end
	return attackers
end

function Read.flick_mode(): PrayerFlick.Mode
	return if CONFIG.safespot ~= nil or Read.attackers() > 1 then "one_tick" else "lazy"
end

function Read.retaliating(): boolean
	return Read.retaliates() and time() - S.fought_at < CONST.RETALIATE_MS and Read.attackers() > 0
end

function Read.dying(npc: Npc): boolean
	return npc.index == S.dead.index and time() - S.dead.at < CONST.DEATH_MS
end

function Read.only_harmless(): boolean
	local style = Read.blocked_style()
	return S.calm and style ~= nil and Read.monster().styles[style] ~= nil
end

function Read.foe(me: Tile): Npc?
	local monster = Read.monster()
	local mine = Read.my_index()
	local only_harmless = Read.only_harmless()
	local harmful: { Npc }, harmless: { Npc } = {}, {}
	local npcs = Npcs.find(monster.npc) or {}
	for _, npc in ipairs(npcs) do
		local on_me = mine ~= nil and npc.interacting_player == mine
		local free = on_me or npc.interacting_player == -1
		local near = Npcs.distance(npc, monster.spot) <= monster.spot.reach
		local blocked = Read.prayed_against(npc)
		local wanted = blocked or on_me or not only_harmless
		if free and wanted and near and not Read.dying(npc) and not Read.hidden(npc, npcs, me) then
			table.insert(if Read.yields(npc) then harmless else harmful, npc)
		end
	end
	return Read.closest(harmful, me) or Read.closest(harmless, me)
end

function Read.any_of(tiles: { Tile }): Tile
	return tiles[Random.int(1, #tiles)]
end

function Read.stand_against(npc: Npc, me: Tile): Tile?
	local safespot = CONFIG.safespot
	if safespot == nil then
		return nil
	end
	local stands: { [string]: Tile } = {}
	for _, stand in ipairs(safespot.repel or safespot.stands) do
		stands[`{stand.x},{stand.y}`] = stand
	end
	local radius = CONST.REPEL_TILES
	local elsewhere: { [string]: boolean } = {}
	for x = me.x - radius, me.x + radius do
		for y = me.y - radius, me.y + radius do
			elsewhere[`{x},{y}`] = stands[`{x},{y}`] == nil
		end
	end
	local spots = CombatSafeSpot.find(SafeSpot.chaser(npc, SafeSpot.size(npc)), {
		range = S.range,
		radius = radius,
		exclude = elsewhere,
		npcs_hold = false,
		limit = 1,
	})
	local best = spots and spots[1]
	return if best then stands[`{best.tile.x},{best.tile.y}`] else nil
end

function Read.cover(): SafeSpot.Grid?
	local safespot, padding = CONFIG.safespot, CONST.GRID_PADDING
	if safespot == nil then
		return nil
	end
	local room = safespot.room
	local grid = SafeSpot.grid({
		x1 = room.x1 - padding,
		y1 = room.y1 - padding,
		x2 = room.x2 + padding,
		y2 = room.y2 + padding,
	})
	return grid
end

function Read.shootable(npc: Npc, grid: SafeSpot.Grid, from: Tile?): boolean
	local stand = from or S.stand
	return stand ~= nil
		and Read.in_room(npc)
		and not Read.dying(npc)
		and CombatSafeSpot.can_attack(grid, stand, SafeSpot.chaser(npc, SafeSpot.size(npc)), S.range)
end

function Read.stand_for(target: Npc?, me: Tile): Tile?
	local safespot, grid, mine = CONFIG.safespot, Read.cover(), Read.my_index()
	if safespot == nil or grid == nil then
		return nil
	end
	local foes: { Npc } = {}
	for _, npc in ipairs(if target then { target } else Npcs.find(Read.monster().npc) or {}) do
		if npc.interacting_player == mine or npc.interacting_player == -1 then
			table.insert(foes, npc)
		end
	end
	local open: { Tile } = {}
	for _, stand in ipairs(safespot.stands) do
		for _, npc in ipairs(foes) do
			if Read.shootable(npc, grid, stand) and Read.stays_in_sight(npc, grid, stand) then
				table.insert(open, stand)
				break
			end
		end
	end
	if #open == 0 then
		return nil
	end
	table.sort(open, function(a: Tile, b: Tile): boolean
		return Walker.distance(a, me) < Walker.distance(b, me)
	end)
	local nearest = open[1]
	if nearest.x == me.x and nearest.y == me.y and nearest.plane == me.plane then
		return nearest
	end
	return open[Random.int(1, math.min(#open, CONST.STAND_CHOICES))]
end

function Read.possible_starts(npc: Npc, grid: SafeSpot.Grid): { SafeSpot.Chaser }
	local at = SafeSpot.chaser(npc, SafeSpot.size(npc))
	local starts = { at }
	if npc.interacting_player == Read.my_index() then
		return starts
	end
	for dx = -1, 1 do
		for dy = -1, 1 do
			if (dx ~= 0 or dy ~= 0) and SafeSpot.can_step(grid, at.x, at.y, dx, dy, at.size) then
				table.insert(starts, { x = at.x + dx, y = at.y + dy, size = at.size })
			end
		end
	end
	return starts
end

function Read.stays_in_sight(npc: Npc, grid: SafeSpot.Grid, stand: Tile): boolean
	local safespot = CONFIG.safespot
	if safespot == nil or safespot.protection ~= nil then
		return true
	end
	for _, start in ipairs(Read.possible_starts(npc, grid)) do
		for _, step in ipairs(SafeSpot.chase(grid, start, stand).path) do
			if not CombatSafeSpot.can_attack(grid, stand, { x = step.x, y = step.y, size = start.size }, S.range) then
				return false
			end
		end
	end
	return true
end

function Read.settled(npc: Npc): boolean
	local safespot = CONFIG.safespot
	if npc.interacting_player == Read.my_index() or safespot == nil or safespot.protection ~= nil then
		return true
	end
	local seen = S.resting[npc.index]
	if seen == nil or seen.x ~= npc.x or seen.y ~= npc.y then
		S.resting[npc.index] = { x = npc.x, y = npc.y, since = time() }
		return false
	end
	return time() - seen.since >= CONST.SETTLED_MS
end

function Read.foe_from_cover(me: Tile): Npc?
	local grid = Read.cover()
	local mine = Read.my_index()
	local best: Npc? = nil
	for _, npc in ipairs(if grid then Npcs.find(Read.monster().npc) or {} else {}) do
		local free = npc.interacting_player == mine or npc.interacting_player == -1
		local closer = best == nil or Npcs.distance(npc, me) < Npcs.distance(best, me)
		local settled = Read.settled(npc)
		if
			free
			and closer
			and settled
			and grid
			and Read.shootable(npc, grid)
			and Read.stays_in_sight(npc, grid, me)
		then
			best = npc
		end
	end
	return best
end

function Read.bystanders(): { Npc }
	local others: { Npc } = {}
	for _, npc in ipairs(Npcs.find() or {}) do
		local known = npc.name == Read.monster().npc or npc.name == Read.monster().shooters
		if not known and table.find(Npcs.options(npc.id) or {}, "Attack") then
			table.insert(others, npc)
		end
	end
	return others
end

function Read.clear_of_bystanders(tile: { x: number, y: number }): boolean
	for _, npc in ipairs(Read.bystanders()) do
		if math.max(math.abs(npc.x - tile.x), math.abs(npc.y - tile.y)) <= CONST.BYSTANDER.tiles then
			return false
		end
	end
	return true
end

function Read.in_melee(me: Tile): boolean
	local grid, mine = Read.cover(), Read.my_index()
	for _, npc in ipairs(if grid then Npcs.find(Read.monster().npc) or {} else {}) do
		local on_me = npc.interacting_player == mine and not Read.dying(npc)
		if on_me and grid and SafeSpot.reached(grid, SafeSpot.chaser(npc, SafeSpot.size(npc)), me) then
			return true
		end
	end
	return false
end

function Read.covered(me: Tile): boolean
	local stand = S.stand
	return stand ~= nil and me.x == stand.x and me.y == stand.y and me.plane == stand.plane
end

function Read.in_cover(): boolean
	local me = Read.position()
	return me ~= nil and Read.covered(me)
end

function Read.should_switch(current: Npc, me: Tile): boolean
	if current.index == S.chosen or not Read.yields(current) then
		return false
	end
	local foe = Read.foe(me)
	return foe ~= nil and not Read.prayed_against(foe)
end

function Read.loot_key(item: GroundItem): string
	return `{item.id}@{item.x},{item.y}`
end

function Read.pick(name: string): string?
	local listed = string.gsub(string.lower(name), "^scroll box", "clue scroll")
	local row = string.gsub(listed, "[^a-z0-9]+", "_")
	return CONFIG.loot[row]
end

function Read.alchable(): number?
	for _, item in ipairs(Inventory.items() or {}) do
		local wanted = item.name ~= nil
			and Read.pick(item.name) == "alch"
			and (S.alch_misses[item.id] or 0) < CONST.ALCH.max_misses
			and not Read.layout_has(function(id: number): boolean
				return id == item.id
			end)
		if wanted then
			return if Magic.can_cast(CONST.ALCH.spell) then item.slot else nil
		end
	end
	return nil
end

function Read.notable(item: GroundItem): boolean
	return table.find(Read.monster().notable, string.lower(item.name or "")) ~= nil
end

function Read.picked(item: GroundItem): boolean
	local name = item.name
	if name == nil then
		return false
	end
	local pick = Read.pick(name)
	if pick ~= nil then
		return pick ~= "leave"
	end
	if Read.notable(item) then
		return true
	end
	local price, problem = ItemData.price(item.id)
	if price == nil then
		return problem == nil and table.find(CONST.LEFTOVERS, string.lower(name)) == nil
	end
	return price * item.quantity >= CONST.UNLISTED_WORTH
end

function Read.spent_ammo(item: GroundItem): boolean
	if not S.gathering or (Inventory.free_slots() or 0) == 0 then
		return false
	end
	local me = Read.position()
	if me == nil or GroundItems.distance(item, me) > CONST.AMMO_TILES then
		return false
	end
	for _, worn in ipairs(Wornitems.slots() or {}) do
		if worn.id == item.id and table.find(CONST.AMMO_SLOTS, worn.slot) then
			return true
		end
	end
	return false
end

function Read.wanted(item: GroundItem): boolean
	return item.ownership == 1 and Read.in_area(item) and (Read.picked(item) or Read.spent_ammo(item))
end

function Read.loot(me: Tile): GroundItem?
	local best: GroundItem? = nil
	local best_rank = math.huge
	for _, item in ipairs(GroundItems.find() or {}) do
		local distance = GroundItems.distance(item, me)
		local rank = if Read.notable(item) then distance - CONST.NOTABLE_FIRST else distance
		if rank < best_rank and time() >= (S.skipped_loot[Read.loot_key(item)] or 0) and Read.wanted(item) then
			best, best_rank = item, rank
		end
	end
	return best
end

function Read.loot_due(me: Tile): boolean
	local best = Read.loot(me)
	if best == nil then
		S.loot_seen_at = nil
		return false
	end
	if Read.watched(best) then
		return false
	end
	if CONFIG.safespot == nil or not Read.covered(me) then
		return true
	end
	local seen_at = S.loot_seen_at or time()
	S.loot_seen_at = seen_at
	return Read.notable(best) or Read.fighting() == nil or time() - seen_at >= S.loot_hold_ms
end

function Read.for_sack(item: GroundItem): boolean
	return not S.sack_refused
		and string.find(string.lower(item.name or ""), CONST.GRIMY) ~= nil
		and Inventory.contains_any(CONST.OPEN_HERB_SACKS)
end

function Read.pile(tile: GroundItem): ({ GroundItem }, boolean)
	local wanted: { GroundItem } = {}
	local mixed = false
	for _, item in ipairs(GroundItems.find() or {}) do
		if item.x == tile.x and item.y == tile.y and item.plane == tile.plane then
			if Read.wanted(item) then
				table.insert(wanted, item)
			else
				mixed = true
			end
		end
	end
	table.sort(wanted, function(a: GroundItem, b: GroundItem): boolean
		return Read.notable(a) and not Read.notable(b)
	end)
	return wanted, mixed
end

function Read.died(): boolean
	local died = false
	for _, message in ipairs(Chat.new_messages(S.chat_seen) or {}) do
		S.chat_seen = message.uid
		if string.find(message.text, CONST.DEATH_TEXT, 1, true) then
			died = true
		end
	end
	return died
end

function Read.scene_loading(s: ClientState): boolean
	return s.game_state == GameState.LOADING or s.game_state == GameState.HOPPING or s.game_state == GameState.LOGGED_IN
end

function Game.sign_in(): boolean
	Log.log(NAME, "Logging in")
	local ok = Login.sign_in()
	if not ok then
		Log.log(NAME, "Login failed")
		sleep(5000)
		return false
	end
	return true
end

function Game.ensure_logged_in(s: ClientState): boolean
	if s.game_state == GameState.LOGGED_IN and s.position ~= nil then
		return true
	end
	if Read.scene_loading(s) then
		sleep(100)
		return false
	end
	return Game.sign_in()
end

function Game.wait_until(done: () -> boolean, timeout_ms: number): boolean
	local deadline = time() + timeout_ms
	repeat
		if done() then
			return true
		end
		sleep(CONST.POLL_MS)
	until time() >= deadline
	return false
end

function Game.tally(ok: boolean, problem: string)
	if ok then
		S.failures_in_row = 0
		return
	end
	S.failures_in_row += 1
	stats.failures += 1
	Log.log(NAME, problem)
end

function Game.walk(to: Tile, options: Walker.WalkOptions): boolean
	options.plane = to.plane
	if Read.underground() then
		options.nav = { avoid_tiles = Read.tiles_to_avoid() }
	end
	local ok, walked = pcall(Walker.walk, to, options)
	if not ok then
		Log.log(NAME, tostring(walked))
	end
	return ok and walked
end

function Game.go_through(id: number, option: string): boolean
	local me = Read.position()
	local loc = if me then Objects.nearest(id, me) else nil
	if me == nil or loc == nil or not Objects.approach(loc, option) then
		return false
	end
	return Game.wait_until(function(): boolean
		return Read.crossed(me)
	end, CONST.CROSS_MS)
end

function Game.take_passage(passage: Passage): boolean
	local me = Read.position()
	if me == nil then
		return false
	end
	if Walker.distance(me, passage) > passage.near and not Game.walk_under_attack(passage, passage.near) then
		return false
	end
	return Loop.supplies_state() ~= nil or Game.go_through(passage.id, passage.option)
end

function Game.take_back(passage: Passage)
	local me = Read.position()
	if me == nil then
		return
	end
	if Walker.distance(me, passage) > passage.near then
		Game.walk(passage, {
			near = passage.near,
			randomize = false,
			transports = false,
			before_click = Game.let_bystanders_pass,
			on_step = function(): boolean?
				Loop.tend_prayers()
				return Loop.consumable_due() == nil and Read.underground()
			end,
		})
		return
	end
	if not Game.go_through(passage.id, passage.option) then
		Log.log(NAME, `Couldn't use {passage.option}, trying again`)
	end
end

function Game.climb_out(): boolean
	for _ = 1, CONST.CLIMB_OUT_STEPS do
		if Read.died() then
			S.blocked, S.finished = "the character died", true
			return false
		end
		local me = Read.position()
		local leg = if me then Read.leg(me) else nil
		if leg == nil then
			return me ~= nil
		end
		local due = Loop.consumable_due()
		if due then
			Handler.states[due]()
		elseif leg.dangerous and Loop.prayers_due() then
			Handler.states.PRAY()
		else
			Game.take_back(leg.back)
		end
		sleep(Random.int(60, 140))
	end
	return not Read.underground()
end

function Game.take_refuge(): boolean
	local refuge = Read.monster().refuge
	local start = Read.position()
	if refuge and start and Read.inside_area(start, refuge.area) then
		return true
	end
	if refuge == nil or start == nil or not Read.inside_area(start, refuge.from) then
		return Game.climb_out()
	end
	for _ = 1, CONST.CLIMB_OUT_STEPS do
		if Read.died() then
			S.blocked, S.finished = "the character died", true
			return false
		end
		local me = Read.position()
		if me == nil then
			return false
		end
		if Read.inside_area(me, refuge.area) then
			return true
		end
		local due = Loop.consumable_due()
		if due then
			Handler.states[due]()
		elseif Loop.prayers_due() then
			Handler.states.PRAY()
		else
			local safespot = CONFIG.safespot
			if #refuge.way == 0 and safespot then
				Game.walk_under_attack(Read.any_of(safespot.stands), 0)
			end
			for _, passage in ipairs(refuge.way) do
				if passage.plane == me.plane then
					Game.take_back(passage)
					break
				end
			end
		end
		sleep(Random.int(60, 140))
	end
	return false
end

function Game.take_stand(): string?
	local safespot = CONFIG.safespot
	if safespot == nil or S.stand ~= nil then
		return nil
	end
	local range = CombatSafeSpot.weapon_range()
	if range == nil then
		return "the weapon's range can't be read"
	end
	if range < safespot.range then
		return `safespotting needs a weapon with at least {safespot.range} tiles of range`
	end
	local prayers = CONFIG.prayers
	local me, protection = Read.position(), safespot.protection
	S.range = range
	S.stand = (if me then Read.stand_for(nil, me) else nil) or Read.any_of(safespot.stands)
	if protection and (prayers == nil or not table.find(prayers.prayers, protection)) then
		Log.log(NAME, "The prayer layout doesn't protect from their ranged attacks, so they will keep shooting")
	end
	return nil
end

function Game.lose_on_ladder(): boolean
	local me = Read.position()
	local leg = if me then Read.leg(me) else nil
	if leg == nil or not Game.take_passage(leg.back) or Read.inside() then
		return false
	end
	Game.prayers_off()
	Random.sleep(CONST.DODGE_MS[1], CONST.DODGE_MS[2])
	return true
end

function Game.let_bystanders_pass(tile: { x: number, y: number }): boolean?
	Game.wait_until(function(): boolean
		return Read.clear_of_bystanders(tile) or Read.attackers() > 0
	end, CONST.BYSTANDER.clear_ms)
	return true
end

function Game.walk_under_attack(to: Tile, near: number): boolean
	local walked = Game.walk(to, {
		near = near,
		randomize = false,
		transports = false,
		before_click = Game.let_bystanders_pass,
		accept = function(entry: Host.MenuEntry): boolean
			return entry.option == "Take"
		end,
		on_step = function(): boolean?
			Loop.tend_prayers()
			return Loop.supplies_state() == nil
		end,
	})
	return walked or Loop.supplies_state() ~= nil
end

function Game.relure(): boolean
	local safespot = CONFIG.safespot
	if safespot == nil then
		return false
	end
	local walked = #safespot.lures == 0 or Game.walk_under_attack(Read.any_of(safespot.lures), 0)
	Random.sleep(CONST.RELURE_WAIT_MS[1], CONST.RELURE_WAIT_MS[2])
	S.stand, S.meleed_at, S.fought_at = Read.any_of(safespot.stands), nil, time()
	return walked
end

function Game.consume(slot: number, stat: string): boolean
	local item = Inventory.item(slot)
	local consumable = if item then Consumables.get(item.id) else nil
	if item == nil or consumable == nil then
		return false
	end
	local before = Stats.level(stat) or 0
	Log.log(NAME, `Using {item.name or consumable.name} at {before} {stat}`)
	if not Inventory.interact_slot(slot, consumable.option) then
		return false
	end
	S.consumed_at = time()
	return Game.wait_until(function(): boolean
		return (Stats.level(stat) or 0) > before
	end, CONST.CONSUME_MS)
end

function Game.eat_for_room(slot: number): boolean
	local since_consumed = time() - S.consumed_at
	if since_consumed < CONST.CONSUME_GAP_MS then
		sleep(CONST.CONSUME_GAP_MS - since_consumed)
	end
	local free = Inventory.free_slots() or 0
	Log.log(NAME, "Eating to make room for loot")
	if not Inventory.interact_slot(slot, "Eat") then
		return false
	end
	S.consumed_at = time()
	return Game.wait_until(function(): boolean
		return (Inventory.free_slots() or 0) > free
	end, CONST.CONSUME_MS)
end

function Game.alch(slot: number)
	local item = Inventory.item(slot)
	if item == nil then
		return
	end
	local before = Inventory.count_ex(item.id) or 0
	Log.log(NAME, `High alching {item.name or item.id}`)
	local alched = Magic.cast(CONST.ALCH.spell)
		and Inventory.click_slot(slot)
		and Game.wait_until(function(): boolean
			return (Inventory.count_ex(item.id) or 0) < before
		end, CONST.ALCH.wait_ms)
	S.attacked_at = 0
	if alched then
		S.alch_misses[item.id] = nil
		return
	end
	S.alch_misses[item.id] = (S.alch_misses[item.id] or 0) + 1
	if Magic.has_selected() then
		Magic.deselect()
	end
	if S.alch_misses[item.id] >= CONST.ALCH.max_misses then
		Log.log(NAME, `{item.name or item.id} can't be alched, banking it instead`)
	end
end

function Game.open_sack(): boolean
	Log.log(NAME, "Opening the herb sack")
	if not Inventory.interact(CONST.CLOSED_HERB_SACKS, "Open") then
		return false
	end
	return Game.wait_until(function(): boolean
		return not Inventory.contains_any(CONST.CLOSED_HERB_SACKS)
	end, CONST.SACK_MS)
end

function Game.empty_sacks()
	for _, sacks in ipairs({ CONST.OPEN_HERB_SACKS, CONST.CLOSED_HERB_SACKS }) do
		for _, sack in ipairs(sacks) do
			if Bankmain.inventory.contains(sack) then
				local emptied = Bankmain.inventory.interact(sack, "Empty")
				Log.log(NAME, if emptied then `Emptied the {sack} into the bank` else `Couldn't empty the {sack}`)
				S.sack_refused = S.sack_refused and not emptied
				Random.sleep(CONST.EMPTY_PAUSE_MS[1], CONST.EMPTY_PAUSE_MS[2])
			end
		end
	end
end

function Game.attack(npc: Npc): boolean
	S.attacked_at, S.chosen, S.gathering = time(), npc.index, false
	if npc.interacting_player ~= Read.my_index() then
		S.provoked[npc.index] = true
	end
	if not Npcs.interact(npc, "Attack", if Read.in_cover() then false else nil) then
		return Npcs.refresh(npc) == nil
	end
	Game.wait_until(function(): boolean
		local foe = Player.attacking()
		return (foe ~= nil and foe.index == npc.index) or Npcs.refresh(npc) == nil
	end, CONST.ENGAGE_MS)
	return true
end

function Read.copies(of: GroundItem): number
	local copies = 0
	for _, item in ipairs(GroundItems.find() or {}) do
		if item.id == of.id and item.x == of.x and item.y == of.y and item.plane == of.plane then
			copies += 1
		end
	end
	return copies
end

function Game.take_each(items: { GroundItem }): string?
	for _, item in ipairs(items) do
		local fits = GroundItems.fits(item)
		if not fits and not Read.for_sack(item) then
			return "full"
		end
		local me = Read.position()
		local away = if me then GroundItems.distance(item, me) else 0
		local before = Read.copies(item)
		if not GroundItems.interact(item, "Take") then
			return "failed"
		end
		local gone = Game.wait_until(function(): boolean
			return Read.copies(item) < before
		end, CONST.TAKE_ONE_MS.base + away * CONST.TAKE_ONE_MS.per_tile)
		if not gone and not fits then
			S.sack_refused = true
			return "full"
		end
		if not gone then
			return "failed"
		end
		Random.sleep(CONST.TAKE_ONE_MS.pause[1], CONST.TAKE_ONE_MS.pause[2])
	end
	return nil
end

function Game.report_drops(items: { GroundItem }, before: { [number]: number })
	local names: { [number]: string } = {}
	for _, item in ipairs(items) do
		names[item.id] = string.lower(item.name or "")
	end
	for id, name in pairs(names) do
		local gained = (Inventory.count_ex(id) or 0) - before[id]
		if gained > 0 then
			Notify.drop(id, gained, table.find(Read.monster().notable, name) ~= nil)
		end
	end
end

function Read.spare_slot(): number?
	local cheapest: number? = nil
	local least = math.huge
	for _, item in ipairs(Inventory.items() or {}) do
		local worth = (ItemData.price(item.id) or math.huge) * item.quantity
		local packed = Read.layout_has(function(id: number): boolean
			return id == item.id
		end)
		if not packed and worth < least then
			cheapest, least = item.slot, worth
		end
	end
	return cheapest
end

function Game.make_room(item: GroundItem): boolean
	if #Read.leftovers() > 0 then
		return Inventory.shift_drop(Read.leftovers())
	end
	local alchable = Read.alchable()
	if alchable ~= nil then
		Game.alch(alchable)
		return true
	end
	local food = Read.food()
	if food ~= nil then
		Game.tally(Game.eat_for_room(food), "The food didn't go down")
		return true
	end
	local restore = Read.restore()
	if restore ~= nil and (Read.notable(item) or Read.restores_left() > Read.monster().reserve) then
		Log.log(NAME, "Drinking to make room for loot")
		Game.consume(restore, "Prayer")
		return true
	end
	local spare = if Read.notable(item) then Read.spare_slot() else nil
	if spare == nil then
		return false
	end
	Log.log(NAME, `Dropping something cheap to make room for {item.name or item.id}`)
	return Inventory.shift_drop_slots({ spare })
end

function Game.loot(item: GroundItem)
	S.gathering = true
	local wanted, mixed = Read.pile(item)
	Log.log(NAME, `Looting {item.name or item.id} at {item.x}, {item.y}`)
	local before: { [number]: number } = {}
	for _, drop in ipairs(wanted) do
		before[drop.id] = Inventory.count_ex(drop.id) or 0
	end
	local why: string?
	if mixed or Inventory.is_full() then
		why = Game.take_each(wanted)
	else
		why = select(2, GroundItems.take_pile({ x = item.x, y = item.y }))
	end
	Game.report_drops(wanted, before)
	S.attacked_at = 0
	if why == "full" then
		if not Game.make_room(item) then
			S.skipped_loot[Read.loot_key(item)] = time() + CONST.FULL_RETRY_MS
			S.restock = "the inventory is full"
		end
		return
	end
	if why ~= nil and not Read.notable(item) then
		S.skipped_loot[Read.loot_key(item)] = time() + Random.int(CONST.LOOT_RETRY_MS[1], CONST.LOOT_RETRY_MS[2])
	end
	Game.tally(why == nil, `Couldn't take {item.name or item.id} at {item.x}, {item.y}, trying again shortly`)
end

function Read.lying_dead(): boolean
	for _, npc in ipairs(Npcs.find() or {}) do
		if npc.index == S.dead.index then
			return true
		end
	end
	return false
end

function Game.sweep_loot()
	if time() - S.dead.at < CONST.DEATH_MS then
		Game.wait_until(function(): boolean
			return not Read.lying_dead()
		end, CONST.DEATH_MS)
		Random.sleep(CONST.DROP_SETTLE_MS[1], CONST.DROP_SETTLE_MS[2])
	end
	for _ = 1, CONST.SWEEP_STEPS do
		local me = Read.position()
		local item = if me and Read.in_area(me) then Read.loot(me) else nil
		if item == nil or (Read.low_hitpoints() and Read.food() == nil) then
			return
		end
		local due = Loop.consumable_due()
		if due then
			Handler.states[due]()
		elseif Loop.prayers_due() then
			Handler.states.PRAY()
		else
			Game.loot(item)
		end
	end
end

function Game.prayers_on(layout: PrayerLayout.Layout): boolean
	if PrayerLayout.is_quick(layout) and not Prayer.set_quick_active(true) then
		return false
	end
	return PrayerLayout.activate(layout)
end

function Game.prayers_off(): boolean
	if Prayer.is_quick_active() and not Prayer.set_quick_active(false) then
		return false
	end
	return not Prayer.is_any_active() or Prayer.deactivate_all()
end

function Game.leave_for_good()
	Log.log(NAME, "Leaving the monsters")
	if not Game.take_refuge() then
		Log.log(NAME, "Couldn't get out")
		return
	end
	Game.wait_until(function(): boolean
		return not Prayer.is_any_active() or Game.prayers_off()
	end, CONST.PRAYERS_OFF_MS)
end

function Game.prepare_layouts(): string?
	local equipment, inventory = CONFIG.equipment, CONFIG.inventory
	if equipment == nil or inventory == nil then
		return "pick an equipment and an inventory layout"
	end
	if not Bankmain.open() then
		return "couldn't open a bank"
	end
	if not EquipmentLayout.prepare(equipment) then
		return "couldn't put on the equipment layout"
	end
	if not Bankmain.open() then
		return "couldn't open a bank"
	end
	Game.empty_sacks()
	if not InventoryLayout.deposit_diff(inventory) then
		return "couldn't bank what isn't in the inventory layout"
	end
	if not InventoryLayout.withdraw(inventory) then
		S.blocked = "the bank is missing items for the inventory layout"
		return S.blocked
	end
	Bankmain.close()
	if not InventoryLayout.reorder(inventory) then
		Log.log(NAME, "Couldn't put every item in its layout slot")
	end
	return nil
end

function Game.problem(): string?
	local monster = CONFIG.monster
	if monster == nil then
		return "pick a monster"
	end
	if CONFIG.equipment == nil or CONFIG.inventory == nil then
		return "pick an equipment and an inventory layout"
	end
	if not Quests.is_complete(monster.quest) then
		return `{monster.quest} isn't done`
	end
	if (Stats.real_level("Slayer") or 1) < monster.slayer then
		return `{monster.npc}s need {monster.slayer} Slayer`
	end
	local carried = monster.carried
	if carried and not Read.layout_has(function(id: number): boolean
		return id == carried.id
	end) then
		return `the inventory layout needs a {carried.name}`
	end
	if CONFIG.prayers ~= nil and CONFIG.inventory ~= nil then
		local restores = Read.layout_restores()
		if restores > 0 and restores <= Read.monster().reserve then
			return `the inventory layout needs more than {Read.monster().reserve} prayer restores, since that many are kept for the way out`
		end
	end
	return nil
end

function Game.protect_the_way()
	local layout, protection = CONFIG.prayers, Read.monster().travel_protection
	if layout == nil or protection == nil then
		return
	end
	for _, key in ipairs(layout.prayers) do
		if CONST.OVERHEADS[key] then
			return
		end
	end
	local prayer = Prayer.prayer(protection)
	if prayer == nil or (Stats.real_level("Prayer") or 1) < prayer.level then
		return
	end
	local protected = table.clone(layout)
	protected.prayers = {}
	for _, key in ipairs(layout.prayers) do
		table.insert(protected.prayers, key)
	end
	table.insert(protected.prayers, protection)
	CONFIG.prayers = protected
	Log.log(NAME, `Adding {prayer.name} to the prayers for the way there`)
end

function Game.setup_antiban()
	Biometrics.setup_player()
	local MINUTE, SECOND = Antiban.MINUTE, Antiban.SECOND
	Antiban.set_zoom_range(0, 20)
	Antiban.set_pitch_range(80, 100)

	AntibanTasks.skills = { "Total" }
	AntibanTasks.apply_zoom_range()
	AntibanTasks.apply_pitch_range()
	Antiban.add_task(AntibanTasks.handle_randoms, 30 * SECOND, 0.33)
	Antiban.add_task(AntibanTasks.adjust_camera, 3 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_camera_task, 7 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_mouse_task, 8 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_chat_task, 120 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.lose_focus, 10 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_game_tab_task, 12 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.hover_skills, 18 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.adjust_minimap_zoom, 13 * MINUTE, 0.33)

	Antiban.add_walk_task(AntibanTasks.adjust_camera, 2 * MINUTE, 0.33)
	Antiban.add_walk_task(AntibanTasks.small_camera_rotation, 4 * MINUTE, 0.33)
	Antiban.add_walk_task(AntibanTasks.random_right_click, 5 * MINUTE, 0.33)
	Antiban.add_walk_task(AntibanTasks.random_tab, 6 * MINUTE, 0.33)

	Antiban.add_async_task(AntibanTasks.tiny_camera_rotation, 25 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.tiny_pitch_change, 45 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.tiny_zoom_change, 60 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.small_camera_rotation, 70 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.small_random_mouse, 40 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.hover_random_npc, 90 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.hover_random_player, 120 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.random_tab, 90 * SECOND, 0.4, "game")

	Antiban.add_async_task(AntibanTasks.random_tab, 40 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.toggle_tab, 70 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.hover_skills, 100 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.random_chat_tab, 60 * MINUTE, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.toggle_chat_tab, 6 * MINUTE, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.hover_random_ground_item, 120 * SECOND, 0.4, "outside")

	Antiban.sync_config()
	Log.log(NAME, "Antiban set up")
end

function Game.setup()
	while true do
		local state = game_state()
		if Game.ensure_logged_in(state) then
			break
		end
		sleep(100)
	end

	Game.setup_antiban()
	S.eat_percent, S.restore_at = Read.roll(CONST.EAT_PERCENT), Read.roll(CONST.RESTORE_AT)
	S.boost_left_percent = Read.roll(CONST.BOOST_LEFT_PERCENT)
	S.loot_hold_ms = Read.roll(CONST.LOOT_HOLD_MS)
	local last = Chat.last_message()
	S.chat_seen = if last then last.uid else -1
end

function Loop.watch_progress(s: ClientState)
	StatsReport.update(report, s.skills)
	local xp = Stats.total_experience(s.skills) or S.last_xp
	if xp > S.last_xp then
		S.last_progress_at = time()
	end
	S.last_xp = xp
end

function Loop.report_counters()
	local key = `{stats.kills}/{stats.failures}`
	if key == CONST.REPORT.counters_key then
		return
	end
	CONST.REPORT.counters_key = key
	Host.report_counters({
		{ id = "kills", label = "Kills", value = stats.kills },
		{ id = "failures", label = "Failures", value = stats.failures, percent_of = "kills" },
	})
end

function Loop.track_kill()
	local name, hp = NpcHealth.target()
	local counts = name == Read.monster().npc
	if hp == nil or not (counts or (name ~= nil and name == Read.monster().shooters)) then
		return
	end
	if hp > 0 then
		S.target_alive = true
		return
	end
	if not S.target_alive then
		return
	end
	S.target_alive = false
	local foe = Player.attacking()
	S.dead = { index = if foe then foe.index else S.chosen, at = time() }
	S.attacked_at = 0
	S.lures, S.repel_walks = 0, 0
	S.last_progress_at = time()
	if not counts then
		Log.log(NAME, `Killed {name}, which came after us`)
		return
	end
	stats.kills += 1
	Log.log(NAME, `Killed {name} ({stats.kills} so far)`)
end

function Loop.check_timeouts()
	local t = CONFIG.timeouts
	local idle = time() - S.last_progress_at
	local reason: string? = nil
	if idle >= t.idle_minutes * 60000 then
		reason = `no xp for {t.idle_minutes} minutes`
	elseif S.failures_in_row >= t.max_failures then
		reason = `{S.failures_in_row} failures in a row`
	elseif CONFIG.max_kills > 0 and stats.kills >= CONFIG.max_kills then
		Log.log(NAME, `Reached {CONFIG.max_kills} kills, stopping the script`)
		S.finished = true
		return
	end
	if reason then
		Log.log(NAME, `Stuck: {reason}, stopping the script`)
		S.blocked = reason
		S.finished = true
	end
end

function Loop.antiban_began()
	S.antiban_began_at = time()
end

function Loop.antiban_ended()
	S.last_progress_at += time() - S.antiban_began_at
end

function Loop.hook_antiban_timeouts()
	Antiban.on_start_task, Antiban.on_finish_task = Loop.antiban_began, Loop.antiban_ended
	Antiban.on_start_break, Antiban.on_finish_break = Loop.antiban_began, Loop.antiban_ended
	Antiban.on_start_sleep, Antiban.on_finish_sleep = Loop.antiban_began, Loop.antiban_ended
end

function Loop.set_calm(calm: boolean)
	if S.calm == calm then
		return
	end
	S.calm = calm
	Log.log(
		NAME,
		if calm then "The monsters don't attack on their own anymore" else "The monsters attack on their own again"
	)
end

function Loop.watch_aggression(me: Tile)
	local mine = Read.my_index()
	local npcs = Npcs.find(Read.monster().npc)
	if mine == nil or npcs == nil then
		return
	end
	local current = Player.attacking()
	local calm_since: { [number]: number } = {}
	local provoked: { [number]: boolean }, hunters: { [number]: boolean } = {}, {}
	local attacked, ignored = false, false
	for _, npc in ipairs(npcs) do
		local index = npc.index
		local on_me = npc.interacting_player == mine
		local mark = S.provoked[index] or (not on_me and current ~= nil and current.index == index)
		if Read.dying(npc) then
			continue
		elseif mark then
			provoked[index] = true
		elseif on_me then
			hunters[index] = true
			attacked = attacked or not S.hunters[index]
		elseif npc.interacting_player == -1 and Npcs.distance(npc, me) <= CONST.CALM.tiles then
			calm_since[index] = S.calm_since[index] or time()
			ignored = ignored or time() - calm_since[index] >= CONST.CALM.ms
		end
	end
	S.provoked, S.hunters = provoked, hunters
	S.calm_since = if attacked then {} else calm_since
	if attacked or ignored then
		Loop.set_calm(not attacked)
	end
end

function Loop.consumable_due(): ("EAT" | "DRINK")?
	if time() - S.consumed_at < CONST.CONSUME_GAP_MS then
		return nil
	end
	if Read.low_hitpoints() and Read.food() ~= nil then
		return "EAT"
	end
	if Read.prays_here() and (Prayer.points() or 0) <= S.restore_at and Read.restore() ~= nil then
		return "DRINK"
	end
	return nil
end

function Loop.supplies_state(): State?
	if time() - S.consumed_at < CONST.CONSUME_GAP_MS then
		return nil
	end
	if Read.low_hitpoints() then
		if Read.food() ~= nil then
			return "EAT"
		end
		S.restock = "out of food"
		if not Read.layout_has_food() then
			S.stop_after_bank = "hitpoints fell low with no food in the inventory layout"
		end
		return "LEAVE"
	end
	if Read.prays_here() and (Prayer.points() or 0) <= S.restore_at then
		if Read.restores_left() > Read.monster().reserve then
			return "DRINK"
		end
		if Read.layout_has_restores() and not Read.sheltered() then
			S.restock = "out of prayer restores"
			return "LEAVE"
		end
	end
	if Read.out_of_ammo() then
		S.restock = "out of ammo"
		return "LEAVE"
	end
	return nil
end

function Loop.stuck_in_melee(me: Tile): boolean
	if not Read.in_melee(me) then
		S.meleed_at = nil
		return false
	end
	local since = S.meleed_at or time()
	S.meleed_at = since
	return time() - since >= CONST.MELEED_MS
end

function Loop.change_stand(target: Npc?, me: Tile): boolean
	local stand = Read.stand_for(target, me)
	if stand == nil or (stand.x == me.x and stand.y == me.y) then
		return false
	end
	S.stand = stand
	return true
end

function Loop.cover_state(me: Tile): State
	if not Read.covered(me) then
		return "TAKE_COVER"
	end
	if Loop.stuck_in_melee(me) then
		return "RELURE"
	end
	local current, grid = Read.fighting(), Read.cover()
	if current ~= nil and grid ~= nil and Read.shootable(current, grid) then
		S.fought_at = time()
		return "FIGHT"
	end
	if current ~= nil and time() - S.fought_at >= CONST.UNSEEN_MS and Loop.change_stand(current, me) then
		return "TAKE_COVER"
	end
	if current == nil and Read.alchable() ~= nil then
		return "ALCH"
	end
	if Read.foe_from_cover(me) ~= nil then
		return "ATTACK"
	end
	if current == nil and Loop.change_stand(nil, me) then
		return "TAKE_COVER"
	end
	local safespot = CONFIG.safespot
	if Read.attackers() == 0 or (safespot and #safespot.lures == 0) then
		S.fought_at = if current then S.fought_at else time()
		return "FIGHT"
	end
	return if time() - S.fought_at < CONST.STRAY_MS then "FIGHT" else "RELURE"
end

function Loop.tend_prayers()
	local me = Read.position()
	local leg = if me then Read.leg(me) else nil
	if leg == nil or not leg.dangerous or time() < S.tend_at then
		return
	end
	S.tend_at = time() + CONST.THREAT.look_ms
	if Loop.prayers_due() then
		S.tend_at = time() + CONST.THREAT.retry_ms
		Handler.states.PRAY()
	elseif #Read.monster().legs > 1 and Prayer.is_any_active() and not (Read.prays_here() and Read.threatened()) then
		S.tend_at = time() + CONST.THREAT.retry_ms
		Log.log(NAME, "Nothing that shoots is near, turning the prayers off")
		Game.prayers_off()
	end
end

function Loop.prayers_due(): boolean
	local layout = CONFIG.prayers
	if layout == nil or S.flicking or not Read.prays_here() or (Prayer.points() or 0) <= 0 then
		return false
	end
	if not Read.threatened() then
		return false
	end
	return not PrayerLayout.is_active(layout)
end

function Loop.passage_state(leg: Leg): State?
	if S.restock then
		return "LEAVE"
	end
	local supplies = Loop.supplies_state()
	if supplies or not leg.dangerous then
		return supplies
	end
	return if Loop.prayers_due() then "PRAY" else "ENTER"
end

function Loop.area_state(me: Tile): State
	Loop.track_kill()
	if next(Read.monster().styles) ~= nil then
		Loop.watch_aggression(me)
	end
	local treasure = Read.loot(me)
	if treasure ~= nil and Read.notable(treasure) and not Read.watched(treasure) then
		return Loop.consumable_due() or (if Loop.prayers_due() then "PRAY" else "LOOT")
	end
	if S.restock then
		return "LEAVE"
	end
	local no_stand = Game.take_stand()
	if no_stand then
		Log.log(NAME, `Can't go on: {no_stand}`)
		S.blocked, S.finished = no_stand, true
		return "LOADING"
	end
	local supplies = Loop.supplies_state()
	if supplies then
		return supplies
	end
	if Loop.prayers_due() then
		return "PRAY"
	end
	if Read.needs_prayers() and not Read.prays_here() and Prayer.is_any_active() then
		return "UNPRAY"
	end
	if Read.intruder(me) ~= nil then
		return "REPEL"
	end
	local spot = Read.monster().spot
	if CONFIG.safespot == nil and Walker.distance(me, spot) > spot.reach + CONST.LEASH then
		return "RETURN"
	end
	if time() - S.consumed_at >= CONST.CONSUME_GAP_MS and Read.boost() ~= nil then
		return "BOOST"
	end
	if #Read.leftovers() > 0 then
		return "TIDY"
	end
	if Inventory.contains_any(CONST.CLOSED_HERB_SACKS) then
		return "OPEN_SACK"
	end
	if Read.loot_due(me) then
		return "LOOT"
	end
	local retaliates = Combat.auto_retaliate()
	if (Read.retaliates() and retaliates == false) or (CONFIG.safespot ~= nil and retaliates == true) then
		return "SET_RETALIATE"
	end
	if CONFIG.safespot ~= nil then
		return Loop.cover_state(me)
	end
	local current = Read.fighting()
	if current ~= nil then
		S.fought_at = time()
	end
	if current ~= nil and not Read.should_switch(current, me) then
		return "FIGHT"
	end
	if current == nil and Read.alchable() ~= nil then
		return "ALCH"
	end
	return if Read.retaliating() then "FIGHT" else "ATTACK"
end

function Loop.get_state(): State
	local s = game_state()
	if not (s.game_state == GameState.LOGGED_IN and s.position ~= nil) then
		return if Read.scene_loading(s) then "LOADING" else "LOGIN"
	end
	Loop.watch_progress(s)
	Loop.report_counters()

	if not S.checked then
		S.checked = true
		local problem = Game.problem()
		if problem then
			Log.log(NAME, `Can't go on: {problem}`)
			S.blocked, S.finished = problem, true
			return "LOADING"
		end
		Game.protect_the_way()
	end
	if Read.died() then
		S.blocked, S.finished = "the character died", true
		return "LOADING"
	end
	local me: Tile = { x = s.position.x, y = s.position.y, plane = s.position.plane or 0 }
	local leg = Read.leg(me)
	if leg and leg.onward == nil then
		return Loop.area_state(me)
	end
	S.calm, S.calm_since, S.provoked, S.hunters = false, {}, {}, {}
	S.stand = nil
	if leg then
		local urgent = Loop.passage_state(leg)
		if urgent then
			return urgent
		end
	end
	if Prayer.is_any_active() then
		return "UNPRAY"
	end
	if S.restock then
		return "BANK"
	end
	if Read.quick_prayers_due() then
		return "SET_QUICK_PRAYERS"
	end
	local entrance = Read.monster().entrance
	local at_entrance = me.plane == entrance.plane and Walker.distance(me, entrance) <= entrance.near
	if not leg and not at_entrance then
		return "TRAVEL"
	end
	return Loop.consumable_due() or "ENTER"
end

function Loop.flick()
	local began = time()
	S.flicking = true
	PrayerFlick.wait_while(function(): boolean
		return time() - began < CONST.FLICK_MS and Loop.get_state() == "FIGHT"
	end, { mode = Read.flick_mode })
	S.flicking = false
end

Handler.states = {
	LOADING = function()
		sleep(100)
	end,
	LOGIN = function()
		Game.sign_in()
	end,
	UNPRAY = function()
		Log.log(NAME, "Away from the monsters, turning the prayers off")
		Game.tally(Game.prayers_off(), "The prayers didn't turn off")
	end,
	SET_QUICK_PRAYERS = function()
		Log.log(NAME, "Setting the prayer layout as the quick prayers")
		Game.tally(PrayerLayout.set_quick(CONFIG.prayers :: PrayerLayout.Layout), "The quick prayers weren't set")
	end,
	BANK = function()
		Log.log(NAME, `Banking: {S.restock}`)
		local problem = Game.prepare_layouts()
		Game.tally(problem == nil, `Couldn't restock: {problem}`)
		if S.blocked then
			S.finished = true
		end
		if problem then
			return
		end
		S.restock, S.last_progress_at = nil, time()
		if S.stop_after_bank then
			S.blocked, S.finished = S.stop_after_bank, true
			return
		end
		Antiban.do_antiban()
	end,
	TRAVEL = function()
		local entrance = Read.monster().entrance
		Log.log(NAME, `Travelling to the {Read.monster().npc}s`)
		Game.tally(Game.walk(entrance, { near = entrance.near }), "Couldn't reach the entrance")
	end,
	ENTER = function()
		local me = Read.position()
		local leg = if me then Read.leg(me) else nil
		local passage = if leg then leg.onward else Read.monster().entrance
		Log.log(NAME, "Going in")
		Game.tally(passage ~= nil and Game.take_passage(passage), "Couldn't get in")
		S.fought_at = time()
	end,
	LEAVE = function()
		Log.log(NAME, `Leaving to bank: {S.restock}`)
		Game.sweep_loot()
		Game.tally(Bankmain.travel() or Game.climb_out(), "Couldn't get out")
	end,
	EAT = function()
		local slot = Read.food()
		if slot == nil then
			return
		end
		Game.tally(Game.consume(slot, "Hitpoints"), "The food didn't go down")
		S.eat_percent = Read.roll(CONST.EAT_PERCENT)
	end,
	PRAY = function()
		Log.log(NAME, "Turning the prayers on")
		Game.tally(Game.prayers_on(CONFIG.prayers :: PrayerLayout.Layout), "The prayers didn't switch on")
	end,
	SET_RETALIATE = function()
		local on = Read.retaliates()
		Log.log(NAME, `Turning auto retaliate {if on then "on" else "off"}`)
		Game.tally(Combat.set_auto_retaliate(on), "Auto retaliate didn't change")
	end,
	DRINK = function()
		local slot = Read.restore()
		if slot == nil then
			return
		end
		Game.tally(Game.consume(slot, "Prayer"), "The prayer restore didn't go down")
		S.restore_at = Read.roll(CONST.RESTORE_AT)
	end,
	BOOST = function()
		local boost = Read.boost()
		if boost then
			Game.tally(Game.consume(boost.slot, boost.stat), "The potion didn't go down")
			S.boost_left_percent = Read.roll(CONST.BOOST_LEFT_PERCENT)
		end
	end,
	TIDY = function()
		Log.log(NAME, "Dropping the empty containers")
		Game.tally(Inventory.shift_drop(Read.leftovers()), "Couldn't drop the empty containers")
	end,
	OPEN_SACK = function()
		Game.tally(Game.open_sack(), "Couldn't open the herb sack")
	end,
	LOOT = function()
		local me = Read.position()
		local item = if me then Read.loot(me) else nil
		if item then
			Game.loot(item)
			S.loot_hold_ms = Read.roll(CONST.LOOT_HOLD_MS)
		end
	end,
	ALCH = function()
		local slot = Read.alchable()
		if slot ~= nil then
			Game.alch(slot)
		end
	end,
	RETURN = function()
		local spot = Read.monster().spot
		Log.log(NAME, `Walking to the {Read.monster().npc}s at {spot.x}, {spot.y}`)
		local walked = Game.walk(spot, {
			near = CONST.SPOT_NEAR,
			transports = false,
			on_step = function(): boolean?
				return not Read.low_hitpoints()
			end,
		})
		Game.tally(walked or Read.low_hitpoints(), "Couldn't reach the fighting spot")
	end,
	REPEL = function()
		local me = Read.position()
		local intruder = if me then Read.intruder(me) else nil
		if intruder == nil then
			return
		end
		local stand = if me then Read.stand_against(intruder, me) else nil
		if me == nil or stand == nil or S.repel_walks >= CONST.MAX_REPEL_WALKS then
			Log.log(NAME, `No spot holds off the {intruder.name}, losing it on the ladder`)
			S.repel_walks = 0
			Game.tally(Game.lose_on_ladder(), "Couldn't get away from it")
			return
		end
		S.stand, S.fought_at = stand, time()
		if not Read.covered(me) then
			S.repel_walks += 1
			Log.log(NAME, `{intruder.name} came after us, safespotting it from {stand.x}, {stand.y}`)
			Game.tally(Game.walk_under_attack(stand, 0), "Couldn't reach the safespot")
			return
		end
		local foe = Player.attacking()
		if foe ~= nil and foe.index == intruder.index then
			Random.sleep(100, 300)
		elseif time() - S.attacked_at >= CONST.ATTACK_GAP_MS then
			Log.log(NAME, `Attacking {intruder.name} {intruder.id} at {intruder.x}, {intruder.y}`)
			Game.tally(Game.attack(intruder), `Couldn't attack {intruder.name}`)
		end
	end,
	TAKE_COVER = function()
		Log.log(NAME, "Walking to the safespot")
		S.gathering = false
		Game.tally(S.stand ~= nil and Game.walk_under_attack(S.stand, 0), "Couldn't reach the safespot")
		S.fought_at = time()
	end,
	RELURE = function()
		S.lures += 1
		if S.lures > CONST.MAX_LURES then
			S.blocked, S.finished = `the {Read.monster().npc}s keep reaching the safespot`, true
			return
		end
		Log.log(NAME, `Luring the {Read.monster().npc}s around the safespot again`)
		Game.tally(Game.relure(), "Couldn't lure them again")
	end,
	ATTACK = function()
		if time() - S.dead.at < CONST.DEATH_MS and Read.lying_dead() then
			Game.wait_until(function(): boolean
				return not Read.lying_dead()
			end, CONST.DEATH_MS)
			Random.sleep(CONST.DROP_SETTLE_MS[1], CONST.DROP_SETTLE_MS[2])
			return
		end
		if time() - S.attacked_at < CONST.ATTACK_GAP_MS then
			return
		end
		local me = Read.position()
		local foe = if me == nil then nil elseif CONFIG.safespot then Read.foe_from_cover(me) else Read.foe(me)
		if foe == nil then
			Antiban.do_async_tasks("game")
			if not Antiban.do_antiban() then
				Random.sleep(300, 700)
			end
			return
		end
		Log.log(NAME, `Attacking {foe.name} {foe.id} at {foe.x}, {foe.y}`)
		Game.tally(Game.attack(foe), `Couldn't attack {foe.name}`)
	end,
	FIGHT = function()
		Antiban.do_async_tasks("game")
		if Read.can_flick() then
			Loop.flick()
		else
			Random.sleep(100, 300)
		end
	end,
}

local last_stray_at = 0
local function close_stray()
	if not Toplevel.has_interface() or time() - last_stray_at < 2000 then
		return
	end
	last_stray_at = time()
	Log.log(NAME, `Closing the {Toplevel.interface_name() or "interface"} that is in the way`)
	Toplevel.escape_clear()
end

function Loop.restore_tabs()
	if Toplevel.has_interface() then
		return
	end
	Inventory.open()
	ChatTabs.open("all")
end

function Loop.wrap_up()
	if CONFIG.monster and Read.underground() then
		Game.sweep_loot()
		Game.leave_for_good()
	end
	local settled, why = Handoff.settle()
	if not settled then
		error(`Couldn't leave the account settled: {why}`, 0)
	end
	if S.blocked then
		Handoff.blocked(S.blocked)
	else
		Handoff.done()
	end
end

function Loop.main()
	while not S.finished do
		if Handoff.finishing() then
			Log.log(NAME, "The queue asked to wrap up")
			break
		end
		Game.poll_settings()
		local state: State = Loop.get_state()
		Loop.check_timeouts()
		if S.finished then
			break
		end
		close_stray()
		if state ~= "LOGIN" and state ~= "LOADING" then
			Loop.restore_tabs()
		end
		Handler.states[state]()

		Antiban.do_async_tasks("outside")
		sleep(Random.int(60, 140))
	end
end

function Loop.run()
	Game.apply_settings(Host.settings())
	Log.log(NAME, `{NAME} started`)
	Game.setup()
	if CONFIG.monster and not Read.underground() and not Read.layouts_ready() then
		S.restock = "the layouts aren't on"
	end
	S.last_progress_at, S.failures_in_row, S.fought_at = time(), 0, time()
	Loop.hook_antiban_timeouts()

	local ok, err = pcall(Loop.main)
	if not ok then
		if CONFIG.monster and Read.underground() then
			pcall(Game.leave_for_good)
		end
		error(err, 0)
	end
	Loop.wrap_up()
	Log.log(NAME, "Done")
end

Loop.run()
