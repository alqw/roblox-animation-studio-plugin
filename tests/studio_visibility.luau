-- Native GuiObject/layout verification in a disabled temporary ScreenGui.
-- The harness adapts UI's host/title, disabled-host inspector guard and Commands
-- constructor. Rendering/layout code runs unchanged. No scene data/input.
local CoreGui = game:GetService('CoreGui')
local UI = require(package.UI)
local clip = { id = 'native-visibility', name = 'Door animation', duration = 5, fps = 30, tracks = {} }
local function track(i)
	return {
		id = 't' .. i,
		name = 'Door · ' .. (i == 1 and 'Position' or 'Brightness ' .. i),
		kind = 'Property',
		binding = 'Door',
		property = 'Brightness',
		valueType = 'number',
		context = 'Both',
		armed = true,
		keys = {
			{
				id = 'a' .. i,
				time = 0,
				value = { 0 },
				interpolation = 'Bezier',
				outSlope = { 0 },
				outInfluence = 0.12,
			},
			{ id = 'b' .. i, time = 5, value = { 10 }, inSlope = { 0 }, inInfluence = 0.78 },
		},
	}
end
clip.tracks = { track(1), track(2) }
local listeners = {}
local app = {
	clips = { clip },
	selected = { a1 = true, b1 = true },
	clipIndex = 1,
	trackId = 't1',
	time = 0,
	view = 'Dope Sheet',
	component = 1,
	zoom = 200,
	offset = 0,
	snap = true,
	autoKey = false,
	status = 'Ready',
}
function app:clip()
	return self.clips[self.clipIndex]
end
function app:track(id)
	for _, t in self:clip().tracks do
		if t.id == (id or self.trackId) then
			return t
		end
	end
end
function app:key()
	for _, key in self:track().keys do
		if self.selected[key.id] then
			return key
		end
	end
end
function app:selectedCamera()
	return nil
end
function app:onChange(fn)
	table.insert(listeners, fn)
end
function app:emit(kind)
	for _, fn in listeners do
		fn(kind)
	end
end
function app:guard(fn)
	fn()
	return true
end
function app:stop()
	self.player = nil
	self:emit('time')
end
function app:endDraft() end
app.cameras = {
	setVisible = function() end,
	returnView = function() end,
	finishPath = function() end,
	path = function() end,
	list = function()
		return {}
	end,
}
local function signal()
	return {
		Connect = function()
			return { Disconnect = function() end }
		end,
	}
end
local function button()
	return { Click = signal(), SetActive = function() end, Destroy = function() end }
end
local gui = Instance.new('ScreenGui')
gui.Name = 'AnimationStudioNativeLayoutCheck'
gui.Enabled = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
gui.IgnoreGuiInset = true
gui.Parent = CoreGui
local plugin = {
	CreateDockWidgetPluginGuiAsync = function()
		return gui
	end,
	CreateToolbar = function()
		return { CreateButton = button, Destroy = function() end }
	end,
}
local settings = {}
function plugin:GetSetting(key)
	return settings[key]
end
function plugin:SetSetting(key, value)
	settings[key] = value
end
local ui
local result = { nativeGui = true, disabledHost = true, sceneWrites = false, snapshots = {} }
local function visibleKeys()
	local list = {}
	for _, item in ui.canvas.drawing:GetChildren() do
		if item.Name == 'Key' and item.Visible then
			assert(item.ZIndex >= 6, 'Key was drawn below backgrounds')
			table.insert(list, item)
		end
	end
	return list
end
local function easedGlyphs()
	for _, key in visibleKeys() do
		local top, waist = key:FindFirstChild('EaseSlice0'), key:FindFirstChild('EaseSlice5')
		assert(top and waist and top.Visible and waist.Visible, 'Missing hourglass key glyph')
		assert(top.Size.X.Offset > waist.Size.X.Offset, 'Ease glyph must have an hourglass waist')
	end
