--!strict
local Host = require("@volcren/host")
local game_state = Host.game_state
local sleep = Host.sleep
local time = Host.time
type ClientState = Host.ClientState
type Npc = Host.Npc
type GroundItem = Host.GroundItem
type Tile = { x: number, y: number, plane: number }
local Antiban = require("@volcren/antiban")
local AntibanTasks = require("@volcren/antiban_tasks")
local Bankmain = require("@volcren/bankmain")
local Biometrics = require("@volcren/biometrics")
local ChatOptions = require("@volcren/chat_options")
local GameState = require("@volcren/game_state")
local GroundItems = require("@volcren/ground_items")
local Handoff = require("@volcren/handoff")
local Inventory = require("@volcren/inventory")
local InventoryLayout = require("@volcren/inventory_layout")
local Item = require("@volcren/item")
local ItemData = require("@volcren/item_data")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local Notify = require("@volcren/notify")
local NpcHealth = require("@volcren/npc_health")
local Npcs = require("@volcren/npcs")
local Objects = require("@volcren/objects")
local Player = require("@volcren/player")
local Players = require("@volcren/players")
local Random = require("@volcren/random")
local Stats = require("@volcren/stats")
local StatsReport = require("@volcren/stats_report")
local Toplevel = require("@volcren/toplevel")
local Walker = require("@volcren/walker")
local Wornitems = require("@volcren/wornitems")

local NAME = "WarriorsGuild"

type Potion = { skill: string, base: string, id: number }
type Box = { x1: number, y1: number, x2: number, y2: number, plane: number }
type Area = {
	name: string,
	lobby: Tile,
	lobby_box: Box,
	room_box: Box,
	door: number,
	door_x: number,
}

local CONST = {
	REPORT = { counters_key = "" },
	TOKEN = "Warrior guild token",
	TOKEN_ID = 8851,
	ARMOUR = {
		{ id = 1165, name = "Black full helm" },
		{ id = 1125, name = "Black platebody" },
		{ id = 1077, name = "Black platelegs" },
	},
	ANIMATED = "Animated Black Armour",
	ANIMATOR = "Magical Animator",
	ANIMATE = "Animate",
	FOOD = { id = 365, name = "Bass", heal = 13, count = 16 },
	POTIONS = {
		{ skill = "Attack", base = "Attack potion", id = 121 },
		{ skill = "Strength", base = "Strength potion", id = 115 },
		{ skill = "Defence", base = "Defence potion", id = 133 },
	} :: { Potion },
	POTION_DOSE = 3,
	POTION_COUNT = 2,
	DEFENDERS = { "Bronze", "Iron", "Steel", "Black", "Mithril", "Adamant", "Rune", "Dragon" },
	RUNE_TIER = 7,
	ANNOUNCED = { 8850, 12954 },
	MODES = {
		Tokens = 0,
		["Bronze defender"] = 1,
		["Iron defender"] = 2,
		["Steel defender"] = 3,
		["Black defender"] = 4,
		["Mithril defender"] = 5,
		["Adamant defender"] = 6,
		["Rune defender"] = 7,
		["Dragon defender"] = 8,
		Automatic = 8,
	} :: { [string]: number },
	CYCLOPS = "Cyclops",
	BIG_BONES = 532,
	LOOT_VALUE = 200,
	ALWAYS_TAKE = { ["Mithril dart"] = true, ["Long bone"] = true, ["Curved bone"] = true } :: { [string]: boolean },
	UPSTAIRS = {
		name = "Kamfreena's door",
		lobby = { x = 2845, y = 3540, plane = 2 },
		lobby_box = { x1 = 2837, y1 = 3535, x2 = 2846, y2 = 3543, plane = 2 },
		room_box = { x1 = 2837, y1 = 3525, x2 = 2880, y2 = 3560, plane = 2 },
		door = 24306,
		door_x = 2847,
	} :: Area,
	BASEMENT = {
		name = "the basement door",
		lobby = { x = 2908, y = 9969, plane = 0 },
		lobby_box = { x1 = 2904, y1 = 9965, x2 = 2911, y2 = 9975, plane = 0 },
		room_box = { x1 = 2890, y1 = 9945, x2 = 2940, y2 = 9990, plane = 0 },
		door = 10043,
		door_x = 2911,
	} :: Area,
	LORELAI = "Lorelai",
	BANK_FULL = "more bank space",
	BANK_TILE = { x = 2843, y = 3543, plane = 0 },
	LADDER_DOWN = { id = 10042, x = 2834, y = 3542, plane = 0 },
	LADDER_UP = 9742,
	UNDERGROUND_Y = 9000,
	CLIMB_MS = 6000,
	LOCKED = "door is locked",
	MIN_ENTRY_TOKENS = 150,
	LEAVE_TOKENS = 20,
	DOOR_TRIES = 10,
	DEFENDER_TRIES = 8,
	DOOR_MS = 4000,
	LOOT_RADIUS = 10,
	DROP_RADIUS = 12,
	ANIMATE_MS = 6000,
	CONSUME_GAP_MS = 1800,
	ATTACK_GAP_MS = 6000,
	ENGAGE_MS = 8000,
	TAKE_MS = 3000,
	BURY_MS = 2000,
	EAT_PERCENT = { mode = 52, min = 45, max = 60 },
	BOOST_AT = { mode = 3, min = 1, max = 5 },
	FLEE_HP = 20,
}

local Read, Game, Room, Loop, Handler = {}, {}, {}, {}, {}

local CONFIG = {
	mode = "Tokens",
	token_goal = 2000,
	timeouts = { idle_minutes = 5, max_failures = 4 },
}

local stats = { tokens = 0, kills = 0, cyclopes = 0, defenders = 0, failures = 0 }

