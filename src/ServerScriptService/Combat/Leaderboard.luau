--!strict
-- Leaderboard
-- Owner: Person 2 (Combat). Server-only.
--
-- The ranked leaderboard: top players by rating across every server. Ratings are written to an
-- OrderedDataStore when they change (batched: Refresh writes everything pending at once), and the top
-- list is read back and cached every RefreshSeconds, so asking for it never touches DataStores.
-- Studio test players (UserId <= 0) are never written.
--
-- Parts tagged "RankedLeaderboard" (CollectionService) get a board showing the top entries; Person 3
-- places and styles the part, combat fills it in.
--
-- Dependencies (Leaderboard.new(deps)), all optional:
--   Store     { Set(userId, rating), Top(count) -> { { UserId, Rating } } }. May yield and error.
--             Default: OrderedDataStore "CombatRanked_v1". false = none.
--   GetNames  (userIds) -> { [userId] = displayName }. May yield. Default: UserService.
--   Now       clock (tests)

local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserService = game:GetService("UserService")

local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local Rating = require(script.Parent.Rating)

local L = CombatConfig.Leaderboard

local Leaderboard = {}
Leaderboard.__index = Leaderboard
Leaderboard.Tag = "RankedLeaderboard"

function Leaderboard.OrderedStore(name: string?): any
	local store = DataStoreService:GetOrderedDataStore(name or "CombatRanked_v1")
	return {
		Set = function(userId: number, rating: number)
			store:SetAsync(tostring(userId), rating)
		end,
		Top = function(count: number): { any }
			local page = store:GetSortedAsync(false, count):GetCurrentPage()
			local list = {}
			for _, item in page do
				local userId = tonumber(item.key)
				if userId then
					table.insert(list, { UserId = userId, Rating = item.value })
				end
			end
			return list
		end,
	}
end

local function defaultNames(userIds: { number }): { [number]: string }
	local names = {}
	local ok, infos = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync(userIds)
	end)
	if ok and type(infos) == "table" then
		for _, info in infos do
			names[info.Id] = info.DisplayName
		end
	end
	return names
end

function Leaderboard.new(deps: any?)
	deps = deps or {}
	local self = setmetatable({}, Leaderboard)
	if deps.Store == nil then
		local ok, store = pcall(Leaderboard.OrderedStore)
		self._store = if ok then store else nil
	else
		self._store = deps.Store or nil
	end
	self._getNames = deps.GetNames or defaultNames
	self._now = deps.Now or os.clock
	self._pending = {} :: { [number]: number } -- UserId -> rating not yet written
	self._names = {} :: { [number]: string }
	self._entries = {} :: { any }
	self._updatedAt = nil :: number?
	self._refreshing = false
	return self
end

-- A player's ranked rating changed (or they joined with one). Written on the next Refresh. Never yields.
function Leaderboard:Submit(userId: number, rating: number, displayName: string?)
	if type(userId) ~= "number" or userId <= 0 or type(rating) ~= "number" then
		return
	end
	self._pending[userId] = math.floor(rating + 0.5)
	if displayName then
		self._names[userId] = displayName
	end
end

-- The cached top list: { Entries = { { Rank, UserId, Name, Rating, Division } }, UpdatedAt }. Never yields.
function Leaderboard:Get(): any
	return { Entries = self._entries, UpdatedAt = self._updatedAt }
end

