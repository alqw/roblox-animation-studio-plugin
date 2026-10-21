local Run = game:GetService('RunService')
local CoreGui = game:GetService('CoreGui')
local Input = game:GetService('UserInputService')
local Value = require(script.Parent.AnimationStudio.Value)
local Targets = require(script.Parent.AnimationStudio.Targets)
local Evaluate = require(script.Parent.AnimationStudio.Evaluate)
local CameraEditor = {}
CameraEditor.__index = CameraEditor
function CameraEditor.new()
	local self = setmetatable(
		{ locked = nil, snapshot = nil, lastFrame = nil, dirty = false, visible = false },
		CameraEditor
	)
	local overlays = Instance.new('Folder')
	overlays.Name = 'AnimationStudioOverlays'
	overlays.Parent = CoreGui
	self.overlays = overlays
	self.connection = Run.Heartbeat:Connect(function()
		self:step()
		if self.drag and self.pathDirty and self.visible then
			self.pathDirty = false
			self.app:guard(function()
				self:dragPath()
			end)
		end
	end)
	self.inputChanged = Input.InputChanged:Connect(function(input)
		if self.drag and input.UserInputType == Enum.UserInputType.MouseMovement then
			self.pathDirty = true
		end
	end)
	self.inputEnded = Input.InputEnded:Connect(function(input)
		if self.drag and input.UserInputType == Enum.UserInputType.MouseButton1 then
			self.app:guard(function()
				self:finishPath(true)
			end)
		end
	end)
	self.inputBegan = Input.InputBegan:Connect(function(input)
		if
			self.drag
			and (
				input.KeyCode == Enum.KeyCode.Escape
				or input.UserInputType == Enum.UserInputType.MouseButton2
			)
		then
			self:finishPath(false)
		end
	end)
	return self
end
function CameraEditor:setVisible(visible)
	self.visible = visible and not self.destroyed
	if not self.visible then
		self:finishPath(false)
		self:returnView()
		self.overlays:ClearAllChildren()
	else
		self:refresh()
	end
end
function CameraEditor:list()
	local root = workspace:FindFirstChild('AnimationStudioCameras')
	local list = {}
	if root then
		for _, o in root:GetChildren() do
			if Targets.isCamera(o) then
				table.insert(list, o)
			end
		end
	end
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	return list
end
function CameraEditor.restore(camera)
	local instance = camera:FindFirstChild('Camera')
	if not instance then
		instance = Instance.new('Camera')
		instance.Name = 'Camera'
		instance.Parent = camera
	end
	instance.CFrame = camera:GetPivot()
	instance.FieldOfView = camera:GetAttribute('ASFieldOfView') or 70
	instance.Focus = instance.CFrame * CFrame.new(0, 0, -20)
	return instance
