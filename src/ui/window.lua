-- The menu, "neon glass" style:
--   header   logo + gradient wordmark, page tabs as pills (the active one filled with the accent gradient), search, close
--   body     the page's features as cards in two balanced columns. A card: title, one-line description, live status, switch.
--            Click a card to open its settings inside it (built the first time, then kept).
--   footer   status line (role, cash, fps, ping) and version
-- Glow = a UIStroke carrying the accent gradient; it lights up on cards whose feature is on.
-- Cards are moved between the two columns on every page switch / search, so the columns always stay balanced.
local U = __import("core/util")
local Config = __import("core/config")
local Maid = __import("core/maid")
local Theme = __import("ui/theme")
local Controls = __import("ui/controls")
local Logo = __import("core/logo")

local new, corner, tween, pad = U.new, U.corner, U.tween, U.pad
local label = Controls.label

local W, H = 940, 600
local HEAD, FOOT = 74, 34

local Window = {}
Window.__index = Window

local function glowStroke(parent, thickness, transparency)
	local st = new("UIStroke", { Thickness = thickness or 1.2, Transparency = transparency or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = Color3.new(1, 1, 1), Parent = parent })
	Theme.gradient(st, 35)
	return st
end

function Window.new(opts)
	local self = setmetatable({
		maid = Maid.new(), pages = {}, pageById = {}, cards = {}, current = nil, query = "", visible = true, capturing = false,
		scale = 1, userScale = 1,
	}, Window)
	local maid = self.maid

	local gui = maid:give(U.screen(50))
	self.gui = gui
	local holder = new("Frame", { Name = "Root", Size = UDim2.fromOffset(W, H), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1, Parent = gui })
	self.holder = holder
	self.uiScale = new("UIScale", { Parent = holder })
	-- a Modal button frees the mouse while the menu is open (the game locks it to the centre in shoulder view)
	new("TextButton", { Modal = true, BackgroundTransparency = 1, Text = "", Size = UDim2.fromOffset(0, 0), Parent = holder })

	-- outer glow: soft accent-tinted halos behind the window
	for i = 1, 3 do
		local halo = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, i * 14, 1, i * 14),
			BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.82 + i * 0.05, BorderSizePixel = 0, ZIndex = 0, Parent = holder }, { corner(18 + i * 7) })
		Theme.gradient(halo, 35)
	end

	local root = new("Frame", { Name = "Window", Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, BackgroundTransparency = 0.04, ClipsDescendants = true,
		Parent = holder }, { corner(16) })
	Theme.bind(root, "BackgroundColor3", "bg")
	glowStroke(root, 1.5, 0.15)
	-- faint accent wash across the top of the glass
	local wash = new("Frame", { Size = UDim2.new(1, 0, 0, 220), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0, BorderSizePixel = 0,
		ZIndex = 0, Parent = root })
	local wg = Theme.gradient(wash, 90)
	wg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.86), NumberSequenceKeypoint.new(1, 1) })
	self.root = root

	self:_buildHeader(opts)
	self:_buildBody(opts)
	self:_bindDrag()
	self:_autoScale()

	maid:give(task.spawn(function()
		while true do
			task.wait(0.25)
			if self.visible then self:_tick() end
		end
	end))
	return self
end

