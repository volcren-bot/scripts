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
local ChatOptions = require("@volcren/chat_options")
local ChatTabs = require("@volcren/chat_tabs")
local Consumables = require("@volcren/consumables")
local EquipmentLayout = require("@volcren/equipment_layout")
local GameState = require("@volcren/game_state")
local GroundItems = require("@volcren/ground_items")
local Handoff = require("@volcren/handoff")
local House = require("@volcren/house")
local Interact = require("@volcren/interact")
local Inventory = require("@volcren/inventory")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local Notify = require("@volcren/notify")
local NpcHealth = require("@volcren/npc_health")
local Npcs = require("@volcren/npcs")
local Objects = require("@volcren/objects")
local Player = require("@volcren/player")
local Quests = require("@volcren/quests")
local Random = require("@volcren/random")
local Stats = require("@volcren/stats")
local StatsReport = require("@volcren/stats_report")
local Toplevel = require("@volcren/toplevel")
local Transports = require("@volcren/transports")
local Walker = require("@volcren/walker")
local Widgets = require("@volcren/widgets")
local Wornitems = require("@volcren/wornitems")

local NAME = "Temple trekking"

type NavPoint = { read x: number, read y: number, read plane: number? }
type Axe = { name: string, woodcutting: number, attack: number }

local CONST = {
	REPORT = { counters_key = "" },
	TOWNS = {
		{
			name = "Burgh de Rott",
			x = 3482,
			y = 3240,
			companions = { 2938, 2939 },
			bank = { x = 3494, y = 3211 } :: Host.Tile?,
			quest = nil :: string?,
		},
		{
			name = "Paterdomus",
			x = 3432,
			y = 3486,
			companions = { 2944, 2945 },
			bank = nil :: Host.Tile?,
			quest = "Darkness of Hallowvale" :: string?,
		},
	},
	TOWN_RANGE = 20,
	MAP = { GROUP = 329, CLOSE = 3, ROUTE_ONE = 21 },
	PATH = { EVADE = "Evade-event", CONTINUE = "Continue-trek", ESCAPE = "Escape" },
	BRIDGE_LOGS = {
		["Broken bridge"] = 3,
		["Partially broken bridge"] = 2,
		["Slightly broken bridge"] = 1,
		["Fixed bridge"] = 0,
	} :: { [string]: number },
	MATERIALS = { "Logs", "Plank" } :: { string | number },
	TREE = { name = "Dead tree", option = "Chop down" },
	LUMBERJACK = "Undead Lumberjack",
	LUMBERJACKS_ASHORE = { 5651, 5655 },
	ZOMBIE = "Zombie",
	ZOMBIE_AXE = "Bronze axe",
	BACKPACK = 13872,
	FIGHT_IDLE_MS = 5000,
	FIGHT_MS = 60000,
	VINE = {
		CUT = "Cut-vine",
		SHORT = "Short vine",
		LONG = "Long vine",
		BRANCH = 13845,
		ROPE = 13846,
	},
	OUTFIT = {
		{ id = 10941, name = "Lumberjack hat" },
		{ id = 10939, name = "Lumberjack top" },
		{ id = 10940, name = "Lumberjack legs" },
		{ id = 10933, name = "Lumberjack boots" },
	},
	OUTFIT_KILL_CAP = 60,
	TOKEN = "Reward token",
	ROTTEN = "Rotten food",
	REWARDS = { GROUP = 274, ITEMS = 6, CLAIM = 11 },
	REWARD_INDEX = {
		["Pure essence"] = 0,
		["Bowstrings"] = 1,
		["Silver bars"] = 2,
		["Herbs"] = 3,
		["Coal and Iron ore"] = 4,
		["Watermelon seeds"] = 5,
		["Lobsters"] = 6,
		["XP Tome"] = 7,
		["Random"] = 8,
	} :: { [string]: number },
	KNIFE = "Knife",
	HAMMER = "Hammer",
	AXES = {
		{ name = "Crystal axe", woodcutting = 71, attack = 70 },
		{ name = "Dragon axe", woodcutting = 61, attack = 60 },
		{ name = "Infernal axe", woodcutting = 61, attack = 60 },
		{ name = "Rune axe", woodcutting = 41, attack = 40 },
		{ name = "Adamant axe", woodcutting = 31, attack = 30 },
		{ name = "Mithril axe", woodcutting = 21, attack = 20 },
		{ name = "Black axe", woodcutting = 11, attack = 10 },
		{ name = "Steel axe", woodcutting = 6, attack = 5 },
		{ name = "Iron axe", woodcutting = 1, attack = 1 },
		{ name = "Bronze axe", woodcutting = 1, attack = 1 },
	} :: { Axe },
	NO_TABS = {
		LOGIN = true,
		LOADING = true,
		TALK = true,
		PICK_ROUTE = true,
		ON_MAP = true,
		ESCAPE = true,
		EVADE = true,
		CONTINUE = true,
	} :: { [string]: boolean },
	ROOM_SETTLE_MS = 700,
	PATH_IDLE_MS = 10000,
	PATH_CLICKS = 3,
	IGNORED_CLICK_MS = 3000,
	PATH_REACH = 4,
	ROOM_SPAN = 64,
	STRIDE = { 9, 13 },
	STRIDE_MS = 7000,
	REWARD_DUE_MS = 12000,
	UNREACHABLE_COST = 100,
	ESCORT_REPLY_MS = 6000,
	EVADE_FALLOFF = { 4, 10 },
	FREE_SLOTS = 6,
	FOOD_COUNT = { min = 5, max = 20 },
	EAT_AT = 0.5,
	ESCAPE_AT = 0.25,
	TINY_ANTIBAN = 0.4,
}

local Read, Game, Loop, Handler = {}, {}, {}, {}

local CONFIG = {
	max_treks = 0,
	outfit = false,
	outfit_stop = false,
	reward = "Bowstrings",
	food = "Monkfish",
	food_count = 10,
	equipment = nil :: EquipmentLayout.Layout?,
	timeouts = { idle_minutes = 5, max_failures = 4 },
}

