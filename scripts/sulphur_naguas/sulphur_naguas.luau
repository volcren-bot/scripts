--!strict
local Host = require("@volcren/host")
local game_state = Host.game_state
local sleep = Host.sleep
local time = Host.time
type ClientState = Host.ClientState
local Antiban = require("@volcren/antiban")
local AntibanTasks = require("@volcren/antiban_tasks")
local BankRefill = require("@volcren/bank_refill")
local Bankmain = require("@volcren/bankmain")
local Biometrics = require("@volcren/biometrics")
local Chat = require("@volcren/chat")
local ChatOptions = require("@volcren/chat_options")
local ChatTabs = require("@volcren/chat_tabs")
local Combat = require("@volcren/combat")
local DebugDraw = require("@volcren/debug_draw")
local Draw = require("@volcren/draw")
local EquipmentLayout = require("@volcren/equipment_layout")
local GameState = require("@volcren/game_state")
local GroundItems = require("@volcren/ground_items")
local Handoff = require("@volcren/handoff")
local Inventory = require("@volcren/inventory")
local InventoryLayout = require("@volcren/inventory_layout")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local Magic = require("@volcren/magic")
local Minimenu = require("@volcren/minimenu")
local Notify = require("@volcren/notify")
local NpcHealth = require("@volcren/npc_health")
local Npcs = require("@volcren/npcs")
local Objects = require("@volcren/objects")
local Player = require("@volcren/player")
local Players = require("@volcren/players")
local Prayer = require("@volcren/prayer")
local Quests = require("@volcren/quests")
local Random = require("@volcren/random")
local Runepouch = require("@volcren/runepouch")
local SpecialAttack = require("@volcren/special_attack")
local Stats = require("@volcren/stats")
local StatsReport = require("@volcren/stats_report")
local Toplevel = require("@volcren/toplevel")
local Transports = require("@volcren/transports")
local Walker = require("@volcren/walker")
local WorldSwitcher = require("@volcren/worldswitcher")
type GroundItem = Host.GroundItem
type Npc = Host.Npc

local NAME = "Sulphur Naguas"

type Tile = { x: number, y: number, plane: number }
type Range = { mode: number, min: number, max: number }
type Region = "city" | "antechamber" | "grove" | "prison" | "shrine"
type Area = { x1: number, y1: number, x2: number, y2: number, plane: number }
type Passage = { id: number, x: number, y: number, plane: number }
type CombatArea = {
	x: number,
	y: number,
	plane: number,
	west: number,
	north: number,
	east: number,
	south: number,
}
type Nearby = { total: number, idle: number, taken: number }
type Pile = { x: number, y: number, plane: number, items: { GroundItem } }

local CONST = {
	REPORT = { counters_key = "" },
	NAGUA = "Sulphur Nagua",
	QUEST = "Perilous Moons",
	LEVELS = { Slayer = 48, Prayer = 43, Herblore = 38 } :: { [string]: number },
	REGIONS = {
		city = { x1 = 1395, y1 = 9500, x2 = 1495, y2 = 9601, plane = 1 },
		antechamber = { x1 = 1410, y1 = 9602, x2 = 1470, y2 = 9660, plane = 1 },
		grove = { x1 = 1475, y1 = 9660, x2 = 1530, y2 = 9723, plane = 0 },
		prison = { x1 = 1340, y1 = 9530, x2 = 1395, y2 = 9600, plane = 0 },
		shrine = { x1 = 1485, y1 = 9550, x2 = 1545, y2 = 9605, plane = 0 },
	} :: { [Region]: Area },
	PASSAGES = {
		enter = { id = 51375, x = 1439, y = 9600, plane = 1 },
		leave = { id = 51377, x = 1439, y = 9612, plane = 1 },
		to_grove = { id = 51376, x = 1458, y = 9650, plane = 1 },
		from_grove = { id = 51375, x = 1480, y = 9667, plane = 0 },
		to_prison = { id = 51376, x = 1421, y = 9613, plane = 1 },
		from_prison = { id = 51375, x = 1388, y = 9576, plane = 0 },
		to_shrine = { id = 51375, x = 1354, y = 9536, plane = 0 },
		from_shrine = { id = 51377, x = 1512, y = 9560, plane = 0 },
	} :: { [string]: Passage },
	PASSAGE_OPTION = "Pass-through",
	PASSAGE_NEAR = 5,
	PASSAGE_MS = 8000,
	LEAVE_ANYWAY = "Yes",
	CITY_BANK = { x = 1451, y = 9568, plane = 1 },
	BANK_NEAR = 3,
	DEPOSIT_MS = 3000,
	BREW = {
		spot = { x = 1515, y = 9692, plane = 0 },
		near = 3,
		reach = 12,
		crates = { id = 51371, name = "Supply crates", option = "Take-from Herblore" },
		sapling = { id = 51365, option = "Collect-from" },
		pestle = 233,
		vial = 227,
		grub = 29078,
		paste = 29079,
		spare_slots = { mode = 6, min = 4, max = 8 },
		fewest = 4,
		step_ms = 4000,
		stall_ms = 3600,
		pause = { 150, 450 },
	},
	POTIONS = { 29083, 29082, 29081, 29080 } :: { number | string },
	EMPTY_VIAL = 229,
	PROTECT = "Protect from Melee",
	OFFENSIVE = {
		{ "Piety" },
		{ "Chivalry" },
		{ "Ultimate Strength", "Incredible Reflexes" },
		{ "Superhuman Strength", "Improved Reflexes" },
	},
	RESTORE_AT = { mode = 28, min = 20, max = 40 },
	DRINK = { option = "Drink", wait_ms = 2400, gap_ms = 1900 },
	LEAVE_HP_PERCENT = 40,
	ALCH = {
		spell = "High Level Alchemy",
		book = "standard",
		level = 55,
		nature = 561,
		fire = 554,
		fires = { 554, 4694, 4697, 4699 },
		fires_per_cast = 5,
		casts = { min = 300, max = 5000, step = 100 },
		pouch_casts = 3200,
		wait_ms = 3600,
		max_misses = 2,
	},
	BLADES = "sulphur blades",
	ALCHABLES = { "sulphur blades", "rune spear", "shield left half", "dragon spear" },
	STACKS = {
		"chaos rune",
		"death rune",
		"fire rune",
		"nature rune",
		"sulphurous essence",
		"coal",
		"copper ore",
		"iron ore",
		"mithril ore",
		"silver ore",
		"tin ore",
	},
	COMMON_SINGLES = { "coal" },
	NOTED_ROW = "_noted_",
	LEAVE_ROOM = 5,
	ESSENCE = {
		id = 29087,
		name = "sulphurous essence",
		keeper = "Eyatlalli",
		option = "Talk-to",
		topic = "I found some essence",
		spot = { x = 1523, y = 9577, plane = 0 },
		near = 4,
		every_minutes = 60,
		wait_ms = 10000,
		max_misses = 3,
	},
	COMBAT_AREAS = {
		{ x = 1376, y = 9560, plane = 0, west = 2, north = 2, east = 1, south = 1 },
		{ x = 1356, y = 9568, plane = 0, west = 2, north = 2, east = 1, south = 1 },
		{ x = 1356, y = 9553, plane = 0, west = 2, north = 2, east = 1, south = 1 },
	} :: { CombatArea },
	COMBAT_LAYER = "combat areas",
	LEASH = 3,
	CALM = {
		tiles = 7,
		idle_ms = { mode = 37000, min = 30000, max = 45000 },
		quiet_ms = { mode = 150000, min = 120000, max = 180000 },
		max_moves = 9,
	},
	HOP_PLAYERS = 1200,
	STUCK_MS = 6000,
	TOP_UP_PERCENT = 50,
	SPECIAL = { at = { mode = 85, min = 70, max = 100 }, max_misses = 3 },
	LOOT_LEAD_MS = { mode = 10000, min = 10000, max = 30000 },
	TICK_MS = 600,
	EXACT_ROUTE_PILES = 7,
	ENGAGE_MS = 3000,
	DEATH_MS = 6000,
	DEATH_TEXT = "Oh dear, you are dead",
	DROP_WAIT_MS = { 1200, 2200 },
	LAST_LOOT_ROUNDS = 2,
	LOOT_RETRY_MS = { 3000, 6000 },
	TAKE_ONE_MS = { base = 2400, per_tile = 600, pause = { 60, 250 } },
	LEAVE_TRIES = 10,
	POLL_MS = 100,
}

