local Run = game:GetService('RunService')
local History = game:GetService('ChangeHistoryService')
local Selection = game:GetService('Selection')
local Input = game:GetService('UserInputService')
local Runtime = require(script.Parent.AnimationStudio)
local Curve = require(script.Parent.AnimationStudio.Curve)
local Value = require(script.Parent.AnimationStudio.Value)
local Schema = require(script.Parent.AnimationStudio.Schema)
local Targets = require(script.Parent.AnimationStudio.Targets)
local Evaluate = require(script.Parent.AnimationStudio.Evaluate)
local Storage = require(script.Parent.Storage)
local Timeline = require(script.Parent.Timeline)
local CameraEditor = require(script.Parent.CameraEditor)
local Keyframes = require(script.Parent.Keyframes)
local App = {}
App.__index = App
function App.new(plugin)
	local self = setmetatable({
		plugin = plugin,
		clips = {},
		clipIndex = 1,
		time = 0,
		autoKey = false,
		snap = true,
		speedLocked = true,
		selected = {},
		component = 1,
		view = 'Dope Sheet',
		zoom = 100,
		offset = 0,
		watchers = {},
		listeners = {},
		connections = {},
		status = 'Ready',
		clipboard = {},
		evaluating = false,
		visible = false,
	}, App)
	self.cameras = CameraEditor.new()
	self.cameras.app = self
	local ok, clips = pcall(Storage.load)
	if ok then
		self.clips = clips
		self.trackId = clips[1] and clips[1].tracks[1] and clips[1].tracks[1].id or nil
	else
		self.status = tostring(clips)
	end
	local function historyChanged()
		self.replaying = true
		self.draft = nil
		if self.cancelGesture then
			self.cancelGesture()
		end
		self:stop()
		self.pendingNative = nil
		task.defer(function()
			if self.destroyed then
				return
			end
			local loaded, result = pcall(Storage.load)
			if loaded then
				self.clips = result
				self.clipIndex = math.clamp(self.clipIndex, 1, math.max(1, #result))
			else
				self:message(result)
			end
			Evaluate.invalidate()
			self.replaying = false
			self:watch()
			self.cameras:refresh()
			self:emit()
		end)
	end
	table.insert(self.connections, History.OnUndo:Connect(historyChanged))
	table.insert(self.connections, History.OnRedo:Connect(historyChanged))
	table.insert(
		self.connections,
		Run.Heartbeat:Connect(function(dt)
			if not Run:IsEdit() then
				if self.player then
					self:stop()
				end
				return
			end
			if self.player and self.player.playing then
				self.evaluating = true
				local ok, err = pcall(self.player.Step, self.player, dt)
				self.evaluating = false
				if not ok then
					self:stop()
					self:message(err)
				else
					self.time = self.player.time
					self:emit('time')
				end
			end
			if
				self.pendingNative
				and self.visible
				and not self.draft
				and not self.pathEditing
				and os.clock() - self.pendingNative.last > 0.15
				and not Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
				and (self.previewRecording or not History:IsRecordingInProgress())
			then
				local pending = self.pendingNative
				self.pendingNative = nil
				self:edit('Auto Key', function()
					for trackId, v in pending.values do
						local track = self:track(trackId)
						if track then
							self:putKey(track, v)
						end
					end
				end, nil, true)
			end
		end)
	)
	self:watch()
	return self
end
function App:clip()
	return if self.draft then self.draft.clip else self.clips[self.clipIndex]
end
function App:track(id)
	local clip = self:clip()
	if clip then
		for _, track in clip.tracks do
			if track.id == (id or self.trackId) then
				return track
			end
		end
	end
end
function App:key()
	local track = self:track()
	if track then
		for _, key in track.keys do
			if self.selected[key.id] then
				return key
			end
		end
	end
end
function App:emit(kind)
	if kind ~= 'time' and kind ~= 'status' and kind ~= 'draft' then
		local valid = {}
		local clip = self:clip()
		if clip then
			for _, track in clip.tracks do
				for _, key in track.keys do
					valid[key.id] = true
				end
			end
		end
		for id in self.selected do
			if not valid[id] then
				self.selected[id] = nil
			end
		end
	end
	for _, fn in self.listeners do
		fn(kind)
	end
end
function App:message(value)
	self.status = tostring(value):match('^[^\n]+')
	self:emit('status')
end
function App:onChange(fn)
	table.insert(self.listeners, fn)
end
function App:guard(fn)
	local ok, err = xpcall(fn, debug.traceback)
	if not ok then
		if self.draft then
			self:endDraft(false)
		end
		if self.cancelGesture then
			self.cancelGesture()
		end
		self:stop()
		self:message(err)
		warn('Animation Studio: ' .. err)
	end
	return ok
end
function App:stop()
	self.evaluating = true
	if self.player then
		self.player:Destroy()
		self.player = nil
	end
	if self.previewRecording then
		pcall(function()
			History:FinishRecording(self.previewRecording, Enum.FinishRecordingOperation.Cancel)
		end)
		self.previewRecording = nil
	end
	self.evaluating = false
	self:emit('time')
end
function App:edit(name, fn, resume, append)
	return self:guard(function()
		assert(Run:IsEdit(), 'Stop Play mode before editing')
		assert(not self.draft, 'Finish the current keyframe gesture')
		local wasPreview = self.player ~= nil
		self:stop()
		self.cameras:returnView()
		local copy = Value.copy(self.clips)
		local state = {
			index = self.clipIndex,
			track = self.trackId,
			time = self.time,
			selected = table.clone(self.selected),
		}
		local recordingName = 'AnimationStudioEdit'
		if append then
			local canUndo, previousName = History:GetCanUndo()
			if canUndo then
				recordingName = previousName
			else
				append = false
			end
		end
		local recording = assert(
			History:TryBeginRecording(recordingName, append and recordingName or name),
			'Finish the current Studio edit first'
		)
		self.evaluating = true
		local ok, err = xpcall(function()
			fn()
			Storage.save(self.clips)
		end, debug.traceback)
		if not ok then
			self.clips = copy
			self.clipIndex, self.trackId, self.time, self.selected =
				state.index, state.track, state.time, state.selected
		end
		History:FinishRecording(
			recording,
			if not ok
				then Enum.FinishRecordingOperation.Cancel
				elseif append then Enum.FinishRecordingOperation.Append
				else Enum.FinishRecordingOperation.Commit
		)
		self.evaluating = false
		Evaluate.invalidate()
		self:watch()
		self:emit()
		if not ok then
			error(err)
		end
		if wasPreview and resume ~= false and self:clip() then
			self:seek(self.time)
		end
	end)
end
function App:newClip(name)
	self:edit('New animation clip', function()
		name = name or 'Animation'
		local base = name
		local n = 2
		local function occupied()
			for _, c in self.clips do
				if c.name == name then
					return true
				end
			end
			return false
		end
		while occupied() do
			name = base .. ' ' .. n
			n += 1
		end
		table.insert(self.clips, Schema.clip(name, Storage.id()))
		self.clipIndex = #self.clips
		self.trackId = nil
		self.selected = {}
		self.time = 0
		self.offset = 0
		self.view = 'Dope Sheet'
	end, false)
end
function App:renameClip(name)
	return self:edit('Rename clip', function()
		assert(#name > 0, 'Enter a clip name')
		for _, clip in self.clips do
			assert(clip == self:clip() or clip.name ~= name, 'Clip name already exists')
		end
		self:clip().name = name
	end)
end
function App:duplicateClip()
	return self:edit('Duplicate clip', function()
		local clip = Value.copy(assert(self:clip(), 'Create a clip'))
		clip.id = Storage.id()
		local base = clip.name .. ' Copy'
		clip.name = base
		local n = 2
		local function exists()
			for _, c in self.clips do
				if c.name == clip.name then
					return true
				end
			end
			return false
		end
		while exists() do
			clip.name = base .. ' ' .. n
			n += 1
		end
		table.insert(self.clips, clip)
		self.clipIndex = #self.clips
		self.trackId = clip.tracks[1] and clip.tracks[1].id or nil
		self.selected = {}
		self.time, self.offset = 0, 0
	end, false)
end
function App:deleteClip()
	if not self:clip() then
		return false
	end
	return self:edit('Delete clip', function()
		table.remove(self.clips, self.clipIndex)
		self.clipIndex = math.max(1, math.min(self.clipIndex, #self.clips))
		local clip = self:clip()
		self.trackId = clip and clip.tracks[1] and clip.tracks[1].id or nil
		self.selected = {}
		self.time = 0
		self.offset = 0
	end, false)
end
function App:deleteTrack(id)
	id = id or self.trackId
	if not self:track(id) then
		return false
	end
	return self:edit('Delete track', function()
		local clip = self:clip()
		for i, track in clip.tracks do
			if track.id == id then
				table.remove(clip.tracks, i)
				break
			end
		end
		self.trackId = clip.tracks[1] and clip.tracks[1].id or nil
	end)
end
function App:selectClip(index)
	self:stop()
	self.clipIndex = index
	local clip = self:clip()
	self.trackId = clip and clip.tracks[1] and clip.tracks[1].id or nil
	self.selected = {}
	self.time = 0
	self.offset = 0
	self:watch()
	self:emit()
end
function App:settings(duration, fps, loop)
	local wasPlaying = self.player and self.player.playing
	self:edit('Clip settings', function()
		local c = assert(self:clip(), 'Create a clip')
		assert(duration and duration > 0 and fps and fps >= 1, 'Invalid duration/FPS')
		for _, track in c.tracks do
			for _, key in track.keys do
				assert(key.time <= duration, 'Move keys inside the new duration first')
			end
		end
		c.duration = duration
		c.fps = fps
		c.loop = loop
		self.time = math.min(self.time, duration)
	end)
	if wasPlaying and self.player then
		self.player:Resume()
	end
end
function App:quantize(t)
	local c = self:clip()
	if not c then
		return 0
	end
	if self.snap then
		t = math.round(t * c.fps) / c.fps
	end
	return math.clamp(t, 0, c.duration)
end
function App:seek(time)
	self:guard(function()
		local clip = assert(self:clip(), 'Create a clip first')
		self.time = math.clamp(time, 0, clip.duration)
		if not self.player then
			self.cameras:returnView()
			self.previewRecording = assert(
				History:TryBeginRecording('AnimationStudioPreview', 'Animation preview'),
				'Finish the current edit before preview'
			)
			self.player = Runtime.new(if self.draft then { clip } else self.clips, Storage.bindings(), {
				Preview = true,
				Context = 'Client',
				SilentPreview = self.draft ~= nil,
			})
			local previewPlayer = self.player
			self.player.Error:Connect(function(err)
				self:message(err)
				task.defer(function()
					if self.destroyed or self.player ~= previewPlayer then
						return
					end
					if self.cancelGesture then
						self.cancelGesture()
					end
					self:stop()
				end)
			end)
			self.player.Finished:Connect(function()
				task.defer(function()
					if self.destroyed or self.player ~= previewPlayer then
						return
					end
					self:stop()
					self:emit()
				end)
			end)
			self.evaluating = true
			self.player:Play(clip.name, { Paused = true, ManualStep = true, Time = self.time })
			self.evaluating = false
		else
			self.evaluating = true
			self.player:Seek(self.time)
			self.evaluating = false
		end
		self:emit('time')
	end)
end
function App:play()
	if self.player and self.player.playing then
		self.player:Pause()
		self:emit('time')
		return
	end
	local clip = self:clip()
	if not clip then
		self:message('Create a clip first')
		return
	end
	if self.time >= clip.duration then
		self.time = 0
	end
	self:seek(self.time)
	if self.player then
		self.player:Resume()
		self:emit('time')
	end
end
function App:addTrack(o, property)
	local clip = assert(self:clip(), 'Create a clip first')
	local binding = Storage.bind(o)
	for _, track in clip.tracks do
		if track.kind == 'Property' and track.binding == binding and track.property == property then
			return track
		end
	end
	local t = Value.encode(Targets.read(o, property))
	local context = if Targets.isCamera(o)
			or o:IsA('GuiObject')
			or o:IsDescendantOf(game:GetService('Lighting'))
		then 'Client'
		else 'Server'
	local track = {
		id = Storage.id(),
		kind = 'Property',
		name = o.Name .. ' · ' .. property:gsub('%$', ''),
		binding = binding,
		property = property,
		valueType = t,
		context = context,
		armed = true,
		enabled = true,
		spatial = property == '$Transform',
		keys = {},
	}
	table.insert(clip.tracks, track)
	return track
end
function App:addSelection()
	local values = {}
	local seen = {}
	for _, selected in game:GetService('Selection'):Get() do
		local objects = if selected:IsA('Folder') then Targets.collect({ selected }) else { selected }
		for _, object in objects do
			local property
			if object:IsA('Light') then
				property = 'Brightness'
			elseif object:IsA('ParticleEmitter') then
				property = 'Rate'
			elseif object:IsA('GuiObject') then
				property = 'Position'
			elseif
				object:IsA('NumberValue')
				or object:IsA('BoolValue')
				or object:IsA('StringValue')
				or object:IsA('Color3Value')
				or object:IsA('Vector3Value')
				or object:IsA('CFrameValue')
			then
				property = 'Value'
			else
				object = Targets.resolve(object)
				if object then
					property = '$Transform'
				end
			end
			if object and property and not seen[object] then
				seen[object] = true
				table.insert(values, { object, property, Targets.read(object, property) })
			end
		end
	end
	if #values == 0 then
		self:message('Select a Part, Model, camera, light or UI object in Explorer, then click Add Selected')
		return
	end
	self:edit('Add selected objects', function()
		assert(self:clip(), 'Create a clip first')
		self.selected = {}
		for _, v in values do
			local track = self:addTrack(v[1], v[2])
			self:putKey(track, v[3])
			self.trackId = track.id
		end
	end)
	self:message(
		'Object added with a key at the playhead. Move the playhead, change the object, then Insert Key.'
	)
end
function App:propertyTrack(property)
	local objects = Selection:Get()
	local values = {}
	for _, o in objects do
		if property == '$Transform' then
			o = Targets.resolve(o) or o
		end
		table.insert(values, { o = o, value = Targets.read(o, property) })
	end
	self:edit('Add property track', function()
		assert(#values > 0, 'Select an object in Explorer')
		for _, v in values do
			local track = self:addTrack(v.o, property)
			self.trackId = track.id
			self:putKey(track, v.value)
		end
	end)
end
function App:putKey(track, value)
	local t, encoded = Value.encode(value)
	assert(t == track.valueType, 'Property type changed')
	if t == 'CFrame' then
		local previous = Curve.interval(track.keys, self.time)
		if previous then
			for c = 4, 6 do
				encoded[c] = Curve.unwrap(encoded[c], previous.value[c])
			end
		end
	end
	return Schema.insert(track, {
		id = Storage.id(),
		time = self:quantize(self.time),
		value = encoded,
		interpolation = 'Linear',
		handleMode = 'Free',
		inInfluence = 1 / 3,
		outInfluence = 1 / 3,
	})
end
function App:insertKey()
	local clip = self:clip()
	if not clip then
		self:message('Create a clip first')
		return
	end
	local values = {}
	local bindings = Storage.bindings()
	local track = self:track()
	for _, candidate in clip.tracks do
		if candidate.kind == 'Property' and candidate.armed and (not track or track == candidate) then
			local o = bindings[candidate.binding]
			if o then
				table.insert(values, { id = candidate.id, value = Targets.read(o, candidate.property) })
			end
		end
	end
	if #values == 0 then
		self:propertyTrack('$Transform')
		return
	end
	self:edit('Insert animation keys', function()
		for _, v in values do
			local key = self:putKey(self:track(v.id), v.value)
			self.selected[key.id] = true
		end
	end)
end
function App:specialTrack(kind)
	local clip = assert(self:clip(), 'Create a clip first')
	for _, track in clip.tracks do
		if track.kind == kind and kind ~= 'Sound' and kind ~= 'Animation' then
			return track
		end
	end
	local track = {
		id = Storage.id(),
		name = kind,
		kind = kind,
		context = if kind == 'Event' then 'Both' else 'Client',
		enabled = true,
		keys = {},
	}
	if kind == 'Animation' or kind == 'Sound' then
		local o = Selection:Get()[1]
		if o then
			track.binding = Storage.bind(o)
			track.name = o.Name .. ' · ' .. kind
		end
	end
	table.insert(clip.tracks, track)
	return track
end
function App:addSpecial(kind, data)
	self:edit('Add ' .. kind .. ' key', function()
		local track = self:track()
		if not track or track.kind ~= kind then
			track = self:specialTrack(kind)
		end
		local key = Value.copy(data or {})
		key.id = Storage.id()
		key.time = self:quantize(self.time)
		if kind == 'CameraCut' then
			local camera = self:selectedCamera()
			assert(camera, 'Select a shot camera')
			key.cameraBinding = Storage.bind(camera)
			key.blend = key.blend or 0
		elseif kind == 'Event' then
			key.name = key.name or 'Marker'
			key.payload = key.payload or {}
		else
			key.assetId = key.assetId or ''
			key.duration = key.duration or math.max(0.001, self:clip().duration - self.time)
			key.offset = key.offset or 0
			key.speed = key.speed or 1
			key.volume = key.volume or 1
		end
		Schema.insert(track, key)
		self.trackId = track.id
		self.selected = { [key.id] = true }
	end)
end
function App:deleteKeys()
	if not self:clip() or not next(self.selected) then
		return
	end
	self:edit('Delete keys', function()
		for _, track in self:clip().tracks do
			for i = #track.keys, 1, -1 do
				if self.selected[track.keys[i].id] then
					table.remove(track.keys, i)
				end
			end
		end
		self.selected = {}
	end)
end
function App:copyKeys()
	if not self:clip() then
		return
	end
	self.clipboard = {}
	local first = math.huge
	for _, track in self:clip().tracks do
		for _, key in track.keys do
			if self.selected[key.id] then
				first = math.min(first, key.time)
				table.insert(self.clipboard, { trackId = track.id, key = Value.copy(key) })
			end
		end
	end
	for _, entry in self.clipboard do
		entry.key.time -= first
	end
	self:message('Copied ' .. #self.clipboard .. ' keys')
end
function App:pasteKeys()
	if not self:clip() or #self.clipboard == 0 then
		return
	end
	self:edit('Paste keys', function()
		self.selected = {}
		for _, entry in self.clipboard do
			local track = self:track(entry.trackId)
			assert(track, 'Paste into the source clip')
			local key = Value.copy(entry.key)
			key.id = Storage.id()
			key.time = self:quantize(self.time + key.time)
			Schema.insert(track, key)
			self.selected[key.id] = true
		end
	end)
end
function App:moveKeys(delta, scale, options)
	return self:edit(if scale then 'Scale key timing' else 'Move keys', function()
		options = options or {}
		local snap = if options.snap == nil then self.snap else options.snap
		local plan = Timeline.plan(self:clip(), self.selected, delta, scale, snap)
		Timeline.apply(self:clip(), self.selected, plan)
	end)
end
function App:editKeys(fn, label)
	if not self:clip() or not next(self.selected) then
		return
	end
	self:edit(label or 'Edit curve', function()
		for _, track in self:clip().tracks do
			for _, key in track.keys do
				if self.selected[key.id] then
					fn(key, track)
				end
			end
		end
	end)
end
function App:ease(which)
	if not self:clip() or not next(self.selected) then
		return
	end
	return self:edit('Ease ' .. which, function()
		for _, track in self:clip().tracks do
			Keyframes.ease(track, self.selected, which)
		end
	end)
end
function App:applyPreset(id)
	local clip = self:clip()
	if not clip or self.draft then
		return
	end
	local count = 0
	for _, track in clip.tracks do
		count += #Keyframes.presetSegments(track, self.selected)
	end
	if count == 0 then
		self:message('Select keys on a numeric track with at least two keys')
		return
	end
	return self:edit('Curve preset: ' .. id, function()
		for _, track in clip.tracks do
			Keyframes.preset(track, self.selected, id)
		end
	end)
end
function App:beginDraft()
	if self.draft then
		return
	end
	local preview, playing = self.player ~= nil, self.player and self.player.playing
	self.pendingNative = nil
	self:stop()
	self.cameras:returnView()
	local original = assert(self:clip(), 'Create a clip')
	local state = {
		original = original,
		clip = Value.copy(original),
		preview = preview,
		playing = playing,
		time = self.time,
		selected = table.clone(self.selected),
	}
	self.draft = state
	self:seek(self.time)
end
function App:updateDraft(fn)
	local d = assert(self.draft, 'No active gesture')
	d.clip = Value.copy(d.original)
	fn(d.clip)
	-- Editing a spatial handle may have populated an arc cache before changing it.
	for _, track in d.clip.tracks do
		Evaluate.invalidate(track)
	end
	if self.player then
		self.player.clip = d.clip
		self.player.clips[d.clip.name] = d.clip
	end
	self:seek(self.time)
	self:emit('draft')
end
function App:endDraft(commit, label)
	local d = self.draft
	if not d then
		return
	end
	self:stop()
	self.draft = nil
	self.time = d.time
	self.selected = d.selected
	local ok = true
	if commit then
		ok = self:edit(label or 'Edit keyframes', function()
			self.clips[self.clipIndex] = d.clip
		end, false)
	end
	if (commit or d.preview) and ok then
		self:seek(self.time)
		if d.playing and self.player then
			self.player._includeStart = false
			self.player:Resume()
		end
	end
	self:emit()
end
function App:watch()
	for _, c in self.watchers do
		c:Disconnect()
	end
	self.watchers = {}
	local clip = self:clip()
	if not clip then
		return
	end
	local bindings = Storage.bindings()
	for _, track in clip.tracks do
		if track.kind == 'Property' and track.armed and bindings[track.binding] then
			local o = bindings[track.binding]
			local function changed()
				if
					self.evaluating
					or not self.visible
					or self.draft
					or self.pathEditing
					or self.replaying
					or not self.autoKey
					or not Run:IsEdit()
				then
					return
				end
				local ok, v = pcall(Targets.read, o, track.property)
				if not ok then
					return
				end
				self.pendingNative = self.pendingNative or { values = {} }
				self.pendingNative.values[track.id] = v
				self.pendingNative.last = os.clock()
			end
			local ok, signal = pcall(function()
				if track.property == '$Transform' then
					if o:IsA('Model') then
						return (o.PrimaryPart or o):GetPropertyChangedSignal(
							if o.PrimaryPart then 'CFrame' else 'WorldPivot'
						)
					else
						return o:GetPropertyChangedSignal('CFrame')
					end
				elseif Targets.isCamera(o) and not o:IsA('Camera') then
					return o:GetAttributeChangedSignal(
						if track.property == 'Roll' then 'ASRoll' else 'ASFieldOfView'
					)
				end
				return o:GetPropertyChangedSignal(track.property)
			end)
			if ok then
				table.insert(self.watchers, signal:Connect(changed))
			end
		end
	end
end
function App:selectedCamera()
	local o = Selection:Get()[1]
	while o and o ~= workspace do
		if o:IsA('Camera') and o.Parent and o.Parent:GetAttribute('ASCamera') then
			return o.Parent
		end
		if Targets.isCamera(o) then
			return o
		end
		o = o.Parent
	end
	return self.camera and self.camera.Parent and self.camera or nil
end
function App:createCamera(duplicate)
	self:edit('Create shot camera', function()
		self.camera =
			self.cameras:create(nil, duplicate and assert(self:selectedCamera(), 'Select a camera') or nil)
		Selection:Set({ self.camera })
	end, false)
end
function App:cameraAction(action)
	self:guard(function()
		if action == 'Return' then
			self.cameras:returnView()
			return
		end
		local o = assert(self:selectedCamera(), 'Select a camera')
		if action == 'View' or action == 'Lock' then
			self:stop()
			self.cameras:returnView()
			self.camera = o
			local before = o:GetPivot()
			local fov = o:GetAttribute('ASFieldOfView') or 70
			self.cameras.onLockFinished = function()
				local after = o:GetPivot()
				local afterFov = o:GetAttribute('ASFieldOfView')
				o:PivotTo(before)
				o:SetAttribute('ASFieldOfView', fov)
				self.cameras.onLockFinished = nil
				self:edit('Move locked camera', function()
					if self.autoKey then
						local track = self:addTrack(o, '$Transform')
						self:putKey(track, after)
						local ft = self:addTrack(o, 'FieldOfView')
						self:putKey(ft, afterFov)
					else
						o:PivotTo(after)
						o:SetAttribute('ASFieldOfView', afterFov)
					end
				end, false)
			end
			self.cameras:view(o, action == 'Lock')
		elseif action == 'Align' then
			local frame = workspace.CurrentCamera.CFrame
			local fov = workspace.CurrentCamera.FieldOfView
			self:edit('Align camera to view', function()
				o:PivotTo(frame)
				o:SetAttribute('ASFieldOfView', fov)
				if self.autoKey then
					self:putKey(self:addTrack(o, '$Transform'), frame)
					self:putKey(self:addTrack(o, 'FieldOfView'), fov)
				end
			end)
		end
	end)
end
function App:properties(o)
	local list = {}
	if not o then
		return list
	end
	local ok, properties = pcall(function()
		return game:GetService('ReflectionService'):GetPropertiesOfClass(o.ClassName)
	end)
	local blocked = {
		Name = true,
		Parent = true,
		Source = true,
		Archivable = true,
		UniqueId = true,
		HistoryId = true,
		CFrame = true,
		Position = o:IsA('BasePart'),
		Rotation = o:IsA('BasePart'),
		Orientation = true,
		PivotOffset = true,
		WorldPivot = true,
	}
	if Targets.resolve(o) == o and not o:IsA('GuiObject') then
		table.insert(list, '$Transform')
	end
	if o:IsA('Model') then
		table.insert(list, '$Scale')
	end
	if Targets.isCamera(o) then
		table.insert(list, 'FieldOfView')
		table.insert(list, 'Roll')
	end
	if ok then
		for _, p in properties do
			if
				p.Permits.Write ~= nil
				and not blocked[p.Name]
				and not (p.Display and p.Display.DeprecationMessage)
			then
				local success, t = pcall(function()
					return Value.encode(Targets.read(o, p.Name))
				end)
				if
					success
					and (Value.components[t] or t == 'boolean' or t == 'string' or t == 'EnumItem')
					and not table.find(list, p.Name)
				then
					table.insert(list, p.Name)
				end
			end
		end
	end
	table.sort(list)
	return list
end
function App:Destroy()
	self.destroyed = true
	self:endDraft(false)
	self:stop()
	self.cameras:Destroy()
	for _, c in self.connections do
		c:Disconnect()
	end
	for _, c in self.watchers do
		c:Disconnect()
	end
	table.clear(self.listeners)
end
return App
