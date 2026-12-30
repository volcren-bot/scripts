--!strict
local Host = require("@volcren/host")
local game_state = Host.game_state
local sleep = Host.sleep
local time = Host.time
type GroundItem = Host.GroundItem
type Loc = Host.Loc
type Npc = Host.Npc
local Antiban = require("@volcren/antiban")
local AntibanTasks = require("@volcren/antiban_tasks")
local Bankmain = require("@volcren/bankmain")
local Biometrics = require("@volcren/biometrics")
local Chat = require("@volcren/chat")
local ChatOptions = require("@volcren/chat_options")
local GameState = require("@volcren/game_state")
local GroundItems = require("@volcren/ground_items")
local Handoff = require("@volcren/handoff")
local House = require("@volcren/house")
local Inventory = require("@volcren/inventory")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local LoginWorldSwitcher = require("@volcren/login_world_switcher")
local Make = require("@volcren/make")
local Npcs = require("@volcren/npcs")
local Objects = require("@volcren/objects")
local Player = require("@volcren/player")
local Quests = require("@volcren/quests")
local Random = require("@volcren/random")
local Stats = require("@volcren/stats")
local Toplevel = require("@volcren/toplevel")
local Varbits = require("@volcren/varbits")
local Walker = require("@volcren/walker")
local WorldSwitcher = require("@volcren/worldswitcher")
local Wornitems = require("@volcren/wornitems")

type Spot = { x: number, y: number, plane: number }
type Step = { name: string, run: () -> boolean, repeats: boolean? }
type Status = "empty" | "set" | "caught" | "broken" | "ground" | "busy"
type Trap = { spot: Spot, empty_since: number? }

local NAME = "TheBirdsAndTheWasps"
local QUEST = "The Birds and the Wasps"
local GOAL = 50
local BIRDS_GOAL = 5

local BIT = {
	STAGE = 10992,
	BIRDS_CAUGHT = 16847,
	ABOUT_WASPS = 16849,
	ABOUT_BIRDS = 16851,
	ABOUT_DARTS = 16853,
	CUTSCENE = 542,
}
local PROGRESS = { 10992, 16841, 16842, 16843, 16847, 16848, 16849, 16850, 16851, 16852, 16853 }

local ITEM = {
	BOX = 34775,
	STING = 34779,
	FEATHER = 34783,
	DART = 34787,
	REPELLENT = 28,
	SNARE = 10006,
	HATS = { 34777, 25129 },
	NETS = { 10010, 11259 },
	JUNK = { 526, 9978 },
}
local TOOLS: { number } = { ITEM.BOX, 34777, 25129, 10010, 11259, ITEM.REPELLENT, ITEM.SNARE }
local MATERIALS: { number } = { ITEM.STING, ITEM.FEATHER, ITEM.DART }

local BEA = { 3216, 3217, 3218 }
local DEALER = { 3219, 3220 }
local SWARMS = { 16475, 16476, 16477, 3226, 3227 }
local CRATE = 26249

local AT = {
	BEA = { x = 3313, y = 3375, plane = 0 },
	DEALER = { x = 3188, y = 3493, plane = 0 },
	WASPS = { x = 3316, y = 3363, plane = 0 },
	BIRDS = { x = 3324, y = 3361, plane = 0 },
}

local TRAP_STATES: { [number]: Status } = {
	[9344] = "broken",
	[9345] = "set",
	[9346] = "busy",
	[63335] = "busy",
	[63336] = "caught",
}
local TRAP_LEVELS = { 1, 40, 60, 80 }
local TRAP_RADIUS = 3
local BLOCKED_FLAGS = 0x1240100
local EMPTY_GRACE_MS = 4000
local TRAP_MS = 12000

local MESSAGE = {
	AGITATED = "insects in the box getting agitated",
	CALMED = "the insects seem to calm down",
	STUNG = "sting you through the holes in the box",
	CANT_LAY = "can't lay a trap here",
	TOO_MANY = "more than",
}
local ANSWERS = { "Yes.", "No thank you.", "Take everything." }

