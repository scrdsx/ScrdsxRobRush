-- UI window (v7 "Slate"): a left sidebar (logo + name, grouped tab list with an accent rail on the open tab, your avatar card with
-- live fps / ping at the bottom), and a main area (page title + module count, search, close) over the scrolling page; plus search,
-- toasts, the module list HUD, show / hide / scale / blur, config get / apply and theme switching.
local UIS = game:GetService("UserInputService")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local Stats = game:GetService("Stats")
local Logo = __import("core/logo")
local Icons = __import("core/icons")
local Sfx = __import("core/sfx")
local Theme = __import("ui/theme")
local B = __import("ui/base")
local T = B.T
local tween, new, corner, pad, bind, mkStroke, text = B.tween, B.new, B.corner, B.pad, B.bind, B.mkStroke, B.text
local WHITE, BLACK = B.WHITE, B.BLACK
local guiParent, colorHex, hexColor = B.guiParent, B.colorHex, B.hexColor

local W, H = 940, 600
local SIDE_W, HEAD_H = 200, 64

local UI = {}
UI.__index = UI

function UI.new(opts)
	opts = opts or {}
	local self = setmetatable({
		tabs = {}, rows = {}, sections = {}, conns = {}, flags = {}, binds = {}, modules = {}, active = nil, visible = true,
		baseScale = 1, autoScale = 1, navOrder = 0, blurSize = 0, arrayOn = true,
	}, UI)

	local gui = new("ScreenGui", {
		Name = tostring(math.random(1e6, 9e6)), ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999,
	})
	pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)
	gui.Parent = guiParent()
	self.gui = gui

	local holder = new("Frame", { Name = "Root", Size = UDim2.fromOffset(W, H), AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), BackgroundTransparency = 1, BorderSizePixel = 0, Parent = gui })
	new("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.new(.5, 0, .5, 6), Size = UDim2.new(1, 18, 1, 18), BackgroundColor3 = BLACK,
		BackgroundTransparency = 0.82, BorderSizePixel = 0, ZIndex = 0, Parent = holder }, { corner(T.rWin + 8) })
	local root = new("Frame", { Name = "Window", Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ClipsDescendants = true, Parent = holder }, { corner(T.rWin) })
	bind(self, root, "BackgroundColor3", "bg")
	mkStroke(self, "stroke", 0).Parent = root
	self.root = holder
	self.window = root

	pcall(function()
		local b = Instance.new("BlurEffect")
		b.Name = "ScrdsxGlass"; b.Size = 0; b.Parent = Lighting
		self.blur = b
	end)
	self.scale = new("UIScale", { Scale = .96, Parent = holder })
	do
		local cam = workspace.CurrentCamera
		local vh = cam and cam.ViewportSize.Y or 800
		self.autoScale = math.clamp(vh / 840, 0.85, 1.35)
		self.baseScale = self.autoScale
	end

	-- SIDEBAR --------------------------------------------------------------------------------------------------------------------
	local side = new("Frame", { Size = UDim2.new(0, SIDE_W, 1, 0), BorderSizePixel = 0, Parent = root })
	bind(self, side, "BackgroundColor3", "side")
	local sideLine = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 1, 1, 0), BorderSizePixel = 0, Parent = side })
	bind(self, sideLine, "BackgroundColor3", "stroke")
	local brand = new("Frame", { Size = UDim2.new(1, 0, 0, HEAD_H), BackgroundTransparency = 1, Parent = side })
	Logo.Make(brand, 30, UDim2.fromOffset(16, 17))
	local title = text(self, opts.Title or "Window", 15, "text", T.bold); title.Position = UDim2.fromOffset(54, 16); title.Size = UDim2.new(1, -62, 0, 17); title.TextWrapped = false; title.TextTruncate = Enum.TextTruncate.AtEnd; title.Parent = brand
	local sub = text(self, opts.Subtitle or "", 11, "dim"); sub.Position = UDim2.fromOffset(54, 34); sub.Size = UDim2.new(1, -62, 0, 13); sub.TextWrapped = false; sub.TextTruncate = Enum.TextTruncate.AtEnd; sub.Parent = brand
	local brandLine = new("Frame", { Position = UDim2.new(0, 14, 1, -1), Size = UDim2.new(1, -28, 0, 1), BorderSizePixel = 0, Parent = brand })
	bind(self, brandLine, "BackgroundColor3", "stroke")

	local nav = new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, HEAD_H + 6), Size = UDim2.new(1, 0, 1, -(HEAD_H + 6 + 64)), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = side,
	})
	new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = nav })
	pad(10, 10, 4, 8).Parent = nav
	self.nav, self.navList = nav, nav

	-- user card: avatar, display name, fps / ping
	local me = Players.LocalPlayer
	local card = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -10), Size = UDim2.new(1, -20, 0, 46), BorderSizePixel = 0, Parent = side }, { corner(T.rCard) })
	bind(self, card, "BackgroundColor3", "panel")
	mkStroke(self, "stroke", 0).Parent = card
	local av = new("ImageLabel", { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(30, 30), BorderSizePixel = 0, Image = "", Parent = card }, { corner(6) })
	bind(self, av, "BackgroundColor3", "elem")
	task.spawn(function()
		local ok, img = pcall(function() return Players:GetUserThumbnailAsync(me.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48) end)
		if ok and av.Parent then av.Image = img end
	end)
	local who = text(self, me.DisplayName, 13, "text", T.semi); who.Position = UDim2.fromOffset(46, 8); who.Size = UDim2.new(1, -54, 0, 15); who.TextWrapped = false; who.TextTruncate = Enum.TextTruncate.AtEnd; who.Parent = card
	local statL = text(self, "-- fps", 11, "dim"); statL.Position = UDim2.fromOffset(58, 25); statL.Size = UDim2.new(1, -66, 0, 13); statL.TextWrapped = false; statL.Parent = card
	local dot = new("Frame", { Position = UDim2.fromOffset(46, 29), Size = UDim2.fromOffset(6, 6), BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(110, 214, 150), Parent = card }, { corner(3) })
	do
		local frames = 0
		table.insert(self.conns, RunService.Heartbeat:Connect(function() frames = frames + 1 end))
		task.spawn(function()
			local last = os.clock()
			while self.gui and self.gui.Parent do
				task.wait(1)
				local now = os.clock()
				local fps = math.floor(frames / math.max(now - last, 1e-3) + .5)
				frames, last = 0, now
				self.fps = fps
				if self.visible then
					local ping
					pcall(function() ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue() + .5) end)
					statL.Text = ping and ("%d fps  ·  %d ms"):format(fps, ping) or ("%d fps"):format(fps)
					dot.BackgroundColor3 = fps >= 50 and Color3.fromRGB(110, 214, 150) or (fps >= 30 and Color3.fromRGB(236, 190, 100) or Color3.fromRGB(236, 96, 96))
				end
			end
		end)
	end

	-- MAIN: header (page title, search, close) + page -------------------------------------------------------------------------------
	local main = new("Frame", { Position = UDim2.fromOffset(SIDE_W, 0), Size = UDim2.new(1, -SIDE_W, 1, 0), BackgroundTransparency = 1, Parent = root })
	local head = new("Frame", { Size = UDim2.new(1, 0, 0, HEAD_H), BackgroundTransparency = 1, Parent = main })
	local headLine = new("Frame", { Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, Parent = head })
	bind(self, headLine, "BackgroundColor3", "stroke")
	self.pageTitle = text(self, "", 18, "text", T.bold); self.pageTitle.Position = UDim2.fromOffset(24, 14); self.pageTitle.Size = UDim2.new(1, -560, 0, 20); self.pageTitle.TextWrapped = false; self.pageTitle.Parent = head
	self.pageSub = text(self, "", 11, "dim"); self.pageSub.Position = UDim2.fromOffset(24, 36); self.pageSub.Size = UDim2.new(1, -560, 0, 13); self.pageSub.TextWrapped = false; self.pageSub.Parent = head

	local bar = new("Frame", { AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -16, .5, 0), Size = UDim2.fromOffset(0, 32), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Parent = head })
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = bar })
	-- live status pill (role / cash / wanted), filled by UI:SetStatus(richText); hidden until something is set
	local pill = new("Frame", { Size = UDim2.fromOffset(0, 32), AutomaticSize = Enum.AutomaticSize.X, BorderSizePixel = 0, LayoutOrder = 0, Visible = false, Parent = bar }, { corner(T.rRow) })
	bind(self, pill, "BackgroundColor3", "panel")
	mkStroke(self, "stroke", 0).Parent = pill
	pad(12, 12, 0, 0).Parent = pill
	local pillL = new("TextLabel", { Size = UDim2.fromOffset(0, 32), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, RichText = true, Font = T.font, TextSize = 13, Text = "", Parent = pill })
	bind(self, pillL, "TextColor3", "text")
	self.statusPill, self.statusLabel = pill, pillL
	local sb = new("Frame", { Size = UDim2.fromOffset(200, 32), BorderSizePixel = 0, LayoutOrder = 1, Parent = bar }, { corner(T.rRow) })
	bind(self, sb, "BackgroundColor3", "panel")
	local sbStroke = mkStroke(self, "stroke", 0); sbStroke.Parent = sb
	local glass = text(self, "⌕", 15, "dim", T.bold, Enum.TextXAlignment.Center); glass.Position = UDim2.fromOffset(6, 0); glass.Size = UDim2.fromOffset(22, 32); glass.TextWrapped = false; glass.Parent = sb
	local box = new("TextBox", {
		BackgroundTransparency = 1, Size = UDim2.new(1, -62, 1, 0), Position = UDim2.fromOffset(30, 0), Text = "", PlaceholderText = "Search modules", ClearTextOnFocus = false,
		Font = T.font, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, Parent = sb,
	})
	bind(self, box, "TextColor3", "text"); bind(self, box, "PlaceholderColor3", "dim")
	local hintBg = new("Frame", { AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -7, .5, 0), Size = UDim2.fromOffset(18, 18), BorderSizePixel = 0, Parent = sb }, { corner(4) })
	bind(self, hintBg, "BackgroundColor3", "elem")
	local hint = text(self, "/", 11, "sub", T.bold, Enum.TextXAlignment.Center); hint.Size = UDim2.fromScale(1, 1); hint.TextWrapped = false; hint.Parent = hintBg
	self.searchBox = box
	box.Focused:Connect(function() tween(sbStroke, .15, { Color = T.strokeOn }); tween(glass, .15, { TextColor3 = T.accent }); hintBg.Visible = false end)
	box.FocusLost:Connect(function()
		tween(sbStroke, .15, { Color = T.stroke }); tween(glass, .15, { TextColor3 = T.dim })
		if box.Text == "" then hintBg.Visible = true end
	end)
	box:GetPropertyChangedSignal("Text"):Connect(function() self:_search(box.Text) end)

	local close = new("TextButton", { Size = UDim2.fromOffset(32, 32), BorderSizePixel = 0, AutoButtonColor = false, Text = "", LayoutOrder = 2, Parent = bar }, { corner(T.rRow) })
	bind(self, close, "BackgroundColor3", "panel")
	mkStroke(self, "stroke", 0).Parent = close
	local cx = text(self, "×", 18, "sub", T.bold, Enum.TextXAlignment.Center); cx.Size = UDim2.fromScale(1, 1); cx.TextWrapped = false; cx.Parent = close
	close.MouseEnter:Connect(function() tween(close, .12, { BackgroundColor3 = Color3.fromRGB(196, 70, 74) }); tween(cx, .12, { TextColor3 = WHITE }) end)
	close.MouseLeave:Connect(function() tween(close, .12, { BackgroundColor3 = T.panel }); tween(cx, .12, { TextColor3 = T.sub }) end)
	close.MouseButton1Click:Connect(function() Sfx.Play("click"); self:SetVisible(false) end)

	-- drag by the brand block or the page header
	do
		local dragging, start, origin
		local function begin(i, guard)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				if guard then
					local p, a, z = i.Position, bar.AbsolutePosition, bar.AbsoluteSize
					if p.X >= a.X and p.X <= a.X + z.X and p.Y >= a.Y and p.Y <= a.Y + z.Y then return end
				end
				dragging, start, origin = true, i.Position, holder.Position
			end
		end
		brand.InputBegan:Connect(function(i) begin(i, false) end)
		head.InputBegan:Connect(function(i) begin(i, true) end)
		table.insert(self.conns, UIS.InputChanged:Connect(function(i)
			if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
				local d = i.Position - start
				holder.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
			end
		end))
		table.insert(self.conns, UIS.InputEnded:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
		end))
	end

	local content = new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, HEAD_H), Size = UDim2.new(1, 0, 1, -HEAD_H), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 2,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = main,
	})
	bind(self, content, "ScrollBarImageColor3", "off")
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = content })
	pad(18, 20, 16, 20).Parent = content
	self.content = content
	self.panel = { mod = nil }

	-- OVERLAY (dropdown lists, colour popups) ----------------------------------------------------------------------------
	self.overlay = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 50, Parent = gui })

	-- TOASTS (bottom right, stack upwards) + MODULE LIST (top right) ---------------------------------------------------------------
	self.toasts = new("Frame", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16), Size = UDim2.fromOffset(330, 480), BackgroundTransparency = 1, Parent = gui })
	new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder, Parent = self.toasts })
	self.toastN = 0
	self.array = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12), Size = UDim2.fromOffset(320, 600), BackgroundTransparency = 1, Parent = gui })
	new("UIListLayout", { Padding = UDim.new(0, 2), HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder, Parent = self.array })

	tween(self.scale, .35, { Scale = self.baseScale }, Enum.EasingStyle.Quint)
	Sfx.Preload()
	task.delay(.1, function() Sfx.Play("open") end)
	if self.blur and self.blurSize > 0 then tween(self.blur, .4, { Size = self.blurSize }) end
	return self
