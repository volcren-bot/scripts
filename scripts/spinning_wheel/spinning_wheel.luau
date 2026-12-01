--!strict
local Host = require("@volcren/host")
local game_state = Host.game_state
local sleep = Host.sleep
local time = Host.time
type ClientState = Host.ClientState
local Antiban = require("@volcren/antiban")
local AntibanTasks = require("@volcren/antiban_tasks")
local Bankmain = require("@volcren/bankmain")
local BankpinKeypad = require("@volcren/bankpin_keypad")
local Biometrics = require("@volcren/biometrics")
local ChatOptions = require("@volcren/chat_options")
local ChatTabs = require("@volcren/chat_tabs")
local GameState = require("@volcren/game_state")
local Handoff = require("@volcren/handoff")
local Inventory = require("@volcren/inventory")
local Item = require("@volcren/item")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local Make = require("@volcren/make")
local Mouse = require("@volcren/mouse")
local Objects = require("@volcren/objects")
local Player = require("@volcren/player")
local Random = require("@volcren/random")
local Stats = require("@volcren/stats")
local StatsReport = require("@volcren/stats_report")
local Toplevel = require("@volcren/toplevel")
local Varbits = require("@volcren/varbits")
local Walker = require("@volcren/walker")
local Widgets = require("@volcren/widgets")

local NAME = "Spinning wheel"

type Product = { item: string, level: number }

local PRODUCTS: { Product } = {
	{ item = "Bow string", level = 10 },
	{ item = "Linen yarn", level = 12 },
}

local CONST = {
	REPORT = { counters_key = "" },
	SKILL = "Crafting",
	WHEEL = "Spinning wheel",
	SPIN = "Spin",
	FLAX = "Flax",
	BALE = "Bale of flax",
	BALE_FLAX = 25,
	SPOOL = "Bow string spool",
	SPOOL_PRODUCT = "Bow string",
	SPOOL_CHARGES = 17291,
	SPOOL_SIZE = 17293,
	SPOOL_CAPACITY = { 250, 500, 2000, 5000, 10000, 100000 },
	EMPTY_TAKE = "Bank notes",
	EMPTY_ALL = "Take all",
	EMPTY_NEAR_BANK = 2,
	START_MS = 4000,
	SPIN_IDLE_MS = 6000,
	CONFIRM_MS = 2400,
	HOVER_BANK_LEFT = 1,
}

local Read, Game, Loop, Handler = {}, {}, {}, {}

local CONFIG = {
	product = PRODUCTS[1].item,
	max_made = 0,
	timeouts = { idle_minutes = 5, max_failures = 4 },
}

local stats = { made = 0, trips = 0, failures = 0 }

type RunState = {
	finished: boolean,
	blocked: string?,
	antiban_began_at: number,
	last_progress_at: number,
	last_xp: number,
	failures_in_row: number,
	product: Product,
	spinning: boolean,
	spin_progress_at: number,
	hovered_bank: boolean,
	last_flax: number?,
}

local S: RunState = {
	finished = false,
	blocked = nil,
	antiban_began_at = 0,
	last_progress_at = 0,
	last_xp = 0,
	failures_in_row = 0,
	product = PRODUCTS[1],
	spinning = false,
	spin_progress_at = 0,
	hovered_bank = false,
	last_flax = nil,
}

type Snapshot = {
	state: ClientState,
	flax: number,
	bales: number,
	spool: number,
	free: number,
}

local snap: Snapshot = nil :: any

type State = "LOADING" | "LOGIN" | "LEVEL_UP" | "BANK" | "EMPTY" | "UNPACK" | "SPIN" | "MAKE" | "WAIT"

local report = StatsReport.new()

function Read.scene_loading(s: ClientState): boolean
	return s.game_state == GameState.LOADING or s.game_state == GameState.HOPPING or s.game_state == GameState.LOGGED_IN
end