local Read, Game, Loop, Handler, Show = {}, {}, {}, {}, {}

local CONFIG = {
	equipment = nil :: EquipmentLayout.Layout?,
	special_equipment = nil :: EquipmentLayout.Layout?,
	loot = {} :: { [string]: string },
	alch_blades = true,
	max_kills = 0,
	timeouts = { idle_minutes = 5, max_failures = 4 },
}

local stats = { kills = 0, potions = 0, failures = 0 }

type RunState = {
	finished: boolean,
	blocked: string?,
	antiban_began_at: number,
	last_progress_at: number,
	last_xp: number,
	failures_in_row: number,
	restock: string?,
	carry: InventoryLayout.Layout?,
	leftovers: boolean,
	brewing: boolean,
	crates_left: boolean?,
	spare_slots: number,
	prayers: { string }?,
	restore_at: number,
	drank_at: number,
	area: CombatArea?,
	spot: Tile?,
	settled: boolean,
	chores: boolean,
	looted: boolean,
	loot_lead: number,
	special_at: number,
	spending: boolean,
	foe: number,
	fought_at: number,
	quiet_since: number,
	quiet_after: number,
	idle_since: number,
	idle_after: number,
	calm: boolean,
	crowded: boolean,
	moves: number,
	deliver: boolean,
	deliver_misses: number,
	kept: { [number]: boolean },
	floor: { [number]: boolean },
	returning: boolean,
	resets: number,
	target_alive: boolean,
	dead: { index: number, at: number },
	special_misses: number,
	skipped_loot: { [string]: number },
	alch_misses: { [number]: number },
	chat_seen: number,
}

function Game.apply_settings(values: { [string]: any })
	CONFIG.equipment = values.equipment
	CONFIG.special_equipment = values.special_equipment
	CONFIG.loot = values.loot or {}
	CONFIG.alch_blades = values.alch_blades ~= false
	CONFIG.max_kills = values.max_kills or CONFIG.max_kills
end

local S: RunState = {
	finished = false,
	blocked = nil,
	antiban_began_at = 0,
	last_progress_at = 0,
	last_xp = 0,
	failures_in_row = 0,
	restock = nil,
	carry = nil,
	leftovers = false,
	brewing = false,
	crates_left = nil,
	spare_slots = CONST.BREW.spare_slots.mode,
	prayers = nil,
	restore_at = CONST.RESTORE_AT.mode,
	drank_at = 0,
	area = nil,
	spot = nil,
	settled = false,
	chores = false,
	looted = false,
	loot_lead = CONST.LOOT_LEAD_MS.mode,
	special_at = CONST.SPECIAL.at.mode,
	spending = false,
	foe = -1,
	fought_at = 0,
	quiet_since = 0,
	quiet_after = CONST.CALM.quiet_ms.mode,
	idle_since = 0,
	idle_after = CONST.CALM.idle_ms.mode,
	calm = false,
	crowded = false,
	moves = 0,
	deliver = false,
	deliver_misses = 0,
	kept = {},
	floor = {},
	returning = false,
	resets = 0,
	target_alive = false,
	dead = { index = -1, at = 0 },
	special_misses = 0,
	skipped_loot = {},
	alch_misses = {},
	chat_seen = -1,
}

function Game.poll_settings()
	local values = Host.form_update()
	if values then
		Game.apply_settings(values)
		Log.log(NAME, "Settings updated")
	end
end

type State =
	"LOADING"
	| "LOGIN"
	| "BANK"
	| "TRAVEL"
	| "DEPOSIT"
	| "PASS"
	| "UNPRAY"
	| "BREW"
	| "DELIVER"
	| "PRAY"
	| "DRINK"
	| "TIDY"
	| "REARM"
	| "SPECIAL"
	| "LOOT"
	| "ALCH"
	| "RETALIATE"
	| "SETTLE"
	| "ENGAGE"
	| "HOP"
	| "WAIT"
	| "FIGHT"

type BrewStep = "take" | "collect" | "grind" | "mix" | "clear" | "done" | "full"

type Plan = { goal: Region }

local plan: Plan = { goal = "prison" }

local report = StatsReport.new()

function Read.scene_loading(s: ClientState): boolean
	return s.game_state == GameState.LOADING or s.game_state == GameState.HOPPING or s.game_state == GameState.LOGGED_IN
end

function Read.position(): Tile?
	local pos = game_state().position
	if pos == nil then
		return nil
	end
	return { x = pos.x, y = pos.y, plane = pos.plane or 0 }
end

function Read.in_area(at: Tile, area: Area): boolean
	return at.plane == area.plane and at.x >= area.x1 and at.x <= area.x2 and at.y >= area.y1 and at.y <= area.y2
end

function Read.region(): Region?
	local me = Read.position()
	if me == nil then
		return nil
	end
	for region, area in pairs(CONST.REGIONS) do
		if Read.in_area(me, area) then
			return region
		end
	end
	return nil
end

function Read.is_inside(region: Region?): boolean
	return region ~= nil and region ~= "city"
end

function Read.passage(from: Region, goal: Region): Passage?
	local passages = CONST.PASSAGES
	if from == "city" then
		return passages.enter
	elseif from == "grove" then
		return passages.from_grove
	elseif from == "shrine" then
		return passages.from_shrine
	elseif from == "prison" then
		return if goal == "shrine" then passages.to_shrine else passages.from_prison
	elseif goal == "grove" then
		return passages.to_grove
	elseif goal == "prison" then
		return passages.to_prison
	end
	return passages.leave
end

function Read.roll(range: Range): number
	return Biometrics.random_mode_integer(range.mode, range.min, range.max)
end

function Read.can_alch(): boolean
	local alch = CONST.ALCH
	return Magic.is_spellbook(alch.book) and (Stats.level("Magic") or 0) >= alch.level
end

function Read.pouch_runes(): { [number]: number }
	local runes: { [number]: number } = {}
	for _, rune in ipairs(Runepouch.runes() or {}) do
		runes[rune.id] = rune.quantity
	end
	return runes
end

