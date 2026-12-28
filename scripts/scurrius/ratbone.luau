--!strict
local Anvil = require("@volcren/anvil")
local Bankmain = require("@volcren/bankmain")
local Chat = require("@volcren/chat")
local ChatOptions = require("@volcren/chat_options")
local Host = require("@volcren/host")
local Inventory = require("@volcren/inventory")
local Log = require("@volcren/log")
local Make = require("@volcren/make")
local Npcs = require("@volcren/npcs")
local Objects = require("@volcren/objects")
local Quests = require("@volcren/quests")
local Random = require("@volcren/random")
local Recharge = require("@volcren/recharge")
local Shopmain = require("@volcren/shopmain")
local Stats = require("@volcren/stats")
local Varps = require("@volcren/varps")
local Walker = require("@volcren/walker")
local WorldSwitcher = require("@volcren/worldswitcher")
local Wornitems = require("@volcren/wornitems")

local NAME = "Scurrius"

type Place = { x: number, y: number, plane: number }

type Shop = {
	keeper: string,
	where: string,
	tile: Place,
	downstairs: Place?,
	refuses: () -> string?,
}

type Need = { id: number, name: string, quantity: number, budget: number, shop: Shop }

export type Kind = {
	weapon: number,
	name: string,
	word: string,
	skill: string,
	tool: number,
	tool_name: string,
	anvil: boolean,
	swing: number?,
	base: number,
	fuel: number?,
	needs: { Need },
}

local QUEST_POINTS_VARP = 101
local GUILD_QUEST_POINTS = 32

local SCAVVO: Shop = {
	keeper = "Scavvo",
	where = "in the Champions' Guild",
	tile = { x = 3192, y = 3352, plane = 1 },
	downstairs = { x = 3190, y = 3358, plane = 0 },
	refuses = function(): string?
		local enough = (Varps.get(QUEST_POINTS_VARP) or 0) >= GUILD_QUEST_POINTS
		return if enough then nil else `the Champions' Guild needs {GUILD_QUEST_POINTS} quest points`
	end,
}

local SIAN: Shop = {
	keeper = "Sian",
	where = "in Prifddinas",
	tile = { x = 3306, y = 6075, plane = 0 },
	refuses = function(): string?
		return if Quests.is_complete("Song of the Elves") then nil else "Prifddinas needs Song of the Elves"
	end,
}

local ZAFF: Shop = {
	keeper = "Zaff",
	where = "in Varrock",
	tile = { x = 3203, y = 3434, plane = 0 },
	refuses = function(): string?
		local begun = Quests.state("What Lies Below") ~= "not_started"
		return if begun then nil else "Zaff only sells it after most of What Lies Below"
	end,
}

local AUBURY: Shop = {
	keeper = "Aubury",
	where = "in Varrock",
	tile = { x = 3253, y = 3402, plane = 0 },
	refuses = function(): string?
		return nil
	end,
}

local Ratbone = {}

Ratbone.SPINE = 28798
Ratbone.NOTHING = "Nothing"
Ratbone.MISSING = "Every missing one"

local KINDS: { [string]: Kind } = {
	melee = {
		weapon = 28792,
		name = "Bone mace",
		word = "mace",
		skill = "Smithing",
		tool = 2347,
		tool_name = "hammer",
		anvil = true,
		swing = 2062,
		base = 1432,
		needs = { { id = 1432, name = "rune mace", quantity = 1, budget = 16000, shop = SCAVVO } },
	},
	ranged = {
		weapon = 28794,
		name = "Bone shortbow",
		word = "bow",
		skill = "Fletching",
		tool = 946,
		tool_name = "knife",
		anvil = false,
		base = 857,
		needs = { { id = 857, name = "yew shortbow", quantity = 1, budget = 1000, shop = SIAN } },
	},
	magic = {
		weapon = 28796,
		name = "Bone staff",
		word = "staff",
		skill = "Crafting",
		tool = 1755,
		tool_name = "chisel",
		anvil = false,
		base = 1391,
		fuel = 562,
		needs = {
			{ id = 1391, name = "battlestaff", quantity = 1, budget = 8000, shop = ZAFF },
			{ id = 562, name = "chaos runes", quantity = 1000, budget = 115000, shop = AUBURY },
		},
	},
}

local ORDER = { "melee", "ranged", "magic" }
local ARROWS = { "bronze", "iron", "steel", "black", "mithril", "adamant", "rune", "amethyst" }
local LOW_CHARGES = 1000
local FULL_CHARGES = 2500
local COINS = 995
local LEVEL = 35
local ALDO = "Historian Aldo"
local ALDO_TILE = { x = 3276, y = 9871, plane = 0 }
local ALDO_FEE = 50000
local ALDO_ASK = "Can you make a bone weapon for me please?"
local ANVIL_TILE = { x = 3188, y = 3426, plane = 0 }
local SHOP_WORLDS = 8
local MAKE_MS = 9000
local TALK_MS = 45000
local POLL_MS = 100

function Ratbone.kind(style: string?): Kind?
	return if style then KINDS[style] else nil
end

