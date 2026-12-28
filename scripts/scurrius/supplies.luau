--!strict
local Consumables = require("@volcren/consumables")
local EquipmentLayout = require("@volcren/equipment_layout")
local Host = require("@volcren/host")
local InventoryLayout = require("@volcren/inventory_layout")
local Item = require("@volcren/item")
local Wornitems = require("@volcren/wornitems")

type Gear = EquipmentLayout.Layout
type Bag = InventoryLayout.Layout
type Need = { ids: { number }, name: string, stackable: boolean, charges: number? }

export type Wants = {
	gear: Gear,
	special: Gear?,
	bag: Bag,
	restore: string,
	casts: { house: boolean, varrock: boolean },
}

export type Plan = {
	bag: Bag,
	swapped: { string },
	left_out: { string },
	special_room: number,
}

local Supplies = {}

Supplies.NONE = "None"
Supplies.FEROX = "Ferox"
Supplies.HOUSE = "House"

Supplies.DUELING = { 2566, 2564, 2562, 2560, 2558, 2556, 2554, 2552 }
Supplies.HOUSE_TABLET = 8013
Supplies.VARROCK_TABLET = 8007

local STACK = { min = 10, max = 200 }
local KEEP_STACK = 10
local MOST_CHARGES = 8

local RUNE = { FIRE = 554, WATER = 555, AIR = 556, EARTH = 557, LAW = 563 }
local COMBINED: { [number]: { number } } = {
	[4694] = { RUNE.WATER, RUNE.FIRE },
	[4695] = { RUNE.AIR, RUNE.WATER },
	[4696] = { RUNE.AIR, RUNE.EARTH },
	[4697] = { RUNE.AIR, RUNE.FIRE },
	[4698] = { RUNE.WATER, RUNE.EARTH },
	[4699] = { RUNE.EARTH, RUNE.FIRE },
}
local HOUSE_RUNES = { RUNE.LAW, RUNE.AIR, RUNE.EARTH }
local VARROCK_RUNES = { RUNE.LAW, RUNE.AIR, RUNE.FIRE }

local function ascending(most: number): { number }
	local charges = {}
	for charge = 1, most do
		table.insert(charges, charge)
	end
	return charges
end

local function listed(slot: any, ids: { number }): boolean
	if slot.id ~= nil and table.find(ids, slot.id) then
		return true
	end
	for _, id in ipairs((slot.ids or {}) :: { number }) do
		if table.find(ids, id) then
			return true
		end
	end
	return false
end

local function carried(wants: Wants, ids: { number }): boolean
	for _, slot in ipairs(wants.bag.slots) do
		if listed(slot, ids) then
			return true
		end
	end
	for _, slot in ipairs(wants.gear.slots) do
		if slot.mode == "item" and listed(slot, ids) then
			return true
		end
	end
	return false
end

local function split_runes(ids: { number }): { [number]: boolean }
	local have: { [number]: boolean } = {}
	for _, id in ipairs(ids) do
		have[id] = true
		for _, rune in ipairs(COMBINED[id] or {}) do
			have[rune] = true
		end
	end
	return have
end

local function layout_runes(bag: Bag): { [number]: boolean }
	local ids: { number } = {}
	for _, slot in ipairs(bag.slots) do
		table.insert(ids, slot.id)
	end
	for _, rune in ipairs(bag.pouch or {}) do
		table.insert(ids, rune.id)
	end
	return split_runes(ids)
end

function Supplies.pays_for_house(ids: { number }): boolean
	local have = split_runes(ids)
	for _, rune in ipairs(HOUSE_RUNES) do
		if not have[rune] then
			return false
		end
	end
	return true
end

local function stack_need(id: number): Need
	return { ids = { id }, name = Item.name(id) or `item {id}`, stackable = true }
end

local function teleport_needs(wants: Wants): { Need }
	local needs: { Need } = {}
	if wants.restore == Supplies.FEROX then
		if not carried(wants, Supplies.DUELING) then
			table.insert(needs, {
				ids = Supplies.DUELING,
				name = "Ring of dueling(8)",
				stackable = false,
				charges = MOST_CHARGES,
			})
		end
		return needs
	end
	if wants.restore ~= Supplies.HOUSE then
		return needs
	end
	local have = layout_runes(wants.bag)
	local function add_runes(runes: { number })
		for _, rune in ipairs(runes) do
			if not have[rune] then
				have[rune] = true
				table.insert(needs, stack_need(rune))
			end
		end
	end
	if not carried(wants, { Supplies.HOUSE_TABLET }) then
		if wants.casts.house then
			add_runes(HOUSE_RUNES)
		else
			table.insert(needs, stack_need(Supplies.HOUSE_TABLET))
		end
	end
	if not carried(wants, { Supplies.VARROCK_TABLET }) then
		if wants.casts.varrock then
			add_runes(VARROCK_RUNES)
		else
			table.insert(needs, stack_need(Supplies.VARROCK_TABLET))
		end
	end
	return needs
end

local function gear_ids(gear: Gear): { [number]: any }
	local by_slot: { [number]: any } = {}
	for _, slot in ipairs(gear.slots) do
		if slot.mode == "item" and slot.id then
			by_slot[slot.slot] = slot
		end
	end
	return by_slot
end

local function special_needs(wants: Wants): ({ Need }, number)
	local special = wants.special
	if special == nil then
		return {}, 0
	end
	local needs: { Need } = {}
	local usual, other = gear_ids(wants.gear), gear_ids(special)
	local put_on, taken_off = 0, 0
	for at, slot in pairs(other) do
		local same = usual[at]
		if same and listed(same, { slot.id }) then
			continue
		end
		put_on += 1
		if not carried(wants, { slot.id }) then
			table.insert(needs, {
				ids = slot.ids or { slot.id },
				name = slot.name or Item.name(slot.id) or `item {slot.id}`,
				stackable = slot.stackable == true,
			})
		end
	end
	for at, slot in pairs(usual) do
		local same = other[at]
		if same == nil or not listed(same, { slot.id }) then
			taken_off += 1
		end
	end
	return needs, math.max(0, taken_off - put_on)