local FREE_SLOTS = 8
local LOOT_SLOTS = 4
local LOW_HITPOINTS = 3
local MAX_ATTEMPTS = 8
local ATTEMPTS_MS = 60000
local STALL_MS = 600000
local RESPONSE_MS = 4000
local CATCH_IDLE_MS = 3500

local blocked: string? = nil
local attempts, last_step, last_signature, changed_at = 0, "", "", 0
local talked: { [number]: boolean } = {}
local bea_stage: number? = nil
local was_talking = false
local seen_outside = false
local banked = false
local agitated = false
local chat_seen = -1
local swarm: Npc? = nil
local stings_seen, stung_at = 0, 0
local traps: { Trap } = {}
local bad_tiles: { [string]: boolean } = {}
local trap_limit: number? = nil
local own_junk: { [number]: number } = {}

local function varbit(id: number): number
	return Varbits.get(id) or 0
end

local function held(items: number | { number }): number
	return Inventory.count_ex(items :: any) or 0
end

local function worn(items: { number }): boolean
	for _, id in items do
		if Wornitems.is_wearing(id) then
			return true
		end
	end
	return false
end

local function wait_until(done: () -> boolean, timeout_ms: number): boolean
	local deadline = time() + timeout_ms
	repeat
		if done() then
			return true
		end
		sleep(100)
	until time() >= deadline
	return done()
end

local function talking(): boolean
	return ChatOptions.contains_continue() or #(ChatOptions.get() or {}) > 0
end

local function in_cutscene(): boolean
	if varbit(BIT.CUTSCENE) ~= 0 then
		return true
	end
	if not Player.in_instance() or House.inside() then
		seen_outside = true
		return false
	end
	return seen_outside
end

local function read_box_messages()
	for _, message in ipairs(Chat.new_messages(chat_seen) or {}) do
		chat_seen = message.uid
		if message.name == "" then
			if string.find(message.text, MESSAGE.AGITATED, 1, true) then
				agitated = true
			elseif
				string.find(message.text, MESSAGE.CALMED, 1, true) or string.find(message.text, MESSAGE.STUNG, 1, true)
			then
				agitated = false
			end
		end
	end
end

local function tend_box()
	read_box_messages()
	if not agitated then
		return
	end
	if held(ITEM.BOX) == 0 then
		agitated = false
		return
	end
	Random.sleep(250, 700)
	Log.log(NAME, "Shaking the bee box")
	if Inventory.interact(ITEM.BOX, "Shake") then
		wait_until(function(): boolean
			read_box_messages()
			return not agitated
		end, RESPONSE_MS)
	end
end

local WALK: Walker.WalkOptions = {
	on_step = function(): boolean
		tend_box()
		return (Player.hitpoints() or 0) > 0
	end,
}

local function go(spot: Spot, near: number): boolean
	local options = table.clone(WALK)
	options.near = near
	options.plane = spot.plane
	local ok, arrived = pcall(Walker.walk, spot, options)
	if not ok then
		Log.log(NAME, `Couldn't walk to {spot.x},{spot.y}: {arrived}`)
		return false
	end
	return arrived
end

local function nearest_npc(ids: { number }, option: string?): Npc?
	local me = Walker.position()
	if me == nil then
		return nil
	end
	local best: Npc?, distance = nil, math.huge
	for _, id in ids do
		local options = if option then Npcs.options(id) or {} else {}
		if option == nil or table.find(options, option) then
			local npc = Npcs.nearest(id, me)
			if npc and Npcs.distance(npc, me) < distance then
				best, distance = npc, Npcs.distance(npc, me)
			end
		end
	end
	return best
end

local function talk_to(ids: { number }, spot: Spot): boolean
	local npc = nearest_npc(ids)
	if npc == nil then
		if not go(spot, 3) then
			return false
		end
		npc = nearest_npc(ids)
	end
	if npc == nil then
		Log.log(NAME, `NPC {ids[1]} isn't at {spot.x},{spot.y}`)
		return false
	end
	return Npcs.approach(npc, "Talk-to", { walk = WALK })
		and wait_until(function(): boolean
			return talking() or in_cutscene()
		end, RESPONSE_MS)
end

