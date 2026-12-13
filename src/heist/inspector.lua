-- Prompt inspector: answers "I pressed it and nothing happened" with facts instead of guesses.
-- For every prompt you use it records:
--   * the prompt (name, action, hold time) and every attribute on it and on the thing it belongs to (door, safe, car ...)
--   * how long you actually held it, and whether the prompt fired on your side
--   * for 4 s afterwards: attribute changes on that thing, every message the server sent to your client (RemoteEvents in
--     ReplicatedStorage) and any new text that popped up on your screen (the game's "you need ..." toasts)
-- If nothing changed and nothing came back, the server ignored the press: the report then shows the attributes it most likely checked.
-- Reports go to the console (F9) and the panel; "Copy last report" puts it on the clipboard.
local U = __import("core/util")
local Features = __import("core/features")
local Maid = __import("core/maid")
local State = __import("core/state")
local Prompts = __import("game/prompts")

local PPS = game:GetService("ProximityPromptService")
local lp = U.lp
local WINDOW = 4

local maid, captureMaid = Maid.new(), Maid.new()
local cfg
local reports = {}
local held = setmetatable({}, { __mode = "k" })
local capture -- the open capture window, or nil

local function short(v, depth)
	depth = depth or 0
	local t = typeof(v)
	if t == "string" then return ('"%s"'):format(#v > 60 and (v:sub(1, 57) .. "...") or v) end
	if t == "Instance" then return v.Name end
	if t == "number" then return tostring(math.floor(v * 1000 + 0.5) / 1000) end
	if t == "table" then
		if depth >= 1 then return "{...}" end
		local parts, n = {}, 0
		for k, x in pairs(v) do
			n = n + 1
			if n > 6 then parts[#parts + 1] = "..."; break end
			parts[#parts + 1] = (type(k) == "number" and "" or (tostring(k) .. "=")) .. short(x, depth + 1)
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return tostring(v)
end

local function attrs(inst)
	if not inst then return "(none)" end
	local list = {}
	for k, v in pairs(inst:GetAttributes()) do list[#list + 1] = k .. "=" .. short(v) end
	table.sort(list)
	return #list > 0 and table.concat(list, ", ") or "(no attributes)"
end

local function finish(c)
	if capture ~= c then return end
	capture = nil
	captureMaid:clean()
	local lines = c.lines
	if #c.events == 0 then
		lines[#lines + 1] = "  after " .. WINDOW .. "s: NOTHING changed and the server sent nothing back -> the server ignored this press."
		lines[#lines + 1] = "  check the attributes above: RRNeedItem (an item you lack), RRNeedCriminal, a cooldown or lock attribute on the " .. c.what .. "."
	else
		lines[#lines + 1] = "  after:"
		for _, e in ipairs(c.events) do lines[#lines + 1] = "    " .. e end
	end
	local text = table.concat(lines, "\n")
	table.insert(reports, 1, text)
	if #reports > 8 then reports[#reports] = nil end
	print("[Scrdsx Rob Rush] prompt report\n" .. text)
	if cfg.notify then State.notify("Prompt report ready: " .. c.title, #c.events == 0 and "warn" or "good", 4) end
end

local function push(c, s)
	if #c.events < 25 then c.events[#c.events + 1] = ("+%.1fs %s"):format(os.clock() - c.t0, s) end
end

local function open(p, fired, heldFor)
	if capture then finish(capture) end
	local owner = Prompts.ownerOf(p)
	local what = owner and owner.Name or "thing"
	local c = { t0 = os.clock(), events = {}, what = what, title = ("%s \"%s\""):format(p.Name, p.ActionText) }
	c.lines = {
		("[%s] %s \"%s\" on %s (%s)"):format(os.date("%H:%M:%S"), p.Name, p.ActionText, what, owner and owner:GetFullName() or "?"),
		("  hold %.1fs, you held %s -> %s"):format(p.HoldDuration, heldFor and ("%.1fs"):format(heldFor) or "?",
			fired and "FIRED on your side (sent to the server)" or "did NOT fire (released too early: the hold has to finish)"),
		"  prompt attributes: " .. attrs(p),
		"  " .. what .. " attributes: " .. attrs(owner),
		("  you: role %s, wanted %s"):format(tostring(lp:GetAttribute("RRRole")), tostring(lp:GetAttribute("RRWanted") == true)),
	}
	capture = c
	if not fired then finish(c); return end
	-- watch the owner and the prompt
	local function watch(inst, label)
		if not inst then return end
		local before = inst:GetAttributes()
		captureMaid:give(inst.AttributeChanged:Connect(function(k)
			push(c, ("%s %s: %s -> %s"):format(label, k, short(before[k]), short(inst:GetAttribute(k))))
			before[k] = inst:GetAttribute(k)
		end))
	end
	watch(owner, what)
	watch(p, "prompt")
	captureMaid:give(p:GetPropertyChangedSignal("Enabled"):Connect(function() push(c, "prompt Enabled -> " .. tostring(p.Enabled)) end))
	captureMaid:give(p:GetPropertyChangedSignal("ActionText"):Connect(function() push(c, "prompt ActionText -> " .. p.ActionText) end))
	task.delay(WINDOW, finish, c)
end

-- server -> client messages and on-screen text, recorded only while a capture window is open
local function hookRemote(r)
	if not r:IsA("RemoteEvent") then return end
	maid:give(r.OnClientEvent:Connect(function(...)
		if not capture then return end
		local args = table.pack(...)
		local parts = {}
		for i = 1, math.min(args.n, 5) do parts[i] = short(args[i]) end
		push(capture, ("server -> %s(%s)"):format(r.Name, table.concat(parts, ", ")))
	end))
end

local function hookScreen()
	local pg = lp:FindFirstChildOfClass("PlayerGui")
	if not pg then return end
	maid:give(pg.DescendantAdded:Connect(function(d)
		if not capture or not d:IsA("TextLabel") then return end
		task.defer(function()
			local s = d.ContentText ~= "" and d.ContentText or d.Text
			if capture and s ~= "" and #s < 160 and d.Visible then push(capture, ('screen text "%s"'):format(s)) end
		end)
	end))
end

local function enable()
	maid:clean()
	maid:give(PPS.PromptButtonHoldBegan:Connect(function(p, plr)
		if plr == lp and not Prompts.isBusy(p) then held[p] = os.clock() end
	end))
	maid:give(PPS.PromptButtonHoldEnded:Connect(function(p, plr)
		if plr ~= lp or Prompts.isBusy(p) or not held[p] then return end
		local t = os.clock() - held[p]
		held[p] = nil
		-- released before the hold finished: report it after a moment unless the prompt fired anyway
		task.delay(0.15, function()
			if Prompts.isBusy(p) then return end -- Hold for me took over: the real report comes when it fires
			if not (capture and capture.title:find(p.Name, 1, true) and os.clock() - capture.t0 < 0.5) then open(p, false, t) end
		end)
	end))
	maid:give(PPS.PromptTriggered:Connect(function(p, plr)
		if plr ~= lp then return end
		local t = held[p] and (os.clock() - held[p]) or nil
		held[p] = nil
		open(p, true, t)
	end))
	for _, r in ipairs(U.RS:GetDescendants()) do hookRemote(r) end
	maid:give(U.RS.DescendantAdded:Connect(hookRemote))
	hookScreen()
end

return Features.add({
	id = "inspector", page = "heist", section = "Diagnose", name = "Prompt inspector",
	desc = "Tells you why a door / prompt didn't work",
	long = "Use a prompt (door Break, alarm, safe ...) and this records what you pressed, how long you held, every attribute the game keeps on it, and everything that happened in the 4 seconds after: attribute changes, messages from the server, pop-up text. If nothing came back, the server refused the press and the report shows why it likely did. Paste the report back to me.",
	keywords = "debug inspector diagnose door prompt why",
	settings = {
		{ key = "notify", type = "toggle", name = "Notify when a report is ready", default = true },
		{ type = "info", name = "Last report", mono = true, get = function() return reports[1] or "use a prompt to get a report" end },
		{ type = "button", name = "Copy last report", run = function(_, ctx)
			if not reports[1] then ctx.notify("No report yet: use a prompt first", "warn"); return end
			if setclipboard then setclipboard(reports[1]); ctx.notify("Report copied", "good")
			else ctx.notify("This executor has no setclipboard: the report is in the console (F9)", "warn") end
		end },
		{ type = "button", name = "Copy all reports", run = function(_, ctx)
			if #reports == 0 then ctx.notify("No reports yet", "warn"); return end
			if setclipboard then setclipboard(table.concat(reports, "\n\n")); ctx.notify(#reports .. " reports copied", "good") end
		end },
	},
	status = function(c) return c.enabled and (#reports .. " reports") or "" end,
	start = function(c) cfg = c end,
	onToggle = function(on)
		if on then enable() else maid:clean(); captureMaid:clean(); capture = nil end
	end,
	stop = function() maid:clean(); captureMaid:clean() end,
})
