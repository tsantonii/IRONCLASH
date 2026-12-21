--!strict
--[[
	Config.World.Movement
	Owner: Person 3 (World, UI and Events)

	Walking and sprinting speeds (studs per second). The client moves the character; the server's
	MovementGuard checks that nobody moves faster than MaxSpeed.
]]

return table.freeze({
	WalkSpeed = 18, -- a little faster than Roblox's 16
	SprintSpeed = 26, -- hold Shift (or the gamepad's left stick); a toggle button on touch
	RampSeconds = 0.2, -- speed eases between walk and sprint over this long
	SprintFovBoost = 6, -- degrees added to the camera's field of view while sprinting (0 = off)

	-- Server check: horizontal speed measured every CheckSeconds. Faster than MaxSpeed for
	-- StrikesToAct checks in a row puts the player back where they last were within limits.
	CheckSeconds = 0.5,
	MaxSpeed = 26 * 1.5, -- sprint plus room for lag, slopes and knockback
	StrikesToAct = 2,
	GraceSeconds = 3, -- after spawning, no checks (the spawn itself moves the character)
})
