--!strict
local Host = require("@volcren/host")
local game_state = Host.game_state
local sleep = Host.sleep
local time = Host.time
type ClientState = Host.ClientState
type Npc = Host.Npc
type GroundItem = Host.GroundItem
local Antiban = require("@volcren/antiban")
local AntibanTasks = require("@volcren/antiban_tasks")
local Arena = require("./arena")
local BankRefill = require("@volcren/bank_refill")
local Bankmain = require("@volcren/bankmain")
local Biometrics = require("@volcren/biometrics")
local Camera = require("@volcren/camera")
local Chat = require("@volcren/chat")
local ChatOptions = require("@volcren/chat_options")
local ChatTabs = require("@volcren/chat_tabs")
local Combat = require("@volcren/combat")
local CombatSafeSpot = require("@volcren/combat_safespot")
local Consumables = require("@volcren/consumables")
local EquipmentLayout = require("@volcren/equipment_layout")
local Ferox = require("@volcren/ferox")
local GameState = require("@volcren/game_state")
local Gravestone = require("@volcren/gravestone")
local GroundItems = require("@volcren/ground_items")
local Handoff = require("@volcren/handoff")
local House = require("@volcren/house")
local Inventory = require("@volcren/inventory")
local InventoryLayout = require("@volcren/inventory_layout")
local ItemData = require("@volcren/item_data")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local Magic = require("@volcren/magic")
local Notify = require("@volcren/notify")
local NpcHealth = require("@volcren/npc_health")
local Npcs = require("@volcren/npcs")
local Objects = require("@volcren/objects")
local Pets = require("@volcren/pets")
local Player = require("@volcren/player")
local Players = require("@volcren/players")
local Prayer = require("@volcren/prayer")
local PrayerFlick = require("@volcren/prayer_flick")
local PrayerLayout = require("@volcren/prayer_layout")
local Projectiles = require("@volcren/projectiles")
local Random = require("@volcren/random")
local Ratbone = require("./ratbone")
local Runepouch = require("@volcren/runepouch")
local SpecialAttack = require("@volcren/special_attack")
local Stats = require("@volcren/stats")
local StatsReport = require("@volcren/stats_report")
local Supplies = require("./supplies")
local Toplevel = require("@volcren/toplevel")
local Transports = require("@volcren/transports")
local Walker = require("@volcren/walker")
local Wornitems = require("@volcren/wornitems")

type Tile = Arena.Tile

local NAME = "Scurrius"

local CONST = {
	REPORT = { counters_key = "" },
	BOSS = "Scurrius",
	EATING_POSE = 10689,
	LAST_PHASE = { 10694, 10696, 10706 },
	RAT = "Giant rat",
	PRIVATE = "Climb-through (private)",
	SKIP_CONFIRM = "Yes, and don't ask again.",
	PUBLIC = "Climb-through (normal)",
	CONFIRM = "climb through the broken bars",
	CROSS = "Cross",
	ESCAPE = "Quick-escape",
	EAT_PILE = "Eat",
	KILL_TEXT = "Your Scurrius kill count is",
	DEATH_TEXT = "Oh dear, you are dead!",
	BAG_FULL = "the inventory is full",
	PETS = { 28801 },
	NOTABLE = { [28798] = true, [10976] = true, [10977] = true } :: { [number]: boolean },
	MELEE = "Protect from Melee",
	OVERHEADS = { [2640] = "Protect from Magic", [2642] = "Protect from Missiles" } :: { [number]: string },
	FLICK_MS = 20000,
	OFFENSIVE = {
		burst_of_strength = true,
		clarity_of_thought = true,
		superhuman_strength = true,
		improved_reflexes = true,
		ultimate_strength = true,
		incredible_reflexes = true,
		sharp_eye = true,
		hawk_eye = true,
		eagle_eye = true,
		deadeye = true,
		mystic_will = true,
		mystic_lore = true,
		mystic_might = true,
		mystic_vigour = true,
		rigour = true,
		chivalry = true,
		piety = true,
		augury = true,
		zeal = true,
	} :: { [string]: boolean },
	SHOT_LANDED_MS = 60,
	EAT_AT = { mode = 45, min = 36, max = 56 },
	EAT_SHARE = 0.65,
	RESTORE_AT = { mode = 20, min = 12, max = 30 },
	BOOST_DROP = { mode = 5, min = 3, max = 8 },
	BOOST_MIN_HP = 40,
	LEAVE_HP = 35,
	MIN_FOOD = 3,
	LOOT_MIN_HP = 25,
	MAX_FAILED_TAKES = 5,
	WRAP_UP_TAKES = 20,
	PRIZE_RETRY_MS = { 600, 1200 },
	EMPTIES = { [10012] = true, [229] = true } :: { [number]: boolean },
	MIN_PRAYER = 30,
	KILL_MARGIN = 1.15,
	KILL_LEARN = 0.3,
	ATTACK_GAP_MS = 1800,
	RETARGET_GAP_MS = 700,
	STRUCK_TICKS = 3,
	MISTAKES_RANGE = { 3, 10 },
	MISTAKE_MIN_HP = 70,
	SLOW_TICKS = { 1, 2 },
	TICK_MS = 600,
	EAT_GAP_MS = 1800,
	DRINK_GAP_MS = 1800,
	BOOST_GAP_MS = 4000,
	PRAY_ATTEMPTS = 3,
	PRAY_GAP_MS = 700,
	DODGE_MOVE_MS = 1800,
	HOLD_GAP_MS = 1200,
	REACT_MS = { 60, 190 },
	DROP_WAIT_MS = 1200,
	DROP_LATE_MS = 5000,
	DEPOSIT_WAIT_MS = 2400,
	PILE_COOLDOWN_MS = 600000,
	PILE_WAIT_MS = 9000,
	PILE_MISSING = 25,
	ENTER_WAIT_MS = 12000,
	LEAVE_WAIT_MS = 9000,
	TELEPORT_WAIT_MS = 9000,
	GRAVE_APPEARS_MS = 5000,
	TAKE_ONE_MS = { base = 2400, per_tile = 600 },
	LOOT_RETRY_MS = { 3000, 6000 },
	SPELL = { house = "Teleport to House", varrock = "Varrock Teleport", book = "standard" },
	LEVEL = { house = 40, varrock = 25 },
	HOUSE_TABLET_OPTION = "Inside",
	FEROX_RING = "Ring of dueling: Ferox Enclave",
	SUPPLIES_FRESH_MS = 20000,
	POLL_MS = 40,
}

type Reserve = { prayer: number, health: number }

local BOOST_STATS = {
	melee = { "Strength", "Attack" },
	ranged = { "Ranged" },
	magic = { "Magic" },
} :: { [string]: { string } }

local Read, Game, Fight, Grave, Loop, Handler = {}, {}, {}, {}, {}, {}

local CONFIG = {
	max_kills = 0,
	ignore_rats_hp = 200,
	flick_offensive = false,
	use_supply_drops = false,
	mistakes = 5,
	flicked = nil :: string?,
	max_deaths = 3,
	max_grave_fee = 500000,
	public = false,
	restore = Supplies.NONE,
	ratbone = false,
	ratbone_next = Ratbone.NOTHING,
	picked_gear = nil :: EquipmentLayout.Layout?,
	picked_special = nil :: EquipmentLayout.Layout?,
	picked_bag = nil :: InventoryLayout.Layout?,
	gear = nil :: EquipmentLayout.Layout?,
	special = nil :: EquipmentLayout.Layout?,
	special_weapon = nil :: number?,
	special_room = 0,
	bag = nil :: InventoryLayout.Layout?,
	prayers = nil :: PrayerLayout.Layout?,
	loot = {} :: { [string]: string },
	timeouts = { idle_minutes = 8, max_failures = 6 },
}

local stats = { kills = 0, deaths = 0, spines = 0, dodges = 0 }

type State =
	"LOADING"
	| "LOGIN"
	| "UNPRAY"
	| "GRAVE_TRAVEL"
	| "GRAVE"
	| "CLEAR_BAG"
	| "LEAVE"
	| "HOUSE"
	| "FEROX"
	| "BANK"
	| "TRAVEL"
	| "ENTER"
	| "CROSS"
	| "DODGE"
	| "STEP_IN"
	| "HOLD"
	| "EAT"
	| "DRINK"
	| "BOOST"
	| "OVERHEAD"
	| "PRAY"
	| "WEAR_SPECIAL"
	| "ARM_SPECIAL"
	| "DISARM_SPECIAL"
	| "WEAR_USUAL"
	| "ATTACK"
	| "FIGHT"
	| "SWEEP"
	| "LOOT"
	| "FOOD_PILE"
	| "WAIT"

