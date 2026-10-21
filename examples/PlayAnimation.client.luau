-- LocalScript in StarterPlayer > StarterPlayerScripts.
-- Install the Wally package and save the place with your clip library.
-- Set camera/UI/personal tracks to Client (or Both) and replace the exact clip name below.
local RS = game:GetService('ReplicatedStorage')
local Runtime = require(RS:WaitForChild('Packages'):WaitForChild('AnimationStudio'))
local library = RS:WaitForChild('AnimationStudioLibrary')
local player = Runtime.new(library, nil, { Context = 'Client' })

player.Error:Connect(warn)
player.MarkerReached:Connect(function(name, payload)
	print('Animation marker:', name, payload)
end)
player.Finished:Connect(function(name)
	print('Animation finished:', name)
end)
script.Destroying:Connect(function()
	player:Destroy()
end)

player:Play('My Animation')
-- For a GUI button, move Play into: button.Activated:Connect(function() player:Play('My Animation') end)
-- player:Pause()
-- player:Seek(1.5) -- Seconds; does not fire event markers.
-- player:Resume()
-- player:SetSpeed(0.5)
-- player:Stop() -- Restores captured properties and the player's camera.
