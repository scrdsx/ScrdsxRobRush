-- Target picking shared by aimbot, silent aim and triggerbot.
-- Pick.best{ fov, part = "Head"|"Torso"|"Closest", wallCheck, lock, useMouse } -> { u, part, head, torso, d } or nil
--   Candidates are ranked by screen distance to the aim point with no raycasts; the wall check then runs on the nearest few only.
--   lock = a unit picked before (sticky aim): kept while it stays valid and visible, even outside the FOV.
-- Pick.canSee(part, model, from): line of sight that ignores glass / see-through parts and non-colliding parts (a shot passes those).
local U = __import("core/util")
local Targets = __import("game/targets")
local Units = __import("game/units")
local Overlay = __import("ui/overlay")
local lp = U.lp

local Pick = {}
local WALL_TRIES = 3

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true
local filter = {}

local function blocks(p)
	if not p.CanCollide then return false end
	return p.Transparency < 0.5 or p.Name:find("Collision", 1, true) ~= nil
end

function Pick.canSee(part, model, from)
	table.clear(filter)
	filter[1] = model
	if lp.Character then filter[2] = lp.Character end
	local goal = part.Position
	for _ = 1, 5 do
		params.FilterDescendantsInstances = filter
		local hit = workspace:Raycast(from, goal - from, params)
		if not hit then return true end
		if blocks(hit.Instance) then return false end
		filter[#filter + 1] = hit.Instance
	end
	return false
end

local function screenDist(cam, part, c)
	local sp, on = cam:WorldToViewportPoint(part.Position)
	if not on or sp.Z <= 0 then return nil end
	return (Vector2.new(sp.X, sp.Y) - c).Magnitude
end

-- o.any: ignore the screen (targets behind you count too), ranked by world distance
-- o.sort: "Crosshair" (default, screen distance) | "Distance" (world) | "Health" (lowest first); FOV still applies unless o.any
local function candidate(o, cam, c, origin, u)
	local dist = (u.root.Position - origin).Magnitude
	if dist > Targets.cfg.maxDist then return nil end
	local head, torso = u.head, u.torso
	local part, d
	if o.any then
		part = (o.part == "Torso") and torso or head or torso
		if not (part and part.Parent) then return nil end
		d = dist
	else
		local dh = head and head.Parent and screenDist(cam, head, c)
		local dt = torso and torso.Parent and screenDist(cam, torso, c)
		if o.part == "Torso" then part, d = torso, dt
		elseif o.part == "Closest" then
			if dh and (not dt or dh <= dt) then part, d = head, dh else part, d = torso, dt end
		else part, d = head, dh end
		if not (part and d) then return nil end
		if o.lock ~= u and d > o.fov then return nil end
	end
	local rank = d
	if o.sort == "Distance" then rank = dist
	elseif o.sort == "Health" then rank = u.hum.Health + d * 0.001 end
	return { u = u, head = head, torso = torso, part = part, d = rank, dist = dist }
end

local pool = {}
function Pick.best(o)
	local cam = workspace.CurrentCamera
	if not cam then return nil end
	local c = Overlay.aimCenter(o.useMouse)
	local from = cam.CFrame.Position
	local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local origin = root and root.Position or from
	if o.lock and Targets.valid(o.lock) then
		local r = candidate(o, cam, c, origin, o.lock)
		if r and (not o.wallCheck or Pick.canSee(r.part, o.lock.model, from)) then return r end
	end
	table.clear(pool)
	for _, u in ipairs(Units.list) do
		if Targets.valid(u) then
			local r = candidate(o, cam, c, origin, u)
			if r then pool[#pool + 1] = r end
		end
	end
	if #pool == 0 then return nil end
	table.sort(pool, function(a, b) return a.d < b.d end)
	if not o.wallCheck then return pool[1] end
	for i = 1, math.min(#pool, WALL_TRIES) do
		if Pick.canSee(pool[i].part, pool[i].u.model, from) then return pool[i] end
	end
	return nil
end

-- why nothing gets picked: counts for the settings panel
function Pick.explain()
	local seen, valid, why = #Units.list, 0, {}
	for _, u in ipairs(Units.list) do
		if Targets.valid(u) then valid = valid + 1
		elseif Units.ok(u) then
			local r
			if u.hum.Health <= 0 then r = "dead"
			elseif not Targets.isEnemy(u) then r = "same side"
			else r = "filtered" end
			why[r] = (why[r] or 0) + 1
		end
	end
	local parts = {}
	for k, n in pairs(why) do parts[#parts + 1] = n .. " " .. k end
	return ("%d players seen  ·  %d shootable%s"):format(seen, valid, #parts > 0 and ("\nskipped: " .. table.concat(parts, ", ")) or "")
end

return Pick