local S = {
	finished = false,
	blocked = nil :: string?,
	antiban_began_at = 0,
	last_progress_at = 0,
	last_xp = 0,
	failures_in_row = 0,
	failed_takes = 0,
	trip_kills = 0,
	supplies = nil :: Reserve?,
	kill_cost = nil :: Reserve?,
	restock = nil :: string?,
	pool_tried = false,
	recovering = false,
	clear_bag = false,
	chat_seen = 0,
	eat_at = CONST.EAT_AT.mode,
	restore_at = CONST.RESTORE_AT.mode,
	boost_drop = CONST.BOOST_DROP.mode,
	ate_at = 0,
	drank_at = 0,
	boosted_at = 0,
	pray_failures = 0,
	attacked_at = 0,
	attacked = -1,
	hovered = -1,
	struck = {} :: { [number]: number },
	slow_until = 0,
	ignored_waves = {} :: { [number]: boolean },
	answers = {} :: { [string]: string },
	prayed_at = 0,
	dodged_at = 0,
	dodge_to = nil :: Tile?,
	shot_tick = -1,
	last_phase = false,
	phase_of = -1,
	rat = -1,
	boss = -1,
	boss_hp = math.huge,
	refused = -1,
	overhead = CONST.MELEE,
	boss_dead_at = 0,
	floor_items = 0,
	drop_seen = false,
	pile_at = -CONST.PILE_COOLDOWN_MS,
	special_failed = false,
	style = nil :: string?,
	range = 1,
	ratbone_worn = nil :: number?,
	ratbone_failed = false,
	others_done = false,
	others_failed = {} :: { [number]: boolean },
	last_hp = 0,
	skipped_loot = {} :: { [string]: number },
	skip = {} :: { [string]: boolean },
}

local report = StatsReport.new()

function Read.position(): Tile?
	local pos = game_state().position
	return if pos then { x = pos.x, y = pos.y, plane = pos.plane or 0 } else nil
end

function Read.scene_loading(s: ClientState): boolean
	return s.game_state == GameState.LOADING or s.game_state == GameState.HOPPING
end

function Read.roll(range: { mode: number, min: number, max: number }): number
	return Biometrics.random_mode_integer(range.mode, range.min, range.max)
end

local known_ids: { [string]: { at: number, ids: { [number]: boolean } } } = {}
function Read.ids_raising(stat: string, at: number): { [number]: boolean }
	local key = `{stat}@{at}`
	local known = known_ids[key]
	if known and time() - known.at < CONST.SUPPLIES_FRESH_MS then
		return known.ids
	end
	local ids: { [number]: boolean } = {}
	for _, consumable in ipairs(Consumables.raising(stat, at)) do
		for _, id in ipairs(consumable.ids) do
			ids[id] = true
		end
	end
	known_ids[key] = { at = time(), ids = ids }
	return ids
end

function Read.is_food(id: number): boolean
	local c = Consumables.get(id)
	return c ~= nil and c.option == "Eat" and Read.ids_raising("Hitpoints", 1)[id] == true
end

function Read.packed_items(): { number }
	local ids: { number } = {}
	local bag = CONFIG.picked_bag
	for _, slot in ipairs(if bag then bag.slots else {}) do
		table.insert(ids, slot.id)
	end
	return ids
end

function Read.packed(): { [Consumables.Consumable]: boolean }
	local packed: { [Consumables.Consumable]: boolean } = {}
	for _, id in ipairs(Read.packed_items()) do
		local c = Consumables.get(id)
		if c then
			packed[c] = true
		end
	end
	return packed
end

function Read.food(): (number?, number)
	local packed = Read.packed()
	local first: number?, count = nil, 0
	for _, item in ipairs(Inventory.items() or {}) do
		local c = Consumables.get(item.id)
		if c and (packed[c] or CONFIG.use_supply_drops) and Read.is_food(item.id) then
			first = first or item.slot
			count += 1
		end
	end
	return first, count
end

function Read.fewest_doses(ids: { [number]: boolean }): (number?, string?)
	local packed = Read.packed()
	local best: number?, option: string?, least = nil, nil, math.huge
	for _, item in ipairs(Inventory.items() or {}) do
		local c = if ids[item.id] then Consumables.get(item.id) else nil
		if c and (packed[c] or CONFIG.use_supply_drops) then
			local doses = tonumber(string.match(item.name or "", "%((%d+)%)$")) or 1
			if doses < least then
				best, option, least = item.slot, c.option, doses
			end
		end
	end
	return best, option
end

function Read.reserve_of(stat: string, current: number, ids: { [number]: boolean }): number
	local levels = Consumables.levels()
	local level = if levels then levels[stat] else nil
	if levels == nil or level == nil then
		return current
	end
	level.level = 0
	local packed = Read.packed()
	local total = current
	for _, item in ipairs(Inventory.items() or {}) do
		local c = if ids[item.id] then Consumables.get(item.id) else nil
		if c and (packed[c] or CONFIG.use_supply_drops) and (stat ~= "Hitpoints" or c.option == "Eat") then
			local doses = tonumber(string.match(item.name or "", "%((%d+)%)$")) or 1
			local result = Consumables.result(item.id, levels)
			local outcome = if result then result[stat] else nil
			total += if outcome then doses * outcome.low else 0
		end
	end
	return total
end

function Read.reserve(): Reserve?
	local hp, points = Player.hitpoints(), Prayer.points()
	if hp == nil or points == nil or Inventory.items() == nil then
		return nil
	end
	return {
		prayer = Read.reserve_of("Prayer", points, Read.ids_raising("Prayer", 0)),
		health = Read.reserve_of("Hitpoints", hp, Read.ids_raising("Hitpoints", 1)),
	}
end

function Read.short_of_prayer(): string?
	local cost, left = S.kill_cost, Read.reserve()
	if S.trip_kills == 0 or cost == nil or left == nil or left.prayer >= cost.prayer * CONST.KILL_MARGIN then
		return nil
	end
	local need = math.ceil(cost.prayer)
	return `not enough prayer for another kill ({left.prayer} points left, a kill takes about {need})`
end

function Read.short_of_food(): string?
	local cost, left = S.kill_cost, Read.reserve()
	if S.trip_kills == 0 or cost == nil or left == nil then
		return nil
	elseif left.health - CONST.LEAVE_HP >= cost.health * CONST.KILL_MARGIN then
		return nil
	end
	local need = math.ceil(cost.health)
	return `not enough food for another kill ({left.health} hitpoints with food, a kill takes about {need})`
end

function Read.restore(): (number?, string?)
	return Read.fewest_doses(Read.ids_raising("Prayer", 0))
end

function Read.boost_of(stat: string): (number?, string?)
	local level, real = Stats.level(stat), Stats.real_level(stat)
	if level == nil or real == nil then
		return nil, nil
	end
	local slot, option = Read.fewest_doses(Read.ids_raising(stat, real))
	local item = if slot then Inventory.item(slot) else nil
	if item == nil then
		return nil, nil
	end
	local levels = Consumables.levels()
	if levels == nil or levels[stat] == nil then
		return nil, nil
	end
	levels[stat].level = levels[stat].real
	local result = Consumables.result(item.id, levels)
	local outcome = if result then result[stat] else nil
	if outcome == nil or level > math.max(real, outcome.low - S.boost_drop) then
		return nil, nil
	end
	return slot, option
end

function Read.boost(): (number?, string?)
	if time() - S.boosted_at < CONST.BOOST_GAP_MS then
		return nil, nil
	end
	for _, stat in ipairs(BOOST_STATS[S.style or "melee"]) do
		local slot, option = Read.boost_of(stat)
		if slot then
			return slot, option
		end
	end
	return nil, nil
end

function Read.boss(): Npc?
	return (Npcs.find(CONST.BOSS) or {})[1]
end

function Read.boss_hp(foe: Npc): number
	if foe.index ~= S.boss then
		S.boss, S.boss_hp = foe.index, math.huge
	end
	local name, hp = NpcHealth.target()
	if name == foe.name and hp then
		S.boss_hp = hp
	end
	return S.boss_hp
end

function Read.rats(me: Tile): { Npc }
	local rats: { Npc } = {}
	for _, npc in ipairs(Npcs.find(CONST.RAT) or {}) do
		if not npc.dead and Arena.inside({ x = npc.x, y = npc.y, plane = 0 }) then
			table.insert(rats, npc)
		end
	end
	table.sort(rats, function(a: Npc, b: Npc): boolean
		return Npcs.distance(a, me) < Npcs.distance(b, me)
	end)
	return rats
end

function Read.rat_alive(index: number): boolean
	for _, npc in ipairs(Npcs.find(CONST.RAT) or {}) do
		if npc.index == index then
			return not npc.dead
		end
	end
	return false
end

function Read.eat_threshold(): number
	local _, max = Player.hitpoints()
	return math.min(S.eat_at, math.floor((max or 99) * CONST.EAT_SHARE))
end

function Read.pick(name: string): string?
	local listed = string.gsub(name, "^scroll box", "clue scroll")
	local row = string.gsub(listed, "[^a-z0-9]+", "_")
	return CONFIG.loot[row]
end

function Read.wanted(item: GroundItem): boolean
	if item.ownership ~= 1 or not Arena.inside({ x = item.x, y = item.y, plane = 0 }) then
		return false
	end
	local name = string.lower(item.name or "")
	if item.id == Ratbone.SPINE and CONFIG.ratbone then
		return true
	end
	return Read.pick(name) ~= "leave" and not CONST.EMPTIES[item.id]
end

