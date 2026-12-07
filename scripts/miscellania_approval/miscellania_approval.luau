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
local Handoff = require("@volcren/handoff")
local Inventory = require("@volcren/inventory")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local Objects = require("@volcren/objects")
local Player = require("@volcren/player")
local Random = require("@volcren/random")
local Stats = require("@volcren/stats")
local StatsReport = require("@volcren/stats_report")
local Toplevel = require("@volcren/toplevel")
local Walker = require("@volcren/walker")

local NAME = "Miscellania approval"

local CONST = {
	REPORT = { counters_key = "" },
	APPROVAL_VARBIT = 72,
	APPROVAL_MAX = 127,
	MIN_LEVEL = 35,
	TREE = { name = "Teak tree", option = "Chop down" },
	TEAK_TILE = { x = 2599, y = 3895 },
	TEAK_RADIUS = 14,
	TREE_PICKS = { 0.75, 0.2, 0.05 },
	CHOP = { IDLE_MS = 3500, STALL_MS = 15000, RECLICKS = 2, POLL_MS = 100 },
	TINY_ANTIBAN = 0.4,
}

local Read, Game, Loop, Handler = {}, {}, {}, {}

local CONFIG = {
	timeouts = { idle_minutes = 5, max_failures = 4 },
}

local stats = { gained = 0, trees = 0, failures = 0 }

type RunState = {
	finished: boolean,
	blocked: string?,
	antiban_ready: boolean,
	antiban_began_at: number,
	last_progress_at: number,
	last_xp: number,
	last_approval: number?,
	failures_in_row: number,
	skip: { [string]: boolean },
}

local S: RunState = {
	finished = false,
	blocked = nil,
	antiban_ready = false,
	antiban_began_at = 0,
	last_progress_at = 0,
	last_xp = 0,
	last_approval = nil,
	failures_in_row = 0,
	skip = {},
}

type Snapshot = {
	state: ClientState,
	me: Host.Tile,
	approval: number,
}

local snap: Snapshot = nil :: any

type State = "LOADING" | "LOGIN" | "TRAVEL" | "CHOP" | "WAIT"

type Plan = { tree: Host.Loc? }

local plan: Plan = {}

local report = StatsReport.new()

function Read.scene_loading(s: ClientState): boolean
	return s.game_state == GameState.LOADING or s.game_state == GameState.HOPPING or s.game_state == GameState.LOGGED_IN
end

function Read.approval(): number?
	return Host.varbit(CONST.APPROVAL_VARBIT)
end

function Read.percent(approval: number): number
	return approval * 100 // CONST.APPROVAL_MAX
end

function Read.refresh_snapshot(state: ClientState): boolean
	if state.position == nil then
		return false
	end
	local approval = Read.approval()
	if approval == nil then
		return false
	end
	snap = {
		state = state,
		me = { x = state.position.x, y = state.position.y },
		approval = approval,
	}
	return true
end

function Read.near_teaks(me: Host.Tile): boolean
	local t = CONST.TEAK_TILE
	return math.max(math.abs(t.x - me.x), math.abs(t.y - me.y)) <= CONST.TEAK_RADIUS
end

function Read.tree_at(x: number, y: number): Host.Loc?
	for _, loc in ipairs(Objects.find(CONST.TREE.name) or {}) do
		if loc.x == x and loc.y == y then
			return loc
		end
	end
	return nil
end

