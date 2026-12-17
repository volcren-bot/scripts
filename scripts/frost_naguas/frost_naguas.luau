--!strict
local Host = require("@volcren/host")
local game_state = Host.game_state
local sleep = Host.sleep
local time = Host.time
type ClientState = Host.ClientState
local Antiban = require("@volcren/antiban")
local AntibanTasks = require("@volcren/antiban_tasks")
local Bankmain = require("@volcren/bankmain")
local Biometrics = require("@volcren/biometrics")
local Chat = require("@volcren/chat")
local ChatTabs = require("@volcren/chat_tabs")
local Consumables = require("@volcren/consumables")
local EquipmentLayout = require("@volcren/equipment_layout")
local GameState = require("@volcren/game_state")
local GroundItems = require("@volcren/ground_items")
local Handoff = require("@volcren/handoff")
local Inventory = require("@volcren/inventory")
local InventoryLayout = require("@volcren/inventory_layout")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local Magic = require("@volcren/magic")
local Mouse = require("@volcren/mouse")
local Notify = require("@volcren/notify")
local NpcHealth = require("@volcren/npc_health")
local Npcs = require("@volcren/npcs")
local Player = require("@volcren/player")
local Players = require("@volcren/players")
local Prayer = require("@volcren/prayer")
local PrayerLayout = require("@volcren/prayer_layout")
local Projection = require("@volcren/projection")
local Random = require("@volcren/random")
local SafeSpot = require("@volcren/safespot")
local SpotAnims = require("@volcren/spot_anims")
local Stats = require("@volcren/stats")
local StatsReport = require("@volcren/stats_report")
local Toplevel = require("@volcren/toplevel")
local Walker = require("@volcren/walker")
local Wornitems = require("@volcren/wornitems")
type GroundItem = Host.GroundItem
type Npc = Host.Npc

local NAME = "Frost Naguas"

local CONST = {
	REPORT = { counters_key = "" },
	ROOM = {
		plane = 0,
		box = { x1 = 1602, y1 = 9619, x2 = 1658, y2 = 9644 },
		lift = { x1 = 1632, y1 = 9631, x2 = 1633, y2 = 9632 },
		spread = 8,
	},
	EXIT = { x = 1644, y = 3222, plane = 0 },
	WALK_NEAR = 1,
	EXIT_NEAR = 3,
	NAGUA = "Frost Nagua",
	PROTECT = "Protect from Magic",
	MOTH = { npc = "Moonlight moth", jarred = 28893, catch = "Catch", release = "Release" },
	JAR = "Butterfly jar",
	JAR_ID = 10012,
	NETS = { "Magic insect net", "Insect net" } :: { number | string },
	HUNTER = { barehanded = 85, net = 75 },
	RESTORE_AT = { mode = 20, min = 16, max = 28 },
	FULL_GAP = { mode = 3, min = 0, max = 10 },
	BOOST_LEFT_PERCENT = { mode = 50, min = 30, max = 70 },
	LEAVE_HP_PERCENT = 45,
	PRAY_RETRY_MS = 600,
	PRAYERS_OFF_MS = 6000,
	ICICLES = { spots = { 2769, 2770 }, react_ms = { 60, 180 }, settle_ms = 1200 },
	STEPS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } },
	CATCH_MISSES = 6,
	MISS_PAUSE_MS = { 400, 900 },
	CATCH_TIMEOUT_MS = 8000,
	CAUGHT_GRACE_MS = 1200,
	UNREACHABLE = { text = "I can't reach that", skip_ms = 20000 },
	MOTH_WAIT_MS = 30000,
	MOTH_SPAWN = { radius = 5, wait_ms = 15000 },
	MOTH_PAUSE_MS = 90000,
	RESTORE_WAIT_MS = 2400,
	LOOT_RETRY_MS = { 3000, 6000 },
	CATCH_RESERVE = 12,
	VIAL = 229,
	ALCH = {
		spell = "High Level Alchemy",
		unlisted = { "rune mace" },
		wait_ms = 3600,
		max_misses = 2,
	},
	SKIP_LOOT = { "talisman", "water rune" },
	NOTABLE = { "pendant of ates (inert)", "glacial temotli" },
	TAKE_ONE_MS = { base = 2400, per_tile = 600, pause = { 60, 250 } },
	DRINK_GAP_MS = 1900,
	EQUIP_WAIT_MS = 2400,
	ENGAGE_MS = 3000,
	DEATH_MS = 6000,
	DROP_WAIT_MS = { 1200, 2200 },
	LAST_LOOT_PILES = 4,
	ATTACK_GAP_MS = 4000,
	TAKE_MS = 2400,
	REACT_MS = { 250, 900 },
	POLL_MS = 100,
}

local Read, Game, Loop, Handler = {}, {}, {}, {}

