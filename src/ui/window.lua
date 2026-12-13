-- The menu: one panel, three columns.
--   rail    (left)   logo, one icon per page, your avatar
--   list    (middle) page title + search, the page's features as rows (name, one-line description, live status, on/off switch),
--                    a status bar at the bottom (role, cash, fps, ping)
--   drawer  (right)  the selected feature: title, description, its settings
-- All rows of all pages live in ONE list; switching page or searching only changes which rows are visible, so the menu is built once.
-- A drawer is built the first time its feature is selected and kept (controls subscribe to Config once, no rebuild churn).
local U = __import("core/util")
local Config = __import("core/config")
local Maid = __import("core/maid")
local Theme = __import("ui/theme")
local Controls = __import("ui/controls")
local Icons = __import("core/icons")
local Logo = __import("core/logo")

local new, corner, tween, pad = U.new, U.corner, U.tween, U.pad
local label = Controls.label

local W, H = 900, 560
local RAIL, DRAWER, HEAD, FOOT = 64, 300, 70, 34

local Window = {}
Window.__index = Window

local function hairline(parent, props, token)
	local f = new("Frame", props)
	f.BorderSizePixel = 0
	Theme.bind(f, "BackgroundColor3", token or "stroke")
	f.Parent = parent
	return f
end

function Window.new(opts)
	local self = setmetatable({
		maid = Maid.new(), pages = {}, pageById = {}, rows = {}, sections = {}, drawers = {}, live = {},
		current = nil, selected = nil, query = "", visible = true, capturing = false, scale = 1, userScale = 1,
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
	-- soft shadow: three stacked translucent plates
	for i = 1, 3 do
		new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 4 + i * 2), Size = UDim2.new(1, i * 10, 1, i * 10),
			BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.86 + i * 0.03, BorderSizePixel = 0, ZIndex = 0, Parent = holder }, { corner(14 + i * 5) })
	end
	local root = new("Frame", { Name = "Window", Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ClipsDescendants = true, Parent = holder }, { corner(12) })
	Theme.bind(root, "BackgroundColor3", "bg")
	local rootStroke = U.stroke(Theme.c.stroke); rootStroke.Parent = root; Theme.bind(rootStroke, "Color", "stroke")
	self.root = root

	self:_buildRail(opts)
	self:_buildList(opts)
	self:_buildDrawer()
	self:_bindDrag()
	self:_autoScale()

	-- live text (row statuses, open drawer info, status bar) refreshes 4x a second, only while the menu is open
	maid:give(task.spawn(function()
		while true do
			task.wait(0.25)
			if self.visible then self:_tick() end
		end
	end))
	return self
end