function Read.pick_tree(me: Host.Tile): Host.Loc?
	local trees = Objects.find(CONST.TREE.name) or {}
	if #trees == 0 then
		return nil
	end
	table.sort(trees, function(a, b)
		return Objects.distance(a, me) < Objects.distance(b, me)
	end)
	local weights = {}
	for i = 1, math.min(#trees, #CONST.TREE_PICKS) do
		weights[i] = CONST.TREE_PICKS[i]
	end
	return trees[Random.weighted_index(weights) or 1]
end

function Game.fail(message: string)
	Log.log(NAME, message)
	S.failures_in_row += 1
	stats.failures += 1
end

function Game.block(reason: string)
	Log.log(NAME, reason)
	S.blocked = reason
	S.finished = true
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

	AntibanTasks.skills = { "Woodcutting" }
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

	Log.log(NAME, `Approval is {Read.percent(snap.approval)}% ({snap.approval}/{CONST.APPROVAL_MAX})`)
	if snap.approval >= CONST.APPROVAL_MAX then
		Log.log(NAME, "Approval is already at 100%")
		S.finished = true
		return
	end

	local woodcutting = Stats.get("Woodcutting")
	if woodcutting == nil or woodcutting.real_level < CONST.MIN_LEVEL then
		Game.block(`Teaks need {CONST.MIN_LEVEL} Woodcutting, you have {woodcutting and woodcutting.real_level or "?"}`)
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
	if S.last_approval and snap.approval > S.last_approval then
		stats.gained += snap.approval - S.last_approval
		S.last_progress_at = time()
	end
	S.last_approval = snap.approval
end

function Loop.report_counters()
	local key = `{snap.approval}/{stats.trees}/{stats.failures}`
	if key == CONST.REPORT.counters_key then
		return
	end
	CONST.REPORT.counters_key = key
	Host.report_counters({
		{ id = "approval", label = "Approval %", value = Read.percent(snap.approval) },
		{ id = "gained", label = "Approval points gained", value = stats.gained },
		{ id = "trees", label = "Trees chopped", value = stats.trees },
		{ id = "failures", label = "Failures", value = stats.failures },
	})
end

function Loop.check_timeouts()
	if snap and snap.approval >= CONST.APPROVAL_MAX then
		Log.log(NAME, "Approval is at 100%, stopping the script")
		S.finished = true
		return
	end
	local t = CONFIG.timeouts
	local idle = time() - S.last_progress_at
	local reason: string? = nil
	if idle >= t.idle_minutes * 60000 then
		reason = `no progress for {t.idle_minutes} minutes`
	elseif S.failures_in_row >= t.max_failures then
		reason = `{S.failures_in_row} failures in a row`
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

	if not Read.near_teaks(snap.me) then
		return if skipped["TRAVEL"] then "WAIT" else "TRAVEL"
	end
	if skipped["CHOP"] then
		return "WAIT"
	end
	plan.tree = Read.pick_tree(snap.me)
	return if plan.tree then "CHOP" else "WAIT"
end

function Handler.travel()
	Log.log(NAME, "Travelling to the teaks on Etceteria")
	local ok, walked = pcall(function()
		return Walker.walk(CONST.TEAK_TILE, { near = 4, plane = 0 })
	end)
	if not ok then
		Game.block(`Can't reach Etceteria: {walked}`)
		return
	end
	if not walked then
		Game.fail("Couldn't walk to the teaks")
		S.skip["TRAVEL"] = true
	end
end

function Handler.chop(tree: Host.Loc)
	if not Objects.approach(tree, CONST.TREE.option) then
		if Read.tree_at(tree.x, tree.y) then
			Game.fail(`Couldn't chop the teak at {tree.x}, {tree.y}`)
		end
		return
	end
	local start = time()
	local approval = Read.approval() or snap.approval
	local gained, reclicks = false, 0
	local last_anim = start
	while true do
		local now = time()
		local current = Read.approval() or approval
		if current > approval then
			approval, gained = current, true
			S.failures_in_row = 0
		end
		if current >= CONST.APPROVAL_MAX then
			return
		end
		if Player.is_animating() then
			last_anim = now
		end
		if Read.tree_at(tree.x, tree.y) == nil then
			stats.trees += 1
			S.failures_in_row = 0
			return
		end
		if not gained and now - last_anim >= CONST.CHOP.STALL_MS then
			Game.fail(`No approval from the teak at {tree.x}, {tree.y}`)
			return
		end
		if now - last_anim >= CONST.CHOP.IDLE_MS then
			if reclicks >= CONST.CHOP.RECLICKS then
				Log.log(NAME, `Stopped chopping the teak at {tree.x}, {tree.y}, moving on`)
				return
			end
			reclicks += 1
			if not Objects.interact(tree, CONST.TREE.option, nil, nil, nil, true) then
				return
			end
			last_anim = time()
		end
		Game.tiny_antiban()
		sleep(CONST.CHOP.POLL_MS)
	end
end

function Handler.wait()
	Game.tiny_antiban()
	sleep(Random.int(400, 900))
end

function Handler.after_unit()
	if not Antiban.do_antiban() then
		S.skip["CHOP"] = true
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
	CHOP = function()
		Handler.chop(assert(plan.tree))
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
	Log.log(NAME, `{NAME} started`)
	Game.setup()
	S.last_progress_at, S.failures_in_row = time(), 0
	Loop.hook_antiban_timeouts()

	while not S.finished do
		if Handoff.finishing() then
			Log.log(NAME, "The queue asked to wrap up")
			break
		end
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
	Loop.wrap_up()
	Log.log(NAME, "Done")
end

Loop.run()