-- Writes pending ratings, reads the top list and looks up names. Yields; call from a loop.
function Leaderboard:Refresh()
	if self._refreshing then
		return
	end
	self._refreshing = true
	local store = self._store
	local top: { any }? = nil
	if store then
		local pending = self._pending
		self._pending = {}
		for userId, rating in pending do
			local ok, err = pcall(store.Set, userId, rating)
			if not ok then
				-- Keep it for next time unless a newer rating arrived meanwhile.
				if self._pending[userId] == nil then
					self._pending[userId] = rating
				end
				warn("[Leaderboard] save failed: " .. tostring(err))
			end
		end
		local ok, result = pcall(store.Top, L.Size)
		if ok and type(result) == "table" then
			top = result
		else
			warn("[Leaderboard] read failed: " .. tostring(result))
		end
	end
	if top then
		local missing = {}
		for _, item in top do
			if self._names[item.UserId] == nil then
				table.insert(missing, item.UserId)
			end
		end
		if #missing > 0 then
			local ok, names = pcall(self._getNames, missing)
			if ok and type(names) == "table" then
				for userId, name in names do
					self._names[userId] = name
				end
			end
		end
		local entries = {}
		for i, item in top do
			if type(item.Rating) == "number" then
				table.insert(entries, {
					Rank = i,
					UserId = item.UserId,
					Name = self._names[item.UserId] or "Player",
					Rating = item.Rating,
					Division = Rating.Division(item.Rating),
				})
			end
		end
		self._entries = entries
		self._updatedAt = self._now()
	end
	self._refreshing = false
	self:RenderBoards()
end

---------------------------------------------------------------- World boards

-- Fills one tagged part with the top entries. Idempotent: rebuilds its own SurfaceGui each time.
function Leaderboard.RenderBoard(part: Instance, entries: { any })
	if not part:IsA("BasePart") then
		return
	end
	local gui = part:FindFirstChild("RankedLeaderboardGui") :: SurfaceGui?
	if gui == nil then
		local g = Instance.new("SurfaceGui")
		g.Name = "RankedLeaderboardGui"
		local faceName = part:GetAttribute("LeaderboardFace")
		local okFace, face = pcall(function()
			return (Enum.NormalId :: any)[faceName or "Front"]
		end)
		g.Face = if okFace and face then face else Enum.NormalId.Front
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 40
		g.LightInfluence = 0
		g.Parent = part
		gui = g
	end
	local surface = gui :: SurfaceGui
	surface:ClearAllChildren()
	local list = Instance.new("Frame")
	list.Size = UDim2.fromScale(1, 1)
	list.BackgroundColor3 = Color3.fromRGB(14, 14, 20)
	list.BackgroundTransparency = 0.1
	list.Parent = surface
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local rows = L.BoardRows
	local function row(order: number, text: string, color: Color3, font: Enum.Font)
		local label = Instance.new("TextLabel")
		label.LayoutOrder = order
		label.Size = UDim2.fromScale(1, 1 / (rows + 1))
		label.BackgroundTransparency = 1
		label.TextScaled = true
		label.Font = font
		label.TextColor3 = color
		label.Text = text
		label.Parent = list
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0.04, 0)
		pad.PaddingRight = UDim.new(0.04, 0)
		pad.PaddingTop = UDim.new(0.15, 0)
		pad.PaddingBottom = UDim.new(0.15, 0)
		pad.Parent = label
	end
	row(0, "RANKED TOP " .. rows, Color3.fromRGB(255, 205, 60), Enum.Font.GothamBlack)
	for i = 1, rows do
		local e = entries[i]
		if e then
			local color = if i == 1 then Color3.fromRGB(255, 215, 70) elseif i <= 3 then Color3.fromRGB(220, 225, 235) else Color3.fromRGB(190, 190, 200)
			row(i, string.format("%d. %s  ·  %d  ·  %s", e.Rank, e.Name, e.Rating, e.Division), color, Enum.Font.GothamBold)
		elseif i == 1 then
			row(i, "No ranked games yet", Color3.fromRGB(160, 160, 170), Enum.Font.GothamMedium)
		end
	end
end

function Leaderboard:RenderBoards()
	for _, part in CollectionService:GetTagged(Leaderboard.Tag) do
		local ok, err = pcall(Leaderboard.RenderBoard, part, self._entries)
		if not ok then
			warn("[Leaderboard] board failed: " .. tostring(err))
		end
	end
end

return Leaderboard
