--!strict
local Host = require("@volcren/host")
local game_state = Host.game_state
local sleep = Host.sleep
local time = Host.time
local varbit = Host.varbit
local widget = Host.widget
local widget_children = Host.widget_children
type ClientState = Host.ClientState
type Widget = Host.Widget
local Antiban = require("@volcren/antiban")
local AntibanTasks = require("@volcren/antiban_tasks")
local Biometrics = require("@volcren/biometrics")
local ChatOptions = require("@volcren/chat_options")
local GameState = require("@volcren/game_state")
local Handoff = require("@volcren/handoff")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local Minigames = require("@volcren/minigames")
local Mouse = require("@volcren/mouse")
local Objects = require("@volcren/objects")
local Players = require("@volcren/players")
local Random = require("@volcren/random")
local Toplevel = require("@volcren/toplevel")
local Walker = require("@volcren/walker")
local Widgets = require("@volcren/widgets")
local WorldSwitcher = require("@volcren/worldswitcher")

local Grouping = Minigames.Grouping

local NAME = "Arena Points"

local CONST = {
	VARBIT = {
		GROUP = 13989,
		POINTS = 13991,
		FIGHT_WORLD = 14013,
		READY = 14014,
		FIGHT_TIME = 14016,
		IN_ARENA = 14017,
	},
	SIGNED_UP = 3,
	BUTTON = {
		ARENA = { group = 76, child = 2 },
		LEFT = { group = 762, child = 12 },
		RIGHT = { group = 762, child = 13 },
		READY = { group = 758, child = 3 },
		APPEARANCE = { group = 679, child = 74 },
	},
	DUELS = "Official 1v1 Duels group",
	STAGING_STEPS = "Staging area steps",
	STAGING_CHEST = "Staging area supplies",
	WAY_OUT = {
		INSIDE = { name = "Gateway", option = "Leave" },
		OUTSIDE = { name = "Portal", option = "Exit" },
	},
	OUTSIDE_GATE = 2,
	EXIT_WORDS = { "exit", "yes", "leave", "forfeit" },
	STAY_WORDS = { "^no", "stay", "don't", "cancel" },
	HOSPITAL = { x = 3364, y = 3274, plane = 0 },
	ARENA_WORLDS = { [558] = true, [570] = true, [578] = true } :: { [number]: boolean },
	HOME_WORLDS = { 303, 304, 305, 306, 307 },
	STARTING_TIME = 2,
	COUNTDOWN_MS = 45000,
	EXIT_MS = 10000,
	NEXT_BOX_MS = 3000,
	UNDER_ATTACK_MS = 5000,
	LINGER_MS = { 4000, 9000 },
	STAY_MS = 6 * 60000,
	POINTS_MS = 4000,
	OPEN_MS = 8000,
	EMPTY_ROUNDS = 2,
	REPORT = { counters_key = "" },
}

local Read, Game, Loop, Handler = {}, {}, {}, {}

local CONFIG = {
	goal = 200,
	timeouts = { idle_minutes = 15, max_failures = 12 },
}

local stats = { rounds = 0, wins = 0, points = 0 }

type RunState = {
	finished: boolean,
	blocked: string?,
	antiban_began_at: number,
	last_progress_at: number,
	failures_in_row: number,
	home_world: number?,
	round_points: number?,
	entered_at: number?,
	fight_began_at: number?,
	attacked_at: number?,
	hit_cycle: number,
	linger_ms: number,
	empty_rounds: number,
	stay: boolean,
}

local S: RunState = {
	finished = false,
	blocked = nil,
	antiban_began_at = 0,
	last_progress_at = 0,
	failures_in_row = 0,
	home_world = nil,
	round_points = nil,
	entered_at = nil,
	fight_began_at = nil,
	attacked_at = nil,
	hit_cycle = -1,
	linger_ms = 0,
	empty_rounds = 0,
	stay = false,
}