local function talk_to_bea(): boolean
	bea_stage = varbit(BIT.STAGE)
	return talk_to(BEA, AT.BEA)
end

local function open_crate(): boolean
	local loc = Objects.nearest(CRATE, AT.BEA)
	if loc == nil then
		if not go(AT.BEA, 3) then
			return false
		end
		loc = Objects.nearest(CRATE, AT.BEA)
	end
	if loc == nil then
		Log.log(NAME, "The equipment crate isn't next to Farmer Bea")
		return false
	end
	return Objects.approach(loc, { "Take-all", "Take-from" }, { walk = WALK })
		and wait_until(function(): boolean
			return talking() or (held(ITEM.REPELLENT) > 0 and (held(ITEM.NETS) > 0 or worn(ITEM.NETS)))
		end, RESPONSE_MS)
end

local function wear_gear(): boolean
	for _, items in { ITEM.HATS, ITEM.NETS } do
		if not worn(items) and not Wornitems.wear(items :: any) then
			return false
		end
	end
	return true
end

local function swarm_offers(option: string): boolean
	return swarm ~= nil and table.find(Npcs.options((swarm :: Npc).id) or {}, option) ~= nil
end

local function catch_wasps(): boolean
	local stings = held(ITEM.STING)
	if stings > stings_seen then
		stung_at = time()
	end
	stings_seen = stings
	swarm = if swarm then Npcs.refresh(swarm) else nil
	if swarm_offers("Catch") and time() - stung_at < CATCH_IDLE_MS then
		sleep(Random.int(150, 350))
		return true
	end
	local option = if swarm_offers("Spray") then "Spray" else "Catch"
	if swarm == nil or not swarm_offers(option) then
		swarm = nearest_npc(SWARMS, "Catch")
		if swarm == nil then
			option = "Spray"
			swarm = nearest_npc(SWARMS, "Spray")
		end
	end
	if swarm == nil then
		go(AT.WASPS, 2)
		return wait_until(function(): boolean
			return nearest_npc(SWARMS, "Catch") ~= nil or nearest_npc(SWARMS, "Spray") ~= nil
		end, RESPONSE_MS)
	end
	local target = swarm :: Npc
	Random.sleep(150, 500)
	local clicked = if Walker.distance(Walker.position() or AT.WASPS, target) > 8
		then Npcs.approach(target, option, { walk = WALK })
		else Npcs.interact(target, option, false)
	if not clicked then
		return false
	end
	return wait_until(function(): boolean
		if option == "Spray" then
			return not swarm_offers("Spray")
		end
		return held(ITEM.STING) > stings or not swarm_offers("Catch") or talking()
	end, RESPONSE_MS * 2)
end

local function key(tile: { x: number, y: number }): string
	return `{tile.x},{tile.y}`
end

local function status_at(spot: Spot): (Status, Loc?, GroundItem?)
	for _, loc in ipairs(Objects.find() or {}) do
		if loc.x == spot.x and loc.y == spot.y and loc.plane == spot.plane and TRAP_STATES[loc.id] then
			return TRAP_STATES[loc.id], loc, nil
		end
	end
	for _, item in ipairs(GroundItems.find(ITEM.SNARE) or {}) do
		if item.x == spot.x and item.y == spot.y and item.plane == spot.plane then
			return "ground", nil, item
		end
	end
	return "empty", nil, nil
end

local function forget_gone_traps()
	for i = #traps, 1, -1 do
		local trap = traps[i]
		if status_at(trap.spot) ~= "empty" then
			trap.empty_since = nil
		elseif trap.empty_since == nil then
			trap.empty_since = time()
		elseif time() - (trap.empty_since :: number) > EMPTY_GRACE_MS then
			table.remove(traps, i)
		end
	end
end

local function max_traps(): number
	if trap_limit then
		return trap_limit
	end
	local level, most = Stats.real_level("Hunter") or 1, 1
	for _, needed in TRAP_LEVELS do
		if level >= needed then
			most += 1
		end
	end
	return most
end

