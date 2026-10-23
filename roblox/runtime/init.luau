-- Portable runtime. The Studio plugin is not required by a published experience.
local Http = game:GetService('HttpService')
local Run = game:GetService('RunService')
local Players = game:GetService('Players')
local Value = require(script.Value)
local Schema = require(script.Schema)
local Evaluate = require(script.Evaluate)
local Targets = require(script.Targets)
local Curve = require(script.Curve)
local Signal = require(script.Signal)
local Player = {}
Player.__index = Player
function Player.new(library, bindings, options)
	options = options or {}
	local self = setmetatable({
		library = library,
		bindings = bindings or {},
		context = options.Context or (Run:IsServer() and 'Server' or 'Client'),
		preview = options.Preview == true,
		silentPreview = options.SilentPreview == true,
		clips = {},
		time = 0,
		speed = 1,
		playing = false,
		snapshots = {},
		animationSnapshots = {},
		media = {},
		errors = {},
		MarkerReached = Signal.new(),
		Finished = Signal.new(),
		Error = Signal.new(),
	}, Player)
	if type(library) == 'table' then
		for _, clip in library do
			Schema.validate(clip)
			self.clips[clip.name] = clip
		end
	else
		assert(library:GetAttribute('FormatVersion') == 1, 'Unsupported library format')
		for _, item in library.Clips:GetChildren() do
			if item:IsA('StringValue') then
				local clip = Schema.validate(Http:JSONDecode(item.Value))
				self.clips[clip.name] = clip
			end
		end
	end
	return self
end
function Player:_error(track, err)
	local message = (track and track.name or 'Playback') .. ': ' .. tostring(err)
	if not self.errors[message] then
		self.errors[message] = true
		self.Error:Fire(message)
	end
end
function Player:_binding(id)
	if self.bindings[id] then
		return self.bindings[id]
	end
	if typeof(self.library) ~= 'Instance' then
		return nil
	end
	local ref = self.library.Bindings:FindFirstChild(id)
	local o = ref and ref.Value
	if o and self.context == 'Client' then
		local starter = game:GetService('StarterGui')
		if o:IsDescendantOf(starter) then
			local player = Players.LocalPlayer
			local root = player and player:FindFirstChildOfClass('PlayerGui')
			local path = {}
			local p = o
			while p and p ~= starter do
				table.insert(path, 1, p.Name)
				p = p.Parent
			end
			for _, name in path do
				root = root and root:FindFirstChild(name)
			end
			o = root
		end
	end
	return o
end
function Player:_allowed(track)
	return track.enabled ~= false
		and (self.preview or track.context == 'Both' or track.context == self.context)
end
function Player:_remember(o, property)
	local properties = self.snapshots[o]
	if not properties then
		properties = {}
		self.snapshots[o] = properties
	end
	if not properties[property] then
		properties[property] = { value = Targets.read(o, property) }
	end
end
function Player:_cameraRemember()
	local camera = workspace.CurrentCamera
	if self.cameraSnapshot and self.cameraSnapshot.camera == camera then
		return
	end
	if self.cameraSnapshot then
		self:_cameraRestore()
	end
	if camera then
		self.cameraSnapshot = {
			camera = camera,
			frame = camera.CFrame,
			focus = camera.Focus,
			fov = camera.FieldOfView,
			mode = camera.FieldOfViewMode,
			kind = camera.CameraType,
			subject = camera.CameraSubject,
		}
	end
end
function Player:_cameraRestore()
	local s = self.cameraSnapshot
	self.cameraSnapshot = nil
	if s and s.camera.Parent then
		pcall(function()
			s.camera.CFrame = s.frame
			s.camera.Focus = s.focus
			s.camera.FieldOfViewMode = s.mode
			s.camera.FieldOfView = s.fov
			s.camera.CameraSubject = s.subject
			s.camera.CameraType = s.kind
		end)
	end
