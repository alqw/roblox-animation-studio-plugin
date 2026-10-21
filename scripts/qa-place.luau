local fs = require('@lune/fs')
local roblox = require('@lune/roblox')
if not fs.isDir('.diagnostics') then
	fs.writeDir('.diagnostics')
end
local place = roblox.Instance.new('DataModel')
for _, name in
	{ 'Workspace', 'ReplicatedStorage', 'ServerScriptService', 'StarterGui', 'StarterPlayer', 'Lighting' }
do
	local service = roblox.Instance.new(name)
	service.Name = name
	service.Parent = place
end
local floor = roblox.Instance.new('Part')
floor.Name = 'QA Floor'
floor.Size = roblox.Vector3.new(100, 1, 100)
floor.Anchored = true
floor.CFrame = roblox.CFrame.new(0, -0.5, 0)
floor.Color = roblox.Color3.fromRGB(52, 59, 72)
floor.Parent = place.Workspace
fs.writeFile('.diagnostics/AnimationStudioQA.rbxl', roblox.serializePlace(place))
print('Created isolated .diagnostics/AnimationStudioQA.rbxl')
