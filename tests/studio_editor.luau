-- Optional manual QA in an isolated, unsaved place. Never run in a working place.
assert(game.PlaceId == 0, 'Editor verification requires the isolated local QA place')
local History = game:GetService('ChangeHistoryService')
local Selection = game:GetService('Selection')
local Storage = require(package.Storage)
assert(not Storage.find(), 'Use a blank QA place')
local plugin = PluginManager():CreatePlugin()
local app = require(package.App).new(plugin)
local ui = require(package.UI).new(plugin, app)
ui.widget.Enabled = true
local fixture = Instance.new('Folder')
fixture.Name = 'AnimationStudioEditorQA'
fixture.Parent = workspace
local ok, result = xpcall(function()
	local record = assert(History:TryBeginRecording('QASetup', 'QA setup'))
	local part = Instance.new('Part')
	part.Anchored = true
	part.Parent = fixture
	History:FinishRecording(record, Enum.FinishRecordingOperation.Commit)
	app:newClip('Editor Test')
	Selection:Set({ part })
	app:addSelection()
	app.time = 2
	local pose = assert(History:TryBeginRecording('QAPose', 'QA pose'))
	part.CFrame = CFrame.new(8, 0, 0)
	History:FinishRecording(pose, Enum.FinishRecordingOperation.Commit)
	app:insertKey()
	local track = app:track()
	assert(#track.keys == 2)
	app.selected = { [track.keys[2].id] = true }
	ui.commands:run('EaseIn')
	assert(app:track().keys[1].interpolation == 'Bezier')
	ui.commands:run('Delete')
	assert(#app:track().keys == 1)
	History:Undo()
	task.wait(0.1)
	assert(#app:track().keys == 2)
	History:Redo()
	task.wait(0.1)
	assert(#app:track().keys == 1)
	app:createCamera()
	local camera = app:selectedCamera()
	camera:FindFirstChild('Camera'):Destroy()
	app.cameras:step()
	assert(camera:FindFirstChild('Camera'), 'Saved camera must recover its Camera instance')
	local before = workspace.CurrentCamera.CFrame
	app:cameraAction('Lock')
	workspace.CurrentCamera.CFrame = CFrame.new(12, 6, 8)
	app.cameras:step()
	app:cameraAction('Return')
	assert(workspace.CurrentCamera.CFrame == before)
	assert((camera:GetPivot().Position - Vector3.new(12, 6, 8)).Magnitude < 0.001)
	app:seek(1)
	ui.widget.Enabled = false
	assert(not app.player and not app.cameras.locked)
	assert(#app.cameras.overlays:GetChildren() == 0)
	app.cameras:refresh()
	app:emit()
	assert(#app.cameras.overlays:GetChildren() == 0, 'Hidden callbacks recreated overlays')
	ui.widget.Enabled = true
	assert(#app.cameras.overlays:GetChildren() > 0)
	return {
		deletion = true,
		undoRedo = true,
		incomingEase = true,
		cameraRecovery = true,
		lockView = true,
		closeRestores = true,
		hiddenOverlays = true,
	}
end, debug.traceback)
ui:Destroy()
app:Destroy()
plugin:Destroy()
fixture:Destroy()
assert(ok, result)
return result
