-- Rob Rush facts. Every name here was read out of the 2026-12-13 dump (ROB RUSH_134478737307892_20261213_031847, place version 655):
--   Player   RRRole = "Civilian" | "Criminal" | "Police",  RRWanted,  RRInv (encoded inventory, read through Loot.countOf),  RRCash / RRDirtyCash
--   Character RRState (nil = in the fight; Knocked / Dead / Surrender ...), RRImmuneUntil (server time), Weapon (equipped id),
--            RRAiming / RRSprint / RRCrouch / RRReloading, RRArmor / RRArmorMax (character or player)
--   Prompts  RRNeedItem = item id the server wants in your inventory, RRNeedCriminal = Criminals only, RRHoldTime = hold seconds,
--            RRSmash = instant. RobRushScreens.fitHold sets HoldDuration = RRHoldTime, or 0 when you can't use the prompt.
-- Nothing in this file sends anything to the server.
local U = __import("core/util")
local lp = U.lp

local Rob = { CIVILIAN = "Civilian", CRIMINAL = "Criminal", POLICE = "Police" }
Rob.ROLE_COLOR = {
	Police = Color3.fromRGB(96, 150, 255),
	Criminal = Color3.fromRGB(255, 92, 110),
	Civilian = Color3.fromRGB(170, 176, 190),
}

function Rob.RoleOf(plr, model)
	local r = plr and plr:GetAttribute("RRRole")
	if r == nil and model then r = model:GetAttribute("RRRole") end
	return type(r) == "string" and r or Rob.CIVILIAN
end
function Rob.MyRole() return Rob.RoleOf(lp, lp.Character) end

function Rob.Immune(model)
	local u = model:GetAttribute("RRImmuneUntil")
	return type(u) == "number" and u > workspace:GetServerTimeNow()
end

-- "in the fight" = alive and no RRState (knocked, dead, surrendered, cuffed ...)
function Rob.InFight(model)
	return model:GetAttribute("RRState") == nil
end

-- dotted path under ReplicatedStorage, cached while the instance lives
local found = {}
function Rob.Find(path)
	local r = found[path]
	if r and r.Parent then return r end
	r = U.RS
	for seg in path:gmatch("[^%.]+") do
		r = r and r:FindFirstChild(seg)
	end
	found[path] = r
	return r
end

-- require a game ModuleScript once; nil if it is missing or errors
local required = {}
function Rob.Module(path)
	local v = required[path]
	if v ~= nil then return v or nil end
	local m = Rob.Find(path)
	local ok, t = false, nil
	if m and m:IsA("ModuleScript") then ok, t = pcall(require, m) end
	required[path] = (ok and type(t) == "table") and t or false
	return required[path] or nil
end

-- inventory, through the game's own Loot module (it decodes RRInv)
function Rob.ItemCount(id)
	local L = Rob.Module("RobRushCharacter.Loot")
	if not (L and type(L.countOf) == "function") then return nil end
	local ok, n = pcall(L.countOf, lp, id)
	return ok and tonumber(n) or nil
end

function Rob.ItemName(id)
	local L = Rob.Module("RobRushCharacter.Loot")
	local it = L and type(L.ITEMS) == "table" and L.ITEMS[id]
	if type(it) == "table" and type(it.name) == "string" then return it.name end
	local s = tostring(id):gsub("_%d+$", ""):gsub("_", " ")
	return (s:gsub("^%l", string.upper))
end

-- why you can't use this prompt right now (short text), or nil when the client sees no reason
function Rob.PromptBlocked(p)
	if not p.Enabled then return "disabled" end
	if p:GetAttribute("RRNeedCriminal") and Rob.MyRole() ~= Rob.CRIMINAL then return "Criminal only" end
	local need = p:GetAttribute("RRNeedItem")
	if need then
		local n = Rob.ItemCount(need)
		if n ~= nil and n <= 0 then return "needs " .. Rob.ItemName(need) end
	end
	return nil
end

function Rob.Cash()
	local c, d = lp:GetAttribute("RRCash"), lp:GetAttribute("RRDirtyCash")
	return type(c) == "number" and c or nil, type(d) == "number" and d or nil
end

function Rob.Wanted(plr) return (plr or lp):GetAttribute("RRWanted") and true or false end

-- the Model / BasePart / Attachment world position of anything
function Rob.PosOf(inst)
	if inst:IsA("Attachment") then return inst.WorldPosition end
	if inst:IsA("BasePart") then return inst.Position end
	if inst:IsA("Model") then
		local ok, cf = pcall(inst.GetPivot, inst)
		if ok then return cf.Position end
	end
	local p = inst:FindFirstChildWhichIsA("BasePart", true)
	return p and p.Position or nil
end

function Rob.MyRoot()
	local ch = lp.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end

return Rob