function Read.is_prize(id: number): boolean
	return CONST.NOTABLE[id] == true
end

function Read.prize_left(): boolean
	for _, item in ipairs(GroundItems.find() or {}) do
		if Read.is_prize(item.id) and Read.wanted(item) then
			return true
		end
	end
	return false
end

function Read.value(item: GroundItem): number
	return if Read.is_prize(item.id) then math.huge else (ItemData.price(item.id) or 0) * item.quantity
end

function Read.cheapest_to_drop(below: number): number?
	local packed = Read.packed()
	local slot: number?, least = nil, below
	local supply: number?, supply_least = nil, math.huge
	for _, item in ipairs(Inventory.items() or {}) do
		if item.id == -1 or Read.is_prize(item.id) then
			continue
		end
		local c = Consumables.get(item.id)
		local price = ItemData.price(item.id) or 0
		local value = price * item.quantity
		if c and packed[c] then
			if value < supply_least then
				supply, supply_least = item.slot, value
			end
		elseif CONST.EMPTIES[item.id] then
			return item.slot
		elseif price > 0 and value < least and Read.pick(string.lower(item.name or "")) ~= nil then
			slot, least = item.slot, value
		end
	end
	return slot or (if below == math.huge then supply else nil)
end

function Read.loot_key(item: GroundItem): string
	return `{item.id}@{item.x},{item.y}`
end

function Read.loot(me: Tile, skipped: boolean?): { GroundItem }
	local out: { GroundItem } = {}
	for _, item in ipairs(GroundItems.find() or {}) do
		if Read.wanted(item) and (skipped or time() >= (S.skipped_loot[Read.loot_key(item)] or 0)) then
			table.insert(out, item)
		end
	end
	table.sort(out, function(a: GroundItem, b: GroundItem): boolean
		if Read.is_prize(a.id) ~= Read.is_prize(b.id) then
			return Read.is_prize(a.id)
		end
		return GroundItems.distance(a, me) < GroundItems.distance(b, me)
	end)
	return out
end

function Read.floor_items(): number
	local count = 0
	for _, item in ipairs(GroundItems.find() or {}) do
		if item.ownership == 1 and Arena.inside({ x = item.x, y = item.y, plane = 0 }) then
			count += 1
		end
	end
	return count
end

function Read.pile(tile: GroundItem): ({ GroundItem }, boolean)
	local wanted: { GroundItem }, mixed = {}, false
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

function Read.holds(ids: { number }): boolean
	for _, id in ipairs(ids) do
		if (Inventory.count_ex(id) or 0) > 0 or Wornitems.is_wearing(id) then
			return true
		end
	end
	return false
end

function Read.can_go_home(): boolean
	if Read.holds({ Supplies.HOUSE_TABLET }) then
		return true
	end
	if not Read.casts().house then
		return false
	end
	local ids: { number } = {}
	for _, item in ipairs(Inventory.items() or {}) do
		table.insert(ids, item.id)
	end
	for _, rune in ipairs(if Runepouch.held() then Runepouch.runes() or {} else {}) do
		table.insert(ids, rune.id)
	end
	return Supplies.pays_for_house(ids)
end

function Read.casts(): { house: boolean, varrock: boolean }
	local book = Magic.is_spellbook(CONST.SPELL.book)
	local level = Stats.real_level("Magic") or 1
	return { house = book and level >= CONST.LEVEL.house, varrock = book and level >= CONST.LEVEL.varrock }
end

function Read.needs_pool(): boolean
	local hp, max_hp = Player.hitpoints()
	local prayer, max_prayer = Player.prayer()
	local weapon = CONFIG.special_weapon
	return (hp or 0) < (max_hp or 0)
		or (prayer or 0) < (max_prayer or 0)
		or (weapon ~= nil and (SpecialAttack.energy() or 100) < 100)
end

function Read.pool_ready(): boolean
	if S.pool_tried or not Read.needs_pool() then
		return false
	end
	if CONFIG.restore == Supplies.HOUSE then
		return House.inside() or Read.can_go_home()
	elseif CONFIG.restore == Supplies.FEROX then
		return Ferox.inside() or Read.holds(Supplies.DUELING)
	end
	return false
end

function Read.layouts_ready(): boolean
	local gear, bag = CONFIG.gear, CONFIG.bag
	return gear ~= nil
		and bag ~= nil
		and EquipmentLayout.matches(gear) == true
		and InventoryLayout.matches(bag) == true
		and (Inventory.free_slots() or 0) >= CONFIG.special_room
end

function Read.wants_special(): boolean
	local weapon = CONFIG.special_weapon
	if weapon == nil or S.special_failed then
		return false
	end
	if SpecialAttack.is_enabled() and SpecialAttack.weapon() == weapon then
		return true
	end
	local cost = SpecialAttack.cost(weapon)
	return cost ~= nil and (SpecialAttack.energy() or 0) >= cost
end

function Read.shot(): (string?, string)
	local soonest: string?, lands, key = nil, math.huge, ""
	for _, p in ipairs(Projectiles.at_me() or {}) do
		local overhead = CONST.OVERHEADS[p.id]
		local left = Projectiles.remaining_ms(p)
		if overhead and left > CONST.SHOT_LANDED_MS and left < lands then
			soonest, lands, key = overhead, left, `{p.id}/{p.start_cycle}`
		end
	end
	return soonest, key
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
	S.eat_at = Read.roll(CONST.EAT_AT)
	S.restore_at = Read.roll(CONST.RESTORE_AT)
	S.boost_drop = Read.roll(CONST.BOOST_DROP)
end

function Game.rebuild_layouts(): string?
	local picked, bag = CONFIG.picked_gear, CONFIG.picked_bag
	if picked == nil or bag == nil then
		return "pick an equipment and an inventory layout"
	end
	local gear = Supplies.relax_gear(picked)
	if S.ratbone_worn then
		gear = Supplies.with_weapon(gear, S.ratbone_worn)
	end
	local special = if CONFIG.picked_special then Supplies.relax_gear(CONFIG.picked_special) else nil
	local weapon = if special then Supplies.weapon(special) else nil
	if special and (weapon == nil or SpecialAttack.cost(weapon) == nil) then
		return "the special attack equipment layout has no weapon with a special attack"
	end
	local plan = Supplies.plan({
		gear = gear,
		special = special,
		bag = bag,
		restore = CONFIG.restore,
		casts = Read.casts(),
	}, Read.is_food)
	if #plan.left_out > 0 then
		return `the inventory layout has no food left to swap for {table.concat(plan.left_out, ", ")}`
	end
	if #plan.swapped > 0 then
		Log.log(NAME, `Taking less food to carry {table.concat(plan.swapped, ", ")}`)
	end
	CONFIG.gear, CONFIG.special, CONFIG.special_weapon = gear, special, weapon
	CONFIG.bag, CONFIG.special_room = plan.bag, plan.special_room
	return nil
end

function Game.pick_flicked(): string?
	local layout = CONFIG.prayers
	if layout == nil or not CONFIG.flick_offensive then
		return nil
	end
	local offensive: { Prayer.Info } = {}
	for _, ref in ipairs(layout.prayers) do
		local prayer = Prayer.prayer(ref)
		if prayer and CONST.OFFENSIVE[prayer.key] then
			table.insert(offensive, prayer)
		end
	end
	table.sort(offensive, function(a: Prayer.Info, b: Prayer.Info): boolean
		return a.level > b.level
	end)
	local flicked = offensive[1]
	if flicked == nil then
		Log.warn(NAME, "The prayer layout has no offensive prayer to flick")
		return nil
	end
	if #offensive > 1 then
		Log.warn(
			NAME,
			`The prayer layout has {#offensive} offensive prayers: only {flicked.name} is flicked, the others stay on`
		)
	end
	return flicked.key
end

function Game.apply_settings(values: { [string]: any })
	CONFIG.max_kills = values.max_kills or CONFIG.max_kills
	CONFIG.flick_offensive = values.flick_offensive == true
	CONFIG.use_supply_drops = values.use_supply_drops == true
	CONFIG.mistakes = math.clamp(values.mistakes or CONFIG.mistakes, CONST.MISTAKES_RANGE[1], CONST.MISTAKES_RANGE[2])
	CONFIG.ignore_rats_hp = values.ignore_rats_hp or CONFIG.ignore_rats_hp
	CONFIG.max_deaths = values.max_deaths or CONFIG.max_deaths
	CONFIG.max_grave_fee = values.max_grave_fee or CONFIG.max_grave_fee
	CONFIG.public = values.room == "Public"
	CONFIG.restore = values.restore or CONFIG.restore
	CONFIG.ratbone = values.ratbone == true
	CONFIG.ratbone_next = if CONFIG.ratbone then values.ratbone_next or Ratbone.NOTHING else Ratbone.NOTHING
	S.others_done = CONFIG.ratbone_next == Ratbone.NOTHING
	CONFIG.picked_gear = values.equipment
	CONFIG.picked_special = values.special_equipment
	CONFIG.picked_bag = values.inventory
	CONFIG.prayers = values.prayers
	CONFIG.loot = values.loot or {}
	CONFIG.flicked = Game.pick_flicked()
