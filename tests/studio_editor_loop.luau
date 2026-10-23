-- Run asynchronously after the MCP command's history recording has finished.
-- The harness injects package, rigTemplate and clipTemplate plus private Storage/History adapters.
local App = require(package.App)
local Value = require(package.AnimationStudio.Value)
local Run = game:GetService('RunService')
local fixture = rigTemplate:Clone()
fixture.Name = 'AnimationStudioEditorLoopQA'
local offset = Vector3.new(10000, 0, 0)
fixture:PivotTo(rigTemplate:GetPivot() + offset)
fixture.Parent = workspace
local initial = fixture:GetPivot()
local app
local ok, result = xpcall(function()
	local clip = Value.copy(clipTemplate)
	clip.duration, clip.loop = 2, true
	local animation, transform
	for _, track in clip.tracks do
		if track.kind == 'Animation' then
			animation = track
			for _, key in track.keys do
				key.loop, key.duration = nil, 2
			end
		elseif track.property == '$Transform' then
			transform = track
			for _, key in track.keys do
				key.value[1] += offset.X
			end
		end
	end
	assert(
		animation and transform and #clip.tracks == 2,
		'Supply the original animation and transform tracks'
	)
	package.TestActor.Value = fixture
	package.TestClip.Value = game:GetService('HttpService'):JSONEncode(clip)
	app = App.new({})
	app.visible = true
	app:play()
	assert(app.player and app.player.playing, app.status)
	local elapsed, wraps, previous, phaseChanges, previousPhase = 0, 0, 0, 0, nil
	local settingsChecked = false
	while elapsed < 6.3 do
		elapsed += Run.Heartbeat:Wait()
		assert(app.player and app.player.playing, 'Editor unexpectedly stopped or paused: ' .. app.status)
		if not settingsChecked and elapsed > 0.4 then
			app:settings(2, 30, false)
			assert(app.player and app.player.playing, 'Disabling loop paused playback')
			app:settings(2, 30, true)
			assert(app.player and app.player.playing, 'Enabling loop paused playback')
			settingsChecked = true
		end
		if app.time < previous - 0.5 then
			wraps += 1
		end
		previous = app.time
		for _, state in app.player.media do
			if state.track and state.track.Length > 0 then
				assert(state.track.Looped, 'Editor asset did not inherit the clip loop')
				local phase = state.track.TimePosition
				assert(phase >= 0 and phase < state.track.Length + 0.0001, 'Asset stopped wrapping')
				if previousPhase and math.abs(phase - previousPhase) > 0.001 then
					phaseChanges += 1
				end
				previousPhase = phase
			end
		end
	end
	assert(wraps >= 2 and phaseChanges > 30, 'Playback did not keep moving across multiple loops')
	app:stop()
	assert(fixture:GetPivot():FuzzyEq(initial, 0.0001), 'Editor loop did not restore the rig')
	return {
		originalTwoTracks = true,
		timelineWraps = wraps,
		movingFrames = phaseChanges,
		loopToggleKeepsPlaying = settingsChecked,
		restored = true,
	}
end, debug.traceback)
if app then
	app:Destroy()
end
fixture:Destroy()
assert(ok, result)
return result
