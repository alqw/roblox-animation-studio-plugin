-- Script in ServerScriptService: shared doors, lights, platforms and other world objects.
-- Install the Wally package before running this example. Set relevant tracks to Server (or Both).
-- Replace the exact clip name; use Anchored parts for transforms driven by the clip.
local RS = game:GetService('ReplicatedStorage')
local Runtime = require(RS:WaitForChild('Packages'):WaitForChild('AnimationStudio'))
local player = Runtime.new(RS:WaitForChild('AnimationStudioLibrary'), nil, { Context = 'Server' })
player.Error:Connect(warn)
script.Destroying:Connect(function()
	player:Destroy()
end)

player:Play('My Animation')
-- To play on demand instead, move Play into your ProximityPrompt.Triggered or other server handler.
-- Use Cutscene.server/client for a shared clip containing both world objects and client cameras/UI.