end

-- TABS ----------------------------------------------------------------------------------------------------------------------
-- opts: { Icon = n, Section = "Combat" }. A tab is a row in the sidebar (icon + name + a count chip when modules are on). A small
-- caps heading starts each section. The open tab gets a tinted row and an accent rail on its left edge.
function UI:Tab(name, opts)
	opts = opts or {}
	local idx = #self.tabs + 1
	if opts.Section and opts.Section ~= self.lastNavSection then
		self.navOrder = self.navOrder + 1
		local h = new("Frame", { Size = UDim2.new(1, 0, 0, self.lastNavSection and 30 or 22), BackgroundTransparency = 1, LayoutOrder = self.navOrder, Parent = self.navList })
		local l = text(self, opts.Section:upper(), 10, "dim", T.bold); l.Position = UDim2.fromOffset(10, 0); l.Size = UDim2.new(1, -20, 1, -4); l.TextYAlignment = Enum.TextYAlignment.Bottom; l.TextWrapped = false; l.Parent = h
		self.lastNavSection = opts.Section
	end
	self.navOrder = self.navOrder + 1
	local tab
	local btn = new("TextButton", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, AutoButtonColor = false, Text = "", LayoutOrder = self.navOrder, BorderSizePixel = 0, Parent = self.navList }, { corner(T.rRow) })
	bind(self, btn, "BackgroundColor3", "accentDim")
	local rail = new("Frame", { AnchorPoint = Vector2.new(0, .5), Position = UDim2.new(0, 0, .5, 0), Size = UDim2.fromOffset(3, 0), BorderSizePixel = 0, Parent = btn }, { corner(2) })
	bind(self, rail, "BackgroundColor3", "accent")
	local ico = opts.Icon and Icons.Make(btn, opts.Icon, 15, UDim2.fromOffset(12, 10))
	local function onCol() return self.active == tab and T.text or T.sub end
	if ico then bind(self, ico, "ImageColor3", function() return self.active == tab and T.accent or T.dim end) end
	local txt = text(self, name, 13, "sub", T.semi); txt.Position = UDim2.fromOffset(ico and 36 or 14, 0); txt.Size = UDim2.new(1, -80, 1, 0); txt.TextWrapped = false; txt.Parent = btn
	bind(self, txt, "TextColor3", onCol)
	local badgeBg = new("Frame", { AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -8, .5, 0), Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X, BorderSizePixel = 0, Visible = false, Parent = btn }, { corner(4), pad(5, 5, 0, 0) })
	bind(self, badgeBg, "BackgroundColor3", "elem")
	local badge = text(self, "", 10, "sub", T.bold, Enum.TextXAlignment.Center); badge.Size = UDim2.fromOffset(0, 16); badge.AutomaticSize = Enum.AutomaticSize.X; badge.TextWrapped = false; badge.Parent = badgeBg

	local page = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = idx, Visible = false, Parent = self.content })
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = page })
	local header = text(self, name:upper(), 11, "dim", T.bold)
	header.Size = UDim2.new(1, 0, 0, 22); header.LayoutOrder = -1; header.Visible = false; header.TextWrapped = false; header.TextYAlignment = Enum.TextYAlignment.Bottom; header.Parent = page

	tab = { name = name, btn = btn, txt = txt, ico = ico, badge = badge, badgeBg = badgeBg, rail = rail, page = page, header = header, win = self, index = idx, iconIdx = opts.Icon, modCount = 0, onCount = 0 }
	tab.refreshBadge = function()
		badgeBg.Visible = tab.onCount > 0
		badge.Text = tostring(tab.onCount)
		if self.active == tab then self:_pageSub(tab) end
	end
	setmetatable(tab, { __index = UI.TabMethods })
	table.insert(self.tabs, tab)

	btn.MouseEnter:Connect(function()
		if self.active ~= tab then tween(txt, .12, { TextColor3 = T.text }); tween(btn, .12, { BackgroundTransparency = 0.6 }) end
	end)
	btn.MouseLeave:Connect(function()
		if self.active ~= tab then tween(txt, .12, { TextColor3 = T.sub }); tween(btn, .15, { BackgroundTransparency = 1 }) end
	end)
	btn.MouseButton1Click:Connect(function()
		if self.searchBox.Text ~= "" then self.searchBox.Text = "" end
		if self.active ~= tab then Sfx.Play("tab") end
		self:Select(tab)
	end)
	if not self.active then self:Select(tab) end
	return tab