local stats = { treks = 0, pieces = 0, rewards = 0, failures = 0 }

type RunState = {
	finished: boolean,
	blocked: string?,
	antiban_began_at: number,
	last_progress_at: number,
	last_xp: number,
	failures_in_row: number,
	chat_uid: number,
	owned: { [number]: boolean },
	prepared: boolean,
	reward_due_until: number,
	reward_given: boolean,
	on_route: boolean,
	avoid: number?,
	room_since: number?,
	room_piece: boolean,
	room_trees: boolean,
	room_bridge: boolean,
	outfit_kills: number,
	weapon: number?,
	out_of_food: boolean,
	skip: { [string]: boolean },
}

function Game.apply_settings(values: { [string]: any })
	CONFIG.max_treks = values.max_treks or CONFIG.max_treks
	CONFIG.reward = values.reward or CONFIG.reward
	CONFIG.food = values.food or CONFIG.food
	CONFIG.food_count = math.clamp(values.food_count or CONFIG.food_count, CONST.FOOD_COUNT.min, CONST.FOOD_COUNT.max)
	CONFIG.equipment = values.equipment
	if values.outfit ~= nil then
		CONFIG.outfit = values.outfit
	end
	if values.outfit_stop ~= nil then
		CONFIG.outfit_stop = values.outfit_stop
	end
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
	chat_uid = -1,
	owned = {},
	prepared = false,
	reward_due_until = 0,
	reward_given = false,
	on_route = false,
	avoid = nil,
	room_since = nil,
	room_piece = false,
	room_trees = false,
	room_bridge = false,
	outfit_kills = 0,
	weapon = nil,
	out_of_food = false,
	skip = {},
}

type Town = typeof(CONST.TOWNS[1])

type Room = {
	evades: { Host.Loc },
	onward: Host.Loc?,
	escape: Host.Loc?,
	bridge: Host.Loc?,
	tree: Host.Loc?,
	vine_tree: Host.Loc?,
	backpack: Host.Loc?,
	branch: Host.Loc?,
}

type Snapshot = {
	state: ClientState,
	me: Host.Tile,
	plane: number,
	free_slots: number,
	materials: number,
	tokens: number,
	carries_piece: boolean,
	town: Town?,
}

local snap: Snapshot = nil :: any

type State =
	"LOADING"
	| "LOGIN"
	| "TALK"
	| "PICK_ROUTE"
	| "ON_MAP"
	| "ESCAPE"
	| "EVADE"
	| "CONTINUE"
	| "LUMBERJACKS"
	| "CHOP"
	| "REPAIR"
	| "ZOMBIE"
	| "WIELD_AXE"
	| "REARM"
	| "TAKE_PIECE"
	| "CROSS"
	| "VINE"
	| "WAIT"
	| "CLAIM"
	| "BANK"
	| "TRAVEL"
	| "ESCORT"

type Plan = { room: Room?, companion: Host.Npc?, piece: Host.GroundItem? }

local plan: Plan = {}

local report = StatsReport.new()

function Read.scene_loading(s: ClientState): boolean
	return s.game_state == GameState.LOADING or s.game_state == GameState.HOPPING or s.game_state == GameState.LOGGED_IN
end

function Read.town(me: Host.Tile, plane: number): Town?
	if plane ~= 0 then
		return nil
	end
	for _, town in ipairs(CONST.TOWNS) do
		if Walker.distance(me, town) <= CONST.TOWN_RANGE then
			return town
		end
	end
	return nil
end

function Read.refresh_snapshot(state: ClientState): boolean
	local position = state.position
	local items = Inventory.items()
	if position == nil or items == nil then
		return false
	end
	local materials, tokens = 0, 0
	local carries_piece = false
	for _, item in ipairs(items) do
		for _, piece in ipairs(CONST.OUTFIT) do
			carries_piece = carries_piece or item.id == piece.id
		end
		if item.name and table.find(CONST.MATERIALS, item.name) then
			materials += 1
		elseif item.name == CONST.TOKEN then
			tokens += 1
		end
	end
	local me = { x = position.x, y = position.y }
	snap = {
		state = state,
		me = me,
		plane = position.plane or 0,
		free_slots = 28 - #items,
		materials = materials,
		tokens = tokens,
		carries_piece = carries_piece,
		town = Read.town(me, position.plane or 0),
	}
	return true
end

function Read.can_walk_to(target: Host.ReachTarget): boolean
	local route = Host.reach_route(snap.me, target)
	return route ~= nil and route.reached
end

function Read.bridge_needs(bridge: Host.Loc?): number
	return if bridge and bridge.name then CONST.BRIDGE_LOGS[bridge.name] or 0 else 0
end

function Read.crossed(bridge: Host.Loc, onward: Host.Loc): boolean
	return (snap.me.x - bridge.x) * (onward.x - bridge.x) > 0
end

function Read.swung(branch: Host.Loc, onward: Host.Loc): boolean
	return (snap.me.y - branch.y) * (onward.y - branch.y) > 0
end

function Read.room(): Room
	local locs: { Host.Loc } = Host.locs() or {}
	local ids: { number }, listed: { [number]: boolean } = {}, {}
	for _, loc in ipairs(locs) do
		if loc.name and not listed[loc.id] then
			listed[loc.id] = true
			table.insert(ids, loc.id)
		end
	end
	local actions: { [number]: { string } } = {}
	for i, view in ipairs(Host.loc_shown(ids) or {}) do
		actions[ids[i]] = view.actions
	end

	local room: Room = { evades = {} }
	local function nearer(loc: Host.Loc, than: Host.Loc?): boolean
		return than == nil or Objects.distance(loc, snap.me) < Objects.distance(than, snap.me)
	end
	for _, loc in ipairs(locs) do
		local offers = actions[loc.id] or {}
		if table.find(offers, CONST.PATH.EVADE) then
			table.insert(room.evades, loc)
		elseif table.find(offers, CONST.PATH.CONTINUE) then
			room.onward = if nearer(loc, room.onward) then loc else room.onward
		elseif table.find(offers, CONST.PATH.ESCAPE) then
			room.escape = if nearer(loc, room.escape) then loc else room.escape
		elseif loc.name and CONST.BRIDGE_LOGS[loc.name] then
			room.bridge = loc
		elseif loc.name == CONST.TREE.name and table.find(offers, CONST.TREE.option) then
			room.tree = if nearer(loc, room.tree) then loc else room.tree
		elseif table.find(offers, CONST.VINE.CUT) then
			room.vine_tree = loc
		elseif loc.id == CONST.BACKPACK then
			room.backpack = loc
		elseif loc.id == CONST.VINE.BRANCH or loc.id == CONST.VINE.ROPE then
			room.branch = if nearer(loc, room.branch) then loc else room.branch
		end
	end
	return room
