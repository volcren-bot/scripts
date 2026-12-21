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
local Camera = require("@volcren/camera")
local Chat = require("@volcren/chat")
local ChatTabs = require("@volcren/chat_tabs")
local CombatSafeSpot = require("@volcren/combat_safespot")
local Consumables = require("@volcren/consumables")
local Crazy = require("./crazy")
local Deranged = require("./deranged")
local EquipmentLayout = require("@volcren/equipment_layout")
local Ferox = require("@volcren/ferox")
local GameState = require("@volcren/game_state")
local Gravestone = require("@volcren/gravestone")
local GroundItems = require("@volcren/ground_items")
local Handoff = require("@volcren/handoff")
local Inventory = require("@volcren/inventory")
local InventoryLayout = require("@volcren/inventory_layout")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local Logout = require("@volcren/logout")
local Magic = require("@volcren/magic")
local Notify = require("@volcren/notify")
local Npcs = require("@volcren/npcs")
local Player = require("@volcren/player")
local Prayer = require("@volcren/prayer")
local PrayerFlick = require("@volcren/prayer_flick")
local PrayerLayout = require("@volcren/prayer_layout")
local Projectiles = require("@volcren/projectiles")
local Random = require("@volcren/random")
local SafeSpot = require("@volcren/safespot")
local Stats = require("@volcren/stats")
local StatsReport = require("@volcren/stats_report")
local Toplevel = require("@volcren/toplevel")
local Transports = require("@volcren/transports")
local Walker = require("@volcren/walker")
local Wilderness = require("@volcren/wilderness")
local Wornitems = require("@volcren/wornitems")
type GroundItem = Host.GroundItem
type Npc = Host.Npc

type Tile = Deranged.Tile
type Archaeologist = Deranged.Archaeologist

local ARCHAEOLOGISTS: { Archaeologist } = { Crazy, Deranged }
local BOSS: Archaeologist = Deranged
local NAME = "Archaeologist"

local CONST = {
	REPORT = { counters_key = "" },
	BOOK = 1260,
	BOOK_WAIT_MS = 300,
	BOOK_SPLASH = 1,
	DODGE = {
		away = 4,
		best = 5,
		max_steps = 7,
		candidates = 20,
		safe_from_step = 3,
		click_tries = 3,
		sight_checks = 2,
	},
	SPECIAL_HOLD_MS = 3000,
	BOOKS_CLEAR_MS = 700,
	MELEE_RANGE = 1,
	KEEP_AWAY = { min = 5, max = 7, steps = 5 },
	SIGHT = {
		steps = 8,
		stuck_penalty = 300,
		walk_penalty = 40,
		walk_steps = 3,
		predict_steps = 12,
		wait_ms = 2400,
		gap_ms = 1200,
	},
	ATTACK_RANGE = 7,
	STEEL_RING = { 30895, 30896, 30897 },
	STEEL_RING_NAME = "steel ring",
	ALWAYS_TAKE = { "shark" },
	LEAVE_TELEPORT = "Ring of dueling: Ferox Enclave",
	FEROX = { x = 3131, y = 3632, plane = 0 },
	SAFE_WILDERNESS = 20,
	SOUTH_SEARCH = 60,
	SOUTH_PAST = 2,
	PROTECT = "Protect from Missiles",
	PROTECT_KEY = "protect_from_missiles",
	FLICK_MS = 10000,
	EAT_BELOW_MAX = { mode = 15, min = 13, max = 19 },
	RESTORE_AT = { mode = 15, min = 10, max = 22 },
	LEAVE_HP = 40,
	LEAVE_PRAYER = 8,
	MIN_FOOD_TO_STAY = 2,
	GRAVE_FOOD = 4,
	GRAVE_RESTORES = 3,
	GRAVE_ROOM = 8,
	GRAVE_FRESH_MS = 5000,
	GRAVE_APPEARS_MS = 5000,
	RINGS = {
		"Ring of dueling(1)",
		"Ring of dueling(2)",
		"Ring of dueling(3)",
		"Ring of dueling(4)",
		"Ring of dueling(5)",
		"Ring of dueling(6)",
		"Ring of dueling(7)",
		"Ring of dueling(8)",
	},
	ALCH = { spell = "High Level Alchemy", wait_ms = 3600, max_misses = 2 },
	DEATH_TEXT = "Oh dear, you are dead!",
	LOOT_RETRY_MS = { 3000, 6000 },
	TAKE_ONE_MS = { base = 2400, per_tile = 600, pause = { 60, 250 } },
	DROP_WAIT_MS = { 1200, 2200 },
	DEPOSIT_WAIT_MS = 2400,
	LOGGED_OUT_MS = { mode = 120000, min = 60000, max = 240000 },
	DRINK_GAP_MS = 1800,
	EAT_GAP_MS = 1800,
	ATTACK_GAP_MS = 3000,
	PRAY_RETRY_MS = 1200,
	REACT_MS = { 40, 160 },
	POLL_MS = 40,
}

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

local Read, Game, Route, Fight, Grave, Loop, Handler = {}, {}, {}, {}, {}, {}, {}

local CONFIG = {
	max_kills = 0,
	max_deaths = 3,
	max_grave_fee = 500000,
	equipment = nil :: EquipmentLayout.Layout?,
	inventory = nil :: InventoryLayout.Layout?,
	prayers = nil :: PrayerLayout.Layout?,
	flick_prayers = false,
	flick_layout = nil :: PrayerLayout.Layout?,
	loot = {} :: { [string]: string },
	timeouts = { idle_minutes = 8, max_failures = 5 },
}

local stats = { kills = 0, deaths = 0, failures = 0, specials = 0, book_hits = 0 }

type RunState = {
	finished: boolean,
	blocked: string?,
	antiban_began_at: number,
	last_progress_at: number,
	last_xp: number,
	failures_in_row: number,
	restock: string?,
	recovering: boolean,
	grave_packed: boolean,
	chat_seen: number,
	arena: { [string]: boolean },
	arena_list: { Tile },
	grid: SafeSpot.Grid?,
	range: number?,
	sighted_at: number,
	unseen_since: number,
	boss_size: number?,
	eat_at: number,
	restore_at: number,
	special_at: number,
	special_origin: Tile?,
	dodge_to: Tile?,
	threat: string?,
	escaping: boolean,
	back_in_at: number,
	flicking: boolean,
	books_seen_at: number,
	attacked_at: number,
	ate_at: number,
	drank_at: number,
	prayed_at: number,
	boss_seen_at: number,
	boss_dead_at: number,
	last_hp: number,
	alch_misses: { [number]: number },
	skipped_loot: { [string]: number },
	skip: { [string]: boolean },
}

local S: RunState = {
	finished = false,
	blocked = nil,
	antiban_began_at = 0,
	last_progress_at = 0,
	last_xp = 0,
	failures_in_row = 0,
	restock = nil,
	recovering = false,
	grave_packed = false,
	chat_seen = 0,
	arena = {},
	arena_list = {},
	grid = nil,
	range = nil,
	sighted_at = 0,
	unseen_since = 0,
	boss_size = nil,
	eat_at = 55,
	restore_at = CONST.RESTORE_AT.mode,
	special_at = 0,
	special_origin = nil,
	dodge_to = nil,
	threat = nil,
	escaping = false,
	back_in_at = 0,
	flicking = false,
	books_seen_at = 0,
	attacked_at = 0,
	ate_at = 0,
	drank_at = 0,
	prayed_at = 0,
	boss_seen_at = 0,
	boss_dead_at = 0,
	last_hp = 0,
	alch_misses = {},
	skipped_loot = {},
	skip = {},
}

