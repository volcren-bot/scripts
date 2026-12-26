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
local ChatTabs = require("@volcren/chat_tabs")
local GameState = require("@volcren/game_state")
local GroundItems = require("@volcren/ground_items")
local Handoff = require("@volcren/handoff")
local Inventory = require("@volcren/inventory")
local Item = require("@volcren/item")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local LoginWorldSwitcher = require("@volcren/login_world_switcher")
local Notify = require("@volcren/notify")
local Objects = require("@volcren/objects")
local Pets = require("@volcren/pets")
local Player = require("@volcren/player")
local Random = require("@volcren/random")
local Stats = require("@volcren/stats")
local StatsReport = require("@volcren/stats_report")
local Toplevel = require("@volcren/toplevel")
local Walker = require("@volcren/walker")
local Wornitems = require("@volcren/wornitems")

local NAME = "Barronite miner"

type Tier = { names: { string }, level: number, members: boolean }

local CONST = {
	PET = 13321,
	REPORT = { counters_key = "" },
	MIN_LEVEL = 14,
	SHARDS = "Barronite shards",
	DEPOSIT = "Barronite deposit",
	HAMMER = "Hammer",
	GEM_BAG = "Gem bag",
	OPEN_GEM_BAG = "Open gem bag",
	PICKAXES = {
		{ names = { "Crystal pickaxe" }, level = 71, members = true },
		{
			names = {
				"Infernal pickaxe",
				"Infernal pickaxe (or)",
				"3rd Age pickaxe",
				"Dragon pickaxe",
				"Dragon pickaxe (or)",
			},
			level = 61,
			members = true,
		},
		{ names = { "Rune pickaxe" }, level = 41, members = false },
		{ names = { "Gilded pickaxe" }, level = 41, members = true },
		{ names = { "Adamant pickaxe" }, level = 31, members = false },
		{ names = { "Mithril pickaxe" }, level = 21, members = false },
		{ names = { "Black pickaxe" }, level = 11, members = false },
		{ names = { "Steel pickaxe" }, level = 6, members = false },
		{ names = { "Iron pickaxe" }, level = 1, members = false },
		{ names = { "Bronze pickaxe" }, level = 1, members = false },
	} :: { Tier },
	HAMMERS = {
		{ names = { "Imcando hammer", "Imcando hammer (off-hand)" }, level = 1, members = true },
		{ names = { "Hammer" }, level = 1, members = false },
	} :: { Tier },
	BARREL = { name = "Barrel", option = "Take-pickaxe", pickaxe = "Bronze pickaxe" },
	BANK_TILE = { x = 2979, y = 5797 },
	ROCK = { name = "Barronite rocks", option = "Mine" },
	CRUSHER = { name = "Barronite Crusher", option = "Smith" },
	AREA = { x1 = 2896, y1 = 5760, x2 = 2999, y2 = 5839 },
	MINE_TILE = { x = 2930, y = 5815 },
	HAMMER_RETRY_MS = 30000,
	ROCK_PICKS = { 0.75, 0.2, 0.05 },
	MINE = { IDLE_MS = 3000, STALL_MS = 15000, RECLICKS = 2, POLL_MS = 100, TAB_CHECK_MS = 1000 },
	CRUSH = { IDLE_MS = 3500, RECLICKS = 2 },
	TINY_ANTIBAN = 0.4,
	JUNK_SLOTS = 4,
	FINDS = { 25635, 25633, 25690, 25694, 25686, 25688, 25692 },
}

local Read, Game, Loop, Handler = {}, {}, {}, {}

local CONFIG = {
	crush = true,
	max_shards = 0,
	timeouts = { idle_minutes = 5, max_failures = 4 },
}

local stats = { shards = 0, crushed = 0, rocks = 0, banked = 0, failures = 0 }

type RunState = {
	finished: boolean,
	blocked: string?,
	antiban_ready: boolean,
	antiban_began_at: number,
	last_progress_at: number,
	last_xp: number,
	last_shards: number?,
	failures_in_row: number,
	hammer_retry_at: number,
	geared: boolean,
	members: boolean,
	mining: number,
	skip: { [string]: boolean },
}

function Game.apply_settings(values: { [string]: any })
	if values.crush ~= nil then
		CONFIG.crush = values.crush
	end
	CONFIG.max_shards = values.max_shards or CONFIG.max_shards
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
	antiban_ready = false,
	antiban_began_at = 0,
	last_progress_at = 0,
	last_xp = 0,
	last_shards = nil,
	failures_in_row = 0,
	hammer_retry_at = 0,
	geared = false,
	members = false,
	mining = 0,
	skip = {},
}

