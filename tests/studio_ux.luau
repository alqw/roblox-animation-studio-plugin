-- Run asynchronously in the isolated QA place. This verifies the actual editor UI and data flow.
assert(game.PlaceId == 0, 'UX verification requires the local QA place')
local Selection = game:GetService('Selection')
local History = game:GetService('ChangeHistoryService')
local plugin = PluginManager():CreatePlugin()
local app = require(package.App).new(plugin)
local source = package.UI:Clone()
source.Source = source.Source:gsub('AnimationStudio_v2', 'AnimationStudioUXFixture'):gsub(
	'Enum%.InitialDockState%.Bottom%s*,%s*false%s*,%s*false%s*,%s*1400%s*,%s*560%s*,%s*960%s*,%s*400',
	'Enum.InitialDockState.Float,true,true,1260,700,960,400'
)
source.Parent = package
local fixture = Instance.new('Folder')
fixture.Name = 'UXVerification'
fixture.Parent = workspace
local ui
local assertions = 0
local function check(value, why)
	assertions += 1
	assert(value, why)
end
local function layout()
	task.wait(0.12)
	for _, o in ui.root:GetDescendants() do
		if o:IsA('UIListLayout') and o.FillDirection == Enum.FillDirection.Horizontal then
			check(o.SortOrder == Enum.SortOrder.LayoutOrder, 'Unexpected alphabetical control order')
			local children = {}
			for _, child in o.Parent:GetChildren() do
				if child:IsA('GuiObject') and child.Visible then
					table.insert(children, child)
				end
			end
			table.sort(children, function(a, b)
				return a.LayoutOrder < b.LayoutOrder
			end)
			for i, child in children do
				check(
					child.AbsolutePosition.X + child.AbsoluteSize.X
						<= o.Parent.AbsolutePosition.X + o.Parent.AbsoluteSize.X + 1,
					'Overflow: ' .. child.Name
				)
				if i > 1 then
					local previous = children[i - 1]
					check(
						child.AbsolutePosition.X >= previous.AbsolutePosition.X + previous.AbsoluteSize.X + 3,
						'Missing spacing: ' .. child.Name
					)
				end
			end
		end
	end
end
local ok, result = xpcall(function()
	app.clips = {}
	app.clipIndex = 1
	ui = require(source).new(plugin, app)
	ui.widget.Enabled = true
	layout()
	check(ui.canvas.drawing:FindFirstChild('EmptyState') ~= nil, 'Missing first-use instructions')
	check(not app.autoKey, 'Auto Key must start disabled')
	app:newClip('UX Door')
	check(app:clip().fps == 30 and app:clip().duration == 5, 'Clip defaults')
	local setup = assert(History:TryBeginRecording('UXFixture', 'UX fixture setup'))
	local door = Instance.new('Part')
	door.Name = 'Door'
	door.Anchored = true
	door.Parent = fixture
	local light = Instance.new('PointLight')
	light.Name = 'DoorLight'
	light.Parent = door
	History:FinishRecording(setup, Enum.FinishRecordingOperation.Commit)
	Selection:Set({ door })
	app:addSelection()
	check(#app:clip().tracks == 1 and #app:track().keys == 1, 'Add Selected must create a track and key')
	check(app:track().property == '$Transform', 'Default Part property')
	app.time = 1
	local edit = assert(History:TryBeginRecording('UXPose', 'UX new pose'))
	door.CFrame = CFrame.new(4, 0, 0)
	History:FinishRecording(edit, Enum.FinishRecordingOperation.Commit)
	app:insertKey()
	check(#app:track().keys == 2, 'Insert Key workflow')
	Selection:Set({ light })
	app:addSelection()
	check(app:track().property == 'Brightness', 'Default light property')
	ui:setTab('Add')
	layout()
	check(ui.inspector:FindFirstChild('Cutscene tracks') ~= nil, 'Missing media track controls')
	ui:setTab('Cameras')
	layout()
	check(ui.inspector:FindFirstChild('Shot cameras') ~= nil, 'Camera tools should be separate')
	ui:setTab('Help')
	layout()
	check(ui.inspector:FindFirstChild('Quick start') ~= nil, 'Missing workflow guide')
	ui:setTab('Properties')
	app.view = 'Speed Graph'
	app:emit()
	ui.advanced = true
	ui.trackSettings = true
	ui:renderInspector()
	layout()
	check(ui.graphBar.Visible, 'Graph channel selector')
	ui:clipMenu()
	check(ui.root:FindFirstChild('MenuLayer') ~= nil, 'Clip chooser must show a menu')
	ui.root.MenuLayer:Destroy()
	ui:channelMenu()
	check(ui.root:FindFirstChild('MenuLayer') ~= nil, 'Channel chooser must show a menu')
	ui.root.MenuLayer:Destroy()
	ui.root.Size = UDim2.fromOffset(960, 560)
	layout()
	ui.root.Size = UDim2.fromOffset(1400, 700)
	layout()
	return {
		assertions = assertions,
		addSelectedWorkflow = true,
		contextualInspector = true,
		clipChooser = true,
		channelChooser = true,
		spacingAt960And1400 = true,
	}
end, debug.traceback)
if ui then
	ui:Destroy()
end
app:Destroy()
plugin:Destroy()
source:Destroy()
fixture:Destroy()
assert(ok, result)
return result
