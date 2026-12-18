-- Animates oars on every ship: a rowing stroke whose pace follows the ship's
-- speed. Motor6D.Transform is local to each client, so this is purely visual.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local OarController = {}

local SWEEP = math.rad(28) -- forward/back swing
local LIFT = math.rad(10) -- blade lifts out of the water on the return

function OarController.Init()
	local joints: { [Motor6D]: { Ship: Model, Phase: number } } = {}

	local function track(ship: Instance)
		if not ship:IsA("Model") then
			return
		end
		local function add(d: Instance)
			if d:IsA("Motor6D") and d.Name == "OarJoint" then
				joints[d] = { Ship = ship, Phase = 0 }
				d.Destroying:Connect(function()
					joints[d] = nil
				end)
			end
		end
		for _, d in ship:GetDescendants() do
			add(d)
		end
		ship.DescendantAdded:Connect(add)
	end

	for _, ship in CollectionService:GetTagged("Ship") do
		track(ship)
	end
	CollectionService:GetInstanceAddedSignal("Ship"):Connect(track)

	local speeds: { [Model]: number } = {}
	RunService.RenderStepped:Connect(function(dt)
		table.clear(speeds)
		for joint, info in joints do
			local speed = speeds[info.Ship]
			if not speed then
				local root = info.Ship.PrimaryPart
				local v = if root then root.AssemblyLinearVelocity else Vector3.zero
				speed = Vector3.new(v.X, 0, v.Z).Magnitude
				speeds[info.Ship] = speed
			end
			if speed > 1 then
				-- Strokes per second grow with speed, capped so it stays readable
				info.Phase += dt * math.clamp(speed / 6, 0.6, 1.6) * math.pi * 2
			else
				-- Settle back to the resting position
				info.Phase += (math.round(info.Phase / (math.pi * 2)) * math.pi * 2 - info.Phase) * math.min(1, dt * 3)
			end
			joint.Transform = CFrame.Angles(0, math.sin(info.Phase) * SWEEP, 0) * CFrame.Angles(math.max(0, math.cos(info.Phase)) * LIFT, 0, 0)
		end
	end)
end

return OarController
