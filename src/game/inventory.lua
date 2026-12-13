-- Your inventory, decoded by the game's own Loot module:  Loot.decode(player:GetAttribute("RRInv")) -> ids, n, counts
-- (that's how Loot.countOf reads it). Cached until RRInv changes.
local U = __import("core/util")
local Rob = __import("game/rob")

local Inventory = {}
-- the break-in tools doors, safes and vaults ask for (RRNeedItem values seen in the dump)
Inventory.TOOLS = { "lockpick_1", "glass_cutter_1", "mini_drill_1", "drill_1" }

local cache, cacheRaw = nil, nil

-- { {id, name, count}, ... } or nil when the Loot module is missing
function Inventory.items()
	local raw = U.lp:GetAttribute("RRInv")
	if cache and raw == cacheRaw then return cache end
	local L = Rob.Module("RobRushCharacter.Loot")
	if not (L and type(L.decode) == "function") then return nil end
	local ok, ids, n, counts = pcall(L.decode, raw)
	if not ok or type(ids) ~= "table" then return nil end
	local merged, order = {}, {}
	for i = 1, tonumber(n) or #ids do
		local id = ids[i]
		if id ~= nil then
			local c = (type(counts) == "table" and tonumber(counts[i])) or 1
			if not merged[id] then merged[id] = 0; order[#order + 1] = id end
			merged[id] = merged[id] + c
		end
	end
	local out = {}
	for _, id in ipairs(order) do out[#out + 1] = { id = id, name = Rob.ItemName(id), count = merged[id] } end
	cache, cacheRaw = out, raw
	return out
end

-- multi-line summary for the UI
function Inventory.summary()
	local lines = {}
	for _, id in ipairs(Inventory.TOOLS) do
		local n = Rob.ItemCount(id)
		lines[#lines + 1] = ("%s: %s"):format(Rob.ItemName(id), n == nil and "?" or tostring(n))
	end
	local items = Inventory.items()
	if items then
		local other = {}
		for _, it in ipairs(items) do
			if not table.find(Inventory.TOOLS, it.id) then
				other[#other + 1] = it.count > 1 and (it.name .. " x" .. it.count) or it.name
			end
		end
		lines[#lines + 1] = "Carrying: " .. (#other > 0 and table.concat(other, ", ") or "nothing else")
	else
		lines[#lines + 1] = "Carrying: (Loot module not readable)"
	end
	return table.concat(lines, "\n")
end

return Inventory
