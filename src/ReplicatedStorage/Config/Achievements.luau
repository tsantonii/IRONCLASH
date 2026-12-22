--!strict
--[[
	Config.Achievements
	Owner: Person 4 (Economy and Progression)

	The Achievement Book: one-time quests for doing all sorts of things, each claimed by hand in the book
	(Progression.AchievementService). The harder, the better the pay:
	  Easy       Scrap, a few Credits
	  Medium     Credits and Scrap, some titles
	  Hard       Cores, Credits, a title
	  Extreme    Cores, a Legendary part, a title
	  Legendary  a pile of Cores, a Divine part, a title in its own colour and a cosmetic only found here

	Ids are stable save-data identifiers: never rename or reuse one. Metric: a Progression.Metrics name.
	Secret = true hides what to do until it is done. Reward kinds: Config.Milestones.
]]

local Achievements = {}

Achievements.Difficulties = { "Easy", "Medium", "Hard", "Extreme", "Legendary" }
Achievements.Colors = {
	Easy = Color3.fromRGB(96, 170, 90),
	Medium = Color3.fromRGB(58, 130, 205),
	Hard = Color3.fromRGB(140, 80, 200),
	Extreme = Color3.fromRGB(205, 60, 60),
	Legendary = Color3.fromRGB(214, 150, 20),
} :: { [string]: Color3 }

-- The shops of `Professional Tourist`: models in the map (tools/WorldBuilder; PartsShop: Services/ShopStall), and how near counts as a visit.
Achievements.Shops = {
	"FightClub", "UpgradeStation", "CollectionHall", "EventBoard", "TradingPlaza",
	"PartsShop", "AssemblyStation", "ComponentStorage", "CraftStation",
}
Achievements.ShopRange = 16 -- studs
Achievements.MaxWalkSpeed = 45 -- studs a second: anything faster was a teleport or a cheat

-- Chapters of the book, in order.
Achievements.Chapters = {
	{ Id = "Ring", DisplayName = "Tales of the Ring", Icon = "🥊" },
	{ Id = "Workshop", DisplayName = "Nuts and Bolts", Icon = "🔧" },
	{ Id = "Showoff", DisplayName = "Born to Show Off", Icon = "🕺" },
	{ Id = "Oddball", DisplayName = "Strange but True", Icon = "🧦" },
}

local function money(currency: string)
	return function(amount: number)
		return { Kind = "Currency", Currency = currency, Amount = amount }
	end
end
local scrap, credits, cores = money("Scrap"), money("Credits"), money("Cores")
local function title(id: string)
	return { Kind = "Unlock", Id = id }
end
local function cosmetic(id: string)
	return { Kind = "Cosmetic", Id = id }
end
local APEX = { "Skeleton_Apex", "Systems_Apex", "Neuroptics_Apex", "Wiring_Apex", "Shell_Apex" }
local MK1 = { "Skeleton_Mk1", "Systems_Mk1", "Neuroptics_Mk1", "Wiring_Mk1", "Shell_Mk1" }
local function part(rarity: string)
	return { Kind = "Part", Choices = if rarity == "Rare" then MK1 else APEX, Rarity = rarity }
end

local list: { any } = {}
local function add(chapter: string, id: string, difficulty: string, name: string, description: string, metric: string, goal: number, rewards: { any }, secret: boolean?)
	table.insert(list, { Id = id, Chapter = chapter, Difficulty = difficulty, DisplayName = name, Description = description, Metric = metric, Goal = goal, Rewards = rewards, Secret = secret })
end

---------------------------------------------------------------- Tales of the Ring
add("Ring", "FirstKO", "Easy", "Lights Out", "Win a fight by knockout.", "KoWins", 1, { scrap(1500) })
add("Ring", "Losses10", "Easy", "Professional Punching Bag", "Lose 10 fights. It builds character.", "Losses", 10, { scrap(2500), title("PunchingBag") })
add("Ring", "KO50", "Medium", "Mr. Fist of Fury", "Win 50 fights by knockout.", "KoWins", 50, { credits(150), scrap(5000), title("FistOfFury") })
add("Ring", "Fast5", "Medium", "Blink and You Missed It", "Win 5 fights in under 15 seconds.", "FastWins", 5, { credits(120), title("BlinkOfDoom") })
add("Ring", "Close5", "Medium", "Held Together by Tape", "Win 5 fights with less than 10% health left.", "CloseWins", 5, { credits(140), part("Rare"), title("DuctTape") })
add("Ring", "Dodge250", "Medium", "Can't Touch This Chassis", "Dodge 250 punches.", "Dodges", 250, { credits(130), title("Untouchable") })
add("Ring", "Perfect10", "Hard", "Not a Scratch", "Win 10 fights with more than 90% health left.", "PerfectWins", 10, { cores(6), credits(200), title("FactoryFresh") })
add("Ring", "Crit500", "Hard", "Calculated Violence", "Land 500 critical hits.", "Crits", 500, { cores(6), credits(200), title("Calculator") })
add("Ring", "Boss25", "Hard", "Middle Management", "Beat 25 bosses.", "BossWins", 25, { cores(8), part("Epic"), title("BossOfBosses") })
add("Ring", "Streak10", "Extreme", "Somebody Stop Them", "Win 10 casual fights in a row.", "BestStreak", 10, { cores(15), part("Legendary"), title("Unstoppable") })
add("Ring", "KO1000", "Legendary", "The Thousand Bells", "Win 1,000 fights by knockout.", "KoWins", 1000, { cores(50), part("Divine"), title("ThousandBells"), cosmetic("KO_Confetti") })