local CONFIG = {
	max_kills = 0,
	equipment = nil :: EquipmentLayout.Layout?,
	inventory = nil :: InventoryLayout.Layout?,
	prayers = nil :: PrayerLayout.Layout?,
	loot = {} :: { [string]: string },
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
	skip: { [string]: boolean },
	restock: string?,
	stop_after_bank: string?,
	catching: boolean,
	catch_paused_until: number,
	moth_missing_since: number?,
	moth_spawn: Tile?,
	unreachable: { [number]: number },
	restore_at: number,
	full_gap: number,
	boost_left_percent: number,
	attacked_at: number,
	target_alive: boolean,
	catch_misses: number,
	drank_at: number,
	alch_misses: { [number]: number },
	dodged_at: number,
	dead: { index: number, at: number },
	skipped_loot: { [string]: number },
}

function Read.with_moths(layout: InventoryLayout.Layout?): InventoryLayout.Layout?
	if layout == nil then
		return nil
	end
	for _, slot in ipairs(layout.slots) do
		if table.find(slot.ids, CONST.JAR_ID) and not table.find(slot.ids, CONST.MOTH.jarred) then
			table.insert(slot.ids, CONST.MOTH.jarred)
		end
	end
	return layout
end

function Game.apply_settings(values: { [string]: any })
	CONFIG.max_kills = values.max_kills or CONFIG.max_kills
	CONFIG.equipment = values.equipment
	CONFIG.inventory = Read.with_moths(values.inventory)
	CONFIG.prayers = values.prayers
	CONFIG.loot = values.loot or {}
end

function Game.poll_settings()
	local values = Host.form_update()
	if values then
		Game.apply_settings(values)
		Log.log(NAME, "Settings updated")
	end
end

local S: RunState = {
	finished = false,
	blocked = nil,
	antiban_began_at = 0,
	last_progress_at = 0,
	last_xp = 0,
	failures_in_row = 0,
	skip = {},
	restock = nil,
	stop_after_bank = nil,
	catching = false,
	catch_paused_until = 0,
	moth_missing_since = nil,
	moth_spawn = nil,
	unreachable = {},
	restore_at = 0,
	full_gap = 0,
	boost_left_percent = CONST.BOOST_LEFT_PERCENT.mode,
	attacked_at = 0,
	target_alive = false,
	catch_misses = 0,
	drank_at = 0,
	alch_misses = {},
	dodged_at = 0,
	dead = { index = -1, at = 0 },
	skipped_loot = {},
}

type State =
	"LOADING"
	| "LOGIN"
	| "UNPRAY"
	| "BANK"
	| "TRAVEL"
	| "PRAY"
	| "DODGE"
	| "RELEASE"
	| "DRINK"
	| "BOOST"
	| "TIDY"
	| "CATCH"
	| "REARM"
	| "LOOT"
	| "ATTACK"
	| "FIGHT"

local report = StatsReport.new()

type Tile = { x: number, y: number, plane: number }

function Read.in_box(x: number, y: number): boolean
	local box = CONST.ROOM.box
	return x >= box.x1 and x <= box.x2 and y >= box.y1 and y <= box.y2
end

function Read.in_room(p: Tile): boolean
	return p.plane == CONST.ROOM.plane and Read.in_box(p.x, p.y)
end

function Read.position(): Tile?
	local pos = game_state().position
	if pos == nil then
		return nil
	end
	return { x = pos.x, y = pos.y, plane = pos.plane or 0 }
end

function Read.my_index(): number?
	local me = Players.me()
	return me and me.index
end

function Read.roll(range: { mode: number, min: number, max: number }): number
	return Biometrics.random_mode_integer(range.mode, range.min, range.max)
end

function Read.restore_ids(): { [number]: boolean }
	local ids = {}
	for _, c in ipairs(Consumables.raising("Prayer", 0)) do
		for _, id in ipairs(c.ids) do
			ids[id] = true
		end
	end
	return ids
end

function Read.potion(): (number?, string?)
	local restores = Read.restore_ids()
	for _, item in ipairs(Inventory.items() or {}) do
		if item.id ~= CONST.MOTH.jarred and restores[item.id] then
			local c = Consumables.get(item.id)
			return item.slot, if c then c.option else "Drink"
		end
	end
	return nil, nil
end

type Boost = { slot: number, option: string, stat: string, name: string }

function Read.boost(): Boost?
	local levels = Consumables.levels()
	if levels == nil then
		return nil
	end
	for _, item in ipairs(Inventory.items() or {}) do
		local c = Consumables.get(item.id)
		for _, change in ipairs(if c then c.changes else {}) do
			local level = levels[change.stat]
			if change.boost and level ~= nil and (change.flat > 0 or change.percent > 0) then
				local fresh = table.clone(levels)
				fresh[change.stat] = { level = level.real, real = level.real }
				local outcome = Consumables.result(item.id, fresh)
				local full = if outcome and outcome[change.stat] then outcome[change.stat].low - level.real else 0
				if full > 0 and (level.level - level.real) * 100 < full * S.boost_left_percent then
					return {
						slot = item.slot,
						option = (c :: Consumables.Consumable).option,
						stat = change.stat,
						name = item.name or "a potion",
					}
				end
			end
		end
	end
	return nil
end