type RunState = {
	finished: boolean,
	blocked: string?,
	antiban_began_at: number,
	last_progress_at: number,
	last_xp: number,
	failures_in_row: number,
	last_tokens: number?,
	consumed_at: number,
	attacked_at: number,
	eat_at: number?,
	boost_at: { [string]: number },
	gathering: boolean,
	bank_checked: boolean,
	banked_tier: number,
	room_tier: number?,
	last_best: number?,
	killed: { [number]: boolean },
	skipped_drops: { [string]: boolean },
	drop_tries: { [string]: number },
	unbankable: { [number]: boolean },
}

function Game.apply_settings(values: { [string]: any })
	CONFIG.mode = values.mode or CONFIG.mode
	CONFIG.token_goal = values.token_goal or CONFIG.token_goal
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
	last_tokens = nil,
	consumed_at = 0,
	attacked_at = 0,
	eat_at = nil,
	boost_at = {},
	gathering = false,
	bank_checked = false,
	banked_tier = 0,
	room_tier = nil,
	last_best = nil,
	killed = {},
	skipped_drops = {},
	drop_tries = {},
	unbankable = {},
}

type Levels = { [string]: { level: number, real: number } }

type Snapshot = {
	state: ClientState,
	me: Tile,
	levels: Levels,
	hp: number,
	max_hp: number,
	tokens: number,
	armour: Npc?,
	loot: { GroundItem },
	in_room: boolean,
	foe: Npc?,
	drops: { GroundItem },
	best: number,
	worn: number,
}

local snap: Snapshot = nil :: any

type State =
	"LOADING"
	| "LOGIN"
	| "FIGHT"
	| "LOOT"
	| "BANK"
	| "ANIMATE"
	| "CYCLOPS_FIGHT"
	| "CYCLOPS_LOOT"
	| "BURY"
	| "WIELD"
	| "LEAVE"
	| "ATTACK"
	| "ENTER"

local report = StatsReport.new()

local function slot(at: number, id: number, name: string): Host.InventoryLayoutSlot
	return { slot = at, id = id, ids = { id }, name = name, stackable = false, min = 1, max = 1, locked = true }
end

