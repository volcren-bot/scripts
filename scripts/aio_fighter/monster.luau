--!strict
export type Style = "melee" | "ranged" | "magic"

export type Tile = { x: number, y: number, plane: number }

export type Passage = { id: number, option: string, x: number, y: number, plane: number, near: number }

export type Area = { x1: number, y1: number, x2: number, y2: number, plane: number }

export type Leg = { area: Area, dangerous: boolean, always_pray: boolean?, onward: Passage?, back: Passage }

export type Safespot = {
	room: Area,
	stands: { Tile },
	repel: { Tile }?,
	lures: { Tile },
	lane: Area?,
	range: number,
	protection: string?,
}

export type Refuge = { area: Area, from: Area, way: { Passage } }

export type Monster = {
	setting: string,
	creature: string?,
	key: string,
	npc: string,
	shooters: string?,
	styles: { [Style]: { number } },
	quest: string,
	slayer: number,
	carried: { id: number, name: string }?,
	spot: { x: number, y: number, plane: number, reach: number },
	safespot: Safespot?,
	refuge: Refuge?,
	when_safespotting: Monster?,
	entrance: Passage,
	legs: { Leg },
	reserve: number,
	travel_protection: string?,
	hazards: { [number]: boolean },
	notable: { string },
}

return {}