local function banked(id: number): number
	for _, item in ipairs(Bankmain.items() or {}) do
		if item.id == id then
			return item.quantity or 0
		end
	end
	return 0
end

local function held(id: number): number
	return Inventory.count_ex(id) or 0
end

function Ratbone.owns(kind: Kind): boolean
	return Wornitems.is_wearing(kind.weapon) or held(kind.weapon) > 0 or banked(kind.weapon) > 0
end

function Ratbone.missing(choice: string): { Kind }
	local missing: { Kind } = {}
	for _, style in ipairs(ORDER) do
		local kind = KINDS[style]
		if (choice == Ratbone.MISSING or choice == kind.name) and not Ratbone.owns(kind) then
			table.insert(missing, kind)
		end
	end
	return missing
end

function Ratbone.fires(ammo: string): boolean
	local metal = string.match(string.lower(ammo), "^(%a+) arrow")
	return metal ~= nil and table.find(ARROWS, metal) ~= nil
end

function Ratbone.has_spine(): boolean
	return held(Ratbone.SPINE) > 0 or banked(Ratbone.SPINE) > 0
end

local function wait_for(done: () -> boolean, timeout_ms: number): boolean
	local deadline = Host.time() + timeout_ms
	repeat
		if done() then
			return true
		end
		Host.sleep(POLL_MS)
	until Host.time() >= deadline
	return false
end

local function empty_bag(): boolean
	Bankmain.deposit_inventory()
	return wait_for(function(): boolean
		return Inventory.free_slots() == Inventory.SIZE
	end, 2400)
end

local function take(id: number, quantity: number): boolean
	local before = held(id)
	if before >= quantity then
		return true
	end
	return Bankmain.withdraw(id, quantity - before, false)
		and wait_for(function(): boolean
			return held(id) >= quantity
		end, 2400)
end

local function hop(): boolean
	local cooldown = WorldSwitcher.cooldown()
	if cooldown > 0 then
		Host.sleep(cooldown)
	end
	if not WorldSwitcher.open(true) then
		return false
	end
	local current = WorldSwitcher.current()
	local worlds: { number } = {}
	for _, row in ipairs(WorldSwitcher.rows(true) or {}) do
		if row.available and row.members and row.world ~= current and not WorldSwitcher.is_blocked(row.world) then
			table.insert(worlds, row.world)
		end
	end
	return #worlds > 0 and WorldSwitcher.switch(worlds[Random.int(1, #worlds)])
end

local function go(tile: { x: number, y: number, plane: number }, near: number): boolean
	local ok, reached = pcall(function(): boolean
		return Walker.walk({ x = tile.x, y = tile.y }, { near = near, plane = tile.plane })
	end)
	return ok and reached == true
end

local function buy(need: Need): (boolean, string?)
	local shop = need.shop
	Log.log(NAME, `Buying {need.quantity - held(need.id)} x {need.name} from {shop.keeper} {shop.where}`)
	if not ((shop.downstairs == nil or go(shop.downstairs, 2)) and go(shop.tile, 3)) then
		return false, `couldn't get to {shop.keeper}`
	end
	for world = 1, SHOP_WORLDS do
		local keeper = Npcs.nearest(shop.keeper, shop.tile)
		if keeper ~= nil and Shopmain.open(keeper) then
			local sold = Shopmain.sells(need.id)
			if sold then
				Shopmain.buy(need.id, need.quantity - held(need.id))
			end
			Shopmain.close()
			if held(need.id) >= need.quantity then
				return true, nil
			elseif not sold then
				return false, `{shop.keeper} doesn't sell this account a {need.name}`
			end
			Log.log(NAME, `{shop.keeper} ran out of {need.name}, trying another world`)
		end
		if world < SHOP_WORLDS and not hop() then
			return false, "couldn't switch worlds for the shop"
		end
		Random.sleep(1500, 3000)
	end
	return false, `couldn't buy enough {need.name} on {SHOP_WORLDS} worlds`
end

local function answer_prompts(kind: Kind, asked: { [string]: boolean })
	local options = ChatOptions.get()
	if options and #options > 0 then
		for _, text in ipairs({ ALDO_ASK, kind.name, kind.word, "Yes" }) do
			if not asked[text] and ChatOptions.contains(text) then
				asked[text] = true
				ChatOptions.select(text)
				return
			end
		end
	elseif ChatOptions.contains_continue() then
		ChatOptions.continue_chat()
	elseif Make.is_open() then
		Make.make(kind.name)
	end
end

local function make_it(kind: Kind): (boolean, string?)
	Log.log(NAME, `Making a {kind.name}`)
	local started = false
	if kind.anvil then
		if not go(ANVIL_TILE, 2) then
			return false, "couldn't get to an anvil"
		end
		local anvil = Anvil.nearest()
		started = anvil ~= nil and Inventory.select(Ratbone.SPINE) and Objects.interact(anvil, "Use")
	else
		started = Inventory.combine(Ratbone.SPINE, kind.base)
	end
	if not started then
		return false, `couldn't start making the {kind.name}`
	end
	local asked: { [string]: boolean } = {}
	local made = wait_for(function(): boolean
		if held(kind.weapon) > 0 then
			return true
		end
		answer_prompts(kind, asked)
		return false
	end, MAKE_MS)
	return made, if made then nil else `the {kind.name} wasn't made`
