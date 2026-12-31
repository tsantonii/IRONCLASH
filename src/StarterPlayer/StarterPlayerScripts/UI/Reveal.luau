--!strict
--[[
	Reveal
	Owner: Person 3 (World, UI and Events)

	Plays the capsule-opening reveal for one item the SERVER awarded: a capsule rocks and lights up, then the part's
	card stands large in the middle with its rarity above it. After the opening everything comes to rest.

	Honesty rules (do not break these):
	  * The reveal shows exactly the item it is given. It never picks or upgrades anything.
	  * Suspense length and effects come only from the item's real rarity tier.
	    There are no fake-outs: no showing a rarer colour first and then downgrading.
	  * The teaser, the scene and the capsule's glow (RevealScenes) are in the real rarity's own colours from
	    the first moment: rare looks only ever mean a rare part.
	  * A tap skips the build-up. It changes nothing but the wait.

	Usage: Reveal.Play({ DisplayName, Rarity, Slot, Variant? })  -- yields until dismissed
	       Reveal.PlayMany({ item, ... })                         -- the same for a batch, all on one page
]]

local Ui = require(script.Parent.Lib.Ui)
local Settings = require(script.Parent.Lib.Settings)
local SoundKit = require(game:GetService("ReplicatedStorage").Shared.SoundKit)
local ItemCard = require(script.Parent.Components.ItemCard)
local RevealScenes = require(script.Parent.RevealScenes)

local Theme = Ui.Theme
local P = Ui.P

local Reveal = {}

local CARD = Vector2.new(190, 220) -- before it is scaled up to the screen

export type Item = { DisplayName: string, Rarity: string, Slot: string?, Variant: string?, Model: any?, Tag: string? }

local gui: ScreenGui
local playing = false

function Reveal.Init()
	gui = Ui.screenGui("IRONCLASH_Reveal", 30)
	gui.IgnoreGuiInset = true -- to the very top of the screen
	Ui.attachScale(gui)
end

function Reveal.IsPlaying(): boolean
	return playing
end

local function burst(parent: GuiObject, count: number, colors: { Color3 })
	for i = 1, count do
		local angle = math.rad((i / count) * 360 + math.random(-10, 10))
		local dist = math.random(220, 420)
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

