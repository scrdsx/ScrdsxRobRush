-- One hook on the game's shot code, shared by silent aim, no spread, range and bullet tracers.
-- From the dump (ReplicatedStorage.RobRushWeapons.GunFeel), CombatClient fires like this:
--   res = GunFeel.computeShot(weapon, hand, stance, camera.CFrame, aimed, filter)
--         -> { origin = camera pos, dir, start, pellets = {dir, ...}, range = rr.dmg.range * scale, params, blocked }
--   for each pellet:  hit, from = GunFeel.castPellet(res, pelletDir)      (ray from origin + dir*start, length dir*range)
--   Combat:FireServer("shoot", from, hitPositions, hitInstances, carHits)
-- Both are read off the GunFeel table on every shot, so swapping the table fields redirects every shot.
-- The game's OWN GunFeel table is found on the heap (Rob.LiveTables): an executor require may run a separate copy.
--   ShotHook.pre(fn)     fn(camCF) -> new camCF or nil           (silent aim)
--   ShotHook.post(fn)    fn(res, camCF)                          (no spread, range)
--   ShotHook.pellet(fn)  fn(from, dir, hit, res)                 (tracers)
--   ShotHook.want(name, on)  a consumer asks for the hook; it is installed while anyone wants it
local Rob = __import("game/rob")
local Scheduler = __import("core/scheduler")

local ShotHook = { stats = { shots = 0, pellets = 0, copies = 0 }, err = nil }
local pres, posts, pellets = {}, {}, {}
local hooked = {} -- GunFeel table -> { compute = orig, cast = orig, w1, w2 }
local wants = {}

function ShotHook.pre(fn) pres[#pres + 1] = fn end
function ShotHook.post(fn) posts[#posts + 1] = fn end
function ShotHook.pellet(fn) pellets[#pellets + 1] = fn end

-- runs inside the game's fire path: listeners are pcall'd, the game's own call always happens
local function wrapCompute(orig)
	return function(cfg, hand, stance, camCF, aimed, filter)
		ShotHook.stats.shots = ShotHook.stats.shots + 1
		local look = camCF
		for _, fn in ipairs(pres) do
			local ok, v = pcall(fn, look)
			if ok and typeof(v) == "CFrame" then look = v end
		end
		local res = orig(cfg, hand, stance, look, aimed, filter)
		if type(res) == "table" then
			for _, fn in ipairs(posts) do pcall(fn, res, look) end
		end
		return res
	end
end

local function wrapCast(orig)
	return function(res, dir, ...)
		local hit, from = orig(res, dir, ...)
		ShotHook.stats.pellets = ShotHook.stats.pellets + 1
		if #pellets > 0 then
			for _, fn in ipairs(pellets) do pcall(fn, from, dir, hit, res) end
		end
		return hit, from
	end
end

local function install()
	local list = Rob.LiveTables(function(t)
		return type(rawget(t, "computeShot")) == "function" and type(rawget(t, "castPellet")) == "function"
	end, "RobRushWeapons.GunFeel")
	for _, t in ipairs(list) do
		if not hooked[t] then
			local h = { compute = rawget(t, "computeShot"), cast = rawget(t, "castPellet") }
			h.w1, h.w2 = wrapCompute(h.compute), wrapCast(h.cast)
			t.computeShot, t.castPellet = h.w1, h.w2
			hooked[t] = h
		end
	end
	local n = 0
	for _ in pairs(hooked) do n = n + 1 end
	ShotHook.stats.copies = n
	ShotHook.err = n == 0 and "GunFeel not found (game updated?)" or nil
	return n > 0
end

local function uninstall()
	for t, h in pairs(hooked) do
		-- if someone hooked on top of us, leave theirs alone
		if rawget(t, "computeShot") == h.w1 then t.computeShot = h.compute end
		if rawget(t, "castPellet") == h.w2 then t.castPellet = h.cast end
	end
	table.clear(hooked)
	ShotHook.stats.copies = 0
end

local function anyWant()
	for _, on in pairs(wants) do if on then return true end end
	return false
end

function ShotHook.want(name, on)
	wants[name] = on and true or nil
	if anyWant() then install() else uninstall() end
end

function ShotHook.installed() return ShotHook.stats.copies > 0 end

function ShotHook.describe()
	local s = ShotHook.stats
	if s.copies == 0 then return ShotHook.err or "not installed (turn a feature on)" end
	return ("%d copy hooked  ·  shots %d  ·  pellets %d%s"):format(s.copies, s.shots, s.pellets,
		s.shots == 0 and "\nfire once: if shots stays 0 the game isn't using the hooked copy" or "")
end

-- the heap walk is heavy: retry only while wanted and nothing is hooked (GunFeel may load after the script)
Scheduler.heartbeat("shothook.retry", function()
	if ShotHook.stats.copies == 0 and anyWant() then install() end
end, 1 / 3)

ShotHook.uninstall = uninstall
return ShotHook
