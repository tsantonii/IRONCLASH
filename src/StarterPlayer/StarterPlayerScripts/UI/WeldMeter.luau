--!strict
--[[
	WeldMeter
	Owner: Person 3 (World, UI and Events)

	Makes pressing WELD worth getting into a rhythm for. It shows what Core's click rules (Config.Click) already do:
	  - heat: a bar along the button that every press fills; the button gets hotter with it. Full = Overcharge, double
	    Scrap for a few seconds, and the bar runs back down as the time does
	  - combo: how many presses in a row and the bonus they give; every step of the bonus gives a few sparks
	  - each press: the button gives, a few sparks fly off it, and the Scrap it paid rises above it (bigger for a crit)
	The numbers are the server's (ClickConfirmed); between answers the bar and combo only cool down the way the
	server's do. Reduce effects: no sparks, no movement, only the bar, the numbers and the colors.

	  WeldMeter.Attach(button)
	  WeldMeter.Heat() -> number   0..1, 1 = overcharged (World/WeldFx throws more sparks when hot)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ui = require(script.Parent.Lib.Ui)
local GameData = require(script.Parent.Lib.GameData)
local Settings = require(script.Parent.Lib.Settings)
local CurrencyIcon = require(script.Parent.Components.CurrencyIcon)
local Click = require(ReplicatedStorage.Config.Click)
local CoreClient = require(ReplicatedStorage.Shared.CoreClient)

local P = Ui.P
local WHITE = Color3.new(1, 1, 1)
local COOL, WARM, HOT = P.NeonOrange, Color3.fromRGB(255, 92, 40), Color3.fromRGB(255, 196, 64)
local MOST_SPARKS = 28
local LANES = { 0, -84, 84 } -- where the amounts rise, in turn, so quick presses don't cover each other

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

type Pay = { Row: Frame, Scale: UIScale, Label: TextLabel, Turn: number, Shrink: Tween? }
local pays: { Pay } = {}
local nextPay = 0

-- What one press paid: the Scrap picture and the amount rise from the button and shrink away. The rows are made once
-- and used again.
local function payText(button: GuiObject, text: string, crit: boolean, hot: boolean)
	if #pays == 0 then
		for i = 1, 6 do
			local row = Ui.make("Frame", { Name = "Pay" .. i, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(150, 34), Visible = false, ZIndex = 8, Parent = button })
			Ui.list(row, Enum.FillDirection.Horizontal, 5, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
			CurrencyIcon.new({ Size = 26, LayoutOrder = 1, ZIndex = 8, Parent = row }, "Scrap")
			local label = Ui.make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(), AutomaticSize = Enum.AutomaticSize.XY, Font = Ui.Theme.Fonts.Display, TextSize = 25, LayoutOrder = 2, ZIndex = 8, Parent = row })
			Ui.make("UIStroke", { Color = Color3.fromRGB(60, 30, 8), Thickness = 2, Parent = label })
			pays[i] = { Row = row, Scale = Ui.make("UIScale", { Parent = row }), Label = label, Turn = 0 }
		end
	end
	nextPay += 1
	local pay = pays[(nextPay - 1) % #pays + 1]
	pay.Turn += 1
	if pay.Shrink then
		pay.Shrink:Cancel()
	end
	local turn = pay.Turn
	local x = LANES[(nextPay - 1) % #LANES + 1]
	pay.Label.Text = text
	pay.Label.TextColor3 = if crit then WHITE elseif hot then HOT else P.Gold
	pay.Row.Position = UDim2.new(0.5, x, 0, -46)
	pay.Scale.Scale = if crit then 1.25 elseif hot then 1.1 else 1
	pay.Row.Visible = true
	if not Settings.Get("ReduceEffects") then
		Ui.tween(pay.Row, 0.5, { Position = UDim2.new(0.5, x, 0, -92) })
	end
	task.delay(if crit then 0.7 else 0.5, function()
		if pay.Turn ~= turn then
			return
		end
		local shrink = Ui.tween(pay.Scale, 0.15, { Scale = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		pay.Shrink = shrink
		shrink.Completed:Once(function()
			if pay.Turn == turn then
				pay.Row.Visible = false
			end
		end)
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
	local glow = Ui.stroke(button, HOT, 3, 1)

	-- Your press is felt at once; the answer brings what it paid.
	CoreClient.Clicked:Connect(function()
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
		glow.Transparency = if over then 0.1 else 1 - 0.5 * shown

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