-- Production evaluator, key commands, renderer and gesture lifecycle; tiny GUI/history models.
local fs, luau, r = require('@lune/fs'), require('@lune/luau'), require('@lune/roblox')
local function signal()
	local s = { listeners = {} }
	function s:Connect(fn)
		local c = { connected = true }
		function c:Disconnect()
			self.connected = false
		end
		table.insert(self.listeners, { fn, c })
		return c
	end
	function s:fire(...)
		for _, entry in table.clone(self.listeners) do
			if entry[2].connected then
				entry[1](...)
			end
		end
	end
	return s
end
local created = 0
local function object(class)
	created += 1
	local props = {
		ClassName = class,
		Name = class,
		AbsolutePosition = r.Vector2.zero,
		AbsoluteSize = r.Vector2.new(1000, 400),
	}
	local children, signals, methods = {}, {}, {}
	local node
	function methods:GetChildren()
		local list = {}
		for child in children do
			table.insert(list, child)
		end
		return list
	end
	function methods:GetDescendants()
		local list = {}
		for _, child in self:GetChildren() do
			table.insert(list, child)
			for _, d in child:GetDescendants() do
				table.insert(list, d)
			end
		end
		return list
	end
	function methods:FindFirstChild(name)
		for child in children do
			if child.Name == name then
				return child
			end
		end
	end
	function methods:FindFirstChildOfClass(name)
		for child in children do
			if child.ClassName == name then
				return child
			end
		end
	end
	function methods:ClearAllChildren()
		for _, child in self:GetChildren() do
			child:Destroy()
		end
	end
	function methods:IsA(name)
		return self.ClassName == name or name == 'HandleAdornment' and self.ClassName:find('Adornment') ~= nil
	end
	function methods:Destroy()
		for _, child in self:GetChildren() do
			child:Destroy()
		end
		self.Parent = nil
		props.destroyed = true
	end
	function methods:GetPropertyChangedSignal(name)
		signals[name] = signals[name] or signal()
		return signals[name]
	end
	function methods:IsFocused()
		return false
	end
	node = setmetatable({}, {
		__index = function(_, key)
			return methods[key] or props[key]
		end,
		__newindex = function(_, key, value)
			if key == 'Parent' then
				if props.Parent then
					props.Parent._children[node] = nil
				end
				if value then
					value._children[node] = true
				end
			end
			props[key] = value
		end,
	})
	props._children = children
	for _, name in { 'InputBegan', 'InputChanged', 'InputEnded', 'MouseButton1Down' } do
		props[name] = signal()
	end
	return node
end
local input = object('Input')
input.down = {}
function input:IsKeyDown(key)
	return self.down[key] == true
end
function input:GetMouseLocation()
	return r.Vector2.zero
end
local run = {
	Heartbeat = signal(),
	IsEdit = function()
		return true
	end,
}
local history = { commits = 0 }
function history:TryBeginRecording()
	assert(not self.open)
	self.open = 'edit'
	return 'edit'
end
function history:FinishRecording(_, operation)
	assert(self.open)
	self.open = nil
	if operation == r.Enum.FinishRecordingOperation.Commit then
		self.commits += 1
	end
end
local storage = {
	saves = 0,
	bindings = function()
		return {}
	end,
}
function storage.save()
	storage.saves += 1
end
local services = {
	UserInputService = input,
	RunService = run,
	ChangeHistoryService = history,
	CoreGui = object('CoreGui'),
}
local modules = { Storage = storage, Runtime = {} }
local parent = setmetatable(
	{ AnimationStudio = setmetatable({}, {
		__index = function(_, key)
			return key
		end,
	}) },
	{
		__index = function(_, key)
			return key
		end,
	}
)
local function load(name)
	if modules[name] then
		return modules[name]
	end
	local editor = table.find({ 'App', 'Canvas', 'CameraEditor', 'Keyframes', 'Timeline' }, name)
	local env = {
		script = { Parent = parent },
		require = nil,
		game = {
			GetService = function(_, n)
				return services[n] or {}
			end,
		},
		Instance = { new = object },
		workspace = {},
	}
	env.require = function(id)
		return if id == parent.AnimationStudio then modules.Runtime else load(id)
	end
	for _, key in { 'Vector2', 'Vector3', 'CFrame', 'Color3', 'UDim', 'UDim2', 'NumberRange', 'Enum' } do
		env[key] = r[key]
	end
	local result = luau.load(
		fs.readFile('roblox/' .. (editor and 'editor/' or 'runtime/') .. name .. '.luau'),
		{ environment = env, debugName = name }
	)()
	modules[name] = result
	return result
