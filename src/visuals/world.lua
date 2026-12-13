-- World tags: loot ESP and store tags. Both are screen labels placed from world positions every frame; the lists are rebuilt 3x a second.
--   Loot ESP    every instance tagged "RRLootNode" (containers, cash piles, safes, registers) and "RRPickup" (dropped items). A node whose
--               "RRLootPrompt" is disabled (already emptied) is skipped. Names come from the model name (LootNode_BankCash2 -> "Bank Cash").
--   Store tags  one label per folder under Workspace.LootyMap.Lots (jewelry1, minimarket2, weaponshop1, ...):
--                 doors   instances tagged "RRDoor" inside the lot, with their "RROpen" attribute  -> "2/5 doors open"
--                 loot    RRLootNode nodes inside the lot that still have an enabled prompt
--               The tag reads OPEN when at least one door of the lot has RROpen = true, CLOSED when it has doors and none are open, and shows no
--               state when the lot has no tagged doors. RROpen is the door-mover attribute InteractFxClient animates; it is NOT confirmed to
--               mean "this shop is open for business". Only lots that are streamed in (StreamingEnabled) can be tagged.
local CS = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Pick = __import("combat/pick")
local Rob = __import("game/rob")

local World = {
	LootOn = false, LootDist = 250, ValuablesOnly = false, Pickups = true, Filter = "",
	StoresOn = false, StoreDist = 3000,
	DoorsOn = false, DoorDist = 70,
	TextSize = 13,
	LootColor = Color3.fromRGB(235, 238, 245), ValueColor = Color3.fromRGB(255, 205, 90), PickupColor = Color3.fromRGB(130, 220, 255),
	OpenColor = Color3.fromRGB(110, 225, 150), ClosedColor = Color3.fromRGB(255, 120, 120), UsableColor = Color3.fromRGB(255, 205, 90), StoreColor = Color3.fromRGB(190, 196, 210),
	Info = "off",
}

local VALUE_WORDS = { "cash", "gold", "jewel", "diamond", "vault", "safe", "bank", "register", "gem", "atm", "money", "ring", "watch" }

local function pretty(n)
	n = n:gsub("^LootNode_", ""):gsub("^Container_", ""):gsub("^Editor_", "")
	n = n:gsub("_%d+$", ""):gsub("%d+$", ""):gsub("_", " ")
	n = n:gsub("(%l)(%u)", "%1 %2")
	if n == "" then return "Loot" end
	return n
end

local function prettyLot(n)
	n = n:gsub("_", " "):gsub("(%a)(%d)", "%1 %2")
	return (n:sub(1, 1):upper() .. n:sub(2))
end

local function isValuable(name)
	local l = name:lower()
	for _, w in ipairs(VALUE_WORDS) do if l:find(w, 1, true) then return true end end
	return false
end

local function posOf(inst)
	if inst:IsA("Model") then
		local ok, cf = pcall(inst.GetPivot, inst)
		return ok and cf.Position or nil
	elseif inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Attachment") then
		return inst.WorldPosition
	end
	local p = inst:FindFirstChildWhichIsA("BasePart", true)
	return p and p.Position or nil
end

local function lotsFolder()
	local m = workspace:FindFirstChild("LootyMap")
	return m and m:FindFirstChild("Lots")
end

-- the lot (direct child of Lots) an instance sits in, cached
local lotCache = setmetatable({}, { __mode = "k" })
local function lotOf(inst, lots)
	local c = lotCache[inst]
	if c ~= nil then return c or nil end
	local cur, found = inst, false
	while cur and cur.Parent do
		if cur.Parent == lots then found = cur; break end
		cur = cur.Parent
	end
	lotCache[inst] = found
	return found or nil
end

local centroid = setmetatable({}, { __mode = "k" }) -- lot -> { pos, t }
local function lotCenter(lot, now)
	local c = centroid[lot]
	if c and now - c.t < 10 then return c.pos end
	local sum, n = Vector3.zero, 0
	for _, ch in ipairs(lot:GetChildren()) do
		local p = posOf(ch)
		if p then sum = sum + p; n = n + 1 end
	end
	local pos = n > 0 and sum / n or nil
	centroid[lot] = { pos = pos, t = now }
	return pos
