-- Loot tab: quick prompts, auto press, take-all. See game/loot.lua for what is known and what is not about the server side.
local Loot = __import("game/loot")

return function(ctx)
	local win, safe = ctx.win, ctx.safe
	local t = win:Tab("Loot", { Section = "Heist", Icon = 6 })

	t:Section("Which prompts")
	for _, g in ipairs(Loot.GroupNames) do
		local desc = ({ Loot = "loot containers, cash, safes", Doors = "door use / lockpick / break", Heist = "vault drills, hacks, alarm disable", Cars = "trunks and cargo" })[g]
		t:Toggle({ Name = g .. "  (" .. desc .. ")", Default = Loot.Groups[g], Callback = function(v) Loot.Groups[g] = v end })
	end

	local mQuick = t:Module({ Name = "Quick prompts", Desc = "Hold time 0 on the chosen prompts", Default = false, Callback = function(on) Loot.SetQuick(on) end })
	mQuick:Label({ Name = "Note", Value = "sets the prompt's RRHoldTime to 0 (the game re-fits HoldDuration from it)" })
	mQuick:Toggle({ Name = "Ignore line of sight", Default = Loot.NoSight, Callback = function(v) Loot.NoSight = v end })
	mQuick:Slider({ Name = "Extra reach", Min = 0, Max = 15, Step = 1, Default = Loot.ExtraRange, Suffix = " st", Callback = function(v) Loot.ExtraRange = v end })

	t:Module({ Name = "Auto press", Desc = "Presses the chosen prompts as they appear", Default = false, Callback = function(on) Loot.Auto = on end })
	t:Module({ Name = "Take all", Desc = "Takes everything as soon as a container opens", Default = false, Callback = function(on) Loot.TakeAll = on end })
	t:Toggle({ Name = "Log inventory messages (console / F9)", Default = false, Callback = function(v) Loot.Log = v end })
	local lStat = t:Label({ Name = "Status", Value = Loot.Status() })

	safe("loot", Loot.Start)
	task.spawn(function()
		while ctx.alive() do
			task.wait(0.5)
			pcall(function() lStat:Set(Loot.Status()) end)
		end
	end)
end