local function free_tile(): Spot?
	local centre = AT.BIRDS
	local grid = Host.collision({
		x1 = centre.x - TRAP_RADIUS,
		y1 = centre.y - TRAP_RADIUS,
		x2 = centre.x + TRAP_RADIUS,
		y2 = centre.y + TRAP_RADIUS,
	})
	if grid == nil then
		return nil
	end
	local taken: { [string]: boolean } = table.clone(bad_tiles)
	for _, loc in ipairs(Objects.find() or {}) do
		for x = loc.x, loc.x + math.max(1, loc.size_x) - 1 do
			for y = loc.y, loc.y + math.max(1, loc.size_y) - 1 do
				taken[key({ x = x, y = y })] = true
			end
		end
	end
	for _, item in ipairs(GroundItems.find() or {}) do
		taken[key(item)] = true
	end
	for _, trap in traps do
		taken[key(trap.spot)] = true
	end
	local open: { Spot } = {}
	for i = 0, grid.width - 1 do
		for j = 0, grid.height - 1 do
			local tile = { x = grid.x + i, y = grid.y + j, plane = centre.plane }
			local flags = grid.flags[i * grid.height + j + 1] or BLOCKED_FLAGS
			if bit32.band(flags, BLOCKED_FLAGS) == 0 and not taken[key(tile)] then
				table.insert(open, tile)
			end
		end
	end
	return if #open > 0 then open[Random.int(1, #open)] else nil
end

local function wait_hands_free()
	wait_until(function(): boolean
		return not Player.is_animating()
	end, RESPONSE_MS)
	Random.sleep(150, 600)
end