function Game.layout(armour: boolean, defender: number?): InventoryLayout.Layout
	local slots: { Host.InventoryLayoutSlot } = {}
	if armour then
		for _, piece in ipairs(CONST.ARMOUR) do
			table.insert(slots, slot(#slots, piece.id, piece.name))
		end
	end
	if defender then
		local name = `{CONST.DEFENDERS[defender]} defender`
		local id = Read.defender_id(name)
		if id then
			table.insert(slots, slot(#slots, id, name))
		end
	end
	table.insert(slots, {
		slot = #slots,
		id = CONST.TOKEN_ID,
		ids = { CONST.TOKEN_ID },
		name = CONST.TOKEN,
		stackable = true,
		min = 0,
		max = 1000000,
		locked = true,
	})
	for _, potion in ipairs(CONST.POTIONS) do
		for _ = 1, CONST.POTION_COUNT do
			local s = slot(#slots, potion.id, `{potion.base}({CONST.POTION_DOSE})`)
			s.doses = { CONST.POTION_DOSE }
			table.insert(slots, s)
		end
	end
	for _ = 1, CONST.FOOD.count do
		table.insert(slots, slot(#slots, CONST.FOOD.id, CONST.FOOD.name))
	end
	return { name = if armour then "Animators" else "Cyclopes", slots = slots }
end

function Read.scene_loading(s: ClientState): boolean
	return s.game_state == GameState.LOADING or s.game_state == GameState.HOPPING or s.game_state == GameState.LOGGED_IN
end

function Read.levels(s: ClientState): Levels
	local out: Levels = {}
	for _, skill in ipairs(s.skills or {}) do
		out[skill.name] = { level = skill.level, real = skill.real_level }
	end
	return out
end

function Read.in_box(tile: Tile, box: Box): boolean
	return tile.plane == box.plane and tile.x >= box.x1 and tile.x <= box.x2 and tile.y >= box.y1 and tile.y <= box.y2
end

function Read.room_at(me: Tile): Area?
	for _, area in ipairs({ CONST.UPSTAIRS, CONST.BASEMENT }) do
		if Read.in_box(me, area.room_box) and not Read.in_box(me, area.lobby_box) then
			return area
		end
	end
	return nil
end

function Read.in_room(me: Tile): boolean
	return Read.room_at(me) ~= nil
end

function Read.tokens(): number
	return Inventory.count_ex(CONST.TOKEN_ID) or 0
end

function Read.doses(base: string): number
	local n = 0
	for _, it in ipairs(Inventory.items() or {}) do
		local d = it.name and string.match(it.name, "^" .. base .. "%((%d)%)$")
		if d then
			n += tonumber(d) or 0
		end
	end
	return n
end

function Read.potion_slot(base: string): number?
	local best, best_doses = nil, math.huge
	for _, it in ipairs(Inventory.items() or {}) do
		local match: string? = it.name and string.match(it.name, "^" .. base .. "%((%d)%)$")
		local d = match and tonumber(match)
		if d and d < best_doses then
			best, best_doses = it.slot, d
		end
	end
	return best
end

function Read.food(): number
	return Inventory.count(CONST.FOOD.id) or 0
end

function Read.has_armour(): boolean
	for _, piece in ipairs(CONST.ARMOUR) do
		if (Inventory.count(piece.id) or 0) == 0 then
			return false
		end
	end
	return true
end

function Read.supplied(): boolean
	if Read.food() == 0 then
		return false
	end
	for _, potion in ipairs(CONST.POTIONS) do
		if Read.doses(potion.base) == 0 then
			return false
		end
	end
	return true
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

function Read.my_armour(): Npc?
	local me = Read.my_index()
	if me == nil then
		return nil
	end
	for _, npc in ipairs(Host.npcs() or {}) do
		if npc.name == CONST.ANIMATED and npc.interacting_player == me then
			return npc
		end
	end
	return nil
end

function Read.tier_of(name: string?): number
	if name == nil then
		return 0
	end
	for i, metal in ipairs(CONST.DEFENDERS) do
		if name == `{metal} defender` then
			return i
		end
	end
	return 0
end

local defender_ids: { [string]: number } = {}
function Read.defender_id(name: string): number?
	local cached = defender_ids[name]
	if cached then
		return cached
	end
	for _, list in ipairs({ Inventory.items() or {}, Bankmain.items() or {}, Wornitems.items() or {} }) do
		for _, it in ipairs(list) do
			if it.name == name then
				defender_ids[name] = it.id
				return it.id
			end
		end
	end
	return nil
end

function Read.worn_tier(): number
	local worn = Wornitems.worn()
	local key = Wornitems.slot_name(Wornitems.SHIELD)
	local shield = worn and key and worn[key]
	return if shield then Read.tier_of(Item.name(shield.id)) else 0
end

function Read.inventory_defender(): (number, number?)
	local tier, at = 0, nil
	for _, it in ipairs(Inventory.items() or {}) do
		local t = Read.tier_of(it.name)
		if t > tier then
			tier, at = t, it.slot
		end
	end
	return tier, at
end

function Read.best_tier(): number
	local held = Read.inventory_defender()
	return math.max(held, Read.worn_tier(), S.banked_tier)
end

function Read.target_tier(): number
	return CONST.MODES[CONFIG.mode] or 0
end

function Read.is_loot(item: GroundItem): boolean
	if item.ownership ~= 1 then
		return false
	end
	if item.id == CONST.TOKEN_ID then
		return true
	end
	for _, piece in ipairs(CONST.ARMOUR) do
		if item.id == piece.id then
			return true
		end
	end
	return false
end

function Read.loot(me: Tile): { GroundItem }
	local out = {}
	for _, item in ipairs(GroundItems.find() or {}) do
		if Read.is_loot(item) and GroundItems.distance(item, me) <= CONST.LOOT_RADIUS then
			table.insert(out, item)
		end
	end
	table.sort(out, function(a: GroundItem, b: GroundItem): boolean
		local da, db = GroundItems.distance(a, me), GroundItems.distance(b, me)
		if da ~= db then
			return da < db
		end
		return a.id == CONST.TOKEN_ID and b.id ~= CONST.TOKEN_ID
	end)
	return out
end

local prices: { [number]: number | false } = {}
function Read.price(id: number): (number?, boolean)
	local cached = prices[id]
	if cached == nil then
		local price, why = ItemData.price(id)
		if price == nil and why ~= nil then
			return nil, false
		end
		prices[id] = price or false
		return price, price == nil
	end
	return if cached == false then nil else cached, cached == false
end

function Read.drop_key(item: GroundItem): string
	return `{item.id}@{item.x},{item.y}`
end

function Read.worth_taking(item: GroundItem): boolean
	if item.id == CONST.BIG_BONES then
		return true
	end
	local name = item.name or ""
	if
		Read.tier_of(name) > 0
		or CONST.ALWAYS_TAKE[name]
		or string.find(name, "^Grimy ")
		or string.find(name, "^Clue scroll")
	then
		return true
	end
	local price, untradeable = Read.price(item.id)
	return untradeable or (price ~= nil and price * item.quantity > CONST.LOOT_VALUE)
end

function Read.drops(me: Tile): { GroundItem }
	local out = {}
	for _, item in ipairs(GroundItems.find() or {}) do
		if
			item.ownership == 1
			and item.plane == me.plane
			and GroundItems.distance(item, me) <= CONST.DROP_RADIUS
			and not S.skipped_drops[Read.drop_key(item)]
			and Read.worth_taking(item)
		then
			table.insert(out, item)
		end
	end
	table.sort(out, function(a: GroundItem, b: GroundItem): boolean
		local ta, tb = Read.tier_of(a.name), Read.tier_of(b.name)
		if ta ~= tb then
			return ta > tb
		end
		return GroundItems.distance(a, me) < GroundItems.distance(b, me)
	end)
	return out
end

function Read.foe(): Npc?
	local fighting = Player.attacking()
	if fighting and fighting.name == CONST.CYCLOPS then
		return fighting
	end
	local me = Read.my_index()
	if me == nil then
		return nil
	end
	for _, npc in ipairs(Npcs.find(CONST.CYCLOPS) or {}) do
		if npc.interacting_player == me then
			return npc
		end
	end
	return nil
end

function Read.refresh_snapshot(state: ClientState): boolean
	local pos = state.position
	if pos == nil then
		return false
	end
	local me = { x = pos.x, y = pos.y, plane = pos.plane or 0 }
	local levels = Read.levels(state)
	local hp = levels.Hitpoints
	if hp == nil then
		return false
	end
	local in_room = Read.in_room(me)
	snap = {
		state = state,
		me = me,
		levels = levels,
		hp = hp.level,
		max_hp = hp.real,
		tokens = Read.tokens(),
		armour = Read.my_armour(),
		loot = Read.loot(me),
		in_room = in_room,
		foe = if in_room then Read.foe() else nil,
		drops = if in_room then Read.drops(me) else {},
		best = Read.best_tier(),
		worn = Read.worn_tier(),
	}
	return true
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

function Game.setup_antiban()
	Biometrics.setup_player()
	local MINUTE, SECOND = Antiban.MINUTE, Antiban.SECOND
	Antiban.set_zoom_range(0, 30)
	Antiban.set_pitch_range(80, 100)

	AntibanTasks.skills = { "Attack", "Strength", "Defence", "Hitpoints", "Prayer" }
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
end

function Game.roll_eat_at(): number
	local range = CONST.EAT_PERCENT
	local at = math.floor(snap.max_hp * Biometrics.random_mode_double(range.mode, range.min, range.max) / 100)
	return math.min(at, snap.max_hp - CONST.FOOD.heal)
end

function Game.roll_boost_at(): number
	local range = CONST.BOOST_AT
	return Biometrics.random_mode_integer(range.mode, range.min, range.max)
end

function Game.wait_change(read: () -> number, from: number, timeout_ms: number): boolean
	local t0 = time()
	while time() - t0 < timeout_ms do
		if read() ~= from then
			return true
		end
		sleep(100)
	end
	return false
end

function Game.eat(): boolean
	local slots = Inventory.indices_of(CONST.FOOD.id) or {}
	if #slots == 0 then
		return false
	end
	local before = snap.hp
	Log.log(NAME, `Eating at {before}/{snap.max_hp} hitpoints`)
	if not Inventory.interact_slot(slots[1], "Eat") then
		return false
	end
	S.consumed_at = time()
	S.eat_at = nil
	Game.wait_change(function(): number
		return Player.hitpoints() or before
	end, before, CONST.CONSUME_GAP_MS)
	return true
end

function Game.drink(potion: Potion): boolean
	local at = Read.potion_slot(potion.base)
	if at == nil then
		return false
	end
	local level = snap.levels[potion.skill]
	Log.log(NAME, `Drinking {potion.base} at {potion.skill} {level.level}/{level.real}`)
	if not Inventory.interact_slot(at, "Drink") then
		return false
	end
	S.consumed_at = time()
	S.boost_at[potion.skill] = nil
	Game.wait_change(function(): number
		local s = game_state()
		for _, skill in ipairs(s.skills or {}) do
			if skill.name == potion.skill then
				return skill.level
			end
		end
		return level.level
	end, level.level, CONST.CONSUME_GAP_MS)
	return true
end

function Game.sustain(): boolean
	if time() - S.consumed_at < CONST.CONSUME_GAP_MS then
		return false
	end
	S.eat_at = S.eat_at or Game.roll_eat_at()
	if snap.hp <= (S.eat_at :: number) and Game.eat() then
		return true
	end
	for _, potion in ipairs(CONST.POTIONS) do
		local level = snap.levels[potion.skill]
		local boost_at = S.boost_at[potion.skill] or Game.roll_boost_at()
		S.boost_at[potion.skill] = boost_at
		if level and level.level - level.real < boost_at and Read.doses(potion.base) > 0 and Game.drink(potion) then
			return true
		end
	end
	return false
end

function Game.scan_bank()
	local tier = 0
	for _, it in ipairs(Bankmain.items() or {}) do
		if it.quantity > 0 then
			tier = math.max(tier, Read.tier_of(it.name))
		end
	end
	S.banked_tier = tier
	S.bank_checked = true
	if tier > 0 then
		Log.log(NAME, `The bank's best defender is {CONST.DEFENDERS[tier]}`)
	end
end

function Game.climb(id: number, option: string, underground: boolean): boolean
	local me = Read.position()
	local ladder = me and Objects.nearest(id, me)
	if ladder == nil then
		Log.log(NAME, `No ladder to {option}`)
		return false
	end
	if not Objects.approach(ladder, option) then
		return false
	end
	local t0 = time()
	while time() - t0 < CONST.CLIMB_MS do
		local now = Read.position()
		if now and (now.y > CONST.UNDERGROUND_Y) == underground then
			sleep(Random.int(600, 1200))
			return true
		end
		sleep(150)
	end
	return false
end

function Game.go_bank(): boolean
	local me = Read.position()
	if me == nil then
		return false
	end
	if me.y > CONST.UNDERGROUND_Y then
		Log.log(NAME, "Climbing out of the basement")
		if not Game.climb(CONST.LADDER_UP, "Climb-up", false) then
			return false
		end
	end
	return Walker.walk(CONST.BANK_TILE, { near = 3, plane = CONST.BANK_TILE.plane })
end

function Game.wanted_ids(layout: InventoryLayout.Layout): { [number]: boolean }
	local ids: { [number]: boolean } = {}
	for _, slot_item in ipairs(layout.slots) do
		for _, id in ipairs(slot_item.ids) do
			ids[id] = true
		end
	end
	return ids
end

function Game.keep_unbankable(layout: InventoryLayout.Layout)
	local wanted = Game.wanted_ids(layout)
	for _, it in ipairs(Inventory.items() or {}) do
		if not wanted[it.id] and not S.unbankable[it.id] then
			S.unbankable[it.id] = true
			Log.log(NAME, `The bank is full, keeping the {it.name} in the inventory`)
		end
	end
end

function Game.top_up(layout: InventoryLayout.Layout): boolean
	for _, entry in ipairs(InventoryLayout.entries(layout)) do
		local have = Inventory.count_ex(entry.items) or 0
		if entry.min > 0 and have < entry.copies then
			if not Bankmain.withdraw(entry.items, entry.copies - have) then
				Log.log(NAME, `Couldn't withdraw {entry.label}`)
			end
			sleep(Random.int(200, 500))
		end
	end
	return InventoryLayout.matches(layout) == true
end

function Game.depositable(): number
	local n = 0
	for _, it in ipairs(Inventory.items() or {}) do
		local kept = it.id == CONST.TOKEN_ID or it.id == CONST.FOOD.id or S.unbankable[it.id]
		local potion = false
		for _, p in ipairs(CONST.POTIONS) do
			if it.name and string.find(it.name, "^" .. p.base .. "%(") then
				potion = true
			end
		end
		if not kept and not potion and Read.tier_of(it.name) < snap.best then
			n += 1
		end
	end
	return n
end

function Game.bank(armour: boolean): boolean
	if not Game.go_bank() then
		Log.log(NAME, "Couldn't walk to the guild bank")
		return false
	end
	if not Bankmain.open() then
		Log.log(NAME, "The bank didn't open")
		return false
	end
	Game.scan_bank()
	local best = Read.best_tier()
	local carry = if best > Read.worn_tier() then best else nil
	local layout = Game.layout(armour, carry)
	local uid = Room.last_chat()
	local ok = InventoryLayout.withdraw(layout)
	if not ok and Room.said_since(uid, CONST.BANK_FULL) then
		Game.keep_unbankable(layout)
		ok = Game.top_up(layout)
	end
	if not ok then
		for _, entry in ipairs(InventoryLayout.entries(layout)) do
			local have = Inventory.count_ex(entry.items) or 0
			if entry.min > 0 and have < entry.copies then
				local banked = Bankmain.count_ex(entry.items) or 0
				if banked + have < entry.copies then
					S.blocked = `out of {entry.label}`
					Log.log(NAME, `The bank and inventory have only {banked + have} of {entry.copies} {entry.label}`)
				end
			end
		end
	end
	Game.scan_bank()
	Bankmain.close()
	return ok
end

function Game.free_animator(): Host.Loc?
	local others: { Npc } = {}
	for _, npc in ipairs(Host.npcs() or {}) do
		if string.find(npc.name, "^Animated ") then
			table.insert(others, npc)
		end
	end
	local best, best_d = nil, math.huge
	for _, loc in ipairs(Objects.find(CONST.ANIMATOR) or {}) do
		local busy = false
		for _, npc in ipairs(others) do
			if math.max(math.abs(npc.x - loc.x), math.abs(npc.y - loc.y)) <= 2 then
				busy = true
			end
		end
		local d = Objects.distance(loc, snap.me)
		if loc.plane == snap.me.plane and not busy and d < best_d then
			best, best_d = loc, d
		end
	end
	return best
end

function Game.animate(): boolean
	local loc = Game.free_animator()
	if loc == nil then
		Log.log(NAME, "Walking to the animators")
		Walker.walk({ x = 2853, y = 3539 }, { near = 2, plane = 0 })
		return Game.free_animator() ~= nil
	end
	if not Objects.approach(loc, CONST.ANIMATE) then
		Log.log(NAME, "Couldn't click the animator")
		return false
	end
	local t0 = time()
	while time() - t0 < CONST.ANIMATE_MS do
		if not Read.has_armour() and Read.my_armour() ~= nil then
			Log.log(NAME, "The armour is alive")
			return true
		end
		sleep(150)
	end
	if not Read.has_armour() then
		Log.log(NAME, "The armour left the inventory but didn't turn on us yet")
		return true
	end
	Log.log(NAME, "The animator didn't take the armour")
	return false
end

function Game.take(item: GroundItem): boolean
	local me = Read.position()
	local away = if me then GroundItems.distance(item, me) else 0
	local before = Game.pile_count(item, item.id)
	if not GroundItems.interact(item, "Take") then
		local entries = {}
		for i, entry in ipairs(Host.menu() or {}) do
			if i <= 3 then
				table.insert(entries, `{entry.option} {entry.target}`)
			end
		end
		Log.log(NAME, `Take on {item.name or item.id} didn't go through, the menu shows {table.concat(entries, " / ")}`)
		return false
	end
	return Game.wait_change(function(): number
		return Game.pile_count(item, item.id)
	end, before, CONST.TAKE_MS + away * GroundItems.PILE_WALK_TILE_MS)
end

function Game.pile_count(tile: GroundItem, id: number): number
	local n = 0
	for _, item in ipairs(GroundItems.find(id) or {}) do
		if item.x == tile.x and item.y == tile.y and item.plane == tile.plane then
			n += 1
		end
	end
	return n
end

function Game.pile_top(tile: GroundItem): GroundItem?
	local top = nil
	for _, item in ipairs(GroundItems.find() or {}) do
		if item.x == tile.x and item.y == tile.y and item.plane == tile.plane then
			top = item
		end
	end
	return top
end

function Game.take_drop(item: GroundItem): boolean
	local top = Game.pile_top(item)
	if top and top.id ~= item.id and top.ownership == 1 and Read.worth_taking(top) and GroundItems.fits(top) then
		return Game.take(top)
	end
	return Game.take(item)
end

function Read.announced_counts(): { [number]: number }
	local counts: { [number]: number } = {}
	for _, id in ipairs(CONST.ANNOUNCED) do
		counts[id] = Inventory.count(id) or 0
	end
	return counts
end

function Game.report_drops(before: { [number]: number })
	for id, had in pairs(before) do
		local gained = (Inventory.count(id) or 0) - had
		if gained > 0 then
			Notify.drop(id, gained, true)
		end
	end
end

function Game.loot(): (boolean, string?)
	local first = snap.loot[1]
	local taken, why = GroundItems.take_pile({ x = first.x, y = first.y })
	if why ~= "failed" then
		return why == nil, why
	end
	Log.log(NAME, `The pile's left click isn't Take after {taken} items, taking the rest from the menu`)
	local me = Read.position()
	for _, item in ipairs(if me then Read.loot(me) else {}) do
		if item.x == first.x and item.y == first.y and not Game.take(item) then
			return false, `couldn't take {item.name or item.id}`
		end
	end
	return true, nil
end

function Game.make_room(item: GroundItem): boolean
	if GroundItems.fits(item) then
		return true
	end
	if snap.hp <= snap.max_hp - CONST.FOOD.heal and Game.eat() then
		return GroundItems.fits(item)
	end
	if Read.tier_of(item.name) > 0 then
		local slots = Inventory.indices_of(CONST.FOOD.id) or {}
		if #slots > 0 then
			Log.log(NAME, `Dropping a {CONST.FOOD.name} to make room for the {item.name}`)
			Inventory.interact_slot(slots[#slots], "Drop")
			sleep(Random.int(500, 900))
			return GroundItems.fits(item)
		end
	end
	return false
end

function Room.area(): Area
	if Read.target_tier() > CONST.RUNE_TIER and snap.best >= CONST.RUNE_TIER then
		return CONST.BASEMENT
	end
	return CONST.UPSTAIRS
end

function Room.door(area: Area): Host.Loc?
	for _, loc in ipairs(Objects.find(area.door) or {}) do
		if loc.plane == area.lobby.plane and loc.x == area.door_x then
			return loc
		end
	end
	return nil
end

function Room.last_chat(): number
	local last = 0
	for _, m in ipairs(Host.chat_messages() or {}) do
		last = math.max(last, m.uid)
	end
	return last
end

function Room.said_since(uid: number, text: string): boolean
	for _, m in ipairs(Host.chat_messages() or {}) do
		if m.uid > uid and string.find(m.text, text, 1, true) then
			return true
		end
	end
	return false
end

function Room.show_lorelai(): boolean
	local me = Read.position()
	local npc = me and Npcs.nearest(CONST.LORELAI, me)
	if npc == nil then
		Log.log(NAME, "Lorelai isn't here")
		return false
	end
	Log.log(NAME, "Showing Lorelai the rune defender")
	if not Npcs.interact(npc, "Talk-to") then
		return false
	end
	if not ChatOptions.continue_until_option("Can I fight them?") then
		return false
	end
	if not ChatOptions.continue_until_option("I have a Rune Defender") then
		return false
	end
	for _ = 1, 8 do
		if not ChatOptions.contains_continue() then
			break
		end
		Room.read_dialogue()
		ChatOptions.continue_chat()
	end
	return true
end

function Room.read_dialogue()
	local speech = ChatOptions.speech()
	if speech == nil then
		return
	end
	local text = string.gsub(speech.text, "<br>", " ")
	Log.log(NAME, `{speech.name}: {text}`)
	local metal = string.match(text, "drop (%a+) defenders")
	if metal then
		local tier = Read.tier_of(`{string.upper(string.sub(metal, 1, 1))}{string.sub(metal, 2)} defender`)
		if tier > 0 and tier ~= snap.best + 1 then
			Log.log(
				NAME,
				`Kamfreena will release cyclopes dropping {metal} defenders, but the best defender is tier {snap.best}`
			)
		end
	end
end

function Room.wait_door(was_inside: boolean): boolean
	local t0 = time()
	while time() - t0 < CONST.DOOR_MS do
		if ChatOptions.contains_continue() then
			return true
		end
		local me = Read.position()
		if me and Read.in_room(me) ~= was_inside then
			return true
		end
		sleep(150)
	end
	return false
end

function Room.pass(area: Area, inside: boolean): boolean
	for _ = 1, CONST.DOOR_TRIES do
		local me = Read.position()
		if me and Read.in_room(me) == inside then
			return true
		end
		if ChatOptions.contains_continue() then
			Room.read_dialogue()
			ChatOptions.continue_chat()
		elseif ChatOptions.contains("Bye") then
			ChatOptions.select("Bye")
		else
			local door = Room.door(area)
			if door == nil then
				return false
			end
			local uid = Room.last_chat()
			if Objects.approach(door, "Open") then
				Room.wait_door(not inside)
			end
			if inside and Room.said_since(uid, CONST.LOCKED) and not Room.show_lorelai() then
				return false
			end
		end
		sleep(Random.int(200, 500))
	end
	local me = Read.position()
	return me ~= nil and Read.in_room(me) == inside
end

function Room.enter(): boolean
	local area = Room.area()
	if area == CONST.BASEMENT and snap.me.y < CONST.UNDERGROUND_Y then
		local ladder = CONST.LADDER_DOWN
		Log.log(NAME, "Walking to the basement ladder")
		if not Walker.walk({ x = ladder.x, y = ladder.y }, { near = 2, plane = ladder.plane }) then
			return false
		end
		if not Game.climb(ladder.id, "Climb-down", true) then
			return false
		end
		snap.me = Read.position() or snap.me
	end
	if not Read.in_box(snap.me, area.lobby_box) then
		Log.log(NAME, `Walking to {area.name}`)
		if not Walker.walk(area.lobby, { near = 1, plane = area.lobby.plane }) then
			return false
		end
	end
	Log.log(
		NAME,
		`Entering the cyclops room with {if snap.best > 0 then `the {CONST.DEFENDERS[snap.best]}` else "no"} defender`
	)
	if not Room.pass(area, true) then
		return false
	end
	S.room_tier = Read.best_tier()
	S.skipped_drops = {}
	return true
end

function Room.leave(): boolean
	Log.log(NAME, "Leaving the cyclops room")
	local area = Read.room_at(snap.me)
	if area == nil then
		return true
	end
	local ok = Room.pass(area, false)
	if ok then
		S.room_tier = nil
	end
	return ok
end

function Room.target(): Npc?
	local me = Read.my_index()
	local best, best_d = nil, math.huge
	for _, npc in ipairs(Npcs.find(CONST.CYCLOPS) or {}) do
		local free = npc.interacting_player == -1 or npc.interacting_player == me
		local d = Npcs.distance(npc, snap.me)
		local pos = { x = npc.x, y = npc.y, plane = snap.me.plane }
		if free and Read.in_room(pos) and d < best_d then
			best, best_d = npc, d
		end
	end
	return best
end

function Room.attack(npc: Npc): boolean
	S.attacked_at = time()
	if not Npcs.interact(npc, "Attack") then
		return Npcs.refresh(npc) == nil
	end
	local t0 = time()
	while time() - t0 < CONST.ENGAGE_MS do
		if Player.attacking() ~= nil or Player.is_attacked() then
			return true
		end
		if Npcs.refresh(npc) == nil then
			return true
		end
		sleep(150)
	end
	return true
end

function Room.must_leave(): string?
	if snap.tokens < CONST.LEAVE_TOKENS then
		return `only {snap.tokens} tokens left`
	end
	if not Read.supplied() then
		return "out of supplies"
	end
	if S.room_tier ~= nil and snap.best > S.room_tier then
		return `got the {CONST.DEFENDERS[snap.best]} defender`
	end
	if snap.best >= Read.target_tier() then
		return "reached the goal"
	end
	if (Inventory.free_slots() or 0) == 0 and #snap.drops > 0 and Game.depositable() > 0 then
		return "the inventory is full"
	end
	if S.room_tier == nil then
		return "the room was entered outside the script"
	end
	return nil
end

function Game.bury(): boolean
	local slots = Inventory.indices_of(CONST.BIG_BONES) or {}
	if #slots == 0 then
		return false
	end
	local before = #slots
	if not Inventory.interact_slot(slots[1], "Bury") then
		return false
	end
	Game.wait_change(function(): number
		return #(Inventory.indices_of(CONST.BIG_BONES) or {})
	end, before, CONST.BURY_MS)
	sleep(Random.int(300, 700))
	return true
end

function Game.wield(): boolean
	local tier, at = Read.inventory_defender()
	if at == nil or tier <= snap.worn then
		return false
	end
	Log.log(NAME, `Wielding the {CONST.DEFENDERS[tier]} defender`)
	if not Inventory.interact_slot(at, "Wield") then
		return false
	end
	return Game.wait_change(Read.worn_tier, snap.worn, 2400)
end

function Loop.watch_progress(s: ClientState)
	StatsReport.update(report, s.skills)
	local xp = Stats.total_experience(s.skills) or S.last_xp
	if xp > S.last_xp then
		S.last_progress_at = time()
	end
	S.last_xp = xp
	if S.last_tokens and snap.tokens > S.last_tokens then
		stats.tokens += snap.tokens - S.last_tokens
		stats.kills += 1
		Log.log(NAME, `Tokens: {snap.tokens} (+{snap.tokens - S.last_tokens})`)
	end
	S.last_tokens = snap.tokens
	if S.last_best and snap.best > S.last_best then
		stats.defenders += 1
		Log.log(NAME, `Got the {CONST.DEFENDERS[snap.best]} defender`)
	end
	S.last_best = snap.best
	local name, hp = NpcHealth.target()
	local foe = snap.foe
	if foe and name == CONST.CYCLOPS and hp == 0 and not S.killed[foe.index] then
		S.killed[foe.index] = true
		stats.cyclopes += 1
	end
end

function Loop.report_counters()
	local key = `{stats.tokens}/{stats.kills}/{stats.cyclopes}/{stats.defenders}/{stats.failures}`
	if key == CONST.REPORT.counters_key then
		return
	end
	CONST.REPORT.counters_key = key
	Host.report_counters({
		{ id = "tokens", label = "Tokens", value = stats.tokens },
		{ id = "kills", label = "Armour kills", value = stats.kills },
		{ id = "cyclopes", label = "Cyclopes", value = stats.cyclopes },
		{ id = "defenders", label = "Defenders", value = stats.defenders },
		{ id = "failures", label = "Failures", value = stats.failures },
	})
end

function Loop.check_timeouts()
	local t = CONFIG.timeouts
	local idle = time() - S.last_progress_at
	local reason: string? = nil
	if idle >= t.idle_minutes * 60000 then
		reason = `no xp for {t.idle_minutes} minutes`
	elseif S.failures_in_row >= t.max_failures then
		reason = `{S.failures_in_row} failures in a row`
	end
	if reason then
		Log.log(NAME, `Stuck: {reason}, stopping the script`)
		S.blocked = reason
		S.finished = true
	elseif S.blocked then
		Log.log(NAME, `Blocked: {S.blocked}, stopping the script`)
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

function Loop.failed(why: string)
	stats.failures += 1
	S.failures_in_row += 1
	Log.log(NAME, `{why} ({S.failures_in_row} in a row)`)
end

function Loop.succeeded()
	S.failures_in_row = 0
end

function Loop.token_state(): State
	if Player.is_attacked() and not Read.has_armour() then
		return "LOADING"
	end
	local target = Read.target_tier()
	if CONFIG.token_goal > 0 and snap.tokens >= CONFIG.token_goal and Read.has_armour() then
		if target == 0 then
			Log.log(NAME, `Reached {snap.tokens} tokens, stopping the script`)
			S.finished = true
			return "LOADING"
		end
		Log.log(NAME, `Gathered {snap.tokens} tokens, back to the cyclopes`)
		S.gathering = false
		return "LOADING"
	end
	if not Read.has_armour() or not Read.supplied() then
		return "BANK"
	end
	return "ANIMATE"
end

function Loop.cyclops_state(): State
	if snap.in_room then
		if #snap.drops > 0 and Read.tier_of(snap.drops[1].name) > 0 then
			return "CYCLOPS_LOOT"
		end
		if Read.inventory_defender() > snap.worn then
			return "WIELD"
		end
		if Room.must_leave() then
			return "LEAVE"
		end
		if #snap.drops > 0 and (Inventory.free_slots() or 0) > 0 then
			return "CYCLOPS_LOOT"
		end
		if snap.foe then
			return "CYCLOPS_FIGHT"
		end
		if (Inventory.count(CONST.BIG_BONES) or 0) > 0 then
			return "BURY"
		end
		return "ATTACK"
	end
	if (Inventory.count(CONST.BIG_BONES) or 0) > 0 then
		return "BURY"
	end
	if Read.inventory_defender() > snap.worn then
		return "WIELD"
	end
	if S.bank_checked and snap.best >= Read.target_tier() then
		Log.log(NAME, `Reached the {CONST.DEFENDERS[snap.best]} defender, stopping the script`)
		S.finished = true
		return "LOADING"
	end
	if snap.tokens < CONST.MIN_ENTRY_TOKENS then
		Log.log(NAME, `Only {snap.tokens} tokens, gathering up to {CONFIG.token_goal}`)
		S.gathering = true
		return "LOADING"
	end
	if
		not S.bank_checked
		or not Read.supplied()
		or Read.has_armour()
		or ((Inventory.free_slots() or 0) < 3 and Game.depositable() > 0)
	then
		return "BANK"
	end
	return "ENTER"
end

function Loop.get_state(): State
	local s = game_state()
	if not (s.game_state == GameState.LOGGED_IN and s.position ~= nil) then
		return if Read.scene_loading(s) then "LOADING" else "LOGIN"
	end
	if not Read.refresh_snapshot(s) then
		return "LOADING"
	end
	Loop.watch_progress(s)
	Loop.report_counters()

	if snap.armour then
		return "FIGHT"
	end
	if #snap.loot > 0 then
		return "LOOT"
	end
	if Read.target_tier() == 0 or S.gathering then
		if snap.in_room then
			return "LEAVE"
		end
		return Loop.token_state()
	end
	return Loop.cyclops_state()
end

Handler.states = {
	LOADING = function()
		sleep(100)
	end,
	LOGIN = function()
		Game.sign_in()
	end,
	FIGHT = function()
		local npc = snap.armour :: Npc
		if Read.food() == 0 and snap.hp <= CONST.FLEE_HP then
			Log.log(NAME, `Out of food at {snap.hp} hitpoints, running to the bank`)
			Game.bank(true)
			return
		end
		if Game.sustain() then
			return
		end
		local _, target_hp = NpcHealth.target()
		local target = Player.attacking()
		if
			target_hp ~= 0
			and (target == nil or target.index ~= npc.index)
			and time() - S.attacked_at >= CONST.ATTACK_GAP_MS
		then
			S.attacked_at = time()
			Log.log(NAME, "Attacking the armour")
			if not Npcs.interact(npc, "Attack", false) and Npcs.refresh(npc) ~= nil then
				Loop.failed("Couldn't attack the armour")
			end
			return
		end
		Antiban.do_async_tasks("game")
	end,
	LOOT = function()
		local ok, why = Game.loot()
		if ok then
			Loop.succeeded()
		else
			Loop.failed(`Couldn't clear the loot pile: {why}`)
		end
	end,
	BANK = function()
		local tokens = Read.target_tier() == 0 or S.gathering
		Log.log(NAME, if tokens then "Banking for the animators" else "Banking for the cyclopes")
		if Game.bank(tokens) then
			Loop.succeeded()
		else
			Loop.failed("Couldn't restock")
		end
	end,
	ANIMATE = function()
		if Antiban.do_antiban() then
			return
		end
		if Game.animate() then
			Loop.succeeded()
		else
			Loop.failed("Couldn't animate the armour")
		end
	end,
	CYCLOPS_FIGHT = function()
		local npc = snap.foe :: Npc
		if Game.sustain() then
			return
		end
		if Player.attacking() ~= nil and (Inventory.count(CONST.BIG_BONES) or 0) > 0 and Game.bury() then
			return
		end
		local _, target_hp = NpcHealth.target()
		local target = Player.attacking()
		if
			target_hp ~= 0
			and (target == nil or target.index ~= npc.index)
			and time() - S.attacked_at >= CONST.ATTACK_GAP_MS
		then
			Log.log(NAME, "Fighting back")
			if not Room.attack(npc) then
				Loop.failed("Couldn't attack the cyclops")
			end
			return
		end
		Antiban.do_async_tasks("game")
	end,
	CYCLOPS_LOOT = function()
		local item = snap.drops[1]
		if not Game.make_room(item) then
			S.skipped_drops[Read.drop_key(item)] = true
			return
		end
		Log.log(NAME, `Taking {item.name or item.id} x{item.quantity}`)
		local before = Read.announced_counts()
		if Game.take_drop(item) then
			Game.report_drops(before)
			Loop.succeeded()
		elseif Read.tier_of(item.name) > 0 then
			local key = Read.drop_key(item)
			S.drop_tries[key] = (S.drop_tries[key] or 0) + 1
			if S.drop_tries[key] >= CONST.DEFENDER_TRIES then
				Loop.failed(`Couldn't take the {item.name}`)
			else
				Log.log(NAME, `The {item.name} didn't come up yet (try {S.drop_tries[key]})`)
				sleep(Random.int(400, 900))
			end
		else
			S.skipped_drops[Read.drop_key(item)] = true
			Log.log(NAME, `Couldn't take {item.name or item.id}, leaving it`)
		end
	end,
	BURY = function()
		if not Game.bury() then
			Loop.failed("Couldn't bury the bones")
		end
	end,
	WIELD = function()
		if Game.wield() then
			Loop.succeeded()
		else
			Loop.failed("Couldn't wield the defender")
		end
	end,
	LEAVE = function()
		Log.log(NAME, `Leaving: {Room.must_leave() or "gathering tokens"}`)
		if Room.leave() then
			Loop.succeeded()
		else
			Loop.failed("Couldn't leave the cyclops room")
		end
	end,
	ATTACK = function()
		if Game.sustain() then
			return
		end
		local npc = Room.target()
		if npc == nil then
			Antiban.do_async_tasks("game")
			sleep(Random.int(300, 700))
			return
		end
		if Room.attack(npc) then
			Loop.succeeded()
		else
			Loop.failed("Couldn't attack a cyclops")
		end
	end,
	ENTER = function()
		if Antiban.do_antiban() then
			return
		end
		if Room.enter() then
			Loop.succeeded()
		else
			Loop.failed("Couldn't enter the cyclops room")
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

function Loop.wrap_up()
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
	Log.log(NAME, `{NAME} started in {CONFIG.mode} mode`)
	Game.setup()
	S.last_progress_at, S.failures_in_row = time(), 0
	Loop.hook_antiban_timeouts()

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
		Handler.states[state]()

		Antiban.do_async_tasks("outside")
		sleep(Random.int(60, 140))
	end
	Loop.wrap_up()
	Log.log(NAME, "Done")
end

Loop.run()
