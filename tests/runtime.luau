-- Production runtime/Targets, small service models and real Lune instances.
local fs, luau, r, serde =
	require('@lune/fs'), require('@lune/luau'), require('@lune/roblox'), require('@lune/serde')
local world, starter = r.Instance.new('Folder'), r.Instance.new('Folder')
local camera = r.Instance.new('Camera')
camera.Parent = world
camera.CFrame = r.CFrame.new(-10, 4, 0)
camera.FieldOfView = 60
local originalCamera = camera.CFrame
local services = {
	HttpService = {
		JSONDecode = function(_, value)
			return serde.decode('json', value)
		end,
	},
	RunService = {
		IsServer = function()
			return false
		end,
	},
	StarterGui = starter,
	Players = {},
}
local parent = setmetatable({}, {
	__index = function(_, name)
		return name
	end,
})
local cache = {}
local function load(name)
	if cache[name] then
		return cache[name]
	end
	local env = {
		script = name == 'init' and parent or { Parent = parent },
		require = load,
		workspace = { CurrentCamera = camera },
		game = {
			GetService = function(_, key)
				return assert(services[key], key)
			end,
		},
		Instance = r.Instance,
	}
	for _, key in { 'Vector2', 'Vector3', 'CFrame', 'Color3', 'UDim', 'UDim2', 'NumberRange', 'Enum' } do
		env[key] = r[key]
	end
	cache[name] = luau.load(
		fs.readFile('roblox/runtime/' .. name .. '.luau'),
		{ environment = env, debugName = name }
	)()
	return cache[name]
end
local Runtime, Schema, Evaluate = load('init'), load('Schema'), load('Evaluate')
local part, ui, shot = r.Instance.new('Part'), r.Instance.new('Frame'), r.Instance.new('Camera')
part.Transparency, part.Parent = 0.25, world
ui.Position, ui.Parent = r.UDim2.fromOffset(7, 8), world
local originalUI = ui.Position
shot.CFrame, shot.FieldOfView, shot.Parent = r.CFrame.new(10, 2, 0), 80, world
local clip = Schema.clip('My Animation', 'test')
clip.duration = 2
clip.tracks = {
	{
		id = 'door',
		name = 'Door',
		kind = 'Property',
		valueType = 'number',
		property = 'Transparency',
		binding = 'Door',
		context = 'Server',
		keys = {
			{ id = 'a', time = 0, value = { 0 }, interpolation = 'Bezier', outSlope = { 0 } },
			{ id = 'b', time = 2, value = { 1 }, inSlope = { 0 } },
		},
	},
	{
		id = 'ui',
		name = 'UI',
		kind = 'Property',
		valueType = 'UDim2',
		property = 'Position',
		binding = 'UI',
		context = 'Client',
		keys = {
			{ id = 'u0', time = 0, value = { 0, 0, 0, 0 }, interpolation = 'Linear' },
			{ id = 'u1', time = 2, value = { 0, 100, 0, 40 } },
		},
	},
	{
		id = 'events',
		name = 'Markers',
		kind = 'Event',
		context = 'Both',
		keys = {
			{ id = 'e', time = 1, name = 'Middle', payload = { ready = true } },
		},
	},
	{
		id = 'shots',
		name = 'Camera',
		kind = 'CameraCut',
		context = 'Client',
		keys = {
			{ id = 's', time = 0, cameraBinding = 'Shot' },
		},
	},
}
local library = r.Instance.new('Folder')
library:SetAttribute('FormatVersion', 1)
for _, name in { 'Clips', 'Bindings' } do
	local folder = r.Instance.new('Folder')
	folder.Name, folder.Parent = name, library
end
local item = r.Instance.new('StringValue')
item.Value, item.Parent = serde.encode('json', clip), library.Clips
for name, target in { Door = part, UI = ui, Shot = shot } do
	local ref = r.Instance.new('ObjectValue')
	ref.Name, ref.Value, ref.Parent = name, target, library.Bindings
end
local server = Runtime.new(library, nil, { Context = 'Server' })
local errors, reached, finished = {}, 0, 0
server.Error:Connect(function(message)
	table.insert(errors, message)
end)
server.MarkerReached:Connect(function(name, payload)
	assert(name == 'Middle' and payload.ready)
	reached += 1
end)
server.Finished:Connect(function(name)
	assert(name == 'My Animation')
	finished += 1
end)
server:Play('My Animation', { ManualStep = true })
server:Seek(0.5)
assert(reached == 0 and camera.CFrame == originalCamera and ui.Position == originalUI)
assert(math.abs(part.Transparency - Evaluate.value(clip.tracks[1], 0.5)) < 1e-6)
server:Pause()
server:Step(1)
assert(server.time == 0.5)
server:Resume()
server:Step(1.5)
assert(reached == 1 and finished == 1 and part.Transparency == 1)
server:Stop()
assert(part.Transparency == 0.25)
server:Play('My Animation', { ManualStep = true, Loop = true })
server:Step(6)
assert(reached == 4)
server:Play('My Animation', { ManualStep = true, Speed = -1 })
server:Step(2)
assert(reached == 5 and part.Transparency == 0)
server:Destroy()
local client = Runtime.new(library, nil, { Context = 'Client' })
client.Error:Connect(function(message)
	table.insert(errors, message)
end)
client:Play('My Animation', { ManualStep = true })
client:Seek(1)
assert(ui.Position == r.UDim2.fromOffset(50, 20) and part.Transparency == 0.25)
assert(camera.CFrame == shot.CFrame and camera.CameraType == r.Enum.CameraType.Scriptable)
client:Step(1)
assert(camera.CFrame == originalCamera and ui.Position == r.UDim2.fromOffset(100, 40))
client:Destroy()
assert(ui.Position == originalUI)
local alternate = r.Instance.new('Part')
alternate.Parent = world
local rebound = Runtime.new({ clip }, { Door = alternate }, { Context = 'Server' })
rebound:Play('My Animation', { ManualStep = true })
rebound:Seek(1)
assert(alternate.Transparency == 0.5 and part.Transparency == 0.25)
rebound:Destroy()
assert(#errors == 0, table.concat(errors, '\n'))
library:Destroy()
world:Destroy()
starter:Destroy()
print(
	'Runtime passed: Folder JSON/ObjectValue library, table clips, overrides, contexts, UI, cameras, seek, pause, reverse, loops, markers, restoration.'
)
