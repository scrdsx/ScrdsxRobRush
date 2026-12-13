-- Teleports and gun spots.
--   Click teleport   hold a key and click: you go where the mouse points
--   Teleport         buttons: nearest loot / valuable / weapon shop / ammo refill / any store, save a spot and escape back to it
--   Gun spots        tags weapon-shop lots (Workspace.LootyMap.Lots/weaponshop*) and the ammo-refill / police-equipment prompts
-- "Glide" moves you there at a set speed instead of in one jump; the anti-cheat checks position, so a glide trips it less than an
-- instant jump. Both can pause your actions (see Anti-cheat watcher).
local U = __import("core/util")
local Features = __import("core/features")
local Scheduler = __import("core/scheduler")
local Keys = __import("core/keys")
local State = __import("core/state")
local Maid = __import("core/maid")
local Rob = __import("game/rob")
local Theme = __import("ui/theme")

local lp = U.lp
local maid = Maid.new()
local tpCfg

local function root()
	local ch = lp.Character
	local h = ch and ch:FindFirstChildOfClass("Humanoid")
	return ch and ch:FindFirstChild("HumanoidRootPart"), h
end

-- MOVE THERE -------------------------------------------------------------------------------------------------------------------------
local glide -- active glide: { goal, done }
local function teleport(pos, why)
	local r, h = root()
	if not (r and h and h.Health > 0) then State.notify("No character to move", "warn"); return end
	if h.SeatPart then h.Sit = false end
	local goal = pos + Vector3.new(0, 3, 0)
	if tpCfg.method == "Instant" then
		r.CFrame = CFrame.new(goal) * (r.CFrame - r.Position)
		r.AssemblyLinearVelocity = Vector3.zero
	else
		glide = { goal = goal }
	end
	if why then State.notify("Teleport: " .. why, "good", 2) end
end

Scheduler.heartbeat("tp.glide", function(dt)
	if not glide then return end
	local r, h = root()
	if not (r and h and h.Health > 0) then glide = nil; return end
	glide.parts = glide.parts or {}
	-- walls would stop a glide: no collision while it runs (put back when it ends)
	for _, p in ipairs(lp.Character:GetChildren()) do
		if p:IsA("BasePart") and p.CanCollide then glide.parts[p] = true; p.CanCollide = false end
	end
	local d = glide.goal - r.Position
	local step = tpCfg.glideSpeed * math.min(dt, 0.1)
	r.AssemblyLinearVelocity = Vector3.zero
	if d.Magnitude > step then
		r.CFrame = r.CFrame + d.Unit * step
		return
	end
	r.CFrame = CFrame.new(glide.goal) * (r.CFrame - r.Position)
	for p in pairs(glide.parts) do pcall(function() p.CanCollide = true end) end
	glide = nil
end)

-- PLACES ---------------------------------------------------------------------------------------------------------------------------
local function lots()
	local m = workspace:FindFirstChild("LootyMap")
	return m and m:FindFirstChild("Lots")
end
local function lotCenter(lot)
	local sum, n = Vector3.zero, 0
	for _, ch in ipairs(lot:GetChildren()) do
		local p = Rob.PosOf(ch)
		if p then sum = sum + p; n = n + 1 end
	end
	return n > 0 and sum / n or nil
end
local function prettyLot(n)
	n = n:gsub("_", " "):gsub("(%a)(%d)", "%1 %2")
	return (n:sub(1, 1):upper() .. n:sub(2))
end

local function nearest(list)
	local r = root()
	if not r then return nil end
	local best, bd
	for _, p in ipairs(list) do
		local d = (p.pos - r.Position).Magnitude
		if not bd or d < bd then best, bd = p, d end
	end
	return best
end

