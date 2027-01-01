--!strict
local BlackDemon = require("./black_demon")
local Hellhound = require("./hellhound")
local Monster = require("./monster")

local HellhoundCatacombs: Monster.Monster = table.clone(Hellhound)
HellhoundCatacombs.pick = { field = "hellhound_place", option = "Catacombs of Kourend" }
HellhoundCatacombs.key = "hellhound_catacombs"
HellhoundCatacombs.task_only = nil
HellhoundCatacombs.rivals = true
HellhoundCatacombs.when_safespotting = nil
HellhoundCatacombs.spot = { x = 1645, y = 10064, plane = 0, reach = 8 }
HellhoundCatacombs.entrance = BlackDemon.entrance
HellhoundCatacombs.legs = BlackDemon.legs
HellhoundCatacombs.always_loot = BlackDemon.always_loot

return HellhoundCatacombs