-- RAIL -------------------------------------------------------------------------------------------------------------------------------
function Window:_buildRail(opts)
	local rail = new("Frame", { Size = UDim2.new(0, RAIL, 1, 0), BorderSizePixel = 0, Parent = self.root })
	Theme.bind(rail, "BackgroundColor3", "rail")
	hairline(rail, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 1, 1, 0) })
	Logo.Make(rail, 32, UDim2.fromOffset((RAIL - 32) / 2, 19))
	self.rail = rail
	self.railList = new("Frame", { Position = UDim2.fromOffset(0, HEAD + 4), Size = UDim2.new(1, 0, 1, -(HEAD + 4 + 64)), BackgroundTransparency = 1, Parent = rail })
	new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Parent = self.railList })

	-- tooltip that follows the hovered rail button
	local tip = new("TextLabel", { Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, BorderSizePixel = 0, Font = Theme.semi, TextSize = 12,
		Visible = false, ZIndex = 20, Parent = self.root }, { corner(6), pad(10, 10, 0, 0) })
	Theme.bind(tip, "BackgroundColor3", "elem"); Theme.bind(tip, "TextColor3", "text")
	self.tip = tip

	-- avatar
	local me = U.lp
	local av = new("ImageLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(34, 34), BorderSizePixel = 0,
		Parent = rail }, { corner(17) })
	Theme.bind(av, "BackgroundColor3", "elem")
	local avSt = U.stroke(Theme.c.accentLine, 0, 1.5); avSt.Parent = av; Theme.bind(avSt, "Color", "accentLine")
	self.maid:give(task.spawn(function()
		local ok, img = pcall(U.Players.GetUserThumbnailAsync, U.Players, me.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
		if ok and av.Parent then av.Image = img end
	end))
end

function Window:addPage(p)
	local idx = #self.pages + 1
	local page = { id = p.id, name = p.name, subtitle = p.subtitle or "", index = idx }
	self.pages[idx] = page
	self.pageById[p.id] = page

	local b = new("TextButton", { Size = UDim2.fromOffset(44, 44), AutoButtonColor = false, Text = "", BorderSizePixel = 0, LayoutOrder = idx, Parent = self.railList }, { corner(10) })
	b.BackgroundTransparency = 1
	Theme.bind(b, "BackgroundColor3", "accentSoft")
	local ico = Icons.Make(b, p.icon, 20, UDim2.new(0.5, -10, 0.5, -10))
	if not ico then -- executor can't load images: first letter instead
		ico = label(b, p.name:sub(1, 1), 16, "sub", Theme.bold, Enum.TextXAlignment.Center); ico.Size = UDim2.fromScale(1, 1)
	end
	local bar = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -10, 0.5, 0), Size = UDim2.fromOffset(3, 0), BorderSizePixel = 0, Parent = b }, { corner(2) })
	Theme.bind(bar, "BackgroundColor3", "accent")
	page.btn, page.ico, page.bar = b, ico, bar

	b.MouseButton1Click:Connect(function() self:setPage(p.id) end)
	b.MouseEnter:Connect(function()
		self.tip.Text = p.name
		-- AbsolutePosition is in scaled screen pixels, offsets inside the window are not
		self.tip.Position = UDim2.fromOffset(RAIL + 6, (b.AbsolutePosition.Y - self.root.AbsolutePosition.Y) / self.scale + 9)
		self.tip.Visible = true
		if self.current ~= page then tween(b, 0.12, { BackgroundTransparency = 0.5 }) end
	end)
	b.MouseLeave:Connect(function()
		self.tip.Visible = false
		if self.current ~= page then tween(b, 0.12, { BackgroundTransparency = 1 }) end
	end)

	-- the page header shown above its rows while searching
	local hdr = new("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, LayoutOrder = idx * 10000, Visible = false, Parent = self.list })
	local hl = label(hdr, p.name:upper(), 12, "accentText", Theme.bold); hl.Size = UDim2.new(1, 0, 1, 0); hl.TextYAlignment = Enum.TextYAlignment.Bottom
	page.header = hdr
	page.sections = {}
	return page
end

local function paintIcon(ico, color)
	if ico:IsA("ImageLabel") then ico.ImageColor3 = color else ico.TextColor3 = color end
end

function Window:setPage(id)
	local page = self.pageById[id]
	if not page then return end
	self.current = page
	for _, p in ipairs(self.pages) do
		local on = p == page
		tween(p.btn, 0.15, { BackgroundTransparency = on and 0 or 1 })
		tween(p.bar, 0.18, { Size = UDim2.fromOffset(3, on and 20 or 0) })
		paintIcon(p.ico, on and Theme.c.accent or Theme.c.sub)
	end
	self.pageTitle.Text = page.name
	self.pageSub.Text = page.subtitle
	if self.query ~= "" then self.search.Text = "" end
	self:_filter()
	self.list.CanvasPosition = Vector2.zero
	-- select the first feature of the page when nothing on it is selected
	if not (self.selected and self.selected.page == id) then
		for _, r in ipairs(self.rows) do
			if r.spec.page == id then self:select(r.spec); break end
		end
	end
end

-- LIST -------------------------------------------------------------------------------------------------------------------------------
function Window:_buildList(opts)
	local body = new("Frame", { Position = UDim2.fromOffset(RAIL, 0), Size = UDim2.new(1, -(RAIL + DRAWER), 1, 0), BackgroundTransparency = 1, Parent = self.root })
	self.body = body
	local head = new("Frame", { Size = UDim2.new(1, 0, 0, HEAD), BackgroundTransparency = 1, Parent = body })
	self.head = head
	self.pageTitle = label(head, "", 20, "text", Theme.bold); self.pageTitle.Position = UDim2.fromOffset(24, 16); self.pageTitle.Size = UDim2.new(1, -230, 0, 22)
	self.pageSub = label(head, "", 12, "dim"); self.pageSub.Position = UDim2.fromOffset(24, 40); self.pageSub.Size = UDim2.new(1, -230, 0, 14)

	-- search
	local sb = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.5, 0), Size = UDim2.fromOffset(190, 32), BorderSizePixel = 0,
		Parent = head }, { corner(8) })
	Theme.bind(sb, "BackgroundColor3", "row")
	local sbSt = U.stroke(Theme.c.stroke); sbSt.Parent = sb; Theme.bind(sbSt, "Color", "stroke")
	local glass = label(sb, "⌕", 16, "dim", Theme.bold, Enum.TextXAlignment.Center); glass.Size = UDim2.fromOffset(30, 32)
	local box = new("TextBox", { Position = UDim2.fromOffset(28, 0), Size = UDim2.new(1, -36, 1, 0), BackgroundTransparency = 1, Font = Theme.font, TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left, PlaceholderText = "Search everything", ClearTextOnFocus = false, Text = "", Parent = sb })
	Theme.bind(box, "TextColor3", "text"); Theme.bind(box, "PlaceholderColor3", "dim")
	box.Focused:Connect(function() tween(sbSt, 0.15, { Color = Theme.c.accentLine }) end)
	box.FocusLost:Connect(function() tween(sbSt, 0.15, { Color = Theme.c.stroke }) end)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		self.query = box.Text:lower():gsub("^%s+", ""):gsub("%s+$", "")
		self:_filter()
	end)
	self.search = box
	hairline(head, { Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1) })

	local list = new("ScrollingFrame", { Position = UDim2.fromOffset(0, HEAD), Size = UDim2.new(1, 0, 1, -(HEAD + FOOT)), BackgroundTransparency = 1,
		BorderSizePixel = 0, ScrollBarThickness = 3, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = body })
	Theme.bind(list, "ScrollBarImageColor3", "strokeHi")
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	pad(18, 18, 12, 16).Parent = list
	self.list = list

	-- status bar
	local foot = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, FOOT), BackgroundTransparency = 1, Parent = body })
	hairline(foot, { Size = UDim2.new(1, 0, 0, 1) })
	local st = label(foot, "", 12, "sub"); st.Position = UDim2.fromOffset(20, 0); st.Size = UDim2.new(1, -40, 1, 0); st.RichText = true
	self.statusLabel = st
	local ver = label(foot, opts.version or "", 11, "dim", Theme.font, Enum.TextXAlignment.Right); ver.AnchorPoint = Vector2.new(1, 0)
	ver.Position = UDim2.new(1, -18, 0, 0); ver.Size = UDim2.new(0, 160, 1, 0)