type State = "LOADING" | "LOGIN" | "APPEARANCE" | "FIGHT" | "STAGING" | "INVITED" | "WAITING" | "SCORE" | "SIGN_UP"

type Button = { group: number, child: number }

function Game.apply_settings(values: { [string]: any })
	CONFIG.goal = values.goal or CONFIG.goal
end

function Game.poll_settings()
	local values = Host.form_update()
	if values then
		Game.apply_settings(values)
		Log.log(NAME, "Settings updated")
	end
end

function Read.bit(id: number): number
	return (varbit(id)) or 0
end

function Read.points(): number
	return Read.bit(CONST.VARBIT.POINTS)
end

function Read.scene_loading(s: ClientState): boolean
	return s.game_state == GameState.LOADING or s.game_state == GameState.HOPPING or s.game_state == GameState.LOGGED_IN
end

function Read.button(button: Button): Widget?
	local w = widget(button.group, button.child)
	return if w and not w.hidden and w.width > 0 then w else nil
end

function Read.label(button: Button): string
	local w = Read.button(button)
	if w == nil then
		return ""
	end
	local text = w.text or ""
	for _, child in ipairs(widget_children(button.group, button.child) or {}) do
		text ..= child.text or ""
	end
	return text
end

function Read.says(button: Button, text: string): boolean
	return string.find(Read.label(button), text, 1, true) ~= nil
end

function Read.near(name: string): Host.Loc?
	local me = Walker.position()
	return if me then Objects.nearest(name, me) else nil
end

function Read.new_hit(me: Host.PlayerInfo): boolean
	local latest = S.hit_cycle
	for _, hit in ipairs((Host.player_hitsplats({ me.index }) or {})[me.index] or {}) do
		latest = math.max(latest, hit.cycle)
	end
	local new = latest > S.hit_cycle
	S.hit_cycle = latest
	return new
end

function Read.under_attack(): boolean
	local me = Players.me()
	if me == nil then
		return false
	end
	local attacked = Read.new_hit(me)
	for _, other in ipairs(Players.find() or {}) do
		if other.index ~= me.index and other.interacting_player == me.index and other.animation ~= -1 then
			attacked = true
		end
	end
	if attacked then
		S.attacked_at = time()
	end
	return S.attacked_at ~= nil and time() - (S.attacked_at :: number) < CONST.UNDER_ATTACK_MS
end

function Read.in_staging(): boolean
	return Host.in_instance() == true and Read.near(CONST.STAGING_CHEST) ~= nil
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

	AntibanTasks.apply_zoom_range()
	AntibanTasks.apply_pitch_range()
	Antiban.add_task(AntibanTasks.handle_randoms, 30 * SECOND, 0.33)
	Antiban.add_task(AntibanTasks.adjust_camera, 3 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_camera_task, 7 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_mouse_task, 8 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_chat_task, 120 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.lose_focus, 10 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.adjust_minimap_zoom, 13 * MINUTE, 0.33)

	Antiban.add_async_task(AntibanTasks.tiny_camera_rotation, 25 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.tiny_pitch_change, 45 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.tiny_zoom_change, 60 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.small_camera_rotation, 70 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.small_random_mouse, 40 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.hover_random_npc, 90 * SECOND, 0.4, "game")
	Antiban.add_async_task(AntibanTasks.hover_random_player, 120 * SECOND, 0.4, "game")

	Antiban.sync_config()
	Log.log(NAME, "Antiban set up")
end

function Game.press(button: Button): boolean
	local w = Read.button(button)
	if w == nil then
		return false
	end
	Mouse.click(w)
	return true
end

function Game.failed(why: string)
	S.failures_in_row += 1
	Log.log(NAME, why)
	Random.sleep(600, 1400)
end

function Game.show_panel(): boolean
	if Grouping.arena_open() then
		return true
	end
	if not Grouping.open() or not Game.press(CONST.BUTTON.ARENA) then
		return false
	end
	return Widgets.wait_within(Grouping.arena_open, CONST.OPEN_MS, 100)
end