end

function UI:_pageSub(tab)
	local parts = {}
	if tab.modCount > 0 then parts[#parts + 1] = tab.modCount .. (tab.modCount == 1 and " module" or " modules") end
	if tab.onCount > 0 then parts[#parts + 1] = tab.onCount .. " active" end
	self.pageSub.Text = #parts > 0 and table.concat(parts, "  ·  ") or ""
end

function UI:Select(tab)
	self.active = tab
	self:_closePopup()
	for _, t in ipairs(self.tabs) do
		local on = t == tab
		tween(t.txt, .18, { TextColor3 = on and T.text or T.sub })
		tween(t.btn, .18, { BackgroundTransparency = on and 0 or 1 })
		tween(t.rail, .25, { Size = UDim2.fromOffset(3, on and 18 or 0) }, Enum.EasingStyle.Quart)
		if t.ico then tween(t.ico, .18, { ImageColor3 = on and T.accent or T.dim }) end
		if not on then t.page.Visible = false end
	end
	self.pageTitle.Text = tab.name
	self:_pageSub(tab)
	tab.page.Visible = true
	self.content.CanvasPosition = Vector2.zero
end

-- v3 compatibility: "panels" are the settings inside a module card now
function UI:OpenPanel(mod) if mod and mod.setOpen then mod.setOpen(true) end end
function UI:ClosePanel() end

-- SEARCH ----------------------------------------------------------------------------------------------------------------------
function UI:_search(q)
	q = q:lower():gsub("^%s+", ""):gsub("%s+$", "")
	if q == "" then
		for _, t in ipairs(self.tabs) do t.header.Visible = false; t.page.Visible = t == self.active end
		for _, r in ipairs(self.rows) do r.frame.Visible = true end
		for _, sec in ipairs(self.sections) do
			if sec.collapsed then for _, fr in ipairs(sec.rows) do fr.Visible = false end end
		end
		if self.active then self.pageTitle.Text = self.active.name; self:_pageSub(self.active) end
		return
	end
	self:_closePopup()
	local hits, n = {}, 0
	for _, r in ipairs(self.rows) do
		if r.keep then
			r.frame.Visible = true
		else
			local m = r.name:find(q, 1, true) ~= nil or r.tab.name:lower():find(q, 1, true) ~= nil
			r.frame.Visible = m
			if m then hits[r.tab] = true; n = n + 1 end
		end
	end
	for _, t in ipairs(self.tabs) do
		local has = hits[t] == true
		t.header.Visible = has
		t.page.Visible = has
	end
	self.pageTitle.Text = "Search"
	self.pageSub.Text = n .. (n == 1 and " result" or " results") .. " for \"" .. q .. "\""
	self.content.CanvasPosition = Vector2.zero
end

-- TOASTS ----------------------------------------------------------------------------------------------------------------------
local KINDS = {
	info = { color = Color3.fromRGB(122, 162, 255), sound = "notify", title = "Info" },
	success = { color = Color3.fromRGB(110, 214, 150), sound = "success", title = "Done" },
	warn = { color = Color3.fromRGB(240, 120, 104), sound = "warn", title = "Heads up" },
}
local function guessKind(textv)
	local l = textv:lower()
	if l:find("not found", 1, true) or l:find("failed", 1, true) or l:find("error", 1, true) or l:find("nothing", 1, true)
		or l:find("missing", 1, true) or l:find("can't", 1, true) or l:find("cannot", 1, true) or l:find("staff", 1, true) then return "warn" end
	if l:find("loaded", 1, true) or l:find("restored", 1, true) or l:find("applied", 1, true) or l:find("saved", 1, true) or l:find(" on", 1, true) then return "success" end
	return "info"
end

function UI:SetStatus(rich)
	if not self.statusLabel then return end
	local on = rich ~= nil and rich ~= ""
	self.statusPill.Visible = on
	if on and self.statusLabel.Text ~= rich then self.statusLabel.Text = rich end
end

function UI:Notify(str, seconds, kind)
	str = tostring(str)
	kind = KINDS[kind or ""] and kind or guessKind(str)
	local K = KINDS[kind]
	seconds = seconds or 3
	Sfx.Play(K.sound, .7)
	-- a slate card in the bottom right: a coloured rail on the left, a small caps title, the message, a timer line along the bottom.
	-- Slides in from the right, slides back out.
	self.toastN = (self.toastN or 0) + 1
	local slot = new("Frame", { Size = UDim2.fromOffset(300, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = self.toastN, Parent = self.toasts })
	local card = new("CanvasGroup", { Position = UDim2.fromOffset(40, 0), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, GroupTransparency = 1, Parent = slot }, { corner(T.rCard) })
	bind(self, card, "BackgroundColor3", "panel")
	mkStroke(self, "stroke", 0).Parent = card
	new("Frame", { Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = K.color, BorderSizePixel = 0, Parent = card })
	local body = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Parent = card }, { pad(14, 12, 9, 11) })
	new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = body })
	local t = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 13), Text = K.title:upper(), Font = T.bold, TextSize = 10, TextColor3 = K.color, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, Parent = body })
	local l = text(self, str, 13, "text"); l.Size = UDim2.new(1, 0, 0, 0); l.AutomaticSize = Enum.AutomaticSize.Y; l.LayoutOrder = 2; l.Parent = body
	local bar = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 3, 1, 0), Size = UDim2.new(1, -3, 0, 1), BackgroundColor3 = K.color, BackgroundTransparency = 0.4, BorderSizePixel = 0, Parent = card })
	tween(card, .3, { Position = UDim2.fromOffset(0, 0), GroupTransparency = 0 }, Enum.EasingStyle.Quart)
	tween(bar, seconds, { Size = UDim2.new(0, 0, 0, 1) }, Enum.EasingStyle.Linear)
	task.delay(seconds, function()
		if not slot.Parent then return end
		tween(card, .22, { Position = UDim2.fromOffset(40, 0), GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.wait(.24)
		pcall(function() slot:Destroy() end)
	end)
	return l, t
end

-- MODULE LIST (HUD) -----------------------------------------------------------------------------------------------------------
-- every module that is on, longest name first, top right. Rebuilt only when a module changes (never per frame).
-- Slate rows: dark translucent strip, an accent rail on the LEFT that fades down the list, right-aligned text, 2 px gaps.
function UI:_refreshArray()
	local arr = self.array
	if not arr then return end
	for _, c in ipairs(arr:GetChildren()) do if c:IsA("Frame") then c:Destroy() end end
	if not self.arrayOn then return end
	local list = {}
	for _, m in ipairs(self.modules) do
		if m.get() and not m.hidden then
			local w = 0
			pcall(function() w = TextService:GetTextSize(m.name, 13, T.semi, Vector2.new(1000, 40)).X end)
			list[#list + 1] = { name = m.name, w = w }
		end
	end
	table.sort(list, function(a, b) return a.w > b.w end)
	for i, e in ipairs(list) do
		local row = new("Frame", { Size = UDim2.fromOffset(e.w + 26, 22), BackgroundColor3 = T.bg, BackgroundTransparency = 0.2, BorderSizePixel = 0, LayoutOrder = i, Parent = arr }, { corner(4) })
		new("Frame", { Size = UDim2.new(0, 2, 1, -8), Position = UDim2.fromOffset(4, 4), BackgroundColor3 = T.accent:Lerp(T.gradB, (i - 1) / math.max(#list - 1, 1)), BorderSizePixel = 0, Parent = row }, { corner(1) })
		new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -20, 1, 0), Text = e.name, Font = T.semi, TextSize = 13,
			TextColor3 = T.text, TextXAlignment = Enum.TextXAlignment.Right, Parent = row })
	end
end
function UI:SetArrayList(v) self.arrayOn = v; self:_refreshArray() end

-- WINDOW STATE -----------------------------------------------------------------------------------------------------------------
function UI:_closePopup()
	if self.openPopup then pcall(self.openPopup); self.openPopup = nil end
end

function UI:SetVisible(v)
	self.visible = v
	if not v then
		if self.openPicker then pcall(function() self.openPicker:Close() end) end
		self:_closePopup()
	end
	if v then
		self.root.Visible = true
		Sfx.Play("open")
		if self.blur and self.blurSize > 0 then tween(self.blur, .3, { Size = self.blurSize }) end
		tween(self.scale, .28, { Scale = self.baseScale }, Enum.EasingStyle.Quint)
	else
		pcall(function() self.searchBox:ReleaseFocus() end)
		Sfx.Play("close")
		if self.blur then tween(self.blur, .2, { Size = 0 }) end
		tween(self.scale, .16, { Scale = self.baseScale * .96 })
		task.delay(.18, function() if not self.visible then self.root.Visible = false end end)
	end
end
function UI:Toggle() self:SetVisible(not self.visible) end

function UI:SetScale(s)
	self.baseScale = (self.autoScale or 1) * s
	tween(self.scale, .2, { Scale = self.baseScale })
end

function UI:SetBlur(size)
	self.blurSize = size
	if self.blur and self.visible then tween(self.blur, .3, { Size = size }) end
end

function UI:Destroy()
	pcall(function() if self.blur then self.blur:Destroy() end end)
	for _, c in ipairs(self.conns) do pcall(function() c:Disconnect() end) end
	self.gui:Destroy()
end

-- every saved setting: toggles, sliders, keybinds, colours, text boxes and choices
function UI:GetConfig()
	local out = {}
	for id, f in pairs(self.flags) do
		local ok, v = pcall(function() return f.obj:Get() end)
		if ok and v ~= nil then
			if f.kind == "key" then v = v and v.Name or ""
			elseif f.kind == "color" then v = colorHex(v) end
			out[id] = v
		end
	end
	return out
end

-- sliders and keybinds first, toggles last: a module reads its sliders when it turns on
function UI:ApplyConfig(cfg)
	for pass = 1, 2 do
		for id, f in pairs(self.flags) do
			local v = cfg[id]
			if v ~= nil and ((f.kind == "toggle") == (pass == 2)) then
				pcall(function()
					if f.kind == "key" then
						f.obj:Set(v ~= "" and Enum.KeyCode[v] or nil)
					elseif f.kind == "color" then
						local c = hexColor(v)
						if c and colorHex(f.obj:Get()) ~= colorHex(c) then f.obj:Set(c) end
					elseif f.obj:Get() ~= v then
						f.obj:Set(v)
					end
				end)
			end
		end
	end
end

-- THEME -----------------------------------------------------------------------------------------------------------------------
UI.Palette, UI.Remap, UI.PaletteMap = Theme.Palette, Theme.Remap, Theme.PaletteMap
-- applies a palette: every bound colour is recomputed; returns the colour map so the HUD can follow
function UI:ApplyPalette(P)
	local map = Theme.PaletteMap(Theme.cur, P)
	for _, k in ipairs(Theme.KEYS) do if P[k] then T[k] = P[k]; Theme.cur[k] = P[k] end end
	for _, b in ipairs(self.binds) do
		pcall(function() b[1][b[2]] = b[3]() end)
	end
	self:_refreshArray()
	return map
end

UI.Theme = T
return UI
