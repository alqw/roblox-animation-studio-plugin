-- Exercise App's actual failure path using a small in-memory storage/history fixture.
local fs = require('@lune/fs')
local luau = require('@lune/luau')
local roblox = require('@lune/roblox')
local Timeline = require('../roblox/editor/Timeline')
local function copy(v)
	if type(v) ~= 'table' then
		return v
	end
	local out = {}
	for k, value in v do
		out[k] = copy(value)
	end
	return out
end
local history = {}
function history:TryBeginRecording()
	assert(not self.open)
	self.open = 'edit'
	return self.open
end
function history:FinishRecording(id, operation)
	assert(id == self.open)
	self.operation = operation
	self.open = nil
end
local library = { Bindings = { Target = {} }, Parent = 'ReplicatedStorage' }
function library:Clone()
	error('Transactions must not clone the library')
end
function library:Destroy()
	error('Transactions must not destroy the library')
end
local storage = {}
local nextId = 0
function storage.id()
	nextId += 1
	return 'clip-copy-' .. nextId
end
function storage.find()
	return library
end
function storage.save(clips)
	for _, clip in clips do
		for _, track in clip.tracks do
			local last = -math.huge
			for _, key in track.keys do
				assert(key.time > last, 'Keys must have distinct increasing times')
				last = key.time
			end
		end
	end
	storage.saved = copy(clips)
end
local modules = {
	Timeline = Timeline,
	Keyframes = {},
	Storage = storage,
	Value = { copy = copy },
	Evaluate = { invalidate = function() end },
	Runtime = {},
	Curve = {},
	Schema = {},
	Targets = {},
	CameraEditor = {},
}
local parent = setmetatable(
	{ AnimationStudio = setmetatable({}, {
		__index = function(_, name)
			return name
		end,
	}) },
	{
		__index = function(_, name)
			return name
		end,
	}
)
local App = luau.load(fs.readFile('roblox/editor/App.luau'), {
	debugName = 'App',
	environment = {
		script = { Parent = parent },
		require = function(id)
			if id == parent.AnimationStudio then
				return modules.Runtime
			end
			return assert(modules[id], id)
		end,
		game = {
			GetService = function(_, name)
				return if name == 'ChangeHistoryService'
					then history
					elseif name == 'RunService' then {
						IsEdit = function()
							return true
						end,
					}
					else {}
			end,
		},
		Enum = roblox.Enum,
	},
})()
local app = setmetatable({
	clips = {
		{
			name = 'Regression',
			duration = 5,
			fps = 30,
			tracks = {
				{
					id = 't',
					keys = { { id = 'a', time = 0 }, { id = 'b', time = 1 }, { id = 'c', time = 2 } },
				},
			},
		},
	},
	clipIndex = 1,
	trackId = 't',
	time = 0,
	snap = true,
	selected = { b = true },
	listeners = {},
	cameras = { returnView = function() end },
	stop = function() end,
	watch = function() end,
	guard = function(self, fn)
		local ok, err = pcall(fn)
		self.lastError = err
		return ok
	end,
}, App)
assert(app:moveKeys(1))
assert(
	#app:track().keys == 2 and app:track().keys[2].id == 'b',
	'Occupied time should replace the existing key'
)
assert(history.operation == roblox.Enum.FinishRecordingOperation.Commit and not history.open)
local binding = library.Bindings.Target
local saved = copy(storage.saved)
assert(not app:edit('Invalid edit', function()
	app:track().keys[2].time = 0
	app.clipIndex = 99
	app.selected = {}
end))
assert(
	app.lastError:find('distinct increasing times', 1, true),
	'Failure case did not reproduce the reported schema error'
)
assert(
	history.operation == roblox.Enum.FinishRecordingOperation.Cancel and not history.open,
	'Failed transaction must close and cancel its recording'
)
assert(
	not app.evaluating and app.clipIndex == 1 and app.selected.b,
	'Editor state must recover after the failure'
)
assert(
	library.Parent == 'ReplicatedStorage' and library.Bindings.Target == binding,
	'Library and ObjectValue identities must survive'
)
assert(
	storage.saved[1].tracks[1].keys[2].time == saved[1].tracks[1].keys[2].time,
	'Invalid data must not be saved'
)
assert(app:moveKeys(-100))
assert(
	app:track().keys[1].id == 'b' and app:track().keys[1].time == 0,
	'Editing must continue after the error'
)
assert(app:renameClip('Renamed') and app:clip().name == 'Renamed')
local sourceClip = app:clip()
assert(app:duplicateClip() and #app.clips == 2 and app:clip().name == 'Renamed Copy')
assert(
	app:clip() ~= sourceClip and app:track() ~= sourceClip.tracks[1],
	'Duplicating a clip must copy its data'
)
assert(
	app:deleteTrack(app.trackId) and #app:clip().tracks == 0,
	'Delete Track must remove the selected track'
)
assert(app:deleteClip() and #app.clips == 1 and app:clip() == sourceClip)
assert(app:deleteClip() and #app.clips == 0 and app:clip() == nil, 'Deleting the final animation must work')
assert(
	library.Bindings.Target == binding and library.Parent == 'ReplicatedStorage',
	'Clip deletion must preserve the library and bindings'
)
print(
	'Editor transaction passed: rollback, binding identity, subsequent edits, rename, duplicate, delete track and delete final animation'
)
