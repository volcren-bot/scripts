--!strict
local Host = require("@volcren/host")
local game_state = Host.game_state
local sleep = Host.sleep
local time = Host.time
local ChatOptions = require("@volcren/chat_options")
local GameState = require("@volcren/game_state")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local Npcs = require("@volcren/npcs")
local Objects = require("@volcren/objects")
local Player = require("@volcren/player")
local Sailing = require("@volcren/sailing")
local Toplevel = require("@volcren/toplevel")
local Walker = require("@volcren/walker")
local Widgets = require("@volcren/widgets")

local NAME = "The Red Reef"

type Tile = { x: number, y: number }
type Talk = { name: string, at: Tile, pick: { string }? }

local CONST = {
	QUEST_VARBIT = 18335,
	DONE = 42,
	TALK = { IDLE_MS = 6000, CONTINUE_MS = 300, PICK_MS = 600, POLL_MS = 100 },
	WAIT_MS = 6000,
	POLL_MS = 150,
	MAX_FAILURES = 4,
	NEAR = 3,
	NPC = {
		RALEY = { name = "Elder Raley", at = { x = 3186, y = 2405 }, pick = { "Yes." } },
		FINN = { name = "Finn", at = { x = 3197, y = 2401 } },
		KATT = { name = "Elder Katt", at = { x = 3196, y = 2466 } },
		FLOOPA = { name = "Floopa", at = { x = 3194, y = 2490 } },
		RECEPTIONIST = { name = "Receptionist", at = { x = 2792, y = 2522 } },
		PAXTON = { name = "Theodore Paxton", at = { x = 2795, y = 2517 } },
	} :: { [string]: Talk },
	DISPLAYS = { 58491, 58492, 58493, 58494 },
	PORT = {
		CONCH = { plank = { x = 3174, y = 2367 }, sea = { x = 3172, y = 2356 } },
		RED_ROCK = { plank = { x = 2809, y = 2509 } },
	},
	ISLAND = {
		CONCH = { min = { x = 3140, y = 2340 }, max = { x = 3260, y = 2520 } },
		RED_ROCK = { min = { x = 2770, y = 2490 }, max = { x = 2830, y = 2545 } },
	},
	GANGPLANK = "Gangplank",
	BOARD = "Board-previous",
	DISEMBARK = "Disembark",
	DISEMBARK_ANYWAY = "Disembark anyway.",
	INSPECT = "Inspect",
	TALK_TO = "Talk-to",
	PLANK_REACH = 30,
	ARRIVE = 4,
}

local Read, Game, Handler = {}, {}, {}

local S = { finished = false, failures = 0, last_stage = -1 }

function Read.stage(): number?
	return Host.varbit(CONST.QUEST_VARBIT)
end

function Read.here(): Tile?
	if Sailing.is_aboard() then
		local boat = Sailing.boat()
		return if boat then { x = boat.x, y = boat.y } else nil
	end
	local p = game_state().position
	return if p then { x = p.x, y = p.y } else nil
end

function Read.inside(at: Tile?, area: { min: Tile, max: Tile }): boolean
	return at ~= nil and at.x >= area.min.x and at.x <= area.max.x and at.y >= area.min.y and at.y <= area.max.y
end

function Read.on_island(area: { min: Tile, max: Tile }): boolean
	return not Sailing.is_aboard() and Read.inside(Read.here(), area)
end

function Read.npc(name: string): Host.Npc?
	local at = Read.here()
	local best: Host.Npc? = nil
	local best_d = math.huge
	for _, npc in Npcs.find(name) or {} do
		local d = if at then Npcs.distance(npc, at) else 0
		if d < best_d then
			best, best_d = npc, d
		end
	end
	return best
end

