--!strict
local Host = require("@volcren/host")
local game_state = Host.game_state
local sleep = Host.sleep
local time = Host.time
type ClientState = Host.ClientState
type Tile = Host.Tile
type Loc = Host.Loc
type Boat = Host.Boat
type Corners = Host.Corners
type Npc = Host.Npc

local Antiban = require("@volcren/antiban")
local AntibanTasks = require("@volcren/antiban_tasks")
local Biometrics = require("@volcren/biometrics")
local CargoHold = require("@volcren/cargo_hold")
local Chat = require("@volcren/chat")
local ChatOptions = require("@volcren/chat_options")
local DebugDraw = require("@volcren/debug_draw")
local DepositBox = require("@volcren/depositbox")
local Draw = require("@volcren/draw")
local GameState = require("@volcren/game_state")
local Handoff = require("@volcren/handoff")
local Inventory = require("@volcren/inventory")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local Magic = require("@volcren/magic")
local Make = require("@volcren/make")
local Npcs = require("@volcren/npcs")
local Objects = require("@volcren/objects")
local Pets = require("@volcren/pets")
local Player = require("@volcren/player")
local Random = require("@volcren/random")
local Sailing = require("@volcren/sailing")
local SailingSidepanel = require("@volcren/sailing_sidepanel")
local SidePanels = require("@volcren/side_panels")
local Stats = require("@volcren/stats")
local StatsReport = require("@volcren/stats_report")
local Toplevel = require("@volcren/toplevel")
local Walker = require("@volcren/walker")
local Widgets = require("@volcren/widgets")
local WorldSwitcher = require("@volcren/worldswitcher")
local Wornitems = require("@volcren/wornitems")

local NAME = "Shipwreck Salvager"

type Action = "keep" | "alch" | "drop" | "open" | "basket" | "seed_box" | "hold" | "recoil" | "chisel" | "join"

type BoltGem = { uncut: string, cut: string, crafting: number, fletching: number }

type Container = { name: string, what: string, ids: { number | string } }

type WreckType = {
	key: string,
	label: string,
	level: number,
	salvage: number,
	active: number,
	lifetime_ms: number,
	spots: { SpotCentre },
}

type SpotCentre = { name: string, x: number, y: number }

type Spot = {
	name: string,
	kind: WreckType,
	area: Corners,
	ports: { Port },
}

type Port = { name: string, plank: Tile }

type Hook = { loc: Loc, row: number, x: number, y: number, fine_x: number, fine_y: number }

type Wreck = { key: string, x: number, y: number, active: boolean, footprint: Corners }

type Site = { active: boolean, changed: number, worked: number? }

type Park = { box: Corners, x: number, y: number, direction: number }

local CONST = {
	PET = 31283,
	TILE = 128,
	HOOK_RANGE = 8,
	PARK_MARGIN = 1,
	CLASSES = {
		basket = "store",
		seed_box = "store",
		hold = "store",
		drop = "drop",
		alch = "alch",
		open = "open",
		recoil = "recoil",
		chisel = "craft",
		join = "craft",
	} :: { [string]: string },
	CLASS_LEAN = 3,
	TURN_TILES = 1,
	ROOM_TILES = 3,
	TURN_TIMEOUT_MS = 8000,
	HULL_CLEARANCE = 1,
	SPOT_RADIUS = 56,
	SPOT_MARGIN = 10,
	HOP_RETRY_MS = 20000,
	HOP_SETTLE_MS = 8000,
	PORT_CHOICES = 3,
	BANK_FREE = { min = 4, max = 8 },
	STATION = "Salvaging station",
	SORT = "Sort-salvage",
	DEPLOY = "Deploy",
	GANGPLANK = "Gangplank",
	DISEMBARK = "Disembark",
	BOARD = "Board-previous",
	DEPOSIT_BOX = "Bank Deposit Box",
	BUOY = "buoy",
	DOCK_BUOY = "Dock buoy",
	DOCK = "Dock",
	HIGH_ALCH = "High Level Alchemy",
	ENCHANT = "Lvl-1 Enchant",
	OPEN = "Open",
	FILL = "Fill",
	COINS = 995,
	RECOIL = 2550,
	SUFFERING = "Ring of suffering",
	RECOIL_RING = "Ring of recoil",
	CASKET = "Casket",
	CANNONBALL = "cannonball",
	SAPPHIRE_RING = "Sapphire ring",
	REPAIR_KIT = " repair kit",
	KEY_HALVES = { "Loop half of key", "Tooth half of key" },
	CHISEL = 1755,
	CHISEL_START_MS = 3000,
	CHISEL_STALL_MS = 3600,
	CHISEL_TIMEOUT_MS = 60000,
	BOLT_GEMS = {
		{ uncut = "Uncut ruby", cut = "Ruby", crafting = 34, fletching = 63 },
		{ uncut = "Uncut diamond", cut = "Diamond", crafting = 43, fletching = 65 },
	} :: { BoltGem },
	BANK_CARGO = "Bank-cargo",
	BANK_CARGO_MS = 15000,
	CONTAINERS = {
		basket = { name = "log basket", what = "logs", ids = { 28140, 28142 } },
		seed_box = { name = "seed box", what = "seeds", ids = { 13639, 24482 } },
	} :: { [string]: Container },
	CHAT = {
		RECLAIMED = "before it is reclaimed by the sea",
		SORTED = "You sort through the",
		DISEMBARK_ANYWAY = "Disembark anyway.",
		CAPSIZED = "You cannot board your boat as it has capsized",
		YES = "Yes.",
		CARGO_BANKED = "is now in your bank",
	},
	SLOOP_HOOK_ROWS = 2,
	HOOK_STOPPED_MS = 3000,
	HOLD_REFRESH_MS = 120000,
	SORT_TIMEOUT_MS = 120000,
	SORT_STALL_MS = 5000,
	WAIT_MS = 4000,
	DISEMBARK_MS = 6000,
	POLL_MS = 150,
	ARRIVE = 2,
	NEAR_PORT = 30,
	PLANK_REACH = 10,
	SHOW = {
		LAYER = "salvage",
		UI_LAYER = "salvage_inventory",
		UP = Draw.YELLOW,
		DOWN = Draw.color(140, 140, 140),
		DOUBLE = Draw.GREEN,
		HOOK = Draw.CYAN,
		NEXT = Draw.MAGENTA,
		KEEP = Draw.color(80, 160, 255),
		ALCH = Draw.YELLOW,
		DROP = Draw.RED,
		OTHER = Draw.color(255, 160, 40),
	},
}

local function wreck_type(
	n: number,
	key: string,
	label: string,
	level: number,
	lifetime_s: number,
	spots: { SpotCentre }
): WreckType
	return {
		key = key,
		label = label,
		level = level,
		salvage = 32847 + 2 * n,
		active = 60464 + 2 * n,
		lifetime_ms = lifetime_s * 1000,
		spots = spots,
	}
end

local TYPES: { WreckType } = {
	wreck_type(0, "small", "Small", 15, 60, {
		{ name = "south-east of the Pandemonium", x = 3108, y = 2959 },
		{ name = "south-east of Land's End", x = 1586, y = 3319 },
	}),
	wreck_type(1, "fisherman", "Fisherman's", 26, 180, {
		{ name = "north-east of Witchaven", x = 2779, y = 3321 },
		{ name = "north-west of Cairn Isle", x = 2717, y = 3047 },
		{ name = "north of Port Piscarillius", x = 1888, y = 3836 },
	}),
	wreck_type(2, "barracuda", "Barracuda", 35, 180, {
		{ name = "south-west of the Pandemonium", x = 3001, y = 2907 },
		{ name = "south-west of the Ruins of Unkah", x = 3113, y = 2797 },
		{ name = "north-west of Corsair Cove", x = 2469, y = 2985 },
		{ name = "north of Anglers' Retreat", x = 2497, y = 2826 },
		{ name = "north-west of Prifddinas", x = 2144, y = 3334 },
		{ name = "south of Ynysdail", x = 2218, y = 3425 },
	}),
	wreck_type(3, "large", "Large", 53, 180, {
		{ name = "south of the Shimmering Atoll", x = 1564, y = 2657 },
		{ name = "south-east of the Crown Jewel", x = 1889, y = 2544 },
		{ name = "south-east of Rainbow's End", x = 2463, y = 2158 },
		{ name = "north of Weiss", x = 2850, y = 4019 },
		{ name = "south of the Great Conch", x = 3401, y = 2138 },
	}),
	wreck_type(4, "pirate", "Pirate", 64, 180, {
		{ name = "east of the Isle of Bones", x = 2655, y = 2548 },
		{ name = "north-west of Deepfin Point", x = 1820, y = 2848 },
		{ name = "south-east of Buccaneers' Haven", x = 2117, y = 3662 },
		{ name = "south-east of Lunar Isle", x = 2204, y = 3825 },
	}),
	wreck_type(5, "mercenary", "Mercenary", 73, 195, {
		{ name = "south of the Crown Jewel", x = 1694, y = 2406 },
		{ name = "far south of the Crown Jewel", x = 1761, y = 2214 },
		{ name = "south-west of Sunbleak Island", x = 2143, y = 2209 },
	}),
	wreck_type(6, "fremennik", "Fremennik", 80, 223, {
		{ name = "west of Brittle Isle", x = 1780, y = 4122 },
		{ name = "north-east of Lunar Isle", x = 2270, y = 4128 },
		{ name = "north of Etceteria", x = 2592, y = 4126 },
	}),
	wreck_type(7, "merchant", "Merchant", 87, 240, {
		{ name = "north-west of Laguna Aurorae", x = 1062, y = 2963 },
		{ name = "south-west of Brittle Isle", x = 1824, y = 3997 },
		{ name = "south-west of Sunbleak Island", x = 1889, y = 2144 },
	}),
}

