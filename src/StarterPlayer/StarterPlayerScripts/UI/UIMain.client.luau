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
local WorldState = require(UI.Lib.WorldState)
local WeatherPresenter = require(UI.Parent:WaitForChild("World"):WaitForChild("WeatherPresenter"))

ScreenManager.Init()
ScreenManager.Register("Inventory", require(UI.Screens.Inventory))
ScreenManager.Register("Assembly", require(UI.Screens.Assembly))
ScreenManager.Register("Fight", require(UI.Screens.Fight))
ScreenManager.Register("Machines", require(UI.Screens.Machines))
ScreenManager.Register("Collection", require(UI.Screens.Collection))
ScreenManager.Register("Events", require(UI.Screens.Events))
ScreenManager.Register("Settings", require(UI.Screens.SettingsScreen))

Announcer.Init()
Reveal.Init()
Hud.Init()
WeatherPresenter.Init()

-- World stations: a ProximityPrompt with an "OpensScreen" attribute opens that screen.
local ProximityPromptService = game:GetService("ProximityPromptService")
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	local screen = prompt:GetAttribute("OpensScreen")
	if type(screen) == "string" then
		ScreenManager.Open(screen)
	elseif prompt.ObjectText ~= "" then
		Announcer.Show({ Title = prompt.ObjectText, Subtitle = "Coming soon!", Accent = Color3.fromRGB(122, 132, 150) })
	end
end)

-- Data changes refresh whichever screen is open.
GameData.Changed:Connect(function(what)
	if what == "Inventory" or what == "Robots" or what == "Ready" then
		ScreenManager.RefreshIfOpen("Inventory")
		ScreenManager.RefreshIfOpen("Assembly")
		ScreenManager.RefreshIfOpen("Fight") -- power and completeness follow the equipped parts
	end
	if what == "Collection" or what == "Ready" then
		ScreenManager.RefreshIfOpen("Collection")
	end
end)
-- Connect to Core (CoreClient) after the listeners above exist, so the first profile is not missed.
GameData.Start()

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