function Read.object(what: string | number, option: string, range: number?): Host.Loc?
	local view = if Sailing.is_aboard() then Sailing.MAIN_VIEW else nil
	local at = Read.here()
	local best: Host.Loc? = nil
	local best_d = math.huge
	for _, loc in Objects.find(what) or {} do
		if view == nil or loc.view == view then
			local shown = Host.loc_shown({ loc.id })
			local actions = shown and shown[1] and shown[1].actions or {}
			if table.find(actions, option) then
				local d = if at then Objects.distance(loc, at) else 0
				if d < best_d and d <= (range or math.huge) then
					best, best_d = loc, d
				end
			end
		end
	end
	return best
end

function Game.wait(check: () -> boolean, timeout_ms: number?): boolean
	return Widgets.wait_for(check, timeout_ms or CONST.WAIT_MS, CONST.POLL_MS)
end

function Game.fail(message: string)
	Log.log(NAME, message)
	S.failures += 1
	if S.failures >= CONST.MAX_FAILURES then
		Game.stop(`{S.failures} failures in a row, stopping`)
	end
end

function Game.stop(reason: string)
	Log.log(NAME, reason)
	S.finished = true
end

function Game.close_interfaces()
	if Toplevel.has_interface() then
		Toplevel.escape_clear()
	end
end

function Game.walk(to: Tile, near: number?): boolean
	local ok, walked = pcall(function()
		return Walker.walk(to, { near = near or CONST.NEAR, plane = 0 })
	end)
	if not ok then
		Game.fail(`Can't walk to {to.x}, {to.y}: {walked}`)
		return false
	end
	return walked
end

function Game.dialogue(pick: { string }?): boolean
	local talked = false
	local last = ""
	local active_at = time()
	while time() - active_at < CONST.TALK.IDLE_MS do
		local options = ChatOptions.get()
		if options and #options > 0 then
			local chosen: string? = nil
			for _, want in pick or {} do
				if ChatOptions.contains(want) then
					chosen = want
					break
				end
			end
			if chosen == nil then
				Log.log(NAME, `Dialogue stopped at options: {ChatOptions.to_string(options)}`)
				return talked
			end
			ChatOptions.select(chosen)
			talked = true
			active_at = time()
			sleep(CONST.TALK.PICK_MS)
		elseif ChatOptions.contains_continue() then
			local speech = ChatOptions.speech()
			local line = if speech then `{speech.name}: {speech.text}` else ""
			if line ~= last then
				Log.log(NAME, line)
				last = line
			end
			ChatOptions.continue_chat()
			talked = true
			active_at = time()
			sleep(CONST.TALK.CONTINUE_MS)
		else
			sleep(CONST.TALK.POLL_MS)
		end
	end
	return talked
end

function Game.talk(who: Talk): boolean
	local npc = Read.npc(who.name)
	local at = Read.here()
	if npc == nil or (at and Npcs.distance(npc, at) > 12) then
		if not Game.walk(who.at) then
			return false
		end
		npc = Read.npc(who.name)
	end
	if npc == nil then
		Game.fail(`Can't find {who.name}`)
		return false
	end
	if not Npcs.approach(npc, CONST.TALK_TO) then
		Game.fail(`Couldn't talk to {who.name}`)
		return false
	end
	Game.wait(function(): boolean
		return ChatOptions.contains_continue() or (ChatOptions.get() or {})[1] ~= nil
	end)
	return Game.dialogue(who.pick)
end

function Game.board(): boolean
	if Sailing.is_aboard() then
		return true
	end
	Game.close_interfaces()
	local plank = Read.object(CONST.GANGPLANK, CONST.BOARD, CONST.PLANK_REACH)
	if plank == nil then
		Game.fail("No gangplank to board the boat from")
		return false
	end
	if not Objects.approach(plank, CONST.BOARD) then
		Game.fail("Couldn't click the gangplank")
		return false
	end
	if Game.wait(Sailing.is_aboard, CONST.WAIT_MS * 2) then
		Player.wait_idle(CONST.WAIT_MS)
		return true
	end
	Game.fail("Couldn't board the boat")
	return false
end

