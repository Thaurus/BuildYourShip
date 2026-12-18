-- Village Elder: reputation level, the current bulk order and barter trades.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Goods = require(Shared.Goods)
local Items = require(Shared.Items)
local Remotes = require(Shared.Remotes)
local Villages = require(Shared.Villages)

local UIKit = require(script.Parent.UIKit)
local C = UIKit.Colors

local VillagePanel = {}

local function itemList(list: { [string]: number }, inventory): string
	local parts = {}
	for _, id in Items.Order do
		local n = list[id]
		if n then
			local colour = if inventory == nil or (inventory[id] or 0) >= n then "#3F7A3A" else "#A43A30"
			table.insert(parts, `<font color="{colour}">{n} {Items.Get(id).Icon}</font>`)
		end
	end
	return table.concat(parts, "  ")
end

function VillagePanel.Init(ctx)
	local panel = UIKit.Panel(ctx.Screen, "Village", UDim2.fromOffset(700, 580), C.Purple)
	local currentIsland: string? = nil
	local busy = false

	local header = UIKit.Card({ Color = C.White, Size = UDim2.new(1, 0, 0, 74), Parent = panel.Content })
	local title = UIKit.Label({ Text = "", RichText = true, TextSize = 19, Size = UDim2.new(1, -24, 0, 24), Position = UDim2.fromOffset(12, 6), Parent = header })
	local info = UIKit.Label({ Text = "", RichText = true, TextSize = 14, Size = UDim2.new(1, -24, 0, 18), Position = UDim2.fromOffset(12, 30), Parent = header })
	local barBack = UIKit.Card({ Color = C.PaperDark, Size = UDim2.new(1, -24, 0, 12), Position = UDim2.fromOffset(12, 54), Radius = 6, Stroke = 2, Parent = header })
	local barFill = Instance.new("Frame")
	barFill.BackgroundColor3 = C.Purple
	barFill.BorderSizePixel = 0
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.Parent = barBack
	UIKit.Corner(barFill, 6)

	local order = UIKit.Card({ Color = Color3.fromRGB(250, 238, 206), Size = UDim2.new(1, 0, 0, 58), Position = UDim2.fromOffset(0, 82), Parent = panel.Content })
	local orderLabel = UIKit.Label({ Text = "", RichText = true, TextSize = 15, Size = UDim2.new(1, -24, 1, -8), Position = UDim2.fromOffset(12, 4), Parent = order })

	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(0, 148)
	holder.Size = UDim2.new(1, 0, 1, -148)
	holder.Parent = panel.Content
	local list = UIKit.ScrollList(holder)

	local refresh

	local function render(snap)
		local data = ctx.State.Data
		local inventory = data and data.Inventory or {}
		UIKit.Clear(list)
		panel.Banner.Title.Text = string.upper(snap.Name)
		panel.Banner.Size = UDim2.fromOffset(math.max(220, #snap.Name * 22 + 60), 54)
		title.Text = `<b>Village level {snap.Level}</b> / {Villages.MAX_LEVEL}    crate prices <b>+{math.floor((snap.SellBonus - 1) * 100 + 0.5)}%</b>`
		if snap.NextXP then
			local base = Villages.LEVELS[snap.Level]
			info.Text = `Reputation {snap.XP} / {snap.NextXP} XP · sell crates here, trade below and fill bulk orders`
			barFill.Size = UDim2.fromScale(math.clamp((snap.XP - base) / (snap.NextXP - base), 0, 1), 1)
		else
			info.Text = `Reputation {snap.XP} XP · this village loves you!`
			barFill.Size = UDim2.fromScale(1, 1)
		end

		local o = snap.Order
		if o then
			local good = Goods.Get(o.Good)
			orderLabel.Text = `📜 <b>Bulk order:</b> sell <b>{o.Count} {good.Icon} {good.Name}</b> crates here in a single visit ({o.Progress}/{o.Count})`
				.. `\nReward: <b>{o.Gold}g</b> and <b>{o.XP} XP</b>. Bigger villages want bigger orders, so build a bigger hold!`
		else
			orderLabel.Text = "No order right now."
		end

		for index, trade in snap.Trades do
			local locked = snap.Level < trade.Level
			local card = UIKit.Card({
				Color = if locked then C.PaperDark else C.White,
				Size = UDim2.new(1, 0, 0, 62),
				LayoutOrder = index,
				Parent = list,
			})
			local give = itemList(trade.Give, inventory)
			if trade.Gold then
				local colour = if (data and data.Gold or 0) >= trade.Gold then "#3F7A3A" else "#A43A30"
				give ..= `  <font color="{colour}">{trade.Gold}g</font>`
			end
			UIKit.Label({
				Text = `{give}   →   <b>{itemList(trade.Get, nil)}</b>`,
				RichText = true,
				TextSize = 18,
				Size = UDim2.new(1, -170, 0, 26),
				Position = UDim2.fromOffset(12, 6),
				Parent = card,
			})
			local names = {}
			for id, n in trade.Get do
				table.insert(names, `{n}x {Items.Get(id).Name}`)
			end
			UIKit.Label({
				Text = if locked then `🔒 Village level {trade.Level}` else `{table.concat(names, ", ")} · +{trade.XP} XP`,
				TextSize = 13,
				TextColor3 = Color3.fromRGB(110, 100, 90),
				Size = UDim2.new(1, -170, 0, 18),
				Position = UDim2.fromOffset(12, 36),
				Parent = card,
			})
			local can = not locked and (data and data.Gold or 0) >= (trade.Gold or 0)
			for id, n in trade.Give do
				if (inventory[id] or 0) < n then
					can = false
				end
			end
			local button = UIKit.Button({
				Text = "Trade",
				Color = C.Green,
				TextSize = 16,
				Size = UDim2.fromOffset(140, 40),
				Position = UDim2.new(1, -150, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
				Parent = card,
				OnClick = function()
					if busy or not currentIsland then
						return
					end
					busy = true
					local result = ctx.Invoke("VillageTrade", currentIsland, index)
					if result and result.ok then
						ctx.Sounds.Pop()
					end
					busy = false
					refresh()
				end,
			})
			UIKit.SetEnabled(button, can)
		end
	end

	refresh = function()
		if not currentIsland or not panel.IsOpen() then
			return
		end
		local ok, snap = pcall(function()
			return Remotes.Function("GetVillage"):InvokeServer(currentIsland)
		end)
		if ok and snap then
			render(snap)
		end
	end

	Remotes.Event("OpenVillage").OnClientEvent:Connect(function(islandId)
		currentIsland = islandId
		panel.Open()
		refresh()
	end)
	ctx.State.Changed:Connect(function()
		if panel.IsOpen() and not busy then
			refresh()
		end
	end)

	-- Close when walking away from the Elder
	task.spawn(function()
		while true do
			task.wait(0.5)
			if panel.IsOpen() and currentIsland then
				local character = Players.LocalPlayer.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local near = false
				for _, npc in CollectionService:GetTagged("VillageElder") do
					if npc:GetAttribute("IslandId") == currentIsland and root and npc:IsA("Model") and (npc:GetPivot().Position - root.Position).Magnitude < 45 then
						near = true
					end
				end
				if not near then
					panel.Close()
				end
			end
		end
	end)
	return panel
end

return VillagePanel
