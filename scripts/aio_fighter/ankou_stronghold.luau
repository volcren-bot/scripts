--!strict
local Ankou = require("./ankou")
local Hellhound = require("./hellhound")
local Monster = require("./monster")

local AnkouStronghold: Monster.Monster = table.clone(Ankou)
AnkouStronghold.pick = { field = "ankou_place", option = "Stronghold Slayer Cave (slayer task)" }
AnkouStronghold.key = "ankou_stronghold"
AnkouStronghold.task_only = true
AnkouStronghold.rivals = true
AnkouStronghold.when_safespotting = nil
AnkouStronghold.spot = { x = 2475, y = 9802, plane = 0, reach = 9 }
AnkouStronghold.entrance = Hellhound.entrance
AnkouStronghold.legs = Hellhound.legs
AnkouStronghold.always_loot = nil

return AnkouStronghold
