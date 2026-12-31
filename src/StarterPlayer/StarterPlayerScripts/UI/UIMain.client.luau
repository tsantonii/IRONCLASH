--[[
	UIMain
	Owner: Person 3 (World, UI and Events)

	Starts the IRONCLASH interface and world presentation on the client, keeps the open screen up to date, and
	decides what is worth a banner. Weather, events and boosts are icons on the HUD (UI/EffectIcons); only a very
	rare one, a new season, a great part in the shop and things that happened to the player get a banner.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Wait until the server has published world state.
ReplicatedStorage:WaitForChild("WorldState")

local UI = script.Parent
local Announcer = require(UI.Announcer)
local Hud = require(UI.Hud)
local Reveal = require(UI.Reveal)
local ScreenManager = require(UI.Screens.ScreenManager)
local GameData = require(UI.Lib.GameData)
local Settings = require(UI.Lib.Settings)
local WorldState = require(UI.Lib.WorldState)
local WorldFolder = UI.Parent:WaitForChild("World")
local WeatherPresenter = require(WorldFolder:WaitForChild("WeatherPresenter"))
local FightScreens = require(WorldFolder:WaitForChild("FightScreens"))
local Crowd = require(WorldFolder:WaitForChild("Crowd"))
local Sprint = require(WorldFolder:WaitForChild("Sprint"))
local WeldFx = require(WorldFolder:WaitForChild("WeldFx"))
local CoreClient = require(ReplicatedStorage.Shared.CoreClient)
local Weld = require(ReplicatedStorage.Config.Weld)
local Tutorial = require(UI.Tutorial)
local PlayersScreen = require(UI.Screens.Players)
local PlayerClick = require(WorldFolder:WaitForChild("PlayerClick"))

Settings.Changed:Connect(function(key, value)
	if key == "ReduceEffects" then
		require(ReplicatedStorage.Shared.PartAura).SetReduced(value)
	end
end)
Settings.Connect() -- sound volumes and the saved comfort settings
ScreenManager.Init()
ScreenManager.Register("Robots", require(UI.Screens.Robots))
local Craft = require(UI.Screens.Craft)
ScreenManager.Register("Craft", Craft)
ScreenManager.Register("Fight", require(UI.Screens.Fight))
ScreenManager.Register("Station", require(UI.Screens.Station))
ScreenManager.Register("Shop", require(UI.Screens.Shop))
ScreenManager.Register("Players", PlayersScreen)
ScreenManager.Register("Collection", require(UI.Screens.Collection))
ScreenManager.Register("Events", require(UI.Screens.Events))
ScreenManager.Register("Settings", require(UI.Screens.SettingsScreen))
-- Person 4: the Robux shop, the player market and trading.
local Market = require(UI.Screens.Market)
local Trade = require(UI.Screens.Trade)
ScreenManager.Register("Store", require(UI.Screens.Store))
ScreenManager.Register("Market", Market)
ScreenManager.Register("Trade", Trade)

Announcer.Init()
Reveal.Init()
Hud.Init()
WeatherPresenter.Init()
-- Craft, on its Cosmetics tab.
local function openCosmetics()
	Craft.Select("Cosmetics")
	if ScreenManager.IsOpen("Craft") then
		Craft.Refresh()
	else
		ScreenManager.Open("Craft")
	end
end
-- These look after the world, so one failing never stops the rest of the interface.
for name, mod in {
	FightScreens = FightScreens,
	FlyingScreens = require(WorldFolder:WaitForChild("FlyingScreens")),
	SkyTrain = require(WorldFolder:WaitForChild("SkyTrain")),
	Crowd = Crowd,
	Sprint = Sprint,
	WeldFx = WeldFx,
	RingFights = require(WorldFolder:WaitForChild("RingFights")),
	Music = require(WorldFolder:WaitForChild("Music")),
	Companions = require(WorldFolder:WaitForChild("Companions")),
	Market = Market,
	Trade = { Init = function()
		Trade.Init(ScreenManager)
	end },
	Offers = { Init = function()
		require(UI.Offers).Init(ScreenManager)
	end },
	CrowdSound = require(WorldFolder:WaitForChild("CrowdSound")),
	Dances = require(WorldFolder:WaitForChild("Dances")),
	TitleTags = require(WorldFolder:WaitForChild("TitleTags")),
	EmoteWheel = { Init = function()
		require(UI.EmoteWheel).Init(openCosmetics)
	end },
	PlayerClick = PlayerClick,
} :: { [string]: { Init: () -> () } } do
	local ok, err = pcall(mod.Init)
	if not ok then
		warn("[UIMain] " .. name .. " failed: " .. tostring(err))
	end
end

-- A robot's part list makes way for a full screen.
local RobotInspect = require(UI.RobotInspect)
ScreenManager.Opened:Connect(function(name)
	if name then
		RobotInspect.Close()
	end
end)

-- Clicking a player, or "Stats" on their robot's panel, opens their stats.
PlayerClick.Clicked:Connect(function(player: Player)
	PlayersScreen.Show(player.UserId)
end)
RobotInspect.StatsWanted:Connect(function(player: Player)
	PlayersScreen.Show(player.UserId)
end)

-- Roblox's own player list opens in the top right corner, over the Settings button and the menu, and takes
-- their clicks. Everyone in the server is still listed in the Esc menu.
game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)

-- A ProximityPrompt with an "OpensScreen" attribute opens that screen.
local ProximityPromptService = game:GetService("ProximityPromptService")
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	local screen = prompt:GetAttribute("OpensScreen")
	if screen == "Cosmetics" then
		openCosmetics()
	elseif type(screen) == "string" then
		ScreenManager.Open(screen)
	end
end)