function Read.layout_restores(): boolean
	local layout = CONFIG.inventory
	if layout == nil then
		return false
	end
	local restores = Read.restore_ids()
	for _, slot in ipairs(layout.slots) do
		if restores[slot.id] then
			return true
		end
		for _, id in ipairs(slot.ids) do
			if restores[id] then
				return true
			end
		end
	end
	return false
end

function Read.jarred(): number
	return Inventory.count(CONST.MOTH.jarred) or 0
end

function Read.empty_jars(): number
	return Inventory.count(CONST.JAR) or 0
end

function Read.net_worn(): boolean
	for _, net in ipairs(CONST.NETS) do
		if Wornitems.is_wearing(net) then
			return true
		end
	end
	return false
end

function Read.catch_method(): ("barehanded" | "net")?
	local hunter = Stats.level("Hunter") or 0
	if hunter >= CONST.HUNTER.barehanded then
		return "barehanded"
	end
	if hunter >= CONST.HUNTER.net and (Read.net_worn() or Inventory.contains_any(CONST.NETS)) then
		return "net"
	end
	return nil
end

function Read.praying(): boolean
	if not Prayer.is_on(CONST.PROTECT) then
		return false
	end
	local layout = CONFIG.prayers
	return layout == nil or PrayerLayout.is_active(layout)
end

function Read.layouts_ready(): boolean
	local equipment, inventory = CONFIG.equipment, CONFIG.inventory
	if equipment == nil or inventory == nil then
		return false
	end
	return EquipmentLayout.matches(equipment) == true and InventoryLayout.matches(inventory) == true
end

function Read.low_hitpoints(): boolean
	local hp, max = Player.hitpoints()
	return hp ~= nil and max ~= nil and max > 0 and hp * 100 <= max * CONST.LEAVE_HP_PERCENT
end

function Read.pick(name: string): string?
	local listed = string.gsub(name, "^scroll box", "clue scroll")
	local row = string.gsub(listed, "[^a-z0-9]+", "_")
	return CONFIG.loot[row]
end

function Read.ignored(item: GroundItem): boolean
	if item.id == CONST.VIAL then
		return true
	end
	local name = string.lower(item.name or "")
	local pick = Read.pick(name)
	if pick ~= nil then
		return pick == "leave"
	end
	for _, skip in ipairs(CONST.SKIP_LOOT) do
		if string.find(name, skip, 1, true) ~= nil then
			return true
		end
	end
	return false
end

type Tidy = { kind: "vial" } | { kind: "combine", a: number, b: number } | { kind: "alch", slot: number }

function Read.partial_restores(): (number?, number?)
	local restores = Read.restore_ids()
	local first: { [string]: number } = {}
	for _, item in ipairs(Inventory.items() or {}) do
		local c = Consumables.get(item.id)
		if c and item.id ~= CONST.MOTH.jarred and restores[item.id] and #c.ids > 1 and c.ids[1] ~= item.id then
			local seen = first[c.name]
			if seen ~= nil then
				return seen, item.slot
			end
			first[c.name] = item.slot
		end
	end
	return nil, nil
end

function Read.in_layouts(id: number): boolean
	local equipment, inventory = CONFIG.equipment, CONFIG.inventory
	for _, slot in ipairs(if equipment then equipment.slots else {}) do
		if slot.id == id then
			return true
		end
	end
	for _, slot in ipairs(if inventory then inventory.slots else {}) do
		if slot.id == id or table.find(slot.ids, id) then
			return true
		end
	end
	return false
end

function Read.alchs(name: string): boolean
	local pick = Read.pick(name)
	if pick == nil then
		return table.find(CONST.ALCH.unlisted, name) ~= nil
	end
	return pick == "alch"
end

function Read.alchable(): number?
	for _, item in ipairs(Inventory.items() or {}) do
		local wanted = Read.alchs(string.lower(item.name or ""))
			and (S.alch_misses[item.id] or 0) < CONST.ALCH.max_misses
			and not Read.in_layouts(item.id)
		if wanted then
			return if Magic.can_cast(CONST.ALCH.spell) then item.slot else nil
		end
	end
	return nil
end

function Read.tidy(): Tidy?
	if (Inventory.count(CONST.VIAL) or 0) > 0 then
		return { kind = "vial" }
	end
	local a, b = Read.partial_restores()
	if a ~= nil and b ~= nil then
		return { kind = "combine", a = a, b = b }
	end
	local slot = Read.alchable()
	if slot ~= nil then
		return { kind = "alch", slot = slot }
	end
	return nil
end

function Read.loot_key(item: GroundItem): string
	return `{item.id}@{item.x},{item.y}`
end

function Read.wanted(item: GroundItem): boolean
	return item.ownership == 1
		and item.plane == CONST.ROOM.plane
		and Read.in_box(item.x, item.y)
		and not Read.ignored(item)
end

function Read.loot(me: Tile): { GroundItem }
	local out = {}
	for _, item in ipairs(GroundItems.find() or {}) do
		if Read.wanted(item) and time() >= (S.skipped_loot[Read.loot_key(item)] or 0) then
			table.insert(out, item)
		end
	end
	table.sort(out, function(a: GroundItem, b: GroundItem): boolean
		return GroundItems.distance(a, me) < GroundItems.distance(b, me)
	end)
	return out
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
	return wanted, mixed
