--!strict
--[[
	StationOffer
	Owner: Person 4 (Economy and Progression)

	A bright card in the bottom right while the player stands at their own welding station. It offers something
	that really helps there: the 2x Scrap pass, VIP or the Scrap Boost, taking turns. Every few seconds it gives
	a little shake. A tap opens Roblox's own purchase window (the server decides; Roblox asks to confirm).
	  - only at the station, never in a fight, over an open screen or during the tutorial
	  - never a pass the player owns; the price is the live one from Roblox
	  - no countdowns or "limited time" claims, and the text is what the item does (Config.Store)
	  - "Reduce effects" in Settings turns the shake, the shine and the turning rays off

	  StationOffer.Init(ScreenManager)   called once by UI/Offers
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Lib.Ui)
local Settings = require(script.Parent.Lib.Settings)
local Station = require(script.Parent.Lib.Station)
local Store = require(script.Parent.Screens.Store)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local Theme = Ui.Theme
local P = Ui.P

local StationOffer = {}

local ROBUX = utf8.char(0xE002)
local SHAKE_EVERY = 6
local SWAP_EVERY = 24
local TILT = -3

-- In order. Keep Title and Caption true to the item in Config.Store.
local OFFERS = {
	{ Kind = "Pass", Key = "DoubleScrap", Icon = "⚒️", Badge = "x2", Title = "2X SCRAP", Caption = "DOUBLES EVERY WELD", Colors = { Color3.fromRGB(255, 176, 46), Color3.fromRGB(232, 84, 20) } },
	{ Kind = "Pass", Key = "VipWorkshop", Icon = "👑", Badge = "VIP", Title = "+25% SCRAP", Caption = "VIP WORKSHOP", Colors = { Color3.fromRGB(176, 92, 255), Color3.fromRGB(92, 40, 200) } },
	{ Kind = "Product", Key = "ScrapBoost", Icon = "⚡", Badge = "30m", Title = "+100% SCRAP", Caption = "BOOST FOR 30 MINUTES", Colors = { Color3.fromRGB(60, 190, 255), Color3.fromRGB(24, 92, 226) } },
}

local gui: ScreenGui
local manager: any
local openScreen: string? = nil
local card: Frame? = nil
local cardKey = ""
local cardPrice: number? = nil
local turn = 1

local function blocked(): boolean
	local playerGui = Ui.playerGui()
	return openScreen ~= nil or playerGui:FindFirstChild("CombatHUD") ~= nil or playerGui:FindFirstChild("IRONCLASH_Tutorial") ~= nil
end

-- What may be offered now: on sale to this player, not owned, price known.
local function choices(): { any }
	local list = {}
	for _, offer in OFFERS do
		for _, item in Store.GetItems() do
			if item.Kind == offer.Kind and item.Key == offer.Key and not item.Owned and Store.GetPrice(offer.Kind, offer.Key) then
				table.insert(list, offer)
			end
		end
	end
	return list
end

local function hide()
	local old = card
	card = nil
	cardKey = ""
	if old then
		Ui.tween(old, 0.2, { Position = old.Position + UDim2.fromOffset(300, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.22, function()
			old:Destroy()
		end)
	end
end

local function shake(target: Frame, shine: UIGradient)
	shine.Offset = Vector2.new(-1, 0)
	Ui.tween(shine, 0.7, { Offset = Vector2.new(1, 0) })
	local scale = target:FindFirstChildOfClass("UIScale") :: UIScale
	Ui.tween(scale, 0.1, { Scale = 1.08 })
	for _, angle in { 5, -5, 4, -4, 2, 0 } do
		Ui.tween(target, 0.06, { Rotation = TILT + angle }, Enum.EasingStyle.Sine)
		task.wait(0.06)
	end
	Ui.tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
end

local function show(offer: any)
	local pause = if card then 0.25 else 0 -- the old card leaves first
	hide()
	local white, black = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
	local top, bottom = offer.Colors[1], offer.Colors[2]
	local price = Store.GetPrice(offer.Kind, offer.Key) :: number
	local home = if Ui.isTouch() then UDim2.new(1, -112, 0.42, 0) else UDim2.new(1, -124, 1, -84)

	local holder: Frame = Ui.make("Frame", { Name = "StationOffer", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = home + UDim2.fromOffset(300, 0), Size = UDim2.fromOffset(200, 60), Rotation = TILT, Parent = gui })
	Ui.make("UIScale", { Parent = holder })

	-- Soft rays turning slowly behind the icon.
	local rays: Frame = Ui.make("Frame", { Name = "Rays", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(104, 104), Parent = holder })
	for i = 0, 5 do
		local ray = Ui.make("Frame", { BackgroundColor3 = top:Lerp(white, 0.6), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 10, 1, 0), Rotation = i * 30, Parent = rays })
		Ui.make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 1) }), Parent = ray })
	end

	local btn: TextButton = Ui.make("TextButton", { Name = "Buy", Text = "", AutoButtonColor = false, BackgroundColor3 = white, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = holder })
	Ui.corner(btn, 12)
	Ui.gradient(btn, { top, bottom }, false, 90)
	Ui.stroke(btn, top:Lerp(white, 0.55), 2.5)
	local shineFrame = Ui.make("Frame", { Name = "Shine", BackgroundColor3 = white, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = btn })
	Ui.corner(shineFrame, 12)
	local shine: UIGradient = Ui.make("UIGradient", { Rotation = 20, Offset = Vector2.new(-1, 0), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 1), NumberSequenceKeypoint.new(0.5, 0.45), NumberSequenceKeypoint.new(0.6, 1), NumberSequenceKeypoint.new(1, 1) }), Parent = shineFrame })

	local function text(props: { [string]: any }, thickness: number): TextLabel
		props.BackgroundTransparency = 1
		props.TextColor3 = props.TextColor3 or white
		props.Font = Theme.Fonts.Display
		local l: TextLabel = Ui.make("TextLabel", props)
		Ui.make("UIStroke", { Color = bottom:Lerp(black, 0.75), Thickness = thickness, Parent = l })
		return l
	end
	text({ Name = "Caption", Text = offer.Caption, TextSize = 13, TextColor3 = top:Lerp(white, 0.55), AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromOffset(20, -5), Size = UDim2.new(1, -20, 0, 16), ZIndex = 3, Parent = holder }, 2)
	text({ Name = "Icon", Text = offer.Icon, TextSize = 46, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 12, 0.5, -3), Size = UDim2.fromOffset(64, 64), ZIndex = 4, Parent = holder }, 0)
	text({ Name = "Badge", Text = offer.Badge, TextSize = 21, TextColor3 = P.Gold, Rotation = -8, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 30, 0.5, 20), Size = UDim2.fromOffset(44, 24), ZIndex = 5, Parent = holder }, 2.5)
	text({ Name = "Title", Text = offer.Title, TextSize = 21, Position = UDim2.fromOffset(44, 7), Size = UDim2.new(1, -50, 0, 30), ZIndex = 3, Parent = holder }, 2)
	local pill = Ui.make("Frame", { Name = "Price", BackgroundColor3 = P.Steel900, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 22, 1, -4), Size = UDim2.fromOffset(84, 28), ZIndex = 3, Parent = holder })
	Ui.corner(pill, 14)
	Ui.stroke(pill, top:Lerp(white, 0.3), 1.5)
	Ui.make("TextLabel", { BackgroundTransparency = 1, Text = ROBUX .. " " .. Ui.formatNumber(price), Font = Theme.Fonts.Display, TextSize = 16, TextColor3 = white, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = pill })

	Ui.sounds(btn)
	local busy = false
	btn.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		if not ProgressionClient.BuyStoreItem(offer.Kind, offer.Key).ok then
			manager.Open("Store")
		end
		task.wait(1)
		busy = false
	end)

	card = holder
	cardKey = offer.Key
	cardPrice = price
	task.delay(pause, function()
		if card == holder then
			Ui.tween(holder, 0.45, { Position = home }, Enum.EasingStyle.Back)
		end
	end)

	task.spawn(function()
		task.wait(1)
		local nextShake = os.clock()
		while holder.Parent and card == holder do
			if Settings.Get("ReduceEffects") then
				task.wait(1)
			else
				rays.Rotation += 1
				if os.clock() >= nextShake then
					nextShake = os.clock() + SHAKE_EVERY
					task.spawn(shake, holder, shine)
				end
				task.wait(1 / 30)
			end
		end
	end)