function Game.sign_up(): (boolean, string?)
	if not Game.show_panel() then
		return false, "the arena panel didn't open"
	end
	local LEFT, RIGHT = CONST.BUTTON.LEFT, CONST.BUTTON.RIGHT
	local function listed(): boolean
		return Read.says(LEFT, "Sign up")
	end
	if not listed() then
		if not ChatOptions.contains(CONST.DUELS) then
			if not Read.says(RIGHT, "Find") or not Game.press(RIGHT) then
				return false, "the panel has no Find button"
			end
			if not ChatOptions.wait_option(CONST.DUELS, nil, CONST.OPEN_MS) then
				return false, "the list of groups didn't open"
			end
			Random.sleep(300, 800)
		end
		if not ChatOptions.select(CONST.DUELS) and not listed() then
			return false, "the duels group couldn't be picked"
		end
		if not Widgets.wait_within(listed, CONST.OPEN_MS, 100) then
			return false, "the duels group didn't load"
		end
		Random.sleep(300, 800)
	end
	if not Game.press(LEFT) then
		return false, "the sign up button is gone"
	end
	local signed = Widgets.wait_within(function(): boolean
		return Read.bit(CONST.VARBIT.GROUP) == CONST.SIGNED_UP
	end, CONST.OPEN_MS, 100)
	return signed, if signed then nil else "the sign up didn't go through"
end

function Read.mentions(text: string, words: { string }): boolean
	for _, word in words do
		if string.find(string.lower(text), word) then
			return true
		end
	end
	return false
end

function Read.box_open(): boolean
	return #(ChatOptions.get() or {}) > 0 or ChatOptions.contains_continue()
end

function Game.exit_option(): string?
	for _, option in ipairs(ChatOptions.get() or {}) do
		if Read.mentions(option.text, CONST.EXIT_WORDS) and not Read.mentions(option.text, CONST.STAY_WORDS) then
			return option.text
		end
	end
	return nil
end

function Game.confirm_exit(moved: () -> boolean)
	local deadline = time() + CONST.EXIT_MS
	while time() < deadline and not moved() do
		if
			not Widgets.wait_within(function(): boolean
				return moved() or Read.box_open()
			end, CONST.NEXT_BOX_MS, 50) or moved()
		then
			break
		end
		local text = string.gsub(ChatOptions.to_string() or "", "\n", " / ")
		Log.log(NAME, `Exit box: {ChatOptions.title() or "no title"}: {text}`)
		Random.sleep(150, 400)
		if ChatOptions.contains_continue() then
			ChatOptions.continue_chat()
		else
			local option = Game.exit_option()
			if option == nil then
				Log.log(NAME, "None of these options leaves the duel")
				return
			end
			Log.log(NAME, `Picking "{option}"`)
			ChatOptions.select(option)
		end
	end
	if moved() then
		Log.log(NAME, "Out of the arena")
	end
end

function Game.leave_group()
	if Read.bit(CONST.VARBIT.GROUP) ~= CONST.SIGNED_UP then
		return
	end
	if Game.show_panel() and Read.says(CONST.BUTTON.RIGHT, "Leave") and Game.press(CONST.BUTTON.RIGHT) then
		Widgets.wait_within(function(): boolean
			return Read.bit(CONST.VARBIT.GROUP) ~= CONST.SIGNED_UP
		end, CONST.OPEN_MS, 100)
	end
end

function Game.go_home()
	local world = WorldSwitcher.current()
	if world == nil or not CONST.ARENA_WORLDS[world] then
		return
	end
	local home = S.home_world
	Log.log(NAME, "Leaving the arena world")
	local left = if home then WorldSwitcher.switch(home) else WorldSwitcher.random(CONST.HOME_WORLDS)
	if not left then
		S.blocked = "couldn't hop off the arena world"
	end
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
end