end

function Game.poll_settings()
	local values = Host.form_update()
	if values == nil then
		return
	end
	Game.apply_settings(values)
	local problem = Game.rebuild_layouts()
	if problem then
		S.blocked, S.finished = problem, true
	else
		Log.log(NAME, "Settings updated")
	end
end

function Game.eat(): boolean
	local slot = Read.food()
	if slot == nil then
		return false
	end
	S.ate_at, S.attacked_at = time(), 0
	local ok = Inventory.interact_slot(slot, "Eat")
	Game.reroll()
	return ok
end

function Game.drink(slot: number?, option: string?): boolean
	if slot == nil then
		return false
	end
	S.attacked_at = 0
	return Inventory.interact_slot(slot, option or "Drink")
end

function Game.walk(tile: Tile, near: number): boolean
	local ok, walked = pcall(
		Walker.walk,
		tile,
		{
			near = near,
			plane = tile.plane or 0,
			on_step = function(): boolean?
				local hp = Player.hitpoints() or 0
				if hp > 0 and hp <= Read.eat_threshold() and time() - S.ate_at >= CONST.EAT_GAP_MS then
					Game.eat()
				end
				return nil
			end,
		} :: Walker.WalkOptions
	)
	if not ok then
		Log.log(NAME, `Couldn't get there: {tostring(walked)}`)
		return false
	end
	return walked
end

function Game.go_home(): boolean
	local tablet = Inventory.find(Supplies.HOUSE_TABLET)
	local started = if tablet
		then Inventory.interact_slot(tablet, CONST.HOUSE_TABLET_OPTION)
		else (Transports.teleport_spell(CONST.SPELL.house))
	if not started and tablet == nil then
		started = Magic.cast(CONST.SPELL.house)
	end
	return started and Game.wait_until(House.inside, CONST.TELEPORT_WAIT_MS)
end

function Game.quick_escape(): boolean
	local me = Read.position()
	local water = if me then Objects.nearest(Arena.WATER, me) else nil
	if water == nil or not Objects.approach(water, CONST.ESCAPE) then
		return false
	end
	return Game.wait_until(function(): boolean
		Arena.forget()
		local at = Read.position()
		return at ~= nil and not Player.in_instance() and not Arena.inside(at)
	end, CONST.LEAVE_WAIT_MS)
end

function Game.leave(reason: string): boolean
	Log.log(NAME, `Leaving: {reason}`)
	if Read.pool_ready() then
		if CONFIG.restore == Supplies.HOUSE and Game.go_home() then
			return true
		end
		if CONFIG.restore == Supplies.FEROX and (Transports.teleport_item(CONST.FEROX_RING)) then
			return true
		end
		Log.log(NAME, "The teleport didn't work, leaving through the water")
	end
	return Game.quick_escape()
end

function Game.setup_antiban()
	Biometrics.setup_player()
	local MINUTE, SECOND = Antiban.MINUTE, Antiban.SECOND
	Antiban.set_zoom_range(0, 15)
	Antiban.set_pitch_range(85, 100)

	AntibanTasks.skills = { "Attack", "Strength", "Defence", "Ranged", "Magic", "Hitpoints", "Prayer" }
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

	Antiban.add_async_task(AntibanTasks.random_tab, 40 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.toggle_tab, 70 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.hover_skills, 100 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.toggle_chat_tab, 6 * MINUTE, 0.4, "outside")

	Antiban.sync_config()
end

function Fight.out_of_gear(): boolean
	local gear = CONFIG.gear
	return gear ~= nil and not S.skip["WEAR_USUAL"] and EquipmentLayout.matches(gear) == false
end

function Fight.special_ready(): boolean
	local weapon = CONFIG.special_weapon
	return CONFIG.special ~= nil
		and weapon ~= nil
		and Read.wants_special()
		and (SpecialAttack.weapon() == weapon or (Inventory.free_slots() or 0) >= CONFIG.special_room)
end

function Fight.special_needs_room(): boolean
	local _, food = Read.food()
	return CONFIG.special ~= nil
		and Read.wants_special()
		and not Fight.special_ready()
		and food > CONST.MIN_FOOD
		and time() - S.ate_at >= CONST.EAT_GAP_MS
end

function Fight.note_swing(me: Tile)
	local weapon, self = S.ratbone_worn, Players.me()
	if weapon == nil or self == nil or S.rat < 0 or self.interacting_npc ~= S.rat then
		return
	end
	local swing = Ratbone.swing(weapon)
	local hit = self.animation == swing
	if swing == nil then
		local rat = Player.attacking()
		hit = rat ~= nil and Arena.reaches(me, Arena.chaser(rat), S.range)
	end
	if hit then
		local tick = game_state().tick_count or 0
		local before = S.struck[S.rat]
		if (before == nil or tick - before >= CONST.STRUCK_TICKS) and Fight.slips() then
			S.slow_until = time() + Random.int(CONST.SLOW_TICKS[1], CONST.SLOW_TICKS[2]) * CONST.TICK_MS
		end
		S.struck[S.rat] = tick
	end
end

function Fight.left_rats(me: Tile): { Npc }
	local tick = game_state().tick_count or 0
	local left: { Npc } = {}
	for _, rat in ipairs(Read.rats(me)) do
		local struck = S.struck[rat.index]
		if struck == nil or tick < struck or tick - struck >= CONST.STRUCK_TICKS then
			table.insert(left, rat)
		end
	end
	return left
end

function Fight.is_bone_rat(target: Npc): boolean
	return S.ratbone_worn ~= nil and target.index == S.rat
end

function Fight.sweeps(me: Tile, target: Npc): boolean
	return Fight.is_bone_rat(target) and Arena.reaches(me, Arena.chaser(target), S.range)
end

function Fight.leaves_rats(foe: Npc): boolean
	if Read.boss_hp(foe) <= CONFIG.ignore_rats_hp then
		return true
	elseif S.ratbone_worn then
		return SpecialAttack.weapon() == CONFIG.special_weapon and Fight.special_ready()
	end
	return Fight.special_ready()
end

function Fight.next_rat(me: Tile, rats: { Npc }, skip: number): Npc?
	local fallback: Npc? = nil
	for _, rat in ipairs(rats) do
		if rat.index ~= skip then
			if Arena.reaches(me, Arena.chaser(rat), S.range) then
				return rat
			end
			fallback = fallback or rat
		end
	end
	return fallback
end

function Fight.target(me: Tile, foe: Npc?): Npc?
	Fight.note_swing(me)
	local rats = Fight.left_rats(me)
	if #rats == 0 or (foe ~= nil and Fight.leaves_rats(foe)) then
		return foe
	end
	for _, rat in ipairs(rats) do
		if rat.index == S.rat then
			return rat
		end
	end
	local next_rat = Fight.next_rat(me, rats, S.refused) or rats[1]
	S.rat = next_rat.index
	return next_rat
end

function Fight.slips(): boolean
	return Biometrics.random_boolean(CONFIG.mistakes / 100)
end

function Fight.risks_slip(): boolean
	return (Player.hitpoints() or 0) >= CONST.MISTAKE_MIN_HP and Fight.slips()
end

function Fight.answer(shot: string, key: string): string
	local known = S.answers[key]
	if known then
		return known
	end
	local answer = shot
	local stays, misses = Fight.risks_slip(), Fight.risks_slip()
	if stays then
		answer = S.overhead
	elseif misses then
		for _, prayer in ipairs({ CONST.MELEE, CONST.OVERHEADS[2640], CONST.OVERHEADS[2642] }) do
			if prayer ~= shot and prayer ~= S.overhead then
				answer = prayer
			end
		end
	end
	S.answers[key] = answer
	return answer
end

function Fight.may_bite(): boolean
	local boss = Read.boss()
	if boss == nil then
		return true
	elseif boss.index ~= S.phase_of then
		S.phase_of, S.last_phase = boss.index, false
	end
	S.last_phase = S.last_phase or table.find(CONST.LAST_PHASE, boss.animation) ~= nil
	return not S.last_phase and boss.pose ~= CONST.EATING_POSE
end

function Fight.watch(): string
	local bites = Fight.may_bite()
	local shot, key = Read.shot()
	local tick = game_state().tick_count or -1
	if shot then
		S.shot_tick, S.overhead = tick, Fight.answer(shot, key)
	elseif tick ~= S.shot_tick and bites then
		S.overhead = CONST.MELEE
	end
	return S.overhead
end

function Fight.raise_overhead(): boolean
	local overhead = Fight.watch()
	return (Prayer.points() or 0) > 0
		and time() - S.prayed_at >= CONST.PRAY_GAP_MS
		and Prayer.can_activate(overhead)
		and not Prayer.is_on(overhead)
end

function Fight.missing_prayers(flicking: boolean): { string }
	local layout = CONFIG.prayers
	local missing: { string } = {}
	for _, prayer in ipairs(if layout then layout.prayers else {}) do
		if not (flicking and prayer == CONFIG.flicked) and not PrayerFlick.is_on(prayer) then
			table.insert(missing, prayer)
		end
	end
	return missing
end

