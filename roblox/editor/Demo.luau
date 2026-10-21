local Storage = require(script.Parent.Storage)
local Schema = require(script.Parent.AnimationStudio.Schema)
local Curve = require(script.Parent.AnimationStudio.Curve)
return function(app)
	assert(
		not workspace:FindFirstChild('AnimationStudioDemo'),
		'Demo already exists; remove its folder to recreate'
	)
	local root = Instance.new('Folder')
	root.Name = 'AnimationStudioDemo'
	root.Parent = workspace
	local origin = workspace.CurrentCamera.Focus.Position
	local door = Instance.new('Part')
	door.Name = 'DemoDoor'
	door.Size = Vector3.new(5, 8, 1)
	door.Anchored = true
	door.Color = Color3.fromRGB(64, 130, 185)
	door.CFrame = CFrame.new(origin + Vector3.new(0, 4, 0))
	door.Parent = root
	local lamp = Instance.new('PointLight')
	lamp.Name = 'DemoLight'
	lamp.Brightness = 0
	lamp.Range = 30
	lamp.Parent = door
	local screen = Instance.new('ScreenGui')
	screen.Name = 'AnimationStudioDemoUI'
	screen.ResetOnSpawn = false
	screen.Parent = game:GetService('StarterGui')
	local title = Instance.new('TextLabel')
	title.Name = 'Title'
	title.Size = UDim2.fromOffset(360, 54)
	title.Position = UDim2.new(0.5, -180, 0.8, 0)
	title.BackgroundTransparency = 1
	title.Text = 'ANIMATION STUDIO'
	title.Font = Enum.Font.GothamBold
	title.TextSize = 30
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextTransparency = 1
	title.Parent = screen
	local clip = Schema.clip('Demo Cutscene', Storage.id())
	clip.duration = 9
	table.insert(app.clips, clip)
	app.clipIndex = #app.clips
	app.time = 0
	local function key(track, time, value)
		app.time = time
		local k = app:putKey(track, value)
		Curve.ease(k, 'Both', #k.value)
		if track.spatial then
			k.pathInSpeed = 0
			k.pathOutSpeed = 0
		end
		return k
	end
	local move = app:addTrack(door, '$Transform')
	key(move, 0, door.CFrame)
	key(move, 3, door.CFrame * CFrame.new(5, 0, 0))
	key(move, 9, door.CFrame * CFrame.new(5, 0, 0))
	local light = app:addTrack(lamp, 'Brightness')
	key(light, 0, 0)
	key(light, 2, 5)
	key(light, 9, 2)
	local ui = app:addTrack(title, 'TextTransparency')
	key(ui, 0, 1)
	key(ui, 2, 0)
	key(ui, 7, 0)
	key(ui, 9, 1)
	local cameras = {}
	for i, position in { Vector3.new(-15, 8, 18), Vector3.new(12, 7, 12), Vector3.new(0, 17, -15) } do
		local camera = app.cameras:create('Demo Camera ' .. i)
		camera:PivotTo(CFrame.lookAt(origin + position, door.Position))
		camera:SetAttribute('ASFieldOfView', i == 2 and 48 or 65)
		local track = app:addTrack(camera, '$Transform')
		local start = camera:GetPivot()
		local a = key(track, 0, start)
		local b = key(track, 9, start * CFrame.new(3, 0, -5))
		a.pathOut = { 7, 4, -3 }
		b.pathIn = { -4, 2, 2 }
		table.insert(cameras, Storage.bind(camera))
		app.camera = camera
	end
	local cuts = {
		id = Storage.id(),
		kind = 'CameraCut',
		name = 'Shot montage',
		context = 'Client',
		enabled = true,
		keys = {},
	}
	for i, binding in cameras do
		table.insert(
			cuts.keys,
			{ id = Storage.id(), time = (i - 1) * 3, cameraBinding = binding, blend = i == 3 and 0.8 or 0 }
		)
	end
	table.insert(clip.tracks, cuts)
	local events = {
		id = Storage.id(),
		kind = 'Event',
		name = 'Events',
		context = 'Both',
		enabled = true,
		keys = { { id = Storage.id(), time = 3, name = 'DoorOpened', payload = { door = 'DemoDoor' } } },
	}
	table.insert(clip.tracks, events)
	app.time = 0
	app.trackId = move.id
	app.selected = {}
	app.cameras:refresh()
end