end
function Player:_animationRemember(actor, animator)
	if not self.preview or self.animationSnapshots[animator] then
		return
	end
	local snapshot = { joints = {}, parts = {}, kinematic = {} }
	for _, object in actor:GetDescendants() do
		if object:IsA('Motor6D') or object:IsA('Bone') or object:IsA('AnimationConstraint') then
			snapshot.joints[object] = object.Transform
			if object:IsA('AnimationConstraint') then
				snapshot.kinematic[object] = object.IsKinematic
			end
		elseif object:IsA('BasePart') then
			snapshot.parts[object] = object.CFrame
		end
	end
	self.animationSnapshots[animator] = snapshot
end
function Player:_stepPreviewAnimations()
	for animator in self.animationSnapshots do
		local ok, err = pcall(function()
			-- Edit mode does not evaluate Animator poses automatically. Tracks are
			-- positioned by the timeline, so evaluate without advancing their time.
			animator:StepAnimations(0)
		end)
		if not ok then
			self:_error(nil, err)
		end
	end
end
function Player:_cleanupMedia()
	for _, state in self.media do
		pcall(function()
			if state.track then
				state.track:Stop(0)
				state.track:Destroy()
			end
			if state.sound then
				state.sound:Stop()
				state.sound:Destroy()
			end
			if state.animation then
				state.animation:Destroy()
			end
		end)
	end
	table.clear(self.media)
	for animator, snapshot in self.animationSnapshots do
		for joint in snapshot.kinematic do
			pcall(function()
				if joint.Parent then
					joint.IsKinematic = false
				end
			end)
		end
		for joint, transform in snapshot.joints do
			pcall(function()
				if joint.Parent then
					joint.Transform = transform
				end
			end)
		end
		-- Update the rig's cached joint offsets before restoring world frames.
		pcall(function()
			animator:StepAnimations(0)
		end)
		for part, frame in snapshot.parts do
			pcall(function()
				if part.Parent then
					part.CFrame = frame
				end
			end)
		end
		for joint, kinematic in snapshot.kinematic do
			pcall(function()
				if joint.Parent then
					joint.IsKinematic = kinematic
				end
			end)
		end
	end
	table.clear(self.animationSnapshots)
end
function Player:_restore()
	for o, properties in self.snapshots do
		for property, snapshot in properties do
			pcall(Targets.write, o, property, snapshot.value)
		end
	end
	table.clear(self.snapshots)
end
function Player:_camera(track, time)
	local a, _, index = Curve.interval(track.keys, time)
	if not a or time < a.time then
		return
	end
	local function shot(i)
		local key = track.keys[i]
		local obj = assert(self:_binding(key.cameraBinding), 'Missing camera ' .. tostring(key.cameraBinding))
		local frame, fov = Evaluate.cameraFrame(obj)
		if i > 1 and (key.blend or 0) > 0 and time < key.time + key.blend then
			local old, oldFov = shot(i - 1)
			local u = math.clamp((time - key.time) / key.blend, 0, 1)
			u = u * u * (3 - 2 * u)
			frame = old:Lerp(frame, u)
			fov = oldFov + (fov - oldFov) * u
		end
		return frame, fov
	end
	local frame, fov = shot(index)
	self:_cameraRemember()
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfViewMode = Enum.FieldOfViewMode.Vertical
		camera.CFrame = frame
		camera.Focus = frame * CFrame.new(0, 0, -20)
		camera.FieldOfView = math.clamp(fov, 1, 120)
	end