function Loop.report_counters()
	local key = `{stats.rounds}/{stats.wins}/{stats.points}`
	if key == CONST.REPORT.counters_key then
		return
	end
	CONST.REPORT.counters_key = key
	Host.report_counters({
		{ id = "points", label = "Points", value = stats.points },
		{ id = "rounds", label = "Duels", value = stats.rounds },
		{ id = "wins", label = "Wins", value = stats.wins, percent_of = "rounds" },
	})
end

function Loop.check_timeouts()
	local t = CONFIG.timeouts
	local reason: string? = nil
	if time() - S.last_progress_at >= t.idle_minutes * 60000 then
		reason = `no duel finished for {t.idle_minutes} minutes`
	elseif S.failures_in_row >= t.max_failures then
		reason = `{S.failures_in_row} failures in a row`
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

function Loop.get_state(): State
	local s = game_state()
	if not (s.game_state == GameState.LOGGED_IN and s.position ~= nil) then
		return if Read.scene_loading(s) then "LOADING" else "LOGIN"
	end
	Loop.report_counters()
	if Read.button(CONST.BUTTON.APPEARANCE) then
		return "APPEARANCE"
	elseif Read.bit(CONST.VARBIT.IN_ARENA) ~= 0 then
		return "FIGHT"
	elseif Read.in_staging() then
		return "STAGING"
	elseif S.round_points then
		return "SCORE"
	elseif Read.bit(CONST.VARBIT.FIGHT_WORLD) ~= 0 then
		return "INVITED"
	elseif Read.bit(CONST.VARBIT.GROUP) == CONST.SIGNED_UP then
		return "WAITING"
	end
	return "SIGN_UP"
end

