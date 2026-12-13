-- Small shared runtime state (not saved). Written by main / features, read anywhere.
return {
	menuOpen = false,   -- the menu is showing (aim / trigger stay quiet so clicks in the menu never shoot)
	aimTarget = nil,    -- Pick result the aimbot is on this frame
	silentTarget = nil, -- Pick result silent aim will use for the next shot
	notify = function() end, -- replaced by main with the window's notify
}
