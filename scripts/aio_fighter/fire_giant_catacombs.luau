--!strict
local BlackDemon = require("./black_demon")
local FireGiant = require("./fire_giant")
local Monster = require("./monster")

local FireGiantCatacombs: Monster.Monster = table.clone(FireGiant)
FireGiantCatacombs.pick = { field = "fire_giant_place", option = "Catacombs of Kourend" }
FireGiantCatacombs.key = "fire_giant_catacombs"
FireGiantCatacombs.task_only = nil
FireGiantCatacombs.rivals = true
FireGiantCatacombs.when_safespotting = nil
FireGiantCatacombs.spot = { x = 1629, y = 10056, plane = 0, reach = 10 }
FireGiantCatacombs.entrance = BlackDemon.entrance
FireGiantCatacombs.legs = BlackDemon.legs
FireGiantCatacombs.always_loot = BlackDemon.always_loot

return FireGiantCatacombs
