local Input = game:GetService('UserInputService')
local Run = game:GetService('RunService')
local Timeline = require(script.Parent.Timeline)
local Curve = require(script.Parent.AnimationStudio.Curve)
local Value = require(script.Parent.AnimationStudio.Value)
local Evaluate = require(script.Parent.AnimationStudio.Evaluate)
local Keyframes = require(script.Parent.Keyframes)
local drawPools = setmetatable({}, { __mode = 'k' })
local function acquire(parent, class)
	local pool = drawPools[parent]
	if not pool then
		return Instance.new(class)
	end
	pool.cursor += 1
	local item = pool.items[pool.cursor]
	if item and item.ClassName ~= class then
		item:Destroy()
		item = nil
	end
	if not item then
		item = Instance.new(class)
		pool.items[pool.cursor] = item
	end
	item.Visible = true
	item.Rotation = 0
	item.AnchorPoint = Vector2.zero
	item.ZIndex = 1
	item.BackgroundTransparency = 0
	for _, child in item:GetChildren() do
		if child.Name:sub(1, 9) == 'EaseSlice' then
			child.Visible = false
		end
	end
	local corner = item:FindFirstChildOfClass('UICorner')
	if corner then
		corner.CornerRadius = UDim.new(0, 0)
	end
	local stroke = item:FindFirstChildOfClass('UIStroke')
	if stroke then
		stroke.Enabled = false
	end
	return item
end
local Canvas = {}
Canvas.__index = Canvas
local colors = {
	bg = Color3.fromRGB(24, 24, 26),
	grid = Color3.fromRGB(54, 54, 58),
	text = Color3.fromRGB(202, 202, 208),
	accent = Color3.fromRGB(220, 222, 228),
	selected = Color3.fromRGB(244, 219, 78),
}
local function frame(parent, name, x, y, w, h, color)
	local o = acquire(parent, 'Frame')
	o.Name = name
	o.BorderSizePixel = 0
	o.BackgroundColor3 = color
	o.Position = UDim2.fromOffset(x, y)
	o.Size = UDim2.fromOffset(w, h)
	o.ZIndex = if name == 'Key'
		then 6
		elseif name == 'Curve' then 4
		elseif name == 'Selection' then 7
		elseif name == 'TrackHeader' or name == 'SelectedTrack' then 1
		else 2
	o.Parent = parent
	return o
end
local function label(parent, text, x, y, w)
	local o = acquire(parent, 'TextLabel')
	o.TextTruncate = Enum.TextTruncate.None
	o.BackgroundTransparency = 1
	o.Text = text
	o.Font = Enum.Font.Gotham
	o.TextSize = drawPools[parent] and drawPools[parent].compact and 11 or 13
	o.TextColor3 = colors.text
	o.TextXAlignment = Enum.TextXAlignment.Left
	o.ZIndex = 5
	o.Position = UDim2.fromOffset(x, y)
	o.Size = UDim2.fromOffset(w or 80, 20)
	o.Parent = parent
	return o
end
local function line(parent, a, b, color, width)
	local d = b - a
	if d.Magnitude < 0.01 then
		return
	end
	local o = frame(parent, 'Curve', 0, 0, d.Magnitude, width or 1.5, color)
	o.AnchorPoint = Vector2.new(0.5, 0.5)
	o.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
	o.Rotation = math.deg(math.atan2(d.Y, d.X))
	return o
end
local function dot(parent, x, y, size, color, diamond)
	local o = frame(parent, 'Key', x - size / 2, y - size / 2, size, size, color)
	if diamond then
		o.Rotation = 45
	else
		local c = o:FindFirstChildOfClass('UICorner') or Instance.new('UICorner')
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = o
	end
	return o
end
local function keyGlyph(parent, x, y, color, shape)
	if shape == 'EaseBoth' or shape == 'EaseIn' or shape == 'EaseOut' then
		-- Pixel strips form an hourglass; one eased side makes a half-hourglass.
		local glyph = frame(parent, 'Key', x - 5.5, y - 5.5, 11, 11, color)
		glyph.BackgroundTransparency = 1
		for row = 0, 10 do
			local edge = math.abs(row - 5)
			local left = (shape ~= 'EaseOut') and edge or (5 - edge)
			local right = (shape ~= 'EaseIn') and edge or (5 - edge)
			local slice = glyph:FindFirstChild('EaseSlice' .. row)
			if not slice then
				slice = Instance.new('Frame')
				slice.Name = 'EaseSlice' .. row
				slice.Parent = glyph
			end
			slice.Visible = true
			slice.BorderSizePixel = 0
			slice.BackgroundColor3 = color
			slice.ZIndex = 6
			slice.Position = UDim2.fromOffset(5.5 - left - 0.75, row)
			slice.Size = UDim2.fromOffset(left + right + 1.5, 1)
		end
	else
		local o = dot(parent, x, y, 9, color, shape == 'Linear')
		if shape == 'Constant' then
			o:FindFirstChildOfClass('UICorner').CornerRadius = UDim.new(0, 0)
		end
	end