end
local function shown(object)
	while object and object ~= gui do
		if object:IsA('GuiObject') and not object.Visible then
			return false
		end
		object = object.Parent
	end
	return true
end
local function layout(width, height)
	ui.root.Size = UDim2.fromOffset(width, height or 560)
	task.wait(0.06)
	-- Disabled ScreenGui hosts can defer AbsoluteSize notifications until queried.
	ui:layout()
	task.wait()
	for _, item in ui.root:GetDescendants() do
		if item:IsA('UIListLayout') and item.FillDirection == Enum.FillDirection.Horizontal then
			for _, child in item.Parent:GetChildren() do
				if child:IsA('GuiObject') and shown(child) then
					assert(
						child.AbsolutePosition.X + child.AbsoluteSize.X
							<= item.Parent.AbsolutePosition.X + item.Parent.AbsoluteSize.X + 1,
						'Toolbar overflow: '
							.. child.Name
							.. ' in '
							.. item.Parent.Name
							.. ' compact='
							.. tostring(ui.compact)
							.. ' root='
							.. tostring(ui.root.AbsoluteSize)
							.. ' x='
							.. tostring(child.AbsolutePosition.X - item.Parent.AbsolutePosition.X)
							.. ' w='
							.. tostring(child.AbsoluteSize.X)
							.. ' parentW='
							.. tostring(item.Parent.AbsoluteSize.X)
					)
				end
			end
		end
	end
end
local function snapshot()
	local color = ui.root.BackgroundColor3
	local list = {
		{
			name = 'Viewport',
			class = 'Frame',
			x = 0,
			y = 0,
			w = ui.root.AbsoluteSize.X,
			h = ui.root.AbsoluteSize.Y,
			z = 0,
			angle = 0,
			alpha = 1,
			color = { color.R, color.G, color.B },
		},
	}
	local origin = ui.root.AbsolutePosition
	for _, item in ui.root:GetDescendants() do
		if not item:IsA('GuiObject') then
			continue
		end
		local parent, visible = item, true
		while parent and parent ~= gui do
			if parent:IsA('GuiObject') and not parent.Visible then
				visible = false
				break
			end
			parent = parent.Parent
		end
		if not visible then
			continue
		end
		local p, size = item.AbsolutePosition - origin, item.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			continue
		end
		local color = item.BackgroundColor3
		local entry = {
			name = item.Name,
			class = item.ClassName,
			x = p.X,
			y = p.Y,
			w = size.X,
			h = size.Y,
			z = item.ZIndex,
			angle = item.Rotation,
			alpha = 1 - item.BackgroundTransparency,
			color = { color.R, color.G, color.B },
		}
		local minimum, maximum = Vector2.zero, ui.root.AbsoluteSize
		local ancestor = item.Parent
		while ancestor and ancestor ~= gui do
			if ancestor:IsA('GuiObject') and ancestor.ClipsDescendants then
				local corner = ancestor.AbsolutePosition - origin
				minimum = Vector2.new(math.max(minimum.X, corner.X), math.max(minimum.Y, corner.Y))
				maximum = Vector2.new(
					math.min(maximum.X, corner.X + ancestor.AbsoluteSize.X),
					math.min(maximum.Y, corner.Y + ancestor.AbsoluteSize.Y)
				)
			end
			ancestor = ancestor.Parent
		end
		entry.clip = { minimum.X, minimum.Y, maximum.X, maximum.Y }
		local corner = item:FindFirstChildOfClass('UICorner')
		if corner then
			entry.radius = corner.CornerRadius.Offset + corner.CornerRadius.Scale * math.min(size.X, size.Y)
		end
		local stroke = item:FindFirstChildOfClass('UIStroke')
		if stroke and stroke.Enabled then
			entry.stroke = { stroke.Color.R, stroke.Color.G, stroke.Color.B }
			entry.strokeWidth = stroke.Thickness
		end
		if item:IsA('TextLabel') or item:IsA('TextButton') or item:IsA('TextBox') then
			local tc = item.TextColor3
			entry.text = item.Text
			entry.textColor = { tc.R, tc.G, tc.B }
			entry.font = item.Font.Name
			entry.fontSize = item.TextSize
			entry.align = item.TextXAlignment.Name
			if entry.text == '' and item:IsA('TextBox') then
				entry.text = item.PlaceholderText
				local pc = item.PlaceholderColor3
				entry.textColor = { pc.R, pc.G, pc.B }
			end
		end
		table.insert(list, entry)
	end
	return list