end

-- Shows, swaps or hides the card to match where the player is and what they own.
local function update()
	if not Station.IsWelding() or blocked() then
		hide()
		return
	end
	local list = choices()
	if #list == 0 then
		hide()
		return
	end
	local offer = list[(turn - 1) % #list + 1]
	if offer.Key ~= cardKey or Store.GetPrice(offer.Kind, offer.Key) ~= cardPrice then
		show(offer)
	end
end

function StationOffer.Init(screens: any)
	manager = screens
	gui = Ui.screenGui("IRONCLASH_StationOffer", 4)
	Ui.attachScale(gui)
	manager.Opened:Connect(function(name)
		openScreen = name
		update()
	end)
	Station.Changed:Connect(update)
	Store.Changed:Connect(update)
	;(Players.LocalPlayer :: Player):WaitForChild("PlayerGui").ChildAdded:Connect(function(child)
		if child.Name == "CombatHUD" then
			update()
		end
	end)
	-- Prices arrive one by one, fights and the tutorial end, and offers take turns.
	task.spawn(function()
		local shownFor = 0
		while true do
			task.wait(1)
			shownFor = if card then shownFor + 1 else 0
			if shownFor >= SWAP_EVERY then
				shownFor = 0
				turn += 1
			end
			update()
		end
	end)
end

return StationOffer
