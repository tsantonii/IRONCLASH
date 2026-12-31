--[[
	UIMain
	Owner: Person 3 (World, UI and Events)

	Starts the IRONCLASH interface and world presentation on the client.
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
local Weld = require(ReplicatedStorage.Config.Weld)
local Tutorial = require(UI.Tutorial)
local Daily = require(UI.Screens.Daily)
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
local Achievements = require(UI.Screens.Achievements)
ScreenManager.Register("Achievements", Achievements)
ScreenManager.Register("Fight", require(UI.Screens.Fight))
ScreenManager.Register("Daily", Daily)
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
	ChampionStatue = require(WorldFolder:WaitForChild("ChampionStatue")),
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
	ShopStall = require(WorldFolder:WaitForChild("ShopStall")),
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

-- World stations: a ProximityPrompt with an "OpensScreen" attribute opens that screen.
local ProximityPromptService = game:GetService("ProximityPromptService")
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	local screen = prompt:GetAttribute("OpensScreen")
	if screen == "Cosmetics" then
		openCosmetics()
	elseif type(screen) == "string" then
		ScreenManager.Open(screen)
	elseif prompt.ObjectText ~= "" then
		Announcer.Show({ Title = prompt.ObjectText, Subtitle = "Coming soon!", Accent = Color3.fromRGB(122, 132, 150) })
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
		-- Tell everyone, naming the best part on the counter.
		local Rarities = require(ReplicatedStorage.Config.Rarities)
		local best, bestOrder = nil, 0
		for _, offer in GameData.GetShop().Offers do
			local order = Rarities.Tiers[offer.Component.Rarity].Order
			if order > bestOrder then
				best, bestOrder = GameData.ToItem(offer.Component), order
			end
		end
		if best then
			local look = if best.Look then (string.gsub(best.Look, "(%l)(%u)", "%1 %2")) .. " " else ""
			local great = bestOrder >= Rarities.Tiers.Mythic.Order
			local text = best.Rarity .. " " .. look .. best.DisplayName
			local color = require(UI.Lib.Ui).Theme.GetRarity(best.Rarity).Color
			Announcer.Show({ Title = if great then best.Rarity .. " part in the shop!" else "Parts shop restocked", Subtitle = "Best part: " .. text .. ". New parts in 5 minutes.", Accent = color, Icon = "🛒" })
			pcall(function()
				local channel = game:GetService("TextChatService").TextChannels.RBXSystem
				channel:DisplaySystemMessage(string.format('<font color="#%s">🛒 Parts shop restocked: %s</font>', color:ToHex(), text))
			end)
		end
	end
	if what == "Collection" or what == "Ready" then
		ScreenManager.RefreshIfOpen("Collection")
	end
end)
WeldFx.LevelUp:Connect(function(level)
	Announcer.Show({ Title = Weld.Levels[level].Name .. "!", Subtitle = "Your welding station is now level " .. level, Accent = Color3.fromRGB(255, 160, 60), Icon = "⚒" })
end)
-- The HUD's gift chip follows the daily gift.
Daily.Changed:Connect(function()
	Hud.SetDailyReady(Daily.CanClaim() == true)
end)
GameData.Changed:Connect(function(what)
	if what == "Ready" then
		Daily.Load()
	end
end)

-- Connect to Core (CoreClient) after the listeners above exist, so the first profile is not missed.
GameData.Start()

Tutorial.Start({ GetButton = Hud.GetButton, OpenScreen = ScreenManager.Open, Opened = ScreenManager.Opened })

-- Check the daily gift now and then, so the chip appears when a new day starts.
task.spawn(function()
	while true do
		task.wait(60)
		if Daily.CanClaim() == false then
			Daily.Load()
		end
	end
end)

-- The Achievement Book: a banner for what you just finished, and a number on its button.
local CosmeticData = require(UI.Lib.CosmeticData)
Achievements.ReadyChanged:Connect(Hud.SetBookReady)
require(ReplicatedStorage.Shared.ProgressionClient).OnNotice(function(notice)
	if notice.Type == "Achievement" then
		Announcer.Show({ Title = notice.DisplayName, Subtitle = notice.Difficulty .. " achievement done! Claim it in the book", Accent = require(ReplicatedStorage.Config.Achievements).Colors[notice.Difficulty], Icon = "📖" })
		ScreenManager.RefreshIfOpen("Achievements")
	elseif notice.Type == "Achievements" then
		Hud.SetBookReady(notice.Ready)
	elseif notice.Type == "PassesChanged" or notice.Type == "Purchase" then
		CosmeticData.Load()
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
require(ReplicatedStorage.Shared.ProgressionClient).OnNotice(function(notice)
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
		Announcer.Show({ Title = "No room for the drop", Subtitle = "Your inventory is full, so the part was lost. Make some space.", Accent = Color3.fromRGB(255, 80, 80) })
	end
end)

-- Announce what started since the last snapshot.
local last = WorldState.Get()
WorldState.Changed:Connect(function(now)
	if now.Weather.Id ~= last.Weather.Id and now.Weather.Id ~= "Clear" then
		local d = now.Weather.Def
		Announcer.Show({ Title = d.DisplayName, Subtitle = d.Description, Accent = d.Presentation.Accent, Icon = "☁" })
	end
	local before = {}
	for _, ev in last.Events do
		before[ev.Id] = true
	end
	for _, ev in now.Events do
		if not before[ev.Id] then
			Announcer.Show({ Title = ev.Def.DisplayName, Subtitle = ev.Def.Description, Accent = ev.Def.Accent, Icon = ev.Def.Icon })
		end
	end
	if now.Season and (not last.Season or last.Season.Id ~= now.Season.Id) then
		local d = now.Season.Def
		Announcer.Show({ Title = d.DisplayName, Subtitle = d.Tagline, Accent = d.Palette.Primary, Icon = "🎉" })
	end
	last = now
end)

-- Welcome banner for the season that's already running when the player joins.
if last.Season then
	local d = last.Season.Def
	task.delay(2, function()
		Announcer.Show({ Title = d.DisplayName, Subtitle = d.Tagline, Accent = d.Palette.Primary, Icon = "🎉" })
	end)
end