local function lay_trap(): boolean
	local spot = free_tile()
	if spot == nil then
		Log.log(NAME, "No free tile for a snare")
		return false
	end
	if not go(spot, 0) or not Player.wait_still() then
		return false
	end
	local me = Walker.position()
	if me == nil or me.x ~= spot.x or me.y ~= spot.y then
		return false
	end
	local last = Chat.last_message()
	local since = if last then last.uid else -1
	if not Inventory.interact(ITEM.SNARE, "Lay") then
		return false
	end
	table.insert(traps, { spot = spot })
	local refused: string? = nil
	local laid = wait_until(function(): boolean
		for _, message in ipairs(Chat.new_messages(since) or {}) do
			local text = string.lower(message.text)
			if string.find(text, MESSAGE.CANT_LAY, 1, true) or string.find(text, MESSAGE.TOO_MANY, 1, true) then
				refused = text
			end
		end
		return refused ~= nil or status_at(spot) == "set"
	end, TRAP_MS)
	if refused then
		Log.log(NAME, `Couldn't lay a snare at {spot.x},{spot.y}: {refused}`)
		table.remove(traps)
		if string.find(refused :: string, MESSAGE.TOO_MANY, 1, true) then
			trap_limit = math.max(1, #traps)
		else
			bad_tiles[key(spot)] = true
		end
		return false
	end
	if laid then
		Log.log(NAME, `Laid a snare at {spot.x},{spot.y}`)
	end
	return laid
end

local function use_trap(trap: Trap, packing: boolean): boolean
	local status, loc, item = status_at(trap.spot)
	local free = Inventory.free_slots() or 0
	local clicked = false
	if loc then
		local option = if status == "caught" then "Check" elseif packing then "Dismantle" else "Reset"
		clicked = Objects.interact(loc, option, false)
	elseif item then
		clicked = GroundItems.interact(item, if packing then "Take" else "Lay", false)
	end
	if not clicked then
		return false
	end
	local done = wait_until(function(): boolean
		local now = status_at(trap.spot)
		return now ~= status and now ~= "busy" and (now ~= "ground" or packing)
	end, TRAP_MS)
	if done and (packing or status == "caught") and status_at(trap.spot) == "empty" then
		local index = table.find(traps, trap)
		if index then
			table.remove(traps, index)
		end
	end
	if done and status == "caught" then
		wait_until(function(): boolean
			return (Inventory.free_slots() or 0) < free
		end, RESPONSE_MS)
		Log.log(NAME, `Birds caught: {varbit(BIT.BIRDS_CAUGHT)}, feathers: {held(ITEM.FEATHER)}`)
	end
	return done
end

local function drop_junk(): boolean
	local slots: { number } = {}
	for _, id in ITEM.JUNK do
		local owned = Inventory.indices_of(id) or {}
		for i, slot in ipairs(owned) do
			if i > (own_junk[id] or 0) then
				table.insert(slots, slot)
			end
		end
	end
	return #slots > 0 and Inventory.shift_drop_slots(slots)
end

local function pack_traps(): boolean
	for _, trap in traps do
		local status = status_at(trap.spot)
		if status ~= "empty" and status ~= "busy" then
			wait_hands_free()
			return use_trap(trap, true)
		end
	end
	sleep(Random.int(300, 600))
	return true
end

local function catch_birds(): boolean
	if (Inventory.free_slots() or 0) < LOOT_SLOTS and drop_junk() then
		return true
	end
	if #traps == 0 and not go(AT.BIRDS, TRAP_RADIUS) then
		return false
	end
	for _, trap in traps do
		local status = status_at(trap.spot)
		if status == "caught" or status == "broken" or status == "ground" then
			wait_hands_free()
			return use_trap(trap, false)
		end
	end
	if #traps < max_traps() and held(ITEM.SNARE) > 0 then
		wait_hands_free()
		return lay_trap()
	end
	Antiban.do_async_tasks("game")
	sleep(Random.int(300, 700))
	return true
end

local function make_darts(): boolean
	local before = held(ITEM.DART)
	if not Inventory.combine(ITEM.STING, ITEM.FEATHER) then
		return false
	end
	wait_until(function(): boolean
		return Make.is_open() or talking() or held(ITEM.DART) > before
	end, RESPONSE_MS)
	if Make.is_open() then
		if not Make.wait_open() then
			return false
		end
		local options = Make.options()
		if options == nil or options[1] == nil or not Make.make(options[1].name, "All") then
			return false
		end
	end
	local count, moved_at = held(ITEM.DART), time()
	while held(ITEM.DART) < GOAL and not talking() and time() - moved_at < RESPONSE_MS do
		if held(ITEM.DART) ~= count then
			count, moved_at = held(ITEM.DART), time()
		end
		sleep(150)
	end
	return held(ITEM.DART) > before
end

local TALK: Step = { name = "Talking to Farmer Bea", run = talk_to_bea }
local GET_BEES: Step = {
	name = "Getting bees from the dealer",
	run = function(): boolean
		return talk_to(DEALER, AT.DEALER)
	end,
}
local DELIVER: Step = { name = "Taking the bees to Farmer Bea", run = talk_to_bea }
local TAKE_GEAR: Step = { name = "Taking the gear from the crate", run = open_crate }
local WEAR_GEAR: Step = { name = "Putting on the hat and the net", run = wear_gear }
local WASPS: Step = { name = "Catching wasps", run = catch_wasps, repeats = true }
local BIRDS: Step = { name = "Catching honey buzzards", run = catch_birds, repeats = true }
local PACK: Step = { name = "Picking up the snares", run = pack_traps, repeats = true }
local DARTS: Step = { name = "Making wasp darts", run = make_darts }

local function hunt_wasps(): Step
	local has_hat, has_net = worn(ITEM.HATS), worn(ITEM.NETS)
	if held(ITEM.REPELLENT) == 0 or not (has_hat or held(ITEM.HATS) > 0) or not (has_net or held(ITEM.NETS) > 0) then
		return TAKE_GEAR
	end
	return if has_hat and has_net then WASPS else WEAR_GEAR
end

local function hunt_birds(): Step
	return if #traps == 0 and held(ITEM.SNARE) == 0 then TALK else BIRDS
end

local function current(stage: number): Step
	if stage < 10 then
		return TALK
	elseif stage < 15 then
		return GET_BEES
	elseif stage < 20 then
		return if held(ITEM.BOX) > 0 then DELIVER else GET_BEES
	elseif stage >= 25 and stage < 30 then
		if held(ITEM.STING) >= GOAL or (varbit(BIT.ABOUT_WASPS) == 0 and not talked[stage]) then
			return TALK
		end
		return hunt_wasps()
	elseif stage >= 35 and stage < 40 then
		if varbit(BIT.BIRDS_CAUGHT) >= BIRDS_GOAL and held(ITEM.FEATHER) >= GOAL then
			return if #traps > 0 then PACK else TALK
		elseif varbit(BIT.ABOUT_BIRDS) == 0 and not talked[stage] then
			return TALK
		end
		return hunt_birds()
	elseif stage >= 45 then
		local needed = GOAL - held(ITEM.DART)
		if held(ITEM.STING) < needed then
			return hunt_wasps()
		elseif held(ITEM.FEATHER) < needed then
			return hunt_birds()
		elseif #traps > 0 then
			return PACK
		end
		local briefed = varbit(BIT.ABOUT_DARTS) ~= 0 or talked[stage]
		return if needed > 0 and briefed then DARTS else TALK
	end
	return TALK
end

local function wants_bank(stage: number): boolean
	if (Inventory.free_slots() or Inventory.SIZE) < FREE_SLOTS and #traps == 0 then
		return true
	elseif banked then
		return false
	elseif stage >= 15 and stage < 20 then
		return held(ITEM.BOX) == 0
	end
	return stage >= 45 and held(ITEM.DART) + math.min(held(ITEM.STING), held(ITEM.FEATHER)) < GOAL
end

local function bank(): string?
	Log.log(NAME, "Banking what the quest doesn't need")
	if not Bankmain.open(nil, WALK) then
		return "couldn't open a bank"
	end
	local keep: { number | string } = {}
	for _, items in { TOOLS, MATERIALS } do
		for _, id in items do
			table.insert(keep, id)
		end
	end
	if not Bankmain.deposit_different(keep) then
		return "couldn't empty the inventory"
	end
	for _, id in TOOLS do
		if (Bankmain.count_ex(id) or 0) > 0 and held(id) == 0 and not Wornitems.is_wearing(id) then
			Bankmain.withdraw(id, if id == ITEM.SNARE then max_traps() else 1, false)
		end
	end
	for _, id in MATERIALS do
		if (Bankmain.count_ex(id) or 0) > 0 then
			Bankmain.withdraw(id, 0, false)
		end
	end
	if not Bankmain.close() then
		return "couldn't close the bank"
	end
	banked = true
	own_junk = {}
	if (Inventory.free_slots() or 0) < FREE_SLOTS then
		return `the inventory needs {FREE_SLOTS} free slots`
	end
	return nil
end

local function signature(): string
	local parts: { string } = {}
	for _, id in PROGRESS do
		table.insert(parts, tostring(varbit(id)))
	end
	for _, slot in ipairs(Inventory.items() or {}) do
		table.insert(parts, `{slot.id}x{slot.quantity}`)
	end
	for _, items in { ITEM.HATS, ITEM.NETS } do
		table.insert(parts, tostring(worn(items)))
	end
	for _, trap in traps do
		table.insert(parts, `{key(trap.spot)}{(status_at(trap.spot))}`)
	end
	return table.concat(parts, ",")
end

local function check_stuck(step: Step, stage: number)
	local now = signature()
	if step.name ~= last_step then
		Log.log(NAME, `Stage {stage}: {step.name}`)
	end
	if step.name ~= last_step or now ~= last_signature then
		attempts, changed_at = 0, time()
	end
	attempts += 1
	last_step, last_signature = step.name, now
	local idle = time() - changed_at
	if idle > STALL_MS or (not step.repeats and attempts > MAX_ATTEMPTS and idle > ATTEMPTS_MS) then
		blocked = `stuck at stage {stage} while {string.lower(step.name)}`
	end
end

local function answer()
	for _, option in ANSWERS do
		if ChatOptions.contains(option) then
			Log.log(NAME, `Picking "{option}"`)
			ChatOptions.select(option)
			return
		end
	end
	if ChatOptions.contains_continue() then
		ChatOptions.continue_chat()
		return
	end
	blocked = `no answer known for "{ChatOptions.to_string() or "?"}" while {string.lower(last_step)}`
end

local function advance()
	if talking() then
		if bea_stage then
			talked[bea_stage] = true
		end
		was_talking = true
		answer()
		return
	elseif in_cutscene() then
		changed_at = time()
		sleep(300)
		return
	end
	bea_stage = nil
	if was_talking then
		was_talking = false
		sleep(600)
		return
	end
	if Toplevel.has_interface() then
		Toplevel.escape_clear()
		return
	end
	tend_box()
	forget_gone_traps()
	if held(ITEM.BOX) == 0 and #traps == 0 and Antiban.do_antiban() then
		changed_at = time()
		return
	end
	local stage = varbit(BIT.STAGE)
	if (Inventory.free_slots() or Inventory.SIZE) < FREE_SLOTS and drop_junk() then
		return
	end
	if wants_bank(stage) then
		blocked = bank()
		return
	end
	local step = current(stage)
	check_stuck(step, stage)
	if blocked then
		return
	end
	if not step.run() then
		sleep(Random.int(400, 900))
	end
end

local function ready(): boolean
	local state = game_state()
	if state.game_state == GameState.LOGGED_IN and state.position ~= nil then
		return true
	elseif
		state.game_state == GameState.LOADING
		or state.game_state == GameState.HOPPING
		or state.game_state == GameState.LOGGED_IN
	then
		sleep(100)
	elseif not Login.sign_in() then
		sleep(5000)
	end
	return false
end

local function missing_requirement(): string?
	if Quests.state(QUEST) == nil then
		return `couldn't read the state of {QUEST}`
	end
	local world, list = WorldSwitcher.current(), Host.world_select()
	for _, entry in if list then list.worlds else {} do
		if entry.id == world then
			return if bit32.band(entry.types, LoginWorldSwitcher.MEMBERS) ~= 0
				then nil
				else `{QUEST} needs a members world, world {world} is free-to-play`
		end
	end
	return "couldn't tell whether this is a members world"
end

local function setup_antiban()
	Biometrics.setup_player()
	local MINUTE, SECOND = Antiban.MINUTE, Antiban.SECOND
	Antiban.set_zoom_range(0, 20)
	Antiban.set_pitch_range(80, 100)

	AntibanTasks.skills = { "Hunter", "Fletching" }
	AntibanTasks.apply_zoom_range()
	AntibanTasks.apply_pitch_range()
	Antiban.add_task(AntibanTasks.handle_randoms, 30 * SECOND, 0.33)
	Antiban.add_task(AntibanTasks.adjust_camera, 3 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_mouse_task, 8 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.lose_focus, 10 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.hover_skills, 18 * MINUTE, 0.33)

	Antiban.add_async_task(AntibanTasks.tiny_camera_rotation, 25 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.tiny_pitch_change, 45 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.small_random_mouse, 40 * SECOND, 0.4, "game")
	Antiban.sync_config()
end

local function wrap_up()
	local settled, why = Handoff.settle()
	if not settled then
		error(`Couldn't leave the account settled: {why}`, 0)
	end
	if blocked then
		Log.log(NAME, `Stopping: {blocked}`)
		Handoff.blocked(blocked)
	else
		Handoff.done()
	end
end

local function run()
	Log.log(NAME, `{QUEST} started`)
	while not ready() do
	end
	blocked = missing_requirement()
	if blocked then
		wrap_up()
		return
	end
	Log.log(NAME, "The quest requirements are met")
	setup_antiban()
	local last = Chat.last_message()
	chat_seen = if last then last.uid else -1
	changed_at = time()
	for _, id in ITEM.JUNK do
		own_junk[id] = #(Inventory.indices_of(id) or {})
	end
	while not blocked and not Quests.is_complete(QUEST) do
		if ready() then
			if (Player.hitpoints() or math.huge) <= LOW_HITPOINTS then
				blocked = "hitpoints are too low to go on"
			elseif Handoff.finishing() and not talking() and not in_cutscene() then
				forget_gone_traps()
				if #traps == 0 then
					break
				end
				pack_traps()
			else
				advance()
			end
			sleep(Random.int(60, 140))
		end
	end
	if Quests.is_complete(QUEST) then
		Log.log(NAME, "Quest complete")
	end
	wrap_up()
end

run()
