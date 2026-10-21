-- Regression tests for widget-local scrubbing, focus-owned commands and duplicate delivery.
-- No Studio process, native input, DataModel or operating-system automation is used.
local fs = require('@lune/fs')
local luau = require('@lune/luau')
local roblox = require('@lune/roblox')
local Timeline = require('../roblox/editor/Timeline')
local Enum, Vector2 = roblox.Enum, roblox.Vector2
local function signal()
	local s = { listeners = {} }
	function s:Connect(fn)
		local c = { Connected = true, fn = fn }
		function c:Disconnect()
			self.Connected = false
		end
		table.insert(self.listeners, c)
		return c
	end
	function s:fire(...)
		for _, c in table.clone(self.listeners) do
			if c.Connected then
				c.fn(...)
			end
		end
	end
	return s
end
local function object(class)
	local o = {
		ClassName = class or 'Frame',
		AbsoluteSize = Vector2.new(1000, 400),
		AbsolutePosition = Vector2.zero,
		signals = {},
	}
	for _, name in
		{
			'InputBegan',
			'InputChanged',
			'InputEnded',
			'Move',
			'Button1Down',
			'Deactivation',
			'Triggered',
			'WindowFocused',
			'WindowFocusReleased',
			'Activated',
		}
	do
		o[name] = signal()
	end
	function o:GetPropertyChangedSignal(name)
		self.signals[name] = self.signals[name] or signal()
		return self.signals[name]
	end
	function o:IsA(className)
		return self.ClassName == className
			or (className == 'GuiObject' and (self.ClassName == 'Frame' or self.ClassName == 'TextButton'))
	end
	function o:GetChildren()
		return {}
	end
	function o:FindFirstChild()
		return nil
	end
	function o:Destroy()
		self.destroyed = true
	end
	return o
end
local input = object()
input.WindowFocusReleased = signal()
local held, focused = {}, nil
function input:IsKeyDown(key)
	return held[key.Name] == true
end
function input:GetFocusedTextBox()
	return focused
end
local run = {
	Heartbeat = signal(),
	IsEdit = function()
		return true
	end,
}
local actions = {}
function actions:BindActionAtPriority(name, fn, _, priority)
	self[name] = { callback = fn, priority = priority }
end
function actions:UnbindAction(name)
	self[name] = nil
end
local services = { UserInputService = input, RunService = run, ContextActionService = actions }
local function copy(v)
	if type(v) ~= 'table' then
		return v
	end
	local out = {}
	for k, child in v do
		out[k] = copy(child)
	end
	return out
end
local modules = {
	Timeline = Timeline,
	Keyframes = {
		numeric = function(t)
			return t.kind == 'Property'
		end,
	},
	Curve = {},
	Evaluate = {},
	Value = { copy = copy },
	Storage = {
		id = function()
			return 'input-regression'
		end,
	},
	Targets = {},
	Gizmo = {
		new = function()
			return { Destroy = function() end, hit = function() end }
		end,
	},
}
local function load(name)
	local env = {
		game = {
			GetService = function(_, service)
				return services[service] or {}
			end,
		},
		script = {
			Parent = setmetatable({
				AnimationStudio = {
					Curve = 'Curve',
					Value = 'Value',
					Evaluate = 'Evaluate',
					Targets = 'Targets',
				},
			}, {
				__index = function(_, key)
					return key
				end,
			}),
		},
		require = function(id)
			return assert(modules[id], id)
		end,
		Instance = {
			new = function(class)
				return object(class)
			end,
		},
		Enum = Enum,
		Vector2 = Vector2,
		Vector3 = roblox.Vector3,
		Color3 = roblox.Color3,
		UDim2 = roblox.UDim2,
		UDim = roblox.UDim,
	}
	return luau.load(
		fs.readFile('roblox/editor/' .. name .. '.luau'),
		{ environment = env, debugName = name }
	)()
end
local app = {
	time = 0,
	zoom = 100,
	offset = 0,
	snap = true,
	selected = {},
	listeners = {},
	seeks = {},
	view = 'Dope Sheet',
	cameras = {},
}
local clip = {
	duration = 5,
	fps = 30,
	tracks = { { id = 't', keys = { { id = 'a', time = 0 }, { id = 'b', time = 2 } } } },
}
function app:clip()
	return clip
end
function app:onChange(fn)
	table.insert(self.listeners, fn)
end
function app:emit(kind)
	for _, fn in self.listeners do
		fn(kind)
	end
end
function app:seek(time)
	self.time = time
	table.insert(self.seeks, time)
	self:emit('time')
end
function app:message(value)
	self.status = value
end
function app:endDraft() end
function app:guard(fn)
	return pcall(fn)
end
local pointer = Vector2.new(350, 10)
app.widget = {
	GetRelativeMousePosition = function()
		return pointer
	end,
}
local Canvas = load('Canvas')
Canvas.render = function() end -- Rendering is separately compiled; exercise the production event subscriptions.
local canvas = Canvas.new(object(), app)
local function press()
	local o = object()
	o.UserInputType = Enum.UserInputType.MouseButton1
	o.UserInputState = Enum.UserInputState.Begin
	return o
end
local function close(a, b)
	assert(math.abs(a - b) < 1e-6, tostring(a) .. ' != ' .. tostring(b))
