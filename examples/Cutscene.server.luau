-- Place in ServerScriptService. Install Runtime and create the demo in the plugin.
local RS = game:GetService('ReplicatedStorage')
local Players = game:GetService('Players')
local Runtime = require(RS:WaitForChild('Packages'):WaitForChild('AnimationStudio'))
local library = RS:WaitForChild('AnimationStudioLibrary')
local remote = RS:FindFirstChild('AnimationStudioPlay') or Instance.new('RemoteEvent')
remote.Name = 'AnimationStudioPlay'
remote.Parent = RS
local worldPlayer = Runtime.new(library, nil, { Context = 'Server' })
worldPlayer.MarkerReached:Connect(function(name, payload)
	print('World marker', name, payload)
end)
-- Invoke this from authoritative game logic; do not accept arbitrary client playback requests.
local function playCutscene(audience)
	local start = workspace:GetServerTimeNow() + 0.5
	worldPlayer:Play('Demo Cutscene', { StartServerTime = start })
	for _, player in audience do
		remote:FireClient(player, 'Demo Cutscene', start)
	end
end
-- Demo trigger: starts once after the first player joins.
local started = false
local function firstPlayer()
	if started then
		return
	end
	started = true
	task.delay(3, function()
		playCutscene(Players:GetPlayers())
	end)
end
Players.PlayerAdded:Connect(firstPlayer)
if #Players:GetPlayers() > 0 then
	firstPlayer()
end
