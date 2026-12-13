-- Auto take-all and the inventory panel.
-- From the dump: InventoryClient receives  Inventory.OnClientEvent("container", node, info, encodedCells)  when a container opens and
-- sends  Inventory:FireServer("takeall", node)  for its "Take all" button (Inventory = ReplicatedStorage.RobRushCharacter.Inventory).
-- "full" arrives when your bags are full; take-all then stops until the next container.
local Features = __import("core/features")
local Maid = __import("core/maid")
local Rob = __import("game/rob")
local Inventory = __import("game/inventory")

local maid = Maid.new()
local cfg
local sent, full = 0, false
local tries = setmetatable({}, { __mode = "k" })
local lastAt = setmetatable({}, { __mode = "k" })

local function onInventory(kind, node, info, cells)
	if kind == "full" then full = true; return end
	if kind ~= "container" or typeof(node) ~= "Instance" then return end
	local now = os.clock()
	-- a container opened again later (restocked, or a new visit) starts fresh
	if not lastAt[node] or now - lastAt[node] > 10 then
		tries[node] = 0
		full = false
	end
	if not (cfg and cfg.enabled) or full or type(cells) ~= "string" then return end
	if lastAt[node] and now - lastAt[node] < 0.4 then return end
	if (tries[node] or 0) >= 4 then return end -- the server keeps sending the same container: stop asking
	lastAt[node] = now
	tries[node] = (tries[node] or 0) + 1
	local inv = Rob.Find("RobRushCharacter.Inventory")
	if not inv then return end
	task.delay(cfg.delay / 1000, function()
		sent = sent + 1
		pcall(inv.FireServer, inv, "takeall", node)
	end)
end

Features.add({
	id = "takeall", page = "heist", section = "Loot", name = "Auto take all",
	desc = "Empties a container into your bags as it opens",
	long = "When a register, case or safe opens, presses Take all for you (the same message the game's own button sends). Stops when your bags are full.",
	keywords = "take all loot container bag",
	settings = {
		{ key = "delay", type = "slider", name = "Delay after opening", min = 0, max = 1000, step = 50, suffix = " ms", default = 150 },
	},
	status = function(c) return c.enabled and (full and "bags full" or (sent .. " taken")) or "" end,
	start = function(c)
		cfg = c
		task.spawn(function()
			local folder = game:GetService("ReplicatedStorage"):WaitForChild("RobRushCharacter", 30)
			local inv = folder and folder:WaitForChild("Inventory", 30)
			if inv then maid:give(inv.OnClientEvent:Connect(onInventory)) end
		end)
	end,
	stop = function() maid:clean() end,
})

Features.add({
	id = "inventory", page = "heist", section = "Loot", name = "Your tools", toggle = false,
	desc = "Lockpicks, drills and cutters you carry",
	long = "Doors, safes and vaults check your inventory for a tool (RRNeedItem). This reads your inventory the way the game does, so you know before you walk up.",
	keywords = "inventory lockpick drill cutter items",
	settings = {
		{ type = "info", name = "Inventory", get = function() return Inventory.summary() end },
	},
	status = function()
		local n = Rob.ItemCount("lockpick_1")
		return n and (n .. " lockpick" .. (n == 1 and "" or "s")) or ""
	end,
})

return true