end
function Canvas.new(parent, app)
	local self = setmetatable({ app = app, scroll = 0, hits = {}, connections = {} }, Canvas)
	local root = Instance.new('Frame')
	root.Name = 'TimelineCanvas'
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = colors.bg
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.Active = true
	root.Parent = parent
	self.root = root
	local drawing = Instance.new('Frame')
	drawing.BackgroundTransparency = 1
	drawing.Size = UDim2.fromScale(1, 1)
	drawing.Parent = root
	self.drawing = drawing
	self.collapsed = {}
	self.filter = ''
	self.timeUnits = 'Seconds'
	drawPools[drawing] = { items = {}, cursor = 0 }
	self.playhead = frame(root, 'Playhead', 0, 0, 1, 100, colors.selected)
	self.playhead.ZIndex = 10
	self.playhead.BackgroundColor3 = Color3.fromRGB(247, 99, 108)
	self.head = Instance.new('TextButton')
	self.head.Name = 'PlayheadHandle'
	self.head.Size = UDim2.fromOffset(14, 22)
	self.head.BackgroundColor3 = Color3.fromRGB(247, 99, 108)
	self.head.Selectable = false
	self.head.BorderSizePixel = 0
	self.head.Text = ''
	self.head.ZIndex = 12
	self.head.Parent = root
	self.snapLine = frame(root, 'SnapGuide', 0, 30, 1, 100, colors.accent)
	self.snapLine.ZIndex = 11
	self.snapLine.Visible = false
	for _, axis in { 'X', 'Y' } do
		local bar = Instance.new('ScrollingFrame')
		bar.Name = axis == 'X' and 'TimeScrollbar' or 'TrackScrollbar'
		bar.BackgroundTransparency = 1
		bar.BorderSizePixel = 0
		bar.ScrollBarThickness = 8
		bar.ScrollBarImageColor3 = Color3.fromRGB(114, 114, 122)
		bar.ScrollingDirection = Enum.ScrollingDirection[axis]
		bar.ZIndex = 20
		bar.CanvasSize = UDim2.fromOffset(0, 0)
		bar.Parent = root
		bar:GetPropertyChangedSignal('CanvasPosition'):Connect(function()
			if self.syncingScroll then
				return
			end
			if axis == 'X' then
				app.offset = bar.CanvasPosition.X / app.zoom
			else
				self.scroll = bar.CanvasPosition.Y
			end
			self:render()
		end)
		self[axis == 'X' and 'timeScrollbar' or 'trackScrollbar'] = bar
	end
	self.head.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			self:begin(input, true)
		elseif input.UserInputType == Enum.UserInputType.MouseButton3 then
			self:beginPan(input)
		end
	end)
	root.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			app:guard(function()
				self:begin(input)
			end)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			self:contextMenu()
		elseif input.UserInputType == Enum.UserInputType.MouseButton3 then
			self:beginPan(input)
		end
	end)
	root.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement and self.drag then
			self.pointerDirty = true
		elseif input.UserInputType == Enum.UserInputType.MouseWheel then
			if self.drag then
				return
			end
			if Input:IsKeyDown(Enum.KeyCode.LeftControl) or Input:IsKeyDown(Enum.KeyCode.RightControl) then
				self:zoomAt(self:mouse().X, input.Position.Z > 0 and 1.2 or 1 / 1.2)
			elseif Input:IsKeyDown(Enum.KeyCode.LeftAlt) or Input:IsKeyDown(Enum.KeyCode.RightAlt) then
				self.yZoom =
					math.clamp((self.yZoom or 1) * (input.Position.Z > 0 and 1.2 or 1 / 1.2), 0.1, 30)
			elseif Input:IsKeyDown(Enum.KeyCode.LeftShift) or Input:IsKeyDown(Enum.KeyCode.RightShift) then
				app.offset = math.max(0, app.offset - input.Position.Z * 80 / app.zoom)
			else
				self.scroll = math.max(0, self.scroll - input.Position.Z * 30)
			end
			self:render()
		end
	end)
	root.InputEnded:Connect(function(input)
		self:inputEnded(input)
	end)
	table.insert(
		self.connections,
		Run.Heartbeat:Connect(function()
			if self.drag and self.pressInput then
				local p = self:mouse()
				if p ~= self.lastPointer then
					self.lastPointer = p
					app:guard(function()
						self:move()
					end)
				end
			end
		end)
	)
	table.insert(
		self.connections,
		Input.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseMovement and self.drag then
				self.pointerDirty = true
			end
		end)
	)
	table.insert(
		self.connections,
		Input.InputEnded:Connect(function(input)
			self:inputEnded(input)
		end)
	)
	table.insert(
		self.connections,
		Input.InputBegan:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.Escape and self.drag then
				self:cancel()
			end
		end)
	)
	root:GetPropertyChangedSignal('AbsoluteSize'):Connect(function()
		self:render()
	end)
	app:onChange(function(kind)
		if self.destroyed then
			return
		end
		if kind == 'time' then
			self:updatePlayhead()
		elseif kind ~= 'status' then
			self:render()
		end
	end)
	self:render()
	return self
end
function Canvas:zoomAt(x, factor)
	x = math.clamp(x, self:left(), math.max(self:left(), self.root.AbsoluteSize.X - 10))
	local app = self.app
	-- Navigation must not use the frame/key snapping used for editing.
	local time = app.offset + (x - self:left()) / app.zoom
	app.zoom = math.clamp(app.zoom * factor, 20, 1800)
	app.offset = math.max(0, time - (x - self:left()) / app.zoom)
end
function Canvas:beginPan(input)
	if self.drag or not self.app:clip() then
		return
	end
	self.drag = { kind = 'pan', start = self:mouse(), offset = self.app.offset, scroll = self.scroll }
	self:capture(input)
end
function Canvas:inputEnded(input)
	if
		self.drag
		and (
			(self.pressInput and input.UserInputType == self.pressInput.UserInputType)
			or (not self.pressInput and input.UserInputType == Enum.UserInputType.MouseButton1)
		)
	then
		self:finish()
	end
end
function Canvas:left()
	return self.compact and 180 or 240
end
function Canvas:ruler()
	return self.compact and 24 or 30