end

function Read.held(items: { GroundItem }): { [number]: number }
	local held: { [number]: number } = {}
	for _, item in ipairs(items) do
		held[item.id] = Inventory.count(item.id) or 0
	end
	return held
end

function Read.notable(name: string): boolean
	return table.find(CONST.NOTABLE, string.lower(name)) ~= nil
end

function Read.fighting(): Npc?
	local foe = Player.attacking()
	if foe and foe.name == CONST.NAGUA then
		return foe
	end
	return nil
end

function Read.foe(me: Tile): Npc?
	local mine = Read.my_index()
	local best: Npc? = nil
	local best_rank = math.huge
	for _, npc in ipairs(Npcs.find(CONST.NAGUA) or {}) do
		local on_me = mine ~= nil and npc.interacting_player == mine
		local free = npc.interacting_player == -1
		local dying = npc.index == S.dead.index and time() - S.dead.at < CONST.DEATH_MS
		if Read.in_box(npc.x, npc.y) and (on_me or free) and not dying then
			local rank = Npcs.distance(me, npc) + (if on_me then 0 else 1000)
			if rank < best_rank then
				best, best_rank = npc, rank
			end
		end
	end
	return best
end

function Read.reachable(npc: Npc): boolean
	local me = Walker.position()
	if me == nil then
		return false
	end
	local route = Host.reach_route({ x = me.x, y = me.y }, Npcs.reach(npc))
	return route ~= nil and route.reached
end

function Read.moth(me: Tile): Npc?
	local candidates: { { npc: Npc, d: number } } = {}
	for _, npc in ipairs(Npcs.find(CONST.MOTH.npc) or {}) do
		local skipped_at = S.unreachable[npc.index]
		local skipped = skipped_at ~= nil and time() - skipped_at < CONST.UNREACHABLE.skip_ms
		local spawn = S.moth_spawn
		local at_spawn = spawn == nil
			or math.max(math.abs(npc.x - spawn.x), math.abs(npc.y - spawn.y)) <= CONST.MOTH_SPAWN.radius
		if Read.in_box(npc.x, npc.y) and not skipped and at_spawn then
			table.insert(candidates, { npc = npc, d = Npcs.distance(me, npc) })
		end
	end
	table.sort(candidates, function(a: { npc: Npc, d: number }, b: { npc: Npc, d: number }): boolean
		return a.d < b.d
	end)
	for _, c in ipairs(candidates) do
		if Read.reachable(c.npc) then
			return c.npc
		end
	end
	return nil
end

function Read.icicles_under(me: Tile): boolean
	if time() - S.dodged_at < CONST.ICICLES.settle_ms then
		return false
	end
	local spots = SpotAnims.at(me, CONST.ICICLES.spots)
	return spots ~= nil and #spots > 0
end

function Read.dodge_tile(me: Tile): Tile?
	local around = SafeSpot.grid_around(me, 2)
	if around == nil then
		return nil
	end
	local grid = SafeSpot.occupy(around)
	local occupied = grid.occupied or {}
	local marked: { [string]: boolean } = {}
	for _, spot in ipairs(SpotAnims.find(CONST.ICICLES.spots) or {}) do
		local tile = SpotAnims.tile(spot)
		marked[`{tile.x},{tile.y}`] = true
	end
	local options: { Tile } = {}
	for _, step in ipairs(CONST.STEPS) do
		local x, y = me.x + step[1], me.y + step[2]
		local key = `{x},{y}`
		local free = not marked[key] and not occupied[key] and Read.in_box(x, y)
		if free and SafeSpot.can_step(grid, me.x, me.y, step[1], step[2]) then
			table.insert(options, { x = x, y = y, plane = me.plane })
		end
	end
	local best: Tile? = options[1]
	local best_distance = math.huge
	for _, tile in ipairs(options) do
		local d = Read.mouse_distance(tile)
		if d < best_distance then
			best, best_distance = tile, d
		end
	end
	return best
end

function Read.mouse_distance(tile: Tile): number
	local quad = Projection.tile(tile)
	local mouse = Mouse.position()
	if quad == nil or mouse == nil then
		return math.huge
	end
	local x = (quad.top.x + quad.right.x + quad.bottom.x + quad.left.x) / 4
	local y = (quad.top.y + quad.right.y + quad.bottom.y + quad.left.y) / 4
	return math.sqrt((x - mouse.x) ^ 2 + (y - mouse.y) ^ 2)
end

function Read.catch_done(): boolean
	local points, level = Prayer.points()
	if points == nil or level == nil then
		return false
	end
	return Read.empty_jars() == 0 and points >= level - S.full_gap
end

function Read.room_tile(): Tile
	local room = CONST.ROOM
	local lift, spread = room.lift, room.spread
	while true do
		local x = Random.int(lift.x1 - spread, lift.x2 + spread)
		local y = Random.int(lift.y1 - spread, lift.y2 + spread)
		if x < lift.x1 or x > lift.x2 or y < lift.y1 or y > lift.y2 then
			return { x = x, y = y, plane = room.plane }
		end
	end
