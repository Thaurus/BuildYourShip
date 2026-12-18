-- Every gameplay action for keyboard, gamepad and touch in one place.
-- ContextActionService gives each action its keys, a gamepad button and,
-- on phones and tablets, an on-screen button. Touch buttons only appear when
-- the action makes sense (e.g. "Fire" only at sea, "Drop" only when carrying).

local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")

local UIKit = require(script.Parent.Parent.UI.UIKit)

local InputController = {}

-- name -> { keys/buttons, touch title, touch position (or nil for no touch button) }
local ACTIONS = {
	Broadside = { { Enum.KeyCode.F, Enum.KeyCode.ButtonR2 }, "Fire", UDim2.new(1, -170, 1, -170) },
	DropCrate = { { Enum.KeyCode.G, Enum.KeyCode.ButtonB }, "Drop", UDim2.new(1, -230, 1, -110) },
	Board = { { Enum.KeyCode.H, Enum.KeyCode.DPadUp }, nil, nil },
	Drydock = { { Enum.KeyCode.B, Enum.KeyCode.DPadRight }, nil, nil },
	Items = { { Enum.KeyCode.I, Enum.KeyCode.DPadLeft }, nil, nil },
	Crew = { { Enum.KeyCode.C, Enum.KeyCode.DPadDown }, nil, nil },
	CloseMenus = { { Enum.KeyCode.Escape }, nil, nil },
}

function InputController.Init(ctx)
	local camera = workspace.CurrentCamera
	local lastFire = 0

	local handlers = {
		Broadside = function()
			if os.clock() - lastFire < 0.5 then
				return
			end
			lastFire = os.clock()
			ctx.Invoke("FireBroadside", camera.CFrame.LookVector)
		end,
		DropCrate = function()
			ctx.Invoke("DropCrate")
		end,
		Board = function()
			ctx.Invoke("BoardShip")
		end,
		Drydock = function()
			ctx.Invoke("ToggleBuild")
		end,
		Items = function()
			ctx.Panels.Inventory.Toggle()
		end,
		Crew = function()
			ctx.Panels.Crew.Toggle()
		end,
		CloseMenus = function()
			UIKit.CloseAll()
		end,
	}

	local bound: { [string]: boolean } = {}

	local function bind(name: string)
		if bound[name] then
			return
		end
		bound[name] = true
		local spec = ACTIONS[name]
		local withTouch = spec[2] ~= nil
		ContextActionService:BindAction(name, function(_, state)
			if state ~= Enum.UserInputState.Begin or UserInputService:GetFocusedTextBox() then
				return Enum.ContextActionResult.Pass
			end
			handlers[name]()
			return Enum.ContextActionResult.Sink
		end, withTouch, table.unpack(spec[1]))
		if withTouch then
			ContextActionService:SetTitle(name, spec[2])
			ContextActionService:SetPosition(name, spec[3])
		end
	end

	local function unbind(name: string)
		if bound[name] then
			bound[name] = nil
			ContextActionService:UnbindAction(name)
		end
	end

	-- Always-available actions
	for _, name in { "Board", "Drydock", "Items", "Crew", "CloseMenus" } do
		bind(name)
	end

	-- Context actions follow the game state
	ctx.State.Observe(function(data)
		local ship = data.Ship
		local atSea = ship ~= nil and not data.Building and not ship.Sinking and (ship.Stats and ship.Stats.Cannons or 0) > 0
		if atSea then
			bind("Broadside")
		else
			unbind("Broadside")
		end
		if data.Carrying then
			bind("DropCrate")
		else
			unbind("DropCrate")
		end
	end)
end

return InputController
