--!strict
--[[
	WeldMeter
	Owner: Person 3 (World, UI and Events)

	Makes pressing WELD worth getting into a rhythm for. It shows what Core's click rules (Config.Click) already do:
	  - heat: a bar along the button that every press fills; the button gets hotter with it. Full = Overcharge, double
	    Scrap for a few seconds, and the bar runs back down as the time does
	  - combo: how many presses in a row and the bonus they give; every step of the bonus is a small celebration
	  - each press: the button gives, a few sparks fly off it, and what it paid jumps out (bigger for a crit)
	The numbers are the server's (ClickConfirmed); between answers the bar and combo only cool down the way the
	server's do. Reduce effects: no sparks, no jumping, only the bar, the numbers and the colors.

	  WeldMeter.Attach(button)
	  WeldMeter.Heat() -> number   0..1, 1 = overcharged (World/WeldFx throws more sparks when hot)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ui = require(script.Parent.Lib.Ui)
local GameData = require(script.Parent.Lib.GameData)
local Settings = require(script.Parent.Lib.Settings)
local Click = require(ReplicatedStorage.Config.Click)

local P = Ui.P
local WHITE = Color3.new(1, 1, 1)
local COOL, WARM, HOT = P.NeonOrange, Color3.fromRGB(255, 92, 40), Color3.fromRGB(255, 196, 64)
local MOST_SPARKS = 28

local WeldMeter = {}

local charge, combo, lastAt = 0, 0, 0 -- the server's, as of the last answer
local overUntil = 0
local shown = 0 -- the bar, eased
local sparks = 0

function WeldMeter.Heat(): number
	return if os.clock() < overUntil then 1 else shown
end

-- What is left of the heat now: it holds for the combo window, then drains.
local function heatNow(now: number): number
	local idle = math.max(0, now - lastAt - Click.Combo.WindowSeconds)
	return math.clamp((charge - idle * Click.Overcharge.DrainPerIdleSecond) / Click.Overcharge.Threshold, 0, 1)
end

-- What one press paid. It hops out to one side and falls away, so quick presses don't pile up.
local function payText(button: GuiObject, text: string, crit: boolean, hot: boolean)
	local calm = Settings.Get("ReduceEffects")
	local x = math.random(-78, 78)
	local label = Ui.make("TextLabel", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, x * 0.5, 0, -34), Size = UDim2.fromOffset(140, 32),
		Text = text, Font = Ui.Theme.Fonts.Display, TextSize = if crit then 32 elseif hot then 26 else 22, TextColor3 = if crit then WHITE else if hot then HOT else P.Gold, ZIndex = 8, Parent = button,
	})
	Ui.make("UIStroke", { Color = if crit then P.NeonOrange else Color3.fromRGB(60, 30, 8), Thickness = if crit then 3 else 2, Parent = label })
	if not calm then
		local scale = Ui.make("UIScale", { Scale = if crit then 1.6 else 0.7, Parent = label })
		Ui.tween(scale, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
		label.Rotation = x / 13
	end
	Ui.tween(label, 0.28, { Position = UDim2.new(0.5, x, 0, if crit then -92 else -76) })
	task.delay(if crit then 0.55 else 0.32, function()
		local edge = label:FindFirstChildOfClass("UIStroke") :: UIStroke
		Ui.tween(label, 0.3, { Position = label.Position + UDim2.fromOffset(x * 0.12, if calm then 0 else 14), TextTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Ui.tween(edge, 0.3, { Transparency = 1 })
		task.wait(0.32)
		label:Destroy()
	end)
end

-- A few short sparks off the button's top edge.
local function fly(button: GuiObject, count: number, color: Color3)
	if Settings.Get("ReduceEffects") then
		return
	end
	for _ = 1, math.min(count, MOST_SPARKS - sparks) do
		sparks += 1
		local x, angle = math.random(20, 80) / 100, math.rad(math.random(-65, 65))
		local far = math.random(26, 62)
		local spark = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = color:Lerp(WHITE, math.random() * 0.5), BorderSizePixel = 0, Position = UDim2.new(x, 0, 0, 2), Size = UDim2.fromOffset(3, math.random(7, 12)), Rotation = math.deg(angle), ZIndex = 0, Parent = button })
		Ui.corner(spark, 2)
		local time = 0.22 + far / 260
		Ui.tween(spark, time, { Position = UDim2.new(x, math.sin(angle) * far, 0, 2 - math.cos(angle) * far), Size = UDim2.fromOffset(2, 3), BackgroundTransparency = 1 })
		task.delay(time, function()
			sparks -= 1
			spark:Destroy()
		end)
	end
end

function WeldMeter.Attach(button: TextButton)
	-- The heat along the bottom of the button.
	local track = Ui.make("Frame", { Name = "Heat", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -7), Size = UDim2.new(1, -28, 0, 7), BackgroundColor3 = Color3.fromRGB(70, 26, 6), BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 3, Parent = button })
	Ui.corner(track, 4)
	local fill = Ui.make("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = HOT, BorderSizePixel = 0, ZIndex = 4, Parent = track })
	Ui.corner(fill, 4)
	Ui.make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Color = Color3.fromRGB(96, 34, 6), Thickness = 2, Parent = button }) -- the word stays readable when hot
	-- The combo, just above it.
	local comboLabel = Ui.make("TextLabel", { Name = "Combo", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -6), Size = UDim2.fromOffset(300, 22), Font = Ui.Theme.Fonts.Display, TextSize = 17, TextColor3 = WHITE, Text = "", Visible = false, ZIndex = 6, Parent = button })
	Ui.make("UIStroke", { Color = Color3.fromRGB(50, 20, 4), Thickness = 2, Parent = comboLabel })
	local comboScale = Ui.make("UIScale", { Parent = comboLabel })
	local glow = Ui.stroke(button, HOT, 3, 1)
	local buttonScale = button:FindFirstChildOfClass("UIScale") :: UIScale

	-- Your press is felt at once; the answer brings what it paid.
	button.Activated:Connect(function()
		if button.Visible then
			fly(button, 3, if WeldMeter.Heat() >= 1 then HOT else P.NeonOrange)
		end
	end)

	GameData.ClickConfirmed:Connect(function(result: any)
		if type(result) ~= "table" or type(result.Scrap) ~= "number" then
			return
		end
		local now = os.clock()
		local over = result.Overcharged == true
		local wasOver = now < overUntil
		local before = combo
		charge, combo, lastAt = tonumber(result.Charge) or 0, tonumber(result.Combo) or 0, now
		if over and not wasOver then
			overUntil = now + Click.Overcharge.DurationSeconds
			fly(button, 14, HOT)
			if not Settings.Get("ReduceEffects") and buttonScale then
				buttonScale.Scale = 1.14
				Ui.tween(buttonScale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		elseif not over then
			overUntil = 0
		end
		if not button.Visible then
			return
		end
		local crit = result.Crit == true
		if result.Scrap > 0 then
			payText(button, (if crit then "CRIT +" else "+") .. Ui.formatNumber(result.Scrap), crit, over)
		end
		if crit then
			fly(button, 7, P.Gold)
		end
		-- A step up in the bonus.
		local per = Click.Combo.ClicksPerStep
		if combo > before and combo % per == 0 and combo <= per * Click.Combo.MaxSteps then
			fly(button, 6, WHITE)
			if not Settings.Get("ReduceEffects") then
				comboScale.Scale = 1.45
				Ui.tween(comboScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		if not button.Visible then
			return
		end
		local now = os.clock()
		local over = now < overUntil
		local target = if over then (overUntil - now) / Click.Overcharge.DurationSeconds else heatNow(now)
		shown += (target - shown) * (1 - math.exp(-dt * 16))
		fill.Size = UDim2.fromScale(shown, 1)
		fill.BackgroundColor3 = if over then WHITE else COOL:Lerp(HOT, shown)
		button.BackgroundColor3 = if over then HOT:Lerp(WARM, 0.35) else COOL:Lerp(WARM, shown)
		button.Text = if over then "WELD ×" .. Click.Overcharge.Multiplier else "WELD"
		glow.Transparency = if over then (if Settings.Get("ReduceEffects") then 0.2 else 0.3 + 0.2 * math.sin(now * 9)) else 1 - 0.5 * shown

		local alive = now - lastAt <= Click.Combo.WindowSeconds and combo >= 5
		if not alive and now - lastAt > Click.Combo.WindowSeconds then
			combo = 0
		end
		comboLabel.Visible = alive or over
		if comboLabel.Visible then
			local bonus = math.min(combo // Click.Combo.ClicksPerStep, Click.Combo.MaxSteps) * Click.Combo.BonusPerStep
			comboLabel.Text = if over then "OVERCHARGE!  " .. string.format("%.1fs", overUntil - now)
				else combo .. " COMBO" .. (if bonus > 0 then string.format("  ·  +%d%%", math.floor(bonus * 100 + 0.5)) else "")
			comboLabel.TextColor3 = if over then HOT else WHITE:Lerp(HOT, bonus / (Click.Combo.MaxSteps * Click.Combo.BonusPerStep))
		end
	end)
end

return WeldMeter