function Fight.raise_offensive(): boolean
	return CONFIG.flicked ~= nil
		and not S.skip["PRAY"]
		and (Prayer.points() or 0) > 0
		and #Fight.missing_prayers(false) > 0
end

function Fight.with_prayers(action: State): State
	local moving = action == "DODGE" or action == "STEP_IN" or action == "HOLD"
	if moving then
		return action
	elseif Fight.raise_overhead() then
		return "OVERHEAD"
	end
	local flicking = action == "FIGHT" and not Fight.dodging()
	return if not flicking and Fight.raise_offensive() then "PRAY" else action
end

function Fight.dodging(): boolean
	return Fight.danger() or Fight.stepping()
end

function Fight.flicks(): boolean
	return CONFIG.flicked ~= nil and not S.skip["PRAY"] and not Fight.special_ready()
end

function Fight.flick(prayer: string)
	local began = time()
	PrayerFlick.tab_while(function(): boolean
		return time() - began < CONST.FLICK_MS and not Fight.dodging() and Loop.get_state() == "FIGHT"
	end, {
		attack = prayer,
		late = Fight.slips,
		interrupt = function(): boolean
			return Fight.must_dodge() or Fight.must_hold()
		end,
	})
end

function Fight.check_hp()
	local hp = Player.hitpoints() or 0
	if hp > 0 and S.last_hp - hp >= 14 then
		Log.log(NAME, `Took a hit of {S.last_hp - hp}`)
	end
	S.last_hp = hp
end

function Fight.hurt(): boolean
	return (Player.hitpoints() or 0) <= Read.eat_threshold()
end

function Fight.danger(): boolean
	local me = Read.position()
	for _, wave in ipairs(if me then Arena.over(me) else {}) do
		if not Fight.ignores(wave) then
			return true
		end
	end
	return false
end

function Fight.ignores(wave: number): boolean
	if S.ignored_waves[wave] == nil then
		S.ignored_waves[wave] = Fight.risks_slip()
	end
	return S.ignored_waves[wave]
end

function Fight.stands_through(me: Tile): boolean
	for _, wave in ipairs(Arena.over(me)) do
		if Fight.ignores(wave) then
			return true
		end
	end
	return false
end

function Fight.stepping(): boolean
	local to, me = S.dodge_to, Read.position()
	if to == nil or me == nil then
		return false
	end
	if (me.x == to.x and me.y == to.y) or time() - S.dodged_at >= CONST.DODGE_MOVE_MS then
		S.dodge_to = nil
		return false
	end
	return true
end

function Fight.must_dodge(): boolean
	return Fight.danger() and not Fight.stepping()
end

function Fight.rocks_landing(): boolean
	local me = Read.position()
	return me ~= nil and Arena.landing(me)
end

function Fight.must_hold(): boolean
	local pulled, me = Player.attacking(), Read.position()
	return pulled ~= nil
		and me ~= nil
		and not pulled.dead
		and not Arena.reaches(me, Arena.chaser(pulled), S.range)
		and not Fight.stands_through(me)
		and time() - S.dodged_at >= CONST.HOLD_GAP_MS
		and not Fight.stepping()
		and Fight.rocks_landing()
end

function Fight.dodge(me: Tile, foe: Npc?)
	local marked = Arena.bricks()
	Random.sleep(CONST.REACT_MS[1], CONST.REACT_MS[2])
	S.dodged_at, S.attacked_at = time(), 0
	if Fight.danger() then
		stats.dodges += 1
	end
	local facing = Camera.face_enabled
	Camera.face_enabled = false
	local ok, err = pcall(function()
		for _, tile in ipairs(Arena.dodges(me, foe, marked, S.range)) do
			if Walker.on_screen(tile) and Walker.click_tile(tile) then
				S.dodge_to = tile
				return
			end
		end
		Log.log(NAME, "Couldn't step out of the falling bricks")
	end)
	Camera.face_enabled = facing
	if not ok then
		error(err, 0)
	end
end

function Fight.note_floor(foe: Npc?)
	local count = Read.floor_items()
	if foe and not foe.dead then
		S.floor_items, S.drop_seen = count, false
	elseif count > S.floor_items then
		S.drop_seen = true
	end
end

function Fight.awaits_drop(): boolean
	local since = time() - S.boss_dead_at
	return since < CONST.DROP_WAIT_MS or (not S.drop_seen and since < CONST.DROP_LATE_MS)
end

function Fight.loot_left(me: Tile): boolean
	if Read.prize_left() then
		return true
	end
	return S.restock ~= CONST.BAG_FULL and S.failed_takes < CONST.MAX_FAILED_TAKES and #Read.loot(me, true) > 0
end

function Fight.before_leaving(me: Tile, foe: Npc?): State
	if foe and foe.dead then
		return "FIGHT"
	elseif foe and (Player.hitpoints() or 0) <= CONST.LOOT_MIN_HP then
		return "LEAVE"
	elseif foe == nil and Fight.awaits_drop() then
		return "FIGHT"
	elseif not Fight.loot_left(me) then
		return "LEAVE"
	end
	return if #Read.loot(me) > 0 then "LOOT" else "FIGHT"
end

function Fight.state(me: Tile, foe: Npc?, target: Npc): State
	local action = Fight.action(me, foe, target)
	if action == "LEAVE" then
		action = Fight.before_leaving(me, foe)
	end
	if action == "FIGHT" and Fight.is_bone_rat(target) then
		action = "SWEEP"
	end
	if Fight.is_bone_rat(target) and (action == "SWEEP" or action == "ATTACK") then
		return if Fight.raise_overhead() then "OVERHEAD" else action
	end
	return Fight.with_prayers(action)
end

function Fight.action(me: Tile, foe: Npc?, target: Npc): State
	local bricks = Arena.bricks()
	local sweeps = Fight.sweeps(me, target)
	if Fight.must_dodge() and (not sweeps or Arena.due(me)) then
		return "DODGE"
	elseif Fight.must_hold() then
		return "HOLD"
	end
	local bone_rat = Fight.is_bone_rat(target)
	local hp, points = Player.hitpoints() or 0, Prayer.points() or 0
	local food, restore = Read.food(), Read.restore()
	local eat_at = if bone_rat then math.min(Read.eat_threshold(), CONST.LEAVE_HP) else Read.eat_threshold()
	if hp > 0 and hp <= eat_at then
		if food and time() - S.ate_at >= CONST.EAT_GAP_MS then
			return "EAT"
		elseif food == nil and hp <= CONST.LEAVE_HP then
			S.restock = "out of food"
			return "LEAVE"
		end
	end
	if not bone_rat and points <= S.restore_at and time() - S.drank_at >= CONST.DRINK_GAP_MS then
		if restore then
			return "DRINK"
		elseif points == 0 and hp <= Read.eat_threshold() + 10 then
			S.restock = "out of prayer points"
			return "LEAVE"
		end
	end
	local may_pray = points > 0 and time() - S.prayed_at >= CONST.PRAY_GAP_MS and not S.skip["PRAY"]
	if foe and may_pray and not bone_rat and #Fight.missing_prayers(Fight.flicks()) > 0 then
		return "PRAY"
	end
	if foe and not bone_rat and hp > CONST.BOOST_MIN_HP and Read.boost() then
		return "BOOST"
	end
	local armed = SpecialAttack.is_enabled()
	if armed and (foe == nil or foe.dead) then
		return "DISARM_SPECIAL"
	end
	if Fight.stepping() then
		return "FIGHT"
	end
	if foe and not bone_rat and Fight.special_needs_room() then
		return "EAT"
	end
	if foe and target.index == foe.index and Fight.special_ready() then
		if SpecialAttack.weapon() ~= CONFIG.special_weapon then
			return "WEAR_SPECIAL"
		elseif not armed then
			return "ARM_SPECIAL"
		end
	elseif Fight.out_of_gear() then
		return "WEAR_USUAL"
	end
	local chaser = Arena.chaser(target)
	local in_reach = Arena.reaches(me, chaser, S.range)
	if target.dead or (Arena.landing(me) and not in_reach) or (bone_rat and time() < S.slow_until) then
		return "FIGHT"
	end
	if not in_reach and not bone_rat and next(bricks) ~= nil and Arena.near(me, target) then
		local best = Arena.dodges(me, target, bricks, S.range)[1]
		return if best and Arena.reaches(best, chaser, S.range) then "STEP_IN" else "FIGHT"
	end
	local fighting = Player.attacking()
	local on_target = fighting ~= nil and fighting.index == target.index
	local self = Players.me()
	local on_rat = armed and self ~= nil and self.interacting_npc >= 0 and self.interacting_npc ~= target.index
	local gap = if on_rat then CONST.RETARGET_GAP_MS elseif target.index ~= S.attacked then 0 else CONST.ATTACK_GAP_MS
	if (on_rat or not on_target) and time() - S.attacked_at >= gap then
		return "ATTACK"
	end
	return "FIGHT"
end