end

function Read.scene_loading(s: ClientState): boolean
	return s.game_state == GameState.LOADING or s.game_state == GameState.HOPPING or s.game_state == GameState.LOGGED_IN
end

function Read.refresh_snapshot(state: ClientState): boolean
	return state.position ~= nil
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

function Game.pray(): boolean
	if not Prayer.set(CONST.PROTECT, true) then
		return false
	end
	local layout = CONFIG.prayers
	return layout == nil or PrayerLayout.activate(layout)
end

function Game.travel_to_room()
	local tile = Read.room_tile()
	Log.log(NAME, `Travelling to the frost naguas at {tile.x}, {tile.y}`)
	local prayed, tried_at = false, 0
	local options: Walker.WalkOptions = {
		near = CONST.WALK_NEAR,
		plane = tile.plane,
		on_step = function(): boolean?
			local at = Read.position()
			if not prayed and at ~= nil and Read.in_room(at) and time() - tried_at >= CONST.PRAY_RETRY_MS then
				tried_at = time()
				Log.log(NAME, "In the room, praying")
				prayed = Game.pray()
			end
			return nil
		end,
	}
	local ok, walked = pcall(Walker.walk, tile, options)
	if ok and walked then
		S.failures_in_row = 0
		return
	end
	S.failures_in_row += 1
	Log.log(NAME, `Couldn't reach the frost naguas: {if ok then "the walk stopped" else tostring(walked)}`)
end

function Game.leave_room()
	Log.log(NAME, "Leaving the frost naguas")
	local options: Walker.WalkOptions = { near = CONST.EXIT_NEAR, plane = CONST.EXIT.plane }
	local ok, walked = pcall(Walker.walk, CONST.EXIT, options)
	if not (ok and walked) then
		Log.log(NAME, `Couldn't leave the room: {if ok then "the walk stopped" else tostring(walked)}`)
		return
	end
	Game.wait_until(function(): boolean
		return not Prayer.is_any_active() or (Prayer.deactivate_all() and not Prayer.is_any_active())
	end, CONST.PRAYERS_OFF_MS)
end

function Game.check_restores(): string?
	if Read.catch_method() ~= nil or Read.layout_restores() then
		return nil
	end
	return `there's no way to restore prayer: Hunter {CONST.HUNTER.net} with an insect net, Hunter {CONST.HUNTER.barehanded}, or a prayer restore in the inventory layout`
end

function Game.reroll()
	S.restore_at = Read.roll(CONST.RESTORE_AT)
	S.full_gap = Read.roll(CONST.FULL_GAP)
	S.boost_left_percent = Read.roll(CONST.BOOST_LEFT_PERCENT)
end

function Game.restored_by(action: () -> boolean): boolean
	local before = Prayer.points() or 0
	if not action() then
		return false
	end
	S.drank_at = time()
	Game.wait_until(function(): boolean
		return (Prayer.points() or 0) > before
	end, CONST.RESTORE_WAIT_MS)
	Game.reroll()
	return true
end

function Game.release(): boolean
	Log.log(NAME, `Releasing a moonlight moth at {Prayer.points() or 0} prayer`)
	return Game.restored_by(function(): boolean
		return Inventory.interact(CONST.MOTH.jarred, CONST.MOTH.release)
	end)
end

function Game.drink(): boolean
	local slot, option = Read.potion()
	if slot == nil then
		return false
	end
	local item = Inventory.item(slot)
	Log.log(NAME, `Drinking {item and item.name or "a prayer restore"} at {Prayer.points() or 0} prayer`)
	return Game.restored_by(function(): boolean
		return Inventory.interact_slot(slot, option)
	end)
end

function Game.boost(): boolean
	local boost = Read.boost()
	if boost == nil then
		return true
	end
	local before = Stats.level(boost.stat) or 0
	Log.log(NAME, `Drinking {boost.name} at {boost.stat} {before}`)
	if not Inventory.interact_slot(boost.slot, boost.option) then
		return false
	end
	S.drank_at = time()
	return Game.wait_until(function(): boolean
		return (Stats.level(boost.stat) or 0) > before
	end, CONST.RESTORE_WAIT_MS)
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

function Game.tidy(): boolean
	local tidy = Read.tidy()
	if tidy == nil then
		return true
	end
	if tidy.kind == "vial" then
		Log.log(NAME, "Dropping the empty vials")
		return Inventory.drop(CONST.VIAL)
	end
	if tidy.kind == "combine" then
		Log.log(NAME, "Combining prayer restore doses")
		return Inventory.combine_slots(tidy.a, tidy.b)
	end
	Game.alch(tidy.slot)
	return true
end

function Game.wield_net(): boolean
	Log.log(NAME, "Wielding the insect net")
	if not Inventory.interact(CONST.NETS, "Wield") then
		return false
	end
	return Game.wait_until(Read.net_worn, CONST.EQUIP_WAIT_MS)
end