end
function Canvas:fit()
	local clip = self.app:clip()
	if not clip then
		return
	end
	self.app.offset = 0
	self.app.zoom = math.clamp((self.root.AbsoluteSize.X - self:left() - 40) / clip.duration, 20, 1800)
	self.yZoom = 1
	self:render()
end
function Canvas:emptyState(title, description, action, fn)
	local Controls = require(script.Parent.Controls)
	if self.compact then
		local width = math.max(120, self.root.AbsoluteSize.X - self:left() - 24)
		local panel = Controls.make('Frame', self.drawing, {
			Name = 'EmptyState',
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(self:left() + 12, self:ruler() + 4),
			Size = UDim2.fromOffset(width, 76),
		})
		local titleLabel = Controls.text(panel, title, 20)
		titleLabel.TextSize = 12
		local add = Controls.button(panel, action, fn, 0, true)
		add.Position, add.Size = UDim2.fromOffset(0, 26), UDim2.fromOffset(math.min(170, width), 24)
		add.TextSize = 11
		return
	end
	local width = math.min(430, math.max(self:left(), self.root.AbsoluteSize.X - self:left() - 44))
	local x = self:left() + (self.root.AbsoluteSize.X - self:left() - width) / 2
	local y = math.max(48, (self.root.AbsoluteSize.Y - 190) / 2)
	local panel = Controls.make('Frame', self.drawing, {
		Name = 'EmptyState',
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, 190),
	})
	Controls.column(panel, 12)
	local heading = Controls.text(panel, title, 30, Color3.fromRGB(233, 238, 248))
	heading.Font = Enum.Font.GothamMedium
	heading.TextSize = 18
	local note = Controls.note(panel, description)
	note.TextSize = 13
	local r = Controls.row(panel, 34)
	local b = Controls.button(r, action, fn, 0, true)
	b.Size = UDim2.fromOffset(160, 34)
	local hint = label(self.drawing, '● Arm   • Mute', 16, 42, 210)
	hint.TextSize = 12
	label(self.drawing, 'Tracks appear here when you', 16, 78, 220).TextSize = 12
	label(self.drawing, 'add objects or properties.', 16, 98, 220).TextSize = 12
end
function Canvas:mouse()
	if self.app.widget then
		return self.app.widget:GetRelativeMousePosition() - self.root.AbsolutePosition
	end
	return Input:GetMouseLocation() - self.root.AbsolutePosition
end
function Canvas:x(time)
	return self:left() + (time - self.app.offset) * self.app.zoom
end
function Canvas:timeAt(x)
	local clip = self.app:clip()
	if not clip then
		return 0
	end
	local time, guide = Timeline.snap(
		clip,
		(x - self:left()) / self.app.zoom + self.app.offset,
		self:snapEnabled(),
		8 / self.app.zoom,
		nil,
		nil
	)
	self.snapGuide = guide
	return time
end
function Canvas:snapEnabled()
	return self.app.snap
		and not Input:IsKeyDown(Enum.KeyCode.LeftAlt)
		and not Input:IsKeyDown(Enum.KeyCode.RightAlt)
end
function Canvas:capture(input)
	if not input then
		return
	end
	if self.release then
		self.release:Disconnect()
	end
	self.pressInput = input
	self.release = input:GetPropertyChangedSignal('UserInputState'):Connect(function()
		if input.UserInputState == Enum.UserInputState.End then
			self:finish()
		elseif input.UserInputState == Enum.UserInputState.Cancel then
			self:cancel()
		end
	end)
end
function Canvas:releaseCapture()
	if self.release then
		self.release:Disconnect()
		self.release = nil
	end
	self.pressInput, self.lastPointer, self.snapGuide = nil, nil, nil
end
function Canvas:cancel()
	self.drag = nil
	self.app:endDraft(false)
	self:releaseCapture()
	local marker = self.root:FindFirstChild('DragMarker')
	if marker then
		marker:Destroy()
	end
	self:render()
end
function Canvas:updatePlayhead()
	self.playhead.Position = UDim2.fromOffset(self:x(self.app.time), self:ruler())
	self.playhead.Size = UDim2.fromOffset(1, math.max(1, self.root.AbsoluteSize.Y - self:ruler()))
	self.playhead.Visible = self.app:clip() ~= nil
		and self:x(self.app.time) >= self:left()
		and self:x(self.app.time) <= self.root.AbsoluteSize.X
	self.head.Position = UDim2.fromOffset(self:x(self.app.time) - 7, 3)
	self.head.Visible = self.playhead.Visible
		and self:x(self.app.time) >= self:left()
		and self:x(self.app.time) <= self.root.AbsoluteSize.X
	self.snapLine.Visible = self.snapGuide ~= nil and self.drag ~= nil
	if self.snapLine.Visible then
		self.snapLine.Position = UDim2.fromOffset(self:x(self.snapGuide), self:ruler())
		self.snapLine.Size = self.playhead.Size
	end
end
function Canvas:hit(x, y, data, radius)
	table.insert(self.hits, { x = x, y = y, radius = radius or 9, data = data })
end
function Canvas:graphValue(track, time, segmentIndex)
	local values, speeds, total = Evaluate.components(track, time, segmentIndex)
	if not values then
		return 0
	end
	local component = self.app.component
	if self.app.view == 'Speed Graph' then
		if component == 0 then
			return total or 0
		end
		return speeds[component] or 0
	end
	return type(values) == 'table' and values[math.max(1, component)] or 0