function Read.refresh_snapshot(state: ClientState): boolean
	if state.position == nil then
		return false
	end
	local flax = Inventory.count_ex(CONST.FLAX)
	local bales = Inventory.count_ex(CONST.BALE)
	local spool = Inventory.count_ex(CONST.SPOOL)
	local free = Inventory.free_slots()
	if flax == nil or bales == nil or spool == nil or free == nil then
		return false
	end
	snap = { state = state, flax = flax, bales = bales, spool = spool, free = free }
	return true
end

function Read.uses_spool(): boolean
	return S.product.item == CONST.SPOOL_PRODUCT
end

function Read.spool_room(): number
	local charges = Varbits.get(CONST.SPOOL_CHARGES)
	local capacity = CONST.SPOOL_CAPACITY[(Varbits.get(CONST.SPOOL_SIZE) or 0) + 1]
	if charges == nil or capacity == nil then
		return math.huge
	end
	return math.max(capacity - charges, 0)
end

function Read.spool_full(): boolean
	return snap.spool > 0 and Read.uses_spool() and Read.spool_room() == 0
end

function Read.spin_amount(): Make.AmountArg
	if Read.uses_spool() and snap.spool > 0 then
		local room = Read.spool_room()
		if room < snap.flax then
			return room
		end
	end
	return "All"
end

function Read.banks_next(): boolean
	if snap.bales == 0 then
		return true
	end
	if Read.uses_spool() and snap.spool > 0 then
		return Read.spool_room() <= snap.flax
	end
	return snap.free < CONST.BALE_FLAX
end

function Read.keep(): { Item.Item }
	local keep: { Item.Item } = { CONST.FLAX, CONST.BALE }
	if Read.uses_spool() then
		table.insert(keep, CONST.SPOOL)
	end
	return keep
end

function Read.spinning(): boolean
	if not S.spinning then
		return false
	end
	if Player.is_animating() then
		S.spin_progress_at = time()
	end
	return time() - S.spin_progress_at < CONST.SPIN_IDLE_MS
end

function Read.product_named(name: string): Product?
	for _, product in ipairs(PRODUCTS) do
		if product.item == name then
			return product
		end
	end
	return nil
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

function Game.block(reason: string)
	Log.log(NAME, `{reason}, stopping the script`)
	S.blocked = reason
	S.finished = true
end

function Game.fail(reason: string)
	Log.log(NAME, reason)
	S.failures_in_row += 1
	stats.failures += 1
end

function Game.apply_settings(values: { [string]: any })
	CONFIG.product = values.product or CONFIG.product
	CONFIG.max_made = values.max_made or CONFIG.max_made
end

function Game.choose_product(): boolean
	local product = Read.product_named(CONFIG.product)
	if product == nil then
		Game.block(`Unknown item {CONFIG.product}`)
		return false
	end
	local level = Stats.level(CONST.SKILL)
	if level ~= nil and level < product.level then
		Game.block(`{product.item} needs {CONST.SKILL} level {product.level}`)
		return false
	end
	if product ~= S.product then
		S.product = product
		Log.log(NAME, `Spinning {product.item}`)
	end
	return true
end

function Game.poll_settings()
	local values = Host.form_update()
	if values then
		Game.apply_settings(values)
		Game.choose_product()
		Log.log(NAME, "Settings updated")
	end
end

function Game.setup_antiban()
	Biometrics.setup_player()
	local MINUTE, SECOND = Antiban.MINUTE, Antiban.SECOND
	Antiban.set_zoom_range(0, 40)
	Antiban.set_pitch_range(80, 100)

	AntibanTasks.skills = { CONST.SKILL, "Total" }
	AntibanTasks.apply_zoom_range()
	AntibanTasks.apply_pitch_range()
	Antiban.add_task(AntibanTasks.handle_randoms, 30 * SECOND, 0.33)
	Antiban.add_task(AntibanTasks.adjust_camera, 3 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_camera_task, 7 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_mouse_task, 8 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_chat_task, 9 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.lose_focus, 10 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_game_tab_task, 12 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.hover_skills, 18 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.adjust_minimap_zoom, 13 * MINUTE, 0.33)

	Antiban.add_walk_task(AntibanTasks.adjust_camera, 2 * MINUTE, 0.33)
	Antiban.add_walk_task(AntibanTasks.random_chat_tab, 3 * MINUTE, 0.33)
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
	Antiban.add_async_task(AntibanTasks.random_chat_tab, 50 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.toggle_chat_tab, 80 * SECOND, 0.4, "outside")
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

	if not Game.choose_product() then
		return
	end
	Game.setup_antiban()
