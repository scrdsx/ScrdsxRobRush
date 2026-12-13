-- Rob Rush game layer. Every name here comes from the 2026-12-13 dump (ROB RUSH_134478737307892_20261213_031847):
--   * Player attribute RRRole = "Civilian" | "Criminal" | "Police" (Roles.lua; ViolationClient reads it off the LocalPlayer). Civilians cannot use weapons.
--   * Character attribute RRState (nil = normal; "Knocked", "Dead", "Surrender", ... = out of the fight), RRImmuneUntil (server time),
--     Weapon (equipped weapon id), RRAiming / RRSprint / RRCrouch / RRReloading.
--   * Remotes live in ReplicatedStorage: RobRushCharacter.Inventory, RobRushWeapons.Combat, ...
-- Nothing here sends anything to the server.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local lp = Players.LocalPlayer

local Rob = { CIVILIAN = "Civilian", CRIMINAL = "Criminal", POLICE = "Police" }

function Rob.RoleOf(plr, model)
	local r = plr and plr:GetAttribute("RRRole")
	if r == nil and model then r = model:GetAttribute("RRRole") end
	return r or Rob.CIVILIAN
end
function Rob.MyRole() return Rob.RoleOf(lp, lp.Character) end

-- true while the server says this character has spawn / arrest immunity
function Rob.Immune(model)
	local u = model:GetAttribute("RRImmuneUntil")
	return type(u) == "number" and u > workspace:GetServerTimeNow()
end

-- a path like "RobRushCharacter.Inventory" under ReplicatedStorage; nil when the game renamed it
local cache = {}
function Rob.Remote(path)
	local r = cache[path]
	if r and r.Parent then return r end
	r = RS
	for seg in path:gmatch("[^%.]+") do r = r and r:FindFirstChild(seg) end
	cache[path] = r
	return r
end

return Rob
