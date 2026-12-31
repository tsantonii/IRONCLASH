--!strict
--[[
	Offers (shop pop-ups)
	Owner: Person 4 (Economy and Progression)

	A small card in the bottom left that shows one shop item: what it does, its real Robux price, "See it"
	(opens the Robux Store) and a close button. Kept polite on purpose:
	  - the first one after 4 minutes of play, then at most one every 15 minutes, 4 per session
	  - never during a fight, never over an open screen, never for a pass the player owns
	  - no countdowns or "limited time" claims: it only says what the item is and costs
	  - closing one twice in a row stops them for the session
]]

local Players = game:GetService("Players")

local Ui = require(script.Parent.Lib.Ui)
local StationOffer = require(script.Parent.StationOffer)
local Store = require(script.Parent.Screens.Store)
local Theme = Ui.Theme
local P = Ui.P

local Offers = {}

local FIRST_AFTER = 4 * 60
local EVERY = 15 * 60
local MAX_PER_SESSION = 4
local SHOW_FOR = 12

local ROBUX = utf8.char(0xE002)

local gui: ScreenGui
local manager: any
local shown = 0
local dismissedInARow = 0
local nextIndex = 1
local current: Frame? = nil

local function inFight(): boolean
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	return playerGui ~= nil and playerGui:FindFirstChild("CombatHUD") ~= nil
end

local function close(byPlayer: boolean)
	if current then
		current:Destroy()
		current = nil
		if byPlayer then
			dismissedInARow += 1
		end
	end
end

local function pick(): any?
	local items = Store.GetItems()
	for _ = 1, #items do
		local item = items[(nextIndex - 1) % math.max(#items, 1) + 1]
		nextIndex += 1
		if item and not item.Owned then
			return item
		end
	end
	return nil
end

local function show(item: any)
	close(false)
	local price = Store.GetPrice(item.Kind, item.Key)
	local card = Ui.panel({ Name = "Offer", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, if Ui.isTouch() then -190 else -16), Size = UDim2.fromOffset(320, 116), Parent = gui })
	Ui.stroke(card, P.Gold, 2)
	Ui.label({ Text = "🛒 " .. item.DisplayName .. (if price then "  ·  " .. ROBUX .. " " .. Ui.formatNumber(price) else ""), Font = Theme.Fonts.Heading, Position = UDim2.fromOffset(12, 10), Size = UDim2.new(1, -44, 0, 0), Parent = card })
	Ui.label({ Text = item.Description or "", TextColor3 = P.Steel400, TextSize = Theme.TextSize.Small, Position = UDim2.fromOffset(12, 36), Size = UDim2.new(1, -24, 0, 0), Parent = card })
	local see = Ui.button({ Text = "SEE IT", TextSize = Theme.TextSize.Small + 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -10), Size = UDim2.fromOffset(120, 32), Parent = card }, "Primary")
	local x = Ui.button({ Text = "X", Font = Theme.Fonts.Display, TextSize = 16, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 6), Size = UDim2.fromOffset(28, 28), Parent = card }, "Ghost")
	see.Activated:Connect(function()
		dismissedInARow = 0
		close(false)
		manager.Open("Store")
	end)
	x.Activated:Connect(function()
		close(true)
	end)
	current = card
	shown += 1
	task.delay(SHOW_FOR, function()
		if current == card then
			close(false)
		end
	end)
end

-- True when a pop-up may appear right now.
local function quiet(): boolean
	return not inFight() and not manager.IsOpen("Store")
end

function Offers.Init(screens: any)
	manager = screens
	gui = Ui.screenGui("IRONCLASH_Offers", 5)
	Ui.attachScale(gui)
	Store.Load() -- the list and prices are ready before the first offer
	StationOffer.Init(screens) -- the card at the welding station
	-- Any screen opening hides an offer.
	manager.Opened:Connect(function(name)
		if name then
			close(false)
		end
	end)
	local openScreen: string? = nil
	manager.Opened:Connect(function(name)
		openScreen = name
	end)
	task.spawn(function()
		task.wait(FIRST_AFTER)
		while shown < MAX_PER_SESSION and dismissedInARow < 2 do
			if openScreen == nil and quiet() then
				local item = pick()
				if item then
					show(item)
				end
				task.wait(EVERY)
			else
				task.wait(20)
			end
		end
	end)
end

return Offers
