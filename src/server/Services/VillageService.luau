-- Village reputation per player: XP and levels, Elder barter trades and bulk
-- orders. Rules and numbers live in Shared/Villages.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Goods = require(Shared.Goods)
local Islands = require(Shared.Islands)
local Items = require(Shared.Items)
local Remotes = require(Shared.Remotes)
local Villages = require(Shared.Villages)

local VillageService = {}
local S

local rng = Random.new()

function VillageService.Init(services)
	S = services
end

local function record(player: Player, islandId: string)
	local profile = S.DataService.Get(player)
	if not profile then
		return nil
	end
	local village = profile.Villages[islandId]
	if not village then
		village = { XP = 0 }
		profile.Villages[islandId] = village
	end
	return village
end

function VillageService.Level(player: Player, islandId: string): number
	local village = record(player, islandId)
	return if village then Villages.LevelFor(village.XP) else 1
end

-- XP per island, for the stamina bonus and the HUD
function VillageService.XPTable(player: Player): { [string]: number }
	local profile = S.DataService.Get(player)
	local out = {}
	for id, village in if profile then profile.Villages else {} do
		out[id] = village.XP
	end
	return out
end

local function newOrder(islandId: string, level: number)
	local wanted = {}
	for _, goodId in Goods.Order do
		if Islands.Get(islandId).Market.Buys[goodId] then
			table.insert(wanted, goodId)
		end
	end
	local goodId = wanted[rng:NextInteger(1, #wanted)]
	local count = Villages.OrderSize(level)
	return {
		Good = goodId,
		Count = count,
		Progress = 0,
		Gold = math.floor(Goods.Get(goodId).Price * count * Villages.ORDER_GOLD_FACTOR),
		XP = count * Villages.ORDER_XP_PER_CRATE,
	}
end

local function ensureOrder(player: Player, islandId: string)
	local village = record(player, islandId)
	if village and not village.Order then
		village.Order = newOrder(islandId, Villages.LevelFor(village.XP))
	end
	return village and village.Order
end

function VillageService.AddXP(player: Player, islandId: string, amount: number)
	local village = record(player, islandId)
	if not village or amount <= 0 then
		return
	end
	local before = Villages.LevelFor(village.XP)
	village.XP += math.floor(amount)
	local after = Villages.LevelFor(village.XP)
	if after > before then
		local name = Islands.Get(islandId).Name
		S.StateService.Notify(player, `🏡 {name}'s village is now level {after}! New trades and bigger orders unlocked.`, "gain")
		S.QuestService.Fire(player, "VillageLevel", tostring(after))
		S.StaminaService.Refresh(player)
		-- A fresh, bigger order for the new level (unless one is half done)
		if village.Order and village.Order.Progress == 0 then
			village.Order = newOrder(islandId, after)
		end
	end
	S.StateService.Push(player)
end

-- Crate price multiplier for this player at this island
function VillageService.SellBonus(player: Player, islandId: string): number
	return 1 + (VillageService.Level(player, islandId) - 1) * Villages.SELL_BONUS_PER_LEVEL
end

-- Called by MarketService for every crate sold
function VillageService.OnCrateSold(player: Player, islandId: string, goodId: string, price: number)
	VillageService.AddXP(player, islandId, price / 5)

	local order = ensureOrder(player, islandId)
	if not order or order.Good ~= goodId then
		return
	end
	-- Orders count crates sold during one visit (one mooring) of the ship
	local ship = S.ShipService.ShipFor(player)
	local visit = ship and ship.VisitId or 0
	if order.Visit ~= visit then
		order.Visit = visit
		order.Progress = 0
	end
	order.Progress += 1
	local good = Goods.Get(goodId)
	if order.Progress >= order.Count then
		local village = record(player, islandId)
		S.InventoryService.AddGold(player, order.Gold)
		S.StateService.Notify(player, `📜 Bulk order filled: {order.Count} {good.Icon} {good.Name}! +{order.Gold}g, +{order.XP} XP`, "gain")
		village.Order = nil
		VillageService.AddXP(player, islandId, order.XP)
		ensureOrder(player, islandId)
	else
		S.StateService.Notify(player, `📜 Order: {order.Progress}/{order.Count} {good.Icon} this visit`, "info")
	end
	S.StateService.Push(player)
end

local function nearElder(player: Player, islandId: string): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	for _, npc in CollectionService:GetTagged("VillageElder") do
		if npc:GetAttribute("IslandId") == islandId and npc:IsA("Model") then
			return (npc:GetPivot().Position - root.Position).Magnitude <= Config.TRADER_RANGE
		end
	end
	return false
end

function VillageService.Snapshot(player: Player, islandId: any)
	local island = type(islandId) == "string" and Islands.Get(islandId)
	local village = island and record(player, islandId)
	if not island or not village then
		return nil
	end
	ensureOrder(player, islandId)
	local order = village.Order
	local ship = S.ShipService.ShipFor(player)
	local progress = if order and ship and order.Visit == ship.VisitId then order.Progress else 0
	return {
		IslandId = islandId,
		Name = island.Name,
		XP = village.XP,
		Level = Villages.LevelFor(village.XP),
		NextXP = Villages.NextLevelXP(village.XP),
		Order = order and {
			Good = order.Good,
			Count = order.Count,
			Progress = progress,
			Gold = order.Gold,
			XP = order.XP,
		},
		Trades = Villages.Trades[islandId] or {},
		SellBonus = VillageService.SellBonus(player, islandId),
	}
end

function VillageService.Trade(player: Player, islandId: any, index: any)
	local island = type(islandId) == "string" and Islands.Get(islandId)
	local trades = island and Villages.Trades[islandId]
	local trade = trades and type(index) == "number" and trades[index]
	if not trade then
		return { ok = false, msg = "Invalid trade." }
	end
	if not nearElder(player, islandId) then
		return { ok = false, msg = "Talk to the Village Elder first." }
	end
	if VillageService.Level(player, islandId) < trade.Level then
		return { ok = false, msg = `Reach village level {trade.Level} first.` }
	end
	if not S.InventoryService.HasRecipe(player, trade.Give, 1) then
		return { ok = false, msg = "You don't have the materials. Go gather!" }
	end
	if trade.Gold and S.InventoryService.Gold(player) < trade.Gold then
		return { ok = false, msg = `You need {trade.Gold} gold.` }
	end
	S.InventoryService.ConsumeRecipe(player, trade.Give, 1)
	if trade.Gold then
		S.InventoryService.SpendGold(player, trade.Gold)
	end
	local parts = {}
	for id, n in trade.Get do
		S.InventoryService.Add(player, id, n)
		S.QuestService.Fire(player, "VillageTrade", id, n)
		table.insert(parts, `{n} {Items.Get(id).Icon} {Items.Get(id).Name}`)
	end
	VillageService.AddXP(player, islandId, trade.XP)
	return { ok = true, msg = `Traded for {table.concat(parts, ", ")} (+{trade.XP} XP)` }
end

function VillageService.Start()
	Remotes.Function("GetVillage").OnServerInvoke = VillageService.Snapshot
	Remotes.Function("VillageTrade").OnServerInvoke = VillageService.Trade

	local openVillage = Remotes.Event("OpenVillage")
	local function hook(npc: Instance)
		local prompt = npc:FindFirstChildWhichIsA("ProximityPrompt", true)
		local islandId = npc:GetAttribute("IslandId")
		if prompt and islandId then
			prompt.Triggered:Connect(function(player)
				openVillage:FireClient(player, islandId)
			end)
		end
	end
	for _, npc in CollectionService:GetTagged("VillageElder") do
		hook(npc)
	end
	CollectionService:GetInstanceAddedSignal("VillageElder"):Connect(hook)
end

return VillageService