function Fight.wait(ms: number, rat: number?)
	local deadline = time() + ms
	while time() < deadline do
		local foe = Read.boss()
		if Fight.must_dodge() or Fight.must_hold() then
			return
		end
		if rat == nil and foe and not Prayer.is_on(Fight.watch()) then
			return
		end
		if rat then
			local me = Read.position()
			if me then
				Fight.note_swing(me)
			end
			if S.struck[rat] == game_state().tick_count or not Read.rat_alive(rat) then
				return
			end
		end
		sleep(CONST.POLL_MS)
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
		Random.sleep(60, 250)
	end
	return nil
end

function Read.wants_spine(): boolean
	if CONFIG.ratbone and S.ratbone_worn == nil and not S.ratbone_failed then
		return true
	end
	return not S.others_done
end

function Game.report_drops(before: { [number]: number })
	for id, had in pairs(before) do
		local gained = (Inventory.count_ex(id) or 0) - had
		if gained > 0 then
			Notify.drop(id, gained, CONST.NOTABLE[id] == true)
			if id == Ratbone.SPINE then
				stats.spines += gained
				Log.log(NAME, "Got a Scurrius' spine!")
				if Read.wants_spine() then
					S.restock = "a spine for a ratbone weapon"
				end
			end
		end
	end
end

function Read.best_left(tile: GroundItem): number
	local best = 0
	for _, item in ipairs((Read.pile(tile))) do
		best = math.max(best, Read.value(item))
	end
	return best
end

function Game.make_room(below: number): boolean
	local slot = Read.cheapest_to_drop(below)
	local item = if slot then Inventory.item(slot) else nil
	if slot == nil or item == nil then
		return false
	end
	Log.log(NAME, `Dropping {item.name or item.id} to make room for better loot`)
	return Inventory.drop_slots({ slot })
end

function Game.loot(item: GroundItem)
	local wanted, mixed = Read.pile(item)
	local prize = Read.is_prize(item.id)
	if prize then
		wanted, mixed = { item }, true
	elseif Read.food() == nil then
		mixed = true
		table.sort(wanted, function(a: GroundItem, b: GroundItem): boolean
			return Read.value(a) > Read.value(b)
		end)
	end
	local before: { [number]: number } = {}
	for _, w in ipairs(wanted) do
		before[w.id] = Inventory.count_ex(w.id) or 0
	end
	local why: string? = nil
	if mixed then
		why = Game.take_each(wanted)
	else
		why = select(2, GroundItems.take_pile({ x = item.x, y = item.y }))
	end
	Game.report_drops(before)
	if why == nil then
		S.failures_in_row, S.failed_takes = 0, 0
	elseif why == "full" then
		local hp = Player.hitpoints() or 0
		if Game.eat() then
			Game.wait_until(function(): boolean
				return (Player.hitpoints() or 0) ~= hp or (Inventory.free_slots() or 0) > 0
			end, CONST.EAT_GAP_MS)
		elseif (prize or Read.food() == nil) and Game.make_room(Read.best_left(item)) then
			S.failures_in_row = 0
		elseif prize then
			S.skipped_loot[Read.loot_key(item)] = time() + Random.int(CONST.PRIZE_RETRY_MS[1], CONST.PRIZE_RETRY_MS[2])
		elseif Read.food() then
			S.failures_in_row += 1
		else
			S.restock = CONST.BAG_FULL
			for _, w in ipairs(wanted) do
				S.skipped_loot[Read.loot_key(w)] = time() + CONST.PILE_COOLDOWN_MS
			end
		end
	elseif prize then
		S.skipped_loot[Read.loot_key(item)] = time() + Random.int(CONST.PRIZE_RETRY_MS[1], CONST.PRIZE_RETRY_MS[2])
	else
		S.skipped_loot[Read.loot_key(item)] = time() + Random.int(CONST.LOOT_RETRY_MS[1], CONST.LOOT_RETRY_MS[2])
		S.failed_takes += 1
		S.failures_in_row += 1
	end
end

function Grave.wear_kept()
	local gear = CONFIG.gear
	for _, slot in ipairs(if gear then gear.slots else {}) do
		local ids: { number | string }? = slot.ids :: any
		if slot.mode == "item" and ids and Inventory.contains_any(ids) then
			Wornitems.wear(ids)
		end
	end
end

function Grave.loot()
	Log.log(NAME, "Taking everything back from the grave")
	local looted, why = Gravestone.loot(CONFIG.max_grave_fee)
	if Gravestone.is_open() then
		Gravestone.close()
	end
	Grave.wear_kept()
	if looted then
		S.recovering, S.failures_in_row = false, 0
		S.restock, S.pool_tried = "back from the grave", false
	elseif why == Gravestone.UNPAID then
		S.blocked, S.finished = `the grave's fee is over {CONFIG.max_grave_fee} coins`, true
	elseif why == Gravestone.FULL then
		S.clear_bag = true
	else
		S.failures_in_row += 1
		Log.log(NAME, `Couldn't empty the grave yet: {tostring(why)}`)
	end
end

function Game.learn_weapon()
	S.style = Combat.style() or S.style
	S.range = CombatSafeSpot.weapon_range() or S.range
end

function Game.wears_ratbone(): boolean
	local gear, weapon = CONFIG.gear, Ratbone.worn()
	if gear == nil or weapon == nil or not EquipmentLayout.matches(Supplies.with_weapon(gear, weapon)) then
		return false
	end
	Log.log(NAME, "Already wearing the ratbone weapon")
	S.ratbone_worn = weapon
	if Ratbone.is_low(Ratbone.charges(weapon)) then
		S.restock = "charging the ratbone weapon"
	end
	return Game.rebuild_layouts() == nil
end

function Game.upgrade(): boolean
	if not CONFIG.ratbone or S.ratbone_worn or S.ratbone_failed then
		return false
	end
	local kind = Ratbone.kind(S.style)
	if kind == nil or not Bankmain.open() then
		return false
	end
	if kind.word == "bow" then
		local ammo = Supplies.ammo(CONFIG.gear :: any)
		if ammo == nil or not Ratbone.fires(ammo) then
			Log.log(
				NAME,
				"The bone shortbow needs arrows up to amethyst in the equipment layout, keeping the usual weapon"
			)
			S.ratbone_failed = true
			return false
		end
	end
	if not Ratbone.owns(kind) then
		if not Ratbone.has_spine() then
			return false
		end
		local built, why = Ratbone.build(kind)
		if not built then
			Log.warn(NAME, `Couldn't get a {kind.name}: {why}. Keeping the usual weapon`)
			S.ratbone_failed = true
			return true
		end
		Notify.message(`Made a {kind.name}`)
	end
	Log.log(NAME, `Using the {kind.name} from now on`)
	S.ratbone_worn = kind.weapon
	local problem = Game.rebuild_layouts()
	if problem then
		S.blocked, S.finished = problem, true
	end
	return true
end

function Game.make_other(): boolean
	if S.others_done or not Bankmain.open() then
		return false
	end
	local left: { Ratbone.Kind } = {}
	for _, kind in ipairs(Ratbone.missing(CONFIG.ratbone_next)) do
		if not S.others_failed[kind.weapon] then
			table.insert(left, kind)
		end
	end
	local kind = left[1]
	if kind == nil then
		S.others_done = true
		return false
	end
	if not Ratbone.has_spine() then
		return false
	end
	local built, why = Ratbone.build(kind)
	if built then
		Notify.message(`Made a {kind.name}`)
	else
		S.others_failed[kind.weapon] = true
		Log.warn(NAME, `Couldn't get a {kind.name}: {why}`)
	end
	return true
end

function Game.keep_charged(): string?
	local weapon = S.ratbone_worn
	local charges = if weapon then Ratbone.charges(weapon) else nil
	if weapon == nil or charges == nil or not Ratbone.is_low(charges) then
		return nil
	end
	local why = Ratbone.recharge(weapon, charges)
	if why and charges == 0 then
		S.blocked, S.finished = why, true
		return why
	elseif why then
		Log.warn(NAME, why)
	end
	return Game.wear_gear()
end

function Game.wear_gear(): string?
	local gear = CONFIG.gear :: EquipmentLayout.Layout
	if EquipmentLayout.matches(gear) then
		return nil
	end
	if not Bankmain.open() then
		return "couldn't open a bank"
	end
	if (Inventory.free_slots() or 0) < #EquipmentLayout.missing(gear) + 1 then
		Bankmain.deposit_inventory()
		Game.wait_until(function(): boolean
			return Inventory.free_slots() == Inventory.SIZE
		end, CONST.DEPOSIT_WAIT_MS)
	end
	if not EquipmentLayout.prepare(gear) then
		return "couldn't put on the equipment layout"
	end
	return nil
end