-- HEADER -----------------------------------------------------------------------------------------------------------------------------
function Window:_buildHeader(opts)
	local head = new("Frame", { Size = UDim2.new(1, 0, 0, HEAD), BackgroundTransparency = 1, Parent = self.root })
	self.head = head
	Logo.Make(head, 34, UDim2.fromOffset(22, 20))
	local word = label(head, "SCRDSX", 20, "text", Theme.bold); word.Position = UDim2.fromOffset(66, 18); word.Size = UDim2.fromOffset(110, 22)
	word.TextColor3 = Color3.new(1, 1, 1); word.TextTruncate = Enum.TextTruncate.None
	Theme.gradient(word, 0)
	local sub = label(head, "ROB RUSH", 10, "dim", Theme.semi); sub.Position = UDim2.fromOffset(67, 40); sub.Size = UDim2.fromOffset(110, 14)

	-- tabs
	local tabs = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, -40, 0.5, 0), Size = UDim2.fromOffset(0, 38),
		AutomaticSize = Enum.AutomaticSize.X, BorderSizePixel = 0, Parent = head }, { corner(19), pad(4, 4, 4, 4) })
	Theme.bind(tabs, "BackgroundColor3", "panel")
	local tst = U.stroke(Theme.c.stroke); tst.Parent = tabs; Theme.bind(tst, "Color", "stroke")
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabs })
	self.tabs = tabs

	-- search
	local sb = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -64, 0.5, 0), Size = UDim2.fromOffset(170, 34), BorderSizePixel = 0,
		Parent = head }, { corner(17) })
	Theme.bind(sb, "BackgroundColor3", "panel")
	local sbSt = U.stroke(Theme.c.stroke); sbSt.Parent = sb; Theme.bind(sbSt, "Color", "stroke")
	local glass = label(sb, "⌕", 16, "dim", Theme.bold, Enum.TextXAlignment.Center); glass.Position = UDim2.fromOffset(4, 0); glass.Size = UDim2.fromOffset(28, 34)
	local box = new("TextBox", { Position = UDim2.fromOffset(30, 0), Size = UDim2.new(1, -40, 1, 0), BackgroundTransparency = 1, Font = Theme.font, TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left, PlaceholderText = "Search", ClearTextOnFocus = false, Text = "", Parent = sb })
	Theme.bind(box, "TextColor3", "text"); Theme.bind(box, "PlaceholderColor3", "dim")
	box.Focused:Connect(function() tween(sbSt, 0.15, { Color = Theme.c.accentLine }) end)
	box.FocusLost:Connect(function() tween(sbSt, 0.15, { Color = Theme.c.stroke }) end)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		self.query = box.Text:lower():gsub("^%s+", ""):gsub("%s+$", "")
		self:_filter()
	end)
	self.search = box

	-- close
	local close = new("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -20, 0.5, 0), Size = UDim2.fromOffset(34, 34), AutoButtonColor = false,
		Text = "", BorderSizePixel = 0, Parent = head }, { corner(17) })
	Theme.bind(close, "BackgroundColor3", "panel")
	local cx = label(close, "×", 20, "sub", Theme.bold, Enum.TextXAlignment.Center); cx.Size = UDim2.fromScale(1, 1)
	close.MouseEnter:Connect(function() tween(close, 0.12, { BackgroundColor3 = Theme.c.bad }); cx.TextColor3 = Color3.new(1, 1, 1) end)
	close.MouseLeave:Connect(function() tween(close, 0.12, { BackgroundColor3 = Theme.c.panel }); cx.TextColor3 = Theme.c.sub end)
	close.MouseButton1Click:Connect(function() self:setVisible(false) end)
end

function Window:addPage(p)
	local idx = #self.pages + 1
	local page = { id = p.id, name = p.name, subtitle = p.subtitle or "", index = idx }
	self.pages[idx] = page
	self.pageById[p.id] = page
	local b = new("TextButton", { Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, AutoButtonColor = false, Text = "", BorderSizePixel = 0,
		BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, LayoutOrder = idx, Parent = self.tabs }, { corner(15), pad(16, 16, 0, 0) })
	local fill = Theme.gradient(b, 0)
	local t = new("TextLabel", { Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Font = Theme.semi, TextSize = 13,
		Text = p.name, Parent = b })
	Theme.bind(t, "TextColor3", "sub")
	page.btn, page.text, page.fill = b, t, fill
	b.MouseButton1Click:Connect(function() self:setPage(p.id) end)
	b.MouseEnter:Connect(function() if self.current ~= page then t.TextColor3 = Theme.c.text end end)
	b.MouseLeave:Connect(function() if self.current ~= page then t.TextColor3 = Theme.c.sub end end)
	return page
end

function Window:setPage(id)
	local page = self.pageById[id]
	if not page then return end
	self.current = page
	for _, p in ipairs(self.pages) do
		local on = p == page
		tween(p.btn, 0.18, { BackgroundTransparency = on and 0 or 1 })
		p.text.TextColor3 = on and Color3.new(1, 1, 1) or Theme.c.sub
		p.text.Font = on and Theme.bold or Theme.semi
	end
	self.pageTitle.Text = page.name
	self.pageSub.Text = page.subtitle
	if self.query ~= "" then self.search.Text = "" end
	self:_filter()
	self.scroll.CanvasPosition = Vector2.zero
