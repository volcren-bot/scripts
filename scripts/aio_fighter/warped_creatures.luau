--!strict
local Monster = require("./monster")

local SETTING = "Warped creatures (Poison Waste Dungeon)"
local QUEST = "The Path of Glouphrie"
local SLAYER = 56
local CHIME = { ids = { 28577 }, name = "crystal chime" }
local TAR = { first = 49789, last = 49810, corners = { 49783, 49805, 49806 } }

local ENTRANCE: Monster.Passage = { id = 49868, option = "Enter", x = 2321, y = 3100, plane = 0, near = 4 }

local LANDING: Monster.Leg = {
	area = { x1 = 1470, y1 = 4230, x2 = 1482, y2 = 4246, plane = 0 },
	dangerous = false,
	onward = { id = 49700, option = "Climb-up", x = 1479, y = 4239, plane = 0, near = 8 },
	back = { id = 49756, option = "Exit", x = 1472, y = 4238, plane = 0, near = 8 },
}

local SOUTH = { x1 = 1474, y1 = 4224, x2 = 1535, y2 = 4246, plane = 1 }
local SOUTH_BACK: Monster.Passage = { id = 49701, option = "Climb-down", x = 1479, y = 4239, plane = 1, near = 3 }

local CROSSING: Monster.Leg = {
	area = { x1 = 1520, y1 = 4228, x2 = 1535, y2 = 4262, plane = 0 },
	dangerous = false,
	onward = { id = 49700, option = "Climb-up", x = 1529, y = 4253, plane = 0, near = 3 },
	back = { id = 49700, option = "Climb-up", x = 1529, y = 4236, plane = 0, near = 3 },
}

local NORTH: Monster.Leg = {
	area = { x1 = 1474, y1 = 4247, x2 = 1535, y2 = 4350, plane = 1 },
	dangerous = true,
	onward = nil,
	back = { id = 49701, option = "Climb-down", x = 1529, y = 4253, plane = 1, near = 3 },
}

local BIRD_ROOM = { x1 = 1479, y1 = 4276, x2 = 1490, y2 = 4286, plane = 1 }

local TORTOISE_ROOM: Monster.Leg = {
	area = { x1 = 1491, y1 = 4276, x2 = 1515, y2 = 4292, plane = 1 },
	dangerous = true,
	onward = { id = 49701, option = "Climb-down", x = 1499, y = 4283, plane = 1, near = 3 },
	back = { id = 49701, option = "Climb-down", x = 1499, y = 4283, plane = 1, near = 3 },
}

local ROOM_TUNNEL: Monster.Leg = {
	area = { x1 = 1484, y1 = 4278, x2 = 1503, y2 = 4286, plane = 0 },
	dangerous = true,
	always_pray = true,
	onward = { id = 49700, option = "Climb-up", x = 1487, y = 4282, plane = 0, near = 3 },
	back = { id = 49700, option = "Climb-up", x = 1487, y = 4282, plane = 0, near = 3 },
}

local function hazards(): { [number]: boolean }
	local ids: { [number]: boolean } = {}
	for id = TAR.first, TAR.last do
		ids[id] = true
	end
	for _, id in ipairs(TAR.corners) do
		ids[id] = true
	end
	return ids
end

local NOTABLE = { "warped sceptre (uncharged)" }

local function rows(list: { { x1: number, x2: number, y: number } }, plane: number): { Monster.Tile }
	local tiles: { Monster.Tile } = {}
	for _, row in ipairs(list) do
		for x = row.x1, row.x2 do
			table.insert(tiles, { x = x, y = row.y, plane = plane })
		end
	end
	return tiles
end

local BIRDS = "Warped Terrorbird"

