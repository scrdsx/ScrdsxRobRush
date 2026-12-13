-- Prompt helpers. Facts behind them (dump, place version 655):
--   * RobRushScreens.fitHold keeps HoldDuration = RRHoldTime (or 0 when you can't use the prompt), so an instant prompt has to change
--     the RRHoldTime attribute, not HoldDuration.
--   * Door "Break" holds 3 s, alarm "Break" 5 s, "Hack" 3 s. Tapping E on those does nothing: the hold has to finish.
-- Each feature acts on the prompt groups you pick (Loot / Doors / Heist / Police / Other).
local U = __import("core/util")
local Config = __import("core/config")
local Features = __import("core/features")
local Scheduler = __import("core/scheduler")
local Maid = __import("core/maid")
local Rob = __import("game/rob")
local Prompts = __import("game/prompts")

local PPS = game:GetService("ProximityPromptService")
local lp = U.lp
local maid = Maid.new()

local function groupChips()
	return { type = "chips", name = "Works on", keys = { { "gLoot", "Loot" }, { "gDoors", "Doors" }, { "gHeist", "Heist" }, { "gPolice", "Police" }, { "gOther", "Other" } } }
end
local function groupDefaults(loot, doors, heist, police, other)
	return { gLoot = loot, gDoors = doors, gHeist = heist, gPolice = police, gOther = other }
end
local function inGroups(cfg, p)
	local g = Prompts.groupOf(p)
	return g ~= nil and cfg["g" .. g] == true
end

-- HOLD FOR ME ----------------------------------------------------------------------------------------------------------------------
-- you tap E, it holds the prompt for its full time
local holdCfg
local began = setmetatable({}, { __mode = "k" }) -- prompt -> clock when you pressed
local triggered = setmetatable({}, { __mode = "k" })
local finished = 0

Features.add({
	id = "autohold", page = "heist", section = "Prompts", name = "Hold for me", default = true,
	desc = "Tap E once, the hold finishes by itself",
	long = "Door Break (3 s), alarm Break (5 s), Hack (3 s) and every other hold prompt need E held the whole time, or nothing happens. With this on, a tap is enough: it keeps holding at the real speed, so the server accepts it. Walk away to cancel.",
	keywords = "hold tap door break alarm hack",
	settings = { groupChips() },
	defaults = groupDefaults(true, true, true, true, true),
	status = function(c) return c.enabled and (finished > 0 and (finished .. " finished") or "ready") or "" end,
	start = function(c) holdCfg = c end,
})

-- INSTANT PROMPTS ------------------------------------------------------------------------------------------------------------------
local quickCfg
local saved = setmetatable({}, { __mode = "k" }) -- prompt -> { ht, los }
local function quick(p)
	if not saved[p] then saved[p] = { ht = p:GetAttribute("RRHoldTime"), los = p.RequiresLineOfSight, hold = p.HoldDuration } end
	p:SetAttribute("RRHoldTime", 0)
	p.HoldDuration = 0
	if quickCfg.noWalls then p.RequiresLineOfSight = false end
end
local function restoreQuick()
	for p, o in pairs(saved) do
		pcall(function()
			p:SetAttribute("RRHoldTime", o.ht) -- the game's fitHold then sets HoldDuration back itself
			if o.ht == nil then p.HoldDuration = o.hold end
			p.RequiresLineOfSight = o.los
		end)
	end
	table.clear(saved)
end

Features.add({
	id = "quick", page = "heist", section = "Prompts", name = "Instant prompts",
	desc = "No hold time on the groups you pick",
	long = "Sets the game's RRHoldTime to 0, so prompts fire the moment you press. Some actions are timed by the server too: if one stops working with this on, leave that group to Hold for me instead.",
	keywords = "instant quick prompt hold fast",
	settings = { groupChips(), { key = "noWalls", type = "toggle", name = "Use through walls", default = false } },
	defaults = groupDefaults(true, false, false, false, false),
	status = function(c)
		if not c.enabled then return "" end
		local n = 0
		for _ in pairs(saved) do n = n + 1 end
		return n .. " sped up"
	end,
	start = function(c) quickCfg = c end,
	onToggle = function(on) if not on then restoreQuick() end end,
	stop = restoreQuick,
})

-- AUTO INTERACT --------------------------------------------------------------------------------------------------------------------
local autoCfg
local shown = setmetatable({}, { __mode = "k" })
local lastTry = setmetatable({}, { __mode = "k" })
local pressed = 0

local function autoScan()
	if not autoCfg.enabled then return end
	local now = os.clock()
	for p in pairs(shown) do
		if p.Parent and inGroups(autoCfg, p) and not Prompts.isBusy(p) and (now - (lastTry[p] or 0)) > autoCfg.cooldown
			and p.ActionText ~= "Close" and not Rob.PromptBlocked(p) then
			lastTry[p] = now
			pressed = pressed + 1
			Prompts.press(p)
		end
	end
end

Features.add({
	id = "autopress", page = "heist", section = "Prompts", name = "Auto interact",
	desc = "Presses prompts for you as you walk by",
	long = "Presses the prompt in front of you as soon as it shows, holding it for its full time. Skips prompts you can't use (missing item, Criminal only) and never closes doors.",
	keywords = "auto loot press interact farm",
	settings = {
		groupChips(),
		{ key = "cooldown", type = "slider", name = "Retry the same prompt after", min = 0.5, max = 10, step = 0.5, suffix = " s", default = 2 },
	},
	defaults = groupDefaults(true, false, false, false, false),
	status = function(c) return c.enabled and (pressed .. " pressed") or "" end,
	start = function(c)
		autoCfg = c
		Scheduler.heartbeat("autopress", autoScan, 5)
	end,
})

-- shared prompt events ------------------------------------------------------------------------------------------------------------
local function onShown(p)
	shown[p] = true
	if quickCfg and quickCfg.enabled and inGroups(quickCfg, p) then pcall(quick, p) end
end

maid:give(PPS.PromptShown:Connect(onShown))
maid:give(PPS.PromptHidden:Connect(function(p) shown[p] = nil end))
maid:give(PPS.PromptButtonHoldBegan:Connect(function(p, plr)
	if plr ~= lp or Prompts.isBusy(p) then return end
	began[p] = os.clock()
	triggered[p] = nil
end))
maid:give(PPS.PromptTriggered:Connect(function(p, plr)
	if plr == lp then triggered[p] = true end
end))
maid:give(PPS.PromptButtonHoldEnded:Connect(function(p, plr)
	if plr ~= lp or Prompts.isBusy(p) then return end
	local t0 = began[p]
	began[p] = nil
	if not (t0 and holdCfg and holdCfg.enabled and inGroups(holdCfg, p)) then return end
	if triggered[p] or p.HoldDuration <= 0 then return end
	if os.clock() - t0 >= p.HoldDuration then return end -- held long enough already
	Prompts.press(p, function(ok) if ok then finished = finished + 1 end end)
end))

Features.onUnload(function()
	maid:clean()
	restoreQuick()
end)

return true