function Game.disembark(port: { plank: Tile }): boolean
	if not Sailing.is_aboard() then
		return true
	end
	Game.close_interfaces()
	local plank = Read.object(CONST.GANGPLANK, CONST.DISEMBARK, CONST.PLANK_REACH)
	if plank == nil then
		Sailing.sail_to(port.plank, { arrive = CONST.ARRIVE })
		plank = Read.object(CONST.GANGPLANK, CONST.DISEMBARK, CONST.PLANK_REACH)
	end
	if plank == nil or not Objects.interact(plank, CONST.DISEMBARK, false) then
		Game.fail("Couldn't disembark")
		return false
	end
	Game.wait(function(): boolean
		return not Sailing.is_aboard() or ChatOptions.contains(CONST.DISEMBARK_ANYWAY)
	end)
	if ChatOptions.contains(CONST.DISEMBARK_ANYWAY) then
		ChatOptions.select(CONST.DISEMBARK_ANYWAY)
		Game.wait(function(): boolean
			return not Sailing.is_aboard()
		end)
	end
	if Sailing.is_aboard() then
		Game.fail("Still aboard after disembarking")
		return false
	end
	Player.wait_idle(CONST.WAIT_MS)
	return true
end

function Game.sail(port: { plank: Tile }): boolean
	if not Sailing.is_aboard() and not Game.board() then
		return false
	end
	local ok, why = Sailing.sail_to(port.plank, { arrive = CONST.ARRIVE })
	if not ok then
		Game.fail(`Couldn't sail to {port.plank.x}, {port.plank.y}: {why or "no reason"}`)
		return false
	end
	return Game.disembark(port)
end

function Game.go_conch(): boolean
	if Read.on_island(CONST.ISLAND.CONCH) then
		return true
	end
	return Game.sail(CONST.PORT.CONCH)
end

function Game.go_red_rock(): boolean
	if Read.on_island(CONST.ISLAND.RED_ROCK) then
		return true
	end
	return Game.sail(CONST.PORT.RED_ROCK)
end

function Handler.inspect_displays()
	for _, id in CONST.DISPLAYS do
		local stage = Read.stage()
		if stage ~= 14 then
			return
		end
		local display = Read.object(id, CONST.INSPECT)
		if display == nil or not Objects.approach(display, CONST.INSPECT) then
			Game.fail(`Couldn't inspect display {id}`)
			return
		end
		Game.wait(function(): boolean
			return ChatOptions.contains_continue()
		end)
		Game.dialogue()
	end
end

function Handler.step(stage: number)
	if stage == 0 or stage == 2 then
		if Game.go_conch() then
			Game.talk(CONST.NPC.RALEY)
		end
	elseif stage == 4 then
		if Game.go_conch() then
			Game.talk(CONST.NPC.FINN)
		end
	elseif stage == 6 then
		if Game.go_conch() then
			Game.talk(CONST.NPC.KATT)
		end
	elseif stage == 8 then
		if Game.go_conch() then
			Game.talk(CONST.NPC.FLOOPA)
		end
	elseif stage == 10 or stage == 12 then
		if Game.go_red_rock() then
			Game.talk(CONST.NPC.RECEPTIONIST)
		end
	elseif stage == 14 then
		if Game.go_red_rock() then
			Handler.inspect_displays()
		end
	elseif stage == 16 then
		if Game.go_red_rock() then
			Game.talk(CONST.NPC.PAXTON)
		end
	else
		Game.stop(`Stage {stage} isn't scripted yet`)
	end
end

local function main()
	Log.log(NAME, "Starting")
	while not S.finished do
		local s = game_state()
		if s.game_state ~= GameState.LOGGED_IN or s.position == nil then
			if s.game_state == GameState.LOGIN_SCREEN then
				Login.sign_in()
			end
			sleep(500)
			continue
		end
		local stage = Read.stage()
		if stage == nil then
			sleep(300)
			continue
		end
		if stage >= CONST.DONE then
			Game.stop("The Red Reef is complete")
			break
		end
		if stage ~= S.last_stage then
			Log.log(NAME, `Quest stage {stage}`)
			S.last_stage = stage
			S.failures = 0
		end
		Handler.step(stage)
		sleep(300)
	end
end

main()