function Game.catch(moth: Npc): boolean
	Random.sleep(CONST.REACT_MS[1], CONST.REACT_MS[2])
	local now = Npcs.refresh(moth)
	if now == nil then
		return true
	end
	local last = Chat.last_message()
	local seen = if last then last.uid else -1
	local points, jarred = Prayer.points() or 0, Read.jarred()
	if not Npcs.approach(now, CONST.MOTH.catch) then
		return false
	end
	local deadline = time() + CONST.CATCH_TIMEOUT_MS
	local gone_at: number? = nil
	repeat
		for _, m in ipairs(Chat.new_messages(seen) or {}) do
			seen = m.uid
			if string.find(m.text, CONST.UNREACHABLE.text, 1, true) then
				S.unreachable[now.index] = time()
				Log.log(NAME, `Can't reach the moth at {now.x}, {now.y}`)
				return true
			end
		end
		if (Prayer.points() or 0) > points or Read.jarred() > jarred then
			Log.log(NAME, if Read.jarred() > jarred then "Jarred a moonlight moth" else "Caught a moonlight moth")
			return true
		end
		if Npcs.refresh(now) == nil then
			gone_at = gone_at or time()
			if time() - (gone_at :: number) >= CONST.CAUGHT_GRACE_MS then
				return true
			end
		end
		sleep(CONST.POLL_MS)
	until time() >= deadline
	Log.log(NAME, "Didn't catch the moonlight moth")
	return false
end

function Game.dodge(): boolean
	Random.sleep(CONST.ICICLES.react_ms[1], CONST.ICICLES.react_ms[2])
	local me = Read.position()
	local tile = if me then Read.dodge_tile(me) else nil
	if tile == nil then
		Log.log(NAME, "Icicles underfoot and nowhere to step")
		return false
	end
	Log.log(NAME, `Stepping off the icicles to {tile.x}, {tile.y}`)
	S.dodged_at, S.attacked_at = time(), 0
	return Walker.click_tile(tile)
end

function Game.attack(npc: Npc): boolean
	S.attacked_at = time()
	if not Npcs.interact(npc, "Attack") then
		return Npcs.refresh(npc) == nil
	end
	Game.wait_until(function(): boolean
		return Player.attacking() ~= nil or Npcs.refresh(npc) == nil
	end, CONST.ENGAGE_MS)
	return true
end

function Game.engage(me: Tile): boolean
	local foe = Read.foe(me)
	if foe == nil then
		return false
	end
	if time() - S.attacked_at < CONST.ATTACK_GAP_MS then
		return true
	end
	Log.log(NAME, `Attacking the frost nagua at {foe.x}, {foe.y}`)
	if Game.attack(foe) then
		S.failures_in_row = 0
	else
		S.failures_in_row += 1
		Log.log(NAME, "Couldn't attack the frost nagua")
	end
	return true
end

function Game.fight_while_waiting(me: Tile)
	local equipment = CONFIG.equipment
	if equipment ~= nil and EquipmentLayout.matches(equipment) == false then
		Log.log(NAME, "No moth up yet, back to the weapon while waiting")
		EquipmentLayout.equip(equipment)
		S.attacked_at = 0
		return
	end
	if Read.fighting() == nil then
		Game.engage(me)
	end
end

function Game.take_each(items: { GroundItem }): string?
	for _, item in ipairs(items) do
		if not GroundItems.fits(item) then
			return "full"
		end
		local me = Read.position()
		local away = if me then GroundItems.distance(item, me) else 0
		if not GroundItems.interact(item, "Take") then
			return "failed"
		end
		local gone = Game.wait_until(function(): boolean
			return GroundItems.refresh(item) == nil
		end, CONST.TAKE_ONE_MS.base + away * CONST.TAKE_ONE_MS.per_tile)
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
		names[item.id] = item.name or tostring(item.id)
	end
	for id, had in pairs(before) do
		local gained = (Inventory.count(id) or 0) - had
		if gained > 0 then
			Notify.drop(id, gained, Read.notable(names[id]))
		end
	end
end

function Game.loot(item: GroundItem)
	if not GroundItems.fits(item) then
		S.restock = "the inventory is full"
		return
	end
	local wanted, mixed = Read.pile(item)
	local before = Read.held(wanted)
	local why: string?
	if mixed then
		why = Game.take_each(wanted)
	else
		why = select(2, GroundItems.take_pile({ x = item.x, y = item.y }))
	end
	Game.report_drops(wanted, before)
	if why == nil then
		S.failures_in_row = 0
		return
	end
	if why == "full" then
		S.restock = "the inventory is full"
		return
	end
	Log.log(NAME, `Couldn't take {item.name or item.id} at {item.x}, {item.y} ({why}), trying again shortly`)
	S.skipped_loot[Read.loot_key(item)] = time() + Random.int(CONST.LOOT_RETRY_MS[1], CONST.LOOT_RETRY_MS[2])
	S.failures_in_row += 1
end

function Game.loot_last()
	if S.blocked or time() - S.dead.at > CONST.DEATH_MS then
		return
	end
	sleep(Random.int(CONST.DROP_WAIT_MS[1], CONST.DROP_WAIT_MS[2]))
	for _ = 1, CONST.LAST_LOOT_PILES do
		local me = Read.position()
		local loot = if me then Read.loot(me) else {}
		if #loot == 0 or S.restock then
			return
		end
		Game.loot(loot[1])
	end
