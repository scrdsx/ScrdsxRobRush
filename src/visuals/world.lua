-- World tags: loot, stores, doors. Each tag is a BillboardGui, so the ENGINE places it every frame (no per-frame Lua at all);
-- the lists are rebuilt once a second and only nearby things get a tag.
--   Loot    instances tagged RRLootNode whose RRLootPrompt is still enabled (not emptied), plus dropped items tagged RRPickup
--   Stores  one tag per folder under Workspace.LootyMap.Lots: doors open / total (RRDoor + RROpen) and loot left
--   Doors   every RRDoor nearby, with each of its prompts (Use / Lockpick / Break), its hold time, and why you can't use it
--           (needs an item from RRNeedItem, Criminal only) - read the same way the game's own fitHold reads them
-- Only streamed-in parts of the map can be tagged (the game uses StreamingEnabled).
local U = __import("core/util")
local Features = __import("core/features")
local Scheduler = __import("core/scheduler")
local Rob = __import("game/rob")
local Theme = __import("ui/theme")

local CS = U.CS
local new = U.new
local folder -- holds every billboard and anchor

local function ensureFolder()
	if not (folder and folder.Parent) then folder = new("Folder", { Name = tostring(math.random(1e6, 9e6)), Parent = U.guiParent() }) end
end

-- TAG POOL -------------------------------------------------------------------------------------------------------------------------
local function makeTag()
	ensureFolder()
	local bb = new("BillboardGui", { AlwaysOnTop = true, LightInfluence = 0, Size = UDim2.fromOffset(320, 90), ResetOnSpawn = false,
		ClipsDescendants = false, Parent = folder })
	local plate = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY, BackgroundColor3 = Color3.fromRGB(14, 13, 12), BackgroundTransparency = 0.22, BorderSizePixel = 0, Parent = bb },
		{ U.corner(6), U.pad(8, 8, 4, 4) })
	local st = U.stroke(Color3.new(1, 1, 1), 0.8); st.Parent = plate
	local l = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), AutomaticSize = Enum.AutomaticSize.XY, RichText = true,
		Font = Theme.semi, TextSize = 13, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Center, Text = "", Parent = plate })
	return { bb = bb, plate = plate, stroke = st, label = l }
end

-- a set of tags keyed by world object; sync(list) creates / updates / frees in one pass
local function tagSet()
	local tags = {}
	local set = { tags = tags }
	function set.sync(list) -- list: { [key] = { adornee, text, color, size } }
		for key, t in pairs(tags) do
			if not list[key] then t.bb:Destroy(); tags[key] = nil end
		end
		for key, d in pairs(list) do
			local t = tags[key]
			if not t then t = makeTag(); tags[key] = t end
			if t.bb.Adornee ~= d.adornee then t.bb.Adornee = d.adornee end
			if t.label.Text ~= d.text then t.label.Text = d.text end
			if t.label.TextSize ~= d.size then t.label.TextSize = d.size end
			if t.stroke.Color ~= d.color then t.stroke.Color = d.color; t.stroke.Transparency = 0.45 end
			if t.bb.StudsOffsetWorldSpace ~= (d.offset or Vector3.zero) then t.bb.StudsOffsetWorldSpace = d.offset or Vector3.zero end
		end
	end
	function set.clear()
		for key, t in pairs(tags) do t.bb:Destroy(); tags[key] = nil end
	end
	function set.count()
		local n = 0
		for _ in pairs(tags) do n = n + 1 end
		return n
	end
	return set
end

local function hex(c) return "#" .. U.hex(c) end
local function sub(s) return ('<font size="11" color="#b4aea4">%s</font>'):format(s) end

-- something a billboard can sit on
local function anchorOf(inst)
	if inst:IsA("BasePart") or inst:IsA("Attachment") then return inst end
	if inst:IsA("Model") and inst.PrimaryPart then return inst.PrimaryPart end
	return inst:FindFirstChildWhichIsA("BasePart", true)
end

