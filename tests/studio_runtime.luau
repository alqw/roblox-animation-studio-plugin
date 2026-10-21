-- Executed through Studio MCP against an unparented fixture.
local Runtime = require(package.AnimationStudio)
local Value = require(package.AnimationStudio.Value)
local Targets = require(package.AnimationStudio.Targets)
local Schema = require(package.AnimationStudio.Schema)
local folder = Instance.new('Folder')
folder.Name = 'UnparentedAnimationStudioFixture'
local checked = 0
local function close(a, b)
	checked += 1
	assert(math.abs(a - b) < 0.001, tostring(a) .. ' != ' .. tostring(b))
end
local players = {}
local viewport = workspace.CurrentCamera
local original = {
	frame = viewport.CFrame,
	focus = viewport.Focus,
	fov = viewport.FieldOfView,
	kind = viewport.CameraType,
	mode = viewport.FieldOfViewMode,
}
local ok, result = xpcall(function()
	local door = Instance.new('Part')
	door.Name = 'Door'
	door.Anchored = true
	door.CFrame = CFrame.new(3, 4, 5)
	door.Parent = folder
	local gui = Instance.new('Frame')
	gui.Position = UDim2.new(0.2, 10, 0.3, 20)
	gui.Parent = folder
	local clip = Schema.clip('Fixture', 'fixture')
	clip.duration = 2
	clip.tracks = {
		{
			id = 'door',
			name = 'Door',
			kind = 'Property',
			context = 'Server',
			binding = 'Door',
			property = '$Transform',
			valueType = 'CFrame',
			spatial = true,
			keys = {
				{ id = 'd0', time = 0, value = { 3, 4, 5, 0, 0, 0 }, interpolation = 'Linear' },
				{ id = 'd1', time = 2, value = { 13, 4, 5, 0, 360, 0 } },
			},
		},
		{
			id = 'gui',
			name = 'GUI',
			kind = 'Property',
			context = 'Client',
			binding = 'GUI',
			property = 'Position',
			valueType = 'UDim2',
			keys = {
				{ id = 'g0', time = 0, value = { 0.2, 10, 0.3, 20 }, interpolation = 'Linear' },
				{ id = 'g1', time = 2, value = { 0.8, 30, 0.5, 40 } },
			},
		},
		{
			id = 'events',
			name = 'Events',
			kind = 'Event',
			context = 'Both',
			keys = {
				{ id = 'e0', time = 0, name = 'zero' },
				{ id = 'e1', time = 0.5, name = 'half' },
				{
					id = 'e2',
					time = 2,
					name = 'end',
				},
			},
		},
	}
	local bindings = { Door = door, GUI = gui }
	local server = Runtime.new({ clip }, bindings, { Context = 'Server' })
	table.insert(players, server)
	local events = {}
	server.MarkerReached:Connect(function(name)
		table.insert(events, name)
	end)
	server:Play('Fixture', { ManualStep = true })
	server:Step(0.75)
	close(door.Position.X, 6.75)
	close(gui.Position.X.Scale, 0.2)
	assert(table.concat(events, ',') == 'zero,half')
	server:Seek(1.5)
	assert(#events == 2)
	close(door.Position.X, 10.5)
	server:Pause()
	server:Step(0.5)
	close(server.time, 1.5)
	server:Resume()
	server:Step(1)
	close(door.Position.X, 13)
	assert(not server.playing)
	assert(events[#events] == 'end')
	server:Stop()
	close(door.Position.X, 3)
	local client = Runtime.new({ clip }, bindings, { Context = 'Client' })
	table.insert(players, client)
	client:Play('Fixture', { ManualStep = true, Paused = true, Time = 1 })
	close(gui.Position.X.Scale, 0.5)
	close(door.Position.X, 3)
	client:Stop()
	close(gui.Position.X.Scale, 0.2)
	local preview = Runtime.new({ clip }, bindings, { Context = 'Client', Preview = true })
	table.insert(players, preview)
	preview:Play('Fixture', { ManualStep = true, Paused = true, Time = 1 })
	close(door.Position.X, 8)
	close(gui.Position.X.Offset, 20)
	preview:Stop()
	close(door.Position.X, 3)
	events = {}
	server:Play('Fixture', { ManualStep = true, Loop = true })
	server:Step(4.75)
	close(server.time, 0.75)
	assert(#events == 8, 'Lost loop events: ' .. #events)
	server:Stop()
	events = {}
	server:Play('Fixture', { ManualStep = true, Speed = -1 })
	server:Step(1.75)
	close(server.time, 0.25)
	assert(table.concat(events, ',') == 'end,half')
	server:Step(0.5)
	assert(events[#events] == 'zero')
	server:Stop()
	local attachment = Instance.new('Attachment')
	attachment.CFrame = CFrame.new(1, 2, 3)
	attachment.Parent = door
	local selected = Targets.collect({ folder, door, attachment })
	assert(#selected == 2, 'Nested dedup must keep root Part and GUI')
	local localFrame = attachment.CFrame
	local world = attachment.WorldCFrame
	Targets.setWorld(attachment, world * CFrame.new(1, 0, 0))
	close(attachment.CFrame.X, localFrame.X + 1)
	local enumType, packed = Value.encode(Enum.Material.Neon)
	assert(Value.decode(enumType, packed) == Enum.Material.Neon)
	local model = Instance.new('Model')
	model.Name = 'CameraRig'
	model:SetAttribute('ASCamera', true)
	model:SetAttribute('ASFieldOfView', 45)
	local pivot = Instance.new('Part')
	pivot.Anchored = true
	pivot.Parent = model
	model.PrimaryPart = pivot
	model.Parent = folder
	model:PivotTo(CFrame.new(0, 10, 20))
	local shot = Schema.clip('Shot', 'shot')
	shot.duration = 2
	shot.tracks = {
		{
			id = 'shots',
			name = 'Shots',
			kind = 'CameraCut',
			context = 'Client',
			keys = { { id = 's0', time = 0, cameraBinding = 'Camera' } },
		},
	}
	local cameraPlayer = Runtime.new({ shot }, { Camera = model }, { Context = 'Client', Preview = true })
	table.insert(players, cameraPlayer)
	cameraPlayer:Play('Shot', { ManualStep = true, Paused = true })
	close(viewport.CFrame.Y, 10)
	close(viewport.FieldOfView, 45)
	cameraPlayer:Stop()
	close((viewport.CFrame.Position - original.frame.Position).Magnitude, 0)
	close(viewport.FieldOfView, original.fov)
	assert(viewport.CameraType == original.kind)
	local other = model:Clone()
	other.Parent = folder
	other:PivotTo(CFrame.new(10, 10, 20))
	other:SetAttribute('ASFieldOfView', 75)
	local montage = Schema.clip('Montage', 'montage')
	montage.duration = 3
	montage.tracks = {
		{
			id = 'shots',
			name = 'Shots',
			kind = 'CameraCut',
			context = 'Client',
			keys = {
				{ id = 'm0', time = 0.5, cameraBinding = 'A' },
				{
					id = 'm1',
					time = 1,
					cameraBinding = 'B',
					blend = 1,
				},
			},
		},
	}
	local mixed = Runtime.new({ montage }, { A = model, B = other }, { Context = 'Client', Preview = true })
	table.insert(players, mixed)
	mixed:Play('Montage', { ManualStep = true, Paused = true })
	close((viewport.CFrame.Position - original.frame.Position).Magnitude, 0)
	mixed:Seek(1.5)
	close(viewport.CFrame.X, 5)
	close(viewport.FieldOfView, 60)
	mixed:Seek(0)
	close((viewport.CFrame.Position - original.frame.Position).Magnitude, 0)
	mixed:Stop()
	return {
		assertions = checked,
		loopEvents = true,
		reverse = true,
		seekSilent = true,
		serverClientFiltering = true,
		previewRestores = true,
		cameraRestores = true,
		cameraBlend = true,
		seekBeforeShot = true,
		typedEnum = true,
		nestedSelection = true,
	}
end, debug.traceback)
for _, player in players do
	player:Destroy()
end
folder:Destroy()
viewport.CFrame = original.frame
viewport.Focus = original.focus
viewport.FieldOfViewMode = original.mode
viewport.FieldOfView = original.fov
viewport.CameraType = original.kind
assert(ok, result)
return result