end

function Read.outfit_wanted(): boolean
	if not CONFIG.outfit then
		return false
	end
	for _, piece in ipairs(CONST.OUTFIT) do
		if not S.owned[piece.id] then
			return true
		end
	end
	return false
end

function Read.outfit_done(): boolean
	return CONFIG.outfit and CONFIG.outfit_stop and not Read.outfit_wanted()
end

function Read.can_use(axe: Axe, skill: "Woodcutting" | "Attack"): boolean
	local stat = Stats.get(skill)
	local needs = if skill == "Attack" then axe.attack else axe.woodcutting
	return (if stat then stat.real_level else 1) >= needs
end

function Read.wields_axe(): boolean
	for _, axe in ipairs(CONST.AXES) do
		if Wornitems.is_wearing(axe.name) then
			return true
		end
	end
	return false
end

function Read.axe_to_wield(): string?
	for _, axe in ipairs(CONST.AXES) do
		if Inventory.contains(axe.name) and Read.can_use(axe, "Attack") then
			return axe.name
		end
	end
	return nil
end

function Read.can_chop(): boolean
	for _, axe in ipairs(CONST.AXES) do
		local held = Inventory.contains(axe.name) or Wornitems.is_wearing(axe.name)
		if held and Read.can_use(axe, "Woodcutting") then
			return true
		end
	end
	return false
end

function Read.dropped_piece(): Host.GroundItem?
	for _, piece in ipairs(CONST.OUTFIT) do
		local item = GroundItems.nearest(piece.id, snap.me)
		if item then
			return item
		end
	end
	return nil
end

function Read.companion(town: Town): Host.Npc?
	local best: Host.Npc?, best_cost = nil, math.huge
	for _, npc in ipairs(Host.npcs() or {}) do
		if table.find(town.companions, npc.id) then
			local cost = Npcs.distance(npc, snap.me)
			if S.avoid == npc.id then
				cost += 2 * CONST.UNREACHABLE_COST
			elseif not Read.can_walk_to(Npcs.reach(npc)) then
				cost += CONST.UNREACHABLE_COST
			end
			if cost < best_cost then
				best, best_cost = npc, cost
			end
		end
	end
	return best
end

function Read.health(): number
	local now, max = Player.hitpoints()
	return if now and max and max > 0 then now / max else 1
end

function Read.food(): (number?, string?)
	for _, item in ipairs(Inventory.items() or {}) do
		local food = Consumables.get(item.id)
		if food and food.option == "Eat" then
			return item.slot, food.option
		end
	end
	return nil, nil
end

function Read.map_open(): boolean
	return Widgets.is_open(CONST.MAP.GROUP, 0)
end

function Read.route_choice(): boolean
	local close = Widgets.get(CONST.MAP.GROUP, CONST.MAP.CLOSE)
	local route = Widgets.get(CONST.MAP.GROUP, CONST.MAP.ROUTE_ONE)
	return close ~= nil and not close.hidden and route ~= nil and not route.hidden
end

function Game.fail(message: string)
	Log.log(NAME, message)
	S.failures_in_row += 1
	stats.failures += 1
end

function Game.progress()
	S.last_progress_at = time()
	S.failures_in_row = 0
end

function Game.block(reason: string)
	Log.log(NAME, reason)
	S.blocked = reason
	S.finished = true
end

function Game.tiny_antiban()
	if Biometrics.random_boolean(CONST.TINY_ANTIBAN) then
		Antiban.do_async_tasks("game")
	end
end

function Game.wait_for(check: () -> boolean, timeout_ms: number): boolean
	return Widgets.wait_for(check, timeout_ms, 80)
end

function Game.new_room()
	S.room_since = nil
	S.room_piece = false
	S.room_trees = false
	S.room_bridge = false
end

function Game.read_chat()
	for _, message in ipairs(Chat.new_messages(S.chat_uid) or {}) do
		S.chat_uid = message.uid
		if
			message.kind ~= Chat.MessageType.DIALOG and string.find(message.text, "You reach your destination", 1, true)
		then
			stats.treks += 1
			Game.progress()
			S.reward_due_until = time() + CONST.REWARD_DUE_MS
			S.reward_given = false
			Log.log(NAME, `Finished trek {stats.treks}`)
		elseif string.find(message.text, "gives you a reward token", 1, true) then
			S.reward_given = true
		elseif string.find(message.text, "You manage to evade the enemies", 1, true) then
			Game.progress()
		end
	end
end

function Game.note_outfit()
	for _, piece in ipairs(CONST.OUTFIT) do
		if Inventory.contains(piece.id) or Wornitems.is_wearing(piece.id) then
			S.owned[piece.id] = true
		end
	end
end

function Read.food_count(): number
	local count = 0
	for _, item in ipairs(Inventory.items() or {}) do
		local food = Consumables.get(item.id)
		if food and food.option == "Eat" then
			count += 1
		end
	end
	return count
end

function Read.best_axe_in_bank(): string?
	for _, axe in ipairs(CONST.AXES) do
		if Bankmain.contains(axe.name) and Read.can_use(axe, "Woodcutting") then
			return axe.name
		end
	end
	return nil