local ShelteredTortoise: Monster.Monster = {
	setting = SETTING,
	pick = { field = "warped_creature", option = "Warped tortoises" },
	key = "warped_tortoise",
	npc = "Warped Tortoise",
	shooters = BIRDS,
	styles = {},
	quest = QUEST,
	slayer = SLAYER,
	task = 122,
	carried = CHIME,
	spot = { x = 1502, y = 4281, plane = 1, reach = 12 },
	safespot = {
		room = { x1 = 1498, y1 = 4276, x2 = 1513, y2 = 4290, plane = 1 },
		stands = rows({
			{ x1 = 1499, x2 = 1502, y = 4283 },
			{ x1 = 1499, x2 = 1503, y = 4284 },
			{ x1 = 1499, x2 = 1503, y = 4285 },
		}, 1),
		repel = rows({
			{ x1 = 1499, x2 = 1503, y = 4277 },
			{ x1 = 1499, x2 = 1503, y = 4278 },
			{ x1 = 1502, x2 = 1503, y = 4280 },
			{ x1 = 1502, x2 = 1503, y = 4281 },
			{ x1 = 1499, x2 = 1503, y = 4283 },
			{ x1 = 1499, x2 = 1503, y = 4284 },
			{ x1 = 1499, x2 = 1503, y = 4285 },
		}, 1),
		lures = {},
		lane = nil,
		range = 5,
		protection = nil,
	},
	refuge = {
		area = { x1 = 1496, y1 = 4276, x2 = 1503, y2 = 4285, plane = 1 },
		from = TORTOISE_ROOM.area,
		way = {},
	},
	when_safespotting = nil,
	entrance = ENTRANCE,
	legs = {
		LANDING,
		{
			area = SOUTH,
			dangerous = true,
			onward = { id = 49701, option = "Climb-down", x = 1529, y = 4236, plane = 1, near = 3 },
			back = SOUTH_BACK,
		},
		CROSSING,
		{ area = TORTOISE_ROOM.area, dangerous = true, onward = nil, back = TORTOISE_ROOM.back },
		{
			area = ROOM_TUNNEL.area,
			dangerous = true,
			always_pray = true,
			onward = { id = 49700, option = "Climb-up", x = 1498, y = 4282, plane = 0, near = 3 },
			back = ROOM_TUNNEL.back,
		},
		{
			area = NORTH.area,
			dangerous = true,
			onward = { id = 49701, option = "Climb-down", x = 1486, y = 4283, plane = 1, near = 1 },
			back = NORTH.back,
		},
	},
	reserve = 0,
	travel_protection = "protect_from_missiles",
	hazards = hazards(),
	notable = NOTABLE,
}

local WarpedTortoise: Monster.Monster = {
	setting = SETTING,
	pick = { field = "warped_creature", option = "Warped tortoises" },
	key = "warped_tortoise",
	npc = "Warped Tortoise",
	shooters = BIRDS,
	styles = {},
	quest = QUEST,
	slayer = SLAYER,
	task = 122,
	carried = CHIME,
	spot = { x = 1481, y = 4239, plane = 1, reach = 8 },
	safespot = nil,
	refuge = nil,
	when_safespotting = ShelteredTortoise,
	entrance = ENTRANCE,
	legs = { LANDING, { area = SOUTH, dangerous = true, onward = nil, back = SOUTH_BACK } },
	reserve = 0,
	hazards = hazards(),
	notable = NOTABLE,
}

local WarpedTerrorbird: Monster.Monster = {
	setting = SETTING,
	pick = { field = "warped_creature", option = "Warped terrorbirds" },
	key = "warped_terrorbird",
	npc = BIRDS,
	shooters = nil,
	styles = {},
	quest = QUEST,
	slayer = SLAYER,
	task = 122,
	carried = CHIME,
	spot = { x = 1482, y = 4280, plane = 1, reach = 6 },
	safespot = {
		room = BIRD_ROOM,
		stands = { { x = 1483, y = 4281, plane = 1 } },
		lures = {
			{ x = 1488, y = 4284, plane = 1 },
			{ x = 1489, y = 4284, plane = 1 },
			{ x = 1488, y = 4277, plane = 1 },
			{ x = 1489, y = 4277, plane = 1 },
		},
		lane = { x1 = 1480, y1 = 4276, x2 = 1482, y2 = 4286, plane = 1 },
		range = 3,
		protection = "protect_from_missiles",
	},
	refuge = {
		area = TORTOISE_ROOM.area,
		from = BIRD_ROOM,
		way = {
			{ id = 49701, option = "Climb-down", x = 1486, y = 4283, plane = 1, near = 1 },
			{ id = 49700, option = "Climb-up", x = 1498, y = 4282, plane = 0, near = 3 },
		},
	},
	entrance = ENTRANCE,
	legs = {
		LANDING,
		{
			area = SOUTH,
			dangerous = true,
			onward = { id = 49701, option = "Climb-down", x = 1529, y = 4236, plane = 1, near = 3 },
			back = SOUTH_BACK,
		},
		CROSSING,
		TORTOISE_ROOM,
		ROOM_TUNNEL,
		NORTH,
	},
	reserve = 2,
	travel_protection = "protect_from_missiles",
	hazards = hazards(),
	notable = NOTABLE,
}

return { tortoise = WarpedTortoise, terrorbird = WarpedTerrorbird }
