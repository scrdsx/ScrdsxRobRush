-- On-screen HUD: watermark (top-left) and the list of features that are on (top-right).
local U = __import("core/util")
local Features = __import("core/features")
local Scheduler = __import("core/scheduler")
local Keys = __import("core/keys")
local Rob = __import("game/rob")
local Theme = __import("ui/theme")
local Overlay = __import("ui/overlay")

local new = U.new
local Hud = { fps = 0, ping = 0 }

-- fps / ping, shared with the menu status bar
local frames, since = 0, os.clock()
Scheduler.heartbeat("hud.fps", function()
	frames = frames + 1
	local now = os.clock()
	if now - since >= 1 then
		Hud.fps = math.floor(frames / (now - since) + 0.5)
		frames, since = 0, now
		pcall(function() Hud.ping = math.floor(game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5) end)
	end
end)

local function plate(parent)
	local f = new("Frame", { Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X, BorderSizePixel = 0, Parent = parent },
		{ U.corner(7), U.pad(12, 12, 0, 0) })
	Theme.bind(f, "BackgroundColor3", "panel")
	local st = U.stroke(Theme.c.stroke); st.Parent = f; Theme.bind(st, "Color", "stroke")
	return f
end

-- WATERMARK --------------------------------------------------------------------------------------------------------------------------
local mark
Features.add({
	id = "watermark", page = "settings", section = "Interface", name = "Watermark", default = true,
	desc = "Name, role, fps and ping in the corner",
	settings = {},
	start = function(cfg)
		local f = plate(Overlay.gui())
		f.Position = UDim2.fromOffset(16, 62) -- under the Roblox top bar
		f.Visible = cfg.enabled
		local l = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X, RichText = true,
			Font = Theme.semi, TextSize = 13, Text = "", Parent = f })
		Theme.bind(l, "TextColor3", "text")
		mark = f
		Scheduler.heartbeat("watermark", function()
			if not cfg.enabled then return end
			local role = Rob.MyRole()
			l.Text = ('<font color="#%s"><b>SCRDSX</b></font>  Rob Rush   <font color="#%s">%s</font>   %d fps   %d ms'):format(
				U.hex(Theme.c.accent), U.hex(Rob.ROLE_COLOR[role] or Theme.c.text), role, Hud.fps, Hud.ping)
		end, 2)
	end,
	onToggle = function(on) if mark then mark.Visible = on end end,
	stop = function() if mark then mark:Destroy(); mark = nil end end,
})

-- ACTIVE LIST ------------------------------------------------------------------------------------------------------------------------
local listFrame
local HIDE = { watermark = true, activelist = true, targetcard = true }
Features.add({
	id = "activelist", page = "settings", section = "Interface", name = "Active list",
	desc = "Which features are on, top-right",
	settings = {
		{ key = "keys", type = "toggle", name = "Show hotkeys", default = true },
	},
	start = function(cfg)
		listFrame = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 62), Size = UDim2.fromOffset(240, 0),
			AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Visible = cfg.enabled, Parent = Overlay.gui() })
		new("UIListLayout", { Padding = UDim.new(0, 3), HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder, Parent = listFrame })
		local items = {}
		Scheduler.heartbeat("activelist", function()
			if not cfg.enabled then return end
			local want = {}
			for i, f in ipairs(Features.list) do
				if f.toggle and f.cfg.enabled and not HIDE[f.id] then
					local key = f.cfg.hotkey
					want[f.id] = { order = i, text = (cfg.keys and key ~= "None") and ('%s  <font color="#%s">%s</font>'):format(f.name, U.hex(Theme.c.dim), Keys.label(key)) or f.name }
				end
			end
			for id, it in pairs(items) do
				if not want[id] then it:Destroy(); items[id] = nil end
			end
			for id, w in pairs(want) do
				local it = items[id]
				if not it then
					it = new("TextLabel", { Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, BorderSizePixel = 0, RichText = true,
						Font = Theme.semi, TextSize = 13, Parent = listFrame }, { U.corner(5), U.pad(10, 10, 0, 0) })
					Theme.bind(it, "BackgroundColor3", "panel"); Theme.bind(it, "TextColor3", "text")
					local bar = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 10, 0, 0), Size = UDim2.new(0, 2, 1, 0), BorderSizePixel = 0,
						Parent = it })
					Theme.bind(bar, "BackgroundColor3", "accent")
					items[id] = it
				end
				it.LayoutOrder = w.order
				if it.Text ~= w.text then it.Text = w.text end
			end
		end, 4)
	end,
	onToggle = function(on) if listFrame then listFrame.Visible = on end end,
	stop = function() if listFrame then listFrame:Destroy(); listFrame = nil end end,
})

return Hud