end
local Value, Evaluate, Keyframes, Schema = load('Value'), load('Evaluate'), load('Keyframes'), load('Schema')
local assertions = 0
local function near(a, b, tolerance)
	assertions += 1
	assert(math.abs(a - b) < (tolerance or 1e-5), string.format('%g != %g', a, b))
end
local function scalar()
	return {
		id = 't',
		name = 'Value',
		kind = 'Property',
		valueType = 'number',
		property = 'Transparency',
		binding = 'Target',
		context = 'Both',
		keys = {
			{ id = 'a', time = 0, value = { 0 }, interpolation = 'Linear' },
			{ id = 'b', time = 2, value = { 10 }, interpolation = 'Linear' },
			{ id = 'c', time = 4, value = { 4 } },
		},
	}
end
for _, which in { 'In', 'Out', 'Both' } do
	for index = 1, 3 do
		local track = scalar()
		local key = track.keys[index]
		local beforeIn, beforeOut =
			Keyframes.velocity(track, key, 'in', 1), Keyframes.velocity(track, key, 'out', 1)
		Keyframes.ease(track, { [key.id] = true }, which)
		local expected = if which == 'Both'
			then 'EaseBoth'
			elseif which == 'In' and index > 1 then (index == 3 and 'EaseBoth' or 'EaseIn')
			elseif which == 'Out' and index < 3 then (index == 1 and 'EaseBoth' or 'EaseOut')
			else 'Linear'
		assert(Keyframes.shape(track, key) == expected, 'Easing must change the actual key glyph')
		if index > 1 then
			near(Keyframes.velocity(track, key, 'in', 1), which == 'Out' and beforeIn or 0)
		end
		if index < 3 then
			near(Keyframes.velocity(track, key, 'out', 1), which == 'In' and beforeOut or 0)
		end
		if which ~= 'Out' and index > 1 then
			near(Keyframes.velocity(track, track.keys[index - 1], 'out', 1), index == 2 and 5 or -3)
		end
		if which ~= 'In' and index < 3 then
			near(Keyframes.velocity(track, track.keys[index + 1], 'in', 1), index == 1 and 5 or -3)
		end
	end
end
local track = scalar()
for _, preset in Keyframes.presets do
	local t = scalar()
	Keyframes.preset(t, { a = true, b = true }, preset.id)
	near(t.keys[1].time, 0)
	near(t.keys[2].value[1], 10)
	near(Keyframes.velocity(t, t.keys[2], 'out', 1), -3)
	for sample = 0, 40 do
		local values = Evaluate.components(t, sample / 20, 1)
		assert(values[1] >= -1e-6 and values[1] <= 10 + 1e-6, 'A basic preset must not overshoot')
	end
end
local quadratic, cubic, strong, smooth = scalar(), scalar(), scalar(), scalar()
Keyframes.preset(quadratic, { a = true, b = true }, 'QuadIn')
Keyframes.preset(cubic, { a = true, b = true }, 'CubicIn')
Keyframes.preset(strong, { a = true, b = true }, 'Strong')
Keyframes.preset(smooth, { a = true, b = true }, 'Smooth')
near(Evaluate.components(quadratic, 1, 1)[1], 2.5)
near(Evaluate.components(cubic, 1, 1)[1], 1.25)
local middleSpeed = select(2, Evaluate.components(strong, 1, 1))[1]
near(middleSpeed, 10, 0.002)
assert(middleSpeed > select(2, Evaluate.components(smooth, 1, 1))[1])
for sample = 0, 100 do
	assert(select(2, Evaluate.components(strong, sample / 50, 1))[1] <= middleSpeed + 1e-6)
