--[[
	MovementGuard
	Owner: Person 3 (World, UI and Events)

	Movement is client-side (World/Sprint sets WalkSpeed on the player's own character), so the
	server can't trust WalkSpeed. Instead it measures how fast each character really moves across
	the floor. Faster than Config.World.Movement.MaxSpeed for StrikesToAct checks in a row puts the
	character back where it last was within limits, and logs it. Falling and jumping don't count
	(only horizontal speed is measured), and the first seconds after spawning are skipped.

	Start() also sets the default walk speed for new characters (StarterPlayer.CharacterWalkSpeed).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Movement = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("World"):WaitForChild("Movement"))

local MovementGuard = {}

-- Pure check, for tests: given the previous sample, the new one, the seconds between them and the
-- strikes so far, returns (strikes, putBack). Only fast readings in a row count, so one jump in
-- position (a respawn, or a game script moving the character) is never punished.
function MovementGuard.Step(previous: Vector3, now: Vector3, dt: number, strikes: number): (number, boolean)
	if dt <= 0 then
		return strikes, false
	end
	local flat = Vector3.new(now.X - previous.X, 0, now.Z - previous.Z)
	if flat.Magnitude / dt > Movement.MaxSpeed then
		strikes += 1
		return strikes, strikes >= Movement.StrikesToAct
	end
	return 0, false
end

local function watch(player: Player, character: Model)
	task.wait(Movement.GraceSeconds)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local lastGood = root.Position -- the last position reached at a normal speed
	local previous = lastGood
	local lastAt = os.clock()
	local strikes = 0
	while character.Parent and player.Parent and root.Parent do
		task.wait(Movement.CheckSeconds)
		local now = os.clock()
		local pos = root.Position
		local putBack
		strikes, putBack = MovementGuard.Step(previous, pos, now - lastAt, strikes)
		if putBack then
			warn(string.format("[MovementGuard] %s moved too fast; put back", player.Name))
			root.AssemblyLinearVelocity = Vector3.zero
			character:PivotTo(CFrame.new(lastGood) * root.CFrame.Rotation)
			strikes = 0
			pos = lastGood
		elseif strikes == 0 then
			lastGood = pos
		end
		previous = pos
		lastAt = now
	end
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		task.spawn(watch, player, character)
	end)
	if player.Character then
		task.spawn(watch, player, player.Character)
	end
end

local started = false
function MovementGuard.Start()
	if started then
		return
	end
	started = true
	StarterPlayer.CharacterWalkSpeed = Movement.WalkSpeed
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerAdded:Connect(onPlayer)
end

return MovementGuard
