-- ESP v7 ("Slate" tags) for Rob Rush. Per fighter (players AND the RRNpcs civilians when enabled, see combat/units):
--   box / name plate (top line = role colour: Police blue, Criminal red, Civilian grey) / health + armor bars / weapon line /
--   flags (KNOCKED, DEAD, SURRENDER, IMMUNE, AIMING, SPRINT, CROUCH, RELOAD, WANTED, NPC) / skeleton / tracers / off-screen arrows.
-- Attribute names are from the 2026-12-13 dump: Player RRRole / RRWanted, Character Weapon / RRState / RRImmuneUntil / RRAiming /
-- RRSprint / RRCrouch / RRReloading, armor RRArmor + RRArmorMax (character or player). Cheap: GUI is made on first draw, every property is written only when it
-- changes, slow reads (line of sight, weapon, flags) run 4x a second per fighter.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local lp = Players.LocalPlayer
local V3 = Vector3.new
local Targets = __import("combat/targets")
local Rob = __import("game/rob")
local Units = __import("combat/units")

local ESP = {
	Enabled = false, BoxStyle = "Corners", Fill = false, Outline = true, Health = true, Armor = true, Names = true, Distance = true,
	Weapon = true, Flags = true, Skeleton = false, Tracers = false, TracerFrom = "Bottom", Arrows = true, ArrowRadius = 220,
	VisibleTint = true, ShowTeam = false, ShowNPCs = false, Fade = true, MaxDist = 1500, TextSize = 13,
	EnemyColor = Color3.fromRGB(255, 92, 110), TeamColor = Color3.fromRGB(110, 170, 255), VisibleColor = Color3.fromRGB(120, 230, 160),
	Info = "off",
}
ESP.BoxStyles = { "Corners", "Full", "Off" }

local BLACK = Color3.new(0, 0, 0)
local TEXT, SUB = Color3.fromRGB(232, 236, 244), Color3.fromRGB(140, 148, 164)
local PLATE = Color3.fromRGB(12, 13, 17)
local ARMOR = Color3.fromRGB(122, 180, 255)
local HP_LO, HP_MID, HP_HI = Color3.fromRGB(240, 90, 90), Color3.fromRGB(240, 196, 100), Color3.fromRGB(110, 220, 150)
local FLAG_COL = {
	RELOAD = Color3.fromRGB(240, 196, 100), AIMING = Color3.fromRGB(255, 120, 120), SPRINT = Color3.fromRGB(150, 200, 255),
	CROUCH = Color3.fromRGB(190, 190, 210), KNOCKED = Color3.fromRGB(240, 120, 120), DEAD = Color3.fromRGB(240, 90, 90),
	SURRENDER = Color3.fromRGB(240, 196, 100), IMMUNE = Color3.fromRGB(120, 230, 160), WANTED = Color3.fromRGB(255, 150, 70),
	NPC = Color3.fromRGB(170, 150, 255),
}
local BONES_R15 = {
	{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
}
local BONES_R6 = { { "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" }, { "Torso", "Left Leg" }, { "Torso", "Right Leg" } }

local function guiParent()
	local ok, h = pcall(function() return gethui and gethui() end)
	if ok and h then return h end
	ok, h = pcall(function() return game:GetService("CoreGui") end)
	if ok and h then return h end
	return lp:WaitForChild("PlayerGui")
end
local function mk(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end

local widthCache = {}
local function textW(s, size, font)
	local k = s .. "\0" .. size .. "\0" .. tostring(font)
	local w = widthCache[k]
	if not w then
		w = 0
		pcall(function() w = TextService:GetTextSize(s, size, font, Vector2.new(1000, 100)).X end)
		widthCache[k] = w
	end
	return w
end

local gui, conn
local entries = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function hpColor(f)
	if f > 0.5 then return HP_MID:Lerp(HP_HI, (f - 0.5) * 2) end
	return HP_LO:Lerp(HP_MID, f * 2)
end
local function vis(f, v) if f.Visible ~= v then f.Visible = v end end
local function rect(e, f, x, y, w, h)
	local c = e.r[f]
	if not c then c = { 0, 0, 0, 0, false }; e.r[f] = c end
	if not c[5] or math.abs(c[1] - x) > .5 or math.abs(c[2] - y) > .5 or math.abs(c[3] - w) > .5 or math.abs(c[4] - h) > .5 then
		c[1], c[2], c[3], c[4], c[5] = x, y, w, h, true
		f.Position = UDim2.fromOffset(x, y); f.Size = UDim2.fromOffset(w, h)
	end
end
local function prop(e, key, f, p, v) if e.p[key] ~= v then e.p[key] = v; f[p] = v end end
local function seg(e, f, x1, y1, x2, y2, th)
	local c = e.r[f]
	if not c then c = { 0, 0, 0, 0, 0, false }; e.r[f] = c end
	if not c[6] or math.abs(c[1] - x1) > .5 or math.abs(c[2] - y1) > .5 or math.abs(c[3] - x2) > .5 or math.abs(c[4] - y2) > .5 or c[5] ~= th then
		c[1], c[2], c[3], c[4], c[5], c[6] = x1, y1, x2, y2, th, true
		local dx, dy = x2 - x1, y2 - y1
		f.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), th)
		f.Position = UDim2.fromOffset(x1 + dx / 2, y1 + dy / 2)
		f.Rotation = math.deg(math.atan2(dy, dx))
	end
