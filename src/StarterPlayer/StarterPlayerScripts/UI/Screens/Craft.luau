--!strict
--[[
	Craft screen: a tab with picture and price for every machine, one for fighting styles and one for cosmetics
	Owner: Person 3 (World, UI and Events)

	The pages are CraftMachine (one of Core's enabled Config.LootPools), CraftStyles and CraftCosmetics. The Limited tab
	counts down to the next rotation (Config.LimitedParts); the season's machine is only there while a season runs.
	A machine that isn't unlocked yet has a padlock on its tab, and its buttons say what to do first (the server decides:
	GetOverview; what each goal is called is here).
	The "i" button explains how all of it works, in a few short lines.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent
local Ui = require(UI.Lib.Ui)
local GameData = require(UI.Lib.GameData)
local InfoPanel = require(UI.Lib.InfoPanel)
local WorldState = require(UI.Lib.WorldState)
local CurrencyIcon = require(UI.Components.CurrencyIcon)
local Fluid = require(UI.Components.Fluid)
local PartIcon = require(UI.Components.PartIcon)
local CraftMachine = require(script.Parent.CraftMachine)
local CraftStyles = require(script.Parent.CraftStyles)
local CraftCosmetics = require(script.Parent.CraftCosmetics)
local Cosmetics = require(ReplicatedStorage.Config.Cosmetics) :: any
local FriendLuck = require(ReplicatedStorage.Config.FriendLuck)
local LimitedParts = require(ReplicatedStorage.Config.LimitedParts) :: any
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local StyleRolls = require(ReplicatedStorage.Config.StyleRolls)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Craft" }

local STYLES = "Styles"
local COSMETICS = "Cosmetics"
local TABS = 56
local LUCK_EVERY = 15 -- seconds: weather, events and friends change the luck while the screen is open
local ACCENTS: { [string]: Color3 } = {
	ScrapHeap = P.NeonOrange,
	Foundry = P.ElectricBlue,
	CoreVault = P.EnergyPurple,
	LimitedPress = P.Gold,
}

local root: Frame
local tabRow: Frame
local card: Frame
local screens: any = nil -- ScreenManager
local selectedId: string? = nil
local page: any = nil -- the machine on show (CraftMachine)
local tabKey, pageKey = "", ""
local marks: { [string]: { Stroke: UIStroke, Button: TextButton, Accent: Color3, Padlock: TextLabel } } = {}
local locks: { [string]: CraftMachine.Lock } = {} -- machines the server says are still locked
local asking = false

local function season(): any?
	local running = WorldState.Get().Season
	return running and running.Def
end

local function accentOf(machine: GameData.Machine): Color3
	local def = if machine.Rotation == "Season" then season() else nil
	return if def then def.Palette.Primary else ACCENTS[machine.Id] or P.ElectricBlue
end

local function explain()
	InfoPanel.open(root, "How crafting works", {
		{ Title = "Opening", Text = "Pay the price, get one random part. The odds are exact and already count your luck." },
		{ Title = "Luck", Text = "More luck means rarer parts. Upgrades, boosts, weather and events all add to it.", Color = P.SuccessGreen },
		{ Title = "Friends", Text = string.format("Each friend in your server: +%d%% luck, up to %d friends.", math.floor(FriendLuck.PerFriend * 100 + 0.5), FriendLuck.MaxFriends), Color = P.SuccessGreen },
		{ Title = "Condition", Text = "1 to 100. Higher is stronger. Repair parts in Robots." },
		{ Title = "Finishes and mutations", Text = "Any part can come with a rare look. Mutations change its stats too.", Color = P.EnergyPurple },
		{ Title = "Limited parts", Text = "They change every " .. math.floor(LimitedParts.RotationSeconds / 3600) .. " hours and come back later.", Color = P.Gold },
		{ Title = "Event parts", Text = "Only made while their event runs.", Color = P.Gold },
		{ Title = "Styles and cosmetics", Text = "Luck doesn't change their odds. Repeats pay part of the price back. Cosmetics are only for show." },
	})
end

-- The parts a machine can make right now.
local function partsOf(machine: GameData.Machine): { string }
	if machine.Rotation == "Limited" then
		return LimitedParts.at(Ui.serverNow()).Parts
	end
	local ids = {}
	local running = WorldState.Get().Season
	for _, entry in machine.Entries do
		local def = GameData.GetDefinition(entry.DefinitionId)
		if def and (machine.Rotation ~= "Season" or (running and def.Season == running.Id)) then
			table.insert(ids, entry.DefinitionId)
		end
	end
	-- The best ones first.
	table.sort(ids, function(a, b)
		local first, second = GameData.GetDefinition(a) :: any, GameData.GetDefinition(b) :: any
		local x, y = Theme.GetRarity(first.MinRarity).Order, Theme.GetRarity(second.MinRarity).Order
		return if x ~= y then x > y else a < b
	end)
	return ids
end

local function captionOf(machine: GameData.Machine): string
	if machine.Rotation == "Limited" then
		local now = Ui.serverNow()
		local current = LimitedParts.at(now)
		return string.format("%s · next: %s in %s", current.Title, LimitedParts.next(now).Title, Ui.formatDuration(current.EndsAt - now))
	elseif machine.Rotation == "Season" then
		local def = season()
		return if def then "Only during " .. def.DisplayName else "What you can get"
	end
	return "What you can get"
end

-- { Metric, Count, Have } from Config.MachineProgression, in words.
local function lockText(goal: any): CraftMachine.Lock
	if goal and goal.Metric == "MachinesOpened" then
		return {
			Short = string.format("Open %d parts first", goal.Count),
			Long = string.format("Open %d more part%s from other machines first", goal.Count - goal.Have, if goal.Count - goal.Have == 1 then "" else "s"),
		}
	elseif goal and goal.Metric == "PveCleared" then
		return { Short = string.format("Beat fight level %d", goal.Count), Long = string.format("Beat level %d in Fight to unlock this machine", goal.Count) }
	end
	return { Short = "Locked", Long = "This machine isn't unlocked yet" }
end

-- Asks the server which machines are locked. Nothing changes on screen when it can't say.
local function refreshLocks()
	if asking then
		return
	end
	asking = true
	local reply = ProgressionClient.GetOverview()
	asking = false
	if not reply.ok or type(reply.Value) ~= "table" or type(reply.Value.Machines) ~= "table" then
		return
	end
	table.clear(locks)
	for _, machine in reply.Value.Machines do
		if not machine.Unlocked then
			local open = nil
			for _, goal in machine.Requires or {} do
				if goal.Have < goal.Count then
					open = goal
					break
				end
			end
			locks[machine.PoolId] = lockText(open)
		end
	end
	for id, m in marks do
		m.Padlock.Visible = locks[id] ~= nil
	end
	if page then
		page.RefreshMoney()
	end
end

local render: () -> ()

local function buildTabs(machines: { GameData.Machine })
	for _, c in tabRow:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	table.clear(marks)
	local count = #machines + 2
	local layout = tabRow:FindFirstChildOfClass("UIGridLayout") :: UIGridLayout
	layout.CellSize = UDim2.new(1 / count, -6, 1, 0)
	local function tab(order: number, id: string, text: string, accent: Color3, currency: string, price: string, picture: (TextButton) -> ())
		local b: TextButton = Ui.make("TextButton", { Name = id, Text = "", AutoButtonColor = true, BackgroundColor3 = P.Steel700, BorderSizePixel = 0, LayoutOrder = order, Parent = tabRow })
		Ui.corner(b, 9)
		Ui.sounds(b)
		picture(b)
		local name = Ui.label({ Text = text, Font = Theme.Fonts.Heading, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(56, 5), Size = UDim2.new(1, -60, 0, 24), Parent = b })
		Fluid.fitText(name, 16)
		CurrencyIcon.new({ Size = 18, Position = UDim2.fromOffset(56, 31), Parent = b }, currency)
		Ui.label({ Text = price, Font = Theme.Fonts.Display, TextSize = 15, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(79, 31), Size = UDim2.new(1, -82, 0, 18), Parent = b })
		local padlock = Ui.label({ Name = "Padlock", Text = "🔒", TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.new(0, 32, 1, -26), Size = UDim2.fromOffset(22, 22), ZIndex = 5, Visible = locks[id] ~= nil, Parent = b })
		marks[id] = { Stroke = Ui.stroke(b, accent, 2), Button = b, Accent = accent, Padlock = padlock }
		b.Activated:Connect(function()
			if selectedId ~= id then
				selectedId = id
				render()
			end
		end)
	end
	local function emoji(text: string): (TextButton) -> ()
		return function(b)
			Ui.label({ Text = text, TextSize = 30, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(4, 4), Size = UDim2.new(0, 48, 1, -8), Parent = b })
		end
	end
	for i, machine in machines do
		local accent = accentOf(machine)
		tab(i, machine.Id, if machine.Rotation == "Limited" then "Limited" else machine.DisplayName, accent, machine.Price.Currency, Ui.formatNumber(machine.Price.Amount), function(b)
			local parts = partsOf(machine)
			PartIcon.part({ Position = UDim2.fromOffset(4, 4), Size = UDim2.new(0, 48, 1, -8), Parent = b }, { DefinitionId = parts[math.min(#parts, i)] or "Shell_Mk1", Rarity = "Legendary", Seed = i })
		end)
	end
	tab(count - 1, STYLES, "Styles", P.WarningRed, StyleRolls.Currency, Ui.formatNumber(StyleRolls.Cost), emoji("🥊"))
	local cheapest = math.huge
	for _, crate in Cosmetics.Crates do
		cheapest = math.min(cheapest, crate.Cost)
	end
	tab(count, COSMETICS, "Cosmetics", P.EnergyPurple, Cosmetics.Currency, Ui.formatNumber(cheapest) .. "+", emoji("💃"))
end

render = function()
	if not root then
		return
	end
	local machines = {}
	local machine: GameData.Machine? = nil
	local ids = {}
	for _, m in GameData.GetMachines() do
		if m.Rotation ~= "Season" or season() then
			table.insert(machines, m)
			table.insert(ids, m.Id)
			if m.Id == selectedId then
				machine = m
			end
		end
	end
	if machine == nil and selectedId ~= STYLES and selectedId ~= COSMETICS then
		machine = machines[1]
		selectedId = machine and machine.Id
	end
	-- What changes with time: the featured parts and the running season.
	local when = LimitedParts.at(Ui.serverNow()).Index .. "|" .. (if season() then WorldState.Get().Season.Id else "")
	local key = table.concat(ids, ",") .. "|" .. when
	if key ~= tabKey then
		tabKey = key
		buildTabs(machines)
	end
	for id, m in marks do
		local on = id == selectedId
		m.Button.BackgroundColor3 = if on then P.Steel700:Lerp(m.Accent, 0.4) else P.Steel700
		m.Stroke.Transparency = if on then 0 else 0.75
		m.Stroke.Thickness = if on then 3 else 1.5
	end

	local nextPage = tostring(selectedId) .. "|" .. (if machine and machine.Rotation then when else "")
	if nextPage == pageKey and page then
		page.RefreshMoney()
		task.spawn(page.RefreshOdds)
		return
	end
	pageKey = nextPage
	page = nil
	for _, c in card:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	if selectedId == STYLES then
		CraftStyles.Render(card, root)
	elseif selectedId == COSMETICS then
		CraftCosmetics.Render(card, root, screens)
	elseif machine then
		local m = machine
		page = CraftMachine.new(card, root, m, {
			Accent = accentOf(m),
			Parts = partsOf(m),
			Featured = m.Rotation ~= nil,
			Caption = function()
				return captionOf(m)
			end,
			Lock = function()
				return locks[m.Id]
			end,
			Opened = function()
				if next(locks) then
					task.spawn(refreshLocks)
				end
			end,
		})
	else
		Ui.label({ Text = "No machines are open right now.", TextColor3 = P.Steel400, Parent = card })
	end
end

-- Shows this tab the next time the screen opens ("Styles", "Cosmetics" or a machine's id).
function Screen.Select(tabId: string)
	selectedId = tabId
end

function Screen.Build(container: Frame, manager: any)
	root = container
	screens = manager
	tabRow = Ui.make("Frame", { Name = "Tabs", BackgroundTransparency = 1, Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -52, 0, TABS), Parent = container })
	Ui.make("UIGridLayout", { CellPadding = UDim2.fromOffset(6, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabRow })
	InfoPanel.button(container, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 8), Size = UDim2.fromOffset(44, 44) }, explain)
	card = Ui.panel({ Name = "Page", Position = UDim2.fromOffset(0, TABS + 10), Size = UDim2.new(1, 0, 1, -TABS - 10), BackgroundColor3 = P.Steel900, Parent = container })
	Ui.padding(card, 10)
	render()
	task.spawn(refreshLocks)
	GameData.Changed:Connect(function(what)
		if page and container.Visible and (what == "Currencies" or what == "Inventory") then
			page.RefreshMoney()
		end
	end)
	task.spawn(function()
		local seconds = 0
		while container.Parent do
			task.wait(1)
			seconds += 1
			if page and container.Visible then
				-- The countdown, and new parts the moment they rotate in.
				local when = LimitedParts.at(Ui.serverNow()).Index .. "|" .. (if season() then WorldState.Get().Season.Id else "")
				if string.sub(tabKey, -#when) == when then
					page.RefreshCaption()
					if seconds % LUCK_EVERY == 0 then
						task.spawn(page.RefreshOdds)
						if next(locks) then
							task.spawn(refreshLocks) -- a fight won or a part opened elsewhere
						end
					end
				else
					render()
				end
			end
		end
	end)
end

function Screen.Refresh()
	task.spawn(refreshLocks)
	render()
end

return Screen