end
local opposite = 1 / 3
strong.keys[1].outInfluence = opposite
local bound = Keyframes.dragInfluence(strong, strong.keys[2], 'in', 100, false)
assert(bound > 0 and bound < 1 and bound + opposite <= 1)
near(strong.keys[1].outInfluence, opposite)
near(Keyframes.dragInfluence(strong, strong.keys[2], 'in', -100, false), 0)
Keyframes.setVelocity(strong, strong.keys[2], 'in', 1, nil, 0, false)
near(strong.keys[2].inInfluence, 0)
strong.keys[1].outInfluence = 0
near(Keyframes.dragInfluence(strong, strong.keys[2], 'in', 100, false), 1)
Keyframes.setVelocity(strong, strong.keys[2], 'in', 1, nil, 1, false)
near(strong.keys[2].inInfluence, 1)
assert(#Keyframes.presetSegments(strong, { c = true }) == 1)
track.keys = { track.keys[1] }
Keyframes.ease(track, { a = true }, 'Both')
assert(Keyframes.shape(track, track.keys[1]) == 'EaseBoth', 'F9 must also show an eased single-key track')
track = scalar()
track.keys[1].outInfluence = 0.9
Keyframes.ease(track, { b = true }, 'In')
near(track.keys[2].inInfluence, 1 / 3)
assert(track.keys[1].outInfluence + track.keys[2].inInfluence <= 1.00000001)
track = scalar()
Keyframes.ease(track, { a = true, b = true }, 'Both')
near(Keyframes.velocity(track, track.keys[1], 'out', 1), 0)
near(Keyframes.velocity(track, track.keys[2], 'in', 1), 0)
near(select(2, Evaluate.components(track, 1, 1))[1], 7.5)
Keyframes.setVelocity(track, track.keys[2], 'in', 1, 4, 0.4, false)
near(Keyframes.velocity(track, track.keys[2], 'in', 1), 4)
near(Keyframes.velocity(track, track.keys[2], 'out', 1), 0)
Keyframes.setVelocity(track, track.keys[2], 'in', 1, 3, 0.4, true)
near(Keyframes.velocity(track, track.keys[2], 'out', 1), 3)
local spatial = {
	kind = 'Property',
	valueType = 'Vector3',
	spatial = true,
	keys = {
		{ id = 'a', time = 0, value = { 0, 0, 0 }, interpolation = 'Linear', pathOut = { 10, 15, 0 } },
		{ id = 'b', time = 3, value = { 12, 0, 0 }, pathIn = { -10, 15, 0 } },
	},
}
local geometry = Value.copy(spatial)
Keyframes.ease(spatial, { a = true, b = true }, 'Both')
near(spatial.keys[1].pathOut[2], geometry.keys[1].pathOut[2])
near(spatial.keys[2].pathIn[2], geometry.keys[2].pathIn[2])
local pathPreset = Value.copy(spatial)
Keyframes.preset(pathPreset, { a = true, b = true }, 'Strong')
near(pathPreset.keys[1].pathOut[2], geometry.keys[1].pathOut[2])
near(pathPreset.keys[2].pathIn[2], geometry.keys[2].pathIn[2])
near(
	select(3, Evaluate.components(pathPreset, 1.5, 1)),
	2 * Evaluate.arc(pathPreset, pathPreset.keys[1], pathPreset.keys[2]).length / 3,
	0.003
)
local travelled, integral, last, previousSpeed = 0, 0, nil, nil
for i = 0, 1500 do
	local time = 3 * i / 1500
	local values, _, speed = Evaluate.components(spatial, time, 1)
	if last then
		travelled += r.Vector3.new(values[1] - last[1], values[2] - last[2], values[3] - last[3]).Magnitude
		integral += (speed + previousSpeed) * 0.5 * 3 / 1500
	end
	last, previousSpeed = values, speed
end
near(travelled, integral, 0.015)
near(integral, Evaluate.arc(spatial, spatial.keys[1], spatial.keys[2]).length, 0.001)

local App = load('App')
local clip = Schema.clip('Fixture', 'clip')
clip.tracks = { scalar() }
local app = setmetatable({
	clips = { clip },
	clipIndex = 1,
	trackId = 't',
	selected = { b = true },
	time = 1,
	listeners = {},
	view = 'Speed Graph',
	component = 1,
	snap = true,
	zoom = 100,
	offset = 0,
	cameras = { returnView = function() end },
	clipboard = {},
	watch = function() end,
}, App)
function app:stop()
	self.player = nil
	self:emit('time')
end
function app:seek(time)
	self.time = time
	self.player = self.player
		or {
			clip = self:clip(),
			clips = {},
			playing = false,
			Resume = function(self)
				self.playing = true
			end,
			Pause = function(self)
				self.playing = false
			end,
		}
	local track = self:track()
	local values = track and track.valueType and Evaluate.components(track, time)
	self.sceneValue = values and values[1] or 0
	self:emit('time')
end
-- Use actual renderer and hit tests, without native GUI or Studio.
local Canvas = load('Canvas')
local canvas = Canvas.new(object('Frame'), app)
local function speedY(value)
	local g = canvas.graph
	return g.bottom - (value - g.min) / (g.max - g.min) * (g.bottom - g.top)
end
local pointer = r.Vector2.zero
canvas.mouse = function()
	return pointer
end
local incoming
for _, hit in canvas.hits do
	if hit.data.kind == 'handle' and hit.data.key.id == 'b' and hit.data.side == 'in' then
		incoming = hit
	end
end
assert(incoming)
near(incoming.y, speedY(5))
-- Default Speed Y lock ignores vertical-only drags, without a draft or Undo.
pointer = r.Vector2.new(incoming.x, incoming.y)
canvas:begin()
pointer += r.Vector2.new(0, -80)
canvas:move()
assert(not app.draft and storage.saves == 0 and history.commits == 0)
near(Keyframes.velocity(app:track(), app:track().keys[2], 'in', 1), 5)
canvas:finish()
local lockedCopy = Value.copy(app:clip())
local lockedDrag = { kind = 'handle', hit = { track = app:track(), key = app:track().keys[2], side = 'in' } }
canvas:applyGraphDrag(lockedCopy, lockedDrag, r.Vector2.new(-10000, -10000))
near(Keyframes.velocity(lockedCopy.tracks[1], lockedCopy.tracks[1].keys[2], 'in', 1), 5)
near(lockedCopy.tracks[1].keys[1].outInfluence or 1 / 3, 1 / 3)
assert(lockedCopy.tracks[1].keys[2].inInfluence < 1)
lockedCopy = Value.copy(app:clip())
canvas:applyGraphDrag(
	lockedCopy,
	{ kind = 'graphKey', hit = lockedDrag.hit },
	r.Vector2.new(canvas:x(2), -10000)
)
near(Keyframes.velocity(lockedCopy.tracks[1], lockedCopy.tracks[1].keys[2], 'in', 1), 5)
app.speedLocked = false -- The existing Free-mode regression tests remain in force.
-- At the last key the graph shows its incoming derivative, rather than zero.
local lastKey
for _, hit in canvas.hits do
	if hit.data.kind == 'graphKey' and hit.data.key.id == 'c' then
		lastKey = hit
	end
end
near(lastKey.y, speedY(-3))
local allocated = created
canvas:render()
canvas:render()
assert(created == allocated, 'Stable renders must reuse drawing objects')
pointer = r.Vector2.new(incoming.x, incoming.y)
canvas:begin()
local beforeFit = Value.copy(canvas.graph)
pointer = r.Vector2.new(canvas:x(2) - app.zoom * 0.5, speedY(2))
canvas:move()
near(app:track().keys[2].inSlope[1], 2)
near(app.clips[1].tracks[1].keys[2].time, 2)
assert(
	not app.clips[1].tracks[1].keys[2].inSlope and storage.saves == 0,
	'Dragging must not mutate persisted data'
)
assert(canvas.graph.max ~= beforeFit.max, 'A live speed handle must refit the vertical scale')
local liveSpeed = app:track().keys[2].inSlope[1]
pointer += r.Vector2.new(-12, 0)
canvas:move()
near(app:track().keys[2].inSlope[1], liveSpeed)
local stableFit = Value.copy(canvas.graph)
canvas:move()
near(app:track().keys[2].inSlope[1], liveSpeed)
near(canvas.graph.max, stableFit.max)
near(app.offset, 0)
near(app.zoom, 100)
local draftValue = Evaluate.components(app:track(), 1)[1]
near(app.sceneValue, draftValue)
canvas:finish()
assert(storage.saves == 1 and history.commits == 1 and not app.draft, 'A gesture must commit exactly once')
near(app:track().keys[2].inSlope[1], 2)
-- Direct speed keys and live yellow handles stop at the zero line.
local copied = Value.copy(app:clip())
local graphDrag = {
	kind = 'graphKey',
	hit = { track = app:track(), key = app:track().keys[2], side = 'in' },
}
canvas:applyGraphDrag(copied, graphDrag, r.Vector2.new(canvas:x(2), canvas.graph.bottom + 90))
near(copied.tracks[1].keys[2].inSlope[1], 0)
for _, hit in canvas.hits do
	if hit.data.kind == 'handle' and hit.data.key.id == 'b' and hit.data.side == 'in' then
		incoming = hit
	end
end
pointer = r.Vector2.new(incoming.x, incoming.y)
canvas:begin()
pointer = r.Vector2.new(incoming.x, canvas.graph.bottom + 100)
canvas:move()
near(app:track().keys[2].inSlope[1], 0)
pointer -= r.Vector2.new(0, 10)
canvas:move()
near(app:track().keys[2].inSlope[1], 0)
canvas:cancel()
assert(storage.saves == 1 and history.commits == 1)
-- The same ordinate is still valid in Value Graph; the restriction is a speed edit rule.
app.view = 'Value Graph'
canvas:render()
copied = Value.copy(app:clip())
canvas:applyGraphDrag(copied, graphDrag, r.Vector2.new(canvas:x(2), canvas.graph.bottom + 90))
assert(copied.tracks[1].keys[2].value[1] < canvas.graph.min)
app.view = 'Speed Graph'
canvas:render()
-- Both Ctrl keys zoom around unsnapped time. Zooming never moves or edits keys.
pointer = r.Vector2.new(487, 200)
app.zoom, app.offset = 250, 0.3
for _, keyCode in { r.Enum.KeyCode.LeftControl, r.Enum.KeyCode.RightControl } do
	input.down[keyCode] = true
	local anchorTime = app.offset + (pointer.X - 240) / app.zoom
	canvas.root.InputChanged:fire({
		UserInputType = r.Enum.UserInputType.MouseWheel,
		Position = r.Vector3.new(0, 0, 1),
	})
	near(app.offset + (pointer.X - 240) / app.zoom, anchorTime)
	canvas.root.InputChanged:fire({
		UserInputType = r.Enum.UserInputType.MouseWheel,
		Position = r.Vector3.new(0, 0, -1),
	})
	near(app.offset + (pointer.X - 240) / app.zoom, anchorTime)
	input.down[keyCode] = nil
end
-- MMB pans only while held, including outside the canvas, with no draft or Undo.
app.offset = 1
local timeBeforePan = app.time
local press = object('InputObject')
press.UserInputType = r.Enum.UserInputType.MouseButton3
press.UserInputState = r.Enum.UserInputState.Begin
canvas.root.InputBegan:fire(press)
assert(canvas.drag and canvas.drag.kind == 'pan')
pointer += r.Vector2.new(-50, 0)
run.Heartbeat:fire()
near(app.offset, 1 + 50 / app.zoom)
assert(not app.draft and app.time == timeBeforePan and storage.saves == 1 and history.commits == 1)
canvas.root.InputEnded:fire({ UserInputType = r.Enum.UserInputType.MouseButton1 })
assert(canvas.drag, 'Releasing another button must not end an MMB pan')
press.UserInputState = r.Enum.UserInputState.End
press:GetPropertyChangedSignal('UserInputState'):fire()
assert(not canvas.drag and not canvas.pressInput)
local stoppedOffset = app.offset
pointer += r.Vector2.new(-100, 0)
run.Heartbeat:fire()
near(app.offset, stoppedOffset)
canvas.root.InputBegan:fire(press)
canvas:cancel()
assert(not canvas.drag and not app.draft and storage.saves == 1 and history.commits == 1)
app.offset, app.zoom = 0, 100
canvas:render()
-- Compact uses the same coordinate mapping/hit tests, with room for keys in a low dock.
local originalSize, originalView = canvas.root.AbsoluteSize, app.view
local compactSaves = storage.saves
canvas.compact = true
canvas.root.AbsoluteSize = r.Vector2.new(560, 112)
canvas:fit()
near(canvas:left(), 180)
near(canvas:ruler(), 24)
near(canvas:timeAt(canvas:x(2)), 2)
assert(canvas.graph.bottom > canvas.graph.top)
app.view = 'Dope Sheet'
canvas:render()
local compactKeys = 0
for _, hit in canvas.hits do
	if hit.data.kind == 'key' then
		compactKeys += 1
		assert(hit.x >= 180 and hit.x <= 550 and hit.y >= 24 and hit.y <= 100)
	end
end
assert(compactKeys == 3 and storage.saves == compactSaves)
canvas.compact = false
canvas.root.AbsoluteSize, app.view = originalSize, originalView
app.offset, app.zoom = 0, 100
canvas:render()
-- Cancellation restores the previous curve and preview state without a save.
app.player.playing = true
canvas:render()
for _, hit in canvas.hits do
	if hit.data.kind == 'handle' and hit.data.key.id == 'b' and hit.data.side == 'in' then
		incoming = hit
	end
end
pointer = r.Vector2.new(incoming.x, incoming.y)
canvas:begin()
pointer = pointer + r.Vector2.new(12, -30)
canvas:move()
assert(app.draft and not app.player.playing)
canvas:cancel()
assert(not app.draft and app.player.playing and storage.saves == 1 and history.commits == 1)
near(app:track().keys[2].inSlope[1], 2)
-- Delete the final keys, then the final key of an event track, through production App.
local savesBeforePreset, undoBeforePreset = storage.saves, history.commits
app.selected = { a = true, b = true }
app:applyPreset('Strong')
assert(storage.saves == savesBeforePreset + 1 and history.commits == undoBeforePreset + 1)
near(Keyframes.velocity(app:track(), app:track().keys[2], 'in', 1), 0)
local savedClip = app.clips[1]
local pathClip = Schema.clip('Path draft', 'path-draft')
pathClip.tracks = { Value.copy(spatial) }
pathClip.tracks[1].id = 't'
pathClip.tracks[1].name = 'Path'
local originalLength =
	Evaluate.arc(pathClip.tracks[1], pathClip.tracks[1].keys[1], pathClip.tracks[1].keys[2]).length
app.clips[1] = pathClip
app:beginDraft()
app:updateDraft(function(draft)
	local t = draft.tracks[1]
	Evaluate.arc(t, t.keys[1], t.keys[2]) -- populate the old geometry's cache during the gesture
	t.keys[1].pathOut[2] += 20
end)
local changed = app:track()
assert(
	Evaluate.arc(changed, changed.keys[1], changed.keys[2]).length > originalLength + 2,
	'Spatial draft used stale arc geometry'
)
near(pathClip.tracks[1].keys[1].pathOut[2], spatial.keys[1].pathOut[2])
app:endDraft(false)
app.clips[1] = savedClip
app.selected = { a = true, b = true, c = true }
app:deleteKeys()
assert(#app:track().keys == 0 and next(app.selected) == nil)
app.clips[1].tracks = {
	{
		id = 'e',
		name = 'Event',
		kind = 'Event',
		context = 'Both',
		keys = { { id = 'event', time = 0, name = 'Hi' } },
	},
}
app.selected = { event = true }
app:deleteKeys()
assert(#app.clips[1].tracks[1].keys == 0)
local CameraEditor = load('CameraEditor')
local cameras = CameraEditor.new()
local enumerations = 0
function cameras:list()
	enumerations += 1
	return {}
end
cameras:setVisible(true)
local overlay = object('LineHandleAdornment')
overlay.Parent = cameras.overlays
cameras:setVisible(false)
assert(#cameras.overlays:GetChildren() == 0)
local before = enumerations
cameras:refresh()
cameras:path({ kind = 'Property', valueType = 'CFrame', keys = { {}, {} } }, {})
run.Heartbeat:fire()
assert(
	enumerations == before and #cameras.overlays:GetChildren() == 0,
	'Hidden callbacks must not recreate overlays'
)
cameras:setVisible(true)
assert(enumerations == before + 1)
-- Exercise the production close-window coordinator, including an unfinished draft.
local shownMenu, invoked
local uiEnv = {
	script = { Parent = parent },
	game = {
		GetService = function(_, n)
			return services[n] or {}
		end,
	},
	require = function(id)
		if id == 'Commands' then
			return { labels = setmetatable({}, {
				__index = function(_, id)
					return id
				end,
			}) }
		end
		if id == 'Controls' then
			return {
				menu = function(_, _, entries)
					shownMenu = entries
				end,
			}
		end
		return load(id)
	end,
	Vector2 = r.Vector2,
}
local UI = luau.load(fs.readFile('roblox/editor/UI.luau'), { environment = uiEnv, debugName = 'UI' })()
local releases = 0
local ui = setmetatable({
	app = app,
	canvas = canvas,
	root = object('Frame'),
	widget = { Enabled = false },
	toggle = { SetActive = function() end },
	commands = {
		setFocused = function()
			releases += 1
		end,
		allowed = function(_, id)
			return id ~= 'Ease'
		end,
		run = function(_, id)
			invoked = id
		end,
	},
	renderInspector = function() end,
}, UI)
app.clips[1] = Schema.clip('Context menu', 'context')
app.clips[1].tracks = { scalar() }
app.trackId = 't'
app.selected = { a = true, b = true }
ui:keyMenu(r.Vector2.zero, { track = app:track(), key = app:track().keys[2] })
assert(app.selected.a and app.selected.b, 'Right-clicking a selected key must retain the group')
shownMenu[1][2]()
assert(
	invoked == 'Copy' and shownMenu[8][4],
	'The menu must dispatch shared commands and disable unsupported actions'
)
ui:keyMenu(r.Vector2.zero, { track = app:track(), key = app:track().keys[3] })
assert(
	app.selected.c and not app.selected.a and not app.selected.b,
	'Right-clicking a new key must select it'
)
local otherTrack = scalar()
otherTrack.id, otherTrack.name = 'other', 'Other track'
table.insert(app:clip().tracks, otherTrack)
ui:trackMenu(r.Vector2.zero, { kind = 'track', track = otherTrack })
assert(app.trackId == 'other' and shownMenu[1][1] == 'Delete Track', 'Track menu must target the clicked row')
shownMenu[1][2]()
assert(#app:clip().tracks == 1 and app:track().id == 't', 'Track menu must delete only its target')
local oldMouse, oldHits = canvas.mouse, canvas.hits
local routedTrack
app.requestTrackMenu = function(_, hit)
	routedTrack = hit.track
end
canvas.mouse = function()
	return r.Vector2.new(70, 40)
end
canvas.hits = { { rect = { 56, 30, 100, 24 }, data = { kind = 'track', track = app:track() } } }
canvas:contextMenu()
assert(routedTrack == app:track(), 'Right-clicking a track name must open its track menu')
canvas.mouse, canvas.hits = oldMouse, oldHits
-- Duration-backed animation clips expose a real end handle without loading a second clip.
local savedClips, savedView, savedSelected, savedTrackId = app.clips, app.view, app.selected, app.trackId
local mediaClip = Schema.clip('Animation segment', 'segment')
mediaClip.tracks = {
	{
		id = 'animation',
		name = 'Rig · Animation',
		kind = 'Animation',
		context = 'Both',
		binding = 'Rig',
		keys = { { id = 'asset', time = 1, duration = 2, assetId = 'rbxassetid://507777826' } },
	},
}
app.clips, app.clipIndex, app.trackId, app.selected = { mediaClip }, 1, 'animation', { asset = true }
app.view, app.zoom, app.offset = 'Dope Sheet', 100, 0
canvas:render()
local ending
for _, hit in canvas.hits do
	if hit.data.kind == 'mediaEnd' then
		ending = hit
	end
end
assert(ending and math.abs(ending.x - canvas:x(3)) < 0.001, 'Animation must expose its duration endpoint')
pointer = r.Vector2.new(ending.x, ending.y)
canvas:begin()
pointer += r.Vector2.new(100, 0)
canvas:move()
canvas:finish()
near(app:track().keys[1].duration, 3)
assert(
	#app:track().keys == 1 and app:track().keys[1].time == 1,
	'Resizing an animation must change its duration without adding or moving a playback key'
)
app.player.playing = true
app:settings(5, 30, true)
assert(app.player.playing and app:clip().loop, 'Toggling loop during Play must keep playback running')
app.clips, app.view, app.selected, app.trackId = savedClips, savedView, savedSelected, savedTrackId
canvas:render()
app.cameras = cameras
cameras.app = app
app:beginDraft()
assert(app.draft and app.player)
local oldSaves = storage.saves
ui:setVisible(false)
assert(not app.draft and not app.player and not app.visible and releases == 1)
assert(storage.saves == oldSaves and #cameras.overlays:GetChildren() == 0)
cameras:refresh()
cameras:step()
assert(#cameras.overlays:GetChildren() == 0)
cameras:Destroy()
canvas:Destroy()

-- Real runtime with modeled targets: parity, event boundaries, media suppression and camera restoration.
local target = { Transparency = 13 }
local current = {
	Parent = true,
	CFrame = r.CFrame.new(-5, 2, 0),
	Focus = r.CFrame.identity,
	FieldOfView = 60,
	FieldOfViewMode = r.Enum.FieldOfViewMode.Vertical,
	CameraType = r.Enum.CameraType.Custom,
}
local initialFrame = current.CFrame
local function shot(x, fov)
	return {
		CFrame = r.CFrame.new(x, 0, 0),
		FieldOfView = fov,
		IsA = function(_, class)
			return class == 'Camera'
		end,
		GetAttribute = function()
			return nil
		end,
		FindFirstChild = function()
			return nil
		end,
	}
end
local runtimeEnv = {
	script = setmetatable({}, {
		__index = function(_, key)
			return key
		end,
	}),
	game = {
		GetService = function(_, name)
			return services[name] or {}
		end,
	},
	workspace = { CurrentCamera = current },
	Enum = r.Enum,
	CFrame = r.CFrame,
	Vector3 = r.Vector3,
	Instance = {
		new = function()
			error('Silent graph preview must not create media')
		end,
	},
	require = function(id)
		if id == 'Targets' then
			return {
				read = function(o, property)
					return o[property]
				end,
				write = function(o, property, value)
					o[property] = value
				end,
			}
		end
		return load(id)
	end,
}
local Player =
	luau.load(fs.readFile('roblox/runtime/init.luau'), { environment = runtimeEnv, debugName = 'Runtime' })()
local runtimeClip = Schema.clip('Runtime', 'runtime')
runtimeClip.tracks = {
	scalar(),
	{
		id = 'markers',
		name = 'Events',
		kind = 'Event',
		context = 'Both',
		keys = {
			{ id = 'm0', time = 0, name = 'Start' },
			{ id = 'm1', time = 1, name = 'One' },
			{ id = 'm2', time = 2, name = 'Two' },
		},
	},
	{
		id = 'sound',
		name = 'Silent sound',
		kind = 'Sound',
		context = 'Client',
		keys = { { id = 's', time = 0, duration = 5, assetId = 'rbxassetid://1' } },
	},
	{
		id = 'shots',
		name = 'Camera cuts',
		kind = 'CameraCut',
		context = 'Client',
		keys = {
			{ id = 'cut1', time = 1, cameraBinding = 'Shot1', blend = 0 },
			{ id = 'cut2', time = 2, cameraBinding = 'Shot2', blend = 1 },
			{ id = 'cut3', time = 4, cameraBinding = 'Shot3', blend = 0 },
		},
	},
}
local bindings = { Target = target, Shot1 = shot(0, 70), Shot2 = shot(10, 90), Shot3 = shot(20, 50) }
local player = Player.new(
	{ runtimeClip },
	bindings,
	{ Preview = true, SilentPreview = true, Context = 'Client' }
)
local markers, errors = {}, 0
player.MarkerReached:Connect(function(name)
	table.insert(markers, name)
end)
player.Error:Connect(function(message)
	errors += 1
	warn(message)
end)
player:Play('Runtime', { Paused = true, ManualStep = true })
for _, time in { 0, 0.5, 1, 1.2, 2, 2.5, 4, 5 } do
	player:Seek(time)
	near(target.Transparency, Evaluate.value(runtimeClip.tracks[1], time))
end
assert(#markers == 0 and errors == 0)
player:Seek(2.5)
near(current.CFrame.Position.X, 5)
near(current.FieldOfView, 80)
player:Seek(4)
near(current.CFrame.Position.X, 20)
player:Seek(0.5)
assert(current.CFrame == initialFrame, 'Seeking before the first shot must restore the camera')
player:Seek(1)
player:Resume()
player:Step(1)
assert(#markers == 1 and markers[1] == 'Two', 'Seek must not replay the marker at the seek destination')
player:Pause()
player:Step(1)
near(player.time, 2)
table.clear(markers)
player:Play('Runtime', { Loop = true, ManualStep = true })
player:Step(12)
assert(#markers == 9, 'Skipped frames must deliver every marker once per pass')
player:Destroy()
near(target.Transparency, 13)
assert(current.CFrame == initialFrame)
local server = Player.new({ runtimeClip }, bindings, { Context = 'Server' })
server:Play('Runtime', { ManualStep = true })
server:Step(5)
near(target.Transparency, 4)
assert(
	current.CFrame == initialFrame and not server.playing,
	'Server tracks must not control client cameras or media'
)
server:Destroy()
print(
	'Graph/editor passed: '
		.. assertions
		.. ' numerical checks; Speed Y lock, bounded Influence, 11 editable presets, middle speed peak, easing glyphs, zero clamp, live Fit, Ctrl zoom, MMB pan, arc integral, pooling, live draft, single Undo, cancel, deletion, close lifecycle, hidden overlays, runtime parity, events, media, cameras, server context'
)