end

function Game.eat_if_low()
	if Read.health() > CONST.EAT_AT then
		S.out_of_food = false
		return
	end
	local slot, option = Read.food()
	if slot == nil or option == nil then
		S.out_of_food = true
		return
	end
	local before = Player.hitpoints() or 0
	if Inventory.interact_slot(slot, option) then
		Game.wait_for(function()
			return (Player.hitpoints() or 0) > before
		end, 1800)
	end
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
	Antiban.set_zoom_range(0, 20)
	Antiban.set_pitch_range(80, 100)

	AntibanTasks.skills = { "Woodcutting", "Total" }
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

	local newest = Chat.last_message()
	S.chat_uid = if newest then newest.uid else -1
	Game.note_outfit()
	Game.setup_antiban()
end

function Loop.watch_progress(s: ClientState)
	StatsReport.update(report, s.skills)
	local xp = Stats.total_experience(s.skills) or S.last_xp
	if xp > S.last_xp then
		S.last_progress_at = time()
	end
	S.last_xp = xp
	Game.read_chat()
end

function Loop.report_counters()
	local key = `{stats.treks}/{stats.pieces}/{stats.rewards}/{stats.failures}`
	if key == CONST.REPORT.counters_key then
		return
	end
	CONST.REPORT.counters_key = key
	Host.report_counters({
		{ id = "treks", label = "Treks", value = stats.treks },
		{ id = "pieces", label = "Outfit pieces", value = stats.pieces },
		{ id = "rewards", label = "Rewards claimed", value = stats.rewards },
		{ id = "failures", label = "Failures", value = stats.failures },
	})
end

function Loop.check_timeouts()
	local t = CONFIG.timeouts
	local idle = time() - S.last_progress_at
	local reason: string? = nil
	if idle >= t.idle_minutes * 60000 then
		reason = `no progress for {t.idle_minutes} minutes`
	elseif S.failures_in_row >= t.max_failures then
		reason = `{S.failures_in_row} failures in a row`
	end
	if reason then
		Game.block(`Stuck: {reason}`)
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

function Loop.get_state(): State
	local skipped = S.skip
	S.skip = {}
	plan = {}

	local s = game_state()
	if not (s.game_state == GameState.LOGGED_IN and s.position ~= nil) then
		return if Read.scene_loading(s) then "LOADING" else "LOGIN"
	end
	if not Read.refresh_snapshot(s) then
		return "LOADING"
	end
	Loop.watch_progress(s)
	Loop.report_counters()

	if Read.map_open() then
		Game.new_room()
		return if not S.on_route and Read.route_choice() then "PICK_ROUTE" else "ON_MAP"
	end
	if ChatOptions.contains_continue() then
		return "TALK"
	end
	local inside = Host.in_instance()
	if inside == nil then
		return "LOADING"
	elseif inside and not House.inside() then
		return Loop.room_state(skipped)
	end
	return Loop.town_state(skipped)
end

function Loop.room_state(skipped: { [string]: boolean }): State
	local since = S.room_since or time()
	S.room_since = since
	if time() - since < CONST.ROOM_SETTLE_MS then
		return "LOADING"
	end
	local room = Read.room()
	plan.room = room
	S.room_trees = S.room_trees or room.tree ~= nil
	S.room_bridge = S.room_bridge or room.bridge ~= nil
	S.on_route = S.on_route or room.escape ~= nil
	if S.out_of_food and Read.health() <= CONST.ESCAPE_AT and room.escape then
		return "ESCAPE"
	end
	if #room.evades > 0 then
		return if skipped["EVADE"] then "WAIT" else "EVADE"
	end

	local bridge = room.bridge
	if S.room_bridge and bridge == nil then
		return "LOADING"
	end
	if bridge and room.onward and not Read.crossed(bridge, room.onward) then
		plan.piece = Read.dropped_piece()
		if plan.piece then
			return "TAKE_PIECE"
		end
	end
	local needed = Read.bridge_needs(bridge)
	if needed > 0 then
		local can_hammer = Inventory.contains(CONST.HAMMER) or Read.wields_axe()
		if not S.room_trees and Read.outfit_wanted() and not S.room_piece then
			return "LUMBERJACKS"
		elseif not can_hammer and Read.axe_to_wield() == nil then
			return "ZOMBIE"
		elseif snap.materials >= needed then
			return if can_hammer then "REPAIR" else "WIELD_AXE"
		elseif not S.room_trees then
			return "LUMBERJACKS"
		elseif not Read.can_chop() then
			return "ZOMBIE"
		end
		return if room.tree then "CHOP" else "WAIT"
	end
	if S.weapon then
		return "REARM"
	end
	local onward = room.onward
	local branch = room.branch
	if onward == nil then
		return "WAIT"
	elseif bridge and not Read.crossed(bridge, onward) then
		return "CROSS"
	elseif branch and not Read.swung(branch, onward) then
		return "VINE"
	end
	return if skipped["CONTINUE"] then "WAIT" else "CONTINUE"
end

function Loop.reward_due(): boolean
	if S.reward_given and snap.tokens > 0 then
		S.reward_given = false
		S.reward_due_until = 0
	end
	return time() < S.reward_due_until
end