end

-- BODY -------------------------------------------------------------------------------------------------------------------------------
function Window:_buildBody(opts)
	local body = new("Frame", { Position = UDim2.fromOffset(0, HEAD), Size = UDim2.new(1, 0, 1, -(HEAD + FOOT)), BackgroundTransparency = 1, Parent = self.root })
	self.pageTitle = label(body, "", 22, "text", Theme.bold); self.pageTitle.Position = UDim2.fromOffset(26, 4); self.pageTitle.Size = UDim2.new(1, -52, 0, 26)
	self.pageSub = label(body, "", 12, "dim"); self.pageSub.Position = UDim2.fromOffset(26, 30); self.pageSub.Size = UDim2.new(1, -52, 0, 16)

	local scroll = new("ScrollingFrame", { Position = UDim2.fromOffset(0, 54), Size = UDim2.new(1, 0, 1, -54), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 3, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = body })
	Theme.bind(scroll, "ScrollBarImageColor3", "strokeHi")
	pad(22, 22, 4, 22).Parent = scroll
	local cols = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Parent = scroll })
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 14), Parent = cols })
	local function column()
		local c = new("Frame", { Size = UDim2.new(0.5, -7, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Parent = cols })
		new("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = c })
		return c
	end
	self.colA, self.colB = column(), column()
	self.scroll = scroll
	self.empty = label(scroll, "Nothing matches.", 13, "dim", Theme.font, Enum.TextXAlignment.Center)
	self.empty.Size = UDim2.new(1, 0, 0, 60); self.empty.Visible = false
	self.hidden = new("Folder", { Parent = self.root }) -- cards not on screen live here

	local foot = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, FOOT), BorderSizePixel = 0,
		BackgroundTransparency = 0.3, Parent = self.root })
	Theme.bind(foot, "BackgroundColor3", "panel")
	local st = label(foot, "", 12, "sub"); st.Position = UDim2.fromOffset(24, 0); st.Size = UDim2.new(1, -200, 1, 0); st.RichText = true
	self.statusLabel = st
	local ver = label(foot, opts.version or "", 11, "dim", Theme.font, Enum.TextXAlignment.Right); ver.AnchorPoint = Vector2.new(1, 0)
	ver.Position = UDim2.new(1, -22, 0, 0); ver.Size = UDim2.new(0, 170, 1, 0)
end

function Window:_ctx()
	if self.ctx then return self.ctx end
	self.ctx = {
		give = function(x) return self.maid:give(x) end,
		capturing = function(v) self.capturing = v end,
		notify = function(text, kind, secs) self:notify(text, kind, secs) end,
		window = self,
	}
	return self.ctx
end