local PORTS: { Port } = {
	{ name = "Port Sarim", plank = { x = 3051, y = 3193 } },
	{ name = "the Pandemonium", plank = { x = 3070, y = 2987 } },
	{ name = "Land's End", plank = { x = 1507, y = 3403 } },
	{ name = "Port Piscarillius", plank = { x = 1845, y = 3687 } },
	{ name = "Catherby", plank = { x = 2796, y = 3412 } },
	{ name = "Ardougne", plank = { x = 2671, y = 3265 } },
	{ name = "Port Khazard", plank = { x = 2686, y = 3162 } },
	{ name = "Civitas illa Fortis", plank = { x = 1775, y = 3142 } },
	{ name = "Corsair Cove", plank = { x = 2580, y = 2844 } },
	{ name = "the Summer Shore", plank = { x = 3174, y = 2367 } },
	{ name = "Aldarin", plank = { x = 1452, y = 2970 } },
	{ name = "the Ruins of Unkah", plank = { x = 3144, y = 2825 } },
	{ name = "the Void Knights' Outpost", plank = { x = 2651, y = 2678 } },
	{ name = "Port Roberts", plank = { x = 1861, y = 3307 } },
	{ name = "Red Rock", plank = { x = 2809, y = 2509 } },
	{ name = "Etceteria", plank = { x = 2613, y = 3840 } },
	{ name = "Deepfin Point", plank = { x = 1923, y = 2758 } },
	{ name = "Jatizso", plank = { x = 2412, y = 3780 } },
	{ name = "Neitiznot", plank = { x = 2309, y = 3782 } },
	{ name = "Prifddinas", plank = { x = 2158, y = 3324 } },
	{ name = "Piscatoris", plank = { x = 2304, y = 3689 } },
	{ name = "Lunar Isle", plank = { x = 2152, y = 3881 } },
}

local CONFIG = {
	wreck = "large",
	loot = {} :: { [string]: { [string]: string } },
	casket_loot = {} :: { [string]: string },
	stop_level = 0,
	timeouts = { idle_minutes = 15, max_failures = 6 },
}

local SPOT: Spot
local PORT: Port

local stats = { salvage = 0, alched = 0, dropped = 0, trips = 0, failures = 0 }

type RunState = {
	finished: boolean,
	blocked: string?,
	stopped: string?,
	antiban_began_at: number,
	last_progress_at: number,
	last_xp: number,
	failures_in_row: number,
	tools: { [number]: boolean },
	hold: { [number]: number },
	hold_used: number,
	hold_capacity: number,
	hold_read: boolean,
	hold_read_at: number,
	station: boolean?,
	unloading: boolean,
	filling: boolean,
	refused: { [number]: boolean },
	sites: { [string]: Site },
	settled: boolean,
	clearing: string?,
	room: { [string]: number },
	hop_at: number,
	dock: Corners?,
	port_chosen: boolean,
	bank_free: number,
	hook_busy_at: number,
	hooking: boolean,
	chat_uid: number,
	next: string?,
	counters_key: string,
}

local S: RunState = {
	finished = false,
	blocked = nil,
	stopped = nil,
	antiban_began_at = 0,
	last_progress_at = 0,
	last_xp = 0,
	failures_in_row = 0,
	tools = {},
	hold = {},
	hold_used = 0,
	hold_capacity = 0,
	hold_read = false,
	hold_read_at = 0,
	station = nil,
	unloading = false,
	filling = false,
	refused = {},
	sites = {},
	settled = false,
	room = {},
	hop_at = 0,
	dock = nil,
	port_chosen = false,
	bank_free = CONST.BANK_FREE.min,
	hook_busy_at = 0,
	hooking = false,
	chat_uid = 0,
	next = nil,
	counters_key = "",
}

local report = StatsReport.new()

local Read = {}
local Game = {}
local Show = {}
local Loop = {}

function Game.wait(check: () -> boolean, timeout_ms: number?): boolean
	return Widgets.wait_for(check, timeout_ms or CONST.WAIT_MS, CONST.POLL_MS)
end

function Game.fail(why: string): boolean
	Log.log(NAME, why)
	return false
end

function Read.where(): Tile?
	local s = game_state()
	return s.position
end

function Read.distance(a: { x: number, y: number }, b: { x: number, y: number }): number
	return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
end

function Read.inside(at: { x: number, y: number }, box: Corners): boolean
	return at.x >= box.x1 and at.x <= box.x2 and at.y >= box.y1 and at.y <= box.y2
end

function Read.boat_tile(): Tile?
	local boat = Sailing.boat()
	if boat == nil then
		return nil
	end
	local x, y = Sailing.position(boat)
	return { x = math.floor(x), y = math.floor(y) }
end

function Read.hooks(): { Hook }
	local boat = Sailing.boat()
	local found: { Hook } = {}
	if boat == nil then
		return found
	end
	for _, loc in ipairs(Host.locs() or {}) do
		if loc.view == nil and loc.name and string.find(string.lower(loc.name), "salvaging hook", 1, true) then
			local fine_x = (loc.scene_x + loc.size_x / 2) * CONST.TILE
			local fine_y = (loc.scene_y + loc.size_y / 2) * CONST.TILE
			local x, y = Sailing.to_sea(boat, fine_x, fine_y)
			table.insert(found, {
				loc = loc,
				row = 0,
				x = math.floor(x),
				y = math.floor(y),
				fine_x = fine_x,
				fine_y = fine_y,
			})
		end
	end
	table.sort(found, function(a: Hook, b: Hook): boolean
		return a.loc.scene_x < b.loc.scene_x
	end)
	for i, hook in ipairs(found) do
		hook.row = i
	end
	return found
end

function Read.station(): Loc?
	for _, loc in ipairs(Objects.find(CONST.STATION) or {}) do
		if loc.view == nil then
			return loc
		end
	end
	return nil
end

function Read.wrecks(): { Wreck }
	local found: { Wreck } = {}
	local sea_view = if Sailing.is_aboard() then Sailing.MAIN_VIEW else nil
	for _, loc in ipairs(Host.locs() or {}) do
		if loc.view == sea_view and (loc.id == SPOT.kind.active or loc.id == SPOT.kind.active + 1) then
			table.insert(found, {
				key = `{loc.x},{loc.y}`,
				x = loc.x + (loc.size_x - 1) // 2,
				y = loc.y + (loc.size_y - 1) // 2,
				active = loc.id == SPOT.kind.active,
				footprint = { x1 = loc.x, y1 = loc.y, x2 = loc.x + loc.size_x, y2 = loc.y + loc.size_y },
			})
		end
	end
	return found
end

function Read.in_reach(hook: Hook, wrecks: { Wreck }): Wreck?
	for _, wreck in ipairs(wrecks) do
		if wreck.active and Read.distance(hook, wreck) <= CONST.HOOK_RANGE then
			return wreck
		end
	end
	return nil
end

function Read.player_hook(hooks: { Hook }): Hook?
	local at = Read.where()
	if at == nil or not S.hooking then
		return nil
	end
	for _, hook in ipairs(hooks) do
		if hook.loc.x == at.x and hook.loc.y == at.y then
			return hook
		end
	end
	return nil
end

function Read.crew_on_hooks(): { [number]: number }
	local on: { [number]: number } = {}
	for slot = 1, SailingSidepanel.CREW_SLOTS do
		local position = SailingSidepanel.crew_position(slot)
		if SailingSidepanel.crewmate(slot) > 0 and (position == 10 or position == 13 or position == 14) then
			on[slot] = if position == 14 then 2 else 1
		end
	end
	return on
end

function Read.crew_count(): number
	local count = 0
	for slot = 1, SailingSidepanel.CREW_SLOTS do
		if SailingSidepanel.crewmate(slot) > 0 then
			count += 1
		end
	end
	return count
end

function Read.action(id: number, name: string?): Action?
	if id == SPOT.kind.salvage or S.tools[id] then
		return nil
	end
	local item = name or Host.item_name(id) or ""
	if item == CONST.RECOIL_RING then
		return if Read.suffering_slot() == nil and not Read.suffering_worn() then "keep" else "recoil"
	end
	local gem = Read.bolt_gem(item)
	if gem then
		return if Read.can_chisel(gem, item) then "chisel" else "keep"
	end
	local column = Read.column(item)
	if Read.joinable(item, column) then
		return "join"
	end
	if column == "alch" then
		return if Magic.can_cast(CONST.HIGH_ALCH) then "alch" else "keep"
	elseif column == "drop" then
		return "drop"
	elseif column == "use" then
		if item == CONST.CASKET then
			return "open"
		elseif item == CONST.SAPPHIRE_RING then
			return if Read.can_recoil() then "recoil" else "alch"
		elseif string.sub(item, -5) == " seed" or string.sub(item, -5) == " frag" then
			return "seed_box"
		elseif string.find(item, CONST.CANNONBALL, 1, true) or Read.is_kit(item) then
			return if S.refused[id] then "keep" else "hold"
		end
		return "basket"
	end
	return "keep"
