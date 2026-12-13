-- Combat tab: aimbot, silent aim (+ no spread), triggerbot, targets.
local Aim = __import("combat/aim")
local Silent = __import("combat/silent")
local Targets = __import("combat/targets")
local Pick = __import("combat/pick")
local Rob = __import("game/rob")

return function(ctx)
	local win, safe = ctx.win, ctx.safe
	local t = win:Tab("Combat", { Section = "Combat", Icon = 4 })

	local mAim = t:Module({ Name = "Aimbot", Desc = "Hold the key, the camera locks on", Default = false, Callback = function(on) Aim.Enabled = on end })
	mAim:Choice({ Name = "Aim key (hold)", Options = Aim.Keys, Default = Aim.Key, Callback = function(v) Aim.Key = v end })
	mAim:Choice({ Name = "Aim at", Options = Aim.Parts, Default = Aim.Part, Callback = function(v) Aim.Part = v end })
	mAim:Choice({ Name = "Method (use Mouse if the game fights the camera)", Options = Aim.Methods, Default = Aim.Method, Callback = function(v) Aim.Method = v end })
	mAim:Slider({ Name = "FOV circle", Min = 30, Max = 600, Step = 5, Default = Aim.FOV, Suffix = " px", Callback = function(v) Aim.FOV = v end })
	mAim:Slider({ Name = "Speed (30 = snap)", Min = 2, Max = 30, Step = 1, Default = Aim.Speed, Callback = function(v) Aim.Speed = v end })
	mAim:Slider({ Name = "Max distance", Min = 50, Max = 2000, Step = 25, Default = Aim.MaxDist, Suffix = " st", Callback = function(v) Aim.MaxDist = v end })
	mAim:Toggle({ Name = "Wall check (only visible targets)", Default = Aim.WallCheck, Callback = function(v) Aim.WallCheck = v end })
	mAim:Toggle({ Name = "Stick to one target while the key is held", Default = Aim.Sticky, Callback = function(v) Aim.Sticky = v end })
	mAim:Toggle({ Name = "Show FOV circle", Default = Aim.ShowFOV, Callback = function(v) Aim.ShowFOV = v end })
	local lAim = mAim:Label({ Name = "Status", Value = Aim.Info })

	local mSilent = t:Module({ Name = "Silent aim", Desc = "Shots go to the target, the camera stays put", Default = false, Callback = function(on)
		local ok, why = Silent.SetEnabled(on)
		if on and not ok then win:Notify("Silent aim: " .. tostring(why), 5, "warn") end
	end })
	mSilent:Label({ Name = "Note", Value = "hooks GunFeel.computeShot · server check unverified" })
	mSilent:Slider({ Name = "FOV", Min = 20, Max = 700, Step = 5, Default = Silent.FOV, Suffix = " px", Callback = function(v) Silent.FOV = v end })
	mSilent:Choice({ Name = "Hit part", Options = Silent.Parts, Default = Silent.Part, Callback = function(v) Silent.Part = v end })
	mSilent:Slider({ Name = "Head chance (Random part)", Min = 0, Max = 100, Step = 5, Default = Silent.HeadChance, Suffix = "%", Callback = function(v) Silent.HeadChance = v end })
	mSilent:Slider({ Name = "Hit chance", Min = 1, Max = 100, Step = 1, Default = Silent.HitChance, Suffix = "%", Callback = function(v) Silent.HitChance = v end })
	mSilent:Slider({ Name = "Max distance", Min = 50, Max = 2000, Step = 25, Default = Silent.MaxDist, Suffix = " st", Callback = function(v) Silent.MaxDist = v end })
	mSilent:Toggle({ Name = "Wall check", Default = Silent.WallCheck, Callback = function(v) Silent.WallCheck = v end })
	mSilent:Toggle({ Name = "Show FOV circle", Default = Silent.ShowFOV, Callback = function(v) Silent.ShowFOV = v end })
	local lSilent = mSilent:Label({ Name = "Status", Value = Silent.Info })

	t:Toggle({ Name = "No spread (every pellet goes straight)", Default = false, Callback = function(v)
		local ok, why = Silent.SetNoSpread(v)
		if v and not ok then win:Notify("No spread: " .. tostring(why), 5, "warn") end
	end })

	local mTrig = t:Module({ Name = "Triggerbot", Desc = "Clicks while an enemy is under the crosshair", Default = false, Callback = function(on) Aim.Trigger = on end })
	mTrig:Slider({ Name = "Crosshair radius", Min = 4, Max = 60, Step = 1, Default = Aim.TriggerFOV, Suffix = " px", Callback = function(v) Aim.TriggerFOV = v end })
	mTrig:Slider({ Name = "Clicks per second", Min = 1, Max = 20, Step = 1, Default = Aim.FireRate, Callback = function(v) Aim.FireRate = v end })

	t:Section("Targets")
	t:Choice({ Name = "Who counts as an enemy", Options = Targets.Modes, Default = Targets.Mode, Callback = function(v) Targets.Mode = v end })
	t:Toggle({ Name = "Shoot civilians (when Auto)", Default = Targets.ShootCivilians, Callback = function(v) Targets.ShootCivilians = v end })
	t:Toggle({ Name = "Shoot other criminals (when you are a Criminal)", Default = Targets.ShootCriminals, Callback = function(v) Targets.ShootCriminals = v end })
	t:Toggle({ Name = "Include NPCs (RRNpcs civilians)", Default = Targets.IncludeNPCs, Callback = function(v) Targets.IncludeNPCs = v end })
	t:Toggle({ Name = "Skip knocked / dead / surrendered", Default = Targets.SkipOutOfFight, Callback = function(v) Targets.SkipOutOfFight = v end })
	t:Toggle({ Name = "Skip immune (spawn / arrest immunity)", Default = Targets.SkipImmune, Callback = function(v) Targets.SkipImmune = v end })
	t:Toggle({ Name = "Skip Roblox friends", Default = Targets.SkipFriends, Callback = function(v) Targets.SkipFriends = v end })
	t:Toggle({ Name = "Aim at the mouse instead of screen centre", Default = Pick.UseMouse, Callback = function(v) Pick.UseMouse = v end })
	local lRole = t:Label({ Name = "Your role", Value = Rob.MyRole() })

	Aim.MenuOpen = function() return win.visible end -- never aim or click while the menu is open
	safe("aim", Aim.Start)
	safe("silent aim", Silent.Start)
	task.spawn(function()
		while ctx.alive() do
			task.wait(0.5)
			pcall(function() lAim:Set(Aim.Info) end)
			pcall(function() lSilent:Set(Silent.Info) end)
			pcall(function() lRole:Set(Rob.MyRole()) end)
		end
	end)
end