end

local function sectionKey(spec) return spec.page .. "/" .. (spec.section or "") end

function Window:addFeature(spec)
	local page = self.pageById[spec.page]
	assert(page, "feature " .. spec.id .. " is on unknown page " .. tostring(spec.page))
	-- section header (first time this section shows up on the page)
	local key = sectionKey(spec)
	local sec = self.sections[key]
	if not sec then
		local n = 0
		for _ in pairs(page.sections) do n = n + 1 end
		sec = { order = page.index * 10000 + (n + 1) * 100, rows = {}, page = page }
		page.sections[key] = sec
		self.sections[key] = sec
		if spec.section then
			local f = new("Frame", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, LayoutOrder = sec.order, Parent = self.list })
			local l = label(f, spec.section:upper(), 11, "dim", Theme.semi); l.Size = UDim2.new(1, 0, 1, 0); l.TextYAlignment = Enum.TextYAlignment.Bottom
			sec.header = f
		end
	end

	local row = new("TextButton", { Size = UDim2.new(1, 0, 0, 58), AutoButtonColor = false, Text = "", BorderSizePixel = 0,
		LayoutOrder = sec.order + #sec.rows + 1, Parent = self.list }, { corner(9) })
	Theme.bind(row, "BackgroundColor3", "row")
	local st = U.stroke(Theme.c.stroke); st.Parent = row
	local name = label(row, spec.name, 14, "text", Theme.semi); name.Position = UDim2.fromOffset(16, 11); name.Size = UDim2.new(1, -200, 0, 18)
	local desc = label(row, spec.desc or "", 12, "dim"); desc.Position = UDim2.fromOffset(16, 31); desc.Size = UDim2.new(1, -200, 0, 15)
	local status = label(row, "", 12, "accentText", Theme.font, Enum.TextXAlignment.Right); status.AnchorPoint = Vector2.new(1, 0.5)
	status.Size = UDim2.fromOffset(150, 16)
	local r = { spec = spec, row = row, stroke = st, status = status, page = spec.page, section = sec,
		hay = (spec.name .. " " .. (spec.desc or "") .. " " .. (spec.section or "") .. " " .. (spec.keywords or "")):lower() }
	if spec.toggle then
		local sw = Controls.switch(row, UDim2.new(1, -16, 0.5, 0), Vector2.new(1, 0.5))
		sw.set(spec.cfg.enabled)
		sw.button.MouseButton1Click:Connect(function() Config.set(spec.id, "enabled", not spec.cfg.enabled) end)
		Config.on(spec.id, "enabled", function(v) sw.set(v, true) end)
		status.Position = UDim2.new(1, -62, 0.5, 0)
		r.switch = sw
	else
		local chev = label(row, "›", 18, "dim", Theme.bold, Enum.TextXAlignment.Center); chev.AnchorPoint = Vector2.new(1, 0.5)
		chev.Position = UDim2.new(1, -14, 0.5, -1); chev.Size = UDim2.fromOffset(20, 20)
		status.Position = UDim2.new(1, -40, 0.5, 0)
	end
	local function paint()
		local sel = self.selected == spec
		row.BackgroundColor3 = sel and Theme.c.hover or Theme.c.row
		st.Color = sel and Theme.c.accentLine or Theme.c.stroke
	end
	r.paint = paint
	row.MouseEnter:Connect(function() if self.selected ~= spec then tween(row, 0.12, { BackgroundColor3 = Theme.c.hover }) end end)
	row.MouseLeave:Connect(function() if self.selected ~= spec then tween(row, 0.12, { BackgroundColor3 = Theme.c.row }) end end)
	row.MouseButton1Click:Connect(function() self:select(spec) end)
	Theme.onChange(paint)
	paint()
	table.insert(sec.rows, r)
	table.insert(self.rows, r)
	self:_filter()
	return r
end

function Window:_filter()
	local q = self.query
	local searching = q ~= ""
	local pageHits = {}
	for _, r in ipairs(self.rows) do
		local show
		if searching then show = r.hay:find(q, 1, true) ~= nil
		else show = self.current ~= nil and r.page == self.current.id end
		r.row.Visible = show
		if show then pageHits[r.page] = true end
	end
	for _, sec in pairs(self.sections) do
		if sec.header then
			local any = false
			for _, r in ipairs(sec.rows) do if r.row.Visible then any = true; break end end
			sec.header.Visible = any and not searching
		end
	end
	for _, p in ipairs(self.pages) do p.header.Visible = searching and pageHits[p.id] == true end
	if self.pageTitle then
		if searching then
			self.pageTitle.Text = "Search"
			local n = 0
			for _, r in ipairs(self.rows) do if r.row.Visible then n = n + 1 end end
			self.pageSub.Text = n == 0 and "nothing matches" or (n .. " match" .. (n == 1 and "" or "es"))
		elseif self.current then
			self.pageTitle.Text, self.pageSub.Text = self.current.name, self.current.subtitle
		end
	end
end

-- DRAWER -----------------------------------------------------------------------------------------------------------------------------
function Window:_buildDrawer()
	local d = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, DRAWER, 1, 0), BorderSizePixel = 0, Parent = self.root })
	Theme.bind(d, "BackgroundColor3", "panel")
	hairline(d, { Size = UDim2.new(0, 1, 1, 0) })
	self.drawer = d
	local empty = label(d, "Pick a feature to see its settings", 13, "dim", Theme.font, Enum.TextXAlignment.Center)
	empty.Size = UDim2.fromScale(1, 1)
	self.drawerEmpty = empty
	-- close button for the whole menu, top-right of the drawer
	local close = new("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(28, 28), AutoButtonColor = false,
		Text = "", BorderSizePixel = 0, ZIndex = 5, Parent = d }, { corner(7) })
	Theme.bind(close, "BackgroundColor3", "elem")
	local cx = label(close, "×", 18, "sub", Theme.bold, Enum.TextXAlignment.Center); cx.Size = UDim2.fromScale(1, 1); cx.ZIndex = 5
	close.MouseEnter:Connect(function() tween(close, 0.12, { BackgroundColor3 = Theme.c.bad }); cx.TextColor3 = Color3.new(1, 1, 1) end)
	close.MouseLeave:Connect(function() tween(close, 0.12, { BackgroundColor3 = Theme.c.elem }); cx.TextColor3 = Theme.c.sub end)
	close.MouseButton1Click:Connect(function() self:setVisible(false) end)