end

function Game.prepare_layouts(): (boolean, string?)
	local equipment, inventory = CONFIG.equipment, CONFIG.inventory
	if equipment == nil or inventory == nil then
		return false, "pick an equipment and an inventory layout"
	end
	Log.log(NAME, "Getting the layouts from the bank")
	if not Bankmain.open() then
		return false, "couldn't open a bank"
	end
	if not EquipmentLayout.prepare(equipment) then
		return false, "couldn't put on the equipment layout"
	end
	if not Bankmain.open() then
		return false, "couldn't open a bank"
	end
	if not InventoryLayout.deposit_diff(inventory) then
		return false, "couldn't bank what isn't in the inventory layout"
	end
	if not InventoryLayout.withdraw(inventory) then
		return false, "the bank is missing items for the inventory layout"
	end
	Bankmain.close()
	if not InventoryLayout.reorder(inventory) then
		Log.log(NAME, "Couldn't put every item in its layout slot")
	end
	return true, nil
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
		if Game.ensure_logged_in(state) and Read.refresh_snapshot(state) then
			break
		end
		sleep(100)
	end

	Game.setup_antiban()
	Game.reroll()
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
	if name ~= CONST.NAGUA or hp == nil then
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
	S.dead = { index = if foe then foe.index else -1, at = time() }
	stats.kills += 1
	S.last_progress_at = time()
	Log.log(NAME, `Killed a frost nagua ({stats.kills} so far)`)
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

function Loop.room_state(me: Tile): State
	Loop.track_kill()
	if Read.low_hitpoints() then
		S.restock, S.stop_after_bank = "low hitpoints", "hitpoints fell low with no food in the layout"
		return "BANK"
	end
	if Read.icicles_under(me) then
		return "DODGE"
	end
	local points = Prayer.points() or 0
	if points > 0 and not Read.praying() then
		return "PRAY"
	end
	if S.catching then
		if Read.catch_done() then
			Log.log(NAME, `Done catching at {points} prayer`)
			S.catching = false
			Game.reroll()
		elseif points <= CONST.CATCH_RESERVE and Read.jarred() > 0 then
			return "RELEASE"
		elseif #Read.loot(me) > 0 then
			return "LOOT"
		elseif Read.catch_method() ~= nil and time() >= S.catch_paused_until then
			return "CATCH"
		else
			S.catching = false
		end
	end
	if points <= S.restore_at then
		if Read.jarred() > 0 then
			return "RELEASE"
		end
		if Read.catch_method() ~= nil and time() >= S.catch_paused_until then
			Log.log(NAME, `Catching moonlight moths at {points} prayer`)
			S.catching, S.moth_missing_since, S.moth_spawn = true, nil, nil
			return "CATCH"
		end
		if Read.potion() ~= nil then
			return "DRINK"
		end
		S.restock = "out of prayer restores"
		return "BANK"
	end
	local equipment = CONFIG.equipment
	if equipment ~= nil and EquipmentLayout.matches(equipment) == false then
		return "REARM"
	end
	if time() - S.drank_at >= CONST.DRINK_GAP_MS and Read.boost() ~= nil then
		return "BOOST"
	end
	if #Read.loot(me) > 0 then
		return "LOOT"
	end
	if Read.tidy() ~= nil then
		return "TIDY"
	end
	if Read.fighting() ~= nil then
		return "FIGHT"
	end
	return "ATTACK"
end

function Loop.get_state(): State
	local skipped = S.skip
	S.skip = {}

	local s = game_state()
	if not (s.game_state == GameState.LOGGED_IN and s.position ~= nil) then
		return if Read.scene_loading(s) then "LOADING" else "LOGIN"
	end
	if not Read.refresh_snapshot(s) then
		return "LOADING"
	end
	Loop.watch_progress(s)
	Loop.report_counters()

	local me = s.position :: Tile
	if S.restock then
		return "BANK"
	end
	if Read.in_room(me) then
		return Loop.room_state(me)
	end
	if Prayer.is_any_active() then
		return "UNPRAY"
	end
	if not Read.layouts_ready() then
		S.restock = "the layouts aren't on"
		return "BANK"
	end
	if (Prayer.points() or 0) <= S.restore_at then
		if Read.jarred() > 0 then
			return "RELEASE"
		end
		if Read.potion() ~= nil then
			return "DRINK"
		end
	end
	if skipped["TRAVEL"] then
		return "LOADING"
	end
	return "TRAVEL"
end

