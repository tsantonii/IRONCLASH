--!strict
--[[
	StatPop
	Owner: Person 3 (World, UI and Events)

	What better parts gave you: "+12 Power" in green, one line after the other, each with a small twinkle, over a
	robot's picture. They float up a little and fade. Reduce effects: no twinkle and no floating.

	  StatPop.Play(host, gains, power?)   host: a frame to show them in; gains = { { Stat, Amount } } (BestParts.gains);
	                                      power: how much the robot's power number went up
]]

local Ui = require(script.Parent.Parent.Lib.Ui)
local Settings = require(script.Parent.Parent.Lib.Settings)
local Fluid = require(script.Parent.Fluid)

local StatPop = {}

local GREEN = Color3.fromRGB(96, 236, 134)
local MOST = 7 -- lines at once
local HOLD = 1.5
local run = 0

local WORDS: { [string]: string } = { AttackSpeed = "Attack speed", AbilityRate = "Ability rate", CritChance = "Crit chance" }

-- One small four-pointed star that opens, turns a little and goes.
local function twinkle(parent: Instance, x: number, y: number, size: number, after: number)
	task.delay(after, function()
		if parent.Parent == nil then
			return
		end
		local star = Ui.make("TextLabel", { Text = "✦", BackgroundTransparency = 1, Font = Ui.Theme.Fonts.Heading, TextSize = size, TextColor3 = GREEN:Lerp(Color3.new(1, 1, 1), 0.55), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(x, 0, 0.5, y), Size = UDim2.fromOffset(size, size), ZIndex = 12, Parent = parent })
		local scale = Ui.make("UIScale", { Scale = 0, Parent = star })
		Ui.tween(scale, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
		Ui.tween(star, 0.6, { Rotation = 40 })
		task.wait(0.24)
		Ui.tween(scale, 0.35, { Scale = 0 })
	end)
end

function StatPop.Play(host: GuiObject, gains: { { Stat: string, Amount: number } }, power: number?)
	run += 1
	local mine = run
	for _, old in host:GetChildren() do
		if old:IsA("GuiObject") then
			old:Destroy()
		end
	end
	local calm = Settings.Get("ReduceEffects")
	local lines = {}
	if power and power > 0 then
		table.insert(lines, { Text = "+" .. Ui.formatNumber(power) .. " RATING", Big = true })
	end
	for _, g in gains do
		if #lines < MOST then
			table.insert(lines, { Text = string.format("+%s %s", string.format("%g", math.floor(g.Amount * 10 + 0.5) / 10), WORDS[g.Stat] or g.Stat), Big = false })
		end
	end
	local height = 25
	local top = -(#lines * height) / 2
	for i, entry in lines do
		task.delay(if calm then 0 else (i - 1) * 0.09, function()
			if mine ~= run or host.Parent == nil then
				return
			end
			local y = top + (i - 0.5) * height
			local rest = UDim2.new(0.5, 0, 0.5, y)
			local line = Ui.make("TextLabel", {
				Text = entry.Text, BackgroundTransparency = 1, Font = Ui.Theme.Fonts.Display, TextSize = if entry.Big then 19 else 17, TextColor3 = GREEN,
				AnchorPoint = Vector2.new(0.5, 0.5), Position = if calm then rest else rest + UDim2.fromOffset(0, 14), Size = UDim2.new(1, 0, 0, height), TextTransparency = if calm then 0 else 1, ZIndex = 11, Parent = host,
			})
			Fluid.fitText(line, if entry.Big then 21 else 18) -- a small picture gets smaller words
			local edge = Ui.make("UIStroke", { Color = Color3.fromRGB(6, 32, 18), Thickness = 2, Transparency = if calm then 0 else 1, Parent = line })
			if not calm then
				Ui.tween(line, 0.28, { Position = rest, TextTransparency = 0 }, Enum.EasingStyle.Back)
				Ui.tween(edge, 0.2, { Transparency = 0 })
				twinkle(line, if i % 2 == 0 then 0.09 else 0.91, -5, 13, 0.16)
				if entry.Big then
					twinkle(line, 0.05, 4, 10, 0.3)
				end
			end
			task.wait(HOLD)
			local away = { TextTransparency = 1 } :: { [string]: any }
			if not calm then
				away.Position = rest - UDim2.fromOffset(0, 12)
			end
			Ui.tween(line, 0.4, away)
			Ui.tween(edge, 0.4, { Transparency = 1 })
			task.wait(0.45)
			line:Destroy()
		end)
	end
end

return StatPop