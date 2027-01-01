--!strict
export type Style = "melee" | "ranged" | "magic"

export type Tile = { x: number, y: number, plane: number }

export type Passage = {
	id: number,
	option: string,
	x: number,
	y: number,
	plane: number,
	near: number,
	confirm: string?,
}

export type Area = { x1: number, y1: number, x2: number, y2: number, plane: number }

export type Leg = { area: Area, dangerous: boolean, always_pray: boolean?, onward: Passage?, back: Passage }

export type Safespot = {
	room: Area,
	stands: { Tile },
	repel: { Tile }?,
	lures: { Tile },
	anywhere: boolean?,
	lane: Area?,
	range: number,
	protection: string?,
}

export type Refuge = { area: Area, from: Area, way: { Passage } }

export type Pick = { field: string, option: string }

export type Burst = {
	book: string,
	spell: string,
	room: Area,
	pack: number,
	hitpoints: number,
}

export type Drops = { alch: number, skipped: { string } }

export type Monster = {
	setting: string,
	pick: Pick?,
	key: string,
	npc: string,
	superior: string?,
	shooters: string?,
	styles: { [Style]: { number } },
	quest: string?,
	slayer: number,
	task: number,
	task_only: boolean?,
	rivals: boolean?,
	loot_by_worth: boolean?,
	flick_every_tick: boolean?,
	passive: boolean?,
	outdoors: boolean?,
	special: number?,
	altar: Passage?,
	altar_teleport: string?,
	prays_fighting: boolean?,
	leave_hitpoints: number?,
	burst: Burst?,
	drops: Drops?,
	finisher: { health: number, protection: string }?,
	carried: { ids: { number }, name: string }?,
	spot: { x: number, y: number, plane: number, reach: number },
	safespot: Safespot?,
	refuge: Refuge?,
	when_safespotting: Monster?,
	bank: Tile?,
	entrance: Passage,
	shortcut: { agility: number, passage: Passage }?,
	legs: { Leg },
	reserve: number,
	travel_protection: string?,
	hazards: { [number]: boolean },
	notable: { string },
	always_loot: { string }?,
	never_loot: { string }?,
	fills_a_slot: boolean?,
}

return {}