function Loop.town_state(skipped: { [string]: boolean }): State
	Game.new_room()
	S.on_route = false
	if Loop.reward_due() then
		return "WAIT"
	end
	if S.weapon then
		return "REARM"
	end
	if snap.tokens > 0 and CONST.REWARD_INDEX[CONFIG.reward] and not skipped["CLAIM"] then
		return "CLAIM"
	end
	if Handoff.finishing() then
		Log.log(NAME, "The queue asked to wrap up")
		S.finished = true
		return "WAIT"
	elseif CONFIG.max_treks > 0 and stats.treks >= CONFIG.max_treks then
		Log.log(NAME, `Reached {CONFIG.max_treks} treks, stopping the script`)
		S.finished = true
		return "WAIT"
	elseif Read.outfit_done() then
		if snap.carries_piece then
			return "BANK"
		end
		Log.log(NAME, "The lumberjack outfit is complete, stopping the script")
		S.finished = true
		return "WAIT"
	end
	local hungry = Read.food_count() == 0
	local starving = hungry and Read.health() <= CONST.EAT_AT
	local at_bank = snap.town ~= nil and snap.town.bank ~= nil
	local cluttered = snap.free_slots < CONST.FREE_SLOTS and Inventory.contains_different(Read.bank_keeps())
	local restock = at_bank and (snap.carries_piece or hungry or cluttered)
	if not S.prepared or starving or restock then
		return "BANK"
	end
	if snap.town == nil then
		return "TRAVEL"
	end
	plan.companion = Read.companion(snap.town)
	return if plan.companion and not skipped["ESCORT"] then "ESCORT" else "WAIT"
end

function Handler.pick_route()
	local route = Widgets.get(CONST.MAP.GROUP, CONST.MAP.ROUTE_ONE)
	if route == nil then
		return
	end
	sleep(Random.int(250, 900))
	local pad_x, pad_y = route.width // 8, route.height // 5
	local clicked = Interact.with({
		x1 = route.x + pad_x,
		y1 = route.y + pad_y,
		x2 = route.x + route.width - pad_x,
		y2 = route.y + route.height - pad_y,
	}, "Select", nil, false)
	local picked = clicked and Game.wait_for(function()
		return not Read.route_choice()
	end, 3000)
	if picked then
		S.on_route = true
	else
		Game.fail("Couldn't pick Route One")
		Toplevel.escape_clear()
	end
end

function Read.in_room(): boolean
	return Host.in_instance() == true and not Read.map_open()
end

function Read.near_path(path: Host.Loc): boolean
	local at = game_state().position
	return Read.in_room() and at ~= nil and Walker.distance(at, path) <= CONST.ROOM_SPAN
end