end

function Loop.watch_progress(s: ClientState)
	StatsReport.update(report, s.skills)
	local xp = Stats.total_experience(s.skills) or S.last_xp
	if xp > S.last_xp then
		S.last_progress_at = time()
	end
	S.last_xp = xp
end

function Loop.watch_spinning()
	local before = S.last_flax
	S.last_flax = snap.flax
	if before == nil or Bankmain.is_open() or snap.flax >= before or not S.spinning then
		return
	end
	stats.made += before - snap.flax
	S.failures_in_row = 0
	S.spin_progress_at = time()
end

function Loop.report_counters()
	local key = `{stats.made}/{stats.trips}/{stats.failures}`
	if key == CONST.REPORT.counters_key then
		return
	end
	CONST.REPORT.counters_key = key
	Host.report_counters({
		{ id = "made", label = "Made", value = stats.made },
		{ id = "trips", label = "Bank trips", value = stats.trips },
		{ id = "failures", label = "Failures", value = stats.failures, percent_of = "trips" },
	})
end

function Loop.check_timeouts()
	local t = CONFIG.timeouts
	local idle = time() - S.last_progress_at
	if idle >= t.idle_minutes * 60000 then
		Game.block(`Stuck: no xp for {t.idle_minutes} minutes`)
	elseif S.failures_in_row >= t.max_failures then
		Game.block(`Stuck: {S.failures_in_row} failures in a row`)
	elseif CONFIG.max_made > 0 and stats.made >= CONFIG.max_made then
		Log.log(NAME, `Made {stats.made} items, stopping the script`)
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

function Loop.bank_state(): State
	local held = Bankmain.inventory
	if held.contains_different(Read.keep()) then
		return "BANK"
	end
	if Read.uses_spool() and (held.count_ex(CONST.SPOOL) or 0) == 0 and (Bankmain.count_ex(CONST.SPOOL) or 0) > 0 then
		return "BANK"
	end
	if (held.count_ex(CONST.FLAX) or 0) == 0 and (held.count_ex(CONST.BALE) or 0) == 0 then
		return "BANK"
	end
	return Loop.work_state()
end

function Loop.work_state(): State
	if Read.spinning() then
		return "WAIT"
	end
	if Read.uses_spool() and snap.spool > 0 and Inventory.contains_different(Read.keep()) then
		return "BANK"
	end
	if Read.spool_full() then
		return "EMPTY"
	end
	if snap.flax > 0 then
		return "SPIN"
	end
	if snap.bales > 0 and snap.free >= CONST.BALE_FLAX then
		return "UNPACK"
	end
	return "BANK"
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
	Loop.watch_spinning()
	Loop.report_counters()

	if ChatOptions.leveled_up() then
		S.spinning = false
		return "LEVEL_UP"
	end
	if Bankmain.is_open() then
		return Loop.bank_state()
	end
	if Make.is_open() then
		return "MAKE"
	end
	return Loop.work_state()
end

function Handler.close_bank(): boolean
	if not Bankmain.is_open() then
		return true
	end
	if not Bankmain.close() then
		Game.fail("Couldn't close the bank")
		return false
	end
	return true
end

function Handler.open_bank()
	S.spinning, S.hovered_bank = false, false
	if not Bankmain.open() then
		Game.fail("Couldn't open the bank")
		return
	end
	stats.trips += 1
end

function Handler.deposit(keep: { Item.Item }): boolean
	local ok = if Bankmain.inventory.contains_any(keep)
		then Bankmain.deposit_different(keep)
		else Bankmain.deposit_inventory()
	if not ok then
		return false
	end
	return Widgets.wait_for(function(): boolean
		return not Bankmain.inventory.contains_different(keep)
	end, CONST.CONFIRM_MS, 50)