end
function Canvas:keyValue(track, key, side)
	if self.app.view ~= 'Speed Graph' then
		return key.value[math.max(1, self.app.component)]
	end
	local i = Keyframes.index(track, key)
	return Keyframes.velocity(track, key, side or (i < #track.keys and 'out' or 'in'), self.app.component)
end
function Canvas:bestHit(p)
	local best, distance, region
	for _, hit in self.hits do
		if hit.rect then
			local r = hit.rect
			if p.X >= r[1] and p.X <= r[1] + r[3] and p.Y >= r[2] and p.Y <= r[2] + r[4] then
				region = hit.data
			end
			continue
		end
		local d = (p - Vector2.new(hit.x, hit.y)).Magnitude
		if d <= hit.radius and (not distance or d <= distance) then
			best, distance = hit.data, d
		end
	end
	return best or region
end
function Canvas:contextMenu()
	if self.drag then
		self:cancel()
	end
	local p = self:mouse()
	local hit = self:bestHit(p)
	if hit and hit.key and self.app.requestKeyMenu then
		self.app.requestKeyMenu(p, hit)
	elseif hit and hit.track and self.app.requestTrackMenu then
		self.app.requestTrackMenu(p, hit)
	end
end
function Canvas:trackRows(clip)
	local groups, order, rows = {}, {}, {}
	local filter = string.lower(self.filter or '')
	for _, track in clip.tracks do
		if
			filter ~= ''
			and not string.find(
				string.lower(track.name .. ' ' .. (track.property or track.kind)),
				filter,
				1,
				true
			)
		then
			continue
		end
		local id = track.binding or track.kind
		if not groups[id] then
			groups[id] =
				{ id = id, name = track.name:match('^(.-) · ') or track.binding or track.kind, tracks = {} }
			table.insert(order, id)
		end
		table.insert(groups[id].tracks, track)
	end
	local y = 0
	for _, id in order do
		local group = groups[id]
		table.insert(rows, { kind = 'group', group = group, top = y, height = self.compact and 20 or 26 })
		y += self.compact and 20 or 26
		if not self.collapsed[id] or filter ~= '' then
			for _, track in group.tracks do
				table.insert(
					rows,
					{ kind = 'track', track = track, top = y, height = self.compact and 22 or 32 }
				)
				y += self.compact and 22 or 32
			end
		end
	end
	return rows, y
end
function Canvas:region(x, y, w, h, data)
	table.insert(self.hits, { x = x + w / 2, y = y + h / 2, rect = { x, y, w, h }, data = data })
end
function Canvas:renderTracks(clip, width, height)
	local rows, content = self:trackRows(clip)
	self.contentHeight = content
	self.scroll = math.clamp(self.scroll, 0, math.max(0, content - (height - self:ruler() - 16)))
	for _, row in rows do
		local y = self:ruler() + 4 + row.top - self.scroll
		local middle, inset = y + row.height / 2, row.height / 2 - 10
		if y < self:ruler() + 2 or y + row.height > height - 12 then
			continue
		end
		local rowWidth = self.app.view == 'Dope Sheet' and width - 10 or (self:left() - 1)
		if row.kind == 'group' then
			frame(self.drawing, 'GroupBackground', 0, y, rowWidth, row.height, Color3.fromRGB(29, 29, 32)).ZIndex =
				1
			local title = label(
				self.drawing,
				(self.collapsed[row.group.id] and '▸ ' or '▾ ') .. row.group.name,
				10,
				y + 3,
				self:left() - 18
			)
			title.TextColor3 = Color3.fromRGB(126, 177, 234)
			title.TextTruncate = Enum.TextTruncate.AtEnd
			self:region(0, y, (self:left() - 1), row.height, { kind = 'group', group = row.group })
		else
			local track = row.track
			if track.id == self.app.trackId then
				frame(self.drawing, 'SelectedTrack', 0, y, rowWidth, row.height, Color3.fromRGB(48, 48, 54)).ZIndex =
					1
			end
			frame(self.drawing, 'RowDivider', 0, y + row.height - 1, rowWidth, 1, colors.grid)
			local name = track.property and track.property:gsub('%$', '') or track.name
			local text = label(self.drawing, name, 58, y + inset, self:left() - 86)
			text.TextTruncate = Enum.TextTruncate.AtEnd
			local arm = label(
				self.drawing,
				track.kind == 'Property' and (track.armed and '●' or '○') or '◆',
				24,
				y + inset,
				18
			)
			arm.TextColor3 = track.armed and Color3.fromRGB(239, 105, 113) or colors.text
			label(self.drawing, track.enabled == false and '×' or '•', 43, y + inset, 15)
			label(self.drawing, '×', self:left() - 22, y + inset, 16).TextColor3 =
				Color3.fromRGB(160, 160, 167)
			self:region(56, y, self:left() - 86, row.height, { kind = 'track', track = track })
			if track.kind == 'Property' then
				self:hit(31, middle, { kind = 'arm', track = track }, 9)
			end
			self:hit(49, middle, { kind = 'mute', track = track }, 8)
			self:hit(self:left() - 15, middle, { kind = 'deleteTrack', track = track }, 9)
			if self.app.view == 'Dope Sheet' then
				local first, last
				for _, key in track.keys do
					local x = self:x(key.time)
					first, last = math.min(first or x, x), math.max(last or x, x)
					if track.kind == 'Animation' then
						local finish = math.min(clip.duration, key.time + (key.duration or clip.duration))
						local endX = self:x(finish)
						local left, right = math.max(self:left(), x), math.min(width - 10, endX)
						if right > left then
							frame(
								self.drawing,
								'AnimationSpan',
								left,
								middle - 5,
								right - left,
								10,
								Color3.fromRGB(67, 91, 118)
							).ZIndex =
								3
							self:region(
								left,
								middle - 8,
								right - left,
								16,
								{ kind = 'key', track = track, key = key }
							)
							if right - left > 85 then
								label(
									self.drawing,
									string.format('%.2f s', finish - key.time),
									left + 10,
									middle - 11,
									right - left - 20
								).ZIndex =
									4
							end
						end
						if endX >= self:left() and endX <= width - 10 and finish > key.time then
							keyGlyph(
								self.drawing,
								endX,
								middle,
								self.app.selected[key.id] and colors.selected or colors.accent,
								'Linear'
							)
							self:hit(
								endX,
								middle,
								{ kind = 'mediaEnd', track = track, key = key, time = finish }
							)
						end
					end
					if x >= self:left() and x <= width - 10 then
						keyGlyph(
							self.drawing,
							x,
							middle,
							self.app.selected[key.id] and colors.selected or colors.accent,
							Keyframes.shape(track, key)
						)
						self:hit(x, middle, { kind = 'key', track = track, key = key })
					end
				end
				if track.kind ~= 'Animation' and first and last and last > first then
					frame(
						self.drawing,
						'TrackSpan',
						math.max(self:left(), first),
						middle,
						math.max(0, math.min(width - 10, last) - math.max(self:left(), first)),
						1,
						Color3.fromRGB(107, 107, 114)
					).ZIndex =
						3
				end
			end
		end
	end
	if #rows == 0 and self.filter ~= '' then
		label(self.drawing, 'No matching tracks', 18, 42, 210)
	end
end
function Canvas:updateScrollbars(clip, width, height)
	if not self.timeScrollbar then
		return
	end
	self.syncingScroll = true
	local visible = math.max(1, width - self:left() - 10)
	local length = math.max(visible, clip.duration * self.app.zoom + 16)
	self.app.offset = math.clamp(self.app.offset, 0, math.max(0, (length - visible) / self.app.zoom))
	self.timeScrollbar.Position = UDim2.fromOffset(self:left(), height - 12)
	self.timeScrollbar.Size = UDim2.fromOffset(visible, 12)
	self.timeScrollbar.CanvasSize = UDim2.fromOffset(length, 0)
	self.timeScrollbar.CanvasPosition = Vector2.new(self.app.offset * self.app.zoom, 0)
	self.trackScrollbar.Position = UDim2.fromOffset(width - 10, self:ruler() + 2)
	self.trackScrollbar.Size = UDim2.fromOffset(10, math.max(1, height - self:ruler() - 14))
	self.trackScrollbar.CanvasSize = UDim2.fromOffset(0, self.contentHeight or 0)
	self.trackScrollbar.CanvasPosition = Vector2.new(0, self.scroll)
	self.syncingScroll = false
end
function Canvas:render()
	local pool = drawPools[self.drawing]
	pool.cursor = 0
	pool.compact = self.compact
	local managed = {}
	for _, item in pool.items do
		item.Visible = false
		managed[item] = true
	end
	for _, child in self.drawing:GetChildren() do
		if not managed[child] then
			child:Destroy()
		end
	end
	self.hits = {}
	local app = self.app
	local clip = app:clip()
	if clip and self.clipId ~= clip.id then
		self.clipId = clip.id
		self.scroll = 0
		self.collapsed = {}
	end
	local width, height = self.root.AbsoluteSize.X, self.root.AbsoluteSize.Y
	if width < 1 or height < 1 then
		return
	end
	if clip then
		local visible = math.max(1, width - self:left() - 10)
		app.offset =
			math.clamp(app.offset, 0, math.max(0, (clip.duration * app.zoom + 16 - visible) / app.zoom))
	end
	frame(self.drawing, 'TrackHeader', 0, 0, (self:left() - 1), height, Color3.fromRGB(26, 26, 29))
	frame(
		self.drawing,
		'RulerBackground',
		self:left(),
		0,
		width - self:left(),
		self:ruler(),
		Color3.fromRGB(34, 34, 37)
	).ZIndex =
		8

	if not clip then
		self:emptyState(
			'Create your first animation',
			'A clip holds the movement, properties and camera shots for one animation.',
			'+ New Clip',
			function()
				if app.requestNew then
					app.requestNew()
				end
			end
		)
		self:updatePlayhead()
		return
	end
	local tick = 1
	while tick * app.zoom < 65 do
		tick *= 2
	end
	while tick * app.zoom > 160 do
		tick /= 2
	end
	for i = math.floor(app.offset / tick), math.ceil((app.offset + (width - self:left()) / app.zoom) / tick) do
		local time = i * tick
		local x = self:x(time)
		if x >= self:left() then
			frame(
				self.drawing,
				'TimeGrid',
				x,
				self:ruler(),
				1,
				height - self:ruler(),
				app.view == 'Dope Sheet' and colors.grid or Color3.fromRGB(32, 32, 35)
			)
			local caption = self.timeUnits == 'Frames' and string.format('%df', math.round(time * clip.fps))
				or string.format('%g', time)
			label(self.drawing, caption, x + 4, 4, 65).ZIndex = 9
		end
	end
	if #clip.tracks == 0 then
		self:emptyState(
			'What would you like to animate?',
			'Select an object in Explorer, then Add Selected. Move the playhead, change the object and Insert Key to continue.',
			'+ Add Selected',
			function()
				if app.requestAdd then
					app.requestAdd()
				end
			end
		)
		self:updatePlayhead()
		return
	end
	self:renderTracks(clip, width, height)
	self:updateScrollbars(clip, width, height)
	if app.view ~= 'Dope Sheet' then
		local track = app:track()
		if not track or track.kind ~= 'Property' or not Value.components[track.valueType] then
			label(self.drawing, 'Select a numeric property track', self:left() + 24, self:ruler() + 15, 350)
			self:updatePlayhead()
			return
		end
		if app.component > #Value.components[track.valueType] then
			app.component = 1
		end
		if app.component == 0 and (app.view ~= 'Speed Graph' or not track.spatial) then
			app.component = 1
		end
		if app.view == 'Speed Graph' and track.spatial and app.component >= 1 and app.component <= 3 then
			app.component = 0
		end
		local angular = track.property == 'Rotation'
			or track.property == 'Roll'
			or (track.valueType == 'CFrame' and app.component >= 4)
		local pixels = (track.valueType == 'UDim2' and app.component % 2 == 0)
			or (track.valueType == 'UDim' and app.component == 2)
		local units = if app.component == 0
			then 'studs/sec'
			elseif angular then 'deg/sec'
			elseif pixels then 'px/sec'
			else 'units/sec'
		local minY, maxY = math.huge, -math.huge
		for index = 1, #track.keys - 1 do
			local a, b = track.keys[index], track.keys[index + 1]
			local outInf, inInf = Curve.influences(a.outInfluence, b.inInfluence)
			local steps = a.interpolation == 'Bezier' and 64 or 1
			for sample = 0, steps do
				local u = sample / steps
				-- Parameter-space samples also catch peaks on very short, eased segments.
				local progress = steps > 1 and Curve.cubic(0, outInf, 1 - inInf, 1, u) or u
				local v = self:graphValue(track, a.time + (b.time - a.time) * progress, index)
				minY, maxY = math.min(minY, v), math.max(maxY, v)
			end
		end
		for _, key in track.keys do
			for _, side in { 'in', 'out' } do
				local v = self:keyValue(track, key, side)
				minY = math.min(minY, v)
				maxY = math.max(maxY, v)
			end
		end
		if minY == math.huge then
			minY, maxY = 0, 1
		end
		if app.view == 'Speed Graph' then
			minY, maxY = math.min(0, minY), math.max(0, maxY)
		end
		local nonnegative, nonpositive = minY >= 0, maxY <= 0
		local padding = math.max(app.view == 'Speed Graph' and 0.000001 or 0.1, (maxY - minY) * 0.15)
		minY -= padding
		maxY += padding
		if app.view == 'Speed Graph' and (app.component == 0 or nonnegative) then
			minY = 0
		elseif app.view == 'Speed Graph' and nonpositive then
			maxY = 0
		end
		local center = (minY + maxY) / 2
		local span = (maxY - minY) / (self.yZoom or 1)
		minY = center - span / 2
		maxY = center + span / 2
		if self.drag and self.drag.graph and not self.drag.autoFit then
			minY, maxY = self.drag.graph.min, self.drag.graph.max
		end
		self.graph = {
			min = minY,
			max = maxY,
			top = self:ruler() + (self.compact and 18 or 27),
			bottom = math.max(self:ruler() + 20, height - (self.compact and 18 or 32)),
		}
		local function y(v)
			return self.graph.bottom - (v - minY) / (maxY - minY) * (self.graph.bottom - self.graph.top)
		end
		frame(
			self.drawing,
			'GraphBackground',
			self:left(),
			self:ruler() + 2,
			width - self:left(),
			height - self:ruler() - 14,
			Color3.fromRGB(48, 48, 50)
		).ZIndex =
			1
		local divisions = self.compact and height < 200 and 2 or 4
		for i = 0, divisions do
			local v = minY + (maxY - minY) * i / divisions
			local py = y(v)
			frame(
				self.drawing,
				'ValueGrid',
				self:left(),
				py,
				width - self:left(),
				1,
				Color3.fromRGB(32, 32, 35)
			)
			local caption = string.format(maxY - minY < 1 and '%.4g' or '%.2f', v)
			if i == divisions and app.view == 'Speed Graph' then
				caption ..= ' ' .. units
			end
			local valueLabel = label(
				self.drawing,
				caption,
				self:left() + 8,
				py - (self.compact and 18 or 22),
				i == divisions and 180 or 70
			)
			valueLabel.TextXAlignment = Enum.TextXAlignment.Left
			valueLabel.TextSize = 11
		end
		if minY <= 0 and maxY >= 0 then
			frame(
				self.drawing,
				'ZeroLine',
				self:left(),
				y(0),
				width - self:left(),
				1,
				Color3.fromRGB(143, 143, 148)
			).ZIndex =
				3
		end
		-- Never join across segments: one-sided velocities may be discontinuous.
		for index = 1, #track.keys - 1 do
			local a, b = track.keys[index], track.keys[index + 1]
			local left, right = math.max(self:left(), self:x(a.time)), math.min(width, self:x(b.time))
			local steps = math.max(1, math.ceil((right - left) / 6))
			local previous
			if right >= left then
				for sample = 0, steps do
					local x = left + (right - left) * sample / steps
					local time = math.clamp((x - self:left()) / app.zoom + app.offset, a.time, b.time)
					local point = Vector2.new(x, y(self:graphValue(track, time, index)))
					if previous then
						line(self.drawing, previous, point, colors.accent, 2)
					end
					previous = point
				end
			end
		end
		for index, key in track.keys do
			local x = self:x(key.time)
			if x < self:left() or x >= width then
				continue
			end
			local value = self:keyValue(track, key)
			local sides = if app.view == 'Speed Graph' and #track.keys > 1
				then (index == 1 and { 'out' } or index == #track.keys and { 'in' } or { 'in', 'out' })
				else { 'value' }
			for _, side in sides do
				local py = y(self:keyValue(track, key, side == 'value' and nil or side))
				keyGlyph(
					self.drawing,
					x,
					py,
					app.selected[key.id] and colors.selected or colors.accent,
					Keyframes.shape(track, key)
				)
				self:hit(x, py, { kind = 'graphKey', track = track, key = key, side = side, index = index })
			end
			if not app.selected[key.id] then
				continue
			end
			for _, side in { 'in', 'out' } do
				local other = track.keys[index + (side == 'in' and -1 or 1)]
				if not other then
					continue
				end
				local sign, dt = side == 'in' and -1 or 1, math.abs(other.time - key.time)
				local segmentA, segmentB =
					if side == 'in' then other else key, if side == 'in' then key else other
				local outInf, inInf = Curve.influences(segmentA.outInfluence, segmentB.inInfluence)
				local influence = side == 'in' and inInf or outInf
				local hx = x + sign * dt * influence * app.zoom
				local anchorValue = if app.view == 'Speed Graph'
					then self:keyValue(track, key, side)
					else value
				local hv = anchorValue
				if app.view == 'Value Graph' then
					local c = math.max(1, app.component)
					if track.spatial and c <= 3 then
						hv = value
							+ (
								key[side == 'in' and 'pathIn' or 'pathOut']
									and key[side == 'in' and 'pathIn' or 'pathOut'][c]
								or (other.value[c] - value) / 3
							)
					else
						hv = value + sign * Keyframes.velocity(track, key, side, c) * dt * influence
					end
				end
				local hy = y(hv)
				line(self.drawing, Vector2.new(x, y(anchorValue)), Vector2.new(hx, hy), colors.selected, 1)
				dot(self.drawing, hx, hy, 7, colors.selected, false)
				self:hit(hx, hy, { kind = 'handle', track = track, key = key, side = side, index = index })
			end
		end
	end
	if self.drag and self.drag.kind == 'box' then
		local a, b = self.drag.start, self:mouse()
		local r = frame(
			self.drawing,
			'Selection',
			math.min(a.X, b.X),
			math.min(a.Y, b.Y),
			math.abs(a.X - b.X),
			math.abs(a.Y - b.Y),
			colors.accent
		)
		r.BackgroundTransparency = 0.8
	end
	self:updatePlayhead()
end
function Canvas:begin(input, forceScrub)
	local app = self.app
	if not app:clip() then
		return
	end
	local p = self:mouse()
	local shift = Input:IsKeyDown(Enum.KeyCode.LeftShift)
	if self.drag then
		return
	end
	if (forceScrub or p.Y < self:ruler()) and p.X >= self:left() then
		if app.player then
			app.player:Pause()
		end
		self.drag = { kind = 'scrub', startTime = app.time }
		self:capture(input)
		app:seek(self:timeAt(p.X))
		return
	end
	local best = self:bestHit(p)
	if best then
		if best.kind == 'group' then
			self.collapsed[best.group.id] = not self.collapsed[best.group.id]
			self:render()
			return
		end
		if best.kind == 'deleteTrack' then
			app:deleteTrack(best.track.id)
			return
		end
		if best.kind == 'arm' or best.kind == 'mute' then
			app:edit('Track settings', function()
				if best.kind == 'arm' then
					best.track.armed = not best.track.armed
				else
					best.track.enabled = best.track.enabled == false
				end
			end)
			return
		end
		app.trackId = best.track.id
		if app.view == 'Speed Graph' and best.track.spatial and best.kind == 'track' then
			app.component = 0
		end
		if best.kind == 'track' then
			app:emit()
			return
		end
		if not shift and not app.selected[best.key.id] then
			app.selected = {}
		end
		if shift and app.selected[best.key.id] then
			app.selected[best.key.id] = nil
		else
			app.selected[best.key.id] = true
		end
		self.drag = {
			kind = best.kind == 'key' and 'keys' or best.kind,
			start = p,
			delta = 0,
			hit = best,
			original = Value.copy(best.key),
			graph = self.graph and table.clone(self.graph),
			autoFit = app.view == 'Speed Graph' and best.kind == 'handle',
			speed = best.kind == 'handle' and self:keyValue(best.track, best.key, best.side),
			lastY = p.Y,
		}
		if self.drag.autoFit then
			self.yZoom = 1
		end
		self:capture(input)
		app:emit()
	elseif p.X >= self:left() then
		if math.abs(p.X - self:x(app.time)) <= 6 then
			self.drag = { kind = 'scrub', startTime = app.time }
			self:capture(input)
			app:seek(self:timeAt(p.X))
			return
		end
		if not shift then
			app.selected = {}
		end
		self.drag = { kind = 'box', start = p }
		self:capture(input)
		self:render()
	end
end
function Canvas:graphAt(y)
	local g = self.graph
	return g.min + (g.bottom - y) / math.max(1, g.bottom - g.top) * (g.max - g.min)
end
function Canvas:applyGraphDrag(clip, drag, p)
	local app, hit = self.app, drag.hit
	local track
	for _, t in clip.tracks do
		if t.id == hit.track.id then
			track = t
			break
		end
	end
	local key
	for _, k in track.keys do
		if k.id == hit.key.id then
			key = k
			break
		end
	end
	local c, value = math.max(1, app.component), self:graphAt(p.Y)
	if app.view == 'Speed Graph' and app.speedLocked == false then
		if drag.autoFit then
			-- Integrate pointer deltas in the currently displayed scale. A Fit caused
			-- by horizontal Influence edits must never change the endpoint velocity.
			local g = self.graph
			local scale = (g.max - g.min) / math.max(1, g.bottom - g.top)
			local zeroY = g.bottom + g.min / scale
			drag.speed = if p.Y >= zeroY
				then 0
				else math.max(0, drag.speed + (math.min(drag.lastY, zeroY) - p.Y) * scale)
			drag.lastY = p.Y
			value = drag.speed
		else
			value = math.max(0, value)
		end
	end
	if drag.kind == 'graphKey' then
		Timeline.apply(clip, { [key.id] = true }, { times = { [key.id] = self:timeAt(p.X) }, scale = 1 })
		if app.view == 'Value Graph' then
			key.value[c] = value
		elseif app.speedLocked == false then
			local sides = if key.handleMode == 'Aligned' or hit.side == 'value'
				then { 'in', 'out' }
				else { hit.side }
			for _, side in sides do
				Keyframes.setVelocity(track, key, side, app.component, value)
			end
		end
	else
		local index = Keyframes.index(track, key)
		local side = hit.side
		local other = track.keys[index + (side == 'in' and -1 or 1)]
		local dt = math.abs(other.time - key.time)
		local sign = side == 'in' and -1 or 1
		local linked = not Input:IsKeyDown(Enum.KeyCode.LeftAlt) and key.handleMode == 'Aligned'
		local requested = sign * (p.X - self:x(key.time)) / app.zoom / dt
		local influence = app.view == 'Speed Graph'
				and Keyframes.dragInfluence(track, key, side, requested, linked)
			or math.clamp(requested, 0.0001, 0.9999)
		if app.view == 'Speed Graph' then
			Keyframes.setVelocity(
				track,
				key,
				side,
				app.component,
				app.speedLocked == false and value or nil,
				influence,
				linked
			)
		elseif track.spatial and c <= 3 then
			Keyframes.bezier(track, side == 'in' and index - 1 or index)
			local field = side == 'in' and 'pathIn' or 'pathOut'
			key[field] = key[field] or { 0, 0, 0 }
			key[field][c] = value - key.value[c]
			if linked then
				local opposite = side == 'in' and 'pathOut' or 'pathIn'
				key[opposite] = key[opposite] or { 0, 0, 0 }
				key[opposite][c] = -key[field][c]
			end
		else
			Keyframes.setVelocity(
				track,
				key,
				side,
				c,
				(value - key.value[c]) / (sign * dt * influence),
				influence,
				linked
			)
		end
	end
end
function Canvas:move()
	local drag, app = self.drag, self.app
	if not drag then
		return
	end
	local p = self:mouse()
	if drag.kind == 'pan' then
		app.offset = math.max(0, drag.offset - (p.X - drag.start.X) / app.zoom)
		self.scroll = math.max(0, drag.scroll - (p.Y - drag.start.Y))
		self:render()
		return
	end
	if drag.kind == 'scrub' then
		app:seek(self:timeAt(p.X))
		return
	end
	if drag.kind == 'box' then
		self:render()
		return
	end
	if
		app.view == 'Speed Graph'
		and app.speedLocked ~= false
		and (drag.kind == 'handle' or drag.kind == 'graphKey')
		and math.abs(p.X - drag.start.X) < 2
		and not app.draft
	then
		return
	end
	if (p - drag.start).Magnitude < 2 and not app.draft then
		return
	end
	app:beginDraft()
	if not app.draft then
		return
	end
	if drag.kind == 'mediaEnd' then
		local ending = drag.hit.time + (p.X - drag.start.X) / app.zoom
		ending, self.snapGuide = Timeline.snap(
			app.draft.original,
			ending,
			self:snapEnabled(),
			8 / app.zoom,
			app.selected,
			app.time
		)
		app:updateDraft(function(clip)
			for _, track in clip.tracks do
				if track.id == drag.hit.track.id then
					for _, key in track.keys do
						if key.id == drag.hit.key.id then
							key.duration = math.clamp(
								ending - key.time,
								math.min(1 / clip.fps, clip.duration - key.time),
								clip.duration - key.time
							)
						end
					end
				end
			end
		end)
	elseif drag.kind == 'keys' then
		drag.delta, self.snapGuide = Timeline.dragDelta(
			app.draft.original,
			app.selected,
			(p.X - drag.start.X) / app.zoom,
			drag.original.time,
			self:snapEnabled(),
			8 / app.zoom,
			app.time
		)
		app:updateDraft(function(clip)
			Timeline.apply(clip, app.selected, Timeline.plan(clip, app.selected, drag.delta, nil, false))
		end)
	else
		app:updateDraft(function(clip)
			self:applyGraphDrag(clip, drag, p)
		end)
	end
end
function Canvas:finish()
	local drag = self.drag
	if not drag then
		return
	end
	local app, p = self.app, self:mouse()
	-- Include the final pointer position even if it arrived between Heartbeats.
	app:guard(function()
		self:move()
	end)
	self.drag = nil
	self:releaseCapture()
	if app.draft then
		app:endDraft(
			true,
			if drag.kind == 'keys'
				then 'Move keys'
				elseif drag.kind == 'mediaEnd' then 'Resize animation'
				else 'Edit ' .. app.view
		)
	elseif drag.kind == 'box' then
		local a = drag.start
		for _, hit in self.hits do
			if
				hit.data.key
				and hit.data.kind ~= 'handle'
				and hit.x >= math.min(a.X, p.X)
				and hit.x <= math.max(a.X, p.X)
				and hit.y >= math.min(a.Y, p.Y)
				and hit.y <= math.max(a.Y, p.Y)
			then
				app.selected[hit.data.key.id] = true
			end
		end
		app:emit()
	end
	self:render()
end
function Canvas:Destroy()
	self:cancel()
	self.destroyed = true
	self.drag = nil
	self:releaseCapture()
	for _, c in self.connections do
		c:Disconnect()
	end
	self.root:Destroy()
end
return Canvas
