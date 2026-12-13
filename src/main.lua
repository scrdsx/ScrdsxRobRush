-- Scrdsx Rob Rush (place 134478737307892). Entry point: loading screen, the window (v7 "Slate" GUI), the tabs, configs, unload.
local UIS = game:GetService("UserInputService")
local UI = __import("ui/init")
local Sfx = __import("core/sfx")
local Loading = __import("core/loading")

local env = getgenv and getgenv() or _G
local TITLE = "Scrdsx Rob Rush"
local SUBTITLE = "Rob Rush  v" .. tostring(env.SRobRushVersion or "?")
print("[Scrdsx Rob Rush] running " .. SUBTITLE)

if env.__SRobRush then pcall(env.__SRobRush) end -- a second run replaces the first

local startErrors = {}
local function safe(name, f)
	local ok, err = pcall(f)
	if not ok then
		startErrors[#startErrors + 1] = name .. ": " .. tostring(err)
		warn("[Scrdsx Rob Rush] " .. name .. " failed to start: " .. tostring(err))
	end
end

Loading.run(TITLE, SUBTITLE)
local win = UI.new({ Title = TITLE, Subtitle = SUBTITLE })

local alive = true
local ctx = {
	win = win, UI = UI, safe = safe, startErrors = startErrors,
	alive = function() return alive end,
	cycle = function(parent, title, list, get, set) return parent:Choice({ Name = title, Options = list, Default = get(), Callback = set }) end,
}

safe("units", __import("combat/units").Start)
for _, name in ipairs({ "combat", "visuals", "loot" }) do
	safe("tab " .. name, function() __import("tabs/" .. name)(ctx) end)
end
local configs = __import("tabs/configs")(ctx)

local FEATURES = { "combat/aim", "combat/silent", "game/loot", "visuals/world", "misc/hud", "visuals/esp", "combat/targets", "combat/units" }
local function unload()
	pcall(configs.save, true)
	alive = false
	for _, path in ipairs(FEATURES) do
		local m = __import(path)
		if m.Destroy then pcall(m.Destroy) end
	end
	win:Destroy()
	env.__SRobRush = nil
end
ctx.unload = unload
env.__SRobRush = unload

local settings = __import("tabs/settings")(ctx)
configs.loadStart()
settings.afterLoad()

table.insert(win.conns, UIS.InputBegan:Connect(function(i, gp)
	if i.KeyCode == Enum.KeyCode.RightShift then
		win:Toggle()
	elseif i.KeyCode == Enum.KeyCode.Slash and win.visible and not gp then
		win.searchBox:CaptureFocus()
		task.defer(function() win.searchBox.Text = "" end)
	end
	if Sfx.Keys and i.UserInputType == Enum.UserInputType.Keyboard then Sfx.Key(i.KeyCode == Enum.KeyCode.Space) end
end))

-- header pill: role (role colour), clean + dirty cash, wanted
do
	local Rob = __import("game/rob")
	local Players = game:GetService("Players")
	local ROLE_HEX = { Police = "6096ff", Criminal = "ff5c6e", Civilian = "aab0be" }
	local function money(n)
		local s = tostring(math.floor(n))
		while true do local k; s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2"); if k == 0 then break end end
		return "$" .. s
	end
	task.spawn(function()
		while alive do
			pcall(function()
				local role = Rob.MyRole()
				local parts = { ('<font color="#%s"><b>%s</b></font>'):format(ROLE_HEX[role] or "e8ecf4", role:upper()) }
				local c, d = Rob.Cash()
				if c then parts[#parts + 1] = money(c) end
				if d and d > 0 then parts[#parts + 1] = '<font color="#f5be46">' .. money(d) .. " dirty</font>" end
				if Players.LocalPlayer:GetAttribute("RRWanted") then parts[#parts + 1] = '<font color="#ff9646"><b>WANTED</b></font>' end
				win:SetStatus(table.concat(parts, '  <font color="#6e675f">·</font>  '))
			end)
			task.wait(1)
		end
	end)
end

win:Notify(TITLE .. " loaded  v" .. tostring(env.SRobRushVersion or "?"))
if #startErrors > 0 then win:Notify(#startErrors .. " part(s) failed to start (Settings > Copy diagnostics)", 6, "warn") end

task.spawn(function()
	local told = env.SRobRushVersion
	task.wait(10)
	while alive and env.SRobRushFetchVersion do
		local ok, latest = pcall(env.SRobRushFetchVersion)
		if ok and latest ~= "" and latest ~= env.SRobRushVersion and latest ~= told then
			told = latest
			win:Notify("Update available: v" .. latest .. "  (Settings > Update now)", 12)
		end
		task.wait(60)
	end
end)