-- CARDS ------------------------------------------------------------------------------------------------------------------------------
function Window:addFeature(spec)
	assert(self.pageById[spec.page], "feature " .. spec.id .. " is on unknown page " .. tostring(spec.page))
	local card = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, BackgroundTransparency = 0.15,
		Parent = self.hidden }, { corner(14) })
	Theme.bind(card, "BackgroundColor3", "panel")
	local stroke = U.stroke(Theme.c.stroke); stroke.Parent = card
	local glow = glowStroke(card, 1.4, 0); glow.Enabled = false
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Parent = card })

	local top = new("TextButton", { Size = UDim2.new(1, 0, 0, 72), BackgroundTransparency = 1, AutoButtonColor = false, Text = "", LayoutOrder = 1, Parent = card })
	local dot = new("Frame", { Position = UDim2.fromOffset(18, 21), Size = UDim2.fromOffset(8, 8), BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = top }, { corner(4) })
	Theme.gradient(dot, 35)
	local name = label(top, spec.name, 15, "text", Theme.bold); name.Position = UDim2.fromOffset(34, 14); name.Size = UDim2.new(1, -110, 0, 22)
	local desc = label(top, spec.desc or "", 12, "dim"); desc.Position = UDim2.fromOffset(18, 38); desc.Size = UDim2.new(1, -36, 0, 16)
	local status = label(top, "", 11, "accentText", Theme.semi); status.Position = UDim2.fromOffset(18, 52); status.Size = UDim2.new(1, -36, 0, 14)
	local c = { spec = spec, card = card, top = top, status = status, glow = glow, stroke = stroke, dot = dot, open = false, lives = {},
		hay = (spec.name .. " " .. (spec.desc or "") .. " " .. (spec.section or "") .. " " .. (spec.keywords or "")):lower() }

	if spec.toggle then
		local sw = Controls.switch(top, UDim2.new(1, -18, 0, 16), Vector2.new(1, 0))
		sw.set(spec.cfg.enabled)
		sw.button.MouseButton1Click:Connect(function() Config.set(spec.id, "enabled", not spec.cfg.enabled) end)
		local function lit(on)
			sw.set(on, true)
			glow.Enabled = on
			stroke.Enabled = not on
			dot.Visible = on
		end
		Config.on(spec.id, "enabled", lit)
		lit(spec.cfg.enabled)
	else
		dot.Visible = true
		local chev = label(top, "›", 20, "dim", Theme.bold, Enum.TextXAlignment.Center); chev.AnchorPoint = Vector2.new(1, 0)
		chev.Position = UDim2.new(1, -16, 0, 14); chev.Size = UDim2.fromOffset(22, 22)
		c.chev = chev
	end
	top.MouseEnter:Connect(function() tween(card, 0.12, { BackgroundTransparency = 0.02 }) end)
	top.MouseLeave:Connect(function() tween(card, 0.12, { BackgroundTransparency = 0.15 }) end)
	top.MouseButton1Click:Connect(function() self:_setOpen(c, not c.open) end)

	table.insert(self.cards, c)
	c.order = #self.cards
	return c
end