end
function CameraEditor:create(name, source)
	local root = workspace:FindFirstChild('AnimationStudioCameras')
	if not root then
		root = Instance.new('Folder')
		root.Name = 'AnimationStudioCameras'
		root.Parent = workspace
	end
	local camera
	if source and source:IsA('Model') then
		camera = source:Clone()
		camera.Name = name or source.Name .. ' Copy'
	else
		camera = Instance.new('Model')
		camera.Name = name or 'Camera ' .. (#self:list() + 1)
		camera:SetAttribute('ASCamera', true)
		local part = Instance.new('Part')
		part.Name = 'CameraPivot'
		part.Size = Vector3.new(0.6, 0.4, 0.6)
		part.Transparency = 1
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Parent = camera
		camera.PrimaryPart = part
		local ref = Instance.new('ObjectValue')
		ref.Name = 'LookAt'
		ref.Parent = camera
		local viewport = source or workspace.CurrentCamera
		camera:PivotTo(viewport.CFrame)
		camera:SetAttribute('ASFieldOfView', viewport.FieldOfView)
		camera:SetAttribute('ASRoll', 0)
		camera:SetAttribute('ASDirection', 'Manual')
	end
	camera.Parent = root
	CameraEditor.restore(camera)
	self:refresh()
	return camera
end
function CameraEditor:refresh()
	if self.destroyed then
		return
	end
	self.overlays:ClearAllChildren()
	if not self.visible or not Run:IsEdit() then
		return
	end
	for _, camera in self:list() do
		local p = camera.PrimaryPart
		if p then
			local sphere = Instance.new('SphereHandleAdornment')
			sphere.Name = 'Camera icon'
			sphere.Adornee = p
			sphere.Radius = 0.28
			sphere.Color3 = Color3.fromRGB(100, 190, 255)
			sphere.AlwaysOnTop = true
			sphere.ZIndex = 1
			sphere.Parent = self.overlays
			local fov = camera:GetAttribute('ASFieldOfView') or 70
			local y = math.tan(math.rad(fov) * 0.5) * 3
			local x = y * 16 / 9
			local points = {
				Vector3.new(-x, -y, -3),
				Vector3.new(x, -y, -3),
				Vector3.new(x, y, -3),
				Vector3.new(-x, y, -3),
			}
			local function line(a, b)
				local l = Instance.new('LineHandleAdornment')
				l.Adornee = p
				l.CFrame = CFrame.lookAt(a, b)
				l.Length = (b - a).Magnitude
				l.Thickness = 2
				l.Color3 = sphere.Color3
				l.AlwaysOnTop = true
				l.ZIndex = 1
				l.Parent = self.overlays
			end
			for i = 1, 4 do
				line(Vector3.zero, points[i])
				line(points[i], points[i % 4 + 1])
			end
		end
	end
end
function CameraEditor:path(track, bindings)
	if self.destroyed then
		return
	end
	local folder = self.overlays:FindFirstChild('Path')
	if folder then
		folder:Destroy()
	end
	if not self.visible or not Run:IsEdit() then
		return
	end
	if not track or track.kind ~= 'Property' or track.valueType ~= 'CFrame' or #track.keys < 2 then
		return
	end
	local target = bindings[track.binding]
	if not target then
		return
	end
	folder = Instance.new('Folder')
	folder.Name = 'Path'
	folder.Parent = self.overlays
	local adornee = workspace.Terrain
	local base = adornee.CFrame
	local localBasis = if target:IsA('Attachment') and target.Parent:IsA('BasePart')
		then target.Parent.CFrame
		else CFrame.identity
	local function world(values)
		return localBasis:PointToWorldSpace(Vector3.new(values[1], values[2], values[3]))
	end
	local function segment(a, b, color, thickness)
		if (b - a).Magnitude < 1e-5 then
			return
		end
		local l = Instance.new('LineHandleAdornment')
		l.Adornee = adornee
		l.CFrame = base:ToObjectSpace(CFrame.lookAt(a, b))
		l.Length = (b - a).Magnitude
		l.Thickness = thickness or 2
		l.Color3 = color
		l.AlwaysOnTop = true
		l.ZIndex = 2
		l.Parent = folder
	end
	local last
	for i = 0, 96 do
		local v = Evaluate.components(
			track,
			track.keys[1].time + (track.keys[#track.keys].time - track.keys[1].time) * i / 96
		)
		local p = world(v)
		if last then
			segment(last, p, Color3.fromRGB(255, 191, 90))
		end
		last = p
	end
	for index, key in track.keys do
		local p = world(key.value)
		local function handle(point, kind, color)
			local sphere = Instance.new('SphereHandleAdornment')
			sphere.Adornee = adornee
			sphere.CFrame = CFrame.new(base:PointToObjectSpace(point))
			sphere.Radius = kind == 'value' and 0.22 or 0.14
			sphere.Color3 = color
			sphere.AlwaysOnTop = true
			sphere.ZIndex = 3
			sphere.Parent = folder
			sphere.MouseButton1Down:Connect(function()
				if not self.visible or not self.app or self.drag or self.app.draft then
					return
				end
				local mouse = self.app.plugin:GetMouse()
				local ray = workspace.CurrentCamera:ViewportPointToRay(mouse.X, mouse.Y)
				local normal = workspace.CurrentCamera.CFrame.LookVector
				local denom = ray.Direction:Dot(normal)
				if math.abs(denom) < 1e-6 then
					return
				end
				self.app.trackId = track.id
				self.app.selected = { [key.id] = true }
				self.app:beginDraft()
				if not self.app.draft then
					return
				end
				self.app.pathEditing = true
				self.drag = {
					track = track,
					key = key,
					index = index,
					field = kind,
					start = point,
					hit = ray.Origin + ray.Direction * ((point - ray.Origin):Dot(normal) / denom),
					normal = normal,
					basis = localBasis,
					original = Value.copy(key),
				}
				self.app:emit('draft')
			end)
		end
		handle(p, 'value', Color3.fromRGB(255, 190, 80))
		if track.spatial and self.app and self.app.selected[key.id] then
			for _, field in { 'pathIn', 'pathOut' } do
				local other = track.keys[index + (field == 'pathIn' and -1 or 1)]
				if other then
					local v = {}
					for c = 1, 3 do
						v[c] = key.value[c]
							+ (key[field] and key[field][c] or (other.value[c] - key.value[c]) / 3)
					end
					local h = world(v)
					segment(p, h, Color3.fromRGB(103, 190, 255), 1)
					handle(h, field, Color3.fromRGB(103, 190, 255))
				end
			end
		end
	end
end
function CameraEditor:dragPath()
	local d = self.drag
	if not d or not self.visible then
		return
	end
	local mouse = self.app.plugin:GetMouse()
	local ray = workspace.CurrentCamera:ViewportPointToRay(mouse.X, mouse.Y)
	local denom = ray.Direction:Dot(d.normal)
	if math.abs(denom) < 1e-6 then
		return
	end
	local point = d.start
		+ ray.Origin
		+ ray.Direction * ((d.start - ray.Origin):Dot(d.normal) / denom)
		- d.hit
	point = d.basis:PointToObjectSpace(point)
	if (point - d.basis:PointToObjectSpace(d.start)).Magnitude < 1e-6 and not d.changed then
		return
	end
	d.changed = true
	self.app:updateDraft(function(clip)
		local track
		for _, candidate in clip.tracks do
			if candidate.id == d.track.id then
				track = candidate
				break
			end
		end
		local key = track.keys[d.index]
		if d.field == 'value' then
			key.value[1], key.value[2], key.value[3] = point.X, point.Y, point.Z
		else
			key[d.field] = { point.X - key.value[1], point.Y - key.value[2], point.Z - key.value[3] }
		end
	end)
end
function CameraEditor:finishPath(commit)
	local d = self.drag
	if not d then
		return
	end
	if commit then
		self:dragPath()
	end
	self.drag = nil
	self.pathDirty = false
	self.app.pathEditing = false
	self.app:endDraft(commit and d.changed, 'Edit spatial trajectory')
end
function CameraEditor:view(camera, lock)
	self:returnView()
	local c = workspace.CurrentCamera
	self.snapshot = {
		camera = c,
		frame = c.CFrame,
		focus = c.Focus,
		fov = c.FieldOfView,
		kind = c.CameraType,
		mode = c.FieldOfViewMode,
	}
	local frame, fov = Evaluate.cameraFrame(camera)
	c.CFrame = frame
	c.Focus = frame * CFrame.new(0, 0, -20)
	c.FieldOfViewMode = Enum.FieldOfViewMode.Vertical
	c.FieldOfView = fov
	self.locked = lock and camera or nil
	self.lastFrame = c.CFrame
	self.lastFov = c.FieldOfView
end
function CameraEditor:returnView()
	self.locked = nil
	local s = self.snapshot
	self.snapshot = nil
	if s and s.camera.Parent then
		s.camera.CFrame = s.frame
		s.camera.Focus = s.focus
		s.camera.FieldOfViewMode = s.mode
		s.camera.FieldOfView = s.fov
		s.camera.CameraType = s.kind
	end
	local callback = self.onLockFinished
	self.onLockFinished = nil
	local dirty = self.dirty
	self.dirty = false
	if callback and dirty then
		callback()
	end
end
function CameraEditor:step()
	if self.destroyed or not self.visible then
		return
	end
	local editing = Run:IsEdit()
	if self.editing ~= editing then
		self.editing = editing
		if editing then
			self:refresh()
			if self.app then
				self:path(self.app:track(), require(script.Parent.Storage).bindings())
			end
		end
		for _, o in self.overlays:GetDescendants() do
			if o:IsA('HandleAdornment') then
				o.Visible = editing
			end
		end
	end
	if not editing then
		return
	end
	local camera = self.locked
	local current = workspace.CurrentCamera
	if camera and camera.Parent and current then
		if current.CFrame ~= self.lastFrame or current.FieldOfView ~= self.lastFov then
			local evaluating = self.app and self.app.evaluating
			if self.app then
				self.app.evaluating = true
			end
			camera:PivotTo(current.CFrame)
			camera:SetAttribute('ASFieldOfView', current.FieldOfView)
			if self.app then
				self.app.evaluating = evaluating
			end
			self.lastFrame = current.CFrame
			self.lastFov = current.FieldOfView
			self.dirty = true
		end
	end
	for _, o in self:list() do
		CameraEditor.restore(o)
	end
end
function CameraEditor:Destroy()
	if self.drag then
		self:finishPath(false)
	end
	self:returnView()
	self.visible = false
	self.destroyed = true
	self.connection:Disconnect()
	self.inputChanged:Disconnect()
	self.inputEnded:Disconnect()
	self.inputBegan:Disconnect()
	self.overlays:Destroy()
end
return CameraEditor
