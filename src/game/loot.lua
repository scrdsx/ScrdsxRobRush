-- Looting helpers. All names are from the 2026-12-13 dump:
--   * Loot nodes are tagged "RRLootNode"; a node has an Attachment "RRLootPromptAt" holding the ProximityPrompt "RRLootPrompt".
--   * PromptFlowClient: holding a hold-prompt fires  Inventory:FireServer("flow", node, true)  and releasing  ...(false)  where Inventory =
--     ReplicatedStorage.RobRushCharacter.Inventory (a prompt with HoldDuration 0 skips that and only raises PromptTriggered).
--   * InventoryClient receives  Inventory.OnClientEvent("container", node, {name, state, timer, owner}, encodedCells)  when a container opens,
--     and sends  Inventory:FireServer("takeall", node)  for "Take all" (or  ("take", node, slot)  for one slot).
-- WHAT IS NOT KNOWN (server scripts are not in the dump): whether the server grants loot to a 0-second prompt without the "flow" calls, and how
-- the container timer / state gate "takeall". So each feature is separate and logged; try one at a time.
local PPS = game:GetService("ProximityPromptService")
local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local Rob = __import("game/rob")

local Loot = {
	Quick = false,        -- HoldDuration -> 0 on prompts of the enabled groups
	NoSight = true,       -- RequiresLineOfSight -> false (with Quick)
	ExtraRange = 0,       -- studs added to MaxActivationDistance (with Quick)
	Auto = false,         -- press prompts of the enabled groups for you when they appear
	TakeAll = false,      -- send "takeall" as soon as a container opens
	Log = false,          -- print every Inventory remote message
	Groups = { Loot = true, Doors = false, Heist = false, Cars = false },
	Info = "off", Pressed = 0, Taken = 0,
}
Loot.GroupNames = { "Loot", "Doors", "Heist", "Cars" }

local GROUP_OF = {
	RRLootPrompt = "Loot",
	RRDoorUse = "Doors", RRDoorPick = "Doors", RRDoorBreak = "Doors",
	RRDrill = "Heist", RRHack = "Heist", RRAlarmDisable = "Heist",
	RRTrunkOpen = "Cars", RRTrunkBreach = "Cars", RRCargoPrompt = "Cars",
}

local orig = setmetatable({}, { __mode = "k" }) -- prompt -> { hold, los, dist }
local busy = setmetatable({}, { __mode = "k" })
local conns = {}
local lastTake = setmetatable({}, { __mode = "k" })
local takeTries = setmetatable({}, { __mode = "k" })
local full = false

local function wanted(prompt)
	local g = GROUP_OF[prompt.Name]
	return g ~= nil and Loot.Groups[g] == true
end

-- RobRushScreens.fitHold: whenever a prompt's HoldDuration / RRHoldTime / RRSmash changes, the game sets HoldDuration back to
-- (RRHoldTime or 0). So writing HoldDuration alone is undone at once; the attribute is what has to change (client side only).
local function applyQuick(p)
	local o = orig[p]
	if not o then o = { ht = p:GetAttribute("RRHoldTime"), los = p.RequiresLineOfSight, dist = p.MaxActivationDistance, hold = p.HoldDuration }; orig[p] = o end
	p:SetAttribute("RRHoldTime", 0)
	p.HoldDuration = 0
	if Loot.NoSight then p.RequiresLineOfSight = false end
	if Loot.ExtraRange > 0 then p.MaxActivationDistance = o.dist + Loot.ExtraRange end
end

local function restoreAll()
	for p, o in pairs(orig) do
		pcall(function()
			p:SetAttribute("RRHoldTime", o.ht) -- the game's fitHold then restores HoldDuration itself
			p.RequiresLineOfSight = o.los; p.MaxActivationDistance = o.dist
			if p.HoldDuration ~= o.hold and o.ht == nil then p.HoldDuration = o.hold end
		end)
	end
	table.clear(orig)
end

local function press(p)
	local t = busy[p]
	if t and os.clock() - t < 1.5 then return end
	busy[p] = os.clock()
	task.spawn(function()
		if not (p.Parent and p.Enabled) then return end
		Loot.Pressed = Loot.Pressed + 1
		pcall(p.InputHoldBegin, p)
		local hold = p.HoldDuration or 0
		if hold > 0 then task.wait(hold + 0.05) else task.wait() end
		pcall(p.InputHoldEnd, p)
	end)
end

local function onShown(p)
	if not wanted(p) then return end
	if Loot.Quick then pcall(applyQuick, p) end
	-- never auto-press what the server will refuse (missing lockpick / keycard / drill, Criminal-only)
	if Loot.Auto and not Rob.PromptBlocked(p) then press(p) end
end

local function onInventory(kind, node, info, cells)
	if Loot.Log then print("[loot] Inventory <-", kind, typeof(node) == "Instance" and node:GetFullName() or node, info, type(cells) == "string" and (#cells .. " bytes") or cells) end
	if kind == "full" then full = true; return end
	if kind == "container" and typeof(node) == "Instance" and type(info) == "table" and type(cells) == "string" then
		full = false
		takeTries[node] = 0
	end
	if not Loot.TakeAll or kind ~= "container" or typeof(node) ~= "Instance" or type(cells) ~= "string" or full then return end
	local now = os.clock()
	if lastTake[node] and now - lastTake[node] < 0.4 then return end
	if (takeTries[node] or 0) >= 4 then return end
	lastTake[node] = now
	takeTries[node] = (takeTries[node] or 0) + 1
	local inv = Rob.Remote("RobRushCharacter.Inventory")
	if not inv then Loot.Info = "Inventory remote not found"; return end
	task.delay(0.15, function()
		if Loot.Log then print("[loot] Inventory -> takeall", node:GetFullName()) end
		Loot.Taken = Loot.Taken + 1
		pcall(inv.FireServer, inv, "takeall", node)
	end)
end

function Loot.SetQuick(v)
	Loot.Quick = v
	if not v then restoreAll() end
end

function Loot.Start()
	if #conns > 0 then return end
	conns[#conns + 1] = PPS.PromptShown:Connect(onShown)
	task.spawn(function()
		local folder = game:GetService("ReplicatedStorage"):WaitForChild("RobRushCharacter", 30)
		local inv = folder and folder:WaitForChild("Inventory", 30)
		if inv then conns[#conns + 1] = inv.OnClientEvent:Connect(onInventory) else Loot.Info = "Inventory remote not found" end
	end)
end

function Loot.Status()
	return ("quick %s | auto %s | take-all %s | pressed %d | takeall sent %d"):format(Loot.Quick and "on" or "off", Loot.Auto and "on" or "off",
		Loot.TakeAll and "on" or "off", Loot.Pressed, Loot.Taken)
end

function Loot.Destroy()
	Loot.Quick, Loot.Auto, Loot.TakeAll = false, false, false
	restoreAll()
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	table.clear(conns)
end

return Loot
