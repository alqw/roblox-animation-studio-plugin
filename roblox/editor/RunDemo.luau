local Selection = game:GetService('Selection')
local Storage = require(script.Parent.Storage)
local Schema = require(script.Parent.AnimationStudio.Schema)
local Value = require(script.Parent.AnimationStudio.Value)

return function(app)
	local actor = Selection:Get()[1] or workspace:FindFirstChild('Rig')
	if actor and not actor:IsA('Model') then
		actor = actor:FindFirstAncestorOfClass('Model')
	end
	assert(
		actor and actor:FindFirstChildWhichIsA('Animator', true),
		'Select a character model with an Animator'
	)
	local name, n = 'Run + Transform', 2
	local function occupied()
		for _, clip in app.clips do
			if clip.name == name then
				return true
			end
		end
		return false
	end
	while occupied() do
		name = 'Run + Transform ' .. n
		n += 1
	end
	local clip = Schema.clip(name, Storage.id())
	clip.duration, clip.loop = 6, true
	local binding = Storage.bind(actor)
	local assetId = 'rbxassetid://507767714'
	local animate = actor:FindFirstChild('Animate')
	local run = animate and animate:FindFirstChild('run')
	local animation = run and run:FindFirstChildWhichIsA('Animation')
	if animation and animation.AnimationId ~= '' then
		assetId = animation.AnimationId
	end
	local runKey = {
		id = Storage.id(),
		time = 0,
		assetId = assetId,
		duration = 6,
		speed = 1,
		offset = 0,
		weight = 1,
		loop = true,
	}
	local runTrack = {
		id = Storage.id(),
		name = actor.Name .. ' · Run',
		kind = 'Animation',
		binding = binding,
		context = 'Server',
		enabled = true,
		keys = { runKey },
	}
	local move = {
		id = Storage.id(),
		name = actor.Name .. ' · Transform',
		kind = 'Property',
		binding = binding,
		context = 'Server',
		enabled = true,
		armed = true,
		property = '$Transform',
		valueType = 'CFrame',
		spatial = true,
		keys = {},
	}
	local start = actor:GetPivot()
	local direction = Vector3.new(start.LookVector.X, 0, start.LookVector.Z)
	direction = if direction.Magnitude > 0.001 then direction.Unit else Vector3.new(0, 0, -1)
	local finish = start.Position + direction * 40
	local _, original = Value.encode(start)
	for _, stop in
		{
			{ 0, start.Position, 0 },
			{ 2.5, finish, 0 },
			{ 3, finish, 180 },
			{ 5.5, start.Position, 180 },
			{ 6, start.Position, 360 },
		}
	do
		local value = Value.copy(original)
		value[1], value[2], value[3] = stop[2].X, stop[2].Y, stop[2].Z
		value[5] += stop[3]
		table.insert(
			move.keys,
			{ id = Storage.id(), time = stop[1], value = value, interpolation = 'Linear' }
		)
	end
	clip.tracks = { runTrack, move }
	table.insert(app.clips, clip)
	app.clipIndex, app.trackId, app.selected = #app.clips, runTrack.id, { [runKey.id] = true }
	app.time, app.offset, app.view = 0, 0, 'Dope Sheet'
	return clip
end