end

local function pay_aldo(kind: Kind): (boolean, string?)
	Log.log(NAME, `Paying {ALDO} to make a {kind.name}`)
	if not go(ALDO_TILE, 3) then
		return false, `couldn't get to {ALDO}`
	end
	local aldo = Npcs.nearest(ALDO, ALDO_TILE)
	if aldo == nil or not Npcs.approach(aldo, "Talk-to") then
		return false, `couldn't talk to {ALDO}`
	end
	local asked: { [string]: boolean } = {}
	local made = wait_for(function(): boolean
		if held(kind.weapon) > 0 then
			return true
		end
		answer_prompts(kind, asked)
		return false
	end, TALK_MS)
	return made, if made then nil else `{ALDO} didn't make the {kind.name}`
end

function Ratbone.build(kind: Kind): (boolean, string?)
	local short: { [number]: number } = {}
	local coins = 0
	for _, need in ipairs(kind.needs) do
		local missing = math.max(0, need.quantity - banked(need.id) - held(need.id))
		short[need.id] = missing
		if missing > 0 then
			local why = need.shop.refuses()
			if why then
				return false, `the bank is short of {need.name} and {why}`
			end
			coins += math.ceil(need.budget * missing / need.quantity)
		end
	end
	local ourselves = (Stats.level(kind.skill) or 1) >= LEVEL and banked(kind.tool) + held(kind.tool) > 0
	coins += if ourselves then 0 else ALDO_FEE
	if banked(COINS) + held(COINS) < coins then
		return false, `it costs about {coins} coins`
	end
	if not empty_bag() then
		return false, "couldn't empty the inventory"
	end
	local packed = take(Ratbone.SPINE, 1)
		and (not ourselves or take(kind.tool, 1))
		and (coins == 0 or take(COINS, coins))
	for _, need in ipairs(kind.needs) do
		local have = need.quantity - short[need.id]
		packed = packed and (have == 0 or take(need.id, have))
	end
	Bankmain.close()
	if not packed then
		return false, `couldn't withdraw what the {kind.name} needs`
	end
	for _, need in ipairs(kind.needs) do
		if held(need.id) < need.quantity then
			local bought, why = buy(need)
			if not bought then
				return false, why
			end
		end
	end
	if ourselves then
		return make_it(kind)
	end
	return pay_aldo(kind)
end

local function kind_of(weapon: number): Kind?
	for _, kind in pairs(KINDS) do
		if kind.weapon == weapon then
			return kind
		end
	end
	return nil
end

function Ratbone.swing(weapon: number): number?
	local kind = kind_of(weapon)
	return if kind then kind.swing else nil
end

function Ratbone.charges(weapon: number): number?
	local kind = kind_of(weapon)
	if kind == nil or kind.fuel == nil or not Bankmain.close() then
		return nil
	end
	return (Recharge.charges(Wornitems.WEAPON, true))
end

function Ratbone.is_low(charges: number?): boolean
	return charges ~= nil and charges < LOW_CHARGES
end

local function load_fuel(weapon: number, fuel: number, amount: number): boolean
	if not Inventory.combine(fuel, weapon) then
		return false
	end
	local answered = false
	return wait_for(function(): boolean
		if held(fuel) == 0 then
			return true
		end
		if not answered and Chat.find_query(Recharge.QUERY) then
			answered = Chat.answer_query(Recharge.QUERY, tostring(amount), Recharge.QUERY_TIMEOUT_MS)
		elseif ChatOptions.contains("Yes") then
			ChatOptions.select("Yes")
		elseif ChatOptions.contains_continue() then
			ChatOptions.continue_chat()
		end
		return false
	end, MAKE_MS)
end

function Ratbone.recharge(weapon: number, charges: number): string?
	local kind = kind_of(weapon)
	local fuel = if kind then kind.fuel else nil
	if kind == nil or fuel == nil then
		return nil
	end
	if not Bankmain.open() then
		return "couldn't open a bank"
	end
	local amount = math.min(FULL_CHARGES - charges, banked(fuel) + held(fuel))
	if amount <= 0 then
		return if charges > 0 then nil else `the {kind.name} has no charges and the bank has no chaos runes`
	end
	Log.log(NAME, `Charging the {kind.name}: {charges} charges left, adding {amount}`)
	if not empty_bag() or not take(fuel, amount) or not Bankmain.close() then
		return "couldn't take the chaos runes out"
	end
	local off = Wornitems.remove(Wornitems.WEAPON)
		and wait_for(function(): boolean
			return held(weapon) > 0
		end, 2400)
	local loaded = off and load_fuel(weapon, fuel, amount)
	Wornitems.wear(weapon)
	return if loaded then nil else `the {kind.name} didn't take the chaos runes`
end

function Ratbone.worn(): number?
	for _, kind in pairs(KINDS) do
		if Wornitems.is_wearing(kind.weapon) then
			return kind.weapon
		end
	end
	return nil
end

return table.freeze(Ratbone)