end

function Read.column(item: string): string?
	return (CONFIG.loot[SPOT.kind.key] or {})[item] or CONFIG.casket_loot[item]
end

function Read.is_kit(item: string): boolean
	return string.sub(item, -#CONST.REPAIR_KIT) == CONST.REPAIR_KIT
end

function Read.bolt_gem(item: string): BoltGem?
	for _, gem in ipairs(CONST.BOLT_GEMS) do
		if (item == gem.uncut or item == gem.cut) and Read.column(gem.uncut) == "use" then
			return gem
		end
	end
	return nil
end

function Read.can_chisel(gem: BoltGem, item: string): boolean
	if Inventory.index_of(CONST.CHISEL) == nil or (Stats.level("Fletching") or 0) < gem.fletching then
		return false
	end
	return item == gem.cut or (Stats.level("Crafting") or 0) >= gem.crafting
end

function Read.joinable(item: string, column: string?): boolean
	if column == "drop" or column == "alch" or table.find(CONST.KEY_HALVES, item) == nil then
		return false
	end
	for _, half in ipairs(CONST.KEY_HALVES) do
		if Inventory.index_of(half) == nil then
			return false
		end
	end
	return true
end

function Read.hold_kits(): number
	local count = 0
	for id, amount in pairs(S.hold) do
		local name = Host.item_name(id) or ""
		if Read.is_kit(name) and Read.column(name) == "use" then
			count += amount
		end
	end
	return count
end

function Read.cargo_crewmate(): Npc?
	local at = Read.where() or PORT.plank
	local best: Npc?, nearest = nil, math.huge
	for _, npc in ipairs(Npcs.find() or {}) do
		local away = Read.distance(at, npc)
		if away < nearest and table.find(Npcs.options(npc.id) or {}, CONST.BANK_CARGO) then
			best, nearest = npc, away
		end
	end
	return best
end

function Read.suffering_worn(): boolean
	for _, slot in pairs(Wornitems.worn() or {}) do
		local name = Host.item_name(slot.id)
		if name and string.sub(name, 1, #CONST.SUFFERING) == CONST.SUFFERING then
			return true
		end
	end
	return false
end

function Read.suffering_slot(): number?
	for _, it in ipairs(Inventory.items() or {}) do
		if string.sub(it.name or "", 1, #CONST.SUFFERING) == CONST.SUFFERING then
			return it.slot
		end
	end
	return nil
end

function Read.can_recoil(): boolean
	return (Read.suffering_slot() ~= nil or Read.suffering_worn()) and Magic.can_cast(CONST.ENCHANT)
end

function Read.pending(): (number?, Action?)
	local groups: { [string]: { { slot: number, action: Action } } } = {}
	for _, it in ipairs(Inventory.items() or {}) do
		local action = Read.action(it.id, it.name)
		local container = if action then CONST.CONTAINERS[action :: string] else nil
		local usable = container == nil or not S.refused[it.id] and Inventory.contains_any(container.ids)
		if action and action ~= "keep" and usable then
			local class = CONST.CLASSES[action]
			groups[class] = groups[class] or {}
			table.insert(groups[class], { slot = it.slot, action = action })
		end
	end
	if S.clearing == nil or groups[S.clearing] == nil then
		S.clearing = Read.pick_class(groups)
	end
	local group = if S.clearing then groups[S.clearing] else nil
	if group == nil then
		return nil, nil
	end
	table.sort(group, function(a: { slot: number, action: Action }, b: { slot: number, action: Action }): boolean
		if a.action ~= b.action then
			return (a.action :: string) < (b.action :: string)
		end
		return a.slot < b.slot
	end)
	return group[1].slot, group[1].action
end

function Read.pick_class(groups: { [string]: any }): string?
	local seed = Biometrics.hash_string(Biometrics.seed() or NAME)
	local weights: { { class: string, weight: number } } = {}
	local total = 0
	for class in pairs(groups) do
		local weight = 1 + CONST.CLASS_LEAN * (Biometrics.murmur2a(class, seed) % 256) / 255
		table.insert(weights, { class = class, weight = weight })
		total += weight
	end
	local roll = Random.float(0, total)
	for _, w in ipairs(weights) do
		roll -= w.weight
		if roll <= 0 then
			return w.class
		end
	end
	return if #weights > 0 then weights[#weights].class else nil
end

function Read.keepers(): { number }
	local ids: { number } = {}
	local seen: { [number]: boolean } = {}
	for _, it in ipairs(Inventory.items() or {}) do
		if not seen[it.id] and Read.action(it.id, it.name) ~= nil then
			seen[it.id] = true
			table.insert(ids, it.id)
		end
	end
	return ids
end

function Read.salvage(): number
	return Inventory.count(SPOT.kind.salvage) or 0
end

function Read.hold_salvage(): number
	return S.hold[SPOT.kind.salvage] or 0
end

function Read.free(): number
	return Inventory.free_slots() or 0
end

function Game.watch_chat()
	for _, m in ipairs(Chat.new_messages(S.chat_uid) or {}) do
		S.chat_uid = math.max(S.chat_uid, m.uid)
		if string.find(m.text, CONST.CHAT.RECLAIMED, 1, true) then
			S.hooking = false
		end
	end
end

function Read.dock_area(): Corners
	if S.dock then
		return S.dock
	end
	local p, reach = PORT.plank, CONST.NEAR_PORT
	local dock = { x1 = p.x, y1 = p.y, x2 = p.x, y2 = p.y }
	local around = { x1 = p.x - reach, y1 = p.y - reach, x2 = p.x + reach, y2 = p.y + reach }
	for _, loc in ipairs(Host.cache_locs(around, { names = { CONST.BUOY } }) or {}) do
		if loc.name == CONST.DOCK_BUOY or table.find(loc.actions, CONST.DOCK) ~= nil then
			dock.x1, dock.y1 = math.min(dock.x1, loc.x), math.min(dock.y1, loc.y)
			dock.x2 = math.max(dock.x2, loc.x + loc.size_x - 1)
			dock.y2 = math.max(dock.y2, loc.y + loc.size_y - 1)
		end
	end
	S.dock = dock
	return dock
end

function Read.gangplank(action: string, view: number?): Loc?
	local at = Read.where() or PORT.plank
	local best: Loc?, nearest = nil, math.huge
	for _, loc in ipairs(Objects.find(CONST.GANGPLANK) or {}) do
		local shown = Host.loc_shown({ loc.id })
		local actions = shown and shown[1] and shown[1].actions or {}
		local away = Read.distance(at, loc)
		if loc.view == view and table.find(actions, action) and away < nearest then
			best, nearest = loc, away
		end
	end
	return best
end

function Read.near_port(): boolean
	local at = if Sailing.is_aboard() then Read.boat_tile() else Read.where()
	return at ~= nil and Read.distance(at, PORT.plank) <= CONST.NEAR_PORT
end

function Read.port_at(at: Tile): Port?
	for _, port in ipairs(PORTS) do
		if Read.distance(at, port.plank) <= CONST.NEAR_PORT then
			return port
		end
	end
	return nil
end

function Read.roll_bank_free(): number
	local range = CONST.BANK_FREE
	local mode = range.min + (range.max - range.min) * Biometrics.get_biometric(Biometrics.BANK_CONSUME) / 255
	return Biometrics.random_mode_integer(mode, range.min, range.max)
end

function Read.wreck_type(): WreckType
	for _, kind in ipairs(TYPES) do
		if kind.key == CONFIG.wreck then
			return kind
		end
	end
	return TYPES[1]
end

function Read.span(a: { x: number, y: number }, b: { x: number, y: number }): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

function Read.spot(kind: WreckType, from: Tile): Spot
	local best: SpotCentre = kind.spots[1]
	for _, centre in ipairs(kind.spots) do
		if Read.span(centre, from) < Read.span(best, from) then
			best = centre
		end
	end
	local r, margin = CONST.SPOT_RADIUS, CONST.SPOT_MARGIN
	local around = { x1 = best.x - r, y1 = best.y - r, x2 = best.x + r, y2 = best.y + r }
	local box = { x1 = best.x, y1 = best.y, x2 = best.x, y2 = best.y }
	for _, loc in ipairs(Host.cache_locs(around, { ids = { kind.active, kind.active + 1 } }) or {}) do
		box.x1, box.y1 = math.min(box.x1, loc.x), math.min(box.y1, loc.y)
		box.x2 = math.max(box.x2, loc.x + loc.size_x - 1)
		box.y2 = math.max(box.y2, loc.y + loc.size_y - 1)
	end
	local ports = table.clone(PORTS)
	table.sort(ports, function(a: Port, b: Port): boolean
		return Read.span(a.plank, best) < Read.span(b.plank, best)
	end)
	return {
		name = `the {string.lower(kind.label)} shipwrecks {best.name}`,
		kind = kind,
		area = { x1 = box.x1 - margin, y1 = box.y1 - margin, x2 = box.x2 + margin, y2 = box.y2 + margin },
		ports = { table.unpack(ports, 1, CONST.PORT_CHOICES) },
	}
end

function Read.route_length(to: Tile): number?
	local from = Read.boat_tile()
	local legs = if from then Sailing.route(to) else nil
	if from == nil or legs == nil then
		return nil
	end
	local length, at = 0, from
	for _, leg in ipairs(legs) do
		length += Read.span(at, leg)
		at = leg
	end
	return length
end

function Read.at_spot(): boolean
	local at = Read.boat_tile()
	return at ~= nil and Read.inside(at, SPOT.area)
end

function Read.hull_corners(boat: Boat): { { x: number, y: number } }
	local hull = boat.hull
	local cx, cy = boat.centre_x + hull.x, boat.centre_y + hull.y
	local hw, hl = hull.width / 2, hull.length / 2
	local corners: { { x: number, y: number } } = {}
	for _, corner in ipairs({ { -hw, -hl }, { hw, -hl }, { hw, hl }, { -hw, hl } }) do
		local x, y = Sailing.to_sea(boat, cx + corner[1], cy + corner[2])
		table.insert(corners, { x = x, y = y })
	end
	return corners
end

function Read.hull_hits(corners: { { x: number, y: number } }, rect: Corners): boolean
	local margin = CONST.HULL_CLEARANCE
	local x1, y1, x2, y2 = rect.x1 - margin, rect.y1 - margin, rect.x2 + margin, rect.y2 + margin
	local axes = {
		{ x = 1, y = 0 },
		{ x = 0, y = 1 },
		{ x = corners[2].x - corners[1].x, y = corners[2].y - corners[1].y },
		{ x = corners[4].x - corners[1].x, y = corners[4].y - corners[1].y },
	}
	local box = { { x = x1, y = y1 }, { x = x2, y = y1 }, { x = x2, y = y2 }, { x = x1, y = y2 } }
	for _, axis in ipairs(axes) do
		local hull_min, hull_max, box_min, box_max = math.huge, -math.huge, math.huge, -math.huge
		for _, c in ipairs(corners) do
			local d = c.x * axis.x + c.y * axis.y
			hull_min, hull_max = math.min(hull_min, d), math.max(hull_max, d)
		end
		for _, c in ipairs(box) do
			local d = c.x * axis.x + c.y * axis.y
			box_min, box_max = math.min(box_min, d), math.max(box_max, d)
		end
		if hull_max <= box_min or box_max <= hull_min then
			return false
		end
	end
	return true
end

function Read.search_area(wrecks: { Wreck }, pad: number): Corners?
	local area: Corners? = nil
	for _, wreck in ipairs(wrecks) do
		if wreck.active then
			local a = area or { x1 = wreck.x, y1 = wreck.y, x2 = wreck.x, y2 = wreck.y }
			a.x1, a.y1 = math.min(a.x1, wreck.x - pad), math.min(a.y1, wreck.y - pad)
			a.x2, a.y2 = math.max(a.x2, wreck.x + pad), math.max(a.y2, wreck.y + pad)
			area = a
		end
	end
	return area
end

function Read.room(tile: Tile): number
	local key = `{tile.x},{tile.y}`
	local known = S.room[key]
	if known == nil then
		known = Host.sea_room(tile) or 0
		S.room[key] = known
	end
	return known
end

function Read.park(wrecks: { Wreck }, boat: Boat, hooks: { Hook }): Park?
	if #hooks == 0 then
		return nil
	end
	local x, y = Sailing.position(boat)
	local from = { x = math.floor(x), y = math.floor(y) }
	local r = CONST.HOOK_RANGE - CONST.PARK_MARGIN
	local spread = r + math.ceil(boat.hull.length / CONST.TILE / 2) + 1
	local seen: { [string]: boolean } = {}
	local best: Park? = nil
	local best_cost = math.huge
	local step = Sailing.HEADINGS // Sailing.DIRECTIONS
	local reach = math.ceil(boat.hull.length / CONST.TILE / 2) + CONST.HULL_CLEARANCE + 1
	local swing = math.ceil(boat.hull.length / CONST.TILE / 2 + math.abs(boat.hull.y) / CONST.TILE) + 1
	local obstacles: { Corners } = {}
	for _, wreck in ipairs(wrecks) do
		table.insert(obstacles, wreck.footprint)
	end
	local area = Read.search_area(wrecks, spread + reach)
	if area then
		for tx = area.x1, area.x2 do
			for ty = area.y1, area.y2 do
				if Read.room({ x = tx, y = ty }) == 0 then
					table.insert(obstacles, { x1 = tx, y1 = ty, x2 = tx + 1, y2 = ty + 1 })
				end
			end
		end
	end
	local function clearance(tile: Tile): (number) -> boolean
		local near: { Corners } = {}
		for _, o in ipairs(obstacles) do
			if
				o.x2 >= tile.x - reach
				and o.x1 <= tile.x + reach
				and o.y2 >= tile.y - reach
				and o.y1 <= tile.y + reach
			then
				table.insert(near, o)
			end
		end
		local placed = table.clone(boat)
		placed.x, placed.y = tile.x, tile.y
		local clear: { [number]: boolean } = {}
		return function(direction: number): boolean
			if clear[direction] == nil then
				placed.heading = direction * step
				local corners = Read.hull_corners(placed)
				clear[direction] = true
				for _, o in ipairs(near) do
					if Read.hull_hits(corners, o) then
						clear[direction] = false
						break
					end
				end
			end
			return clear[direction]
		end
	end
	local function turn_steps(from_direction: number, to_direction: number): number
		local turn = (to_direction - from_direction) % Sailing.DIRECTIONS
		return if turn > Sailing.DIRECTIONS // 2 then turn - Sailing.DIRECTIONS else turn
	end
	local function swings(clear: (number) -> boolean, from_direction: number, turn: number): boolean
		local sign = if turn < 0 then -1 else 1
		for i = 1, math.abs(turn) do
			if not clear((from_direction + i * sign) % Sailing.DIRECTIONS) then
				return false
			end
		end
		return true
	end
	local facing = Sailing.direction(boat.heading)
	local start_clear = clearance(from)
	local short = 2 * boat.hull.length / CONST.TILE
	local function try(tile: Tile)
		local hull_clear = clearance(tile)
		local m = CONST.PARK_MARGIN
		local box = { x1 = tile.x - m, y1 = tile.y - m, x2 = tile.x + m, y2 = tile.y + m }
		local arrival = facing
		if not Read.inside(from, box) then
			arrival = Sailing.direction(Sailing.heading_to(tile.x - from.x, tile.y - from.y))
			if Read.distance(from, tile) < short and not swings(start_clear, facing, turn_steps(facing, arrival)) then
				return
			end
		end
		if not hull_clear(arrival) then
			return
		end
		local placed = table.clone(boat)
		placed.x, placed.y = tile.x, tile.y
		local base = Read.distance(from, tile) + math.max(0, swing - Read.room(tile)) * CONST.ROOM_TILES
		for direction = 0, Sailing.DIRECTIONS - 1 do
			local turn = turn_steps(arrival, direction)
			local cost = base + math.abs(turn) * CONST.TURN_TILES
			if cost < best_cost then
				placed.heading = direction * step
				local at: { Tile } = {}
				for i, hook in ipairs(hooks) do
					local hx, hy = Sailing.to_sea(placed, hook.fine_x, hook.fine_y)
					at[i] = { x = math.floor(hx), y = math.floor(hy) }
				end
				if Read.shared_wrecks(at, wrecks, r) >= 2 and swings(hull_clear, arrival, turn) then
					best, best_cost = { box = box, x = tile.x, y = tile.y, direction = direction }, cost
				end
			end
		end
	end
	for _, wreck in ipairs(wrecks) do
		if wreck.active then
			for tx = wreck.x - spread, wreck.x + spread do
				for ty = wreck.y - spread, wreck.y + spread do
					local key = `{tx},{ty}`
					if not seen[key] then
						seen[key] = true
						try({ x = tx, y = ty })
					end
				end
			end
		end
	end
	return best
end

function Read.reaches_pair(boat: Boat, hooks: { Hook }, wrecks: { Wreck }, range: number): boolean
	local tiles: { Tile } = {}
	for i, hook in ipairs(hooks) do
		local x, y = Sailing.to_sea(boat, hook.fine_x, hook.fine_y)
		tiles[i] = { x = math.floor(x), y = math.floor(y) }
	end
	return #tiles > 0 and Read.shared_wrecks(tiles, wrecks, range) >= 2
end

function Read.hook_tiles(hooks: { Hook }): { Tile }
	local tiles: { Tile } = {}
	for i, hook in ipairs(hooks) do
		tiles[i] = { x = hook.x, y = hook.y }
	end
	return tiles
end

function Read.shared_wrecks(points: { Tile }, wrecks: { Wreck }, range: number): number
	local shared = 0
	for _, wreck in ipairs(wrecks) do
		local all = wreck.active
		for _, point in ipairs(points) do
			all = all and Read.distance(point, wreck) <= range
		end
		if all then
			shared += 1
		end
	end
	return shared
end

function Game.track_sites(wrecks: { Wreck }, hooks: { Hook })
	local now = time()
	for _, wreck in ipairs(wrecks) do
		local site = S.sites[wreck.key]
		if site == nil or site.active ~= wreck.active then
			S.sites[wreck.key] = { active = wreck.active, changed = now, worked = nil }
			site = S.sites[wreck.key]
		end
		if site.active and site.worked == nil then
			for _, hook in ipairs(hooks) do
				if Read.distance(hook, wreck) <= CONST.HOOK_RANGE then
					site.worked = now
				end
			end
		end
	end
end

function Show.reach_tiles(x: number, y: number, r: number): { Tile }
	local tiles: { Tile } = {}
	for tx = x - r, x + r do
		for ty = y - r, y + r do
			table.insert(tiles, { x = tx, y = ty })
		end
	end
	return tiles
end

function Show.box_tiles(box: Corners): { Tile }
	local tiles: { Tile } = {}
	for tx = box.x1, box.x2 do
		for ty = box.y1, box.y2 do
			table.insert(tiles, { x = tx, y = ty })
		end
	end
	return tiles
end

function Show.wreck_label(wreck: Wreck): string
	local site = S.sites[wreck.key]
	local now = time()
	if not wreck.active then
		return if site then `sunk {math.floor((now - site.changed) / 1000)}s` else "sunk"
	end
	if site and site.worked then
		local left = math.max(0, (site.worked + SPOT.kind.lifetime_ms - now) // 1000)
		return `up, sinks in <{left}s`
	end
	return "up"
end

function Show.next_loc(hooks: { Hook }): Loc?
	if S.next == "station" then
		return Read.station()
	elseif S.next == "hold" then
		return CargoHold.find()
	elseif S.next == "hook" then
		local hook = hooks[#hooks]
		return hook and hook.loc
	end
	return nil
end

function Show.paint()
	if not Sailing.is_aboard() then
		return
	end
	local wrecks = Read.wrecks()
	local hooks = Read.hooks()
	for _, wreck in ipairs(wrecks) do
		local color = if wreck.active then CONST.SHOW.UP else CONST.SHOW.DOWN
		DebugDraw.outline(Show.reach_tiles(wreck.x, wreck.y, CONST.HOOK_RANGE), color, 1)
		DebugDraw.label({ x = wreck.x, y = wreck.y }, Show.wreck_label(wreck), color, true)
	end
	for i, a in ipairs(wrecks) do
		for j = i + 1, #wrecks do
			local b = wrecks[j]
			local r = CONST.HOOK_RANGE
			local box = {
				x1 = math.max(a.x, b.x) - r,
				y1 = math.max(a.y, b.y) - r,
				x2 = math.min(a.x, b.x) + r,
				y2 = math.min(a.y, b.y) + r,
			}
			if box.x1 <= box.x2 and box.y1 <= box.y2 then
				DebugDraw.outline(Show.box_tiles(box), CONST.SHOW.DOUBLE, 2)
			end
		end
	end
	local crew = Read.crew_on_hooks()
	local me = Read.player_hook(hooks)
	for _, hook in ipairs(hooks) do
		local who = "empty"
		if me and me.row == hook.row then
			who = "you"
		else
			for _, row in pairs(crew) do
				if row == hook.row then
					who = "crew"
				end
			end
		end
		local tile = { x = hook.x, y = hook.y }
		local reach = Read.shared_wrecks({ tile }, wrecks, CONST.HOOK_RANGE)
		DebugDraw.label(tile, `Hook {hook.row}:\n{who}\nreaches {reach} up`, CONST.SHOW.HOOK)
	end
	local next = Show.next_loc(hooks)
	if next then
		DebugDraw.loc(next, nil, CONST.SHOW.NEXT)
	end
	local panel = Host.widget(Inventory.GROUP, 0)
	if panel then
		local hold = if S.hold_read
			then `hold {S.hold_used}/{S.hold_capacity}, salvage {Read.hold_salvage()}`
			else "hold unread"
		local tab = SidePanels.button(SidePanels.INVENTORY)
		local top = if tab then math.min(panel.y, tab.y) else panel.y
		DebugDraw.screen_label({ x = panel.x, y = top - 6 }, `{hold}\nnext: {S.next or "-"}`, CONST.SHOW.NEXT, true)
	end
end

function Show.paint_inventory()
	local colors: { [Action]: Draw.Color } = {
		keep = CONST.SHOW.KEEP,
		alch = CONST.SHOW.ALCH,
		drop = CONST.SHOW.DROP,
		open = CONST.SHOW.OTHER,
		basket = CONST.SHOW.OTHER,
		seed_box = CONST.SHOW.OTHER,
		hold = CONST.SHOW.OTHER,
		recoil = CONST.SHOW.OTHER,
	}
	local slots: { number } = {}
	local actions: { [number]: Action } = {}
	for _, it in ipairs(Inventory.items() or {}) do
		local action = Read.action(it.id, it.name)
		if action then
			table.insert(slots, it.slot)
			actions[it.slot] = action
		end
	end
	for slot, box in pairs(Inventory.boxes(slots) or {}) do
		Draw.box(box, colors[actions[slot]], "ui")
	end
end

function Show.start()
	DebugDraw.set(CONST.SHOW.LAYER, Show.paint)
	DebugDraw.set(CONST.SHOW.UI_LAYER, Show.paint_inventory, "ui")
end

function Show.render(next: string?)
	S.next = next
	if DebugDraw.on() then
		DebugDraw.render()
	end
end

function Game.close_interfaces()
	if Toplevel.has_interface() then
		Toplevel.escape_clear()
	end
end

function Game.read_hold(): boolean
	if not CargoHold.open() then
		if not Sailing.is_under_way() or not (Sailing.stop() and CargoHold.open()) then
			return Game.fail("Couldn't open the cargo hold")
		end
	end
	local items: { [number]: number } = {}
	for _, w in ipairs(Host.widget_children(CargoHold.GROUP, CargoHold.ITEMS) or {}) do
		if not w.hidden and w.item_id > 0 then
			items[w.item_id] = (items[w.item_id] or 0) + math.max(1, w.item_quantity)
		end
	end
	S.hold = items
	S.hold_used = CargoHold.used() or 0
	S.hold_capacity = CargoHold.capacity() or 0
	S.hold_read, S.hold_read_at = true, time()
	return true
end

function Game.withdraw_salvage(): boolean
	S.hooking = false
	if not Game.read_hold() then
		return false
	end
	local amount = math.min(Read.hold_salvage(), Read.free())
	local ok = amount > 0 and CargoHold.withdraw(SPOT.kind.salvage, amount)
	Game.read_hold()
	CargoHold.close()
	if ok then
		Log.log(NAME, `Took {amount} salvage from the hold`)
	end
	return ok
end

function Game.sort(): boolean
	S.hooking = false
	Show.render("station")
	local station = Read.station()
	if station == nil then
		return Game.fail("Couldn't find the salvaging station")
	end
	local before = Read.salvage()
	local since = (Chat.last_message() or { uid = 0 }).uid
	if not Objects.interact(station, CONST.SORT) then
		return Game.fail("Couldn't click the salvaging station")
	end
	local started = Game.wait(function(): boolean
		return Read.salvage() < before
	end, 6000)
	if not started then
		return Game.fail("Sorting didn't start")
	end
	local left, changed = Read.salvage(), time()
	Game.wait(function(): boolean
		local now = Read.salvage()
		if now ~= left then
			left, changed = now, time()
		end
		return now == 0 or time() - changed > CONST.SORT_STALL_MS
	end, CONST.SORT_TIMEOUT_MS)
	local sorted = before - Read.salvage()
	stats.salvage += sorted
	for _, m in ipairs(Chat.new_messages(since) or {}) do
		if string.find(m.text, CONST.CHAT.SORTED, 1, true) then
			Log.log(NAME, Chat.clean(m.text))
		end
	end
	return sorted > 0
end

function Game.drop_salvage(): boolean
	S.hooking = false
	Show.render(nil)
	local before = Read.salvage()
	Inventory.shift_drop(SPOT.kind.salvage)
	local dropped = before - Read.salvage()
	stats.salvage += dropped
	return dropped > 0 or Game.fail("Couldn't drop the salvage")
end

function Game.clear_salvage(): boolean
	if S.station == nil then
		S.station = Read.station() ~= nil
		if not S.station then
			Log.log(NAME, "The boat has no salvaging station; dropping the salvage")
		end
	end
	return if S.station then Game.sort() else Game.drop_salvage()
end

function Game.alch(slot: number, id: number): boolean
	local before = Inventory.count(id) or 0
	if not Magic.can_cast(CONST.HIGH_ALCH) then
		return false
	end
	if Magic.cast(CONST.HIGH_ALCH) and Inventory.click_slot(slot) and Inventory.wait_count(id, before - 1, 3000) then
		stats.alched += 1
		sleep(Random.int(1200, 1900))
		return true
	end
	return Game.fail(`Couldn't alch {Host.item_name(id)}`)
end

function Game.make_room(): boolean
	if Read.free() > 0 then
		return true
	end
	for _, it in ipairs(Inventory.items() or {}) do
		if Read.action(it.id, it.name) == "drop" then
			return Inventory.shift_drop(it.id) and Read.free() > 0
		end
	end
	return false
end

function Game.recoil(slot: number, id: number): boolean
	if id ~= CONST.RECOIL then
		local before = Inventory.count(id) or 0
		if Magic.cast(CONST.ENCHANT) and Inventory.click_slot(slot) and Inventory.wait_count(id, before - 1, 3000) then
			sleep(Random.int(900, 1500))
			return true
		end
		return Game.fail(`Couldn't enchant {Host.item_name(id)}`)
	end
	local worn = Read.suffering_worn()
	if worn and Read.suffering_slot() == nil then
		if not Game.make_room() then
			S.blocked, S.finished = "no room to take off the ring of suffering to charge it", true
			return Game.fail("No free slot or junk to drop to take off the ring of suffering")
		end
		if
			not Wornitems.remove("ring")
			or not Game.wait(function(): boolean
				return Read.suffering_slot() ~= nil
			end)
		then
			return Game.fail("Couldn't take off the ring of suffering")
		end
	end
	local ring = Read.suffering_slot()
	if ring == nil then
		return Game.fail("No ring of suffering to charge")
	end
	local before = Inventory.count(CONST.RECOIL) or 0
	local charged = Inventory.combine_slots(slot, ring) and Inventory.wait_count(CONST.RECOIL, before - 1, 3000)
	if worn then
		local again = Read.suffering_slot()
		if again then
			Inventory.interact_slot(again, "Wear")
			Game.wait(Read.suffering_worn)
		end
	end
	return charged or Game.fail("Couldn't charge the ring of suffering")
end

function Game.fill(kind: string, id: number): boolean
	local container = CONST.CONTAINERS[kind]
	local before = Inventory.count(id) or 0
	local slot = Inventory.index_of(container.ids)
	if slot == nil then
		return false
	end
	if Inventory.interact_slot(slot, CONST.FILL) and Inventory.wait_count(id, 0, 2400) then
		return true
	end
	if (Inventory.count(id) or 0) >= before then
		Log.log(NAME, `The {container.name} takes no more {Host.item_name(id) or container.what}; banking it`)
		S.refused[id] = true
	end
	return true
end

function Game.chisel(slot: number, id: number): boolean
	local name = Host.item_name(id) or tostring(id)
	local chisel = Inventory.index_of(CONST.CHISEL)
	local before = Inventory.count(id) or 0
	if chisel == nil or not Inventory.combine_slots(chisel, slot) then
		return Game.fail(`Couldn't use the chisel on the {name}`)
	end
	local started = Game.wait(function(): boolean
		return Make.is_open() or (Inventory.count(id) or 0) < before
	end, CONST.CHISEL_START_MS)
	if Make.is_open() then
		local options = Make.options() or {}
		if #options == 0 or not Make.make(options[1].name, "All") then
			return Game.fail(`Couldn't pick the {name} in the make menu`)
		end
	elseif not started then
		return Game.fail(`Chiselling the {name} didn't start`)
	end
	local left, changed = Inventory.count(id) or 0, time()
	Game.wait(function(): boolean
		local now = Inventory.count(id) or 0
		if now ~= left then
			left, changed = now, time()
		end
		return now == 0 or time() - changed > CONST.CHISEL_STALL_MS
	end, CONST.CHISEL_TIMEOUT_MS)
	return (Inventory.count(id) or 0) < before or Game.fail(`Couldn't chisel the {name}`)
end

function Game.process(slot: number, action: Action): boolean
	S.hooking = false
	local items = Inventory.items() or {}
	local id = 0
	for _, it in ipairs(items) do
		if it.slot == slot then
			id = it.id
		end
	end
	local name = Host.item_name(id) or tostring(id)
	if action == "drop" then
		local ids: { number | string } = {}
		for _, it in ipairs(items) do
			if Read.action(it.id, it.name) == "drop" and not table.find(ids, it.id) then
				table.insert(ids, it.id)
			end
		end
		local ok = Inventory.shift_drop(ids)
		if ok then
			stats.dropped += #ids
		end
		return ok or Game.fail(`Couldn't drop {name}`)
	elseif action == "alch" then
		return Game.alch(slot, id)
	elseif action == "open" then
		local before = Inventory.count(id) or 0
		return (Inventory.interact_slot(slot, CONST.OPEN) and Inventory.wait_count(id, before - 1, 3000))
			or Game.fail(`Couldn't open {name}`)
	elseif action == "basket" or action == "seed_box" then
		return Game.fill(action, id)
	elseif action == "hold" then
		local stored = CargoHold.deposit(id)
		CargoHold.close()
		if not stored then
			Log.log(NAME, `The cargo hold takes no more {name}; banking it`)
			S.refused[id] = true
		end
		return true
	elseif action == "recoil" then
		return Game.recoil(slot, id)
	elseif action == "chisel" then
		return Game.chisel(slot, id)
	elseif action == "join" then
		local before = Inventory.count(id) or 0
		return (
			Inventory.combine(CONST.KEY_HALVES[1], CONST.KEY_HALVES[2]) and Inventory.wait_count(id, before - 1, 3000)
		) or Game.fail("Couldn't join the key halves")
	end
	return true
end

function Game.man_hooks(hooks: { Hook }, player_row: number?): boolean
	for _, hook in ipairs(hooks) do
		if hook.row ~= player_row then
			local busy: { [number]: boolean } = {}
			local manned, working = false, 0
			for slot, row in pairs(Read.crew_on_hooks()) do
				busy[slot], working = true, working + 1
				manned = manned or row == hook.row
			end
			if not manned and working < Read.crew_count() then
				Log.log(NAME, `Putting a crewmate on hook {hook.row}`)
				if not SailingSidepanel.assign(SailingSidepanel.HOOK_ICON, hook.row, busy) then
					return Game.fail(`Couldn't assign a crewmate to hook {hook.row}`)
				end
				Game.wait(function(): boolean
					for _, row in pairs(Read.crew_on_hooks()) do
						if row == hook.row then
							return true
						end
					end
					return false
				end)
			end
		end
	end
	return true
end

function Game.deploy(hook: Hook): boolean
	Show.render("hook")
	if not Objects.interact(hook.loc, CONST.DEPLOY) then
		return Game.fail(`Couldn't deploy hook {hook.row}`)
	end
	S.hooking = true
	local at = Game.wait(function(): boolean
		return Read.player_hook(Read.hooks()) ~= nil
	end, 6000)
	S.hooking = at
	if at then
		S.hook_busy_at = time()
		Log.log(NAME, `Hooking at hook {hook.row}`)
	end
	return at
end

function Game.hop(): boolean
	if time() < S.hop_at then
		sleep(Random.int(1000, 2000))
		return true
	end
	Show.render("helm")
	Log.log(NAME, "No wrecks to work here; hopping worlds")
	if not Sailing.navigate() then
		Log.log(NAME, "Couldn't take the helm to hop; trying again in a bit")
		S.hop_at = time() + CONST.HOP_RETRY_MS
		return true
	end
	local worlds: { number } = {}
	if WorldSwitcher.open(true) then
		for _, row in ipairs(WorldSwitcher.rows() or {}) do
			if row.members and row.available and (row.activity == nil or row.activity == "-") then
				table.insert(worlds, row.world)
			end
		end
	end
	if WorldSwitcher.random(worlds) then
		S.sites, S.hooking, S.settled = {}, false, false
		S.hop_at = time() + CONST.HOP_SETTLE_MS
		return true
	end
	Log.log(NAME, "Couldn't hop; trying again in a bit")
	S.hop_at = time() + CONST.HOP_RETRY_MS
	return true
end

function Game.park(wrecks: { Wreck }): boolean
	local boat = Sailing.boat()
	if boat == nil then
		return false
	end
	local hooks = Read.hooks()
	local park = Read.park(wrecks, boat, hooks)
	if park == nil then
		Log.log(NAME, "No wreck is up here; waiting for one to rise")
		sleep(Random.int(3000, 6000))
		return true
	end
	Show.render("helm")
	Log.log(NAME, `Moving to a wreck spot at {park.x},{park.y}`)
	local sailed, blocked = Sailing.sail_to({ x = park.x, y = park.y }, {
		within = park.box,
		arrive = 0,
		done = function(at: Boat): boolean
			return Read.reaches_pair(at, hooks, wrecks, CONST.HOOK_RANGE - CONST.PARK_MARGIN)
		end,
	})
	if blocked then
		S.blocked, S.finished = `can't reach the wrecks: {blocked}`, true
	end
	if not sailed then
		return false
	end
	local now = Sailing.boat()
	if now and Read.reaches_pair(now, hooks, wrecks, CONST.HOOK_RANGE) then
		return true
	end
	local at = Read.boat_tile()
	if at and not Read.inside(at, park.box) then
		return true
	end
	return Game.face(park.direction)
end

function Game.face(direction: number): boolean
	local boat = Sailing.boat()
	if boat == nil or Sailing.direction(boat.heading) == direction then
		return true
	end
	Log.log(NAME, `Turning in place to face direction {direction}`)
	if not Sailing.set_heading(direction) then
		return false
	end
	return Game.wait(function(): boolean
		local now = Sailing.boat()
		return now ~= nil and Sailing.direction(now.heading) == direction
	end, CONST.TURN_TIMEOUT_MS)
end

function Game.sail_to_spot(): boolean
	S.settled = false
	Show.render("helm")
	Log.log(NAME, `Sailing to {SPOT.name}`)
	local wrecks = Read.wrecks()
	local boat = Sailing.boat()
	local park = if boat then Read.park(wrecks, boat, Read.hooks()) else nil
	local target = if park
		then { x = park.x, y = park.y }
		else {
			x = (SPOT.area.x1 + SPOT.area.x2) // 2,
			y = (SPOT.area.y1 + SPOT.area.y2) // 2,
		}
	local sailed, blocked = Sailing.sail_to(target, { within = if park then park.box else SPOT.area, stop = false })
	if blocked then
		S.blocked, S.finished = `can't reach {SPOT.name}: {blocked}`, true
	end
	if not sailed then
		return false
	end
	wrecks = Read.wrecks()
	boat = Sailing.boat()
	if boat and Read.park(wrecks, boat, Read.hooks()) then
		return Game.park(wrecks)
	end
	return Sailing.stop()
end

function Game.board(): boolean
	if Sailing.is_aboard() then
		return true
	end
	Game.close_interfaces()
	local plank = Read.gangplank(CONST.BOARD, nil)
	if plank == nil then
		Walker.walk(PORT.plank)
		plank = Read.gangplank(CONST.BOARD, nil)
	end
	if plank == nil then
		return Game.fail("No gangplank to board from")
	end
	local since = (Chat.last_message() or { uid = 0 }).uid
	if Objects.interact(plank, CONST.BOARD) and Game.wait(Sailing.is_aboard, CONST.DISEMBARK_MS) then
		Player.wait_idle(CONST.DISEMBARK_MS)
		return true
	end
	for _, m in ipairs(Chat.new_messages(since) or {}) do
		if string.find(m.text, CONST.CHAT.CAPSIZED, 1, true) then
			S.blocked, S.finished = "the boat has capsized; a shipwright has to recover it", true
			return false
		end
	end
	return Game.fail("Couldn't board the boat")
end

function Game.disembark(): boolean
	if not Sailing.is_aboard() then
		return true
	end
	Game.close_interfaces()
	local plank = Read.gangplank(CONST.DISEMBARK, Sailing.MAIN_VIEW)
	if plank == nil then
		return Game.fail("No gangplank to disembark at")
	end
	if not Objects.interact(plank, CONST.DISEMBARK, false) then
		return Game.fail("Couldn't click the gangplank")
	end
	Game.wait(function(): boolean
		return not Sailing.is_aboard() or ChatOptions.contains(CONST.CHAT.DISEMBARK_ANYWAY)
	end, CONST.DISEMBARK_MS)
	if ChatOptions.contains(CONST.CHAT.DISEMBARK_ANYWAY) then
		ChatOptions.select(CONST.CHAT.DISEMBARK_ANYWAY)
		Game.wait(function(): boolean
			return not Sailing.is_aboard()
		end, CONST.DISEMBARK_MS)
	end
	if Sailing.is_aboard() then
		return Game.fail("Couldn't get off the boat")
	end
	Player.wait_idle(CONST.DISEMBARK_MS)
	return true
end

function Game.tool_list(): { number | string }
	local ids: { number | string } = {}
	for id in pairs(S.tools) do
		table.insert(ids, id)
	end
	return ids
end

function Game.deposit_ashore(): boolean
	if #Read.keepers() == 0 and Read.salvage() == 0 then
		return true
	end
	local box = Objects.nearest(CONST.DEPOSIT_BOX, Read.where() or PORT.plank)
	if box == nil or not DepositBox.open(box) then
		return Game.fail("Couldn't open the deposit box")
	end
	local ok = DepositBox.deposit_different(Game.tool_list())
	DepositBox.empty()
	DepositBox.close()
	if ok then
		Log.log(NAME, "Banked the loot")
	end
	return ok or Game.fail("Couldn't deposit the loot")
end

function Game.bank_cargo(): boolean
	if Read.hold_kits() == 0 then
		return true
	end
	Game.close_interfaces()
	local crewmate = Read.cargo_crewmate()
	if crewmate == nil then
		return Game.fail("No crewmate on the pier to bank the cargo hold")
	end
	local since = (Chat.last_message() or { uid = 0 }).uid
	if not Npcs.approach(crewmate, CONST.BANK_CARGO) then
		return Game.fail(`Couldn't ask {crewmate.name} to bank the cargo`)
	end
	if not ChatOptions.wait_option(CONST.CHAT.YES, nil, CONST.WAIT_MS) or not ChatOptions.select(CONST.CHAT.YES) then
		return Game.fail("The bank cargo question didn't show")
	end
	local banked = Game.wait(function(): boolean
		for _, m in ipairs(Chat.new_messages(since) or {}) do
			if string.find(m.text, CONST.CHAT.CARGO_BANKED, 1, true) then
				return true
			end
		end
		return false
	end, CONST.BANK_CARGO_MS)
	if not banked then
		return Game.fail("The crew didn't bank the cargo hold")
	end
	S.hold, S.hold_used = {}, 0
	Log.log(NAME, `{crewmate.name} banked the cargo hold`)
	return true
end

function Game.unload(): boolean
	if not Sailing.is_aboard() then
		return Game.deposit_ashore() and Game.bank_cargo() and Game.board()
	end
	if not S.port_chosen and not Game.choose_port() then
		return false
	end
	if not Read.near_port() then
		Show.render("helm")
		Log.log(NAME, `Sailing to {PORT.name} to bank`)
		local sailed, blocked = Sailing.sail_to(PORT.plank, { arrive = CONST.ARRIVE, within = Read.dock_area() })
		if blocked then
			S.blocked, S.finished = `can't reach {PORT.name}: {blocked}`, true
		end
		return sailed
	end
	if Read.salvage() > 0 then
		return Game.clear_salvage()
	end
	local slot, action = Read.pending()
	if slot and action then
		Show.render(nil)
		return Game.process(slot, action)
	end
	Show.render("hold")
	if not Game.read_hold() then
		return false
	end
	local keepers = #Read.keepers() > 0
	if Read.hold_salvage() > 0 and Read.free() > 0 and not (keepers and Read.free() < Read.hold_salvage()) then
		CargoHold.close()
		return Game.withdraw_salvage()
	end
	if keepers or Read.hold_kits() > 0 then
		CargoHold.close()
		return Game.disembark()
	end
	CargoHold.close()
	S.unloading, S.port_chosen, S.refused = false, false, {}
	S.bank_free = Read.roll_bank_free()
	stats.trips += 1
	Log.log(NAME, `Banked everything; banking next at {S.bank_free} free slots`)
	return true
end

function Game.store_salvage(): boolean
	S.hooking = false
	Show.render("hold")
	if not Game.read_hold() then
		return false
	end
	local space = S.hold_capacity - S.hold_used
	if space > 0 then
		CargoHold.deposit(SPOT.kind.salvage, math.min(space, Read.salvage()))
		Game.read_hold()
	end
	CargoHold.close()
	if S.hold_used >= S.hold_capacity then
		Log.log(NAME, "The cargo hold is full; going to bank")
		S.filling, S.unloading = false, true
	end
	return true
end

function Game.needs_bank(): boolean
	return Read.free() <= S.bank_free and Read.salvage() == 0 and #Read.keepers() > 0
end

function Game.step(): boolean
	if SPOT.kind.key ~= CONFIG.wreck and not S.unloading then
		local problem = Game.check_start()
		if problem then
			S.blocked, S.finished = problem, true
			return Game.fail(`Can't switch shipwrecks: {problem}`)
		end
		S.sites = {}
	end
	if S.unloading then
		return Game.unload()
	end
	if not Sailing.is_aboard() then
		if #Read.keepers() > 0 and Read.near_port() then
			return Game.deposit_ashore()
		end
		return Game.board()
	end
	Game.close_interfaces()
	local slot, action = Read.pending()
	if slot and action then
		Show.render(nil)
		return Game.process(slot, action)
	end
	Game.watch_chat()
	local hooks = Read.hooks()
	local me = Read.player_hook(hooks)
	local salvage = Read.salvage()
	if salvage > 0 and (me == nil or Read.free() == 0) then
		Game.man_hooks(hooks, if me then me.row else nil)
		return if S.filling then Game.store_salvage() else Game.clear_salvage()
	end
	if not S.filling and Game.needs_bank() then
		Log.log(NAME, `{Read.free()} free slots left; filling the cargo hold with salvage before banking`)
		S.filling = true
		return Game.store_salvage()
	end
	if S.filling and Read.free() == 0 then
		Log.log(NAME, "No room left to hook; going to bank")
		S.filling, S.unloading = false, true
		return true
	end
	if not Read.at_spot() then
		return Game.sail_to_spot()
	end
	local wrecks = Read.wrecks()
	Game.track_sites(wrecks, hooks)
	if S.settled then
		local reaching = false
		for _, hook in ipairs(hooks) do
			reaching = reaching or Read.in_reach(hook, wrecks) ~= nil
		end
		if not reaching then
			Log.log(NAME, "The wrecks here are down; switching to another pair")
			S.settled = false
			return true
		end
	elseif Read.shared_wrecks(Read.hook_tiles(hooks), wrecks, CONST.HOOK_RANGE) >= 2 then
		S.settled = true
	else
		local boat = Sailing.boat()
		if boat == nil or Read.park(wrecks, boat, hooks) == nil then
			return Game.hop()
		end
		return Game.park(wrecks)
	end
	if me == nil and Read.free() > 0 and time() - S.hold_read_at > CONST.HOLD_REFRESH_MS then
		Show.render("hold")
		local read = Game.read_hold()
		CargoHold.close()
		if not read then
			return false
		end
	end
	if not S.filling and me == nil and Read.hold_salvage() > 0 and Read.hold_salvage() >= Read.free() then
		Show.render("hold")
		return Game.withdraw_salvage()
	end
	local player_hook = hooks[#hooks]
	local player_hooks = #hooks >= CONST.SLOOP_HOOK_ROWS or Read.crew_count() == 0
	if me == nil and player_hook and player_hooks and Read.free() > 0 then
		Game.man_hooks(hooks, player_hook.row)
		return Game.deploy(player_hook)
	end
	if not Game.man_hooks(hooks, if me then me.row else nil) then
		return false
	end
	if me and (Player.animation() or -1) ~= -1 then
		S.hook_busy_at = time()
	elseif me and time() - S.hook_busy_at > CONST.HOOK_STOPPED_MS then
		Log.log(NAME, "Stopped hooking")
		S.hooking = false
		return true
	end
	Show.render(if me then nil else "hook")
	sleep(Random.int(600, 1400))
	return true
end

function Read.current_tick(state: ClientState): number
	return state.tick_count or time() // 600
end

function Read.scene_loading(s: ClientState): boolean
	return s.game_state == GameState.LOADING or s.game_state == GameState.HOPPING
end

function Game.apply_settings(values: { [string]: any })
	CONFIG.stop_level = values.stop_level or CONFIG.stop_level
	if type(values.loot_casket) == "table" then
		CONFIG.casket_loot = values.loot_casket
	end
	for _, kind in ipairs(TYPES) do
		if values.wreck == `{kind.label} ({kind.level})` then
			CONFIG.wreck = kind.key
		end
		local loot = values[`loot_{kind.key}`]
		if type(loot) == "table" then
			CONFIG.loot[kind.key] = loot
		end
	end
end

function Game.poll_settings()
	local values = Host.form_update()
	if values then
		Game.apply_settings(values)
		Log.log(NAME, "Settings updated")
	end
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

function Game.ensure_logged_in(s: ClientState): boolean
	if s.game_state == GameState.LOGGED_IN and s.position ~= nil then
		return true
	end
	if Read.scene_loading(s) or s.game_state == GameState.LOGGED_IN then
		sleep(100)
		return false
	end
	return Game.sign_in()
end

function Game.setup_antiban()
	Biometrics.setup_player()
	local MINUTE, SECOND = Antiban.MINUTE, Antiban.SECOND
	AntibanTasks.skills = { "Sailing" }
	Antiban.add_task(AntibanTasks.handle_randoms, 30 * SECOND, 0.33)
	Antiban.add_task(AntibanTasks.random_mouse_task, 8 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.lose_focus, 10 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_game_tab_task, 12 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.hover_skills, 18 * MINUTE, 0.33)
	Antiban.add_async_task(AntibanTasks.small_random_mouse, 40 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.random_tab, 60 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.hover_skills, 100 * SECOND, 0.4, "outside")
	Antiban.sync_config()
end

function Game.check_start(): string?
	local kind = Read.wreck_type()
	if (Stats.real_level("Sailing") or 0) < kind.level then
		return `{string.lower(kind.label)} shipwrecks need level {kind.level} Sailing`
	end
	local at = if Sailing.is_aboard() then Read.boat_tile() else Read.where()
	if at == nil then
		return "can't read where you are"
	end
	if not Sailing.is_aboard() then
		local port = Read.port_at(at)
		if port == nil then
			return "start aboard your boat or at a port with a deposit box where it's docked"
		end
		PORT = port
	end
	SPOT = Read.spot(kind, at)
	if Sailing.is_aboard() then
		PORT = SPOT.ports[1]
		if #Read.hooks() == 0 then
			return "your boat has no salvaging hook"
		end
	end
	Log.log(NAME, `Salvaging at {SPOT.name}`)
	return nil
end

function Game.choose_port(): boolean
	local best: Port?, shortest = nil, math.huge
	for _, port in ipairs(SPOT.ports) do
		local length = Read.route_length(port.plank)
		if length and length < shortest then
			best, shortest = port, length
		end
	end
	if best == nil then
		S.blocked, S.finished = "no route to a port with a deposit box", true
		return Game.fail("No route to a port with a deposit box")
	end
	if best ~= PORT then
		PORT, S.dock = best, nil
	end
	S.port_chosen = true
	return true
end

function Game.note_tools()
	local loot: { [string]: boolean } = { [CONST.RECOIL_RING] = true }
	for name in pairs(CONFIG.casket_loot) do
		loot[name] = true
	end
	for _, items in pairs(CONFIG.loot) do
		for name in pairs(items) do
			loot[name] = true
		end
	end
	for _, it in ipairs(Inventory.items() or {}) do
		if not loot[it.name or ""] and it.id ~= SPOT.kind.salvage then
			S.tools[it.id] = true
		end
	end
	S.tools[CONST.COINS] = true
	for _, container in pairs(CONST.CONTAINERS) do
		for _, id in ipairs(container.ids) do
			S.tools[id :: number] = true
		end
	end
end

function Game.setup(): boolean
	while true do
		local state = game_state()
		if Game.ensure_logged_in(state) then
			break
		end
		sleep(100)
	end
	local problem = Game.check_start()
	if problem then
		Log.log(NAME, `Can't start: {problem}`)
		S.blocked = problem
		return false
	end
	Game.note_tools()
	if not Magic.can_cast(CONST.HIGH_ALCH) then
		Log.log(NAME, "Can't cast High Level Alchemy; banking the loot set to alch")
	end
	S.chat_uid = (Chat.last_message() or { uid = 0 }).uid
	Game.setup_antiban()
	S.bank_free = Read.roll_bank_free()
	Log.log(NAME, `Banking at {S.bank_free} free slots`)
	Show.start()
	return true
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
	local key = `{stats.salvage}/{stats.alched}/{stats.trips}/{stats.failures}`
	if key == S.counters_key then
		return
	end
	S.counters_key = key
	Host.report_counters({
		{
			id = "salvage",
			label = if S.station == false then "Salvage dropped" else "Salvage sorted",
			value = stats.salvage,
		},
		{ id = "alched", label = "Alched", value = stats.alched },
		{ id = "trips", label = "Bank trips", value = stats.trips },
		{ id = "failures", label = "Failures", value = stats.failures },
	})
end

function Loop.check_timeouts()
	local t = CONFIG.timeouts
	local reason: string? = nil
	if time() - S.last_progress_at >= t.idle_minutes * 60000 then
		reason = `no xp for {t.idle_minutes} minutes`
	elseif S.failures_in_row >= t.max_failures then
		reason = `{S.failures_in_row} failures in a row`
	end
	if reason then
		Log.log(NAME, `Stopping: {reason}`)
		S.blocked = reason
		S.finished = true
	end
end

function Loop.check_level()
	if CONFIG.stop_level > 0 and (Stats.real_level("Sailing") or 0) >= CONFIG.stop_level then
		S.stopped = `reached Sailing level {CONFIG.stop_level}`
		S.finished = true
		Log.log(NAME, `Stopping: {S.stopped}`)
	end
end

function Loop.antiban_began()
	S.antiban_began_at = time()
end

function Loop.antiban_ended()
	S.last_progress_at += time() - S.antiban_began_at
end

function Loop.step()
	if Game.step() then
		S.failures_in_row = 0
	else
		S.failures_in_row += 1
		stats.failures += 1
		Game.close_interfaces()
		sleep(Random.int(600, 1400))
	end
	Antiban.do_antiban()
end

function Loop.wrap_up()
	DebugDraw.set(CONST.SHOW.LAYER, nil)
	DebugDraw.set(CONST.SHOW.UI_LAYER, nil)
	if S.blocked then
		Handoff.blocked(S.blocked)
	else
		Handoff.done(S.stopped)
	end
end

function Loop.run()
	Game.apply_settings(Host.settings())
	Log.log(NAME, `{NAME} started`)
	if not Game.setup() then
		Loop.wrap_up()
		return
	end
	S.last_progress_at, S.failures_in_row = time(), 0
	Antiban.on_start_task, Antiban.on_finish_task = Loop.antiban_began, Loop.antiban_ended
	Antiban.on_start_break, Antiban.on_finish_break = Loop.antiban_began, Loop.antiban_ended
	Antiban.on_start_sleep, Antiban.on_finish_sleep = Loop.antiban_began, Loop.antiban_ended
	Pets.expect(CONST.PET)
	while not S.finished do
		if Handoff.finishing() then
			break
		end
		Game.poll_settings()
		local s = game_state()
		if not Game.ensure_logged_in(s) then
			continue
		end
		Loop.watch_progress(s)
		Loop.report_counters()
		Loop.check_level()
		if not S.finished then
			Loop.check_timeouts()
		end
		if S.finished then
			break
		end
		Loop.step()
		Pets.check()
		Antiban.do_async_tasks("outside")
		sleep(Random.int(60, 140))
	end
	Loop.wrap_up()
	Log.log(NAME, "Done")
end

Loop.run()
