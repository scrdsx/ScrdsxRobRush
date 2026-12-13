-- Scrdsx Rob Rush - entry point. Rob Rush (place 134478737307892).
-- Order: unload any running copy -> register features -> load your last profile -> build the menu -> start everything.
local env = getgenv and getgenv() or _G
if type(env.SRobRushUnload) == "function" then pcall(env.SRobRushUnload) end

local U = __import("core/util")
local Config = __import("core/config")
local Features = __import("core/features")
local Scheduler = __import("core/scheduler")
local Keys = __import("core/keys")
local State = __import("core/state")
local Units = __import("game/units")
local Rob = __import("game/rob")
local Theme = __import("ui/theme")
local Overlay = __import("ui/overlay")
local Window = __import("ui/window")

-- features register themselves on import; this order is the order of the rows
for _, m in ipairs({
	"combat/aim", "combat/silent", "combat/trigger", "combat/gunmods", "combat/targetui",
	"visuals/esp", "visuals/chams", "visuals/world",
	"heist/prompts", "heist/loot", "heist/inspector",
	"movement/move", "movement/teleport",
	"menu/settings", "menu/hud",
}) do __import(m) end
local Settings = __import("menu/settings")
local Hud = __import("menu/hud")

-- profile
local profile = Config.lastProfile()
Config.load(profile)
Config.set("profiles", "pick", profile)

-- menu
local version = tostring(env.SRobRushVersion or "dev")
local win = Window.new({ version = "v" .. version })
State.notify = function(text, kind, secs) win:notify(text, kind, secs) end
for _, p in ipairs({
	{ id = "combat", name = "Combat", icon = 4, subtitle = "Aimbot, silent aim, triggerbot and who they shoot" },
	{ id = "visuals", name = "Visuals", icon = 3, subtitle = "See players, loot, stores and doors through walls" },
	{ id = "heist", name = "Heist", icon = 6, subtitle = "Prompts, looting and the door / prompt inspector" },
	{ id = "movement", name = "Movement", icon = 7, subtitle = "Speed, fly, noclip, teleports and escapes - watch the anti-cheat" },
	{ id = "settings", name = "Settings", icon = 9, subtitle = "Menu, profiles, interface and performance" },
}) do win:addPage(p) end
for _, f in ipairs(Features.list) do win:addFeature(f) end
win:setPage("combat")

-- status bar
local ROLE_HEX = { Police = "6096ff", Criminal = "ff5c6e", Civilian = "aab0be" }
win:setStatusSource(function()
	local role = Rob.MyRole()
	local parts = { ('<font color="#%s"><b>%s</b></font>'):format(ROLE_HEX[role] or "e8ecf4", role:upper()) }
	local cash, dirty = Rob.Cash()
	if cash then parts[#parts + 1] = U.money(cash) end
	if dirty and dirty > 0 then parts[#parts + 1] = ('<font color="#f5be46">%s dirty</font>'):format(U.money(dirty)) end
	if Rob.Wanted() then parts[#parts + 1] = '<font color="#ff9646"><b>WANTED</b></font>' end
	parts[#parts + 1] = Hud.fps .. " fps"
	parts[#parts + 1] = Hud.ping .. " ms"
	return table.concat(parts, '   <font color="#5f5a54">·</font>   ')
end)

-- blur behind the menu (optional)
local blur
local function syncBlur()
	local on = win.visible and Config.get("menu", "blur")
	if on and not (blur and blur.Parent) then
		blur = U.new("BlurEffect", { Name = "ScrdsxBlur", Size = 0, Parent = game:GetService("Lighting") })
	end
	if blur then U.tween(blur, 0.2, { Size = on and 12 or 0 }) end
end
win.onVisible = function(v)
	State.menuOpen = v
	syncBlur()
end
Config.on("menu", "blur", syncBlur)

-- unload
local alive = true
local function unload()
	if not alive then return end
	alive = false
	Features.stopAll()
	Scheduler.stop()
	Units.stop()
	Overlay.destroy()
	if blur then pcall(blur.Destroy, blur) end
	win:destroy()
	if env.SRobRushUnload == unload then env.SRobRushUnload = nil end
end
env.SRobRushUnload = unload
Settings.attach(win, unload)

-- start
Units.start()
Features.startAll(function(name, fn)
	local ok, err = pcall(fn)
	if not ok then
		warn("[Scrdsx Rob Rush] " .. name .. " failed to start: " .. tostring(err))
		win:notify(name .. " failed to start (F9 for details)", "bad", 6)
	end
end)
Scheduler.start()
State.menuOpen = true

-- keys: menu key, then each feature's toggle key. Ignored while typing or while a keybind control is waiting for a key.
local function onKey(input, gpe)
	if not alive or win.capturing or Keys.typing() then return end
	if Keys.matches(input, Config.get("menu", "key")) then win:toggle(); return end
	if gpe then return end
	for _, f in ipairs(Features.list) do
		if f.toggle and Keys.matches(input, f.cfg.hotkey) then
			local on = not f.cfg.enabled
			Config.set(f.id, "enabled", on)
			if Config.get("menu", "hotkeyToasts") then
				win:notify(('%s <font color="#%s">%s</font>'):format(f.name, U.hex(on and Theme.c.good or Theme.c.bad), on and "on" or "off"), on and "good" or "warn", 1.6)
			end
		end
	end
end
win.maid:give(U.UIS.InputBegan:Connect(onKey))

-- auto-save the current profile when something changed (checked every 10 s, written only on change)
task.spawn(function()
	local last = U.Http:JSONEncode(Config.snapshot())
	while alive do
		task.wait(10)
		if alive and Config.get("profiles", "autosave") and Config.Available then
			local now = U.Http:JSONEncode(Config.snapshot())
			if now ~= last then
				local name = Config.lastProfile()
				if Config.save(name) then Config.setLastProfile(name) end
				last = now
			end
		end
	end
end)

win:notify(('<b>Scrdsx Rob Rush</b> v%s loaded  ·  %s opens the menu  ·  profile <b>%s</b>'):format(version, Keys.label(Config.get("menu", "key")), profile), "good", 5)