end
local function line(z) return mk("Frame", { AnchorPoint = Vector2.new(.5, .5), BorderSizePixel = 0, BackgroundColor3 = TEXT, Visible = false, ZIndex = z or 2 }, gui) end
local function bar(z, color) return mk("Frame", { BorderSizePixel = 0, BackgroundColor3 = color or TEXT, Visible = false, ZIndex = z or 2 }, gui) end

local function build(e)
	-- corners: 8 strokes + 8 outline strokes behind them
	e.cor, e.corO = {}, {}
	for i = 1, 8 do e.corO[i] = bar(1, BLACK); e.corO[i].BackgroundTransparency = 0.4; e.cor[i] = bar(2) end
	-- full box: a stroked frame (also carries the fill) + outline frame
	e.boxO = mk("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, ZIndex = 1 }, gui)
	e.boxOS = mk("UIStroke", { Thickness = 3, Color = BLACK, Transparency = 0.5 }, e.boxO)
	e.box = mk("Frame", { BackgroundColor3 = TEXT, BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, ZIndex = 2 }, gui)
	e.boxS = mk("UIStroke", { Thickness = 1, Color = TEXT }, e.box)
	e.fill = mk("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0.92, 0.78) }, e.box)
	-- bars
	e.hpBg = bar(2, BLACK); e.hpBg.BackgroundTransparency = 0.3
	e.hp = mk("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 1, 1, -1), Size = UDim2.new(1, -2, 1, -2), BorderSizePixel = 0, BackgroundColor3 = HP_HI, ZIndex = 3 }, e.hpBg)
	e.arBg = bar(2, BLACK); e.arBg.BackgroundTransparency = 0.3
	e.ar = mk("Frame", { Position = UDim2.fromOffset(1, 1), Size = UDim2.new(1, -2, 1, -2), BorderSizePixel = 0, BackgroundColor3 = ARMOR, ZIndex = 3 }, e.arBg)
	-- name plate
	e.plate = mk("Frame", { AnchorPoint = Vector2.new(.5, 1), BackgroundColor3 = PLATE, BackgroundTransparency = 0.15, BorderSizePixel = 0, Visible = false, ZIndex = 4 }, gui)
	mk("UICorner", { CornerRadius = UDim.new(0, 3) }, e.plate)
	e.plateTop = mk("Frame", { Size = UDim2.new(1, 0, 0, 2), BorderSizePixel = 0, BackgroundColor3 = TEXT, ZIndex = 5 }, e.plate)
	mk("UICorner", { CornerRadius = UDim.new(0, 1) }, e.plateTop)
	e.nameL = mk("TextLabel", { Position = UDim2.fromOffset(7, 1), Size = UDim2.new(1, -7, 1, -1), BackgroundTransparency = 1, Font = Enum.Font.BuilderSansBold,
		TextSize = ESP.TextSize, TextColor3 = TEXT, TextXAlignment = Enum.TextXAlignment.Left, Text = "", ZIndex = 5 }, e.plate)
	e.distL = mk("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -7, 0, 1), Size = UDim2.new(0, 60, 1, -1), BackgroundTransparency = 1, Font = Enum.Font.BuilderSansMedium,
		TextSize = ESP.TextSize - 2, TextColor3 = SUB, TextXAlignment = Enum.TextXAlignment.Right, Text = "", ZIndex = 5 }, e.plate)
	-- weapon line + flags column
	e.wep = mk("TextLabel", { AnchorPoint = Vector2.new(.5, 0), Size = UDim2.fromOffset(240, ESP.TextSize + 2), BackgroundTransparency = 1, Font = Enum.Font.BuilderSansBold,
		TextSize = ESP.TextSize - 2, TextColor3 = TEXT, TextStrokeColor3 = BLACK, TextStrokeTransparency = 0.4, Text = "", Visible = false, ZIndex = 4 }, gui)
	e.flags = mk("TextLabel", { Size = UDim2.fromOffset(80, 80), BackgroundTransparency = 1, Font = Enum.Font.BuilderSansBold, RichText = true,
		TextSize = ESP.TextSize - 3, TextColor3 = TEXT, TextStrokeColor3 = BLACK, TextStrokeTransparency = 0.4, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top, Text = "", Visible = false, ZIndex = 4 }, gui)
	-- off-screen arrow
	e.arrow = mk("TextLabel", { AnchorPoint = Vector2.new(.5, .5), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Font = Enum.Font.BuilderSansBold,
		TextSize = 20, Text = "▲", TextColor3 = TEXT, TextStrokeColor3 = BLACK, TextStrokeTransparency = 0.3, Visible = false, ZIndex = 6 }, gui)
	e.built = true
end
local PARTS = { "boxO", "box", "hpBg", "arBg", "plate", "wep", "flags", "arrow", "lineO", "line" }

local function hideCorners(e) for i = 1, 8 do vis(e.cor[i], false); vis(e.corO[i], false) end end
local function hide(e)
	if e.hidden then return end
	e.hidden = true
	if not e.built then return end
	for _, k in ipairs(PARTS) do if e[k] then e[k].Visible = false end end
	hideCorners(e)
	if e.bones then for _, b in ipairs(e.bones) do b.Visible = false end end
	for _, c in pairs(e.r) do c[#c] = false end
end
local function dropEntry(m)
	local e = entries[m]
	if not e then return end
	entries[m] = nil
	for _, k in ipairs(PARTS) do if e[k] then pcall(function() e[k]:Destroy() end) end end
	if e.cor then for i = 1, 8 do pcall(function() e.cor[i]:Destroy(); e.corO[i]:Destroy() end) end end
	if e.bones then for _, b in ipairs(e.bones) do pcall(function() b:Destroy() end) end end
end

local function refs(e, now)
	local ch = e.u.model
	if not e.hrp or e.hrp.Parent ~= ch or not e.hum or e.hum.Parent ~= ch then
		if now - (e.retry or 0) < 0.5 then return nil end
		e.retry = now
		e.hrp = ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart
		e.hum = ch:FindFirstChildOfClass("Humanoid")
		e.head = ch:FindFirstChild("Head")
		e.bl = nil
		e.foot = 3
		if e.hrp and e.hum then
			local r6 = e.hum.RigType == Enum.HumanoidRigType.R6
			e.foot = e.hrp.Size.Y / 2 + (r6 and 2 or math.max(e.hum.HipHeight, 1.2))
		end
	end
	return e.hrp, e.hum
end

-- line of sight from a point (camera by default) to a part. Ignores you, the target's own body, and anything a bullet would not
-- stop on: see-through parts (Transparency >= 0.5: glass, invisible arena barriers / spawn screens) and parts with CanCollide off.
-- v0.1.0 counted those as walls, so targets behind glass or near invisible barriers randomly failed the wall check.
-- EXCEPT invisible collision boxes: shotlog 2026-11-30 (v0.1.6, wall check on) had ~150 rage shots in a row with no server hit,
-- all fired through Freight_NN.ContainerCollision. The container mesh has no collision; an invisible box named *Collision does
-- the blocking, and the server's hit check stops on it. So a collidable part with "Collision" in its name is always a wall.
local function blocksShot(p)
	if not p.CanCollide then return false end
	return p.Transparency < 0.5 or p.Name:find("Collision", 1, true) ~= nil
end
local seeFilter = {}
function ESP.CanSee(part, ch, from)
	local myCh = lp.Character
	table.clear(seeFilter)
	seeFilter[1] = ch
	if myCh then seeFilter[2] = myCh end
	local goal = part.Position
	for _ = 1, 6 do
		rayParams.FilterDescendantsInstances = seeFilter
		local hit = workspace:Raycast(from, goal - from, rayParams)
		if not hit then return true end
		local p = hit.Instance
		if blocksShot(p) then return false end
		seeFilter[#seeFilter + 1] = p
	end
	return false
end

-- the slow per-fighter reads (4x a second)
local ROLE_COL = { Police = Color3.fromRGB(96, 150, 255), Criminal = Color3.fromRGB(255, 92, 110), Civilian = Color3.fromRGB(170, 176, 190) }
local function attrNum(ch, plr, name)
	local v = ch:GetAttribute(name)
	if type(v) ~= "number" and plr then v = plr:GetAttribute(name) end
	return type(v) == "number" and v or nil
end
local function slowRead(e, enemy, camPos)
	local ch, hum, plr = e.u.model, e.hum, e.u.plr
	e.seen = ESP.VisibleTint and enemy and e.head and ESP.CanSee(e.head, ch, camPos) or false
	local role = e.u.npc and (ch:GetAttribute("RRRole") or "Civilian") or Rob.RoleOf(plr, ch)
	e.role = role
	e.roleCol = ROLE_COL[role] or ROLE_COL.Civilian
	local w = ""
	local wid = ch:GetAttribute("Weapon")
	if type(wid) == "string" and wid ~= "" then w = wid:upper() end
	e.wepText = w
	local f = {}
	if ESP.Flags then
		local st = ch:GetAttribute("RRState")
		if st ~= nil then f[#f + 1] = tostring(st):upper() end
		if Rob.Immune(ch) then f[#f + 1] = "IMMUNE" end
		if ch:GetAttribute("RRReloading") then f[#f + 1] = "RELOAD" end
		if ch:GetAttribute("RRAiming") == true then f[#f + 1] = "AIMING" end
		if ch:GetAttribute("RRSprint") then f[#f + 1] = "SPRINT" end
		if ch:GetAttribute("RRCrouch") then f[#f + 1] = "CROUCH" end
		if plr and plr:GetAttribute("RRWanted") then f[#f + 1] = "WANTED" end
		if e.u.npc then f[#f + 1] = "NPC" end
	end
	local parts = {}
	for i, k in ipairs(f) do
		local c = FLAG_COL[k] or TEXT
		parts[i] = ('<font color="rgb(%d,%d,%d)">%s</font>'):format(c.R * 255, c.G * 255, c.B * 255, k)
	end
	e.flagText = table.concat(parts, "\n")
	local a, ma = attrNum(ch, plr, "RRArmor"), attrNum(ch, plr, "RRArmorMax")
	e.armorF = (a and ma and ma > 0) and math.clamp(a / ma, 0, 1) or 0
end

local function drawCorners(e, x0, y0, w, h, c, trQ, outline)
	local lx, ly = math.max(math.floor(w * 0.28), 3), math.max(math.floor(h * 0.2), 3)
	local th = 1
	local L = {
		{ x0, y0, lx, th }, { x0, y0, th, ly },
		{ x0 + w - lx, y0, lx, th }, { x0 + w - th, y0, th, ly },
		{ x0, y0 + h - th, lx, th }, { x0, y0 + h - ly, th, ly },
		{ x0 + w - lx, y0 + h - th, lx, th }, { x0 + w - th, y0 + h - ly, th, ly },
	}
	for i = 1, 8 do
		local s = L[i]
		vis(e.cor[i], true)
		rect(e, e.cor[i], s[1], s[2], s[3], s[4])
		vis(e.corO[i], outline)
		if outline then rect(e, e.corO[i], s[1] - 1, s[2] - 1, s[3] + 2, s[4] + 2) end
	end
	if e.p.cc ~= c or e.p.ct ~= trQ then
		e.p.cc, e.p.ct = c, trQ
		for i = 1, 8 do e.cor[i].BackgroundColor3 = c; e.cor[i].BackgroundTransparency = trQ; e.corO[i].BackgroundTransparency = 0.4 + trQ * 0.6 end
	end
end

local function drawArrow(e, cam, vs, worldPos, c)
	local rel = cam.CFrame:PointToObjectSpace(worldPos)
	local ang = math.atan2(rel.X, -rel.Z) -- 0 = straight ahead, clockwise positive (screen right)
	local cx, cy = vs.X / 2, vs.Y / 2
	local r = math.min(ESP.ArrowRadius, math.min(cx, cy) - 30)
	local x, y = cx + math.sin(ang) * r, cy - math.cos(ang) * r
	vis(e.arrow, true)
	rect(e, e.arrow, x, y, 22, 22)
	local rot = math.floor(math.deg(ang) + .5)
	prop(e, "arr", e.arrow, "Rotation", rot)
	prop(e, "arc", e.arrow, "TextColor3", c)
end

local lastSync = 0
local function sync(now)
	if now - lastSync < 0.5 then return end
	lastSync = now
	local alive = {}
	for _, u in ipairs(Units.List()) do
		if not u.npc or ESP.ShowNPCs then
			alive[u.model] = true
			if not entries[u.model] then entries[u.model] = { u = u, r = {}, p = {}, hidden = true } end
		end
	end
	for m in pairs(entries) do if not alive[m] then dropEntry(m) end end
end

local function update()
	if not gui then return end
	local cam = workspace.CurrentCamera
	if not cam then return end
	if not ESP.Enabled then
		if not ESP._idle then for _, e in pairs(entries) do hide(e) end; ESP._idle = true end
		return
	end
	ESP._idle = false
	local now = os.clock()
	sync(now)
	local myHrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local origin = myHrp and myHrp.Position or cam.CFrame.Position
	local camPos = cam.CFrame.Position
	local vs = cam.ViewportSize
	local ts = ESP.TextSize
	for m, e in pairs(entries) do
		local shown, arrowed = false, false
		local hrp, hum = refs(e, now)
		if hrp and hum and hum.Health > 0 and m.Parent then
			local enemy = Targets.IsEnemy(e.u)
			local d = (hrp.Position - origin).Magnitude
			if (enemy or ESP.ShowTeam) and d <= ESP.MaxDist then
				if not e.built then build(e) end
				if now - (e.slow or 0) > 0.25 then e.slow = now + math.random() * 0.05; slowRead(e, enemy, camPos) end
				local c = (not enemy) and ESP.TeamColor or (e.seen and ESP.VisibleColor or ESP.EnemyColor)
				local head = e.head
				local topW = (head and head.Parent) and (head.Position + V3(0, head.Size.Y * 0.62, 0)) or (hrp.Position + V3(0, 2.6, 0))
				local top = cam:WorldToViewportPoint(topW)
				local bot = cam:WorldToViewportPoint(hrp.Position - V3(0, e.foot or 3, 0))
				local onScreen = top.Z > 0 and bot.Z > 0 and bot.Y > -50 and top.Y < vs.Y + 50 and top.X > -80 and top.X < vs.X + 80
				if onScreen then
					shown = true
					e.hidden = false
					local h = math.max(bot.Y - top.Y, 6)
					local w = math.max(h * 0.55, 4)
					local cx = (top.X + bot.X) / 2
					local x0, y0 = math.floor(cx - w / 2), math.floor(top.Y)
					w, h = math.floor(w), math.floor(h)
					local far = d > ESP.MaxDist * 0.6
					local fade = ESP.Fade and math.clamp(1 - (d - ESP.MaxDist * 0.6) / (ESP.MaxDist * 0.4), 0.2, 1) or 1
					local trQ = math.floor((1 - fade) * 20 + .5) / 20

					-- box
					local style = ESP.BoxStyle
					if style == "Corners" then
						drawCorners(e, x0, y0, w, h, c, trQ, ESP.Outline)
					else
						hideCorners(e)
					end
					local full = style == "Full"
					vis(e.box, full or (style == "Corners" and ESP.Fill)); vis(e.boxO, full and ESP.Outline)
					if e.box.Visible then
						rect(e, e.box, x0, y0, w, h)
						prop(e, "bc", e.boxS, "Color", c); prop(e, "bt", e.boxS, "Transparency", full and trQ or 1)
						prop(e, "fc", e.box, "BackgroundColor3", c); prop(e, "ft", e.box, "BackgroundTransparency", ESP.Fill and trQ or 1)
					end
					if full and ESP.Outline then rect(e, e.boxO, x0, y0, w, h); prop(e, "ot", e.boxOS, "Transparency", 0.5 + trQ * 0.5) end

					-- health (left) and armor (under)
					local hpOn = ESP.Health and not far
					vis(e.hpBg, hpOn)
					if hpOn then
						local fq = math.floor(math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1) * 40 + .5) / 40
						rect(e, e.hpBg, x0 - 5, y0 - 1, 4, h + 2)
						if e.p.hf ~= fq then e.p.hf = fq; e.hp.Size = UDim2.new(1, -2, fq, -2 * fq); e.hp.BackgroundColor3 = hpColor(fq) end
					end
					local arOn = ESP.Armor and not far and (e.armorF or 0) > 0
					vis(e.arBg, arOn)
					local under = y0 + h + 3
					if arOn then
						rect(e, e.arBg, x0 - 1, under, w + 2, 4)
						local aq = math.floor(e.armorF * 40 + .5) / 40
						if e.p.af ~= aq then e.p.af = aq; e.ar.Size = UDim2.new(aq, -2 * aq, 1, -2) end
						under = under + 6
					end

					-- name plate
					local plateOn = ESP.Names or ESP.Distance
					vis(e.plate, plateOn)
					if plateOn then
						local nameT = ESP.Names and e.u.name or ""
						local dq = d < 100 and math.floor(d) or math.floor(d / 5) * 5
						local distT = ESP.Distance and (dq .. "m") or ""
						if e.p.nt ~= nameT or e.p.dt ~= distT or e.p.ts ~= ts then
							e.p.nt, e.p.dt, e.p.ts = nameT, distT, ts
							e.nameL.Text = nameT; e.distL.Text = distT
							e.nameL.TextSize = ts; e.distL.TextSize = ts - 2
							local nw = nameT ~= "" and textW(nameT, ts, Enum.Font.BuilderSansBold) or 0
							local dw = distT ~= "" and (textW(distT, ts - 2, Enum.Font.BuilderSansMedium) + (nameT ~= "" and 8 or 0)) or 0
							e.pw, e.ph = math.floor(14 + nw + dw), ts + 7
							e.distL.Size = UDim2.new(0, dw, 1, -1)
						end
						rect(e, e.plate, cx, y0 - 5, e.pw or 60, e.ph or 20)
						prop(e, "ptc", e.plateTop, "BackgroundColor3", e.roleCol or c)
						prop(e, "pt", e.plate, "BackgroundTransparency", 0.15 + trQ * 0.7); prop(e, "ntr", e.nameL, "TextTransparency", trQ)
					end

					-- weapon line + flags
					local wep = (ESP.Weapon and not far) and (e.wepText or "") or ""
					vis(e.wep, wep ~= "")
					if wep ~= "" then rect(e, e.wep, cx, under, 240, ts + 2); prop(e, "wt", e.wep, "Text", wep); prop(e, "wts", e.wep, "TextSize", ts - 2) end
					local fl = (ESP.Flags and not far) and (e.flagText or "") or ""
					vis(e.flags, fl ~= "")
					if fl ~= "" then rect(e, e.flags, x0 + w + 5, y0, 80, 80); prop(e, "flt", e.flags, "Text", fl); prop(e, "fls", e.flags, "TextSize", ts - 3) end

					-- skeleton
					if ESP.Skeleton and d < 300 then
						if not e.bones then e.bones = {}; for i = 1, #BONES_R15 do e.bones[i] = line(2) end end
						local rig = hum.RigType == Enum.HumanoidRigType.R15 and BONES_R15 or BONES_R6
						if not e.bl or (e.bmiss and now - (e.btm or 0) > 1) then
							e.btm, e.bmiss, e.bl = now, false, {}
							for i, b in ipairs(rig) do
								local q1, q2 = m:FindFirstChild(b[1]), m:FindFirstChild(b[2])
								e.bl[i] = { q1, q2 }
								if not (q1 and q2) then e.bmiss = true end
							end
						end
						for i, bf in ipairs(e.bones) do
							local pair, used = e.bl[i], false
							if pair and pair[1] and pair[2] then
								local a, z = cam:WorldToViewportPoint(pair[1].Position), cam:WorldToViewportPoint(pair[2].Position)
								if a.Z > 0 and z.Z > 0 then seg(e, bf, a.X, a.Y, z.X, z.Y, 1); used = true end
							end
							vis(bf, used)
						end
						if e.p.skc ~= c or e.p.skt ~= trQ then
							e.p.skc, e.p.skt = c, trQ
							for _, bf in ipairs(e.bones) do bf.BackgroundColor3 = c; bf.BackgroundTransparency = trQ end
						end
					elseif e.bones then
						for _, bf in ipairs(e.bones) do vis(bf, false) end
					end

					-- tracer
					if ESP.Tracers then
						if not e.line then e.lineO = line(1); e.lineO.BackgroundColor3 = BLACK; e.lineO.BackgroundTransparency = 0.6; e.line = line(2) end
						vis(e.line, true); vis(e.lineO, ESP.Outline)
						local ox, oy = vs.X / 2, vs.Y - 2
						if ESP.TracerFrom == "Centre" then oy = vs.Y / 2 elseif ESP.TracerFrom == "Top" then oy = 2 end
						seg(e, e.line, ox, oy, cx, y0 + h, 1)
						if ESP.Outline then seg(e, e.lineO, ox, oy, cx, y0 + h, 3) end
						prop(e, "lc", e.line, "BackgroundColor3", c); prop(e, "lt", e.line, "BackgroundTransparency", 0.2 + trQ * 0.8)
					elseif e.line then
						vis(e.line, false); vis(e.lineO, false)
					end
					vis(e.arrow, false)
				elseif ESP.Arrows and enemy then
					-- off screen: only the arrow
					arrowed = true
					e.hidden = false
					for _, k in ipairs(PARTS) do if k ~= "arrow" and e[k] then vis(e[k], false) end end
					hideCorners(e)
					if e.bones then for _, bf in ipairs(e.bones) do vis(bf, false) end end
					drawArrow(e, cam, vs, hrp.Position, c)
				end
			end
		end
		if not shown and not arrowed then hide(e) end
	end
end

function ESP.SetEnabled(v)
	ESP.Enabled = v
	ESP.Info = v and "on" or "off"
end
function ESP.SetTextSize(n) ESP.TextSize = n end

function ESP.Start()
	if gui then return end
	gui = mk("ScreenGui", { Name = tostring(math.random(1e6, 9e6)), ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 4, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, guiParent())
	conn = RunService.RenderStepped:Connect(function()
		local ok, err = pcall(update)
		if not ok and ESP.Info ~= "error" then ESP.Info = "error"; warn("[esp] " .. tostring(err)) end
	end)
end

function ESP.Destroy()
	if conn then pcall(function() conn:Disconnect() end) end
	conn = nil
	if gui then pcall(function() gui:Destroy() end) end
	gui, entries = nil, {}
end

return ESP