type State =
	"LOADING"
	| "LOGIN"
	| "LEAVE"
	| "UNPRAY"
	| "POOL"
	| "BANK"
	| "GRAVE_BANK"
	| "TRAVEL"
	| "SWAMP"
	| "ENTER"
	| "DODGE"
	| "EAT"
	| "DRINK"
	| "PRAY"
	| "KEEP_AWAY"
	| "ATTACK"
	| "FIGHT"
	| "GRAVE"
	| "LOOT"
	| "ALCH"
	| "WAIT"
	| "LOGOUT"
	| "ESCAPE"
	| "REPOSITION"
	| "LOGGED_OUT"

local report = StatsReport.new()

function Game.flick_layout(layout: PrayerLayout.Layout?): PrayerLayout.Layout
	local keys = { [CONST.PROTECT_KEY] = true }
	for _, key in ipairs(if layout then layout.prayers else {}) do
		keys[key] = true
	end
	local prayers = {}
	for _, key in ipairs(Prayer.QUICK_ORDER) do
		if keys[key] then
			table.insert(prayers, key)
		end
	end
	return { name = if layout then layout.name else NAME, prayers = prayers } :: PrayerLayout.Layout
end

function Read.picked(setting: string?): Archaeologist
	for _, archaeologist in ipairs(ARCHAEOLOGISTS) do
		if archaeologist.setting == setting then
			return archaeologist
		end
	end
	return BOSS
end

function Game.apply_settings(values: { [string]: any })
	local picked = Read.picked(values.archaeologist)
	if picked ~= BOSS then
		BOSS, S.arena, S.arena_list = picked, {}, {}
	end
	CONFIG.max_kills = values.max_kills or CONFIG.max_kills
	CONFIG.max_deaths = values.max_deaths or CONFIG.max_deaths
	CONFIG.max_grave_fee = values.max_grave_fee or CONFIG.max_grave_fee
	CONFIG.equipment = values.equipment
	CONFIG.inventory = values.inventory
	CONFIG.prayers = values.prayers
	CONFIG.flick_prayers = values.flick_prayers == true
	CONFIG.flick_layout = Game.flick_layout(values.prayers)
	CONFIG.loot = values[BOSS.loot_setting] or {}
end

function Game.poll_settings()
	local values = Host.form_update()
	if values then
		Game.apply_settings(values)
		Log.log(NAME, "Settings updated")
	end
end

function Read.position(): Tile?
	local pos = game_state().position
	if pos == nil then
		return nil
	end
	return { x = pos.x, y = pos.y, plane = pos.plane or 0 }
end

function Read.cheb(ax: number, ay: number, bx: number, by: number): number
	return math.max(math.abs(ax - bx), math.abs(ay - by))
end

function Read.in_box(x: number, y: number, box: { x1: number, y1: number, x2: number, y2: number }): boolean
	return x >= box.x1 and x <= box.x2 and y >= box.y1 and y <= box.y2
end

function Read.inside(p: Tile): boolean
	return BOSS.inside(p)
end

function Read.in_arena(): boolean
	local me = Read.position()
	return me ~= nil and Read.inside(me)
end

function Read.key(x: number, y: number): string
	return `{x},{y}`
end

function Read.roll(range: { mode: number, min: number, max: number }): number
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

function Read.food(): number?
	local healing = Read.ids_raising("Hitpoints", 1)
	for _, item in ipairs(Inventory.items() or {}) do
		local c = Consumables.get(item.id)
		if healing[item.id] and c ~= nil and c.option == "Eat" then
			return item.slot
		end
	end
	return nil
end

function Read.food_count(): number
	local healing = Read.ids_raising("Hitpoints", 1)
	local n = 0
	for _, item in ipairs(Inventory.items() or {}) do
		local c = Consumables.get(item.id)
		if healing[item.id] and c ~= nil and c.option == "Eat" then
			n += 1
		end
	end
	return n
end

function Read.restore(): (number?, string?)
	local restoring = Read.ids_raising("Prayer", 0)
	local best: number?, best_option: string?, best_rank = nil, nil, math.huge
	for _, item in ipairs(Inventory.items() or {}) do
		if restoring[item.id] then
			local c = Consumables.get(item.id)
			local rank = if c then (table.find(c.ids, item.id) or 1) else 1
			if c and #c.ids > 1 then
				rank = #c.ids - rank
			end
			if rank < best_rank then
				best, best_option, best_rank = item.slot, if c then c.option else "Drink", rank
			end
		end
	end
	return best, best_option
end

function Read.boss(): Npc?
	local best: Npc? = nil
	for _, npc in ipairs(Npcs.find(BOSS.npc) or {}) do
		if Read.in_box(npc.x, npc.y, BOSS.arena) then
			best = npc
		end
	end
	return best
end

function Read.says(npc: Npc): string
	local text = (Host.npc_overhead_text({ npc.index }) or {})[npc.index]
	return string.lower(text or "")
end

function Read.books(): { Tile }
	local out: { Tile } = {}
	for _, p in ipairs(Projectiles.find(CONST.BOOK) or {}) do
		if Projectiles.remaining_ms(p) > 0 then
			table.insert(out, { x = p.target_x, y = p.target_y, plane = 0 })
		end
	end
	return out
end

function Read.danger(): { Tile }
	local danger = Read.books()
	local origin = S.special_origin
	if origin and time() - S.special_at < CONST.SPECIAL_HOLD_MS then
		table.insert(danger, origin)
	end
	return danger
end

function Read.near_danger(x: number, y: number, danger: { Tile }): boolean
	for _, b in ipairs(danger) do
		if Read.cheb(x, y, b.x, b.y) <= CONST.BOOK_SPLASH then
			return true
		end
	end
	return false
end

function Read.special_pending(): boolean
	return time() - S.special_at < CONST.SPECIAL_HOLD_MS or time() - S.books_seen_at < CONST.BOOKS_CLEAR_MS
end

function Read.praying(): boolean
	local flick = CONFIG.flick_layout
	if CONFIG.flick_prayers and flick then
		return PrayerLayout.is_active(flick)
	end
	if not Prayer.is_on(CONST.PROTECT) then
		return false
	end
	local layout = CONFIG.prayers
	return layout == nil or PrayerLayout.is_active(layout)
end

function Read.weapon_worn(): boolean
	local worn = Wornitems.worn()
	return worn ~= nil and worn.weapon ~= nil
end

function Read.layouts_ready(): boolean
	local equipment, inventory = CONFIG.equipment, CONFIG.inventory
	if equipment == nil or inventory == nil then
		return false
	end
	return EquipmentLayout.matches(equipment) == true and InventoryLayout.matches(inventory) == true
end

function Read.held_any(names: { string }): string?
	for _, name in ipairs(names) do
		if Inventory.find(name) or Wornitems.is_wearing(name) then
			return name
		end
	end
	return nil
end

function Read.can_leave(): boolean
	return Read.held_any(CONST.RINGS) ~= nil
end

function Read.pick(name: string): string?
	local listed = string.gsub(name, "^scroll box", "clue scroll")
	local row = string.gsub(listed, "[^a-z0-9]+", "_")
	return CONFIG.loot[row]