-- Data changes refresh whichever screen is open.
GameData.Changed:Connect(function(what)
	if what == "Inventory" or what == "Robots" or what == "Ready" then
		ScreenManager.RefreshIfOpen("Robots")
		ScreenManager.RefreshIfOpen("Fight") -- power and completeness follow the equipped parts
	end
	if what == "Station" or what == "Currencies" or what == "Ready" then
		ScreenManager.RefreshIfOpen("Station")
	end
	if what == "Shop" or what == "Currencies" then
		ScreenManager.RefreshIfOpen("Shop")
	end
	if what == "Controllers" then
		ScreenManager.RefreshIfOpen("Shop")
	end
	if what == "ShopRestocked" then
		-- An ordinary restock is only the clock on the Shop button. A Mythic or better part is worth telling.
		local Rarities = require(ReplicatedStorage.Config.Rarities)
		local best, bestOrder = nil, 0
		for _, offer in GameData.GetShop().Offers do
			local order = Rarities.Tiers[offer.Component.Rarity].Order
			if order > bestOrder then
				best, bestOrder = GameData.ToItem(offer.Component), order
			end
		end
		if best and bestOrder >= Rarities.Tiers.Mythic.Order and CoreClient.IsTutorialDone() then -- not over the first steps
			local look = if best.Look then (string.gsub(best.Look, "(%l)(%u)", "%1 %2")) .. " " else ""
			local color = require(UI.Lib.Ui).Theme.GetRarity(best.Rarity).Color
			Announcer.Show({ Title = best.Rarity .. " part in the shop!", Subtitle = look .. best.DisplayName, Accent = color, Icon = "🛒" })
			pcall(function()
				local channel = game:GetService("TextChatService").TextChannels.RBXSystem
				channel:DisplaySystemMessage(string.format('<font color="#%s">🛒 In the shop: %s %s%s</font>', color:ToHex(), best.Rarity, look, best.DisplayName))
			end)
		end
	end
	if what == "Collection" or what == "Ready" then
		ScreenManager.RefreshIfOpen("Collection")
	end
end)
WeldFx.LevelUp:Connect(function(level)
	if ScreenManager.IsOpen("Station") then
		return -- that screen shows it, and a banner would cover its Upgrade button
	end
	Announcer.Show({ Title = Weld.Levels[level].Name .. "!", Subtitle = "Station level " .. level .. ": more {Scrap} per weld", Accent = Color3.fromRGB(255, 160, 60), Icon = "⚒" })
end)

-- Connect to Core (CoreClient) after the listeners above exist, so the first profile is not missed.
GameData.Start()

Tutorial.Start({ GetButton = Hud.GetButton, OpenScreen = ScreenManager.Open, CloseScreen = ScreenManager.Close, Opened = ScreenManager.Opened })

-- What happened to the player elsewhere. Store, Market, Trade and SpacePopup show their own; a type nobody knows
-- is left alone.
local CosmeticData = require(UI.Lib.CosmeticData)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local GOLD, RED = Color3.fromRGB(255, 206, 92), Color3.fromRGB(255, 80, 80)
local PLACES = { "You won the tournament!", "Tournament: 2nd place!", "Tournament: 3rd place!" }