end


-- a door's prompts (RRDoorUse / RRDoorPick / RRDoorBreak ...), cached 10 s per door
local doorPrompts = setmetatable({}, { __mode = "k" })
local ACTION = { RRDoorUse = "Use", RRDoorPick = "Pick", RRDoorBreak = "Break" }
local function promptsOf(d, now)
	local c = doorPrompts[d]
	if c and now - c.t < 10 then return c.list end
	local list = {}
	for _, x in ipairs(d:GetDescendants()) do
		if x:IsA("ProximityPrompt") and ACTION[x.Name] then list[#list + 1] = x end
	end
	doorPrompts[d] = { t = now, list = list }
	return list
end
-- "Use  |  Pick: needs Lockpick  |  Break: Criminal only", and whether any of them works for you
local function doorActions(d, now)
	local parts, any = {}, false
	for _, p in ipairs(promptsOf(d, now)) do
		if p.Parent then
			local why = Rob.PromptBlocked(p)
			if why ~= "disabled" then
				if why then parts[#parts + 1] = ACTION[p.Name] .. ": " .. why
				else parts[#parts + 1] = ACTION[p.Name]; any = true end
			end
		end
	end
	return table.concat(parts, "  |  "), any
end

local items = {}
local gui, conn, scanning
local pool = {}

local function label(i)
	local l = pool[i]
	if l then return l end
	l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0.5); l.BackgroundColor3 = Color3.fromRGB(14, 15, 19); l.BackgroundTransparency = 0.22; l.BorderSizePixel = 0
	l.AutomaticSize = Enum.AutomaticSize.XY; l.Size = UDim2.fromOffset(0, 0)
	l.Font = Enum.Font.BuilderSansBold; l.TextSize = World.TextSize; l.RichText = false; l.Visible = false; l.ZIndex = 3; l.Parent = gui
	Instance.new("UICorner", l).CornerRadius = UDim.new(0, 4)
	local pad = Instance.new("UIPadding", l)
	pad.PaddingLeft = UDim.new(0, 7); pad.PaddingRight = UDim.new(0, 7); pad.PaddingTop = UDim.new(0, 3); pad.PaddingBottom = UDim.new(0, 3)
	local st = Instance.new("UIStroke"); st.Thickness = 1; st.Transparency = 0.45; st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; st.Parent = l
		pool[i] = { l = l, st = st }
	return pool[i]
end

local function scan()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local now = os.clock()
	local me = cam.CFrame.Position
	local out = {}
	local lots = (World.StoresOn) and lotsFolder() or nil
	local stats = {} -- lot -> { doors, open, loot }
	local function stat(lot) local s = stats[lot]; if not s then s = { doors = 0, open = 0, loot = 0 }; stats[lot] = s end; return s end

	local needNodes = World.LootOn or World.StoresOn
	if needNodes then
		local filter = World.Filter ~= "" and World.Filter:lower() or nil
		for _, node in ipairs(CS:GetTagged("RRLootNode")) do
			local at = node:FindFirstChild("RRLootPromptAt")
			local p = at and at:FindFirstChild("RRLootPrompt")
			if not (p and not p.Enabled) then
				if lots then local lot = lotOf(node, lots); if lot then stat(lot).loot = stat(lot).loot + 1 end end
				if World.LootOn then
					local pos = posOf(node)
					if pos and (pos - me).Magnitude <= World.LootDist then
						local name = pretty(node.Name)
						local val = isValuable(node.Name)
						if (not World.ValuablesOnly or val) and (not filter or name:lower():find(filter, 1, true)) then
							out[#out + 1] = { pos = pos, base = name, color = val and World.ValueColor or World.LootColor }
						end
					end
				end
			end
		end
		if World.LootOn and World.Pickups then
			for _, node in ipairs(CS:GetTagged("RRPickup")) do
				local pos = posOf(node)
				if pos and (pos - me).Magnitude <= World.LootDist then
					out[#out + 1] = { pos = pos, base = pretty(node.Name), color = World.PickupColor }
				end
			end
		end
	end

	if lots or World.DoorsOn then
		for _, d in ipairs(CS:GetTagged("RRDoor")) do
			local isOpen = d:GetAttribute("RROpen") == true
			local lot = lots and lotOf(d, lots)
			if lot then
				local s = stat(lot)
				s.doors = s.doors + 1
				if isOpen then s.open = s.open + 1 end
			end
			if World.DoorsOn then
				local pos = posOf(d)
				if pos and (pos - me).Magnitude <= World.DoorDist then
					local acts, any = doorActions(d, now)
					local col = isOpen and World.OpenColor or (any and World.UsableColor or World.ClosedColor)
					out[#out + 1] = { pos = pos, base = (isOpen and "DOOR open" or "DOOR closed") .. (acts ~= "" and ("  |  " .. acts) or ""), color = col }
				end
			end
		end
	end
	if lots then
		for _, lot in ipairs(lots:GetChildren()) do
			local pos = lotCenter(lot, now)
			if pos and (pos - me).Magnitude <= World.StoreDist then
				local s = stats[lot] or { doors = 0, open = 0, loot = 0 }
				local state, col = "", World.StoreColor
				local detail = {}
				if s.doors > 0 then
					state = s.open > 0 and "OPEN  " or "CLOSED  "
					col = s.open > 0 and World.OpenColor or World.ClosedColor
					detail[#detail + 1] = ("%d/%d doors open"):format(s.open, s.doors)
				end
				if s.loot > 0 then detail[#detail + 1] = s.loot .. " loot" end
				out[#out + 1] = { pos = pos + Vector3.new(0, 12, 0), base = state .. prettyLot(lot.Name) .. (#detail > 0 and ("  |  " .. table.concat(detail, "  |  ")) or ""), color = col, store = true }
			end
		end
	end
	items = out
end

local function render()
	if not gui then return end
	local cam = workspace.CurrentCamera
	if not cam then return end
	local cp = cam.CFrame.Position
	local n = 0
	for _, it in ipairs(items) do
		local sp, on = cam:WorldToViewportPoint(it.pos)
		if on and sp.Z > 0 then
			n = n + 1
			local e = label(n)
			local l = e.l
			local d = (it.pos - cp).Magnitude
			local dq = d < 100 and math.floor(d) or math.floor(d / 5) * 5
			local text = it.base .. "  " .. dq .. "m"
			if l.Text ~= text then l.Text = text end
			if l.TextColor3 ~= it.color then l.TextColor3 = it.color; e.st.Color = it.color end
			if l.TextSize ~= World.TextSize then l.TextSize = World.TextSize end
			l.Position = UDim2.fromOffset(math.floor(sp.X + .5), math.floor(sp.Y + .5))
			if not l.Visible then l.Visible = true end
		end
	end
	for i = n + 1, #pool do if pool[i].l.Visible then pool[i].l.Visible = false end end
end

local function anyOn() return World.LootOn or World.StoresOn or World.DoorsOn end

function World.Start()
	if gui then return end
	gui = Instance.new("ScreenGui")
	gui.Name = tostring(math.random(1e6, 9e6)); gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 3
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Pick.GuiParent()
	scanning = true
	task.spawn(function()
		while scanning do
			if anyOn() then
				local ok, err = pcall(scan)
				if not ok and World.Info ~= "error" then World.Info = "error"; warn("[world] " .. tostring(err)) end
			elseif #items > 0 then items = {} end
			task.wait(0.75)
		end
	end)
	conn = RunService.RenderStepped:Connect(function()
		local ok, err = pcall(render)
		if not ok and World.Info ~= "error" then World.Info = "error"; warn("[world] " .. tostring(err)) end
	end)
end

function World.Status()
	return ("%d labels | loot %s | stores %s | doors %s"):format(#items, World.LootOn and "on" or "off", World.StoresOn and "on" or "off", World.DoorsOn and "on" or "off")
end

function World.Destroy()
	scanning = false
	World.LootOn, World.StoresOn, World.DoorsOn = false, false, false
	if conn then pcall(function() conn:Disconnect() end); conn = nil end
	if gui then pcall(function() gui:Destroy() end); gui = nil end
	pool, items = {}, {}
end

return World