local function rays(parent: GuiObject, count: number, color: Color3)
	local holder = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(10, 10),
		BackgroundTransparency = 1,
		ZIndex = 1,
		Parent = parent,
	})
	-- Frames turn round their own middle, so each one is two opposite rays.
	for i = 1, math.ceil(count / 2) do
		local ray = Ui.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(26, 1100),
			Rotation = i / math.ceil(count / 2) * 180,
			BackgroundColor3 = color,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 1,
			Parent = holder,
		})
		Ui.tween(ray, 0.4, { BackgroundTransparency = 0.65 })
		Ui.make("UIGradient", {
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.2), NumberSequenceKeypoint.new(1, 1) }),
			Rotation = 90,
			Parent = ray,
		})
	end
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
	Ui.tween(root, 0.2, { BackgroundTransparency = 0.12 })
	local blur = Instance.new("BlurEffect")
	blur.Name = "RevealBlur"
	blur.Size = 0
	blur.Parent = game:GetService("Lighting")
	Ui.tween(blur, 0.3, { Size = 16 })

	-- A tap anywhere skips the build-up.
	local skip = false
	local skipper = Ui.make("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 19, Parent = root })
	skipper.Activated:Connect(function()
		skip = true
	end)
	local function skipped(): boolean
		return skip
	end

	-- 0. From Mythic up: a flash teaser before anything is shown.
	RevealScenes.Teaser(root, item.Rarity, skipped)
	local scene = RevealScenes.Start(root, item.Rarity)

	local stage = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(300, 300),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = root,
	})

	-- 1. The capsule rocks, more and more, for the tier's suspense time.
	local capsule = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(170, 210),
		BackgroundColor3 = P.Steel700,
		ZIndex = 3,
		Parent = stage,
	})
	Ui.corner(capsule, 52)
	local shell = Ui.stroke(capsule, P.Steel400, 3)
	local seam = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 0, 0, 6),
		BackgroundColor3 = P.Steel400,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = capsule,
	})
	local glow = RevealScenes.Color(item.Rarity)

	local suspense = if reduce then math.min(tier.Suspense, 0.4) else tier.Suspense
	local shake = if reduce then 0 else tier.Shake
	local elapsed = 0
	local rattle = 0
	while elapsed < suspense and not skip do
		if elapsed >= rattle then
			SoundKit.Play("CapsuleShake")
			rattle += 0.42
		end
		local k = elapsed / math.max(suspense, 0.01)
		capsule.Rotation = math.sin(elapsed * 15) * shake * 0.45 * (0.3 + 0.7 * k)
		-- The seam opens and lights up.
		seam.BackgroundColor3 = P.Steel400:Lerp(glow, math.min(1, k * 1.6)):Lerp(Color3.new(1, 1, 1), k * 0.5)
		seam.Size = UDim2.new(1, 0, 0, 6 + 28 * k * k)
		shell.Color = P.Steel400:Lerp(glow, k)
		elapsed += task.wait()
	end

	-- 2. Pop: flash, rays and sparks in the real rarity/variant colours.
	capsule:Destroy()
	skipper:Destroy()
	scene:Pop()
	SoundKit.Play("Reveal" .. math.clamp(rarity.Tier, 1, 5))
	if tier.Flash > 0 and not reduce then
		local flash = Ui.make("Frame", {
			BackgroundColor3 = glow:Lerp(Color3.new(1, 1, 1), 0.65),
			BackgroundTransparency = 1 - tier.Flash * 0.6,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 10,
			Parent = root,
		})
		Ui.tween(flash, 0.5, { BackgroundTransparency = 1 })
		task.delay(0.55, function()
			flash:Destroy()
		end)
	end
	if tier.Rays > 0 and not reduce then
		rays(stage, tier.Rays, glow)
	end
	local sparkColors = { glow }
	if variant and variant.Particle then
		table.insert(sparkColors, variant.Particle)
	end
	burst(stage, if reduce then math.min(tier.Particles, 8) else tier.Particles, sparkColors)

	-- 3. The item card, as large as the screen allows, with the rarity above it. It shows the look itself.
	local uiScale = (gui:FindFirstChildOfClass("UIScale") :: UIScale).Scale
	local big = math.clamp((gui.AbsoluteSize.Y / uiScale - 230) / CARD.Y, 1, 1.7)
	local card = ItemCard.new({
		DisplayName = item.DisplayName,
		Rarity = item.Rarity,
		Slot = item.Slot,
		Variant = item.Variant,
		Model = item.Model,
		Tag = item.Tag,
		Size = UDim2.fromOffset(CARD.X, CARD.Y),
	})
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.ZIndex = 5
	local cardScale = Ui.make("UIScale", { Scale = if reduce then big else big * 0.5, Parent = card })
	card.Parent = stage
	Ui.tween(cardScale, 0.3, { Scale = big }, Enum.EasingStyle.Back)

	local title = Ui.label({
		Text = string.upper(item.Rarity),
		Font = Theme.Fonts.Display,
		TextSize = Theme.TextSize.Huge,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = rarity.Color,
		TextStrokeTransparency = 0.5,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.5, -CARD.Y * big / 2 - 18),
		Size = UDim2.fromOffset(700, 0),
		TextTransparency = 1,
		ZIndex = 5,
		Parent = root,
	})
	if rarity.Gradient then
		Ui.styleWith(title, rarity)
	end
	Ui.tween(title, 0.3, { TextTransparency = 0 })

	-- 4. Wait for the hold time, then any click/tap dismisses.
	task.wait(tier.Hold)
	local hint = Ui.label({
		Text = if Ui.isTouch() then "Tap to continue" else "Click to continue",
		TextSize = Theme.TextSize.Body,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.6,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -22),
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

	Ui.tween(root, 0.2, { BackgroundTransparency = 1 })
	scene:Stop()
	Ui.tween(blur, 0.2, { Size = 0 })
	Ui.tween(title, 0.2, { TextTransparency = 1 })
	Ui.tween(cardScale, 0.2, { Scale = 0 })
	task.wait(0.22)
	root:Destroy()
	blur:Destroy()
	dismissed:Destroy()
	playing = false
end

-- Several items from one request: every card on one page, commonest first so the best lands last.
-- The same honesty rules: exactly the items given, and the closing effect is the best item's own tier.
function Reveal.PlayMany(items: { Item })
	if playing or #items == 0 then
		return
	elseif #items == 1 then
		return Reveal.Play(items[1])
	end
	playing = true
	local reduce = Settings.Get("ReduceEffects")
	local sorted = table.clone(items)
	table.sort(sorted, function(a, b)
		local ra, rb = Theme.GetRarity(a.Rarity).Order, Theme.GetRarity(b.Rarity).Order
		if ra ~= rb then
			return ra < rb
		end
		return a.DisplayName < b.DisplayName
	end)
	local best = Theme.GetRarity(sorted[#sorted].Rarity)

	local root = Ui.make("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = true, Parent = gui })
	Ui.tween(root, 0.2, { BackgroundTransparency = 0.25 })
	Ui.label({ Text = #sorted .. " parts", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Huge, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 40), Size = UDim2.fromOffset(700, 0), Parent = root })
	local count = Ui.label({ Text = "", Font = Theme.Fonts.Heading, TextSize = 19, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 92), Size = UDim2.fromOffset(900, 0), Parent = root })
	-- A few cards are shown larger; the scroller below is that much smaller, so it always fills its place.
	local uiScale = (gui:FindFirstChildOfClass("UIScale") :: UIScale).Scale
	local room = gui.AbsoluteSize / uiScale - Vector2.new(60, 128 + 100)
	local size = math.clamp(math.min(room.X / (math.min(#sorted, 5) * 142), room.Y / (math.ceil(#sorted / 5) * 160 + 12)), 1, 1.7)
	local grid = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 128), Size = UDim2.fromOffset(math.min(room.X / size, if size > 1 then 5 * 142 + 10 else 1010), room.Y / size),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, Parent = root,
	})
	Ui.make("UIScale", { Scale = size, Parent = grid })
	Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(132, 150), CellPadding = UDim2.fromOffset(10, 10), HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), Parent = grid })

	-- Everything together takes about two seconds, however many there are.
	local gap = if reduce then 0 else math.clamp(2 / #sorted, 0.04, 0.22)
	local scene: any = nil
	local tally: { [string]: number } = {}
	for i, item in sorted do
		if i == #sorted then
			RevealScenes.Teaser(root, item.Rarity) -- the best one, when it is Mythic or better
		end
		local card = ItemCard.new({ DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Variant, Model = item.Model, Tag = item.Tag, LayoutOrder = i })
		local scale = Ui.make("UIScale", { Scale = if reduce then 1 else 0.3, Parent = card })
		card.Parent = grid
		Ui.tween(scale, 0.28, { Scale = 1 }, Enum.EasingStyle.Back)
		tally[item.Rarity] = (tally[item.Rarity] or 0) + 1
		if gap > 0 then
			if i < #sorted then
				SoundKit.Play("BatchTick", { Pitch = 1 + 0.35 * i / #sorted })
			end
			grid.CanvasPosition = Vector2.new(0, 1e6)
			task.wait(gap)
		end
	end
	SoundKit.Play("Reveal" .. math.clamp(best.Tier, 1, 5))
	if not reduce then
		scene = RevealScenes.Start(root, sorted[#sorted].Rarity)
		scene.Layer.ZIndex = 0
		scene:Pop()
		burst(root, (Theme.Reveal[best.Tier] or Theme.Reveal[1]).Particles, { best.Color })
	end
	local names: { string } = {}
	for rarity in tally do
		table.insert(names, rarity)
	end
	table.sort(names, function(a, b)
		return Theme.GetRarity(a).Order > Theme.GetRarity(b).Order
	end)
	for i, rarity in names do
		names[i] = tally[rarity] .. " " .. rarity
	end
	count.Text = table.concat(names, "  ·  ")
	count.TextColor3 = best.Color

	local done = Ui.button({ Text = "Continue", Font = Theme.Fonts.Display, TextSize = 20, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24), Size = UDim2.fromOffset(260, 60), Parent = root }, "Accent")
	done.Activated:Wait()
	if scene then
		scene:Stop()
	end
	root:Destroy()
	playing = false
end

return Reveal
