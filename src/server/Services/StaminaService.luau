-- Stamina: harvesting costs it, sprinting drains it, and it regenerates after
-- a short pause (three times faster near a village well). Max stamina grows
-- with village levels. Values are replicated as player attributes
-- ("Stamina", "MaxStamina") so the client can draw the bar every frame.
-- Sprinting is done by the client (WalkSpeed is client-controlled); it reports
-- when it sprints so the server can drain stamina.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Items = require(Shared.Items)
local Remotes = require(Shared.Remotes)
local Villages = require(Shared.Villages)

local StaminaService = {}
local S

local state: { [Player]: { Value: number, Max: number, LastSpend: number, Sprinting: boolean } } = {}

local REST_RADIUS = 30

function StaminaService.Init(services)
	S = services
end

local function get(player: Player)
	local entry = state[player]
	if not entry then
		entry = { Value = Config.STAMINA_MAX, Max = Config.STAMINA_MAX, LastSpend = 0, Sprinting = false }
		state[player] = entry
	end
	return entry
end

local function publish(player: Player, entry)
	player:SetAttribute("Stamina", math.floor(entry.Value + 0.5))
	player:SetAttribute("MaxStamina", entry.Max)
end

-- Recompute max stamina from village levels
function StaminaService.Refresh(player: Player)
	local entry = get(player)
	entry.Max = Config.STAMINA_MAX + Villages.StaminaBonus(S.VillageService.XPTable(player))
	entry.Value = math.min(entry.Value, entry.Max)
	publish(player, entry)
end

function StaminaService.Get(player: Player): number
	return get(player).Value
end

-- Returns false (and changes nothing) if the player is too tired
function StaminaService.Spend(player: Player, amount: number): boolean
	local entry = get(player)
	if entry.Value < amount then
		return false
	end
	entry.Value -= amount
	entry.LastSpend = os.clock()
	publish(player, entry)
	return true
end

function StaminaService.Restore(player: Player, amount: number)
	local entry = get(player)
	entry.Value = math.min(entry.Max, entry.Value + amount)
	publish(player, entry)
end

local function nearWell(position: Vector3): boolean
	for _, well in CollectionService:GetTagged("VillageWell") do
		if well:IsA("Model") and (well:GetPivot().Position - position).Magnitude < REST_RADIUS then
			return true
		end
	end
	return false
end

-- Using consumables from the backpack (Hearty Stew)
local function useItem(player: Player, id: any)
	local def = type(id) == "string" and Items.Get(id)
	if not def or not def.Consumable then
		return { ok = false, msg = "You can't use that." }
	end
	local entry = get(player)
	if entry.Value >= entry.Max then
		return { ok = false, msg = "You're already full of energy!" }
	end
	if not S.InventoryService.Remove(player, id, 1) then
		return { ok = false, msg = `You have no {def.Name}.` }
	end
	StaminaService.Restore(player, def.Consumable)
	return { ok = true, msg = `{def.Icon} Yum! +{def.Consumable} stamina` }
end

function StaminaService.Start()
	Remotes.Function("UseItem").OnServerInvoke = useItem
	Remotes.Event("SprintState").OnServerEvent:Connect(function(player, sprinting)
		get(player).Sprinting = sprinting == true
	end)

	Players.PlayerRemoving:Connect(function(player)
		state[player] = nil
	end)

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < 0.2 then
			return
		end
		local step = accumulator
		accumulator = 0
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local entry = get(player)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local before = entry.Value
			if root and humanoid then
				local sprinting = entry.Sprinting and not humanoid.SeatPart and humanoid.Health > 0
				if sprinting then
					entry.Value = math.max(0, entry.Value - Config.STAMINA_SPRINT_DRAIN * step)
					entry.LastSpend = now
				elseif now - entry.LastSpend > Config.STAMINA_REGEN_DELAY then
					local rate = Config.STAMINA_REGEN * (if nearWell(root.Position) then Config.STAMINA_REST_MULTIPLIER else 1)
					entry.Value = math.min(entry.Max, entry.Value + rate * step)
				end
			end
			if math.floor(entry.Value) ~= math.floor(before) or player:GetAttribute("MaxStamina") ~= entry.Max then
				publish(player, entry)
			end
		end
	end)
end

return StaminaService