end

function Handler.withdraw(item: string, amount: number): boolean
	local before = Bankmain.inventory.count_ex(item) or 0
	if not Bankmain.withdraw(item, amount, false) then
		Game.fail(`Couldn't withdraw {item}`)
		return false
	end
	local ok = Widgets.wait_for(function(): boolean
		return (Bankmain.inventory.count_ex(item) or 0) > before
	end, CONST.CONFIRM_MS, 50)
	if not ok then
		Game.fail(`{item} didn't show up in the inventory`)
	end
	return ok
end

function Handler.restock()
	local held = Bankmain.inventory
	if Read.uses_spool() and (held.count_ex(CONST.SPOOL) or 0) == 0 and (Bankmain.count_ex(CONST.SPOOL) or 0) > 0 then
		Handler.withdraw(CONST.SPOOL, 1)
		return
	end
	if (held.count_ex(CONST.FLAX) or 0) > 0 or (held.count_ex(CONST.BALE) or 0) > 0 then
		return
	end
	if (Bankmain.count_ex(CONST.BALE) or 0) > 0 then
		Handler.withdraw(CONST.BALE, 0)
	elseif (Bankmain.count_ex(CONST.FLAX) or 0) > 0 then
		Handler.withdraw(CONST.FLAX, 0)
	else
		Game.block(`Out of {CONST.FLAX} and {CONST.BALE}`)
	end
end

function Handler.bank()
	if not Bankmain.is_open() then
		Handler.open_bank()
		return
	end
	local keep = Read.keep()
	if Bankmain.inventory.contains_different(keep) and not Handler.deposit(keep) then
		Game.fail("Couldn't deposit the inventory")
		return
	end
	Handler.restock()
end

function Handler.near_bank(): boolean
	local me = Walker.position()
	local bank = Bankmain.nearest()
	if me == nil or bank == nil then
		if not Bankmain.travel() then
			Game.fail("Couldn't travel to a bank")
		end
		return false
	end
	local spot = bank.loc or bank.npc
	if spot == nil then
		return false
	end
	local at: Host.Tile = { x = spot.x, y = spot.y }
	if Walker.distance(me, at) <= CONST.EMPTY_NEAR_BANK then
		return true
	end
	if not Walker.walk(at, { near = CONST.EMPTY_NEAR_BANK, plane = me.plane }) then
		Game.fail("Couldn't walk to the bank")
	end
	return false
end

function Handler.empty()
	if not Handler.close_bank() then
		return
	end
	S.spinning = false
	if not Handler.near_bank() then
		return
	end
	if not Inventory.interact(CONST.SPOOL, "Empty") then
		Game.fail(`Couldn't empty the {CONST.SPOOL}`)
		return
	end
	Widgets.wait_for(function(): boolean
		return ChatOptions.contains(CONST.EMPTY_TAKE) or ChatOptions.contains(CONST.EMPTY_ALL)
	end, CONST.CONFIRM_MS, 50)
	if not ChatOptions.contains(CONST.EMPTY_TAKE) then
		ChatOptions.select("Cancel")
		Game.fail(`The {CONST.SPOOL} didn't offer bank notes`)
		return
	end
	if not ChatOptions.select(CONST.EMPTY_TAKE) then
		Game.fail(`Couldn't take the {CONST.SPOOL}'s strings as notes`)
		return
	end
	local function emptied(): boolean
		return (Varbits.get(CONST.SPOOL_CHARGES) or 1) == 0
	end
	local asked = Widgets.wait_for(function(): boolean
		return emptied() or ChatOptions.contains(CONST.EMPTY_ALL)
	end, CONST.CONFIRM_MS, 50)
	if asked and not emptied() and not ChatOptions.select(CONST.EMPTY_ALL) then
		Game.fail(`Couldn't take all the {CONST.SPOOL}'s strings`)
		return
	end
	if not Widgets.wait_for(emptied, CONST.CONFIRM_MS, 50) then
		Game.fail(`The {CONST.SPOOL} didn't empty`)
		return
	end
	Log.log(NAME, `Emptied the {CONST.SPOOL}`)