Handler.states = {
	LOADING = function()
		sleep(100)
	end,
	LOGIN = function()
		Game.sign_in()
	end,
	UNPRAY = function()
		Log.log(NAME, "Away from the naguas, turning the prayers off")
		Prayer.deactivate_all()
	end,
	BANK = function()
		Log.log(NAME, `Banking: {S.restock or "restocking"}`)
		local ready, why = Game.prepare_layouts()
		if not ready then
			S.failures_in_row += 1
			Log.log(NAME, `Couldn't restock: {why}`)
			if why == "the bank is missing items for the inventory layout" then
				S.blocked, S.finished = why, true
			end
			return
		end
		S.failures_in_row, S.restock = 0, nil
		if S.stop_after_bank then
			S.blocked, S.finished = S.stop_after_bank, true
			return
		end
		local problem = Game.check_restores()
		if problem then
			S.blocked, S.finished = problem, true
		end
	end,
	TRAVEL = function()
		Game.travel_to_room()
	end,
	PRAY = function()
		Log.log(NAME, "Turning the prayers on")
		if Game.pray() then
			S.failures_in_row = 0
		else
			S.failures_in_row += 1
			Log.log(NAME, "The prayers didn't switch on")
		end
	end,
	DODGE = function()
		if not Game.dodge() then
			S.dodged_at = time()
		end
	end,
	TIDY = function()
		if not Game.tidy() then
			S.failures_in_row += 1
		end
	end,
	BOOST = function()
		if not Game.boost() then
			S.failures_in_row += 1
		end
	end,
	RELEASE = function()
		if not Game.release() then
			S.failures_in_row += 1
		end
	end,
	DRINK = function()
		if not Game.drink() then
			S.failures_in_row += 1
		end
	end,
	CATCH = function()
		local me = Read.position()
		local moth = if me then Read.moth(me) else nil
		if moth == nil then
			S.moth_missing_since = S.moth_missing_since or time()
			local waited = time() - (S.moth_missing_since :: number)
			if S.moth_spawn ~= nil and waited >= CONST.MOTH_SPAWN.wait_ms then
				Log.log(NAME, "No moth back at this spawn, picking another")
				S.moth_spawn, S.moth_missing_since = nil, nil
				return
			end
			if waited >= CONST.MOTH_WAIT_MS then
				Log.log(NAME, "No moonlight moth to catch, trying something else for a while")
				S.catching, S.catch_paused_until = false, time() + CONST.MOTH_PAUSE_MS
				return
			end
			if me and Player.in_combat() then
				Game.fight_while_waiting(me)
			end
			Antiban.do_async_tasks("game")
			return
		end
		S.moth_missing_since = nil
		if S.moth_spawn == nil then
			S.moth_spawn = { x = moth.x, y = moth.y, plane = CONST.ROOM.plane }
		end
		if Read.catch_method() == "net" and not Read.net_worn() and not Game.wield_net() then
			S.failures_in_row += 1
			return
		end
		if Game.catch(moth) then
			S.catch_misses = 0
			return
		end
		S.catch_misses += 1
		Random.sleep(CONST.MISS_PAUSE_MS[1], CONST.MISS_PAUSE_MS[2])
		if S.catch_misses >= CONST.CATCH_MISSES then
			Log.log(NAME, `Missed {S.catch_misses} moths in a row, trying something else for a while`)
			S.catch_misses, S.catching, S.catch_paused_until = 0, false, time() + CONST.MOTH_PAUSE_MS
			S.failures_in_row += 1
		end
	end,
	REARM = function()
		Log.log(NAME, "Putting the equipment layout back on")
		if EquipmentLayout.equip(CONFIG.equipment :: EquipmentLayout.Layout) then
			S.failures_in_row = 0
		else
			S.restock = "the equipment layout isn't in the inventory"
		end
	end,
	LOOT = function()
		local me = Read.position()
		local loot = if me then Read.loot(me) else {}
		if #loot > 0 then
			Game.loot(loot[1])
		end
	end,
	ATTACK = function()
		local since_death = time() - S.dead.at
		if since_death < CONST.DROP_WAIT_MS[1] then
			sleep(math.max(0, Random.int(CONST.DROP_WAIT_MS[1], CONST.DROP_WAIT_MS[2]) - since_death))
			return
		end
		local me = Read.position()
		if me == nil or not Game.engage(me) then
			Antiban.do_async_tasks("game")
			if not Antiban.do_antiban() then
				sleep(Random.int(300, 700))
			end
		end
	end,
	FIGHT = function()
		Antiban.do_async_tasks("game")
		local me = Read.position()
		Game.wait_until(function(): boolean
			return me ~= nil and Read.icicles_under(me)
		end, Random.int(150, 400))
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
	local me = Read.position()
	if me and Read.in_room(me) then
		Game.loot_last()
		Game.leave_room()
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

function Loop.run()
	Game.apply_settings(Host.settings())
	Log.log(NAME, `{NAME} started`)
	Game.setup()
	local ready, why = Game.prepare_layouts()
	why = why or Game.check_restores()
	if not ready or why then
		Log.log(NAME, `Can't start: {why}`)
		S.blocked, S.finished = why, true
	end
	S.last_progress_at, S.failures_in_row = time(), 0
	Loop.hook_antiban_timeouts()

	local ok, err = pcall(Loop.main)
	if not ok then
		local me = Read.position()
		if me and Read.in_room(me) then
			pcall(Game.leave_room)
		end
		error(err, 0)
	end
	Loop.wrap_up()
	Log.log(NAME, "Done")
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

Loop.run()