function Game.restock(): string?
	local bag = CONFIG.bag
	if bag == nil then
		return "pick an inventory layout"
	end
	if not Bankmain.open() then
		return "couldn't open a bank"
	end
	if #BankRefill.needed() > 0 then
		local _, why = BankRefill.refill(Read.packed_items())
		if why then
			Log.log(NAME, `Couldn't restore fully at the bank: {why}`)
		end
	end
	local why = Game.wear_gear()
	if why then
		return why
	end
	Game.learn_weapon()
	if Game.upgrade() then
		return Game.wear_gear() or Game.restock()
	end
	if Game.make_other() then
		return Game.restock()
	end
	why = Game.keep_charged()
	if why then
		return why
	end
	if not Bankmain.open() then
		return "couldn't open a bank"
	end
	if not InventoryLayout.withdraw(bag) then
		local short = InventoryLayout.short_of(bag)
		if short and #short > 0 then
			S.blocked, S.finished = `the bank is short of {table.concat(short, ", ")}`, true
		end
		return "couldn't withdraw the inventory layout"
	end
	Bankmain.close()
	InventoryLayout.reorder(bag)
	return nil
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
	local key = `{stats.kills}/{stats.deaths}/{stats.spines}`
	if key == CONST.REPORT.counters_key then
		return
	end
	CONST.REPORT.counters_key = key
	Host.report_counters({
		{ id = "kills", label = "Kills", value = stats.kills },
		{ id = "spines", label = "Spines", value = stats.spines },
		{ id = "deaths", label = "Deaths", value = stats.deaths },
	})
end

function Loop.on_death()
	stats.deaths += 1
	S.restock, S.pool_tried = "restocking after a death", true
	Arena.forget()
	Log.warn(NAME, `Died ({stats.deaths} of {CONFIG.max_deaths})`)
	S.recovering = Game.wait_until(Gravestone.exists, CONST.GRAVE_APPEARS_MS)
end

function Loop.learn_kill_cost()
	local before, now, cost = S.supplies, Read.reserve(), S.kill_cost
	S.trip_kills += 1
	S.supplies = now
	if before == nil or now == nil then
		return
	end
	local prayer, health = math.max(0, before.prayer - now.prayer), math.max(0, before.health - now.health)
	S.kill_cost = if cost
		then {
			prayer = cost.prayer + (prayer - cost.prayer) * CONST.KILL_LEARN,
			health = cost.health + (health - cost.health) * CONST.KILL_LEARN,
		}
		else { prayer = prayer, health = health }
end

function Loop.read_chat()
	for _, m in ipairs(Chat.new_messages(S.chat_seen) or {}) do
		S.chat_seen = m.uid
		if string.find(m.text, CONST.KILL_TEXT, 1, true) then
			stats.kills += 1
			Loop.learn_kill_cost()
			S.boss_dead_at, S.last_progress_at, S.failed_takes = time(), time(), 0
			S.special_failed = false
			table.clear(S.answers)
			S.last_phase, S.phase_of = false, -1
			table.clear(S.ignored_waves)
			table.clear(S.struck)
			Log.log(
				NAME,
				`Killed Scurrius ({stats.kills} this run, kill count {string.match(m.text, "(%d[%d,]*)") or "?"})`
			)
		elseif string.find(m.text, CONST.DEATH_TEXT, 1, true) then
			Loop.on_death()
		end
	end
end

function Loop.check_timeouts()
	local reason: string? = nil
	if time() - S.last_progress_at >= CONFIG.timeouts.idle_minutes * 60000 then
		reason = `no progress for {CONFIG.timeouts.idle_minutes} minutes`
	elseif S.failures_in_row >= CONFIG.timeouts.max_failures then
		reason = `{S.failures_in_row} failures in a row`
	elseif stats.deaths >= CONFIG.max_deaths and not S.recovering then
		reason = `died {stats.deaths} times`
	end
	if reason then
		Log.log(NAME, `Stopping: {reason}`)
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

function Loop.between_kills(me: Tile): State
	if Fight.awaits_drop() then
		return "FIGHT"
	end
	if (S.restock ~= CONST.BAG_FULL or Read.prize_left()) and #Read.loot(me) > 0 then
		return "LOOT"
	end
	if Fight.loot_left(me) then
		return "FIGHT"
	end
	if Fight.out_of_gear() then
		return "WEAR_USUAL"
	end
	if Handoff.finishing() then
		Log.log(NAME, "The queue asked to wrap up")
		S.finished = true
		return "LOADING"
	end
	if CONFIG.max_kills > 0 and stats.kills >= CONFIG.max_kills then
		Log.log(NAME, `Reached {CONFIG.max_kills} kills`)
		S.finished = true
		return "LOADING"
	end
	if S.restock then
		return "LEAVE"
	end
	if (Prayer.points() or 0) < CONST.MIN_PRAYER and Read.restore() == nil then
		S.restock = "low on prayer points"
		return "LEAVE"
	end
	S.restock = Read.short_of_prayer()
	if S.restock then
		return "LEAVE"
	end
	local hp, max = Player.hitpoints()
	local missing = (max or 0) - (hp or 0)
	if missing >= CONST.PILE_MISSING and time() - S.pile_at >= CONST.PILE_COOLDOWN_MS then
		return "FOOD_PILE"
	end
	local _, food = Read.food()
	if food < CONST.MIN_FOOD then
		S.restock = "low on food"
		return "LEAVE"
	end
	S.restock = Read.short_of_food()
	if S.restock then
		return "LEAVE"
	end
	return "WAIT"
end

function Loop.arena_state(me: Tile): State
	Fight.check_hp()
	local foe = Read.boss()
	Fight.note_floor(foe)
	local target = Fight.target(me, foe)
	local quiet = foe == nil and not Fight.hurt() and not Fight.danger()
	if target == nil then
		if Prayer.is_any_active() then
			return "UNPRAY"
		end
		return Loop.between_kills(me)
	end
	if quiet then
		local next_state = Loop.between_kills(me)
		if S.finished then
			return next_state
		elseif next_state == "LOOT" or next_state == "LEAVE" then
			return Fight.with_prayers(next_state)
		end
	end
	return Fight.state(me, foe, target)
end

function Loop.outside_state(me: Tile): State
	if Prayer.is_any_active() then
		return "UNPRAY"
	end
	if S.clear_bag then
		return "CLEAR_BAG"
	end
	if S.recovering then
		if not Gravestone.exists() then
			S.recovering, S.restock = false, "the grave is gone"
			return "BANK"
		end
		return if Gravestone.npc() then "GRAVE" else "GRAVE_TRAVEL"
	end
	if S.restock == nil and S.supplies ~= nil and Arena.before_water(me) then
		return "CROSS"
	end
	if S.restock == nil and not Read.layouts_ready() then
		S.restock = "getting the layouts"
	end
	if S.restock then
		if Read.pool_ready() then
			return if CONFIG.restore == Supplies.HOUSE then "HOUSE" else "FEROX"
		end
		return "BANK"
	end
	if Arena.before_water(me) then
		return "CROSS"
	end
	local entrance = Arena.ENTRANCE
	if not Player.in_instance() and Walker.distance(me, entrance) <= 5 then
		return "ENTER"
	end
	return "TRAVEL"
end

function Loop.get_state(): State
	S.skip = S.skip or {}
	local s = game_state()
	if not (s.game_state == GameState.LOGGED_IN and s.position ~= nil) then
		return if Read.scene_loading(s) then "LOADING" else "LOGIN"
	end
	Loop.watch_progress(s)
	Loop.read_chat()
	Loop.report_counters()
	local me = Read.position()
	if S.finished or me == nil or (Player.hitpoints() or 0) == 0 then
		return "LOADING"
	end
	if Arena.inside(me) then
		return Loop.arena_state(me)
	end
	return Loop.outside_state(me)
end

local function counted(ok: boolean)
	if ok then
		S.failures_in_row = 0
	else
		S.failures_in_row += 1
	end
end