function Window:_buildSettings(c)
	local spec = c.spec
	local area = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Visible = false,
		Parent = c.card }, { pad(18, 18, 2, 18) })
	new("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = area })
	local line = new("Frame", { Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, LayoutOrder = 0, Parent = area })
	Theme.bind(line, "BackgroundColor3", "stroke")
	if spec.long then
		local l = label(area, spec.long, 12, "sub"); l.Size = UDim2.new(1, 0, 0, 0); l.AutomaticSize = Enum.AutomaticSize.Y; l.TextWrapped = true
		l.TextTruncate = Enum.TextTruncate.None; l.LayoutOrder = 1
	end
	local ctx = setmetatable({ live = function(fn) c.lives[#c.lives + 1] = fn end }, { __index = self:_ctx() })
	for i, s in ipairs(spec.settings) do
		local ok, el = pcall(Controls.build, area, s, spec.id, ctx)
		if ok and el then el.LayoutOrder = i + 1
		elseif not ok then warn("[Scrdsx Rob Rush] control " .. spec.id .. "." .. tostring(s.key or s.name) .. ": " .. tostring(el)) end
	end
	c.area = area
end

function Window:_setOpen(c, open)
	if open and not c.area then self:_buildSettings(c) end
	c.open = open
	if c.area then c.area.Visible = open end
	if c.chev then c.chev.Text = open and "⌄" or "›" end
	if open then for _, fn in ipairs(c.lives) do pcall(fn) end end
	self:_balance()
end

-- open a feature's card (and its page)
function Window:select(spec)
	for _, c in ipairs(self.cards) do
		if c.spec == spec then
			if self.query == "" and (not self.current or self.current.id ~= spec.page) then self:setPage(spec.page) end
			self:_setOpen(c, true)
			return
		end
	end
end

function Window:_visibleCards()
	local out = {}
	local q = self.query
	for _, c in ipairs(self.cards) do
		local show
		if q ~= "" then show = c.hay:find(q, 1, true) ~= nil
		else show = self.current ~= nil and c.spec.page == self.current.id end
		if show then out[#out + 1] = c end
	end
	return out
end

-- deal the visible cards into the two columns, shortest column first (open cards are tall)
function Window:_balance()
	local list = self:_visibleCards()
	local hA, hB = 0, 0
	for i, c in ipairs(list) do
		local h = 84 + (c.open and c.area and c.area.AbsoluteSize.Y / math.max(self.scale, 0.01) or 0)
		if hA <= hB then c.card.Parent = self.colA; hA = hA + h else c.card.Parent = self.colB; hB = hB + h end
		c.card.LayoutOrder = i
	end
	local shown = {}
	for _, c in ipairs(list) do shown[c] = true end
	for _, c in ipairs(self.cards) do if not shown[c] then c.card.Parent = self.hidden end end
	self.empty.Visible = #list == 0
	return #list
end

function Window:_filter()
	local n = self:_balance()
	if self.query ~= "" then
		self.pageTitle.Text = "Search"
		self.pageSub.Text = n == 0 and "nothing matches" or (n .. " result" .. (n == 1 and "" or "s"))
	elseif self.current then
		self.pageTitle.Text, self.pageSub.Text = self.current.name, self.current.subtitle
	end
end

-- LIVE TEXT --------------------------------------------------------------------------------------------------------------------------
function Window:_tick()
	for _, c in ipairs(self.cards) do
		if c.card.Parent ~= self.hidden then
			if c.spec.status then
				local ok, s = pcall(c.spec.status, c.spec.cfg)
				s = ok and tostring(s or "") or "error"
				if c.status.Text ~= s then c.status.Text = s end
			end
			if c.open then for _, fn in ipairs(c.lives) do pcall(fn) end end
		end
	end
	if self.statusFn then
		local ok, s = pcall(self.statusFn)
		if ok and s and self.statusLabel.Text ~= s then self.statusLabel.Text = s end
	end
end

function Window:setStatusSource(fn) self.statusFn = fn end

-- VISIBILITY / DRAG / SCALE ----------------------------------------------------------------------------------------------------------
function Window:setVisible(v)
	self.visible = v
	if v then
		self.holder.Visible = true
		self.uiScale.Scale = self.scale * 0.94
		tween(self.uiScale, 0.25, { Scale = self.scale }, Enum.EasingStyle.Back)
		self:_tick()
	else
		self.holder.Visible = false
	end
	if self.onVisible then pcall(self.onVisible, v) end
end

function Window:toggle() self:setVisible(not self.visible) end

function Window:_autoScale()
	local cam = workspace.CurrentCamera
	local vh = cam and cam.ViewportSize.Y or 900
	self.scale = math.clamp(vh / 980, 0.7, 1.3) * self.userScale
	self.uiScale.Scale = self.scale
end

function Window:setUserScale(s)
	self.userScale = math.clamp(s, 0.6, 1.6)
	self:_autoScale()
end

function Window:_bindDrag()
	local dragging, start, origin
	self.head.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
		dragging, start, origin = true, input.Position, self.holder.Position
	end)
	self.maid:give(U.UIS.InputChanged:Connect(function(input)
		if not dragging then return end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end
		local d = input.Position - start
		self.holder.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
	end))
	self.maid:give(U.UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
	end))
end

-- NOTIFICATIONS ----------------------------------------------------------------------------------------------------------------------
function Window:notify(text, kind, secs)
	if self.notifyMuted and kind ~= "bad" then return end
	if not self.toasts then
		local g = self.maid:give(U.screen(60))
		local area = new("Frame", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -20), Size = UDim2.fromOffset(310, 400),
			BackgroundTransparency = 1, Parent = g })
		new("UIListLayout", { Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder, Parent = area })
		self.toasts, self.toastN = area, 0
	end
	self.toastN = self.toastN + 1
	local holder = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = self.toastN,
		Parent = self.toasts })
	local card = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.fromOffset(330, 0), BorderSizePixel = 0,
		BackgroundTransparency = 0.05, Parent = holder }, { corner(12), pad(16, 14, 11, 11) })
	Theme.bind(card, "BackgroundColor3", "panel")
	if kind == "bad" or kind == "warn" then
		U.stroke(kind == "bad" and Theme.c.bad or Theme.c.warn, 0.2, 1.2).Parent = card
	else
		glowStroke(card, 1.2, 0.1)
	end
	local l = label(card, text, 13, "text"); l.Size = UDim2.new(1, 0, 0, 0); l.AutomaticSize = Enum.AutomaticSize.Y; l.TextWrapped = true
	l.TextTruncate = Enum.TextTruncate.None; l.RichText = true
	tween(card, 0.35, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Back)
	task.delay(secs or 3.5, function()
		if not card.Parent then return end
		tween(card, 0.25, { Position = UDim2.fromOffset(330, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.wait(0.26)
		holder:Destroy()
	end)
end

function Window:destroy()
	self.maid:clean()
end

return Window