function Handler.walk_up_to(path: Host.Loc)
	while Read.near_path(path) and Read.refresh_snapshot(game_state()) do
		if Objects.distance(path, snap.me) <= CONST.PATH_REACH then
			return
		end
		local route = Host.reach_route(snap.me, Objects.reach(path))
		if route == nil or not route.reached then
			return
		end
		local at = math.min(#route.tiles, Random.int(CONST.STRIDE[1], CONST.STRIDE[2]))
		while at > CONST.PATH_REACH and not Walker.click_minimap(route.tiles[at]) do
			at -= 3
		end
		if at <= CONST.PATH_REACH then
			return
		end
		local step = route.tiles[at]
		Game.wait_for(function()
			local here = game_state().position
			return not Read.near_path(path) or (here ~= nil and Walker.distance(here, step) <= 2)
		end, CONST.STRIDE_MS)
	end
end

function Handler.use_path(path: Host.Loc, option: string): boolean
	if Objects.clickbox(path) and Objects.interact(path, option) then
		return true
	end
	Handler.walk_up_to(path)
	return not Read.near_path(path) or Objects.interact(path, option)
end

function Handler.follow_path(path: Host.Loc, option: string)
	if not Handler.use_path(path, option) then
		Game.fail(`Couldn't use {option} on the path`)
		return
	end
	local idle_since, moved, clicks = time(), false, 1
	while Read.near_path(path) and not ChatOptions.contains_continue() do
		if Player.is_moving() then
			idle_since, moved = time(), true
		elseif not moved and clicks < CONST.PATH_CLICKS and time() - idle_since > CONST.IGNORED_CLICK_MS then
			Log.log(NAME, `The click on {option} was ignored, clicking again`)
			Handler.use_path(path, option)
			idle_since, clicks = time(), clicks + 1
		elseif time() - idle_since > CONST.PATH_IDLE_MS then
			Game.fail(`{option} didn't leave the room`)
			return
		end
		sleep(80)
	end
	if Read.in_room() and not Read.near_path(path) then
		Game.new_room()
	end
end

function Read.pick_evade(paths: { Host.Loc }): Host.Loc?
	local low, high = CONST.EVADE_FALLOFF[1], CONST.EVADE_FALLOFF[2]
	local falloff = low + (high - low) * Biometrics.get_probability(Biometrics.LIKES)
	return Random.nearest_weighted(paths, function(path)
		return Objects.distance(path, snap.me)
	end, falloff)
end

function Handler.evade(path: Host.Loc)
	Log.log(NAME, "Evading the encounter")
	Handler.follow_path(path, CONST.PATH.EVADE)
end

function Handler.escape(path: Host.Loc): boolean
	Log.log(NAME, "About to die without food, escaping the trek")
	if not Handler.use_path(path, CONST.PATH.ESCAPE) then
		Game.fail("Couldn't use the escape path")
		return false
	end
	return Game.wait_for(function()
		if ChatOptions.contains_continue() then
			sleep(Random.int(120, 450))
			ChatOptions.continue_chat()
		end
		return Host.in_instance() == false
	end, 15000)
end

function Handler.chop(tree: Host.Loc)
	local before = snap.materials
	if not Objects.interact(tree, CONST.TREE.option) then
		Game.fail("Couldn't chop the dead tree")
		return
	end
	local chopped = Game.wait_for(function()
		Game.tiny_antiban()
		return (Inventory.count("Logs") or 0) + (Inventory.count("Plank") or 0) > before
	end, 15000)
	if chopped then
		Game.progress()
	end
end

function Handler.repair(bridge: Host.Loc)
	if not Inventory.select(CONST.MATERIALS) or not Objects.interact(bridge, "Use") then
		Inventory.deselect()
		Game.fail("Couldn't use a log on the bridge")
		return
	end
	local repaired = Game.wait_for(function()
		for _, loc in ipairs(Host.locs() or {}) do
			if loc.id == bridge.id then
				return false
			end
		end
		return true
	end, 9000)
	if repaired then
		Game.progress()
	else
		Game.fail("The bridge didn't get repaired")
	end
end

function Handler.cross(bridge: Host.Loc, onward: Host.Loc)
	if not Objects.interact(bridge, "Cross") then
		Game.fail("Couldn't cross the bridge")
		return
	end
	local crossed = Game.wait_for(function()
		return Read.refresh_snapshot(game_state()) and Read.crossed(bridge, onward)
	end, 4000)
	if not crossed then
		Game.fail("Didn't get across the bridge")
	end
end

function Handler.take(item: Host.GroundItem): boolean
	local before = Inventory.count(item.id) or 0
	return GroundItems.interact(item, "Take")
		and Game.wait_for(function()
			return (Inventory.count(item.id) or 0) > before
		end, 3000)
end

function Handler.zombie()
	local dropped = GroundItems.nearest(CONST.ZOMBIE_AXE, snap.me)
	if dropped then
		if Handler.take(dropped) then
			Log.log(NAME, "Got a Bronze axe from the zombie")
			Game.progress()
		else
			Game.fail("Couldn't pick up the Bronze axe")
		end
		return
	end
	Game.eat_if_low()
	local zombie = Npcs.nearest(CONST.ZOMBIE, snap.me)
	if zombie == nil or Player.attacking() ~= nil then
		sleep(Random.int(200, 450))
		return
	end
	Log.log(NAME, "Killing the zombie for its axe")
	if not Npcs.interact(zombie, "Attack") then
		Game.fail("Couldn't attack the zombie")
		return
	end
	local fought_at = time()
	Game.wait_for(function()
		Game.tiny_antiban()
		Game.eat_if_low()
		local name, hp = NpcHealth.target()
		if Player.attacking() ~= nil or (name == CONST.ZOMBIE and hp == 0) then
			fought_at = time()
		end
		return GroundItems.nearest(CONST.ZOMBIE_AXE, snap.me) ~= nil or time() - fought_at > CONST.FIGHT_IDLE_MS
	end, CONST.FIGHT_MS)
end

function Handler.wield_axe()
	local axe = assert(Read.axe_to_wield())
	local worn: { [string]: Host.ItemSlot } = Wornitems.worn() or {}
	local held = worn.weapon
	local weapon = if held then held.id else nil
	if Inventory.interact(axe, "Wield") and Game.wait_for(Read.wields_axe, 3000) then
		S.weapon = weapon
	else
		Game.fail(`Couldn't wield the {axe}`)
	end
end

function Handler.rearm()
	local weapon = assert(S.weapon)
	local slot = Inventory.find(weapon)
	if slot == nil then
		S.weapon = nil
		return
	end
	local wielded = Inventory.interact(weapon)
		and Game.wait_for(function()
			return Wornitems.is_wearing(weapon)
		end, 3000)
	if wielded then
		S.weapon = nil
	else
		Game.fail("Couldn't wield your weapon again")
	end
end

function Handler.search_backpack(room: Room)
	if room.backpack == nil or not Objects.interact(room.backpack, "Search") then
		Game.fail("Couldn't search the backpack for a knife")
		return
	end
	local found = Game.wait_for(function()
		return Inventory.contains(CONST.KNIFE) or ChatOptions.contains_continue()
	end, 8000)
	if found then
		Log.log(NAME, "Searched the backpack for a knife")
	else
		Game.fail("The backpack gave no knife")
	end
end

function Handler.vine(room: Room)
	local branch = assert(room.branch)
	if branch.id == CONST.VINE.ROPE then
		if not Objects.interact(branch, "Swing-from") then
			Game.fail("Couldn't swing from the branch")
			return
		end
		Game.wait_for(function()
			local onward = room.onward
			return onward ~= nil and Read.refresh_snapshot(game_state()) and Read.swung(branch, onward)
		end, 8000)
		return
	end
	if Inventory.contains(CONST.VINE.LONG) then
		if not Inventory.select(CONST.VINE.LONG) or not Objects.interact(branch, "Use") then
			Inventory.deselect()
			Game.fail("Couldn't throw the vine at the branch")
			return
		end
		Game.wait_for(function()
			return not Inventory.contains(CONST.VINE.LONG)
		end, 8000)
		return
	end
	local short = Inventory.count(CONST.VINE.SHORT) or 0
	if short >= 3 then
		if Inventory.combine(CONST.VINE.SHORT, CONST.VINE.SHORT) then
			Game.wait_for(ChatOptions.contains_continue, 4000)
		else
			Game.fail("Couldn't twist the vines together")
		end
		return
	end
	if not Inventory.contains(CONST.KNIFE) then
		Handler.search_backpack(room)
		return
	end
	if room.vine_tree == nil or not Objects.interact(room.vine_tree, CONST.VINE.CUT) then
		Game.fail("Couldn't cut a vine")
		return
	end
	local cut = Game.wait_for(function()
		return (Inventory.count(CONST.VINE.SHORT) or 0) > short
	end, 6000)
	if cut then
		Game.progress()
	end
end

function Handler.take_piece(item: Host.GroundItem)
	if not Handler.take(item) then
		Game.fail(`Couldn't pick up the {item.name}`)
		return
	end
	S.owned[item.id] = true
	S.room_piece = true
	S.outfit_kills = 0
	stats.pieces += 1
	Game.progress()
	Log.log(NAME, `Got the {item.name}`)
	Notify.drop(item.id, 1, true)
end

function Read.lumberjack(dead: { [number]: boolean }): Host.Npc?
	local best: Host.Npc? = nil
	for _, npc in ipairs(Npcs.find(CONST.LUMBERJACK) or {}) do
		local ashore = table.find(CONST.LUMBERJACKS_ASHORE, npc.id) ~= nil
		if ashore and not dead[npc.index] and Npcs.clickbox(npc) and Read.can_walk_to(Npcs.reach(npc)) then
			if best == nil or Npcs.distance(npc, snap.me) < Npcs.distance(best, snap.me) then
				best = npc
			end
		end
	end
	return best
end

function Handler.lumberjacks(needed: number)
	Log.log(
		NAME,
		if Read.outfit_wanted() and not S.room_piece then "Fighting for an outfit piece" else "Fighting for planks"
	)
	local dead: { [number]: boolean } = {}
	local target: Host.Npc? = nil
	local clicked_at, seen_alive = 0, false
	while Host.in_instance() and Read.refresh_snapshot(game_state()) do
		if Objects.nearest(CONST.TREE.name, snap.me) then
			return
		end
		Game.eat_if_low()
		if S.out_of_food and Read.health() <= CONST.ESCAPE_AT then
			return
		end
		local piece = Read.dropped_piece()
		if piece then
			Handler.take_piece(piece)
			target = nil
		end
		local hunting = Read.outfit_wanted() and not S.room_piece
		if hunting then
			S.last_progress_at = time()
		else
			if snap.materials >= needed then
				return
			end
			local plank = GroundItems.nearest("Plank", snap.me)
			if plank then
				Handler.take(plank)
				continue
			end
		end
		if S.finished or ChatOptions.contains_continue() then
			return
		end
		if target then
			local name, hp = NpcHealth.target()
			seen_alive = seen_alive or (name == CONST.LUMBERJACK and hp ~= nil and hp > 0)
			if seen_alive and name == CONST.LUMBERJACK and hp == 0 then
				dead[target.index] = true
				target = nil
				Game.progress()
				if hunting then
					S.outfit_kills += 1
					if S.outfit_kills >= CONST.OUTFIT_KILL_CAP then
						Log.log(NAME, `No piece from {S.outfit_kills} lumberjacks, so the outfit must be complete`)
						for _, outfit_piece in ipairs(CONST.OUTFIT) do
							S.owned[outfit_piece.id] = true
						end
					end
				end
			elseif Npcs.refresh(target) == nil then
				target = nil
			elseif Player.attacking() == nil and time() - clicked_at > 3000 then
				target = nil
			end
		end
		if target == nil then
			local next_target = Read.lumberjack(dead)
			if next_target and Npcs.interact(next_target, "Attack", false) then
				target, clicked_at, seen_alive = next_target, time(), false
			end
		end
		Game.tiny_antiban()
		sleep(Random.int(80, 160))
	end
end

function Handler.escort(town: Town, companion: Host.Npc)
	local name = Npcs.clean_name(companion.name)
	Log.log(NAME, `Escorting {name} from {town.name}`)
	if not Read.can_walk_to(Npcs.reach(companion)) then
		Walker.walk({ x = companion.x, y = companion.y }, { near = 1, plane = 0, transports = false })
	end
	if not Npcs.approach(companion, "Escort") then
		Game.fail(`Couldn't escort {name}`)
		S.avoid = companion.id
		return
	end
	local last_reply = time()
	while Host.in_instance() ~= true do
		if ChatOptions.contains_continue() then
			sleep(Random.int(150, 500))
			ChatOptions.continue_chat()
			last_reply = time()
		elseif time() - last_reply > CONST.ESCORT_REPLY_MS then
			Game.fail(`The trek with {name} didn't start`)
			S.avoid = companion.id
			return
		end
		sleep(80)
	end
	S.avoid = nil
	Game.wait_for(ChatOptions.contains_continue, 5000)
end

function Handler.claim()
	local index = CONST.REWARD_INDEX[CONFIG.reward]
	local group = CONST.REWARDS.GROUP
	if not Widgets.is_open(group, 0) then
		if
			not Inventory.interact(CONST.TOKEN, "Look-at")
			or not Game.wait_for(function()
				return Widgets.shown_child(group, CONST.REWARDS.ITEMS, index) ~= nil
			end, 3000)
		then
			Game.fail("The reward token didn't open")
			S.skip["CLAIM"] = true
			return
		end
	end
	local reward = Widgets.shown_child(group, CONST.REWARDS.ITEMS, index)
	local function claim_shown(): boolean
		local claim = Widgets.get(group, CONST.REWARDS.CLAIM)
		return claim ~= nil and not claim.hidden
	end
	local clicked = reward ~= nil
		and Interact.with({
			x1 = reward.x + 6,
			y1 = reward.y + 6,
			x2 = reward.x + reward.width - 6,
			y2 = reward.y + reward.height - 6,
		}, "Details", nil, false)
	if not clicked or not Game.wait_for(claim_shown, 3000) then
		Game.fail(`Couldn't select {CONFIG.reward}`)
		return
	end
	sleep(Random.int(150, 500))
	Widgets.click(group, CONST.REWARDS.CLAIM)
	local before = snap.tokens
	if Game.wait_for(function()
		return (Inventory.count(CONST.TOKEN) or before) < before
	end, 4000) then
		stats.rewards += 1
		Game.progress()
		Log.log(NAME, `Claimed {CONFIG.reward}`)
	else
		Game.fail(`Couldn't claim {CONFIG.reward}`)
	end
end

function Handler.bank()
	Log.log(NAME, "Going to the bank")
	local bank = snap.town and snap.town.bank
	if bank then
		Walker.walk(bank, { near = 5, plane = 0, transports = false })
	end
	if not Bankmain.open() then
		Game.fail("The bank didn't open")
		return
	end
	if not S.prepared then
		if not Handler.prepare() then
			return
		end
	elseif not Bankmain.deposit_different(Read.bank_keeps()) then
		Game.fail("The inventory wasn't deposited")
	end
	for _, piece in ipairs(CONST.OUTFIT) do
		if Bankmain.contains(piece.id) then
			S.owned[piece.id] = true
		end
	end
	local fed = Read.outfit_done() or Handler.take_food()
	Bankmain.close()
	if not fed then
		return
	end
	S.prepared = true
	if CONFIG.outfit and not Read.outfit_wanted() then
		Log.log(NAME, "The lumberjack outfit is complete")
	end
	Game.progress()
end

function Read.bank_keeps(): { string | number }
	local keep: { string | number } = { CONST.KNIFE, CONST.HAMMER, "Logs", "Plank" }
	for _, axe in ipairs(CONST.AXES) do
		table.insert(keep, axe.name)
	end
	for _, item in ipairs(Inventory.items() or {}) do
		local food = Consumables.get(item.id)
		if food and food.option == "Eat" then
			table.insert(keep, item.id)
		end
	end
	return keep
end

function Handler.prepare(): boolean
	local function deposit(): boolean
		if Inventory.count_used() == 0 then
			return true
		end
		local emptied = Bankmain.deposit_inventory() and Inventory.wait_used(0, 3000)
		if not emptied then
			Game.fail("The inventory wasn't deposited")
		end
		return emptied
	end
	if not deposit() then
		return false
	end
	local layout = CONFIG.equipment
	if layout and EquipmentLayout.matches(layout) ~= true then
		Log.log(NAME, `Putting on the {layout.name} layout`)
		if not EquipmentLayout.prepare(layout) then
			Game.block(`Couldn't put on the {layout.name} layout`)
			return false
		end
		if not Bankmain.open() then
			Game.fail("The bank didn't open")
			return false
		end
		if not deposit() then
			return false
		end
	end
	local axe = Read.best_axe_in_bank()
	if axe and not Bankmain.withdraw(axe, 1, false) then
		Game.fail(`Couldn't take the {axe} from the bank`)
		return false
	end
	return true
end

function Handler.take_food(): boolean
	local missing = CONFIG.food_count - Read.food_count()
	if missing <= 0 then
		return true
	elseif not Bankmain.contains(CONFIG.food) then
		if Read.food_count() > 0 then
			return true
		end
		Game.block(`There is no {CONFIG.food} in the bank`)
		return false
	elseif not Bankmain.withdraw(CONFIG.food, missing, false) then
		Game.fail(`Couldn't take {CONFIG.food} from the bank`)
		return false
	end
	Game.wait_for(function()
		return Read.food_count() >= CONFIG.food_count
	end, 1200)
	return true
end

function Read.quickest_town(): Town
	local towns: { Town }, tiles: { NavPoint } = {}, {}
	for _, town in ipairs(CONST.TOWNS) do
		if town.quest == nil or Quests.is_complete(town.quest) then
			table.insert(towns, town)
			table.insert(tiles, { x = town.x, y = town.y, plane = 0 })
		end
	end
	local from: NavPoint = { x = snap.me.x, y = snap.me.y, plane = snap.plane }
	local costs = Transports.costs(from, tiles)
	local best = 1
	for i = 2, #towns do
		if costs[i] < costs[best] then
			best = i
		end
	end
	return towns[best]
end

function Handler.travel()
	local town = Read.quickest_town()
	Log.log(NAME, `Travelling to {town.name}`)
	local ok, walked = pcall(function()
		return Walker.walk(town, { near = 4, plane = 0 })
	end)
	if not ok then
		Game.block(`Can't reach {town.name}: {walked}`)
	elseif not walked then
		Game.fail(`Couldn't walk to {town.name}`)
	end
end

Handler.states = {
	LOADING = function()
		sleep(100)
	end,
	LOGIN = function()
		Game.sign_in()
	end,
	TALK = function()
		sleep(Random.int(120, 450))
		ChatOptions.continue_chat()
	end,
	PICK_ROUTE = function()
		Handler.pick_route()
	end,
	ON_MAP = function()
		S.failures_in_row = 0
		sleep(Random.int(100, 250))
	end,
	ESCAPE = function()
		Handler.escape(assert(assert(plan.room).escape))
	end,
	EVADE = function()
		Handler.evade(assert(Read.pick_evade(assert(plan.room).evades)))
	end,
	CONTINUE = function()
		Log.log(NAME, "Continuing the trek")
		Handler.follow_path(assert(assert(plan.room).onward), CONST.PATH.CONTINUE)
	end,
	LUMBERJACKS = function()
		Handler.lumberjacks(Read.bridge_needs(assert(plan.room).bridge))
	end,
	CHOP = function()
		Handler.chop(assert(assert(plan.room).tree))
	end,
	REPAIR = function()
		Handler.repair(assert(assert(plan.room).bridge))
	end,
	CROSS = function()
		local room = assert(plan.room)
		Handler.cross(assert(room.bridge), assert(room.onward))
	end,
	ZOMBIE = function()
		Handler.zombie()
	end,
	WIELD_AXE = function()
		Handler.wield_axe()
	end,
	REARM = function()
		Handler.rearm()
	end,
	TAKE_PIECE = function()
		Handler.take_piece(assert(plan.piece))
	end,
	VINE = function()
		Handler.vine(assert(plan.room))
	end,
	WAIT = function()
		sleep(Random.int(200, 500))
	end,
	CLAIM = function()
		Handler.claim()
	end,
	BANK = function()
		Handler.bank()
	end,
	TRAVEL = function()
		Handler.travel()
	end,
	ESCORT = function()
		if Inventory.contains(CONST.ROTTEN) then
			Inventory.drop(CONST.ROTTEN)
		end
		if not Antiban.do_antiban() then
			Handler.escort(assert(snap.town), assert(plan.companion))
		end
	end,
}

local last_stray_at = 0
local function close_stray()
	if Read.map_open() or not Toplevel.has_interface() or time() - last_stray_at < 2000 then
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
	if Host.in_instance() and not House.inside() then
		error(`Stopped in the middle of a trek: {S.blocked or "no reason"}`, 0)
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
	S.last_progress_at, S.failures_in_row = time(), 0
	Loop.hook_antiban_timeouts()

	while not S.finished do
		Game.poll_settings()
		local state: State = Loop.get_state()
		Loop.check_timeouts()
		if S.finished then
			break
		end
		if state ~= "CLAIM" then
			close_stray()
		end
		if not CONST.NO_TABS[state] then
			Loop.restore_tabs()
		end
		Handler.states[state]()

		if not Read.map_open() then
			Antiban.do_async_tasks("outside")
		end
		sleep(Random.int(60, 140))
	end
	Loop.wrap_up()
	Log.log(NAME, "Done")
end

Loop.run()