---------------------------------------------------------------- Nuts and Bolts
add("Workshop", "Crit25", "Easy", "Sparks Everywhere", "Weld 25 critical hits.", "CritWelds", 25, { scrap(1200) })
add("Workshop", "Salvage10k", "Easy", "One Robot's Trash", "Earn 10,000 Scrap by salvaging parts.", "ScrapSalvaged", 10000, { scrap(2500), credits(25) })
add("Workshop", "Worn1", "Easy", "Certified Rust Bucket", "Find a part in 10% condition or worse.", "RustyFinds", 1, { scrap(2000), title("RustBucket") })
add("Workshop", "Weld5000", "Medium", "Weld Wizard", "Weld 5,000 times.", "Clicks", 5000, { credits(120), scrap(6000), title("WeldWizard") })
add("Workshop", "Pristine10", "Medium", "Still Has the Sticker On", "Find 10 parts in 95% condition or better.", "PristineFinds", 10, { credits(140), part("Rare") })
add("Workshop", "Sell2000", "Medium", "Salesbot of the Month", "Earn 2,000 Credits by selling parts.", "CreditsFromSales", 2000, { credits(150), title("Salesbot") })
add("Workshop", "Open500", "Hard", "Just One More", "Open 500 machines.", "MachinesOpened", 500, { cores(8), credits(200), title("JustOneMore") })
add("Workshop", "Styles6", "Hard", "Black Belt in Everything", "Learn 6 rolled fighting styles.", "StylesOwned", 6, { cores(8), credits(150), title("BlackBelt") })
add("Workshop", "Weird40", "Extreme", "Mad Mechanic", "Find 40 different mutated parts.", "MutationFinds", 40, { cores(16), part("Legendary"), title("MadMechanic") })
add("Workshop", "Finds120", "Legendary", "Keeper of Every Bolt", "Discover 120 collection entries.", "Finds", 120, { cores(45), part("Divine"), title("BoltKeeper"), cosmetic("Emote_Bow") })

---------------------------------------------------------------- Born to Show Off
add("Showoff", "Emote1", "Easy", "Warming Up the Hips", "Use an emote.", "EmotesUsed", 1, { scrap(1000), credits(20) })
add("Showoff", "Crate1", "Easy", "Theatre Kid", "Open a cosmetic crate.", "CosmeticCrates", 1, { scrap(1500), credits(30) })
add("Showoff", "Emotes6", "Medium", "Sir Dabs-a-Lot", "Use 6 different emotes.", "DifferentEmotes", 6, { credits(120), title("SirDabsALot") })
add("Showoff", "Party10", "Medium", "It's a Whole Thing Now", "Dance near another dancing player 10 times.", "DanceParties", 10, { credits(130), scrap(4000), title("PartyStarter") })
add("Showoff", "Titles10", "Hard", "Business Card Problem", "Own 10 titles.", "TitlesOwned", 10, { cores(7), credits(150), title("ManyNames") })
add("Showoff", "Cosmetics15", "Hard", "Main Character", "Own 15 cosmetics from crates and achievements.", "CosmeticsOwned", 15, { cores(8), credits(200), title("MainCharacter") })
add("Showoff", "Emotes500", "Extreme", "Supreme Dance Commander", "Use 500 emotes.", "EmotesUsed", 500, { cores(15), part("Legendary"), title("DanceCommander"), cosmetic("Emote_Shadowbox") })
add("Showoff", "Cosmetics22", "Legendary", "The Whole Show", "Own 22 cosmetics from crates and achievements.", "CosmeticsOwned", 22, { cores(40), part("Divine"), title("WholeShow"), cosmetic("Win_Encore") })

---------------------------------------------------------------- Strange but True
add("Oddball", "Shops9", "Easy", "Professional Tourist", "Visit all nine shops around the plaza.", "ShopsVisited", 9, { scrap(2000), credits(30), title("Tourist") })
add("Oddball", "Watch5", "Easy", "Best Seat in the House", "Watch 5 of other players' fights to the end.", "FightsWatched", 5, { scrap(1500), credits(25) })
add("Oddball", "Friends3", "Easy", "Bring a Bigger Couch", "Have 3 friends in your server at once.", "BestFriends", 3, { scrap(2500), credits(40) })
add("Oddball", "Walk5km", "Medium", "Leg Day", "Walk 15,000 studs.", "StudsWalked", 15000, { credits(110), title("LegDay") })
add("Oddball", "Weather5", "Medium", "Storm Chaser", "Win fights in 5 different kinds of weather.", "WeatherWins", 5, { credits(140), title("StormChaser") })
add("Oddball", "Gifts7", "Medium", "Hugs the Tree", "Open 7 daily gifts.", "GiftsOpened", 7, { credits(150), scrap(4000) })
add("Oddball", "Draw1", "Medium", "Agree to Disagree", "Have a fight end in a draw.", "Draws", 1, { credits(100), title("Diplomat") }, true)
add("Oddball", "Whiff100", "Hard", "Swinging at Ghosts", "Miss or be dodged 1,000 times.", "Whiffs", 1000, { cores(6), credits(150), title("GhostBoxer") }, true)
add("Oddball", "Play25h", "Extreme", "Mayor of Ironclash", "Spend 25 hours in the game.", "MinutesPlayed", 1500, { cores(18), part("Legendary"), title("Mayor") })
add("Oddball", "Book35", "Legendary", "Read the Whole Book", "Claim 35 achievements.", "AchievementsClaimed", 35, { cores(75), part("Divine"), title("LivingLegend") })

Achievements.List = list

return Achievements