end
local mouse = press()
canvas.root.InputBegan:fire(mouse)
assert(canvas.drag.kind == 'scrub')
close(app.time, 1.1)
pointer = Vector2.new(390, 10)
run.Heartbeat:fire()
close(app.time, 1.5)
pointer = Vector2.new(420, 10)
canvas.root.InputChanged:fire({ UserInputType = Enum.UserInputType.MouseMovement })
run.Heartbeat:fire()
close(app.time, 1.8)
pointer = Vector2.new(443, 10)
mouse.UserInputState = Enum.UserInputState.End
mouse:GetPropertyChangedSignal('UserInputState'):fire()
close(app.time, 2) -- Final release position magnetically snaps to the other key.
assert(not canvas.drag and not canvas.pressInput)
pointer = Vector2.new(480, 10)
run.Heartbeat:fire()
close(app.time, 2)
app.snap = false
pointer = Vector2.new(353, 10)
mouse = press()
canvas.head.InputBegan:fire(mouse)
run.Heartbeat:fire()
close(app.time, 1.13)
pointer = Vector2.new(374, 10)
run.Heartbeat:fire()
close(app.time, 1.34)
canvas.root.InputEnded:fire(mouse)
assert(not canvas.drag)
pointer = Vector2.new(canvas:x(app.time), 180)
canvas.root.InputBegan:fire(press())
assert(canvas.drag.kind == 'scrub', 'The playhead line must also be draggable')
canvas:cancel()
canvas:Destroy()
local headPosition = canvas.head.Position
app:seek(4)
assert(canvas.head.Position == headPosition, 'Closed widgets must ignore delayed time notifications')
local plugin = object()
local registered = {}
function plugin:CreatePluginAction(id)
	local action = object()
	registered[id] = action
	return action
end
local widget = object()
widget.Enabled = true
local ui = { app = app, widget = widget, root = object(), cancels = 0 }
function ui:cancelGesture()
	self.cancels += 1
end
function ui:setTab(tab)
	self.tab = tab
end
app.clipboard = {}
app.selected = { a = true }
clip.tracks[1].kind = 'Property'
function app:track()
	return clip.tracks[1]
end
function app:play()
	self.plays = (self.plays or 0) + 1
end
function app:deleteKeys()
	self.deletes = (self.deletes or 0) + 1
end
function app:ease(which)
	self.eased = which
end
local Commands = load('Commands')
local commands = Commands.new(plugin, ui)
assert(not commands:accepts(), 'Hover alone must not own shortcuts')
widget.WindowFocused:fire()
assert(commands:accepts() and not actions['AnimationStudio.WindowKeys'])
local function key(name)
	local result = object()
	result.KeyCode = Enum.KeyCode[name]
	result.UserInputType = Enum.UserInputType.Keyboard
	result.UserInputState = Enum.UserInputState.Begin
	return result
end
local space = key('Space')
input.InputBegan:fire(space, true)
ui.root.InputBegan:fire(space)
assert(app.plays == 1, 'UIS and Gui input must dispatch once, including processed input')
input.InputEnded:fire(space)
for i = 1, 20 do
	local press = key('Space')
	ui.root.InputBegan:fire(press)
	input.InputBegan:fire(press, true)
	assert(app.plays == i + 1, 'Repeated Space must work without clicking the panel again')
	-- The global UIS release is deliberately absent, matching a docked panel.
	press.UserInputState = Enum.UserInputState.End
	press:GetPropertyChangedSignal('UserInputState'):fire()
end
local localRelease = key('Space')
ui.root.InputBegan:fire(localRelease)
ui.root.InputEnded:fire(localRelease)
assert(not commands.held.Space, 'Local key-up must clear the latch')
local lostRelease = key('Space')
ui.root.InputBegan:fire(lostRelease)
ui.root.InputBegan:fire(key('Space'))
assert(app.plays == 24, 'A fresh input object must recover even after a lost release event')
input.InputBegan:fire(key('Delete'), true)
assert(app.deletes == 1, 'Processed Delete must reach key deletion')
focused = {}
input.InputBegan:fire(key('Backspace'), true)
assert(app.deletes == 1, 'Text fields must keep Space and Backspace')
focused = nil
input.InputBegan:fire(key('F9'), true)
assert(app.eased == 'Both')
input.InputEnded:fire(key('F9'))
held.LeftShift = true
input.InputBegan:fire(key('F9'), true)
assert(app.eased == 'In')
input.InputEnded:fire(key('F9'))
held.LeftControl = true
input.InputBegan:fire(key('F9'), true)
assert(app.eased == 'Out')
held = {}
assert(Commands.resolve('G', false, false) == nil and Commands.resolve('R', false, false) == nil)
assert(Commands.resolve('X', false, true) == nil and Commands.resolve('Z', true, false) == nil)
assert(Commands.resolve('Home', false, false) == 'Start')
assert(Commands.resolve('PageDown', false, true) == 'ForwardTen')
assert(Commands.resolve('A', true, false) == 'SelectAll')
widget.WindowFocusReleased:fire()
assert(not actions['AnimationStudio.WindowKeys'] and ui.cancels == 1)
input.InputBegan:fire(key('Backspace'), true)
assert(app.deletes == 1, 'Viewport shortcuts must remain untouched')
widget.WindowFocused:fire()
widget.Enabled = false
assert(not commands:accepts())
assert(registered['AnimationStudio.Ease'] and not registered['AnimationStudio.Move'])
commands:Destroy()
assert(not actions['AnimationStudio.WindowKeys'])
local Controls = load('Controls')
local activations = 0
local playButton = Controls.button(object(), 'Play', function()
	activations += 1
end)
playButton.Activated:fire(key('Space'))
assert(activations == 0 and not playButton.Selectable, 'Space must not also activate the last clicked button')
playButton.Activated:fire({ UserInputType = Enum.UserInputType.MouseButton1 })
assert(activations == 1, 'Mouse activation must still work')
print(
	'Input passed: 20 repeated Space cycles without global release or refocus; input-object/local releases, lost release recovery, text input, F9 variants, duplicate delivery; no global CAS interception'
)