end

function Handler.unpack()
	if not Handler.close_bank() then
		return
	end
	local flax_before = snap.flax
	if not Inventory.interact(CONST.BALE, "Unpack") then
		Game.fail(`Couldn't unpack a {CONST.BALE}`)
		return
	end
	local unpacked = Widgets.wait_for(function(): boolean
		return (Inventory.count_ex(CONST.FLAX) or flax_before) > flax_before
	end, CONST.CONFIRM_MS, 50)
	if not unpacked then
		Game.fail(`The {CONST.BALE} didn't unpack`)
	end
end

function Handler.spin()
	if not Handler.close_bank() or not Game.choose_product() then
		return
	end
	local me = Walker.position()
	local wheel = me and Objects.nearest(CONST.WHEEL, me)
	if wheel == nil then
		Game.block(`No {CONST.WHEEL} nearby`)
		return
	end
	if not Objects.interact(wheel, CONST.SPIN) then
		Game.fail(`Couldn't use the {CONST.WHEEL}`)
		return
	end
	if not Make.wait_open(CONST.START_MS) then
		Game.fail("The spinning menu didn't open")
	end
end

function Handler.make()
	if not Game.choose_product() then
		return
	end
	local item = S.product.item
	if not Make.make(item, Read.spin_amount()) then
		Game.fail(`Couldn't pick {item} in the spinning menu`)
		return
	end
	local flax_before = snap.flax
	local started = Widgets.wait_for(function(): boolean
		return (Inventory.count_ex(CONST.FLAX) or flax_before) < flax_before or Player.is_animating()
	end, CONST.START_MS, 100)
	if not started then
		Game.fail(`{item} didn't start`)
		return
	end
	S.spinning, S.spin_progress_at, S.hovered_bank = true, time(), false
end

function Handler.hover_bank()
	if S.hovered_bank or Mouse.busy() or snap.flax > CONST.HOVER_BANK_LEFT or not Read.banks_next() then
		return
	end
	S.hovered_bank = true
	Bankmain.hover(nil, false)
end

function Handler.wait()
	if not Antiban.do_async_tasks("game") then
		Antiban.do_async_tasks("outside")
	end
	Antiban.do_antiban()
	Handler.hover_bank()
	sleep(Random.int(200, 400))
end

Handler.states = {
	LOADING = function()
		sleep(100)
	end,
	LOGIN = function()
		Game.sign_in()
	end,
	LEVEL_UP = function()
		ChatOptions.handle_level_up()
	end,
	BANK = Handler.bank,
	EMPTY = Handler.empty,
	UNPACK = Handler.unpack,
	SPIN = Handler.spin,
	MAKE = Handler.make,
	WAIT = Handler.wait,
}

local last_stray_at = 0
local function close_stray()
	if not Toplevel.has_interface() or time() - last_stray_at < 2000 then
		return
	end
	if Bankmain.is_open() or Make.is_open() or BankpinKeypad.is_open() then
		return
	end
	last_stray_at = time()
	Log.log(NAME, `Closing the {Toplevel.interface_name() or "interface"} that is in the way`)
	Toplevel.escape_clear()
end

function Loop.restore_tabs()
	if Toplevel.has_interface() or Make.is_open() then
		return
	end
	Inventory.open()
	ChatTabs.open("all")
end

function Loop.wrap_up()
	StatsReport.flush(report)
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
	Log.log(NAME, `{NAME} started: {CONFIG.product}`)
	Game.setup()
	S.last_progress_at, S.failures_in_row = time(), 0
	Loop.hook_antiban_timeouts()

	while not S.finished do
		if Handoff.finishing() and not Read.spinning() then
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
		if state == "SPIN" or state == "UNPACK" or state == "EMPTY" then
			Loop.restore_tabs()
		end
		Handler.states[state]()
		sleep(Random.int(60, 140))
	end
	Loop.wrap_up()
	Log.log(NAME, "Done")
end

Loop.run()