type Snapshot = {
	state: ClientState,
	tick: number,
	me: Host.Tile,
	free_slots: number,
	deposits: number,
	junk: number,
}

local snap: Snapshot = nil :: any

type State = "LOADING" | "LOGIN" | "TRAVEL" | "GEAR" | "HAMMER" | "CRUSH" | "BANK" | "MINE" | "WAIT"

type Plan = { rock: Host.Loc? }

local plan: Plan = {}

local report = StatsReport.new()

function Read.current_tick(state: ClientState): number
	return state.tick_count or time() // 600
end

function Read.scene_loading(s: ClientState): boolean
	return s.game_state == GameState.LOADING or s.game_state == GameState.HOPPING or s.game_state == GameState.LOGGED_IN
end

local KEEP: { [string]: boolean } = { [CONST.SHARDS] = true, [CONST.GEM_BAG] = true, [CONST.OPEN_GEM_BAG] = true }
for _, tiers in ipairs({ CONST.PICKAXES, CONST.HAMMERS }) do
	for _, tier in ipairs(tiers) do
		for _, name in ipairs(tier.names) do
			KEEP[name] = true
		end
	end
end

function Read.members_world(): boolean
	local select = Host.world_select()
	if select == nil then
		return false
	end
	for _, world in ipairs(select.worlds) do
		if world.id == select.current then
			return bit32.band(world.types, LoginWorldSwitcher.MEMBERS) ~= 0
		end
	end
	return false
end

function Read.usable(tier: Tier): boolean
	return tier.level <= S.mining and (S.members or not tier.members)
end

function Read.best_held(tiers: { Tier }, worn_only: boolean?): (number?, string?)
	local held: { [string]: boolean } = {}
	for _, item in ipairs(Wornitems.items() or {}) do
		if item.name then
			held[item.name] = true
		end
	end
	if not worn_only then
		for _, item in ipairs(Inventory.items() or {}) do
			if item.name then
				held[item.name] = true
			end
		end
	end
	for i, tier in ipairs(tiers) do
		if Read.usable(tier) then
			for _, name in ipairs(tier.names) do
				if held[name] then
					return i, name
				end
			end
		end
	end
	return nil, nil
end

function Read.has_hammer(): boolean
	return Read.best_held(CONST.HAMMERS) ~= nil
end

function Read.keeps(name: string?): boolean
	return name ~= nil and KEEP[name] == true
end

function Read.refresh_snapshot(state: ClientState): boolean
	if state.position == nil then
		return false
	end
	local items = Inventory.items()
	if items == nil then
		return false
	end
	local deposits, junk = 0, 0
	for _, item in ipairs(items) do
		if item.name == CONST.DEPOSIT then
			deposits += 1
		elseif not Read.keeps(item.name) then
			junk += 1
		end
	end
	snap = {
		state = state,
		tick = Read.current_tick(state),
		me = { x = state.position.x, y = state.position.y },
		free_slots = 28 - #items,
		deposits = deposits,
		junk = junk,
	}
	return true
end

function Read.in_camdozaal(me: Host.Tile, plane: number): boolean
	local a = CONST.AREA
	return plane == 0 and me.x >= a.x1 and me.x <= a.x2 and me.y >= a.y1 and me.y <= a.y2
end

function Read.rock_at(x: number, y: number): Host.Loc?
	for _, loc in ipairs(Objects.find(CONST.ROCK.name) or {}) do
		if loc.x == x and loc.y == y then
			return loc
		end
	end
	return nil
end