Handler.states = {
	LOADING = function()
		sleep(100)
	end,
	LOGIN = function()
		Game.sign_in()
	end,
	UNPRAY = function()
		Prayer.deactivate_all()
	end,
	GRAVE_TRAVEL = function()
		Log.log(NAME, "Going back for the grave")
		if not Game.walk(Arena.ENTRANCE, 3) then
			S.failures_in_row += 1
			return
		end
		if Game.wait_until(function(): boolean
			return Gravestone.npc() ~= nil
		end, CONST.GRAVE_APPEARS_MS) then
			S.failures_in_row = 0
			return
		end
		local grave = Gravestone.locate()
		counted(grave ~= nil and Game.walk({ x = grave.x, y = grave.y, plane = grave.plane }, 2))
	end,
	GRAVE = function()
		Grave.loot()
	end,
	CLEAR_BAG = function()
		if Bankmain.open() and Bankmain.deposit_inventory() then
			Bankmain.close()
			S.clear_bag, S.failures_in_row = false, 0
		else
			S.failures_in_row += 1
		end
	end,
	LEAVE = function()
		S.pool_tried = false
		counted(Game.leave(S.restock or "restocking"))
	end,
	HOUSE = function()
		if not House.inside() and not Game.go_home() then
			S.pool_tried = true
			Log.log(NAME, "Couldn't teleport to the house")
			return
		end
		S.pool_tried = true
		local _, why = House.refresh()
		if why then
			Log.log(NAME, `Couldn't restore at the pool: {why}`)
		end
	end,
	FEROX = function()
		if Bankmain.is_open() and not Bankmain.close() then
			return
		end
		if not Ferox.inside() and not (Transports.teleport_item(CONST.FEROX_RING)) then
			S.pool_tried = true
			Log.log(NAME, "Couldn't teleport to Ferox Enclave")
			return
		end
		S.pool_tried = true
		local restored, why = Ferox.restore()
		if not restored then
			Log.log(NAME, `Couldn't restore at the pool: {why}`)
		end
	end,
	BANK = function()
		Log.log(NAME, `Banking: {S.restock}`)
		local why = Game.restock()
		if why then
			S.failures_in_row += 1
			Log.log(NAME, `Couldn't restock: {why}`)
			return
		end
		S.restock, S.pool_tried, S.failures_in_row = nil, false, 0
		S.special_failed = false
		Game.reroll()
		Antiban.do_antiban()
	end,
	TRAVEL = function()
		Log.log(NAME, "Going to the Varrock Sewers")
		counted(Game.walk(Arena.ENTRANCE, 2))
	end,
	ENTER = function()
		local me = Read.position()
		local bars = if me then Objects.nearest(Arena.BARS, me) else nil
		if bars == nil then
			S.failures_in_row += 1
			return
		end
		Log.log(NAME, `Entering the {if CONFIG.public then "public" else "private"} room`)
		if not Objects.approach(bars, if CONFIG.public then CONST.PUBLIC else CONST.PRIVATE) then
			S.failures_in_row += 1
			return
		end
		local entered = Game.wait_until(function(): boolean
			local title = ChatOptions.title()
			if title and string.find(string.lower(title), CONST.CONFIRM, 1, true) then
				ChatOptions.select(if ChatOptions.contains(CONST.SKIP_CONFIRM) then CONST.SKIP_CONFIRM else "Yes.")
			end
			Arena.forget()
			local at = Read.position()
			return at ~= nil
				and Walker.distance(at, Arena.ENTRANCE) > 2
				and (Arena.inside(at) or Arena.before_water(at))
		end, CONST.ENTER_WAIT_MS)
		S.last_hp, S.overhead, S.shot_tick = Player.hitpoints() or 0, CONST.MELEE, -1
		S.trip_kills, S.supplies = 0, Read.reserve()
		counted(entered)
	end,
	CROSS = function()
		local me = Read.position()
		local water = if me then Objects.nearest(Arena.WATER, me) else nil
		counted(water ~= nil and Objects.interact(water, CONST.CROSS))
	end,
	DODGE = function()
		local me = Read.position()
		if me then
			Fight.dodge(me, Read.boss())
		end
	end,
	STEP_IN = function()
		local me = Read.position()
		if me then
			Fight.dodge(me, Fight.target(me, Read.boss()))
		end
	end,
	HOLD = function()
		local me = Read.position()
		if me then
			Fight.dodge(me, Fight.target(me, Read.boss()))
		end
	end,
	EAT = function()
		Game.eat()
	end,
	DRINK = function()
		S.drank_at = time()
		local slot, option = Read.restore()
		Game.drink(slot, option)
		Game.reroll()
	end,
	BOOST = function()
		local slot, option = Read.boost()
		S.boosted_at = time()
		Game.drink(slot, option)
	end,
	OVERHEAD = function()
		S.prayed_at = time()
		Prayer.set(S.overhead, true)
	end,
	PRAY = function()
		S.prayed_at = time()
		if Prayer.activate(Fight.missing_prayers(false)) then
			S.pray_failures = 0
			return
		end
		S.pray_failures += 1
		if S.pray_failures >= CONST.PRAY_ATTEMPTS then
			S.pray_failures = 0
			S.skip["PRAY"] = true
			Log.log(NAME, "Couldn't turn the offensive prayer on, fighting this one without it")
		end
	end,
	WEAR_SPECIAL = function()
		S.attacked_at = 0
		local special = CONFIG.special
		if special and not EquipmentLayout.equip(special, { stop = Fight.danger }) and not Fight.danger() then
			Log.log(NAME, "Couldn't put on the special attack equipment")
			S.special_failed = true
		end
	end,
	ARM_SPECIAL = function()
		S.attacked_at = 0
		if not SpecialAttack.enable() then
			S.special_failed = true
		end
	end,
	DISARM_SPECIAL = function()
		SpecialAttack.set(false)
	end,
	WEAR_USUAL = function()
		S.attacked_at = 0
		local gear = CONFIG.gear
		if gear and not EquipmentLayout.equip(gear, { stop = Fight.danger }) and not Fight.danger() then
			Log.log(NAME, "Couldn't put the usual equipment back on")
			S.skip["WEAR_USUAL"] = true
		end
	end,
	ATTACK = function()
		local me = Read.position()
		local target = if me then Fight.target(me, Read.boss()) else nil
		if target then
			S.attacked_at, S.attacked = time(), target.index
			if Npcs.interact(target, "Attack", false) then
				S.failures_in_row = 0
			else
				S.attacked_at = time() - CONST.ATTACK_GAP_MS + 300
				if target.index == S.rat then
					S.rat, S.refused = -1, target.index
				end
			end
		end
	end,
	SWEEP = function()
		local me = Read.position()
		local after = if me then Fight.next_rat(me, Fight.left_rats(me), S.rat) else nil
		if after and after.index ~= S.hovered then
			S.hovered = after.index
			Npcs.hover_async(after)
		end
		Fight.wait(Random.int(120, 260), S.rat)
	end,
	FIGHT = function()
		local flicked = CONFIG.flicked
		local me = Read.position()
		local fought = Read.boss() ~= nil or (me ~= nil and #Read.rats(me) > 0)
		if flicked and Fight.flicks() and fought and (Prayer.points() or 0) > 0 and not Fight.dodging() then
			Fight.flick(flicked)
		else
			Fight.wait(Random.int(120, 260))
		end
	end,
	LOOT = function()
		Pets.check()
		local me = Read.position()
		local item = if me then Read.loot(me)[1] else nil
		if item then
			Game.loot(item)
		end
	end,
	FOOD_PILE = function()
		S.pile_at = time()
		local me = Read.position()
		local pile = if me then Objects.nearest_of(Arena.FOOD_PILES :: any, me) else nil
		local hp = Player.hitpoints() or 0
		if pile == nil or not Objects.approach(pile, CONST.EAT_PILE) then
			return
		end
		local healed = Game.wait_until(function(): boolean
			return (Player.hitpoints() or 0) > hp + 5 or Read.boss() ~= nil
		end, CONST.PILE_WAIT_MS)
		if healed and Read.boss() == nil then
			Log.log(NAME, "Healed at a food pile")
		end
	end,
	WAIT = function()
		S.skip = {}
		S.supplies = Read.reserve()
		S.last_progress_at = math.max(S.last_progress_at, S.boss_dead_at)
		Pets.check()
		Antiban.do_async_tasks("game")
		Fight.wait(Random.int(300, 700))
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

function Loop.wrap_up()
	local me = Read.position()
	if me and Arena.inside(me) then
		for _ = 1, CONST.WRAP_UP_TAKES do
			local item = Read.loot(me, Read.prize_left())[1]
			if item == nil or Read.boss() or (S.restock == CONST.BAG_FULL and not Read.is_prize(item.id)) then
				break
			end
			Game.loot(item)
		end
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
	Pets.expect(table.unpack(CONST.PETS))
	S.chat_seen = (Chat.last_message() or { uid = 0 }).uid
	S.last_hp = Player.hitpoints() or 0
	if Gravestone.exists() then
		Log.log(NAME, "A grave is waiting from an earlier death")
		S.recovering = true
	end
	local problem = Game.rebuild_layouts()
	if problem then
		Log.log(NAME, `Can't start: {problem}`)
		S.blocked, S.finished = problem, true
		return
	end
	Game.learn_weapon()
	if CONFIG.ratbone and not Game.wears_ratbone() then
		S.restock = "looking for a ratbone weapon"
	elseif S.restock == nil and Read.wants_spine() and Inventory.contains(Ratbone.SPINE) then
		S.restock = "a spine for a ratbone weapon"
	end
end

function Loop.may_finish(): boolean
	if S.recovering or not Handoff.finishing() then
		return false
	end
	local me = Read.position()
	if me and Arena.inside(me) then
		return false
	end
	Log.log(NAME, "The queue asked to wrap up")
	return true
end

function Loop.main()
	while not S.finished do
		if Loop.may_finish() then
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
		end
		Handler.states[state]()
		local me = Read.position()
		if me and Arena.inside(me) then
			sleep(Random.int(20, 50))
		else
			ChatTabs.open("all")
			Antiban.do_async_tasks("outside")
			sleep(Random.int(60, 140))
		end
	end
end

function Loop.run()
	Game.apply_settings(Host.settings())
	Log.log(NAME, `{NAME} started`)
	Loop.setup()
	S.last_progress_at, S.failures_in_row = time(), 0
	Loop.hook_antiban_timeouts()
	local ok, err = pcall(Loop.main)
	if not ok then
		local me = Read.position()
		if me and Arena.inside(me) then
			pcall(Game.leave, "the script hit an error")
		end
		error(err, 0)
	end
	Loop.wrap_up()
	Log.log(NAME, `Done: {stats.kills} kills, {stats.deaths} deaths, {stats.spines} spines`)
end

Loop.run()