end

function Window:_ctx()
	if self.ctx then return self.ctx end
	local ctx = {}
	ctx.give = function(x) return self.maid:give(x) end
	ctx.capturing = function(v) self.capturing = v end
	ctx.notify = function(text, kind, secs) self:notify(text, kind, secs) end
	ctx.window = self
	self.ctx = ctx
	return ctx
end

function Window:_drawerFor(spec)
	local dr = self.drawers[spec]
	if dr then return dr end
	local frame = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = self.drawer })
	local title = label(frame, spec.name, 17, "text", Theme.bold); title.Position = UDim2.fromOffset(20, 18); title.Size = UDim2.new(1, -110, 0, 22)
	local desc = label(frame, spec.long or spec.desc or "", 12, "sub")
	desc.Position = UDim2.fromOffset(20, 46); desc.Size = UDim2.new(1, -40, 0, 0); desc.AutomaticSize = Enum.AutomaticSize.Y
	desc.TextWrapped = true; desc.TextTruncate = Enum.TextTruncate.None; desc.TextYAlignment = Enum.TextYAlignment.Top
	if spec.toggle then
		local sw = Controls.switch(frame, UDim2.new(1, -52, 0, 20), Vector2.new(1, 0))
		sw.set(spec.cfg.enabled)
		sw.button.MouseButton1Click:Connect(function() Config.set(spec.id, "enabled", not spec.cfg.enabled) end)
		Config.on(spec.id, "enabled", function(v) sw.set(v, true) end)
	end
	local body = new("ScrollingFrame", { Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 3, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = frame })
	Theme.bind(body, "ScrollBarImageColor3", "strokeHi")
	local bodyPad = pad(20, 20, 0, 20); bodyPad.Parent = body
	new("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = body })
	-- body starts under the description, whatever its height
	local function place()
		local top = 46 + desc.AbsoluteSize.Y / math.max(self.scale, 0.01) + 16
		body.Position = UDim2.fromOffset(0, top)
		body.Size = UDim2.new(1, 0, 1, -top)
	end
	desc:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	task.defer(place)

	local lives = {}
	local ctx = setmetatable({ live = function(fn) lives[#lives + 1] = fn end }, { __index = self:_ctx() })
	if #spec.settings == 0 then
		local none = label(body, "No settings. Flip the switch.", 12, "dim"); none.Size = UDim2.new(1, 0, 0, 20)
	end
	for i, s in ipairs(spec.settings) do
		local ok, c = pcall(Controls.build, body, s, spec.id, ctx)
		if ok and c then c.LayoutOrder = i
		elseif not ok then warn("[Scrdsx Rob Rush] control " .. spec.id .. "." .. tostring(s.key or s.name) .. ": " .. tostring(c)) end
	end
	dr = { frame = frame, lives = lives }
	self.drawers[spec] = dr
	return dr
end

function Window:select(spec)
	local prev = self.selected
	self.selected = spec
	for _, r in ipairs(self.rows) do
		if r.spec == prev or r.spec == spec then r.paint() end
	end
	for s, dr in pairs(self.drawers) do dr.frame.Visible = s == spec end
	local dr = self:_drawerFor(spec)
	dr.frame.Visible = true
	self.drawerEmpty.Visible = false
	for _, fn in ipairs(dr.lives) do pcall(fn) end
end

-- LIVE TEXT --------------------------------------------------------------------------------------------------------------------------
function Window:_tick()
	for _, r in ipairs(self.rows) do
		if r.row.Visible and r.spec.status then
			local ok, s = pcall(r.spec.status, r.spec.cfg)
			s = ok and tostring(s or "") or "error"
			if r.status.Text ~= s then r.status.Text = s end
		end
	end
	local dr = self.selected and self.drawers[self.selected]
	if dr then for _, fn in ipairs(dr.lives) do pcall(fn) end end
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
		self.uiScale.Scale = self.scale * 0.96
		tween(self.uiScale, 0.22, { Scale = self.scale })
		self:_tick()
	else
		self.tip.Visible = false
		self.holder.Visible = false
	end
	if self.onVisible then pcall(self.onVisible, v) end
end

function Window:toggle() self:setVisible(not self.visible) end

function Window:_autoScale()
	local cam = workspace.CurrentCamera
	local vh = cam and cam.ViewportSize.Y or 900
	self.scale = math.clamp(vh / 960, 0.75, 1.3) * self.userScale
	self.uiScale.Scale = self.scale
end

function Window:setUserScale(s)
	self.userScale = math.clamp(s, 0.6, 1.6)
	self:_autoScale()
end

function Window:_bindDrag()
	local dragging, start, origin
	local function begin(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
		dragging, start, origin = true, input.Position, self.holder.Position
	end
	self.head.InputBegan:Connect(begin)
	self.rail.InputBegan:Connect(begin)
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
		local area = new("Frame", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -20), Size = UDim2.fromOffset(300, 400),
			BackgroundTransparency = 1, Parent = g })
		new("UIListLayout", { Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder, Parent = area })
		self.toasts, self.toastN = area, 0
	end
	self.toastN = self.toastN + 1
	local tokenCol = kind == "bad" and "bad" or (kind == "good" and "good" or (kind == "warn" and "warn" or "accent"))
	local holder = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = self.toastN,
		Parent = self.toasts })
	local card = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.fromOffset(320, 0), BorderSizePixel = 0,
		Parent = holder }, { corner(9), pad(14, 14, 10, 10) })
	Theme.bind(card, "BackgroundColor3", "panel")
	local st = U.stroke(Theme.c.stroke); st.Parent = card
	new("Frame", { Position = UDim2.new(0, -14, 0, -10), Size = UDim2.new(0, 3, 1, 20), BackgroundColor3 = Theme.c[tokenCol], BorderSizePixel = 0, Parent = card })
	local l = label(card, text, 13, "text"); l.Size = UDim2.new(1, 0, 0, 0); l.AutomaticSize = Enum.AutomaticSize.Y; l.TextWrapped = true
	l.TextTruncate = Enum.TextTruncate.None; l.RichText = true
	tween(card, 0.3, { Position = UDim2.fromOffset(0, 0) })
	task.delay(secs or 3.5, function()
		if not card.Parent then return end
		tween(card, 0.25, { Position = UDim2.fromOffset(320, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.wait(0.26)
		holder:Destroy()
	end)
end

function Window:destroy()
	self.maid:clean()
end

return Window