function Read.pick_rock(me: Host.Tile): Host.Loc?
	local rocks = Objects.find(CONST.ROCK.name) or {}
	if #rocks == 0 then
		return nil
	end
	table.sort(rocks, function(a, b)
		return Objects.distance(a, me) < Objects.distance(b, me)
	end)
	local weights = {}
	for i = 1, math.min(#rocks, #CONST.ROCK_PICKS) do
		weights[i] = CONST.ROCK_PICKS[i]
	end
	return rocks[Random.weighted_index(weights) or 1]
end

function Game.fail(message: string)
	Log.log(NAME, message)
	S.failures_in_row += 1
	stats.failures += 1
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

	AntibanTasks.skills = { "Mining", "Smithing" }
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
	S.antiban_ready = true
	Log.log(NAME, "Antiban set up")
end

function Game.tiny_antiban()
	if S.antiban_ready and Biometrics.random_boolean(CONST.TINY_ANTIBAN) then
		Antiban.do_async_tasks("game")
	end
end

function Game.block(reason: string)
	Log.log(NAME, reason)
	S.blocked = reason
	S.finished = true
end

function Game.setup()
	while true do
		local state = game_state()
		if Game.ensure_logged_in(state) and Read.refresh_snapshot(state) then
			break
		end
		sleep(100)
	end

	if Bankmain.is_open() then
		Bankmain.close()
	end

	local mining = Stats.get("Mining")
	if mining == nil or mining.real_level < CONST.MIN_LEVEL then
		Game.block(`Barronite needs {CONST.MIN_LEVEL} Mining, you have {mining and mining.real_level or "?"}`)
		return
	end

	S.mining = mining.real_level
	S.members = Read.members_world()
	Log.log(NAME, if S.members then "Members world" else "Free world: members tools are left in the bank")

	local smithing = Stats.get("Smithing")
	if CONFIG.crush and (smithing == nil or smithing.real_level < CONST.MIN_LEVEL) then
		Log.log(NAME, `Crushing needs {CONST.MIN_LEVEL} Smithing, banking the deposits instead`)
		CONFIG.crush = false
	end
	Log.log(NAME, if CONFIG.crush then "Crushing deposits at the Barronite Crusher" else "Banking deposits")

	Game.setup_antiban()
end

function Loop.watch_progress(s: ClientState)
	StatsReport.update(report, s.skills)
	local xp = Stats.total_experience(s.skills) or S.last_xp
	if xp > S.last_xp then
		S.last_progress_at = time()
	end
	S.last_xp = xp
	local shards = Inventory.count_ex(CONST.SHARDS)
	if shards == nil then
		return
	end
	if S.last_shards and shards > S.last_shards then
		stats.shards += shards - S.last_shards
	end
	S.last_shards = shards
end

function Loop.report_counters()
	local key = `{stats.shards}/{stats.crushed}/{stats.rocks}/{stats.banked}/{stats.failures}`
	if key == CONST.REPORT.counters_key then
		return
	end
	CONST.REPORT.counters_key = key
	Host.report_counters({
		{ id = "shards", label = "Shards", value = stats.shards },
		{ id = "crushed", label = "Deposits crushed", value = stats.crushed },
		{ id = "rocks", label = "Rocks mined", value = stats.rocks },
		{ id = "banked", label = "Bank trips", value = stats.banked },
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
	elseif CONFIG.max_shards > 0 and stats.shards >= CONFIG.max_shards then
		Log.log(NAME, `Got {CONFIG.max_shards} shards, stopping the script`)
		S.finished = true
		return
	end
	if reason then
		Game.block(`Stuck: {reason}, stopping the script`)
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

	if not Read.in_camdozaal(snap.me, s.position.plane or 0) then
		return if skipped["TRAVEL"] then "LOADING" else "TRAVEL"
	end
	local full = snap.free_slots == 0
	local hammer = Read.has_hammer()
	if not S.geared then
		return if skipped["GEAR"] then "WAIT" else "GEAR"
	end
	if CONFIG.crush and not hammer and not full and time() >= S.hammer_retry_at then
		return "HAMMER"
	end
	if CONFIG.crush and hammer and snap.deposits > 0 and full and not skipped["CRUSH"] then
		return "CRUSH"
	end
	if (full or snap.junk >= CONST.JUNK_SLOTS) and not skipped["BANK"] then
		return "BANK"
	end
	if full or skipped["MINE"] then
		return "WAIT"
	end
	plan.rock = Read.pick_rock(snap.me)
	return if plan.rock then "MINE" else "WAIT"
end

function Handler.travel()
	Log.log(NAME, "Travelling to Camdozaal")
	local goal = if S.geared then CONST.MINE_TILE else CONST.BANK_TILE
	local ok, walked = pcall(function()
		return Walker.walk(goal, { near = 4, plane = 0 })
	end)
	if not ok then
		Game.block(`Can't reach the barronite mine (Below Ice Mountain must be done): {walked}`)
		return
	end
	if not walked then
		Game.fail("Couldn't walk to the barronite mine")
		S.skip["TRAVEL"] = true
	end
end

function Handler.hammer()
	local hammer = GroundItems.nearest(CONST.HAMMER, snap.me)
	if hammer == nil then
		Log.log(NAME, "No hammer on the ground, mining until it spawns")
		S.hammer_retry_at = time() + CONST.HAMMER_RETRY_MS
		return
	end
	Log.log(NAME, "Picking up the hammer")
	if GroundItems.approach(hammer, "Take") and Inventory.wait_count(CONST.HAMMER, 1, 6000) then
		S.failures_in_row = 0
		return
	end
	Game.fail("Couldn't pick up the hammer")
	S.hammer_retry_at = time() + CONST.HAMMER_RETRY_MS
end

function Handler.mine(rock: Host.Loc)
	if not Objects.approach(rock, CONST.ROCK.option) then
		if Read.rock_at(rock.x, rock.y) then
			Game.fail(`Couldn't mine the rock at {rock.x}, {rock.y}`)
		end
		return
	end
	Inventory.open()
	local start = time()
	local used, shards = 28 - snap.free_slots, Inventory.count_ex(CONST.SHARDS) or 0
	local gained, reclicks = false, 0
	local last_gain, last_anim, last_tab_check = start, start, start
	while true do
		local now = time()
		local items = Inventory.items()
		local now_used, now_shards = items and #items or used, Inventory.count_ex(CONST.SHARDS) or shards
		if now_used > used or now_shards > shards then
			used, shards = now_used, now_shards
			gained, last_gain = true, now
			S.failures_in_row = 0
		end
		if Player.is_animating() then
			last_anim = now
		end
		if Read.rock_at(rock.x, rock.y) == nil then
			if gained then
				stats.rocks += 1
			end
			return
		end
		if now_used >= 28 then
			return
		end
		if not gained and now - start >= CONST.MINE.STALL_MS then
			Game.fail(`No ore from the rock at {rock.x}, {rock.y}`)
			return
		end
		if now - last_anim >= CONST.MINE.IDLE_MS and now - last_gain >= CONST.MINE.IDLE_MS then
			if gained then
				stats.rocks += 1
				return
			end
			if reclicks >= CONST.MINE.RECLICKS then
				Log.log(NAME, `Couldn't start mining the rock at {rock.x}, {rock.y}, moving on`)
				return
			end
			reclicks += 1
			if not Objects.interact(rock, CONST.ROCK.option, nil, nil, nil, true) then
				return
			end
			last_anim = time()
		end
		if now - last_tab_check >= CONST.MINE.TAB_CHECK_MS then
			last_tab_check = now
			Inventory.open()
		end
		Game.tiny_antiban()
		sleep(CONST.MINE.POLL_MS)
	end
end

function Read.find_counts(): { [number]: number }
	local counts: { [number]: number } = {}
	for _, id in ipairs(CONST.FINDS) do
		counts[id] = Inventory.count(id) or 0
	end
	return counts
end

function Handler.report_finds(before: { [number]: number })
	for id, had in pairs(before) do
		local now = Inventory.count(id) or 0
		if now > had then
			Log.log(NAME, `Found {Item.name(id) or id} in a deposit`)
			Notify.drop(id, now - had, true)
		end
		before[id] = now
	end
end

function Handler.crush()
	Log.log(NAME, `Crushing {snap.deposits} deposits`)
	local crusher = Objects.nearest(CONST.CRUSHER.name, snap.me)
	local finds = Read.find_counts()
	if crusher == nil or not Objects.approach(crusher, CONST.CRUSHER.option) then
		Game.fail("Couldn't use the Barronite Crusher")
		S.skip["CRUSH"] = true
		return
	end
	local deposits, reclicks = snap.deposits, 0
	local last_drop, last_anim = time(), time()
	while true do
		local now = time()
		local left = Inventory.count(CONST.DEPOSIT) or deposits
		Handler.report_finds(finds)
		if left < deposits then
			stats.crushed += deposits - left
			deposits, last_drop = left, now
			S.failures_in_row = 0
		end
		if left == 0 then
			return
		end
		if Player.is_animating() then
			last_anim = now
		end
		if now - last_anim >= CONST.CRUSH.IDLE_MS and now - last_drop >= CONST.CRUSH.IDLE_MS then
			if reclicks >= CONST.CRUSH.RECLICKS then
				Game.fail("The crusher stopped crushing")
				S.skip["CRUSH"] = true
				return
			end
			reclicks += 1
			crusher = Objects.nearest(CONST.CRUSHER.name, snap.me)
			if crusher == nil or not Objects.interact(crusher, CONST.CRUSHER.option) then
				return
			end
			last_anim = time()
		end
		Game.tiny_antiban()
		sleep(CONST.MINE.POLL_MS)
	end
end

function Game.withdraw_best(tiers: { Tier }): string?
	local worn = Read.best_held(tiers, true)
	for i, tier in ipairs(tiers) do
		if worn and worn <= i then
			return nil
		end
		if Read.usable(tier) then
			for _, name in ipairs(tier.names) do
				if Bankmain.contains(name) and Bankmain.withdraw(name, 1) then
					return name
				end
			end
		end
	end
	return nil
end

function Game.take_barrel_pickaxe(): boolean
	local barrel = Objects.nearest(CONST.BARREL.name, snap.me)
	if barrel == nil or not Objects.approach(barrel, CONST.BARREL.option) then
		return false
	end
	return Inventory.wait_count(CONST.BARREL.pickaxe, 1, 6000)
end

function Handler.gear()
	Log.log(NAME, "Getting the tools from the bank")
	if not Bankmain.open() then
		Game.fail("The bank chest didn't open")
		S.skip["GEAR"] = true
		return
	end
	if not Bankmain.deposit_different({ CONST.SHARDS, CONST.DEPOSIT, CONST.GEM_BAG, CONST.OPEN_GEM_BAG }) then
		Game.fail("The inventory wasn't deposited")
		S.skip["GEAR"] = true
		Bankmain.close()
		return
	end
	local took: { string } = {}
	local pickaxe = Game.withdraw_best(CONST.PICKAXES)
	if pickaxe then
		table.insert(took, pickaxe)
	end
	if CONFIG.crush then
		local hammer = Game.withdraw_best(CONST.HAMMERS)
		if hammer then
			table.insert(took, hammer)
		end
	end
	local bags: { string | number } = { CONST.GEM_BAG, CONST.OPEN_GEM_BAG }
	if S.members and not Inventory.contains_any(bags) and Bankmain.contains_any(bags) then
		if Bankmain.withdraw(bags, 1) then
			table.insert(took, CONST.GEM_BAG)
		end
	end
	Bankmain.close()
	if #took > 0 then
		Log.log(NAME, `Took {table.concat(took, ", ")}`)
	end

	if Inventory.contains(CONST.GEM_BAG) then
		Log.log(NAME, "Opening the gem bag")
		Inventory.interact(CONST.GEM_BAG, "Open")
		if not Inventory.wait_count(CONST.OPEN_GEM_BAG, 1, 3000) then
			Log.log(NAME, "The gem bag didn't open")
		end
	end

	if Read.best_held(CONST.PICKAXES) == nil then
		Log.log(NAME, "No usable pickaxe in the bank, taking one from the barrel")
		if not Game.take_barrel_pickaxe() then
			Game.fail("Couldn't take a pickaxe from the barrel")
			S.skip["GEAR"] = true
			return
		end
	end
	local _, using = Read.best_held(CONST.PICKAXES)
	Log.log(NAME, `Mining with the {using}`)
	S.geared, S.failures_in_row = true, 0
	S.last_progress_at = time()
end

function Handler.bank()
	local keep_deposits = CONFIG.crush and Read.has_hammer()
	Log.log(NAME, if snap.deposits > 0 and not keep_deposits then "Banking deposits" else "Banking gems and finds")
	if not Bankmain.open() then
		Game.fail("The bank chest didn't open")
		S.skip["BANK"] = true
		return
	end
	local keep: { string | number } = {}
	for name in pairs(KEEP) do
		table.insert(keep, name)
	end
	if keep_deposits then
		table.insert(keep, CONST.DEPOSIT)
	end
	if Bankmain.deposit_different(keep) then
		stats.banked += 1
		S.failures_in_row = 0
	else
		Game.fail("The inventory wasn't deposited")
		S.skip["BANK"] = true
	end
	Bankmain.close()
	S.last_progress_at = time()
end

function Handler.wait()
	local mine = CONST.MINE_TILE
	if math.max(math.abs(mine.x - snap.me.x), math.abs(mine.y - snap.me.y)) > 12 then
		Walker.walk(CONST.MINE_TILE, { near = 4, plane = 0 })
		return
	end
	Game.tiny_antiban()
	sleep(Random.int(400, 900))
end

function Handler.after_unit()
	if not Antiban.do_antiban() then
		S.skip["MINE"] = true
	end
end

Handler.states = {
	LOADING = function()
		sleep(100)
	end,
	LOGIN = function()
		Game.sign_in()
	end,
	TRAVEL = function()
		Handler.travel()
	end,
	GEAR = function()
		Handler.gear()
	end,
	HAMMER = function()
		Handler.hammer()
	end,
	CRUSH = function()
		Handler.crush()
		Handler.after_unit()
	end,
	BANK = function()
		Handler.bank()
	end,
	MINE = function()
		Handler.mine(assert(plan.rock))
		Handler.after_unit()
	end,
	WAIT = function()
		Handler.wait()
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
	Pets.expect(CONST.PET)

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
		Pets.check()

		Antiban.do_async_tasks("outside")
		sleep(Random.int(60, 140))
	end
	Loop.wrap_up()
	Log.log(NAME, "Done")
end

Loop.run()