-- { Credits = 100 } -> "+{Credits:100}"
local function rewardLine(rewards: { [string]: number }): string
	local words = {}
	for _, id in { "Scrap", "Credits", "Cores", "EventTokens" } do
		if (rewards[id] or 0) > 0 then
			table.insert(words, "+{" .. id .. ":" .. math.floor(rewards[id]) .. "}")
		end
	end
	return table.concat(words, "  ")
end

ProgressionClient.OnNotice(function(notice)
	if notice.Type == "PassesChanged" or notice.Type == "Purchase" then
		CosmeticData.Load()
	elseif notice.Type == "TournamentPrize" then
		local line = rewardLine(notice.Rewards or {})
		if line ~= "" or PLACES[notice.Place] then
			Announcer.Show({ Title = PLACES[notice.Place] or "Tournament over", Subtitle = if line ~= "" then line else "Well fought", Accent = GOLD, Icon = "🏆" })
		end
	elseif notice.Type == "TournamentDropped" then
		Announcer.Show({ Title = "Out of the tournament", Subtitle = "You couldn't take part this time", Accent = RED, Icon = "🏆" })
	end
end)

-- The result card after a fight draws what it paid with our currency pictures.
local victoryCard = ReplicatedStorage.Shared:WaitForChild("Combat"):WaitForChild("VictoryCard");
(require(victoryCard) :: any).Icon = require(UI.Components.CurrencyIcon).new

-- A fight starts (a match was found, a challenge accepted): whatever menu is open makes way.
local me = game:GetService("Players").LocalPlayer :: Player
me:WaitForChild("PlayerGui").ChildAdded:Connect(function(child)
	if child.Name == "CombatHUD" then
		ScreenManager.Close()
	end
end)

-- A campaign robot dropped a part: reveal it once the player is back from the fight.
local playerGui = (game:GetService("Players").LocalPlayer :: Player):WaitForChild("PlayerGui")
ProgressionClient.OnNotice(function(notice)
	if notice.Type ~= "BattleReward" or not (notice.Drop or notice.DropFull) then
		return
	end
	while playerGui:FindFirstChild("CombatHUD") or Reveal.IsPlaying() do
		task.wait(0.3)
	end
	local item = notice.Drop and GameData.ToItem(notice.Drop)
	if item then
		local definition = GameData.GetDefinition(notice.Drop.DefinitionId)
		local exclusive = definition ~= nil and definition.Boss ~= nil
		Announcer.Show({ Title = if exclusive then "Boss drop!" else "Part drop!", Subtitle = item.DisplayName .. (if exclusive then ": only this boss has it" else ""), Accent = Color3.fromRGB(214, 92, 40), Icon = "★" })
		Reveal.Play({ DisplayName = item.DisplayName, Rarity = item.Rarity, Slot = item.Slot, Variant = item.Look, Model = item.Model, Tag = item.Tag })
	elseif notice.DropFull then
		Announcer.Show({ Title = "No room for the drop", Subtitle = "Your inventory is full. Sell some parts first", Accent = RED })
	end
end)

-- Weather and events pop up as icons; a banner is only for the very rare ones (a low Weight in Config/World).
local RARE = 1
local last = WorldState.Get()
WorldState.Changed:Connect(function(now)
	if now.Weather.Id ~= last.Weather.Id and now.Weather.Id ~= "Clear" and (now.Weather.Def.Weight or RARE) < RARE then
		local d = now.Weather.Def
		Announcer.Show({ Title = d.DisplayName, Subtitle = d.Description, Accent = d.Presentation.Accent, Icon = "☁" })
	end
	local before = {}
	for _, ev in last.Events do
		before[ev.Id] = true
	end
	for _, ev in now.Events do
		if not before[ev.Id] and (ev.Def.Weight or RARE) < RARE then
			Announcer.Show({ Title = ev.Def.DisplayName, Subtitle = ev.Def.Description, Accent = ev.Def.Accent, Icon = ev.Def.Icon })
		end
	end
	if now.Season and (not last.Season or last.Season.Id ~= now.Season.Id) then
		local d = now.Season.Def
		Announcer.Show({ Title = d.DisplayName, Subtitle = d.Tagline, Accent = d.Palette.Primary, Icon = "🎉" })
	end
	last = now
end)