end

local function pouch_room(bag: Bag): number
	for _, slot in ipairs(bag.slots) do
		if string.find(string.lower(slot.name), "rune pouch", 1, true) then
			local divine = table.find(InventoryLayout.DIVINE_POUCHES, slot.name) ~= nil
			local most = if divine then InventoryLayout.DIVINE_POUCH_SLOTS else InventoryLayout.POUCH_SLOTS
			return most - #(bag.pouch or {})
		end
	end
	return 0
end

local function is_rune(id: number): boolean
	for _, rune in pairs(RUNE) do
		if rune == id then
			return true
		end
	end
	return false
end

local function most_carried(slots: { InventoryLayout.Slot }, is_food: (number) -> boolean): number?
	local copies: { [number]: number } = {}
	local best: number?, most = nil, 0
	for i, slot in ipairs(slots) do
		if is_food(slot.id) then
			copies[slot.id] = (copies[slot.id] or 0) + 1
			if copies[slot.id] >= most then
				best, most = i, copies[slot.id]
			end
		end
	end
	return best
end

local function to_slot(need: Need, at: number): InventoryLayout.Slot
	return {
		slot = at,
		id = need.ids[1],
		ids = need.ids,
		name = need.name,
		stackable = need.stackable,
		min = if need.stackable then STACK.min else 1,
		max = if need.stackable then STACK.max else 1,
		doses = if need.charges then ascending(need.charges) else nil,
		locked = false,
	}
end

local function relax(slot: any): any
	local copy = table.clone(slot)
	if copy.min and copy.min > 1 and copy.min == copy.max then
		copy.min = math.min(copy.min, KEEP_STACK)
	end
	local charges = tonumber(string.match(copy.name or "", "%((%d+)%)$"))
	if charges and not copy.stackable and copy.id and Consumables.get(copy.id) == nil then
		copy.doses = ascending(math.max(charges, MOST_CHARGES))
	end
	return copy
end

function Supplies.relax_gear(gear: Gear): Gear
	local copy = table.clone(gear)
	copy.slots = {}
	for _, slot in ipairs(gear.slots) do
		table.insert(copy.slots, relax(slot))
	end
	return copy
end

function Supplies.with_weapon(gear: Gear, weapon: number): Gear
	local copy = table.clone(gear)
	copy.slots, copy.spell = {}, nil
	local two_handed = (Host.item_two_handed({ weapon }) or {})[1] == true
	for _, slot in ipairs(gear.slots) do
		if slot.slot == Wornitems.WEAPON then
			table.insert(
				copy.slots,
				{
					slot = slot.slot,
					mode = "item",
					id = weapon,
					ids = { weapon },
					name = Item.name(weapon),
					stackable = false,
					min = 1,
					max = 1,
					locked = false,
				} :: any
			)
		elseif slot.slot == Wornitems.SHIELD and two_handed then
			table.insert(copy.slots, { slot = slot.slot, mode = "empty" } :: any)
		else
			table.insert(copy.slots, slot)
		end
	end
	return copy
end

function Supplies.weapon(gear: Gear): number?
	local slot = gear_ids(gear)[Wornitems.WEAPON]
	return if slot then slot.id else nil
end

function Supplies.ammo(gear: Gear): string?
	local slot = gear_ids(gear)[Wornitems.AMMO]
	return if slot then slot.name else nil
end

function Supplies.plan(wants: Wants, is_food: (number) -> boolean): Plan
	local bag = table.clone(wants.bag)
	bag.slots, bag.pouch = {}, if wants.bag.pouch then {} else nil
	for _, slot in ipairs(wants.bag.slots) do
		table.insert(bag.slots, relax(slot))
	end
	for _, rune in ipairs(wants.bag.pouch or {}) do
		table.insert(bag.pouch :: { any }, relax(rune))
	end
	local swapped: { string }, left_out: { string } = {}, {}

	local function add(need: Need)
		if is_rune(need.ids[1]) and pouch_room(bag) > 0 then
			local pouch = bag.pouch or {}
			table.insert(pouch, to_slot(need, 0) :: any)
			bag.pouch = pouch
			return
		end
		local taken: { [number]: boolean } = {}
		for _, slot in ipairs(bag.slots) do
			taken[slot.slot] = true
		end
		for at = 0, InventoryLayout.SIZE - 1 do
			if not taken[at] then
				table.insert(bag.slots, to_slot(need, at))
				return
			end
		end
		local at = most_carried(bag.slots, is_food)
		if at == nil then
			table.insert(left_out, need.name)
			return
		end
		bag.slots[at] = to_slot(need, bag.slots[at].slot)
		table.insert(swapped, need.name)
	end

	for _, need in ipairs(teleport_needs(wants)) do
		add(need)
	end
	local gear_needs, room = special_needs(wants)
	for _, need in ipairs(gear_needs) do
		add(need)
	end
	while InventoryLayout.SIZE - #bag.slots < room do
		local at = most_carried(bag.slots, is_food)
		if at == nil then
			table.insert(left_out, "a free slot for the special attack equipment")
			break
		end
		table.remove(bag.slots, at)
		table.insert(swapped, "a free slot for the special attack equipment")
	end
	return { bag = bag, swapped = swapped, left_out = left_out, special_room = room }
end

return table.freeze(Supplies)
