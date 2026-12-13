-- ProximityPrompt knowledge + the one place that presses prompts.
-- Prompt names, action texts and base hold times are from the dump's place file (place version 655):
--   RRDoorBreak "Break" 3 s, RRDoorPick "Lockpick Quietly" (needs a lockpick), RRDoorUse "Open"/"Close", RRAlarmDisable "Break" 5 s,
--   RRHack "Hack" 3 s, RRDrill "Place Mini Drill", RRVaultDrill "Place Drill", RRTrunkBreach "Breach", RRCargoPrompt "Take Cargo" 0.5 s ...
-- The server decides whether a press counts; nothing here can make it accept a press it refuses.
local U = __import("core/util")

local Prompts = {}

Prompts.GROUPS = { "Loot", "Doors", "Heist", "Police", "Other" }
Prompts.GROUP_OF = {
	RRLootPrompt = "Loot", RRCargoPrompt = "Loot", RRAccessTake = "Loot",
	RRDoorUse = "Doors", RRDoorPick = "Doors", RRDoorBreak = "Doors", RRGatePrompt = "Doors",
	RRDrill = "Heist", RRVaultDrill = "Heist", RRHack = "Heist", RRAlarmDisable = "Heist", RRAccessGet = "Heist",
	RRTrunkBreach = "Heist", RRTrunkOpen = "Heist", RRTrunkPrompt = "Heist", RRVanPrompt = "Heist",
	RRArrest = "Police", RRImprison = "Police", RRRelease = "Police", RRTakeBribe = "Police", RRBagArrest = "Police",
	RRCargoArrest = "Police", RRTrunkArrest = "Police", RRVanArrest = "Police", RRPileArrest = "Police", RRDrillRemove = "Police",
	RRVaultDrillRemove = "Police", RRAccessReset = "Police", RRAlarmRepair = "Police", RRTrunkRepair = "Police", RRVaultClose = "Police",
	RRRevive = "Other", RRRefillAmmo = "Other",
}

function Prompts.groupOf(p) return Prompts.GROUP_OF[p.Name] end

-- the Model a prompt belongs to (door, safe, register, car ...): the first Model ancestor
function Prompts.ownerOf(p)
	return p:FindFirstAncestorWhichIsA("Model")
end

-- press a prompt like a player would: begin, wait its hold time, end. One press per prompt at a time.
local busy = setmetatable({}, { __mode = "k" })
function Prompts.press(p, onDone)
	if busy[p] then return false end
	busy[p] = true
	task.spawn(function()
		local ok = p.Parent ~= nil and p.Enabled
		if ok then
			pcall(p.InputHoldBegin, p)
			local hold = p.HoldDuration or 0
			local t0 = os.clock()
			-- keep checking: the prompt can vanish or be disabled mid-hold
			while os.clock() - t0 < hold + 0.05 do
				task.wait(0.05)
				if not (p.Parent and p.Enabled) then ok = false; break end
			end
			pcall(p.InputHoldEnd, p)
		end
		busy[p] = nil
		if onDone then onDone(ok) end
	end)
	return true
end

function Prompts.isBusy(p) return busy[p] == true end

-- distance from you to the prompt's parent
function Prompts.distance(p)
	local root = U.lp.Character and U.lp.Character:FindFirstChild("HumanoidRootPart")
	local parent = p.Parent
	if not (root and parent) then return math.huge end
	local pos
	if parent:IsA("Attachment") then pos = parent.WorldPosition
	elseif parent:IsA("BasePart") then pos = parent.Position
	elseif parent:IsA("Model") then
		local ok, cf = pcall(parent.GetPivot, parent)
		pos = ok and cf.Position or nil
	end
	return pos and (pos - root.Position).Magnitude or math.huge
end

return Prompts