Handler.states = {
	LOADING = function()
		sleep(100)
	end,
	LOGIN = function()
		Game.sign_in()
	end,
	APPEARANCE = function()
		Log.log(NAME, "Accepting the arena character's appearance")
		Random.sleep(500, 1500)
		Game.press(CONST.BUTTON.APPEARANCE)
		Random.sleep(1200, 2000)
	end,
	SIGN_UP = function()
		if Read.points() >= CONFIG.goal then
			Log.log(NAME, `Reached {Read.points()} points`)
			S.finished = true
			return
		end
		if Antiban.do_antiban() then
			return
		end
		local signed, why = Game.sign_up()
		if signed then
			S.failures_in_row = 0
			Log.log(NAME, "Signed up for a duel")
		else
			Game.failed(`Couldn't sign up: {why}`)
		end
	end,
	WAITING = function()
		sleep(300)
	end,
	INVITED = function()
		local world = Read.bit(CONST.VARBIT.FIGHT_WORLD)
		local current = WorldSwitcher.current()
		if current ~= world then
			if current and not CONST.ARENA_WORLDS[current] then
				S.home_world = current
			end
			Log.log(NAME, `Duel found on world {world}`)
			if not WorldSwitcher.switch(world) then
				Game.failed(`Couldn't hop to world {world}`)
			end
			return
		end
		local steps = Read.near(CONST.STAGING_STEPS)
		if steps == nil then
			if not Walker.walk(CONST.HOSPITAL, { near = 4 }) then
				Game.failed("Couldn't reach the arena hospital")
			end
			return
		end
		Log.log(NAME, "Going up to the staging area")
		if not Objects.approach(steps, "Climb-up") or not Widgets.wait_within(Read.in_staging, 8000, 100) then
			Game.failed("The staging area didn't load")
		end
	end,
	STAGING = function()
		if S.round_points == nil then
			S.round_points, S.fight_began_at = Read.points(), nil
		end
		if Read.bit(CONST.VARBIT.READY) ~= 0 then
			sleep(300)
			return
		end
		local ready = Read.button(CONST.BUTTON.READY)
		if ready == nil then
			local chest = Read.near(CONST.STAGING_CHEST)
			if chest == nil or not Objects.approach(chest, "Use") then
				Random.sleep(600, 1200)
				return
			end
			Widgets.wait_within(function(): boolean
				return Read.button(CONST.BUTTON.READY) ~= nil
			end, 8000, 100)
			Random.sleep(300, 900)
			return
		end
		for _, child in ipairs(widget_children(CONST.BUTTON.READY.group, CONST.BUTTON.READY.child) or {}) do
			if child.action == "Set" and not child.hidden then
				Mouse.click(child)
				Log.log(NAME, "Ready for the duel")
				break
			end
		end
		Widgets.wait_within(function(): boolean
			return Read.bit(CONST.VARBIT.READY) ~= 0
		end, 2500, 100)
	end,
	FIGHT = function()
		S.round_points = S.round_points or Read.points()
		local place = Read.bit(CONST.VARBIT.IN_ARENA)
		local outside = place == CONST.OUTSIDE_GATE
		local left = if outside then 0 else Read.bit(CONST.VARBIT.FIGHT_TIME)
		S.entered_at = S.entered_at or time()
		local counting_down = S.fight_began_at == nil
			and left <= CONST.STARTING_TIME
			and time() - (S.entered_at :: number) < CONST.COUNTDOWN_MS
		if counting_down and not outside then
			sleep(200)
			return
		end
		if left > 0 then
			if S.fight_began_at == nil then
				S.fight_began_at, S.attacked_at = time(), nil
				S.linger_ms = if S.stay then CONST.STAY_MS else Random.int(CONST.LINGER_MS[1], CONST.LINGER_MS[2])
				Log.log(NAME, "The duel has begun")
			end
			if Read.under_attack() or time() - (S.fight_began_at :: number) < S.linger_ms then
				sleep(100)
				return
			end
			Log.log(NAME, "Conceding the duel")
		end
		local way = if outside then CONST.WAY_OUT.OUTSIDE else CONST.WAY_OUT.INSIDE
		local exit = Read.near(way.name)
		if not Read.box_open() and (exit == nil or not Objects.approach(exit, way.option)) then
			Random.sleep(400, 900)
			return
		end
		Game.confirm_exit(function(): boolean
			return Read.bit(CONST.VARBIT.IN_ARENA) ~= place
		end)
	end,
	SCORE = function()
		local before = S.round_points or 0
		Widgets.wait_within(function(): boolean
			return Read.points() > before
		end, CONST.POINTS_MS, 100)
		local gained = Read.points() - before
		S.round_points, S.entered_at = nil, nil
		if S.fight_began_at == nil and gained == 0 then
			Log.log(NAME, "The duel was called off")
			return
		end
		S.fight_began_at = nil
		S.last_progress_at, S.failures_in_row = time(), 0
		stats.rounds += 1
		stats.points += gained
		if gained >= 16 then
			stats.wins += 1
		end
		Log.log(NAME, `Duel {stats.rounds}: {gained} points, {Read.points()} of {CONFIG.goal}`)
		S.empty_rounds = if gained == 0 then S.empty_rounds + 1 else 0
		if S.empty_rounds >= CONST.EMPTY_ROUNDS then
			if S.stay then
				S.blocked, S.finished = "duels stopped paying points", true
			else
				Log.log(NAME, "Conceding pays nothing: staying in until the opponent wins")
				S.stay, S.empty_rounds = true, 0
			end
		end
	end,
} :: { [State]: () -> () }

function Loop.idle(state: State): boolean
	return state == "SIGN_UP" or state == "WAITING"
end

function Loop.wrap_up()
	Game.leave_group()
	Game.go_home()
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
		if Loop.idle(state) then
			if Handoff.finishing() then
				Log.log(NAME, "The queue asked to wrap up")
				break
			end
			Loop.check_timeouts()
			if S.finished then
				break
			end
			if Toplevel.has_interface() and not ChatOptions.contains(CONST.DUELS) then
				Toplevel.escape_clear()
			end
		end
		Handler.states[state]()
		if state == "WAITING" then
			Antiban.do_async_tasks("game")
		end
		sleep(Random.int(60, 140))
	end
	Loop.wrap_up()
	Log.log(NAME, "Done")
end

Loop.run()