end

function Read.is_ring(id: number, name: string?): boolean
	return table.find(CONST.STEEL_RING, id) ~= nil or string.lower(name or "") == CONST.STEEL_RING_NAME
end

function Read.wanted(item: GroundItem): boolean
	if item.ownership ~= 1 or item.plane ~= 0 or not Read.in_box(item.x, item.y, BOSS.arena) then
		return false
	end
	local name = string.lower(item.name or "")
	if Read.is_ring(item.id, item.name) or table.find(CONST.ALWAYS_TAKE, name) then
		return true
	end
	return Read.pick(name) ~= "leave"
end

function Read.loot_key(item: GroundItem): string
	return `{item.id}@{item.x},{item.y}`
end

function Read.loot(me: Tile): { GroundItem }
	local out = {}
	for _, item in ipairs(GroundItems.find() or {}) do
		if Read.wanted(item) and time() >= (S.skipped_loot[Read.loot_key(item)] or 0) then
			table.insert(out, item)
		end
	end
	table.sort(out, function(a: GroundItem, b: GroundItem): boolean
		local ra, rb = Read.is_ring(a.id, a.name), Read.is_ring(b.id, b.name)
		if ra ~= rb then
			return ra
		end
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

function Read.in_layouts(id: number): boolean
	local equipment, inventory = CONFIG.equipment, CONFIG.inventory
	for _, slot in ipairs(if equipment then equipment.slots else {}) do
		if slot.id == id or (slot.ids and table.find(slot.ids, id)) then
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

function Read.alchable(): number?
	for _, item in ipairs(Inventory.items() or {}) do
		local wanted = Read.pick(string.lower(item.name or "")) == "alch"
			and (S.alch_misses[item.id] or 0) < CONST.ALCH.max_misses
			and not Read.in_layouts(item.id)
			and not Read.is_ring(item.id, item.name)
		if wanted then
			return if Magic.can_cast(CONST.ALCH.spell) then item.slot else nil
		end
	end
	return nil
end

function Read.scene_loading(s: ClientState): boolean
	return s.game_state == GameState.LOADING or s.game_state == GameState.HOPPING
end

function Read.eat_threshold(): number
	local _, max = Player.hitpoints()
	return math.max(1, (max or 72) - S.eat_at)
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

function Game.sign_in(): boolean
	Log.log(NAME, "Logging in")
	if not Login.sign_in() then
		Log.log(NAME, "Login failed")
		sleep(5000)
		return false
	end
	return true
end

function Game.reroll()
	S.eat_at = Read.roll(CONST.EAT_BELOW_MAX)
	S.restore_at = Read.roll(CONST.RESTORE_AT)
end

function Game.build_arena()
	local seed = BOSS.arena_seed
	local grid = SafeSpot.grid_around(BOSS.arena_centre :: any, BOSS.arena_radius)
	if grid == nil then
		return
	end
	grid.occupied = {}
	local seen: { [string]: boolean } = { [Read.key(seed.x, seed.y)] = true }
	local list: { Tile } = {}
	local queue = { { seed.x, seed.y } }
	while #queue > 0 do
		local t = table.remove(queue, 1) :: { number }
		table.insert(list, { x = t[1], y = t[2], plane = 0 })
		for _, d in ipairs(DIRS) do
			local x, y = t[1] + d[1], t[2] + d[2]
			local k = Read.key(x, y)
			if
				not seen[k]
				and Read.in_box(x, y, BOSS.arena)
				and SafeSpot.can_step(grid :: any, t[1], t[2], d[1], d[2])
			then
				seen[k] = true
				table.insert(queue, { x, y })
			end
		end
	end
	S.arena, S.arena_list, S.grid = seen, list, grid
	S.range = CombatSafeSpot.weapon_range()
	Log.log(NAME, `The arena has {#list} tiles`)
end

function Game.pray(): boolean
	S.prayed_at = time()
	if (Prayer.points() or 0) <= 0 then
		return false
	end
	local flick = CONFIG.flick_layout
	if CONFIG.flick_prayers and flick then
		return PrayerLayout.is_active(flick) or PrayerLayout.quick(flick)
	end
	if not Prayer.is_on(CONST.PROTECT) and not Prayer.set(CONST.PROTECT, true) then
		return false
	end
	local layout = CONFIG.prayers
	return layout == nil or PrayerLayout.is_active(layout) or PrayerLayout.activate(layout)
end

function Game.eat(): boolean
	local slot = Read.food()
	if slot == nil then
		return false
	end
	local item = Inventory.item(slot)
	Log.log(NAME, `Eating {item and item.name or "food"} at {Player.hitpoints() or 0} hitpoints`)
	S.ate_at = time()
	local ok = Inventory.interact_slot(slot, "Eat")
	Game.reroll()
	return ok
end

function Game.drink(): boolean
	local slot, option = Read.restore()
	if slot == nil then
		return false
	end
	local item = Inventory.item(slot)
	Log.log(NAME, `Drinking {item and item.name or "a prayer restore"} at {Prayer.points() or 0} prayer`)
	S.drank_at = time()
	local ok = Inventory.interact_slot(slot, option or "Drink")
	Game.reroll()
	return ok
end

function Game.leave(reason: string): boolean
	Log.log(NAME, `Leaving for Ferox Enclave: {reason}`)
	if Gravestone.is_open() then
		Gravestone.close()
	end
	if BOSS.wilderness then
		if Wilderness.level() > CONST.SAFE_WILDERNESS then
			Game.run_south()
		end
		return Route.walk(CONST.FEROX, 2)
	end
	local ok, pointless = Transports.teleport_item(CONST.LEAVE_TELEPORT)
	if ok then
		return true
	end
	Log.log(NAME, `The ring of dueling didn't take us out{if pointless then ", walking out instead" else ""}`)
	local me = Read.position()
	if me and Read.inside(me) then
		BOSS.cross()
	end
	return false
end

function Route.walk(tile: Tile, near: number?, stop: (() -> boolean)?): boolean
	local ok, walked = pcall(
		Walker.walk,
		tile,
		{
			near = near or 0,
			plane = tile.plane,
			transports = { exclude = BOSS.walk_exclude },
			wilderness = BOSS.wilderness,
			on_step = function(): boolean?
				if stop and stop() then
					return false
				end
				if Wilderness.inside() and not S.escaping then
					local threat = Wilderness.attackers()[1]
					if threat then
						S.threat = `{threat.name} (level {threat.combat_level})`
						return false
					end
				end
				local hp = Player.hitpoints() or 0
				if hp > 0 and hp <= Read.eat_threshold() and time() - S.ate_at >= CONST.EAT_GAP_MS and Read.food() then
					Game.eat()
				end
				return nil
			end,
		} :: Walker.WalkOptions
	)
	if not ok then
		Log.log(NAME, `Couldn't walk to {tile.x}, {tile.y}: {tostring(walked)}`)
		return false
	end
	return walked or S.threat ~= nil
end

function Read.attacker(): Host.PlayerInfo?
	if not Wilderness.inside() then
		return nil
	end
	return Wilderness.attackers()[1]
end

function Read.south_of(me: Tile): Tile?
	for y = me.y, me.y - CONST.SOUTH_SEARCH, -1 do
		if Transports.wilderness_level(me.x, y) <= CONST.SAFE_WILDERNESS then
			return { x = me.x, y = y - CONST.SOUTH_PAST, plane = me.plane }
		end
	end
	return nil
end

function Game.run_south()
	local me = Read.position()
	local goal = if me then Read.south_of(me) else nil
	if goal == nil then
		Log.warn(NAME, "No way south out of deep Wilderness found")
		return
	end
	Log.log(NAME, `Running south to level {CONST.SAFE_WILDERNESS} Wilderness`)
	Route.walk(goal, 3, function(): boolean
		return Wilderness.level() <= CONST.SAFE_WILDERNESS
	end)
end

function Game.teleport_out(): boolean
	local me = Read.position()
	if me == nil then
		return false
	end
	local used = Transports.travel(me, CONST.FEROX, { exclude = BOSS.walk_exclude })
	if used then
		return true
	end
	Log.log(NAME, "No teleport took us out, walking to Ferox Enclave")
	return Route.walk(CONST.FEROX, 2)
end

function Game.escape(who: Host.PlayerInfo)
	Log.warn(NAME, `{who.name} (level {who.combat_level}) can attack us here, getting away`)
	S.restock = S.restock or "a player turned up"
	S.escaping = true
	local ok, err = pcall(function()
		if Wilderness.level() > CONST.SAFE_WILDERNESS then
			Game.run_south()
		end
		if Wilderness.level() <= CONST.SAFE_WILDERNESS then
			Game.teleport_out()
		end
	end)
	S.escaping = false
	if not ok then
		error(err, 0)
	end
end

function Fight.safe_tiles(me: Tile, foe: Npc?, danger: { Tile }, origin: Tile?): { Tile }
	local from = origin or me
	local dodge = CONST.DODGE
	local scored: { { tile: Tile, score: number } } = {}
	for _, t in ipairs(S.arena_list) do
		local away = Read.cheb(t.x, t.y, from.x, from.y)
		if Read.cheb(t.x, t.y, me.x, me.y) > dodge.max_steps then
			continue
		end
		local clear = math.huge
		for _, b in ipairs(danger) do
			clear = math.min(clear, Read.cheb(t.x, t.y, b.x, b.y))
		end
		local score = math.min(clear, 5) * 60
		if origin then
			score += math.min(away, dodge.best) * 100 - math.max(0, away - dodge.best) * 40
		else
			score -= Read.cheb(t.x, t.y, me.x, me.y) * 20
		end
		if foe then
			local fd = Read.cheb(t.x, t.y, foe.x, foe.y)
			if fd <= CONST.MELEE_RANGE then
				score -= 500
			elseif fd < CONST.KEEP_AWAY.min then
				score -= 150
			end
		end
		if clear > CONST.BOOK_SPLASH and (origin == nil or away >= dodge.away) then
			score += 1000
		end
		table.insert(scored, { tile = t, score = score })
	end
	local by_score = function(a: { tile: Tile, score: number }, b: { tile: Tile, score: number }): boolean
		return a.score > b.score
	end
	table.sort(scored, by_score)
	if foe then
		local checked = math.min(#scored, dodge.candidates * dodge.sight_checks)
		local chaser = Fight.chaser(foe)
		for i = 1, checked do
			local walk = Fight.walk_in(scored[i].tile, chaser)
			if walk == nil then
				scored[i].score -= CONST.SIGHT.stuck_penalty
			else
				scored[i].score -= walk * CONST.SIGHT.walk_penalty
			end
		end
		for i = #scored, checked + 1, -1 do
			table.remove(scored, i)
		end
		table.sort(scored, by_score)
	end
	local safe: { Tile } = {}
	local rest: { { tile: Tile, clear: number } } = {}
	for i = 1, math.min(dodge.candidates, #scored) do
		local t = scored[i].tile
		local route = Host.reach_route({ x = me.x, y = me.y }, { kind = "tile", x = t.x, y = t.y } :: any)
		local tiles: { any } = if route then (route :: any).tiles or {} else {}
		local past_boss = false
		if foe then
			for _, step in ipairs(tiles) do
				if Read.cheb(step.x, step.y, foe.x, foe.y) <= CONST.MELEE_RANGE then
					past_boss = true
				end
			end
		end
		if route ~= nil and (route :: any).reached == true and not past_boss and #tiles <= dodge.max_steps + 1 then
			local clear_until = #tiles + 1
			for j = dodge.safe_from_step, #tiles do
				if Read.near_danger(tiles[j].x, tiles[j].y, danger) then
					clear_until = j
					break
				end
			end
			if clear_until > #tiles then
				table.insert(safe, t)
			else
				table.insert(rest, { tile = t, clear = clear_until })
			end
		end
		if #safe >= dodge.click_tries then
			break
		end
	end
	table.sort(rest, function(x: { tile: Tile, clear: number }, y: { tile: Tile, clear: number }): boolean
		return x.clear > y.clear
	end)
	for _, r in ipairs(rest) do
		table.insert(safe, r.tile)
	end
	if #safe == 0 and #scored > 0 then
		table.insert(safe, scored[1].tile)
	end
	return safe
end

function Fight.move(tile: Tile, why: string): boolean
	Log.log(NAME, `{why}: moving to {tile.x}, {tile.y}`)
	S.attacked_at, S.dodge_to = 0, tile
	return Walker.click_tile(tile)
end

function Fight.run_to(tiles: { Tile }, why: string): boolean
	local seen: { Tile } = {}
	for _, t in ipairs(tiles) do
		if #seen < CONST.DODGE.click_tries and Walker.on_screen(t) then
			table.insert(seen, t)
		end
	end
	local facing = Camera.face_enabled
	Camera.face_enabled = false
	local ok, clicked = pcall(function(): boolean
		for _, t in ipairs(seen) do
			if Fight.move(t, why) then
				return true
			end
		end
		for i = 1, math.min(CONST.DODGE.click_tries, #tiles) do
			Log.log(NAME, `Clicking {tiles[i].x}, {tiles[i].y} on the minimap`)
			if Walker.click_minimap(tiles[i]) then
				S.dodge_to = tiles[i]
				return true
			end
		end
		return false
	end)
	Camera.face_enabled = facing
	if not ok then
		error(clicked, 0)
	end
	if not clicked then
		S.dodge_to = nil
		Log.warn(NAME, "Couldn't click any tile away from the books")
	end
	return clicked
end

function Fight.on_special(me: Tile)
	stats.specials += 1
	S.special_at, S.special_origin = time(), me
	Log.log(NAME, `Special attack at {me.x}, {me.y}`)
	local foe = Read.boss()
	local danger = Read.danger()
	local deadline = time() + CONST.BOOK_WAIT_MS
	while #danger < 4 and time() < deadline do
		sleep(CONST.POLL_MS)
		danger = Read.danger()
	end
	Random.sleep(CONST.REACT_MS[1], CONST.REACT_MS[2])
	local planned_at = time()
	local tiles = Fight.safe_tiles(me, foe, danger, me)
	Fight.run_to(tiles, `Running from {#danger - 1} books (planned in {time() - planned_at} ms)`)
end

function Fight.threatened(me: Tile): boolean
	local danger = Read.books()
	local goal = S.dodge_to
	if goal and goal.x == me.x and goal.y == me.y then
		S.dodge_to, goal = nil, nil
	end
	if #danger == 0 then
		if not Read.special_pending() then
			S.dodge_to = nil
		end
		return false
	end
	local at = goal or me
	return Read.near_danger(at.x, at.y, danger)
end

function Fight.check_hp()
	local hp = Player.hitpoints() or 0
	if hp < S.last_hp and #Read.books() > 0 or (hp < S.last_hp and time() - S.special_at < 8000) then
		stats.book_hits += 1
		local me = Read.position()
		Log.warn(NAME, `Took {S.last_hp - hp} damage at {me and me.x or 0}, {me and me.y or 0} near the books`)
	end
	S.last_hp = hp
end

function Fight.keep_away_tile(me: Tile, foe: Npc): Tile?
	local away = CONST.KEEP_AWAY
	local chaser = Fight.chaser(foe)
	local seen, seen_steps = nil, math.huge
	local blind, blind_steps = nil, math.huge
	for _, t in ipairs(S.arena_list) do
		local fd = Read.cheb(t.x, t.y, foe.x, foe.y)
		local steps = Read.cheb(t.x, t.y, me.x, me.y)
		if fd >= away.min and fd <= away.max and steps <= away.steps then
			if steps < seen_steps and Fight.shot_soon(t, chaser) then
				seen, seen_steps = t, steps
			elseif steps < blind_steps then
				blind, blind_steps = t, steps
			end
		end
	end
	return seen or blind
end

function Fight.chaser(foe: Npc): SafeSpot.Chaser
	local size = S.boss_size or SafeSpot.size(foe)
	S.boss_size = size
	return SafeSpot.chaser(foe, size)
end

function Fight.sees(t: { x: number, y: number }, foe: Npc, chaser: SafeSpot.Chaser?): boolean
	local grid = S.grid
	if grid == nil then
		return true
	end
	local at = chaser or Fight.chaser(foe)
	return CombatSafeSpot.can_attack(grid, { x = t.x, y = t.y, plane = 0 } :: any, at, S.range or CONST.ATTACK_RANGE)
end

function Fight.walk_in(t: { x: number, y: number }, chaser: SafeSpot.Chaser): number?
	local grid = S.grid
	if grid == nil then
		return 0
	end
	local target: Tile = { x = t.x, y = t.y, plane = 0 }
	local range = S.range or CONST.ATTACK_RANGE
	local at = chaser
	for steps = 0, CONST.SIGHT.predict_steps do
		if CombatSafeSpot.can_attack(grid, target :: any, at, range) then
			return steps
		end
		local next_tile = SafeSpot.step(grid, at, target :: any)
		if next_tile == nil then
			return nil
		end
		at = { x = next_tile.x, y = next_tile.y, size = at.size } :: any
	end
	return nil
end

function Fight.shot_soon(t: { x: number, y: number }, chaser: SafeSpot.Chaser): boolean
	local walk = Fight.walk_in(t, chaser)
	return walk ~= nil and walk <= CONST.SIGHT.walk_steps
end

function Fight.sight_tile(me: Tile, foe: Npc): Tile?
	local danger = Read.danger()
	local best, best_steps = nil, math.huge
	for _, t in ipairs(S.arena_list) do
		local steps = Read.cheb(t.x, t.y, me.x, me.y)
		if
			steps <= CONST.SIGHT.steps
			and steps < best_steps
			and Read.cheb(t.x, t.y, foe.x, foe.y) >= CONST.KEEP_AWAY.min
			and Read.cheb(t.x, t.y, foe.x, foe.y) <= CONST.ATTACK_RANGE
			and not Read.near_danger(t.x, t.y, danger)
			and Fight.sees(t, foe)
		then
			best, best_steps = t, steps
		end
	end
	return best
end

function Fight.attack(foe: Npc): boolean
	S.attacked_at = time()
	Log.log(NAME, `Attacking the archaeologist at {foe.x}, {foe.y}`)
	if not Npcs.interact(foe, "Attack") then
		return Npcs.refresh(foe) == nil
	end
	return true
end

function Fight.wait_tiles(): { { x: number, y: number } }
	local centre = BOSS.arena_centre
	local spawn: SafeSpot.Chaser = { x = centre.x, y = centre.y, size = S.boss_size or 1 } :: any
	local seen = {}
	for _, t in ipairs(BOSS.wait_tiles) do
		if Fight.shot_soon(t, spawn) then
			table.insert(seen, t)
		end
	end
	return if #seen > 0 then seen else BOSS.wait_tiles
end

function Fight.wait_tile(): Tile
	local tiles = Fight.wait_tiles()
	local pick = tiles[Random.int(1, #tiles)]
	return { x = pick.x, y = pick.y, plane = 0 }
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

function Game.eat_for_room(): boolean
	if Read.food_count() <= 0 then
		return false
	end
	Log.log(NAME, "Eating to make room for the loot")
	local hp = Player.hitpoints() or 0
	if not Game.eat() then
		return false
	end
	Game.wait_until(function(): boolean
		return (Player.hitpoints() or 0) ~= hp or (Inventory.free_slots() or 0) > 0
	end, CONST.EAT_GAP_MS)
	return true
end

function Game.report_drops(items: { GroundItem }, before: { [number]: number })
	local names: { [number]: string } = {}
	for _, item in ipairs(items) do
		names[item.id] = item.name or tostring(item.id)
	end
	for id, had in pairs(before) do
		local gained = (Inventory.count(id) or 0) - had
		if gained > 0 then
			local ring = Read.is_ring(id, names[id])
			Notify.drop(id, gained, ring)
			if ring then
				Log.log(NAME, "Got a Steel ring!")
				Notify.message(`Steel ring from the {BOSS.name}!`)
			end
		end
	end
end

function Game.loot(item: GroundItem)
	local wanted, mixed = Read.pile(item)
	local before: { [number]: number } = {}
	for _, w in ipairs(wanted) do
		before[w.id] = Inventory.count(w.id) or 0
	end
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
		if not Game.eat_for_room() then
			Log.log(NAME, "The inventory is full, banking")
			S.restock = "the inventory is full"
		end
		return
	end
	Log.log(NAME, `Couldn't take {item.name or item.id} at {item.x}, {item.y} ({why}), trying again shortly`)
	S.skipped_loot[Read.loot_key(item)] = time() + Random.int(CONST.LOOT_RETRY_MS[1], CONST.LOOT_RETRY_MS[2])
	S.failures_in_row += 1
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
end

function Grave.wear_kept()
	local equipment = CONFIG.equipment
	if equipment == nil then
		return
	end
	for _, slot in ipairs(equipment.slots) do
		if slot.mode == "item" then
			local ids = { slot.id }
			for _, id in ipairs(slot.ids or {}) do
				table.insert(ids, id)
			end
			for _, id in ipairs(ids) do
				if id and id > 0 and Inventory.find(id) then
					Log.log(NAME, `Wearing {slot.name or id} again`)
					Wornitems.wear(id)
					break
				end
			end
		end
	end
end

function Grave.bank_item(names: { string }): boolean
	for _, name in ipairs(names) do
		if Inventory.find(name) then
			return true
		end
	end
	local items = Bankmain.items() or {}
	for _, name in ipairs(names) do
		for _, it in ipairs(items) do
			if it.name == name and (it.quantity or 0) > 0 then
				return Bankmain.withdraw(name, 1)
			end
		end
	end
	return false
end

function Grave.bank_supplies(ids_of: (number) -> boolean, want: number)
	local inventory = CONFIG.inventory
	if inventory == nil then
		return
	end
	local taken = 0
	local tried: { [number]: boolean } = {}
	for _, slot in ipairs(inventory.slots) do
		if taken >= want then
			return
		end
		if ids_of(slot.id) and not tried[slot.id] then
			tried[slot.id] = true
			local have = Inventory.count(slot.id) or 0
			if have < want - taken and Bankmain.withdraw(slot.id, want - taken - have) then
				Game.wait_until(function(): boolean
					return (Inventory.count(slot.id) or 0) > have
				end, CONST.DEPOSIT_WAIT_MS)
			end
			taken += Inventory.count(slot.id) or 0
		end
	end
end

function Grave.pack(): boolean
	if not Bankmain.open() then
		return false
	end
	Bankmain.deposit_inventory()
	Game.wait_until(function(): boolean
		return Inventory.free_slots() == Inventory.SIZE
	end, CONST.DEPOSIT_WAIT_MS)
	for _, needed in ipairs(BOSS.trip) do
		if not Grave.bank_item(needed.names) then
			S.blocked = `no {needed.label} in the bank for the trip to the grave`
			return false
		end
	end
	Grave.bank_item(CONST.RINGS)
	local healing = Read.ids_raising("Hitpoints", 1)
	local restoring = Read.ids_raising("Prayer", 0)
	Grave.bank_supplies(function(id: number): boolean
		local c = Consumables.get(id)
		return healing[id] == true and c ~= nil and c.option == "Eat"
	end, CONST.GRAVE_FOOD)
	Grave.bank_supplies(function(id: number): boolean
		return restoring[id] == true
	end, CONST.GRAVE_RESTORES)
	Bankmain.close()
	return true
end

function Grave.make_room()
	while (Inventory.free_slots() or 0) < CONST.GRAVE_ROOM and Read.food_count() > CONST.MIN_FOOD_TO_STAY do
		local hp = Player.hitpoints() or 0
		if not Game.eat() then
			return
		end
		Game.wait_until(function(): boolean
			return (Player.hitpoints() or 0) ~= hp
		end, CONST.EAT_GAP_MS)
	end
end

function Grave.loot(): boolean
	local npc = Gravestone.npc()
	if npc == nil then
		return false
	end
	Grave.make_room()
	Log.log(NAME, `Looting the grave, {Gravestone.ticks_left()} ticks left`)
	local looted, why = Gravestone.loot(CONFIG.max_grave_fee)
	if looted then
		Log.log(NAME, "Got everything back from the grave")
		S.recovering = false
		S.restock = "back from the grave"
		Grave.wear_kept()
		return true
	end
	Grave.wear_kept()
	if why == Gravestone.UNPAID then
		S.blocked = `the grave's fee is over {CONFIG.max_grave_fee} coins`
		return false
	end
	Log.log(NAME, `Couldn't empty the grave yet: {tostring(why)}`)
	return false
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

function Game.check_layouts(): string?
	local inventory, equipment = CONFIG.inventory, CONFIG.equipment
	if inventory == nil or equipment == nil then
		return "pick an equipment and an inventory layout"
	end
	local named = function(slot_name: string?, names: { string }): boolean
		for _, name in ipairs(names) do
			if slot_name and string.find(slot_name, (string.gsub(name, "%s*%(%d%)$", "")), 1, true) then
				return true
			end
		end
		return false
	end
	local has = function(names: { string }): boolean
		for _, slot in ipairs(inventory.slots) do
			if named(slot.name, names) then
				return true
			end
		end
		return false
	end
	local wears = function(names: { string }): boolean
		for _, slot in ipairs(equipment.slots) do
			if named(slot.name, names) then
				return true
			end
		end
		return false
	end
	for _, needed in ipairs(BOSS.trip) do
		if not has(needed.names) then
			return `the inventory layout needs {needed.label}`
		end
	end
	if not has(CONST.RINGS) and not wears(CONST.RINGS) then
		return "the inventory or equipment layout needs a ring of dueling, which the script uses to teleport to Ferox Enclave"
	end
	return nil
end

function Game.setup_antiban()
	Biometrics.setup_player()
	local MINUTE, SECOND = Antiban.MINUTE, Antiban.SECOND
	Antiban.set_zoom_range(0, 15)
	Antiban.set_pitch_range(85, 100)

	AntibanTasks.skills = { "Magic", "Hitpoints", "Prayer" }
	AntibanTasks.apply_zoom_range()
	AntibanTasks.apply_pitch_range()
	Antiban.add_task(AntibanTasks.handle_randoms, 30 * SECOND, 0.33)
	Antiban.add_task(AntibanTasks.random_mouse_task, 8 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.lose_focus, 10 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_game_tab_task, 12 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.hover_skills, 18 * MINUTE, 0.33)

	Antiban.add_walk_task(AntibanTasks.adjust_camera, 2 * MINUTE, 0.33)
	Antiban.add_walk_task(AntibanTasks.small_camera_rotation, 4 * MINUTE, 0.33)
	Antiban.add_walk_task(AntibanTasks.random_tab, 6 * MINUTE, 0.33)

	Antiban.add_async_task(AntibanTasks.tiny_camera_rotation, 25 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.small_random_mouse, 40 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.random_tab, 90 * SECOND, 0.4, "game")

	Antiban.add_async_task(AntibanTasks.random_tab, 40 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.toggle_tab, 70 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.hover_skills, 100 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.toggle_chat_tab, 6 * MINUTE, 0.4, "outside")

	Antiban.sync_config()
	Log.log(NAME, "Antiban set up")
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
	local key = `{stats.kills}/{stats.deaths}/{stats.specials}/{stats.book_hits}`
	if key == CONST.REPORT.counters_key then
		return
	end
	CONST.REPORT.counters_key = key
	Host.report_counters({
		{ id = "kills", label = "Kills", value = stats.kills },
		{ id = "deaths", label = "Deaths", value = stats.deaths },
		{ id = "specials", label = "Books dodged", value = stats.specials - stats.book_hits },
	})
end

function Loop.read_chat()
	for _, m in ipairs(Chat.new_messages(S.chat_seen) or {}) do
		S.chat_seen = m.uid
		if string.find(m.text, BOSS.kill_count_text, 1, true) then
			stats.kills += 1
			S.boss_dead_at = time()
			S.last_progress_at = time()
			local count = string.match(m.text, "(%d[%d,]*)")
			Log.log(NAME, `Killed the archaeologist ({stats.kills} this run, kill count {count or "?"})`)
		elseif string.find(m.text, CONST.DEATH_TEXT, 1, true) then
			stats.deaths += 1
			S.special_at, S.special_origin = 0, nil
			Log.warn(NAME, `Died ({stats.deaths} of {CONFIG.max_deaths})`)
			if stats.deaths >= CONFIG.max_deaths then
				S.blocked, S.finished = `died {stats.deaths} times`, true
			else
				S.recovering = Game.wait_until(Gravestone.exists, CONST.GRAVE_APPEARS_MS)
				S.grave_packed = false
			end
		end
	end
end

function Loop.check_timeouts()
	local t = CONFIG.timeouts
	local reason: string? = nil
	if time() - S.last_progress_at >= t.idle_minutes * 60000 then
		reason = `no progress for {t.idle_minutes} minutes`
	elseif S.failures_in_row >= t.max_failures then
		reason = `{S.failures_in_row} failures in a row`
	elseif CONFIG.max_kills > 0 and stats.kills >= CONFIG.max_kills and not S.recovering and not Read.in_arena() then
		Log.log(NAME, `Reached {CONFIG.max_kills} kills`)
		S.finished = true
		return
	end
	if reason then
		Log.log(NAME, `Stuck: {reason}, stopping the script`)
		S.blocked, S.finished = reason, true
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

function Loop.arena_state(me: Tile): State
	if Read.attacker() then
		return "ESCAPE"
	end
	if #S.arena_list == 0 then
		Game.build_arena()
	end
	Fight.check_hp()
	local foe = Read.boss()
	if foe then
		S.boss_seen_at = time()
		if Read.says(foe):find(BOSS.special_text, 1, true) and not Read.special_pending() then
			return "DODGE"
		end
	end
	if #Read.books() > 0 then
		S.books_seen_at = time()
	end
	if Fight.threatened(me) then
		return "DODGE"
	end
	local hp, max = Player.hitpoints()
	hp, max = hp or 0, max or 0
	local points = Prayer.points() or 0
	if hp > 0 and hp <= CONST.LEAVE_HP and Read.food() == nil then
		S.restock = "out of food"
		return "LEAVE"
	end
	if points <= CONST.LEAVE_PRAYER and Read.restore() == nil and foe ~= nil then
		S.restock = "out of prayer restores"
		return "LEAVE"
	end
	if hp > 0 and hp <= Read.eat_threshold() and Read.food() and time() - S.ate_at >= CONST.EAT_GAP_MS then
		return "EAT"
	end
	if points <= S.restore_at and Read.restore() and time() - S.drank_at >= CONST.DRINK_GAP_MS then
		return "DRINK"
	end
	if
		foe ~= nil
		and points > 0
		and not S.flicking
		and not Read.praying()
		and time() - S.prayed_at >= CONST.PRAY_RETRY_MS
	then
		return "PRAY"
	end
	if Read.special_pending() then
		return "FIGHT"
	end
	if foe ~= nil then
		if S.recovering and not Read.weapon_worn() then
			local fresh = S.special_at > 0 and time() - S.special_at < CONST.GRAVE_FRESH_MS
			return if fresh and Gravestone.npc() then "GRAVE" else "FIGHT"
		end
		if Read.cheb(me.x, me.y, foe.x, foe.y) <= CONST.MELEE_RANGE then
			return "KEEP_AWAY"
		end
		if not Fight.sees(me, foe) then
			if S.unseen_since == 0 then
				S.unseen_since = time()
			end
			local comes = Fight.shot_soon(me, Fight.chaser(foe))
			local waited = time() - S.unseen_since
			local moved_ago = time() - S.sighted_at
			local give_up = not comes or waited >= CONST.SIGHT.wait_ms
			return if give_up and moved_ago >= CONST.SIGHT.gap_ms then "REPOSITION" else "FIGHT"
		end
		S.unseen_since = 0
		if Player.attacking() == nil and time() - S.attacked_at >= CONST.ATTACK_GAP_MS then
			return "ATTACK"
		end
		return "FIGHT"
	end
	if Prayer.is_any_active() then
		return "UNPRAY"
	end
	if time() - S.boss_dead_at < CONST.DROP_WAIT_MS[1] then
		return "FIGHT"
	end
	if #Read.loot(me) > 0 then
		return "LOOT"
	end
	if S.recovering and Gravestone.exists() then
		return "GRAVE"
	end
	if S.recovering and not Gravestone.exists() then
		S.recovering, S.restock = false, "back from the grave"
	end
	if S.restock then
		return "LEAVE"
	end
	local food, restore = Read.food_count(), Read.restore()
	if Inventory.items() ~= nil and (food < CONST.MIN_FOOD_TO_STAY or restore == nil) then
		S.restock = `low on supplies ({food} food, {if restore then "with" else "no"} prayer restore)`
		return "LEAVE"
	end
	if CONFIG.max_kills > 0 and stats.kills >= CONFIG.max_kills then
		S.finished = true
		return "WAIT"
	end
	if Read.alchable() ~= nil then
		return "ALCH"
	end
	return "WAIT"
end

function Loop.outside_state(me: Tile): State
	if BOSS.on_route(me) then
		if
			(Player.hitpoints() or 0) <= Read.eat_threshold()
			and Read.food()
			and time() - S.ate_at >= CONST.EAT_GAP_MS
		then
			return "EAT"
		end
		if BOSS.at_entrance(me) then
			return "ENTER"
		end
		return "SWAMP"
	end
	if Prayer.is_any_active() then
		return "UNPRAY"
	end
	if S.restock and BOSS.wilderness and Wilderness.inside() then
		return "LEAVE"
	end
	if Ferox.inside() and S.restock and not S.skip["POOL"] then
		return "POOL"
	end
	if S.recovering then
		if not Gravestone.exists() then
			S.recovering = false
			S.restock = "the grave is gone"
			return "BANK"
		end
		return if S.grave_packed then "TRAVEL" else "GRAVE_BANK"
	end
	if S.restock or not Read.layouts_ready() then
		S.restock = S.restock or "the layouts aren't on"
		return "BANK"
	end
	return "TRAVEL"
end

function Loop.get_state(): State
	S.skip = {}
	local s = game_state()
	if not (s.game_state == GameState.LOGGED_IN and s.position ~= nil) then
		if Read.scene_loading(s) then
			return "LOADING"
		end
		return if time() < S.back_in_at then "LOGGED_OUT" else "LOGIN"
	end
	if S.threat then
		return "LOGOUT"
	end
	Loop.watch_progress(s)
	Loop.read_chat()
	Loop.report_counters()
	if S.finished then
		return "LOADING"
	end
	local me = s.position :: Tile
	me = { x = me.x, y = me.y, plane = me.plane or 0 }
	if Read.inside(me) then
		return Loop.arena_state(me)
	end
	S.special_at, S.special_origin = 0, nil
	return Loop.outside_state(me)
end

function Handler.fight_wait(ms: number)
	local deadline = time() + ms
	while time() < deadline do
		local foe = Read.boss()
		if foe and Read.says(foe):find(BOSS.special_text, 1, true) and not Read.special_pending() then
			return
		end
		local me = Read.position()
		if me and Fight.threatened(me) then
			return
		end
		sleep(CONST.POLL_MS)
	end
end

function Read.can_flick(): boolean
	local flick = CONFIG.flick_layout
	return CONFIG.flick_prayers
		and flick ~= nil
		and (Prayer.points() or 0) > 0
		and Read.boss() ~= nil
		and PrayerLayout.is_quick(flick)
end

function Handler.flick()
	local began = time()
	S.flicking = true
	local ok, err = pcall(PrayerFlick.wait_while, function(): boolean
		return time() - began < CONST.FLICK_MS and Loop.get_state() == "FIGHT"
	end, { mode = "lazy" } :: PrayerFlick.Options)
	S.flicking = false
	if not ok then
		error(err, 0)
	end
end

Handler.states = {
	LOADING = function()
		sleep(100)
	end,
	LOGIN = function()
		Game.sign_in()
	end,
	LOGOUT = function()
		Log.warn(NAME, `{S.threat} can attack us here, logging out`)
		if Logout.logout() then
			local away = Read.roll(CONST.LOGGED_OUT_MS)
			S.threat, S.back_in_at = nil, time() + away
			Log.log(NAME, `Logged out, back in {math.floor(away / 1000)} s`)
		else
			S.threat = nil
			S.failures_in_row += 1
			Log.log(NAME, "Couldn't log out")
		end
	end,
	ESCAPE = function()
		local who = Read.attacker()
		if who then
			Game.escape(who)
		end
	end,
	LOGGED_OUT = function()
		S.last_progress_at = time()
		sleep(1000)
	end,
	LEAVE = function()
		if Game.leave(S.restock or "restocking") then
			S.failures_in_row = 0
			S.skip["POOL"] = false
		else
			S.failures_in_row += 1
		end
	end,
	UNPRAY = function()
		Log.log(NAME, "The archaeologist isn't up, turning the prayers off")
		Prayer.deactivate_all()
	end,
	POOL = function()
		Log.log(NAME, "Restoring at the Pool of Refreshment")
		local ok, why = Ferox.restore()
		if not ok then
			Log.log(NAME, `The pool didn't restore: {tostring(why)}`)
		end
		S.skip["POOL"] = true
		S.restock = S.restock or "restocking"
		Handler.states.BANK()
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
		Game.reroll()
		if not Antiban.do_antiban() then
			Antiban.do_async_tasks("outside")
		end
	end,
	GRAVE_BANK = function()
		Log.log(NAME, "Packing the basics for the trip to the grave")
		Grave.wear_kept()
		if Grave.pack() then
			Grave.wear_kept()
			S.grave_packed, S.failures_in_row = true, 0
		else
			S.failures_in_row += 1
			if S.blocked then
				S.finished = true
			end
		end
	end,
	TRAVEL = function()
		Log.log(NAME, `Travelling to the {BOSS.npc}`)
		if BOSS.travel(Route.walk) then
			S.failures_in_row = 0
		else
			S.failures_in_row += 1
		end
	end,
	SWAMP = function()
		local me = Read.position()
		if me == nil then
			return
		end
		if BOSS.step(me, Route.walk) then
			S.failures_in_row = 0
		else
			S.failures_in_row += 1
		end
	end,
	ENTER = function()
		Log.log(NAME, `Praying and going in to the {BOSS.npc}`)
		Game.pray()
		if BOSS.cross() then
			S.failures_in_row = 0
			S.last_hp = Player.hitpoints() or 0
		else
			S.failures_in_row += 1
		end
	end,
	DODGE = function()
		local me = Read.position()
		if me == nil then
			return
		end
		local foe = Read.boss()
		if foe and Read.says(foe):find(BOSS.special_text, 1, true) and not Read.special_pending() then
			Fight.on_special(me)
			return
		end
		Fight.run_to(Fight.safe_tiles(me, foe, Read.danger(), nil), "Stepping off a book's landing")
		Handler.fight_wait(300)
	end,
	EAT = function()
		Game.eat()
	end,
	DRINK = function()
		Game.drink()
	end,
	PRAY = function()
		if not Game.pray() then
			Log.log(NAME, "The prayers didn't switch on")
		end
	end,
	KEEP_AWAY = function()
		local me, foe = Read.position(), Read.boss()
		if me == nil or foe == nil then
			return
		end
		local tile = Fight.keep_away_tile(me, foe)
		if tile then
			Fight.move(tile, "Out of melee range")
			Handler.fight_wait(600)
		end
	end,
	REPOSITION = function()
		local me, foe = Read.position(), Read.boss()
		S.sighted_at = time()
		if me == nil or foe == nil then
			return
		end
		local tile = Fight.sight_tile(me, foe)
		if tile then
			Fight.move(tile, "No clear shot at the archaeologist")
			Handler.fight_wait(600)
		end
	end,
	ATTACK = function()
		local foe = Read.boss()
		if foe == nil then
			return
		end
		if Fight.attack(foe) then
			S.failures_in_row = 0
		else
			S.failures_in_row += 1
		end
		Handler.fight_wait(600)
	end,
	FIGHT = function()
		if Read.can_flick() then
			Handler.flick()
		else
			Handler.fight_wait(Random.int(150, 350))
		end
	end,
	GRAVE = function()
		if Gravestone.npc() == nil then
			local tile = Gravestone.death_tile()
			if tile then
				Walker.click_tile({ x = tile.x, y = tile.y, plane = 0 })
			end
			Handler.fight_wait(600)
			return
		end
		if not Grave.loot() and S.blocked then
			S.finished = true
		end
	end,
	LOOT = function()
		local me = Read.position()
		local loot = if me then Read.loot(me) else {}
		if #loot > 0 then
			Game.loot(loot[1])
		end
	end,
	ALCH = function()
		local slot = Read.alchable()
		if slot then
			Game.alch(slot)
		end
	end,
	WAIT = function()
		local me = Read.position()
		if me and time() - S.boss_seen_at > 2000 then
			local near = false
			for _, t in ipairs(Fight.wait_tiles()) do
				if Read.cheb(me.x, me.y, t.x, t.y) <= 1 then
					near = true
				end
			end
			if not near then
				Walker.click_tile(Fight.wait_tile())
			end
		end
		Antiban.do_async_tasks("game")
		Handler.fight_wait(Random.int(300, 700))
	end,
}

local last_stray_at = 0
function Loop.close_stray()
	if Gravestone.is_open() or not Toplevel.has_interface() or time() - last_stray_at < 2000 then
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
	if me and Read.inside(me) then
		Game.leave("the script is stopping")
	end
	if Prayer.is_any_active() then
		Prayer.deactivate_all()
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

function Loop.setup()
	while true do
		local s = game_state()
		if s.game_state == GameState.LOGGED_IN and s.position ~= nil then
			break
		end
		if not Read.scene_loading(s) then
			Game.sign_in()
		end
		sleep(100)
	end
	Game.setup_antiban()
	Game.reroll()
	S.chat_seen = (Chat.last_message() or { uid = 0 }).uid
	S.last_hp = Player.hitpoints() or 0
	if Gravestone.exists() then
		Log.log(NAME, "A grave is waiting from an earlier death")
		S.recovering = true
	end
	local me = Read.position()
	if me and not Read.inside(me) and not BOSS.on_route(me) and not S.recovering and not Read.layouts_ready() then
		S.restock = "starting"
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
		if state ~= "LOGIN" and state ~= "LOADING" and state ~= "GRAVE" then
			Loop.close_stray()
			Loop.restore_tabs()
		end
		Handler.states[state]()
		local me = Read.position()
		if me == nil or not Read.inside(me) then
			Antiban.do_async_tasks("outside")
			sleep(Random.int(60, 140))
		else
			sleep(Random.int(20, 50))
		end
	end
end

function Loop.run()
	Game.apply_settings(Host.settings())
	Log.log(NAME, `{BOSS.name} started`)
	local problem = Game.check_layouts()
	if problem then
		error(`Can't start: {problem}`, 0)
	end
	Loop.setup()
	S.last_progress_at, S.failures_in_row = time(), 0
	Loop.hook_antiban_timeouts()
	local ok, err = pcall(Loop.main)
	if not ok then
		local me = Read.position()
		if me and Read.inside(me) then
			pcall(Game.leave, "the script hit an error")
		end
		error(err, 0)
	end
	Loop.wrap_up()
	Log.log(
		NAME,
		`Done: {stats.kills} kills, {stats.deaths} deaths, {stats.specials} specials, {stats.book_hits} book hits`
	)
end

Loop.run()