local VALUE_WORDS = { "cash", "gold", "jewel", "diamond", "vault", "safe", "bank", "register", "gem", "atm", "money", "ring", "watch" }
local function lootSpots(valuableOnly)
	local out = {}
	for _, node in ipairs(U.CS:GetTagged("RRLootNode")) do
		local at = node:FindFirstChild("RRLootPromptAt", true)
		local p = at and at:FindFirstChild("RRLootPrompt")
		if p and p.Enabled then
			local ok = true
			if valuableOnly then
				ok = false
				local l = node.Name:lower()
				for _, w in ipairs(VALUE_WORDS) do if l:find(w, 1, true) then ok = true; break end end
			end
			if ok then out[#out + 1] = { pos = at.WorldPosition, name = node.Name } end
		end
	end
	return out
end

-- gun spots: weapon-shop lots + ammo refill / police equipment prompts (searched once, then cached)
local gunCache, gunAt = nil, 0
local function gunSpots(force)
	if gunCache and not force and os.clock() - gunAt < 30 then return gunCache end
	local out = {}
	local l = lots()
	if l then
		for _, lot in ipairs(l:GetChildren()) do
			local n = lot.Name:lower()
			if n:find("weapon", 1, true) or n:find("gun", 1, true) or n:find("ammo", 1, true) then
				local c = lotCenter(lot)
				if c then out[#out + 1] = { pos = c, name = prettyLot(lot.Name), kind = "shop" } end
			end
		end
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("ProximityPrompt") and (d.Name == "RRRefillAmmo" or d.Name == "RRCopEquip") then
			local pos = Rob.PosOf(d.Parent)
			if pos then out[#out + 1] = { pos = pos, name = d.Name == "RRRefillAmmo" and "Ammo refill" or "Police equipment", kind = "prompt" } end
		end
	end
	gunCache, gunAt = out, os.clock()
	return out
end

local function storeNames()
	local out = {}
	local l = lots()
	if l then for _, lot in ipairs(l:GetChildren()) do out[#out + 1] = prettyLot(lot.Name) end end
	table.sort(out)
	return out
end
local function storeByName(name)
	local l = lots()
	if not l then return nil end
	for _, lot in ipairs(l:GetChildren()) do
		if prettyLot(lot.Name) == name then return lotCenter(lot) end
	end
	return nil
end

local saved
local function go(list, what)
	local p = nearest(list)
	if not p then State.notify("No " .. what .. " found nearby (only streamed-in parts of the map are known)", "warn"); return end
	teleport(p.pos, p.name or what)
end

Features.add({
	id = "teleport", page = "movement", section = "Teleport", name = "Teleport", toggle = false,
	desc = "Jump to loot, stores, guns, or back to safety",
	long = "Instant jumps there in one go; Glide flies you there at the speed you set and goes through walls (gentler on the anti-cheat). Save a spot before a robbery, then Escape takes you back.",
	keywords = "teleport tp escape safe loot store gun shop",
	settings = {
		{ key = "method", type = "choice", name = "Method", options = { "Glide", "Instant" }, default = "Glide" },
		{ key = "glideSpeed", type = "slider", name = "Glide speed", min = 20, max = 400, step = 10, suffix = " studs/s", default = 90 },
		{ type = "button", name = "Nearest loot", run = function() go(lootSpots(false), "loot") end },
		{ type = "button", name = "Nearest valuable loot", run = function() go(lootSpots(true), "valuable loot") end },
		{ type = "button", name = "Nearest gun spot", run = function() go(gunSpots(), "weapon shop / ammo") end },
		{ key = "store", type = "choice", name = "Store", options = storeNames, default = "" },
		{ type = "button", name = "Go to store", run = function(c)
			local p = storeByName(c.store)
			if p then teleport(p, c.store) else State.notify("Pick a store first", "warn") end
		end },
		{ type = "button", name = "Save this spot", run = function()
			local r = root()
			if r then saved = r.Position; State.notify("Spot saved", "good", 2) end
		end },
		{ type = "button", name = "Escape to saved spot", run = function()
			if saved then teleport(saved, "escape") else State.notify("Save a spot first", "warn") end
		end },
		{ key = "escapeKey", type = "keybind", name = "Escape key", default = "None" },
		{ key = "stopKey", type = "keybind", name = "Cancel glide key", default = "None" },
	},
	status = function() return glide and "gliding" or (saved and "spot saved" or "") end,
	start = function(c)
		tpCfg = c
		maid:give(U.UIS.InputBegan:Connect(function(input, gpe)
			if gpe or Keys.typing() then return end
			if Keys.matches(input, c.escapeKey) then
				if saved then teleport(saved, "escape") end
			elseif Keys.matches(input, c.stopKey) and glide then
				for p in pairs(glide.parts or {}) do pcall(function() p.CanCollide = true end) end
				glide = nil
			end
		end))
	end,
})

Features.add({
	id = "clicktp", page = "movement", section = "Teleport", name = "Click teleport",
	desc = "Hold a key and click to go there",
	keywords = "click tp teleport mouse",
	settings = {
		{ key = "key", type = "keybind", name = "Hold this and click", default = "LeftControl" },
	},
	start = function(c)
		maid:give(U.UIS.InputBegan:Connect(function(input, gpe)
			if not c.enabled or gpe or State.menuOpen then return end
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 or not Keys.isDown(c.key) then return end
			local cam = workspace.CurrentCamera
			local m = U.UIS:GetMouseLocation()
			local ray = cam:ViewportPointToRay(m.X, m.Y)
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { lp.Character }
			local hit = workspace:Raycast(ray.Origin, ray.Direction * 2000, params)
			if hit then teleport(hit.Position) end
		end))
	end,
})

-- GUN SPOT TAGS ----------------------------------------------------------------------------------------------------------------------
local tagFolder
local tags = {}
local function clearTags()
	for _, t in pairs(tags) do pcall(t.Destroy, t) end
	table.clear(tags)
	if tagFolder then tagFolder:Destroy(); tagFolder = nil end
end
local function drawTags()
	clearTags()
	tagFolder = U.new("Folder", { Name = tostring(math.random(1e6, 9e6)), Parent = U.guiParent() })
	for _, s in ipairs(gunSpots(true)) do
		local a = U.new("Attachment", { Name = "ScrdsxGun", WorldPosition = s.pos + Vector3.new(0, 6, 0), Parent = workspace.Terrain })
		local bb = U.new("BillboardGui", { AlwaysOnTop = true, LightInfluence = 0, Size = UDim2.fromOffset(220, 40), Adornee = a, Parent = tagFolder })
		U.new("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Theme.bold, TextSize = 14, RichText = true,
			TextStrokeTransparency = 0.4, TextColor3 = Color3.new(1, 1, 1), Text = ('<font color="#%s">⌖ %s</font>'):format(U.hex(Theme.c.grad1), s.name), Parent = bb })
		tags[#tags + 1] = a
		tags[#tags + 1] = bb
	end
end

Features.add({
	id = "gunspots", page = "heist", section = "Guns", name = "Gun spots",
	desc = "Weapon shops, ammo refills, police gear",
	long = "Marks every weapon shop and every ammo-refill / police-equipment point on the map. Guns come from robbing weapon shops (their loot) and, for Police, the equipment point. Use Teleport > Nearest gun spot to get there.",
	keywords = "gun weapon shop ammo armory police",
	status = function(c) return c.enabled and (#(gunCache or {}) .. " spots") or "" end,
	onToggle = function(on) if on then drawTags() else clearTags() end end,
	stop = clearTags,
})

Features.onUnload(function()
	maid:clean()
	if glide then for p in pairs(glide.parts or {}) do pcall(function() p.CanCollide = true end) end end
	glide = nil
end)

return true