function Read.casts(count: (number) -> number): number
	local fires = 0
	for _, id in ipairs(CONST.ALCH.fires) do
		fires += count(id)
	end
	return math.min(count(CONST.ALCH.nature), fires // CONST.ALCH.fires_per_cast)
end

function Read.pouch_casts(): number
	local runes = Read.pouch_runes()
	return Read.casts(function(id: number): number
		return runes[id] or 0
	end)
end

function Read.carried_casts(): number
	local runes: { [number]: number } = if Runepouch.held() then Read.pouch_runes() else {}
	return Read.casts(function(id: number): number
		return (Inventory.count_ex(id) or 0) + (runes[id] or 0)
	end)
end

function Read.special_slots(): { Host.EquipmentLayoutSlot }
	local main, special = CONFIG.equipment, CONFIG.special_equipment
	local worn: { [number]: Host.EquipmentLayoutSlot } = {}
	for _, slot in ipairs(if main then main.slots else {}) do
		worn[slot.slot] = slot
	end
	local extra = {}
	for _, slot in ipairs(if special then special.slots else {}) do
		local same = worn[slot.slot]
		if slot.mode == "item" and slot.id ~= nil and (same == nil or same.id ~= slot.id) then
			table.insert(extra, slot)
		end
	end
	return extra
end

function Read.special_cost(): number?
	local special = CONFIG.special_equipment
	for _, slot in ipairs(if special then special.slots else {}) do
		if slot.slot == SpecialAttack.WEAPON_SLOT and slot.mode == "item" then
			return SpecialAttack.cost(slot.id)
		end
	end
	return nil
end

function Read.special_ready(energy_needed: number): boolean
	local cost, energy = Read.special_cost(), SpecialAttack.energy()
	return cost ~= nil
		and energy ~= nil
		and energy >= math.max(cost, energy_needed)
		and S.special_misses < CONST.SPECIAL.max_misses
end

function Read.wearing_special(): boolean
	local special = CONFIG.special_equipment
	return special ~= nil and EquipmentLayout.matches(special) == true
end

function Read.has_gear(): boolean
	local main, special = CONFIG.equipment, CONFIG.special_equipment
	if main == nil or #EquipmentLayout.missing(main) > 0 then
		return false
	end
	return special == nil or #EquipmentLayout.missing(special) == 0
end

function Read.ready(): boolean
	return Read.has_gear() and (not Read.can_alch() or Read.carried_casts() > 0)
end

function Read.problem(): string?
	if CONFIG.equipment == nil then
		return "pick an equipment layout"
	end
	if CONFIG.special_equipment ~= nil and Read.special_cost() == nil then
		return "the special attack layout has no weapon with a special attack"
	end
	for skill, level in pairs(CONST.LEVELS) do
		local have = Stats.real_level(skill) or 0
		if have < level then
			return `{skill} {level} is needed, this account has {have}`
		end
	end
	if Quests.state(CONST.QUEST) == "not_started" then
		return `{CONST.QUEST} isn't started`
	end
	return nil
end

function Read.potions(): number
	return Inventory.count(CONST.POTIONS) or 0
end

function Read.ingredients(): number
	local brew = CONST.BREW
	local held = 0
	for _, id in ipairs({ brew.vial, brew.grub, brew.paste, brew.pestle }) do
		held += Inventory.count(id) or 0
	end
	return held
end

function Read.row(name: string): string
	return (string.gsub(string.lower(name), "[^a-z0-9]+", "_"))
end

local stackable: { [number]: boolean } = {}

function Read.stackable(id: number): boolean
	if stackable[id] == nil then
		local answer = (Host.item_stackable({ id }) or {})[1]
		if answer == nil then
			return false
		end
		stackable[id] = answer
	end
	return stackable[id]
end

function Read.can_deliver(): boolean
	return S.deliver_misses < CONST.ESSENCE.max_misses and Quests.state(CONST.QUEST) == "complete"
end

function Read.essence(): number
	return (Inventory.count_ex(CONST.ESSENCE.id)) or 0
end

function Read.owes_essence(): boolean
	return S.blocked == nil and Read.essence() > 0 and Read.can_deliver()
end

function Read.takes(name: string, stack: boolean): boolean
	if string.lower(name) == CONST.ESSENCE.name and not Read.can_deliver() then
		return false
	end
	local row = Read.row(name)
	local pick = if stack then CONFIG.loot[row .. CONST.NOTED_ROW] or CONFIG.loot[row] else CONFIG.loot[row]
	if pick == nil then
		return stack
	end
	return pick ~= "leave"
end

function Read.holds_stack(name: string): boolean
	for _, item in ipairs(Inventory.items() or {}) do
		if string.lower(item.name or "") == name and Read.stackable(item.id) then
			return true
		end
	end
	return false
end

function Read.room(): number
	return (Inventory.free_slots() or 0) + Read.ingredients() + Read.potions()
end

function Read.empty_slots(): number
	local wanted = 0
	for _, name in ipairs(CONST.STACKS) do
		if Read.takes(name, true) and not Read.holds_stack(name) then
			wanted += 1
		end
	end
	for _, name in ipairs(CONST.COMMON_SINGLES) do
		if Read.takes(name, false) then
			wanted += S.spare_slots
		end
	end
	return math.max(0, math.min(S.spare_slots, wanted, Read.room() - CONST.BREW.fewest))
end

function Read.potion_goal(): number
	return Read.room() - Read.empty_slots()
end

function Read.brew_batch(need: number, vials: number): number
	local room = (Inventory.free_slots() or 0) + Read.ingredients() - 1
	local batch = math.min(need, room // 2)
	local handed = vials + math.max(0, (batch - vials + 1) // 2) * 2
	return if handed + batch > room then batch - 1 else batch
end

function Read.brew_step(): BrewStep
	local brew = CONST.BREW
	local vials, grubs = Inventory.count(brew.vial) or 0, Inventory.count(brew.grub) or 0
	local paste, pestles = Inventory.count(brew.paste) or 0, Inventory.count(brew.pestle) or 0
	local goal = Read.potion_goal()
	if Read.potions() == 0 and goal < brew.fewest then
		return "full"
	end
	local batch = Read.brew_batch(goal - Read.potions(), vials)
	if batch <= 0 then
		return if Read.ingredients() > 0 then "clear" else "done"
	end
	if vials < batch or pestles == 0 then
		return "take"
	elseif paste >= batch then
		return "mix"
	end
	return if grubs + paste >= batch then "grind" else "collect"
end

function Read.junk(): { number | string }
	local brew = CONST.BREW
	local junk: { number | string } = {}
	for _, id in ipairs({ CONST.EMPTY_VIAL, brew.vial, brew.grub, brew.paste, brew.pestle }) do
		if Inventory.contains(id) then
			table.insert(junk, id)
		end
	end
	for _, id in ipairs(Read.strays()) do
		table.insert(junk, id)
	end
	return junk
end

function Read.offensive(): { string }
	for _, prayers in ipairs(CONST.OFFENSIVE) do
		local usable = true
		for _, prayer in ipairs(prayers) do
			usable = usable and Prayer.can_activate(prayer)
		end
		if usable then
			return prayers
		end
	end
	return {}
end

function Read.low_hitpoints(): boolean
	local hp, max = Player.hitpoints()
	return hp ~= nil and max ~= nil and hp * 100 <= max * CONST.LEAVE_HP_PERCENT
end

function Read.in_danger(): boolean
	return Read.low_hitpoints() and not Prayer.is_on(CONST.PROTECT) and Player.in_combat()
end

function Read.my_index(): number?
	local me = Players.me()
	return me and me.index
end

function Read.dying(npc: Npc): boolean
	return npc.index == S.dead.index and time() - S.dead.at < CONST.DEATH_MS
end

function Read.fighting(): Npc?
	local foe = Player.attacking()
	if foe and foe.name == CONST.NAGUA and not Read.dying(foe) then
		return foe
	end
	return nil
end

function Read.hunters(): { Npc }
	local mine = Read.my_index()
	local hunters: { Npc } = {}
	for _, npc in ipairs(Npcs.find(CONST.NAGUA) or {}) do
		if npc.interacting_player == mine and not Read.dying(npc) then
			table.insert(hunters, npc)
		end
	end
	return hunters
end

function Read.nearby(me: Tile): Nearby
	local mine = Read.my_index()
	local nearby: Nearby = { total = 0, idle = 0, taken = 0 }
	for _, npc in ipairs(Npcs.find(CONST.NAGUA) or {}) do
		if not npc.dead and not Read.dying(npc) and Npcs.distance(npc, me) <= CONST.CALM.tiles then
			nearby.total += 1
			if npc.interacting_player == -1 then
				nearby.idle += 1
			elseif mine ~= nil and npc.interacting_player ~= mine then
				nearby.taken += 1
			end
		end
	end
	return nearby
end

function Read.opponent(): Npc?
	local me = Read.position()
	local best: Npc? = nil
	local best_distance = math.huge
	for _, npc in ipairs(Read.hunters()) do
		if npc.index == S.foe then
			return npc
		end
		local distance = if me then Npcs.distance(npc, me) else 0
		if distance < best_distance then
			best, best_distance = npc, distance
		end
	end
	return best
end

function Read.bounds(area: CombatArea): Area
	return {
		x1 = area.x - area.west,
		y1 = area.y - area.south,
		x2 = area.x + area.east,
		y2 = area.y + area.north,
		plane = area.plane,
	}
end

function Read.outside(at: Tile, area: CombatArea): number
	local box = Read.bounds(area)
	local dx = math.max(box.x1 - at.x, 0, at.x - box.x2)
	local dy = math.max(box.y1 - at.y, 0, at.y - box.y2)
	return math.max(dx, dy)
end

function Read.start_area(me: Tile): CombatArea
	for _, area in ipairs(CONST.COMBAT_AREAS) do
		if Read.outside(me, area) <= CONST.LEASH then
			return area
		end
	end
	return CONST.COMBAT_AREAS[Random.int(1, #CONST.COMBAT_AREAS)]
end

function Read.near_centre(before: number, after: number): number
	local size = before + after + 1
	local picked = math.floor(Biometrics.random_mode_double(before + 0.5, 0, size))
	return math.min(picked, size - 1) - before
end

function Read.pick_tile(area: CombatArea): Tile
	return {
		x = area.x + Read.near_centre(area.west, area.east),
		y = area.y + Read.near_centre(area.south, area.north),
		plane = area.plane,
	}
end

function Read.alchs(name: string): boolean
	local low = string.lower(name)
	return table.find(CONST.ALCHABLES, low) ~= nil and (low ~= CONST.BLADES or CONFIG.alch_blades)
end

function Read.has_casts(): boolean
	return Read.can_alch() and Read.carried_casts() > 0
end

function Read.alchable(): number?
	if not Read.has_casts() then
		return nil
	end
	for _, item in ipairs(Inventory.items() or {}) do
		local wanted = item.name ~= nil and Read.alchs(item.name) and not Read.is_supply(item.id)
		if wanted and (S.alch_misses[item.id] or 0) < CONST.ALCH.max_misses then
			return item.slot
		end
	end
	return nil
end

function Read.wanted(item: GroundItem): boolean
	local name = item.name
	return item.ownership == 1
		and name ~= nil
		and Read.in_area(item, CONST.REGIONS.prison)
		and Read.takes(name, Read.stackable(item.id))
end

function Read.is_supply(id: number): boolean
	local alch = CONST.ALCH
	if id == alch.nature or table.find(alch.fires, id) or table.find(CONST.POTIONS, id) then
		return true
	end
	for _, layout in ipairs({ CONFIG.equipment, CONFIG.special_equipment } :: { EquipmentLayout.Layout }) do
		for _, slot in ipairs(layout.slots) do
			if slot.id == id then
				return true
			end
		end
	end
	return false
end

function Read.strays(): { number }
	local strays: { number } = {}
	for _, item in ipairs(Inventory.items() or {}) do
		local id = item.id
		if S.floor[id] and not S.kept[id] and not Read.is_supply(id) and not table.find(strays, id) then
			table.insert(strays, id)
		end
	end
	return strays
end

function Read.loot_key(item: GroundItem): string
	return `{item.id}@{item.x},{item.y}`
end

function Read.drops(): { GroundItem }
	local drops: { GroundItem } = {}
	for _, item in ipairs(GroundItems.find() or {}) do
		if time() >= (S.skipped_loot[Read.loot_key(item)] or 0) and Read.wanted(item) then
			table.insert(drops, item)
		end
	end
	return drops
end

function Read.private_ms(item: GroundItem): number
	local now = game_state().tick_count
	local ends = if item.never_public then item.despawn_tick else item.public_tick
	return if now and ends then (ends - now) * CONST.TICK_MS else 0
end

function Read.loot_due(drops: { GroundItem }): boolean
	for _, item in ipairs(drops) do
		local blades = string.lower(item.name or "") == CONST.BLADES
		if blades or Read.private_ms(item) <= S.loot_lead then
			return true
		end
	end
	return false
end

function Read.piles(drops: { GroundItem }): { Pile }
	local piles: { Pile } = {}
	local by_tile: { [string]: Pile } = {}
	for _, item in ipairs(drops) do
		local key = `{item.x},{item.y}`
		local pile = by_tile[key]
		if pile == nil then
			pile = { x = item.x, y = item.y, plane = item.plane, items = {} }
			by_tile[key] = pile
			table.insert(piles, pile)
		end
		table.insert(pile.items, item)
	end
	return piles
end

function Read.nearest_first(piles: { Pile }, from: Tile): { Pile }
	local left, route = table.clone(piles), {}
	local at: Tile = from
	while #left > 0 do
		local best = 1
		for index, pile in ipairs(left) do
			if Walker.distance(at, pile) < Walker.distance(at, left[best]) then
				best = index
			end
		end
		local pile = table.remove(left, best) :: Pile
		table.insert(route, pile)
		at = { x = pile.x, y = pile.y, plane = pile.plane }
	end
	return route
end

function Read.route_length(route: { Pile }, from: Tile, home: Tile): number
	local at: Tile = from
	local length = 0
	for _, pile in ipairs(route) do
		length += Walker.distance(at, pile)
		at = { x = pile.x, y = pile.y, plane = pile.plane }
	end
	return length + Walker.distance(at, home)
end

function Read.route(piles: { Pile }, from: Tile, home: Tile): ({ Pile }, number)
	local best = Read.nearest_first(piles, from)
	local best_length = Read.route_length(best, from, home)
	if #piles > CONST.EXACT_ROUTE_PILES then
		return best, best_length
	end
	local order: { Pile } = {}
	local used: { [number]: boolean } = {}
	local function extend(at: Tile, length: number)
		if length >= best_length then
			return
		end
		if #order == #piles then
			local total = length + Walker.distance(at, home)
			if total < best_length then
				best, best_length = table.clone(order), total
			end
			return
		end
		for index, pile in ipairs(piles) do
			if not used[index] then
				used[index] = true
				table.insert(order, pile)
				extend({ x = pile.x, y = pile.y, plane = pile.plane }, length + Walker.distance(at, pile))
				table.remove(order)
				used[index] = false
			end
		end
	end
	extend(from, 0)
	return best, best_length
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

function Game.wait_count(item: number, reached: (number) -> boolean): boolean
	local held = Inventory.count(item) or 0
	local changed_at = time()
	while not reached(held) do
		sleep(CONST.POLL_MS)
		local now = Inventory.count(item) or 0
		if now ~= held then
			held, changed_at = now, time()
		elseif time() - changed_at >= CONST.BREW.stall_ms then
			return false
		end
	end
	return true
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
	local ok, walked = pcall(Walker.walk, to, options)
	if not ok then
		Log.log(NAME, tostring(walked))
	end
	return ok and walked
end

function Game.confirm_leaving(): boolean
	Log.log(NAME, "Leaving what was made in Neypotzli behind")
	return ChatOptions.continue_until_option(CONST.LEAVE_ANYWAY)
end

function Game.use_passage(passage: Passage, from: Region): boolean
	local function through(): boolean
		local region = Read.region()
		return region ~= nil and region ~= from
	end
	for _, loc in ipairs(Objects.find(passage.id) or {}) do
		if loc.x == passage.x and loc.y == passage.y then
			if not Objects.approach(loc, CONST.PASSAGE_OPTION) then
				return false
			end
			Game.wait_until(function(): boolean
				return through() or ChatOptions.contains_continue()
			end, CONST.PASSAGE_MS)
			if not through() and ChatOptions.contains_continue() and not Game.confirm_leaving() then
				return false
			end
			return Game.wait_until(through, CONST.PASSAGE_MS)
		end
	end
	return false
end

function Game.pass(goal: Region): boolean
	local from = Read.region()
	if from == nil or from == goal then
		return from == goal
	end
	local passage = Read.passage(from, goal)
	if passage == nil then
		return false
	end
	return Game.walk(passage, { near = CONST.PASSAGE_NEAR, transports = false }) and Game.use_passage(passage, from)
end

function Game.prayers_off(): boolean
	return not Prayer.is_any_active() or Prayer.deactivate_all()
end

function Read.stack_slot(slot: number, id: number, name: string, amount: number): InventoryLayout.Slot
	return {
		slot = slot,
		id = id,
		ids = { id },
		name = name,
		stackable = true,
		min = amount,
		max = amount,
		locked = false,
	}
end

function Read.bank_pouch(): InventoryLayout.Slot?
	local best: { id: number, name: string, rank: number }? = nil
	for _, item in ipairs(Bankmain.items() or {}) do
		local rank = table.find(Runepouch.POUCHES, item.name or "")
		if rank and (best == nil or rank > best.rank) and (Bankmain.count_ex(item.id) or 0) > 0 then
			best = { id = item.id, name = item.name or "", rank = rank }
		end
	end
	if best == nil then
		return nil
	end
	return {
		slot = 0,
		id = best.id,
		ids = { best.id },
		name = best.name,
		stackable = false,
		min = 1,
		max = 1,
		locked = false,
	}
end

function Read.casts_to_bring(with_pouch: boolean): number
	local alch = CONST.ALCH
	local pouch = if with_pouch then Read.pouch_runes() else {}
	local function stock(id: number): number
		return (Bankmain.count_ex(id) or 0) + (pouch[id] or 0)
	end
	local steps = math.min(stock(alch.nature), stock(alch.fire) // alch.fires_per_cast) // alch.casts.step
	local wanted = Random.int(alch.casts.min // alch.casts.step, alch.casts.max // alch.casts.step)
	local casts = math.min(wanted, steps) * alch.casts.step
	return if with_pouch then math.min(casts, alch.pouch_casts) else casts
end

function Read.carry_layout(): InventoryLayout.Layout
	local alch = CONST.ALCH
	local slots: { InventoryLayout.Slot } = {}
	for _, item in ipairs(Read.special_slots()) do
		table.insert(slots, {
			slot = #slots,
			id = item.id :: number,
			ids = item.ids or { item.id :: number },
			name = item.name or "",
			stackable = item.stackable == true,
			min = item.min or 1,
			max = item.max or 1,
			doses = item.doses,
			locked = false,
		})
	end
	local layout: InventoryLayout.Layout = { name = NAME, slots = slots }
	if not Read.can_alch() then
		return layout
	end
	local pouch = Read.bank_pouch()
	if pouch and Read.pouch_casts() > 0 then
		Log.log(NAME, `The rune pouch already holds {Read.pouch_casts()} alchs, bringing it as it is`)
		pouch.slot = #slots
		table.insert(slots, pouch)
		return layout
	end
	local casts = Read.casts_to_bring(pouch ~= nil)
	if casts == 0 then
		Log.log(NAME, "There aren't runes for 100 alchs in the bank, going without")
		return layout
	end
	Log.log(NAME, `Bringing runes for {casts} alchs`)
	local nature = Read.stack_slot(#slots, alch.nature, "Nature rune", casts)
	local fire = Read.stack_slot(#slots + 1, alch.fire, "Fire rune", casts * alch.fires_per_cast)
	if pouch then
		pouch.slot = #slots
		table.insert(slots, pouch)
		layout.pouch = { nature, fire } :: { any }
	else
		table.insert(slots, nature)
		table.insert(slots, fire)
	end
	return layout
end

function Game.withdraw_transport(): boolean
	local here = Walker.here()
	if here == nil then
		return false
	end
	local items, why = Transports.withdrawals(here, CONST.CITY_BANK)
	if items == nil then
		Log.log(NAME, `Couldn't plan the trip to Cam Torum: {why}`)
		return true
	end
	for _, item in ipairs(items) do
		if not Bankmain.withdraw(item.id, item.quantity) then
			return false
		end
	end
	S.leftovers = #items > 0
	return true
end

function Game.empty_inventory(): boolean
	local function empty(): boolean
		return Inventory.count_used() == 0
	end
	if empty() then
		return true
	end
	if not Bankmain.deposit_inventory() then
		return false
	end
	if not Game.wait_until(empty, CONST.DEPOSIT_MS) then
		Log.log(NAME, "The bank didn't take everything, carrying on without it")
	end
	return true
end

function Game.prepare(): string?
	local equipment = CONFIG.equipment
	if equipment == nil then
		return "pick an equipment layout"
	end
	if not Bankmain.open() then
		return "couldn't open a bank"
	end
	if not Game.empty_inventory() then
		return "couldn't deposit the inventory"
	end
	if table.find(BankRefill.needed() :: { any }, "Hitpoints") then
		local refilled, why = BankRefill.refill()
		if not refilled then
			Log.log(NAME, `Couldn't restore hitpoints at the bank: {why}`)
		end
	end
	if not EquipmentLayout.prepare(equipment) then
		return "couldn't put on the equipment layout"
	end
	if not Bankmain.open() then
		return "couldn't open a bank"
	end
	if not Game.empty_inventory() then
		return "couldn't deposit the old equipment"
	end
	local carry = Read.carry_layout()
	if not InventoryLayout.withdraw(carry) then
		return "couldn't get the special attack equipment and the alch runes from the bank"
	end
	S.carry = carry
	if not Game.withdraw_transport() then
		return "couldn't withdraw the items for the trip to Cam Torum"
	end
	Bankmain.close()
	return nil
end

function Game.deposit_leftovers(): boolean
	local carry = S.carry
	if carry == nil or not Bankmain.open() or not InventoryLayout.deposit_diff(carry) then
		return false
	end
	Bankmain.close()
	return true
end

function Game.left_click_crates(loc: Host.Loc): boolean?
	local crates = CONST.BREW.crates
	local function is_left(): boolean
		local top = Minimenu.left_click()
		return top ~= nil and top.option == crates.option
	end
	if not Objects.hover(loc) then
		return nil
	end
	if is_left() then
		return true
	end
	Log.log(NAME, `Making "{crates.option}" the left click on the supply crates`)
	if Minimenu.set_left_click(crates.option, crates.name) or (Objects.hover(loc) and is_left()) then
		return true
	end
	Log.log(NAME, "Couldn't change the left click, taking supplies through the menu")
	return false
end

function Game.take_supplies(): boolean
	local crates = CONST.BREW.crates
	local me = Read.position()
	local loc = if me then Objects.nearest(crates.id, me) else nil
	if loc == nil then
		return false
	end
	local free = Inventory.free_slots() or 0
	if S.crates_left == nil then
		S.crates_left = Game.left_click_crates(loc)
	end
	return Objects.interact(loc, crates.option, nil, nil, nil, S.crates_left ~= true)
		and Game.wait_until(function(): boolean
			return (Inventory.free_slots() or 0) < free
		end, CONST.BREW.step_ms)
end

function Game.collect_grubs(): boolean
	local brew = CONST.BREW
	local me = Read.position()
	local loc = if me then Objects.nearest(brew.sapling.id, me) else nil
	local before = Inventory.count(brew.grub) or 0
	if loc == nil or not Objects.approach(loc, brew.sapling.option) then
		return false
	end
	Game.wait_count(brew.grub, function(): boolean
		local step = Read.brew_step()
		return step ~= "collect"
	end)
	return (Inventory.count(brew.grub) or 0) > before
end

function Game.grind_grubs(): boolean
	local brew = CONST.BREW
	local before = Inventory.count(brew.paste) or 0
	if not Inventory.combine(brew.pestle, brew.grub) then
		return false
	end
	Game.wait_count(brew.paste, function(): boolean
		return Read.brew_step() ~= "grind"
	end)
	return (Inventory.count(brew.paste) or 0) > before
end

function Game.mix_potions(): boolean
	local brew = CONST.BREW
	local before = Read.potions()
	if not Inventory.combine(brew.paste, brew.vial) then
		return false
	end
	Game.wait_count(brew.paste, function(paste: number): boolean
		return paste == 0 or not Inventory.contains(brew.vial) or Read.potions() >= Read.potion_goal()
	end)
	local made = Read.potions() - before
	stats.potions += math.max(0, made)
	return made > 0
end

function Game.brew(): boolean
	local brew = CONST.BREW
	local me = Read.position()
	if me == nil then
		return false
	end
	if Walker.distance(me, brew.spot) > brew.reach then
		Log.log(NAME, `Going to make {Read.potion_goal()} moonlight potions`)
		return Game.walk(brew.spot, { near = brew.near, transports = false })
	end
	local step = Read.brew_step()
	Random.sleep(brew.pause[1], brew.pause[2])
	if step == "take" then
		return Game.take_supplies()
	elseif step == "collect" then
		return Game.collect_grubs()
	elseif step == "grind" then
		return Game.grind_grubs()
	elseif step == "mix" then
		return Game.mix_potions()
	elseif step == "clear" then
		return Inventory.shift_drop(Read.junk())
	elseif step == "full" then
		S.restock = "there's no room for potions"
		return true
	end
	Log.log(NAME, `{Read.potions()} moonlight potions ready`)
	S.brewing, S.spare_slots = false, Read.roll(brew.spare_slots)
	Antiban.do_antiban()
	return true
end

function Game.drink(): boolean
	local before = Prayer.points() or 0
	Log.log(NAME, `Drinking a moonlight potion at {before} prayer`)
	for _, potion in ipairs(CONST.POTIONS) do
		if Inventory.contains(potion) then
			if not Inventory.interact(potion, CONST.DRINK.option) then
				return false
			end
			break
		end
	end
	S.drank_at = time()
	S.restore_at = Read.roll(CONST.RESTORE_AT)
	return Game.wait_until(function(): boolean
		return (Prayer.points() or 0) > before
	end, CONST.DRINK.wait_ms)
end

function Game.engage(): boolean
	local npc = Read.opponent()
	if npc == nil then
		return true
	end
	if not Npcs.interact(npc, "Attack") then
		return Npcs.refresh(npc) == nil
	end
	Game.wait_until(function(): boolean
		return Read.fighting() ~= nil or Npcs.refresh(npc) == nil
	end, CONST.ENGAGE_MS)
	S.fought_at = time()
	return true
end

function Game.rearm(): boolean
	local equipment = CONFIG.equipment
	if equipment == nil or not EquipmentLayout.equip(equipment) then
		return false
	end
	Game.engage()
	return true
end

function Game.special(): boolean
	local special = CONFIG.special_equipment
	if special == nil then
		return true
	end
	local energy = SpecialAttack.energy() or 0
	local swapped = not Read.wearing_special()
	if swapped then
		Log.log(NAME, `Switching to {special.name} at {energy}% special attack energy`)
		if not EquipmentLayout.equip(special) then
			return false
		end
	end
	local function used(): boolean
		return (SpecialAttack.energy() or 0) < energy
	end
	if not SpecialAttack.is_enabled() and not SpecialAttack.enable() and not used() then
		return false
	end
	if not used() then
		if swapped then
			Game.engage()
		end
		Game.wait_until(function(): boolean
			return used() or Read.opponent() == nil
		end, CONST.ENGAGE_MS)
	end
	if used() then
		Log.log(NAME, "Special attack used")
		return true
	end
	return Read.opponent() == nil
end

function Game.alch(slot: number)
	local item = Inventory.item(slot)
	if item == nil then
		return
	end
	local before = Inventory.count_ex(item.id) or 0
	Log.log(NAME, `High alching {item.name or item.id}`)
	local alched = Magic.open()
		and Magic.cast(CONST.ALCH.spell)
		and Inventory.click_slot(slot)
		and Game.wait_until(function(): boolean
			return (Inventory.count_ex(item.id) or 0) < before
		end, CONST.ALCH.wait_ms)
	if alched then
		S.alch_misses[item.id] = nil
		return
	end
	S.alch_misses[item.id] = (S.alch_misses[item.id] or 0) + 1
	if Magic.has_selected() then
		Magic.deselect()
	end
	Log.log(NAME, `The alch on {item.name or item.id} didn't go through`)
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
		names[item.id] = string.lower(item.name or "")
	end
	for id, name in pairs(names) do
		local gained = (Inventory.count_ex(id) or 0) - before[id]
		if gained > 0 then
			Notify.drop(id, gained, name == CONST.BLADES)
		end
	end
end

function Game.drop_potion(): boolean
	for _, potion in ipairs(CONST.POTIONS) do
		for _, item in ipairs(Inventory.items() or {}) do
			if item.id == potion then
				Log.log(NAME, "Dropping a moonlight potion to make room")
				return Inventory.shift_drop_slots({ item.slot })
			end
		end
	end
	return false
end

function Game.loot(item: GroundItem)
	local wanted, mixed = Read.pile(item)
	local before: { [number]: number } = {}
	for _, drop in ipairs(wanted) do
		before[drop.id] = Inventory.count_ex(drop.id) or 0
	end
	local why: string?
	if not mixed then
		why = select(2, GroundItems.take_pile({ x = item.x, y = item.y }))
	end
	if mixed or (why ~= nil and why ~= "full") then
		why = Game.take_each((Read.pile(item)))
	end
	Game.report_drops(wanted, before)
	if why == "full" then
		S.looted = false
		local alchable = Read.alchable()
		if alchable ~= nil then
			Game.alch(alchable)
		elseif not Game.drop_potion() then
			S.restock = "the inventory is full"
		end
		return
	end
	if why ~= nil then
		S.skipped_loot[Read.loot_key(item)] = time() + Random.int(CONST.LOOT_RETRY_MS[1], CONST.LOOT_RETRY_MS[2])
	end
	Game.tally(why == nil, `Couldn't take {item.name or item.id} at {item.x}, {item.y}, trying again shortly`)
end

function Game.loot_all()
	local me = Read.position()
	if me == nil then
		return
	end
	local drops = Read.drops()
	local route, length = Read.route(Read.piles(drops), me, S.spot or me)
	Log.log(NAME, `Looting {#drops} drops from {#route} tiles, {length} tiles of walking`)
	S.loot_lead = Read.roll(CONST.LOOT_LEAD_MS)
	for _, pile in ipairs(route) do
		if S.restock then
			return
		end
		Game.loot(pile.items[1])
	end
end

function Game.loot_last()
	if S.blocked then
		return
	end
	if time() - S.dead.at <= CONST.DEATH_MS then
		Random.sleep(CONST.DROP_WAIT_MS[1], CONST.DROP_WAIT_MS[2])
	end
	for _ = 1, CONST.LAST_LOOT_ROUNDS do
		if S.restock or #Read.drops() == 0 then
			return
		end
		Game.loot_all()
	end
end

function Game.deliver(): boolean
	local essence = CONST.ESSENCE
	local held = Read.essence()
	local me = Read.position()
	if me == nil then
		return false
	end
	if
		Walker.distance(me, essence.spot) > essence.near
		and not Game.walk(essence.spot, { near = essence.near, transports = false })
	then
		return false
	end
	local keeper = Npcs.nearest(essence.keeper, me)
	if keeper == nil or not Npcs.approach(keeper, essence.option) then
		return false
	end
	if not ChatOptions.continue_until_option(essence.topic) then
		return false
	end
	local handed = Game.wait_until(function(): boolean
		if Read.essence() > 0 and ChatOptions.contains_continue() then
			ChatOptions.continue_chat()
		end
		return Read.essence() == 0
	end, essence.wait_ms)
	if handed then
		Log.log(NAME, `Handed {held} sulphurous essence to {essence.keeper}`)
	end
	return handed
end

function Game.hop(): boolean
	Log.log(NAME, "Other players have the naguas here, hopping to another world")
	if not WorldSwitcher.open() then
		return false
	end
	local current = WorldSwitcher.current()
	local worlds: { number } = {}
	for _, row in ipairs(WorldSwitcher.rows() or {}) do
		local players = row.players or 0
		if row.members and row.available and row.world ~= current and players > 0 and players <= CONST.HOP_PLAYERS then
			table.insert(worlds, row.world)
		end
	end
	return WorldSwitcher.random(worlds)
end

function Game.keep_inventory()
	S.kept = {}
	for _, item in ipairs(Inventory.items() or {}) do
		S.kept[item.id] = true
	end
end

function Game.leave_for_good()
	Log.log(NAME, "Leaving Neypotzli")
	for _ = 1, CONST.LEAVE_TRIES do
		local region = Read.region()
		if not Read.is_inside(region) then
			break
		end
		local owes = Read.owes_essence()
		if region == "prison" then
			Prayer.activate({ CONST.PROTECT })
		else
			Game.prayers_off()
		end
		if region == "shrine" and owes then
			S.deliver_misses += if Game.deliver() then 0 else 1
		elseif owes then
			Game.pass(if region == "prison" then "shrine" else "prison")
		else
			Game.pass("city")
		end
	end
	if Read.region() ~= "prison" then
		Game.prayers_off()
	end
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

	Antiban.add_task(function()
		S.deliver = true
	end, CONST.ESSENCE.every_minutes * MINUTE, 0.33)

	Antiban.add_walk_task(AntibanTasks.adjust_camera, 2 * MINUTE, 0.33)
	Antiban.add_walk_task(AntibanTasks.small_camera_rotation, 4 * MINUTE, 0.33)
	Antiban.add_walk_task(AntibanTasks.random_right_click, 5 * MINUTE, 0.33)
	Antiban.add_walk_task(AntibanTasks.random_tab, 6 * MINUTE, 0.33)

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
	S.restore_at, S.spare_slots = Read.roll(CONST.RESTORE_AT), Read.roll(CONST.BREW.spare_slots)
	S.quiet_after, S.idle_after = Read.roll(CONST.CALM.quiet_ms), Read.roll(CONST.CALM.idle_ms)
	S.loot_lead = Read.roll(CONST.LOOT_LEAD_MS)
	S.special_at = Read.roll(CONST.SPECIAL.at)
	Game.keep_inventory()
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
	local key = `{stats.kills}/{stats.potions}/{stats.failures}`
	if key == CONST.REPORT.counters_key then
		return
	end
	CONST.REPORT.counters_key = key
	Host.report_counters({
		{ id = "kills", label = "Kills", value = stats.kills },
		{ id = "potions", label = "Potions made", value = stats.potions },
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
	S.moves = 0
	S.last_progress_at, S.fought_at = time(), time()
	Log.log(NAME, `Killed a sulphur nagua ({stats.kills} so far)`)
end

function Loop.check_timeouts()
	local t = CONFIG.timeouts
	local idle = time() - S.last_progress_at
	local reason: string? = nil
	if idle >= t.idle_minutes * 60000 then
		reason = `no progress for {t.idle_minutes} minutes`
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

function Loop.go(goal: Region): State
	plan.goal = goal
	return "PASS"
end

function Loop.gear_state(): State?
	local equipment = CONFIG.equipment
	if S.spending and not Read.special_ready(0) then
		S.spending, S.special_at = false, Read.roll(CONST.SPECIAL.at)
		Log.log(NAME, `Out of special attack energy, the next one is at {S.special_at}%`)
	end
	local opponent = Read.opponent()
	if not S.spending and S.chores and opponent ~= nil and Read.special_ready(CONST.SPECIAL.at.min) then
		S.spending, S.chores = true, false
	end
	if S.spending then
		return if opponent ~= nil then "SPECIAL" else nil
	end
	if equipment ~= nil and EquipmentLayout.matches(equipment) == false then
		return "REARM"
	end
	return nil
end

function Loop.reset_quiet()
	S.quiet_since, S.idle_since = 0, 0
end

function Loop.give_up_waiting(nearby: Nearby)
	local waited = (time() - S.quiet_since) // 1000
	Log.log(
		NAME,
		`Nothing has attacked for {waited} seconds: {nearby.total} naguas within {CONST.CALM.tiles} tiles, {nearby.idle} idle and {nearby.taken} on other players`
	)
	S.calm = true
	S.quiet_after, S.idle_after = Read.roll(CONST.CALM.quiet_ms), Read.roll(CONST.CALM.idle_ms)
	S.resets += 1
	S.moves += 1
	if S.moves <= CONST.CALM.max_moves then
		S.last_progress_at = time()
	end
	Game.tally(S.resets <= #CONST.COMBAT_AREAS, "The naguas still don't attack after moving away")
end

function Loop.watch_naguas(me: Tile, area: CombatArea)
	local now = time()
	local foe = Read.fighting()
	local hunted = #Read.hunters() > 0
	if foe then
		S.foe = foe.index
	end
	if foe or not hunted then
		S.fought_at = now
	end
	if hunted then
		S.resets, S.crowded = 0, false
	end
	if hunted or foe or not S.settled or Read.outside(me, area) > CONST.LEASH then
		Loop.reset_quiet()
		return
	end
	local nearby = Read.nearby(me)
	if not S.calm then
		S.crowded = S.crowded or nearby.taken > 0
	end
	if S.quiet_since == 0 then
		S.quiet_since = now
	end
	if nearby.idle == 0 then
		S.idle_since = 0
	elseif S.idle_since == 0 then
		S.idle_since = now
	end
	local ignored = S.idle_since > 0 and now - S.idle_since >= S.idle_after
	if not S.calm and (ignored or now - S.quiet_since >= S.quiet_after) then
		Loop.give_up_waiting(nearby)
	end
end

function Loop.watch_items()
	for _, item in ipairs(GroundItems.find() or {}) do
		S.floor[item.id] = true
	end
	for _, item in ipairs(Inventory.items() or {}) do
		if item.name ~= nil and Read.takes(item.name, Read.stackable(item.id)) then
			S.kept[item.id] = true
		end
	end
end

function Loop.check_room()
	local room = Read.room()
	if S.restock == nil and room <= CONST.LEAVE_ROOM then
		S.restock = `only {room} slots are left for drops and potions`
	end
end

function Loop.switch_area(): boolean
	local others: { CombatArea } = {}
	for _, area in ipairs(CONST.COMBAT_AREAS) do
		if area ~= S.area then
			table.insert(others, area)
		end
	end
	if #others == 0 or S.resets > #others then
		return false
	end
	Log.log(NAME, "Moving to another combat area")
	S.area, S.spot, S.calm = others[Random.int(1, #others)], nil, false
	Loop.reset_quiet()
	return true
end

function Loop.pick_tile(me: Tile): CombatArea
	local area = S.area or Read.start_area(me)
	S.area = area
	if S.spot == nil then
		local spot = Read.pick_tile(area)
		Log.log(NAME, `Standing at {spot.x}, {spot.y}`)
		S.spot, S.settled = spot, false
	end
	return area
end

function Read.should_top_up(points: number): boolean
	return points * 100 < (Stats.real_level("Prayer") or 0) * CONST.TOP_UP_PERCENT
		and Read.potions() > 0
		and time() - S.drank_at >= CONST.DRINK.gap_ms
end

function Loop.chore_state(points: number, leaving: boolean): State?
	if Read.should_top_up(points) then
		return "DRINK"
	end
	if #Read.junk() > 0 then
		return "TIDY"
	end
	local drops = Read.drops()
	if S.restock == nil and #drops > 0 and (leaving or not S.looted or Read.loot_due(drops)) then
		return "LOOT"
	end
	return if Read.alchable() ~= nil then "ALCH" else nil
end

function Loop.prison_state(me: Tile): State
	Loop.track_kill()
	if S.returning then
		S.calm, S.returning = false, false
	end
	local area = Loop.pick_tile(me)
	Loop.watch_naguas(me, area)
	Loop.watch_items()
	Loop.check_room()
	S.deliver = S.deliver and Read.owes_essence()
	if Read.in_danger() then
		S.blocked, S.finished = "hitpoints fell low without Protect from Melee", true
		return "LOADING"
	end
	local points = Prayer.points() or 0
	local thirsty = points <= S.restore_at and time() - S.drank_at >= CONST.DRINK.gap_ms
	S.brewing = S.brewing or (thirsty and Read.potions() == 0)
	if thirsty and points == 0 and Read.potions() > 0 then
		return "DRINK"
	end
	if points > 0 then
		local prayers = S.prayers or table.clone(Read.offensive())
		if S.prayers == nil then
			table.insert(prayers, 1, CONST.PROTECT)
			S.prayers = prayers
			Log.log(NAME, `Praying {table.concat(prayers, ", ")}`)
		end
		if not Prayer.is_active(prayers) then
			return "PRAY"
		end
	end
	if Combat.auto_retaliate() == false then
		return "RETALIATE"
	end
	local leaving = S.restock ~= nil or S.brewing or S.calm or S.deliver
	if not leaving and not S.settled then
		return "SETTLE"
	end
	S.looted = S.looted and S.chores
	S.chores = S.chores
		or leaving
		or thirsty
		or Read.loot_due(Read.drops())
		or (Read.special_ready(S.special_at) and Read.opponent() ~= nil)
	if S.chores then
		local chore = Loop.chore_state(points, leaving)
		if chore then
			return chore
		end
	end
	if leaving then
		S.chores, S.spending = false, false
		if S.restock ~= nil then
			return Loop.go(if Read.owes_essence() then "shrine" else "city")
		elseif S.brewing then
			return Loop.go("grove")
		elseif not S.deliver and Loop.switch_area() then
			return "WAIT"
		elseif not S.deliver and S.crowded then
			return "HOP"
		end
		return Loop.go("shrine")
	end
	local gear = Loop.gear_state()
	if gear then
		return gear
	end
	S.chores = false
	if time() - S.fought_at >= CONST.STUCK_MS then
		return "ENGAGE"
	end
	if Read.fighting() ~= nil then
		return "FIGHT"
	end
	local outside = Read.outside(me, area)
	if outside > CONST.LEASH or (outside > 0 and #Read.hunters() == 0) then
		S.spot = nil
	end
	return "WAIT"
end

function Loop.get_state(): State
	local s = game_state()
	if not (s.game_state == GameState.LOGGED_IN and s.position ~= nil) then
		return if Read.scene_loading(s) then "LOADING" else "LOGIN"
	end
	Loop.watch_progress(s)
	Loop.report_counters()

	if Read.died() then
		S.blocked, S.finished = "the character died", true
		return "LOADING"
	end
	local region = Read.region()
	local me = Read.position()
	if me ~= nil and region == "prison" then
		return Loop.prison_state(me)
	end
	S.area, S.spot, S.fought_at = nil, nil, time()
	Loop.reset_quiet()
	S.returning = S.calm
	if Prayer.is_any_active() then
		return "UNPRAY"
	end
	if region == "shrine" then
		S.deliver = false
		return if Read.owes_essence() then "DELIVER" else Loop.go("prison")
	end
	if Read.is_inside(region) then
		Loop.check_room()
		if S.restock then
			return Loop.go(if Read.owes_essence() then "prison" else "city")
		end
		S.brewing = S.brewing or Read.potions() == 0
		if not S.brewing then
			return if Read.should_top_up(Prayer.points() or 0) then "DRINK" else Loop.go("prison")
		end
		return if region == "grove" then "BREW" else Loop.go("grove")
	end
	if S.restock then
		return "BANK"
	end
	if region ~= "city" then
		return "TRAVEL"
	end
	return if S.leftovers then "DEPOSIT" else Loop.go("antechamber")
end

Handler.states = {
	LOADING = function()
		sleep(100)
	end,
	LOGIN = function()
		Game.sign_in()
	end,
	BANK = function()
		Log.log(NAME, `Banking: {S.restock}`)
		local problem = Game.prepare()
		Game.tally(problem == nil, `Couldn't get ready: {problem}`)
		if problem == nil then
			S.restock, S.last_progress_at = nil, time()
			Game.keep_inventory()
			Antiban.do_antiban()
		end
	end,
	TRAVEL = function()
		Log.log(NAME, "Travelling to the Cam Torum bank")
		Game.tally(Game.walk(CONST.CITY_BANK, { near = CONST.BANK_NEAR }), "Couldn't reach Cam Torum")
	end,
	DEPOSIT = function()
		Log.log(NAME, "Depositing what's left from the trip")
		local deposited = Game.deposit_leftovers()
		S.leftovers = not deposited
		Game.tally(deposited, "Couldn't deposit what's left from the trip")
	end,
	PASS = function()
		Log.log(NAME, `Heading to the {plan.goal}`)
		Game.tally(Game.pass(plan.goal), `Couldn't get through to the {plan.goal}`)
	end,
	UNPRAY = function()
		Log.log(NAME, "Away from the naguas, turning the prayers off")
		Game.tally(Game.prayers_off(), "The prayers didn't turn off")
	end,
	BREW = function()
		local brewed = Game.brew()
		if brewed then
			S.last_progress_at = time()
		end
		Game.tally(brewed, "Making potions didn't go as planned, trying again")
	end,
	DELIVER = function()
		local delivered = Game.deliver()
		S.deliver_misses = if delivered then 0 else S.deliver_misses + 1
		Game.tally(delivered, "Couldn't hand in the sulphurous essence")
	end,
	PRAY = function()
		Game.tally(Prayer.activate(S.prayers or { CONST.PROTECT }), "The prayers didn't switch on")
	end,
	DRINK = function()
		Game.tally(Game.drink(), "The moonlight potion didn't go down")
	end,
	TIDY = function()
		Game.tally(Inventory.shift_drop(Read.junk()), "Couldn't drop what's left from the potions")
	end,
	REARM = function()
		Log.log(NAME, "Putting the equipment layout back on")
		Game.tally(Game.rearm(), "Couldn't put the equipment layout back on")
	end,
	SPECIAL = function()
		if Game.special() then
			S.special_misses = 0
			return
		end
		S.special_misses += 1
		if S.special_misses >= CONST.SPECIAL.max_misses then
			Log.log(NAME, "The special attack keeps failing, fighting on without it")
		end
	end,
	LOOT = function()
		S.looted = true
		Game.loot_all()
		if Player.attacking() == nil and not Read.special_ready(CONST.SPECIAL.at.min) then
			Game.engage()
		end
		S.fought_at = time()
	end,
	ALCH = function()
		local slot = Read.alchable()
		if slot ~= nil then
			Game.alch(slot)
		end
	end,
	RETALIATE = function()
		Log.log(NAME, "Turning auto retaliate on")
		Game.tally(Combat.set_auto_retaliate(true), "Auto retaliate didn't turn on")
	end,
	SETTLE = function()
		local spot = S.spot
		if spot then
			S.settled = Game.walk(spot, { near = 0, transports = false })
			Game.tally(S.settled, "Couldn't walk to the tile to stand on")
		end
	end,
	ENGAGE = function()
		Log.log(NAME, "A nagua is after us but hasn't reached us, attacking it")
		Game.tally(Game.engage(), "Couldn't attack the sulphur nagua")
	end,
	HOP = function()
		local hopped = Game.hop()
		S.crowded = false
		if hopped then
			Log.log(NAME, `Hopped to world {WorldSwitcher.current() or "?"}`)
			S.spot, S.calm, S.resets = nil, false, 0
			Loop.reset_quiet()
		end
		Game.tally(hopped, "Couldn't hop to another world")
	end,
	WAIT = function()
		if not Antiban.do_antiban(true, false, false) then
			Random.sleep(200, 600)
		end
	end,
	FIGHT = function()
		if not Antiban.do_antiban(true, false, false) then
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

function Show.combat_areas()
	for index, combat_area in ipairs(CONST.COMBAT_AREAS) do
		local area = Read.bounds(combat_area)
		local tiles: { { x: number, y: number } } = {}
		for x = area.x1, area.x2 do
			for y = area.y1, area.y2 do
				table.insert(tiles, { x = x, y = y })
			end
		end
		DebugDraw.outline(tiles, Draw.GREEN, 3)
		DebugDraw.label({ x = (area.x1 + area.x2) / 2, y = area.y2 }, `Combat area {index}`, Draw.GREEN, true)
	end
end

function Loop.restore_tabs()
	if Toplevel.has_interface() then
		return
	end
	Inventory.open()
	ChatTabs.open("all")
end

function Loop.wrap_up()
	if Read.is_inside(Read.region()) then
		Game.loot_last()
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

		if state ~= "FIGHT" and state ~= "WAIT" then
			Antiban.do_async_tasks("outside")
		end
		sleep(Random.int(60, 140))
	end
end

function Loop.run()
	Game.apply_settings(Host.settings())
	Log.log(NAME, `{NAME} started`)
	Game.setup()
	local problem = Read.problem()
	if problem then
		Log.log(NAME, `Can't start: {problem}`)
		Handoff.blocked(problem)
		return
	end
	if not (Read.is_inside(Read.region()) and Read.ready()) then
		S.restock = "getting ready for Neypotzli"
	end
	S.last_progress_at, S.failures_in_row = time(), 0
	Loop.hook_antiban_timeouts()
	DebugDraw.set(CONST.COMBAT_LAYER, Show.combat_areas)

	local ok, err = pcall(Loop.main)
	if not ok then
		pcall(Game.leave_for_good)
		error(err, 0)
	end
	Loop.wrap_up()
	Log.log(NAME, "Done")
end

Loop.run()