-- LOOT -----------------------------------------------------------------------------------------------------------------------------
local VALUE_WORDS = { "cash", "gold", "jewel", "diamond", "vault", "safe", "bank", "register", "gem", "atm", "money", "ring", "watch" }
local function pretty(n)
	n = n:gsub("^LootNode_", ""):gsub("^Container_", ""):gsub("^Editor_", ""):gsub("_%d+$", ""):gsub("%d+$", ""):gsub("_", " ")
	n = n:gsub("(%l)(%u)", "%1 %2")
	return n ~= "" and n or "Loot"
end
local function valuable(name)
	local l = name:lower()
	for _, w in ipairs(VALUE_WORDS) do if l:find(w, 1, true) then return true end end
	return false
end
local function lootPrompt(node)
	local at = node:FindFirstChild("RRLootPromptAt", true)
	return at and at:FindFirstChild("RRLootPrompt")
end

local loot = tagSet()
local lootCfg
local function scanLoot()
	local me = Rob.MyRoot()
	if not me then return end
	local myPos = me.Position
	local found = {}
	local filter = (lootCfg.filter or ""):lower()
	local function consider(node, isPickup)
		local p = not isPickup and lootPrompt(node)
		if p and not p.Enabled then return end -- emptied
		local pos = Rob.PosOf(node)
		if not pos then return end
		local d = (pos - myPos).Magnitude
		if d > lootCfg.maxDist then return end
		local name = pretty(node.Name)
		local val = valuable(name)
		if lootCfg.valuablesOnly and not val and not isPickup then return end
		if filter ~= "" and not name:lower():find(filter, 1, true) then return end
		local col = isPickup and lootCfg.pickupColor or (val and lootCfg.valueColor or lootCfg.color)
		found[#found + 1] = { key = node, d = d, adornee = (p and p.Parent) or anchorOf(node), color = col,
			text = ('<font color="%s">%s</font>  %s'):format(hex(col), name, sub(math.floor(d) .. "m")), size = lootCfg.textSize }
	end
	for _, n in ipairs(CS:GetTagged("RRLootNode")) do consider(n, false) end
	if lootCfg.pickups then for _, n in ipairs(CS:GetTagged("RRPickup")) do consider(n, true) end end
	table.sort(found, function(a, b) return a.d < b.d end)
	local list = {}
	for i = 1, math.min(#found, lootCfg.maxTags) do
		local f = found[i]
		if f.adornee then list[f.key] = f end
	end
	loot.sync(list)
end

-- STORES ---------------------------------------------------------------------------------------------------------------------------
local function lots()
	local m = workspace:FindFirstChild("LootyMap")
	return m and m:FindFirstChild("Lots")
end
local lotOfCache = setmetatable({}, { __mode = "k" })
local function lotOf(inst, lotsF)
	local c = lotOfCache[inst]
	if c ~= nil then return c or nil end
	local cur, hit = inst, false
	while cur and cur.Parent do
		if cur.Parent == lotsF then hit = cur; break end
		cur = cur.Parent
	end
	lotOfCache[inst] = hit
	return hit or nil
end
local function prettyLot(n)
	n = n:gsub("_", " "):gsub("(%a)(%d)", "%1 %2")
	return (n:sub(1, 1):upper() .. n:sub(2))
end

local anchors = {} -- lot -> Attachment at its centre (Terrain child, client only)
local function lotAnchor(lot)
	local a = anchors[lot]
	if a and a.Parent then return a end
	local sum, n = Vector3.zero, 0
	for _, ch in ipairs(lot:GetChildren()) do
		local p = Rob.PosOf(ch)
		if p then sum = sum + p; n = n + 1 end
	end
	if n == 0 then return nil end
	a = new("Attachment", { Name = "ScrdsxLot", WorldPosition = sum / n + Vector3.new(0, 10, 0), Parent = workspace.Terrain })
	anchors[lot] = a
	return a
end

local stores = tagSet()
local storeCfg
local function scanStores()
	local lotsF = lots()
	local me = Rob.MyRoot()
	if not (lotsF and me) then stores.sync({}); return end
	local info = {}
	local function rec(lot)
		local r = info[lot]
		if not r then r = { doors = 0, open = 0, loot = 0 }; info[lot] = r end
		return r
	end
	for _, d in ipairs(CS:GetTagged("RRDoor")) do
		local lot = lotOf(d, lotsF)
		if lot then
			local r = rec(lot)
			r.doors = r.doors + 1
			if d:GetAttribute("RROpen") == true then r.open = r.open + 1 end
		end
	end
	for _, n in ipairs(CS:GetTagged("RRLootNode")) do
		local lot = lotOf(n, lotsF)
		if lot then
			local p = lootPrompt(n)
			if not p or p.Enabled then rec(lot).loot = rec(lot).loot + 1 end
		end
	end
	local list = {}
	for _, lot in ipairs(lotsF:GetChildren()) do
		local a = lotAnchor(lot)
		if a then
			local d = (a.WorldPosition - me.Position).Magnitude
			if d <= storeCfg.maxDist then
				local r = info[lot] or { doors = 0, open = 0, loot = 0 }
				local state, col
				if r.doors == 0 then state, col = "", storeCfg.color
				elseif r.open > 0 then state, col = "OPEN", storeCfg.openColor
				else state, col = "CLOSED", storeCfg.closedColor end
				local line2 = {}
				if r.doors > 0 then line2[#line2 + 1] = ("%d/%d doors open"):format(r.open, r.doors) end
				line2[#line2 + 1] = r.loot .. " loot"
				line2[#line2 + 1] = math.floor(d) .. "m"
				list[lot] = { adornee = a, color = col, size = storeCfg.textSize,
					text = ('<b>%s</b>%s\n%s'):format(prettyLot(lot.Name), state ~= "" and ('  <font color="%s">%s</font>'):format(hex(col), state) or "",
						sub(table.concat(line2, "  ·  "))) }
			end
		end
	end
	stores.sync(list)
end

-- DOORS ----------------------------------------------------------------------------------------------------------------------------
local ACTION = { RRDoorUse = "Use", RRDoorPick = "Lockpick", RRDoorBreak = "Break", RRGatePrompt = "Gate" }
local doorPrompts = setmetatable({}, { __mode = "k" })
local function promptsOf(d)
	local c = doorPrompts[d]
	if c and os.clock() - c.t < 15 then return c.list end
	local list = {}
	for _, x in ipairs(d:GetDescendants()) do
		if x:IsA("ProximityPrompt") and ACTION[x.Name] then list[#list + 1] = x end
	end
	doorPrompts[d] = { t = os.clock(), list = list }
	return list
end

local doors = tagSet()
local doorCfg
local GOOD, BAD, OPEN = Color3.fromRGB(110, 214, 150), Color3.fromRGB(236, 96, 104), Color3.fromRGB(150, 150, 150)
local function scanDoors()
	local me = Rob.MyRoot()
	if not me then return end
	local list = {}
	for _, d in ipairs(CS:GetTagged("RRDoor")) do
		local pos = Rob.PosOf(d)
		local dist = pos and (pos - me.Position).Magnitude
		if dist and dist <= doorCfg.maxDist then
			local isOpen = d:GetAttribute("RROpen") == true
			local parts, any, anchor = {}, false, nil
			for _, p in ipairs(promptsOf(d)) do
				anchor = anchor or p.Parent
				if p.Parent and p.Enabled then
					local why = Rob.PromptBlocked(p)
					local hold = p.HoldDuration > 0 and (" " .. (math.floor(p.HoldDuration * 10 + 0.5) / 10) .. "s") or ""
					if why then
						parts[#parts + 1] = ('<font color="%s">%s: %s</font>'):format(hex(BAD), ACTION[p.Name], why)
					else
						any = true
						parts[#parts + 1] = ('<font color="%s">%s%s</font>'):format(hex(GOOD), ACTION[p.Name], hold)
					end
				end
			end
			if not (doorCfg.lockedOnly and isOpen) then
				local col = isOpen and OPEN or (any and GOOD or BAD)
				local head = ('<b>Door</b>  <font color="%s">%s</font>  %s'):format(hex(col), isOpen and "open" or "closed", sub(math.floor(dist) .. "m"))
				list[d] = { adornee = (anchor and anchorOf(anchor)) or anchorOf(d), color = col, size = doorCfg.textSize,
					text = #parts > 0 and (head .. "\n" .. table.concat(parts, "  ·  ")) or head }
			end
		end
	end
	for k, v in pairs(list) do if not v.adornee then list[k] = nil end end
	doors.sync(list)
end

-- FEATURES -------------------------------------------------------------------------------------------------------------------------

Features.add({
	id = "lootesp", page = "visuals", section = "World", name = "Loot ESP",
	desc = "Registers, safes, cases and dropped items",
	long = "Tags every loot spot that still has loot (emptied ones vanish), nearest first. Gold = valuables (cash, jewels, safes, registers ...).",
	keywords = "loot esp safe register cash items pickup",
	settings = {
		{ key = "maxDist", type = "slider", name = "Range", min = 25, max = 1000, step = 25, suffix = " studs", default = 250 },
		{ key = "maxTags", type = "slider", name = "Max tags", min = 10, max = 150, step = 5, default = 60 },
		{ type = "chips", name = "Show", keys = { { "valuablesOnly", "Valuables only" }, { "pickups", "Dropped items" } } },
		{ key = "filter", type = "text", name = "Name filter", placeholder = "e.g. safe", default = "" },
		{ key = "textSize", type = "slider", name = "Text size", min = 10, max = 18, step = 1, default = 13 },
		{ key = "color", type = "color", name = "Loot colour", default = Color3.fromRGB(235, 236, 240) },
		{ key = "valueColor", type = "color", name = "Valuables colour", default = Color3.fromRGB(245, 190, 70) },
		{ key = "pickupColor", type = "color", name = "Dropped items colour", default = Color3.fromRGB(120, 210, 255) },
	},
	defaults = { valuablesOnly = false, pickups = true },
	status = function(c) return c.enabled and (loot.count() .. " tagged") or "" end,
	start = function(c)
		lootCfg = c
		Scheduler.heartbeat("lootesp", function() if c.enabled then scanLoot() end end, 1)
	end,
	onToggle = function(on) if on then scanLoot() else loot.clear() end end,
	stop = function() loot.clear() end,
})

Features.add({
	id = "stores", page = "visuals", section = "World", name = "Store tags",
	desc = "Every store: open or closed, loot left",
	long = "One tag per store lot: OPEN when one of its doors is open, how many doors are open, and how much loot is left inside.",
	keywords = "store shop lot jewelry bank open closed",
	settings = {
		{ key = "maxDist", type = "slider", name = "Range", min = 100, max = 6000, step = 100, suffix = " studs", default = 3000 },
		{ key = "textSize", type = "slider", name = "Text size", min = 10, max = 20, step = 1, default = 14 },
		{ key = "openColor", type = "color", name = "Open colour", default = Color3.fromRGB(110, 214, 150) },
		{ key = "closedColor", type = "color", name = "Closed colour", default = Color3.fromRGB(236, 96, 104) },
		{ key = "color", type = "color", name = "No-door colour", default = Color3.fromRGB(190, 190, 200) },
	},
	status = function(c) return c.enabled and (stores.count() .. " stores") or "" end,
	start = function(c)
		storeCfg = c
		Scheduler.heartbeat("stores", function() if c.enabled then scanStores() end end, 1)
	end,
	onToggle = function(on) if on then scanStores() else stores.clear() end end,
	stop = function()
		stores.clear()
		for _, a in pairs(anchors) do pcall(a.Destroy, a) end
		table.clear(anchors)
	end,
})

Features.add({
	id = "doortags", page = "visuals", section = "World", name = "Door tags",
	desc = "What each door needs to open",
	long = "Tags nearby doors with each way in and its hold time. Red = you can't: the reason is what the game checks (the item it wants in your inventory, or Criminal only). Green = you can.",
	keywords = "door lockpick break open locked",
	settings = {
		{ key = "maxDist", type = "slider", name = "Range", min = 10, max = 250, step = 5, suffix = " studs", default = 60 },
		{ key = "lockedOnly", type = "toggle", name = "Closed doors only", default = false },
		{ key = "textSize", type = "slider", name = "Text size", min = 10, max = 18, step = 1, default = 12 },
	},
	status = function(c) return c.enabled and (doors.count() .. " doors") or "" end,
	start = function(c)
		doorCfg = c
		Scheduler.heartbeat("doortags", function() if c.enabled then scanDoors() end end, 2)
	end,
	onToggle = function(on) if on then scanDoors() else doors.clear() end end,
	stop = function()
		doors.clear()
		if folder then folder:Destroy(); folder = nil end
	end,
})

return true
