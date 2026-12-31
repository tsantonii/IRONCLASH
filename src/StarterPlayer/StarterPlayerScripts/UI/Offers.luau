--!strict
--[[
	Offers (shop pop-ups)
	Owner: Person 4 (Economy and Progression)

	A small card at the left (above the effect icons; on phones at the top, clear of the thumbstick) that shows one shop item: what it does, its real Robux price, "See it"
	(opens the Store) and a close button. Kept polite on purpose:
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
	local touch = Ui.isTouch()
	local card = Ui.panel({ Name = "Offer", BackgroundColor3 = P.Steel900, BackgroundTransparency = 0, AnchorPoint = Vector2.new(0, if touch then 0 else 1), Position = if touch then UDim2.fromOffset(212, 10) else UDim2.new(0, 16, 1, -100), Size = UDim2.fromOffset(340, 134), Parent = gui })
	local edge = card:FindFirstChildOfClass("UIStroke") :: UIStroke
	edge.Color, edge.Thickness, edge.Transparency = P.Gold, 2, 0
	Ui.label({ Text = item.DisplayName, Font = Theme.Fonts.Heading, TextSize = 18, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -76, 0, 22), Parent = card })
	Ui.label({ Text = item.Description or "", TextColor3 = P.White, TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd, TextYAlignment = Enum.TextYAlignment.Top, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(14, 34), Size = UDim2.new(1, -76, 0, 36), Parent = card })
	local see = Ui.button({ Name = "See", Text = "See it" .. (if price then "  ·  " .. ROBUX .. " " .. Ui.formatNumber(price) else ""), TextSize = 18, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -10), Size = UDim2.new(1, -24, 0, 48), Parent = card }, "Primary")
	local x = Ui.button({ Name = "Close", Text = "X", Font = Theme.Fonts.Display, TextSize = 18, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(44, 44), Parent = card }, "Ghost")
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
