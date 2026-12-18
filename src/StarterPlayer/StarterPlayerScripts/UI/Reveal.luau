--!strict
--[[
	Reveal
	Owner: Person 3 (World, UI and Events)

	Plays the capsule-opening reveal for one item the SERVER awarded.

	Honesty rules (do not break these):
	  * The reveal shows exactly the item it is given. It never picks or upgrades anything.
	  * Suspense length and effects come only from the item's real rarity tier.
	    There are no fake-outs: no showing a rarer colour first and then downgrading.
	  * The capsule stays neutral steel until the item is revealed.

	Usage: Reveal.Play({ DisplayName, Rarity, Slot, Variant? })  -- yields until dismissed
]]

local Ui = require(script.Parent.Lib.Ui)
local Settings = require(script.Parent.Lib.Settings)
local ItemCard = require(script.Parent.Components.ItemCard)

local Theme = Ui.Theme
local P = Ui.P

local Reveal = {}

export type Item = { DisplayName: string, Rarity: string, Slot: string?, Variant: string? }

local gui: ScreenGui
local playing = false

function Reveal.Init()
	gui = Ui.screenGui("IRONCLASH_Reveal", 30)
	Ui.attachScale(gui)
end

function Reveal.IsPlaying(): boolean
	return playing
end

local function burst(parent: GuiObject, count: number, colors: { Color3 })
	for i = 1, count do
		local angle = math.rad((i / count) * 360 + math.random(-10, 10))
		local dist = math.random(160, 320)
		local size = math.random(5, 11)
		local spark = Ui.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = colors[math.random(1, #colors)],
			BorderSizePixel = 0,
			Rotation = math.random(0, 90),
			ZIndex = 4,
			Parent = parent,
		})
		Ui.corner(spark, 2)
		local t = 0.5 + math.random() * 0.5
		Ui.tween(spark, t, {
			Position = UDim2.new(0.5, math.cos(angle) * dist, 0.5, math.sin(angle) * dist),
			BackgroundTransparency = 1,
			Rotation = spark.Rotation + 180,
		})
		task.delay(t + 0.05, function()
			spark:Destroy()
		end)
	end
end

local function rays(parent: GuiObject, count: number, color: Color3): Frame
	local holder = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(10, 10),
		BackgroundTransparency = 1,
		ZIndex = 1,
		Parent = parent,
	})
	for i = 1, count do
		local ray = Ui.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(18, 380),
			Rotation = (i / count) * 360,
			BackgroundColor3 = color,
			BackgroundTransparency = 0.55,
			BorderSizePixel = 0,
			ZIndex = 1,
			Parent = holder,
		})
		Ui.make("UIGradient", {
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.2) }),
			Rotation = 90,
			Parent = ray,
		})
	end
	return holder
end

function Reveal.Play(item: Item)
	if playing then
		return
	end
	playing = true

	local rarity = Theme.GetRarity(item.Rarity)
	local variant = Theme.GetVariant(item.Variant)
	local reduce = Settings.Get("ReduceEffects")
	local tier = Theme.Reveal[rarity.Tier] or Theme.Reveal[1]

	local root = Ui.make("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Active = true,
		Parent = gui,
	})
	Ui.tween(root, 0.2, { BackgroundTransparency = 0.25 })

	local stage = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromOffset(300, 300),
		BackgroundTransparency = 1,
		Parent = root,
	})

	-- 1. Neutral capsule shakes for the tier's suspense time.
	local capsule = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(130, 160),
		BackgroundColor3 = P.Steel700,
		ZIndex = 3,
		Parent = stage,
	})
	Ui.corner(capsule, 40)
	Ui.stroke(capsule, P.Steel400, 3)
	Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 0, 0, 6),
		BackgroundColor3 = P.ElectricBlue,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = capsule,
	})

	local suspense = if reduce then math.min(tier.Suspense, 0.4) else tier.Suspense
	local shake = if reduce then 0 else tier.Shake
	local elapsed = 0
	while elapsed < suspense do
		local k = elapsed / math.max(suspense, 0.01) -- shake grows toward the reveal
		capsule.Position = UDim2.new(0.5, (math.random() - 0.5) * shake * (0.4 + k), 0.5, (math.random() - 0.5) * shake * (0.4 + k))
		capsule.Rotation = (math.random() - 0.5) * shake * 0.6 * k
		elapsed += task.wait(0.03)
	end

	-- 2. Pop: flash, rays and sparks in the real rarity/variant colours.
	capsule:Destroy()
	if tier.Flash > 0 and not reduce then
		local flash = Ui.make("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 1 - tier.Flash,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 10,
			Parent = root,
		})
		Ui.tween(flash, 0.5, { BackgroundTransparency = 1 })
		task.delay(0.55, function()
			flash:Destroy()
		end)
	end
	local rayHolder: Frame? = nil
	if tier.Rays > 0 and not reduce then
		rayHolder = rays(stage, tier.Rays, rarity.Color)
	end
	local sparkColors = { rarity.Color }
	if variant and variant.Particle then
		table.insert(sparkColors, variant.Particle)
	end
	burst(stage, if reduce then math.min(tier.Particles, 8) else tier.Particles, sparkColors)

	-- 3. The item card, plus rarity and variant titles.
	local card = ItemCard.new({
		DisplayName = item.DisplayName,
		Rarity = item.Rarity,
		Slot = item.Slot,
		Variant = item.Variant,
		Size = UDim2.fromOffset(170, 196),
	})
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.ZIndex = 5
	local cardScale = Ui.make("UIScale", { Scale = 0.2, Parent = card })
	card.Parent = stage
	Ui.tween(cardScale, 0.45, { Scale = 1.15 }, Enum.EasingStyle.Back)

	local title = Ui.label({
		Text = string.upper(item.Rarity) .. (if variant then "  ·  " .. string.upper(variant.DisplayName) else ""),
		Font = Theme.Fonts.Display,
		TextSize = Theme.TextSize.Huge,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = rarity.Color,
		TextStrokeTransparency = 0.5,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, 170),
		Size = UDim2.fromOffset(700, 0),
		TextTransparency = 1,
		Parent = root,
	})
	if rarity.Gradient then
		Ui.styleWith(title, rarity)
	end
	Ui.tween(title, 0.3, { TextTransparency = 0 })

	-- Rays spin slowly while the card is shown.
	local spinning = true
	if rayHolder then
		task.spawn(function()
			while spinning and rayHolder.Parent do
				rayHolder.Rotation += 0.6
				task.wait()
			end
		end)
	end

	-- 4. Wait for the hold time, then any click/tap dismisses.
	task.wait(tier.Hold)
	local hint = Ui.label({
		Text = if Ui.isTouch() then "Tap to continue" else "Click to continue",
		TextSize = Theme.TextSize.Small,
		TextColor3 = P.Steel400,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -30),
		Size = UDim2.fromOffset(300, 0),
		Parent = root,
	})
	local dismissed = Instance.new("BindableEvent")
	local dismiss = Ui.make("TextButton", {
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = root,
	})
	dismiss.Activated:Connect(function()
		dismissed:Fire()
	end)
	local auto = task.delay(8, function()
		dismissed:Fire()
	end)
	dismissed.Event:Wait()
	pcall(task.cancel, auto)
	hint:Destroy()

	spinning = false
	Ui.tween(root, 0.2, { BackgroundTransparency = 1 })
	Ui.tween(title, 0.2, { TextTransparency = 1 })
	Ui.tween(cardScale, 0.2, { Scale = 0 })
	task.wait(0.22)
	root:Destroy()
	dismissed:Destroy()
	playing = false
end

return Reveal