end
function Player:_media(track, time)
	for _, key in track.keys do
		local id = track.id .. '/' .. key.id
		local state = self.media[id]
		local speed = key.speed or 1
		local offset = key.offset or 0
		local loop = if key.loop == nil then self.clip.loop == true else key.loop == true
		local active = time >= key.time
			and time < math.min(self.clip.duration, key.time + (key.duration or self.clip.duration))
		if active and not state then
			state = {}
			self.media[id] = state
			if track.kind == 'Sound' then
				local sound = Instance.new('Sound')
				state.sound = sound
				sound.Name = 'AnimationStudioPlayback'
				sound.SoundId = key.assetId or ''
				sound.Volume = key.volume or 1
				sound.Parent = self:_binding(track.binding) or game:GetService('SoundService')
			else
				local actor = assert(self:_binding(track.binding), 'Missing animation actor')
				local animator = actor:FindFirstChildWhichIsA('Animator', true)
				assert(animator, 'Actor needs an existing Animator')
				self:_animationRemember(actor, animator)
				local animation = Instance.new('Animation')
				state.animation = animation
				animation.AnimationId = key.assetId or ''
				state.track = animator:LoadAnimation(animation)
				state.track.Looped = loop
				state.track:Play(0, key.weight or 1, 0)
			end
		end
		if state then
			local position = offset + (time - key.time) * speed
			if state.sound then
				local s = state.sound
				if active then
					s.PlaybackSpeed = math.max(0.01, math.abs(speed * self.speed))
					if math.abs(s.TimePosition - position) > 0.12 or not self.playing then
						s.TimePosition = math.max(0, position)
					end
					if self.playing and self.speed > 0 then
						if not s.IsPlaying then
							s:Resume()
							if not s.IsPlaying then
								s:Play()
								s.TimePosition = math.max(0, position)
							end
						end
					else
						s:Pause()
					end
				else
					s:Stop()
				end
			elseif state.track then
				state.track.Looped = loop
				if active then
					-- TimePosition is ignored after a track stopped outside its segment.
					if not state.track.IsPlaying then
						state.track:Play(0, key.weight or 1, 0)
					end
					state.track:AdjustWeight(key.weight or 1, 0)
					state.track:AdjustSpeed(0)
					local length = state.track.Length
					if length > 0 then
						position = if loop
							then position % length
							else math.clamp(position, 0, math.max(0, length - 0.00001))
					end
					state.track.TimePosition = math.max(0, position)
				else
					state.track:Stop(0)
				end
			end
		end
	end
end
function Player:_apply(time)
	-- Property tracks first so moving shot cameras are sampled at the same time.
	for _, track in self.clip.tracks do
		if self:_allowed(track) and track.kind == 'Property' and #track.keys > 0 then
			local ok, err = pcall(function()
				local obj = assert(self:_binding(track.binding), 'Missing binding ' .. track.binding)
				self:_remember(obj, track.property)
				local v = Evaluate.value(track, time)
				if v ~= nil then
					Targets.write(obj, track.property, v)
				end
				if
					track.property == '$Transform'
					and Targets.isCamera(obj)
					and obj:GetAttribute('ASDirection') == 'Path'
				then
					local _, velocity = Evaluate.components(track, time)
					local dir = Vector3.new(velocity[1], velocity[2], velocity[3])
					if dir.Magnitude < 1e-6 then
						dir = Evaluate.direction(track, time)
					end
					if dir.Magnitude > 1e-6 then
						local p = Targets.world(obj).Position
						Targets.setWorld(obj, CFrame.lookAt(p, p + dir))
					end
				end
			end)
			if not ok then
				self:_error(track, err)
			end
		end
	end
	local hasShot = false
	for _, track in self.clip.tracks do
		if
			self:_allowed(track)
			and track.kind == 'CameraCut'
			and track.keys[1]
			and time >= track.keys[1].time
		then
			hasShot = true
			break
		end
	end
	if not hasShot and self.cameraSnapshot then
		self:_cameraRestore()
	end
	for _, track in self.clip.tracks do
		if self:_allowed(track) then
			local ok, err = pcall(function()
				if track.kind == 'CameraCut' and (self.preview or self.context == 'Client') then
					self:_camera(track, time)
				elseif not self.silentPreview and (track.kind == 'Sound' or track.kind == 'Animation') then
					self:_media(track, time)
				end
			end)
			if not ok then
				self:_error(track, err)
			end
		end
	end
	self:_stepPreviewAnimations()
