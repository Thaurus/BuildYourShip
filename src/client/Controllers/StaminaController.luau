-- Stamina bar and sprinting. Hold Shift (or press the left stick) to sprint
-- while you have stamina and aren't carrying a crate. The server drains
-- stamina while we report sprinting; values come from player attributes.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local UIKit = require(script.Parent.Parent.UI.UIKit)
local C = UIKit.Colors

local StaminaController = {}

function StaminaController.Init(ctx)
	local player = Players.LocalPlayer
	local sprintEvent = Remotes.Event("SprintState")

	-- Bar under the gold counter
	local frame = UIKit.Card({
		Color = C.Paper,
		Size = UDim2.fromOffset(270, 34),
		Position = UDim2.fromOffset(16, 70),
		Radius = 10,
		Stroke = 3,
		Parent = ctx.Screen,
	})
	local label = UIKit.Label({ Text = "⚡", TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromOffset(30, 34), Parent = frame })
	label.Name = "Icon"
	local back = UIKit.Card({ Color = C.PaperDark, Size = UDim2.new(1, -110, 0, 14), Position = UDim2.fromOffset(32, 10), Radius = 7, Stroke = 2, Parent = frame })
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = C.Yellow
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = back
	UIKit.Corner(fill, 7)
	local value = UIKit.Label({ Text = "", TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(70, 34), Position = UDim2.new(1, -76, 0, 0), Parent = frame })

	local wantSprint = false
	local sprinting = false

	local function setSprinting(on: boolean)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			on = false
		end
		if on == sprinting then
			return
		end
		sprinting = on
		sprintEvent:FireServer(on)
		if humanoid and not (character and character:GetAttribute("Carrying")) then
			humanoid.WalkSpeed = if on then Config.SPRINT_WALKSPEED else 16
		end
	end

	ContextActionService:BindAction("Sprint", function(_, state)
		wantSprint = state == Enum.UserInputState.Begin
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)

	RunService.Heartbeat:Connect(function()
		local stamina = player:GetAttribute("Stamina") or Config.STAMINA_MAX
		local max = player:GetAttribute("MaxStamina") or Config.STAMINA_MAX
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local moving = humanoid ~= nil and humanoid.MoveDirection.Magnitude > 0.1
		local carrying = character ~= nil and character:GetAttribute("Carrying") ~= nil
		local seated = humanoid ~= nil and humanoid.SeatPart ~= nil
		setSprinting(wantSprint and moving and not carrying and not seated and stamina > 1)

		local frac = math.clamp(stamina / math.max(max, 1), 0, 1)
		fill.Size = UDim2.fromScale(frac, 1)
		fill.BackgroundColor3 = if frac > 0.4 then C.Yellow elseif frac > 0.15 then C.Orange else C.Red
		value.Text = `{math.floor(stamina)} / {max}`
	end)
end

return StaminaController
