-- Run in Studio Edit mode with package and rigTemplate injected by the harness.
-- Only a distant temporary clone is animated; the supplied rig is not modified.
local Runtime = require(package.AnimationStudio)
local Schema = require(package.AnimationStudio.Schema)
local Value = require(package.AnimationStudio.Value)
local fixture = assert(rigTemplate, 'Supply an R15 rig template'):Clone()
fixture.Name = 'AnimationStudioAnimationPreviewQA'
fixture:PivotTo(rigTemplate:GetPivot() + Vector3.new(10000, 0, 0))
fixture.Parent = workspace
local player
local ok, result = xpcall(function()
	local animator = assert(fixture:FindFirstChildWhichIsA('Animator', true))
	local joints, parts, kinematic = {}, {}, {}
	for _, object in fixture:GetDescendants() do
		if object:IsA('Motor6D') or object:IsA('Bone') or object:IsA('AnimationConstraint') then
			joints[object] = object.Transform
			if object:IsA('AnimationConstraint') then
				kinematic[object] = object.IsKinematic
			end
		elseif object:IsA('BasePart') then
			parts[object] = object.CFrame
		end
	end
	assert(next(joints), 'Template has no animation joints')
	local function pose()
		local values = {}
		for joint in joints do
			values[joint] = joint.Transform
		end
		return values
	end
	local function differs(a, b)
		for joint, transform in a do
			if not transform:FuzzyEq(b[joint], 0.00001) then
				return true
			end
		end
		return false
	end
	local function restored()
		assert(not differs(joints, pose()), 'Preview left joint transforms behind')
		for part, frame in parts do
			assert(part.CFrame:FuzzyEq(frame, 0.0001), 'Preview moved ' .. part.Name .. ' after Stop')
		end
		for joint, original in kinematic do
			assert(joint.IsKinematic == original, 'Preview changed the rig joint mode')
		end
		assert(#animator:GetPlayingAnimationTracks() == 0, 'Preview left a playing track behind')
	end
	local clip = Schema.clip('Animation Preview', 'animation-preview')
	clip.duration = 1
	clip.tracks = {
		{
			id = 'animation',
			name = 'Walk',
			kind = 'Animation',
			binding = 'Actor',
			context = 'Client',
			keys = {
				{
					id = 'walk',
					time = 0.1,
					assetId = 'rbxassetid://507777826',
					duration = 0.8,
					speed = 1,
				},
			},
		},
	}
	player = Runtime.new({ clip }, { Actor = fixture }, { Preview = true, Context = 'Client' })
	local errors = {}
	player.Error:Connect(function(message)
		table.insert(errors, message)
	end)
	player:Play(clip.name, { ManualStep = true, Paused = true })
	assert(#animator:GetPlayingAnimationTracks() == 0, 'Animation started before its key')
	player:Seek(0.2)
	local track = assert(animator:GetPlayingAnimationTracks()[1], 'Animation was not loaded')
	local deadline = os.clock() + 5
	while track.Length == 0 and os.clock() < deadline do
		task.wait(0.05)
	end
	assert(track.Length > 0, 'Walk asset did not load')
	player:Seek(0.2)
	assert(track.WeightCurrent > 0.99, 'Animation was not evaluated in Edit mode')
	local first = pose()
	assert(differs(joints, first), 'Seeking did not pose the rig')
	player:Seek(0.45)
	assert(differs(first, pose()), 'Seeking did not change the pose')
	assert(math.abs(track.TimePosition - 0.35) < 0.0001, 'Preview advanced the track twice')
	-- Seeking outside the segment must not leave its retained track dead on re-entry.
	for _, looping in { false, true } do
		clip.tracks[1].keys[1].loop = looping
		for _ = 1, 12 do
			player:Seek(0.95)
			player:Seek(0.2)
			assert(
				track.IsPlaying and track.WeightCurrent > 0.99,
				'Scrubbing back did not reactivate the animation'
			)
			assert(math.abs(track.TimePosition - 0.1) < 0.0001, 'Scrubbing back kept a stale animation frame')
			assert(not differs(first, pose()), 'Returning to the same time did not restore the same pose')
			player:Seek(1)
			player:Seek(0)
		end
	end
	clip.tracks[1].keys[1].loop = nil
	player:Seek(0.45)
	local beforeStep = pose()
	player:Resume()
	player:Step(0.05)
	assert(differs(beforeStep, pose()), 'Play did not animate the rig')
	player:Pause()
	player:Step(0.1)
	assert(math.abs(player.time - 0.5) < 0.0001, 'Pause advanced the timeline')
	player:SetSpeed(-1)
	player:Resume()
	player:Step(0.1)
	assert(math.abs(track.TimePosition - 0.3) < 0.0001, 'Reverse preview lost synchronization')
	player:Stop()
	restored()
	player:Play(clip.name, { ManualStep = true, Time = 0.2 })
	player:Step(1)
	restored()
	-- A short asset must keep cycling while the actor's transform follows a longer timeline.
	clip.duration = 4
	local animationKey = clip.tracks[1].keys[1]
	animationKey.time, animationKey.duration = 0, 4
	animationKey.loop, animationKey.offset, animationKey.speed = true, 0.17, 1.25
	local start = fixture:GetPivot()
	local _, startValue = Value.encode(start)
	local _, endValue = Value.encode(start + Vector3.new(0, 0, -64))
	table.insert(clip.tracks, {
		id = 'movement',
		name = 'Transform',
		kind = 'Property',
		binding = 'Actor',
		context = 'Server',
		property = '$Transform',
		valueType = 'CFrame',
		spatial = true,
		keys = {
			{ id = 'start', time = 0, value = startValue, interpolation = 'Linear' },
			{ id = 'end', time = 4, value = endValue },
		},
	})
	player:Play(clip.name, { ManualStep = true, Paused = true })
	track = assert(animator:GetPlayingAnimationTracks()[1])
	player:Seek(2.5)
	assert(track.Looped, 'Animation loop flag did not reach the engine')
	local expected = (0.17 + 2.5 * 1.25) % track.Length
	assert(math.abs(track.TimePosition - expected) < 0.0001, 'Long preview did not wrap the animation')
	assert(
		(fixture:GetPivot().Position - (start.Position + Vector3.new(0, 0, -40))).Magnitude < 0.005,
		'Looping animation interfered with actor translation'
	)
	local repeatedPose = pose()
	player:Seek(2.5 + track.Length / 1.25)
	assert(not differs(repeatedPose, pose()), 'A full animation cycle did not repeat the same pose')
	player:SetSpeed(-1)
	player:Resume()
	player:Step(0.1)
	expected = (0.17 + player.time * 1.25) % track.Length
	assert(math.abs(track.TimePosition - expected) < 0.0001, 'Reverse loop lost its phase')
	player:Stop()
	restored()
	-- Existing clips only stored the bottom Loop switch; they must loop their assets too.
	clip.loop, animationKey.loop = true, nil
	player:Play(clip.name, { ManualStep = true, Paused = true })
	track = assert(animator:GetPlayingAnimationTracks()[1])
	player:Seek(2.5)
	assert(track.Looped, 'An older animation did not inherit the enabled clip loop')
	expected = (0.17 + 2.5 * 1.25) % track.Length
	assert(math.abs(track.TimePosition - expected) < 0.0001, 'Inherited loop did not wrap the animation')
	player:Stop()
	restored()
	animationKey.loop = false
	player:Play(clip.name, { ManualStep = true, Paused = true, Time = 0.2 })
	track = animator:GetPlayingAnimationTracks()[1]
	assert(not track.Looped, 'Explicit animation Loop Off was ignored')
	player:Seek(2.5)
	assert(
		track.IsPlaying and track.TimePosition < track.Length,
		'Non-looping preview stopped at its last frame'
	)
	player:Seek(0.2)
	local rewound = pose()
	player:Seek(0.3)
	assert(differs(rewound, pose()), 'Rewinding from the last frame left the rig frozen')
	player:Stop()
	restored()
	assert(#errors == 0, table.concat(errors, '\n'))
	return {
		seek = true,
		play = true,
		pause = true,
		reverse = true,
		stopRestores = true,
		finishRestores = true,
		animationLoop = true,
		loopWithTransform = true,
		loopTrimAndSpeed = true,
		reverseLoop = true,
		legacyClipLoop = true,
		explicitLoopOff = true,
		scrubReentryCycles = 24,
		nonLoopEndHoldAndRewind = true,
	}
end, debug.traceback)
if player then
	player:Destroy()
end
fixture:Destroy()
assert(ok, result)
return result