end
local ok, err = xpcall(function()
	ui = UI.new(plugin, app)
	layout(960)
	ui.canvas:fit()
	ui.canvas.scroll = 1000000
	ui.canvas:render()
	assert(ui.canvas.scroll == 0 and #visibleKeys() == 4, 'Short timelines lost their keys after overscroll')
	easedGlyphs()
	for _ = 1, 5 do
		app.view = 'Speed Graph'
		app:emit()
		assert(#visibleKeys() >= 2, 'Speed keys disappeared during redraw')
		assert(ui.canvas.graph.min == 0, 'A nonnegative speed graph must start at its zero baseline')
		assert(ui.canvas.drawing:FindFirstChild('ZeroLine'), 'Missing speed zero baseline')
		if not result.speedControls then
			layout(960)
			assert(ui.speedLock.Visible and ui.speedLock.Text == 'Speed Y: Locked')
			assert(ui.presetButton.Visible and ui.presetButton.Text == 'Presets')
			ui:presetMenu(ui.presetButton)
			local menu = assert(ui.root:FindFirstChild('MenuLayer'))
			local options, count = menu.Options, 0
			for _, option in options:GetChildren() do
				if option:IsA('TextButton') then
					count += 1
					assert(option.Active, 'A numeric selected interval must enable every basic preset')
				end
			end
			assert(count == 11, 'Missing curve preset menu choices')
			result.menuGuiObjects = #ui.root:GetDescendants()
			menu:Destroy()
			result.presetMenu = true
			result.speedControls = true
		end
		app.view = 'Dope Sheet'
		app:emit()
		assert(#visibleKeys() == 4, 'Timeline keys disappeared after switching views')
		task.wait()
	end
	result.modeSwitchCycles = 5
	-- Reusing an eased key as a Linear key must hide all old glyph slices.
	for _, t in clip.tracks do
		t.keys[1].interpolation = 'Linear'
	end
	app:emit()
	for _, key in visibleKeys() do
		for _, child in key:GetChildren() do
			if child.Name:sub(1, 9) == 'EaseSlice' then
				assert(not child.Visible, 'A stale hourglass survived a Linear redraw')
			end
		end
	end
	for _, t in clip.tracks do
		t.keys[1].interpolation = 'Bezier'
	end
	app:emit()
	easedGlyphs()
	result.easingGlyphs = true
	local large = { id = 'long', name = 'Long', duration = 5, fps = 30, tracks = {} }
	for i = 1, 30 do
		table.insert(large.tracks, track(i))
	end
	app.clips = { large }
	app:emit()
	ui.canvas.scroll = 1000000
	ui.canvas:render()
	assert(ui.canvas.scroll > 0 and #visibleKeys() > 0, 'Long timeline scrolled beyond its last rows')
	local last = false
	for _, hit in ui.canvas.hits do
		if hit.data.key and hit.data.key.id == 'b30' then
			last = true
		end
	end
	assert(last, 'Last track was inaccessible at the scroll limit')
	app.clips = { clip }
	app:emit()
	assert(ui.canvas.scroll == 0 and #visibleKeys() == 4, 'Clip change kept an invalid scroll offset')
	ui.canvas.filter = 'nothing matches'
	ui.canvas:render()
	assert(#visibleKeys() == 0)
	ui.canvas.filter = ''
	ui.canvas:render()
	assert(#visibleKeys() == 4, 'Clearing a filter did not restore keys')
	layout(1400)
	ui.canvas:fit()
	result.snapshots.timeline = snapshot()
	app.view = 'Speed Graph'
	app:emit()
	local beforeFit = ui.canvas.graph.max
	ui.canvas.drag = { kind = 'handle', autoFit = true, graph = table.clone(ui.canvas.graph) }
	clip.tracks[1].keys[2].inInfluence = 0.97
	app:emit()
	assert(ui.canvas.graph.max > beforeFit, 'Yellow handle preview did not refit the native graph')
	clip.tracks[1].keys[2].inInfluence = 0.78
	ui.canvas.drag = nil
	app:emit()
	result.liveHeightFit = true
	result.snapshots.speed = snapshot()
	result.inspectorDefaultHidden = not ui.right.Visible
	result.explicitClipCommands = ui.renameButton.Visible
		and ui.duplicateButton.Visible
		and ui.deleteClipButton.Visible
	result.nativeLayering = true
	result.scrollClamping = true
	result.lastRowAccessible = true
	result.clipChangeAndFilter = true
	result.layout960And1400 = true
	-- Small docks automatically use Compact until the user picks and saves a layout.
	layout(560, 180)
	assert(ui.compact and not ui.trackBar.Visible and not ui.status.Visible)
	assert(ui.canvas:left() == 180 and ui.canvas.root.AbsoluteSize.Y >= 110)
	assert(ui.keyButton.Parent == ui.footer and ui.modeButton.Text == 'Full UI')
	ui.canvas:fit()
	assert(#visibleKeys() >= 2, 'Keys disappeared in a low compact graph')
	ui:deleteAnimation()
	task.wait()
	local dialog = assert(ui.root:FindFirstChild('DialogLayer'))
	local box = dialog:FindFirstChild('Delete Animation')
	assert(box.AbsolutePosition.Y >= ui.root.AbsolutePosition.Y and box.AbsoluteSize.Y <= 164)
	dialog:Destroy()
	ui:compactMenu(ui.moreButton)
	task.wait()
	local menu = assert(ui.root:FindFirstChild('MenuLayer'))
	assert(menu.Options.AbsolutePosition.Y >= ui.root.AbsolutePosition.Y)
	assert(menu.Options.AbsoluteSize.Y <= 164)
	menu:Destroy()
	ui:setCompact(true)
	assert(settings['AnimationStudio.Compact'] == true)
	layout(880, 220)
	ui.canvas:fit()
	result.snapshots.compactSpeed = snapshot()
	app.view = 'Dope Sheet'
	app:emit()
	task.wait()
	assert(#visibleKeys() == 4, 'Compact timeline lost keys')
	result.snapshots.compactTimeline = snapshot()
	ui:setTab('Properties')
	task.wait()
	assert(
		ui.right.Visible and ui.canvasParent.Size.X.Offset == 0,
		'Compact inspector must overlay without shrinking time area'
	)
	ui.inspectorVisible = false
	ui:layout()
	-- Wide compact docks should expose useful commands instead of leaving bars empty.
	layout(1260, 280)
	for _, control in
		{
			ui.newButton,
			ui.renameButton,
			ui.duplicateButton,
			ui.deleteClipButton,
			ui.previousButton,
			ui.nextButton,
			ui.camerasButton,
			ui.inspectorButton,
			ui.helpButton,
			ui.deleteButton,
			ui.selectionLabel,
			ui.loop,
			ui.units,
			ui.zoomIn,
			ui.zoomOut,
			ui.durationLabel,
		}
	do
		assert(shown(control), 'Wide compact toolbar hid ' .. control.Name)
	end
	result.snapshots.compactWide = snapshot()
	app.view = 'Speed Graph'
	app:emit()
	layout(1260, 280)
	assert(ui.componentButton.Visible and ui.speedLock.Visible)
	-- Exercise actual inspector rendering without ever enabling the host ScreenGui.
	ui.nativeInspect = true
	local function inspectorLayers()
		local textCount = 0
		for _, control in ui.right:GetDescendants() do
			if control:IsA('GuiObject') then
				assert(control.ZIndex > control.Parent.ZIndex, 'Inspector background covers ' .. control.Name)
				assert(control.ZIndex < 50, 'Inspector must remain below popup menus')
				if control:IsA('TextLabel') or control:IsA('TextBox') then
					textCount += 1
				end
			end
		end
		assert(textCount >= 2, 'Inspector has no rendered content')
	end
	ui:setTab('Properties')
	task.wait()
	inspectorLayers()
	local keyFields = assert(ui.inspector:FindFirstChild('Selected keyframes'))
	assert(
		keyFields:FindFirstChild('Time · seconds', true) and keyFields:FindFirstChild('Value', true),
		'Missing key fields'
	)
	ui.inspector.CanvasPosition =
		Vector2.new(0, keyFields.AbsolutePosition.Y - ui.inspector.AbsolutePosition.Y)
	task.wait()
	local timeField = keyFields:FindFirstChild('Time · seconds', true)
	assert(timeField.AbsolutePosition.Y >= ui.inspector.AbsolutePosition.Y)
	assert(
		timeField.AbsolutePosition.Y + timeField.AbsoluteSize.Y
			<= ui.inspector.AbsolutePosition.Y + ui.inspector.AbsoluteSize.Y,
		'Key time field is outside the inspector viewport'
	)
	result.snapshots.compactInspector = snapshot()
	ui:setTab('Cameras')
	task.wait()
	assert(ui.inspector:FindFirstChild('Shot cameras'):FindFirstChild('+ From View', true))
	inspectorLayers()
	ui:setTab('Clip')
	task.wait()
	assert(ui.inspector:FindFirstChild('CLIP'):FindFirstChild('Duration', true))
	inspectorLayers()
	ui.nativeInspect = false
	ui.inspectorVisible = false
	ui:layout()
	for _, size in { { 520, 180 }, { 640, 200 }, { 720, 220 }, { 1000, 240 }, { 1260, 280 } } do
		for _, view in { 'Dope Sheet', 'Value Graph', 'Speed Graph' } do
			app.view = view
			app:emit()
			layout(size[1], size[2])
			assert(ui.deleteButton.Visible, 'Compact delete button must stay visible')
			local expanded = size[1] >= 1000
			assert(ui.compactView.Visible ~= expanded, 'Compact view dropdown was not replaced')
			for _, control in ui.viewButtons do
				assert(control.Visible == expanded, 'Missing separate graph view button')
			end
		end
	end
	layout(880, 220)
	assert(not ui.compactView.Visible and ui.viewButtons['Speed Graph'].Visible)
	app.view = 'Dope Sheet'
	app:emit()
	ui.canvas:fit()
	result.snapshots.compactTimeline = snapshot()
	app.view = 'Speed Graph'
	app:emit()
	task.wait()
	result.snapshots.compactSpeed = snapshot()
	layout(1260, 280)
	app.view = 'Dope Sheet'
	app:emit()
	result.snapshots.compactWide = snapshot()
	result.compactSeparateViewButtons = true
	result.compactResponsiveButtons = true
	result.compactInspectorFieldsAndTabs = true
	result.globalInspectorLayers = true
	layout(1400, 560)
	ui:setCompact(false)
	task.wait()
	assert(not ui.compact and ui.trackBar.Visible and ui.status.Visible)
	assert(ui.keyButton.Parent == ui.trackBar and ui.canvas:left() == 240)
	assert(ui.viewButtons['Value Graph'].Text == 'Value' and not ui.compactView.Visible)
	assert(settings['AnimationStudio.Compact'] == false)
	result.compact560x180 = true
	result.compact880x220 = true
	result.compactMenusAndDialog = true
	result.compactInspectorOverlay = true
	result.layoutPreferenceAndFullRestore = true
	result.peakGuiObjects = math.max(result.menuGuiObjects or 0, #ui.root:GetDescendants())
end, debug.traceback)
if ui then
	ui:Destroy()
elseif gui then
	gui:Destroy()
end
assert(ok, err)
return result