end
function Player:_events(from, to, includeStart)
	local crossedKeys = {}
	for _, track in self.clip.tracks do
		if self:_allowed(track) and track.kind == 'Event' then
			for _, key in track.keys do
				local crossed = if to >= from
					then (key.time > from or (includeStart and key.time == from)) and key.time <= to
					else (key.time < from or (includeStart and key.time == from)) and key.time >= to
				if crossed then
					table.insert(crossedKeys, { key = key, track = track, index = #crossedKeys + 1 })
				end
			end
		end
	end
	table.sort(crossedKeys, function(a, b)
		if a.key.time == b.key.time then
			return a.index < b.index
		end
		return if to >= from then a.key.time < b.key.time else a.key.time > b.key.time
	end)
	for _, entry in crossedKeys do
		self.MarkerReached:Fire(entry.key.name or 'Marker', entry.key.payload, entry.track.id)
	end
end
function Player:Seek(seconds)
	assert(self.clip, 'Play a clip before seeking')
	assert(Value.finite(seconds), 'Invalid seek time')
	self.time = math.clamp(seconds, 0, self.clip.duration)
	self._includeStart = false
	self:_apply(self.time)
end
function Player:SetSpeed(speed)
	assert(Value.finite(speed), 'Invalid speed')
	self.speed = speed
	if self.clip then
		self:_apply(self.time)
	end
end
function Player:Pause()
	self.playing = false
	if self.clip then
		self:_apply(self.time)
	end
end
function Player:Resume()
	assert(self.clip, 'No clip loaded')
	self.playing = true
end
function Player:Step(dt)
	if not self.playing or not self.clip or self.speed == 0 then
		return
	end
	local duration = self.clip.duration
	local from = self.time
	local delta = dt * self.speed
	local remaining = math.abs(delta)
	local forward = delta >= 0
	-- Traverse every crossed loop, retaining events even after a long frame.
	local iterations = 0
	while remaining > 1e-9 do
		iterations += 1
		assert(iterations <= 10000, 'Too many crossed animation loops')
		local distance = if forward then duration - from else from
		local move = math.min(remaining, distance)
		local to = from + (if forward then move else -move)
		self:_events(from, to, self._includeStart)
		self._includeStart = false
		remaining -= move
		from = to
		if move >= distance then
			if self.loop then
				from = if forward then 0 else duration
				self._includeStart = true
				self:_cleanupMedia()
			else
				self.time = to
				self:_apply(to)
				self.playing = false
				self:_cleanupMedia()
				self:_cameraRestore()
				if self.restoreOnFinish or self.preview then
					self:_restore()
				end
				if self.connection then
					self.connection:Disconnect()
					self.connection = nil
				end
				self.Finished:Fire(self.clip.name)
				return
			end
		end
	end
	self.time = from
	self:_apply(from)
end
function Player:Play(name, options)
	options = options or {}
	self:Stop()
	self.clip = assert(self.clips[name], 'Unknown clip: ' .. tostring(name))
	self.errors = {}
	self.loop = if options.Loop ~= nil then options.Loop else self.clip.loop == true
	self.speed = options.Speed or 1
	self.restoreOnFinish = options.RestoreOnFinish == true
	self.time = options.Time or (self.speed < 0 and self.clip.duration or 0)
	if options.StartServerTime then
		self.time += math.max(0, workspace:GetServerTimeNow() - options.StartServerTime) * self.speed
	end
	if self.loop then
		self.time %= self.clip.duration
	else
		self.time = math.clamp(self.time, 0, self.clip.duration)
	end
	self.playing = options.Paused ~= true
	self._includeStart = true
	self:_apply(self.time)
	if options.ManualStep ~= true then
		local event = if self.context == 'Client' and not self.preview
			then Run.RenderStepped
			else Run.Heartbeat
		self.connection = event:Connect(function(dt)
			if options.StartServerTime and workspace:GetServerTimeNow() < options.StartServerTime then
				return
			end
			local ok, err = pcall(self.Step, self, dt)
			if not ok then
				self:_error(nil, err)
				self:Stop()
			end
		end)
	end
	return self
end
function Player:Stop(options)
	self.playing = false
	if self.connection then
		self.connection:Disconnect()
		self.connection = nil
	end
	self:_cleanupMedia()
	self:_cameraRestore()
	if not options or options.Restore ~= false then
		self:_restore()
	else
		table.clear(self.snapshots)
	end
	self.clip = nil
end
function Player:Destroy()
	self:Stop()
	self.MarkerReached:Destroy()
	self.Finished:Destroy()
	self.Error:Destroy()
end
return Player
