local Controls = {}
local C = {
	bg = Color3.fromRGB(24, 24, 27),
	panel = Color3.fromRGB(32, 32, 36),
	button = Color3.fromRGB(46, 46, 52),
	text = Color3.fromRGB(235, 239, 247),
	muted = Color3.fromRGB(159, 171, 191),
	accent = Color3.fromRGB(64, 73, 88),
	gold = Color3.fromRGB(244, 219, 78),
	border = Color3.fromRGB(62, 62, 68),
	danger = Color3.fromRGB(177, 65, 79),
}
Controls.colors = C
function Controls.make(class, parent, props)
	local o = Instance.new(class)
	if parent and o:IsA('GuiObject') then
		o.LayoutOrder = #parent:GetChildren() + 1
	end
	if o:IsA('UIListLayout') then
		o.SortOrder = Enum.SortOrder.LayoutOrder
	end
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local make = Controls.make
function Controls.text(parent, value, height, color)
	return make('TextLabel', parent, {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, height or 24),
		Text = value,
		TextColor3 = color or C.muted,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
end
function Controls.column(parent, padding)
	return make(
		'UIListLayout',
		parent,
		{ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, padding or 8) }
	)
end
function Controls.row(parent, height)
	local o = make('Frame', parent, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height or 32) })
	make('UIListLayout', o, {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	})
	return o
end
function Controls.button(parent, label, fn, width, active)
	local o = make('TextButton', parent, {
		Name = label,
		Size = UDim2.new(width or 0.5, -8 * (1 - (width or 0.5)), 1, 0),
		BorderSizePixel = 0,
		BackgroundColor3 = active and C.accent or C.button,
		Text = label,
		TextColor3 = C.text,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		AutoButtonColor = true,
		Selectable = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	make('UICorner', o, { CornerRadius = UDim.new(0, 6) })
	o.Activated:Connect(function(input)
		if input and input.UserInputType == Enum.UserInputType.Keyboard then
			return
		end
		fn()
	end)
	return o
end
function Controls.field(parent, label, value, fn)
	local r = Controls.row(parent, 32)
	Controls.text(r, label, 32).Size = UDim2.new(0.43, 0, 1, 0)
	local box = make('TextBox', r, {
		Name = label,
		Size = UDim2.new(0.57, -8, 1, 0),
		BackgroundColor3 = C.bg,
		BorderSizePixel = 0,
		Text = tostring(value),
		ClearTextOnFocus = false,
		TextColor3 = C.text,
		Font = Enum.Font.Code,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	make('UICorner', box, { CornerRadius = UDim.new(0, 5) })
	make('UIPadding', box, { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 5) })
	make(
		'UIStroke',
		box,
		{ Color = C.border, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
	)
	box.FocusLost:Connect(function()
		fn(box.Text)
	end)
	return box
end
function Controls.chevron(parent)
	for i, angle in { 45, -45 } do
		make('Frame', parent, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, i == 1 and -19 or -15, 0.5, 1),
			Size = UDim2.fromOffset(6, 2),
			Rotation = angle,
			BorderSizePixel = 0,
			BackgroundColor3 = C.muted,
		})
	end
end
function Controls.vectorFields(parent, names, values, fn)
	for start = 1, #names, 3 do
		local r = Controls.row(parent, 54)
		local count = math.min(3, #names - start + 1)
		for c = start, math.min(start + 2, #names) do
			local cell = make(
				'Frame',
				r,
				{ BackgroundTransparency = 1, Size = UDim2.new(1 / count, -8 * (1 - 1 / count), 1, 0) }
			)
			local label = Controls.text(cell, names[c], 18)
			label.TextSize = 12
			local box = make('TextBox', cell, {
				Name = names[c],
				Position = UDim2.fromOffset(0, 21),
				Size = UDim2.new(1, 0, 0, 32),
				BackgroundColor3 = C.bg,
				BorderSizePixel = 0,
				ClearTextOnFocus = false,
				Text = string.format('%.3f', values[c]),
				Font = Enum.Font.Code,
				TextSize = 13,
				TextColor3 = C.text,
			})
			make('UICorner', box, { CornerRadius = UDim.new(0, 5) })
			make(
				'UIStroke',
				box,
				{ Color = C.border, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
			)
			box.FocusLost:Connect(function()
				local n = tonumber(box.Text)
				if n then
					fn(c, n)
				end
			end)
		end
	end
end
function Controls.section(parent, title)
	local o = make('Frame', parent, {
		Name = title,
		Size = UDim2.new(1, -10, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
	})
	make('UICorner', o, { CornerRadius = UDim.new(0, 8) })
	make('UIPadding', o, {
		PaddingTop = UDim.new(0, 14),
		PaddingBottom = UDim.new(0, 14),
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
	})
	Controls.column(o, 8)
	local label = Controls.text(o, title, 26, C.text)
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 14
	return o
end
function Controls.note(parent, value)
	local o = Controls.text(parent, value, 0)
	o.AutomaticSize = Enum.AutomaticSize.Y
	o.TextWrapped = true
	o.TextTruncate = Enum.TextTruncate.None
	o.TextYAlignment = Enum.TextYAlignment.Top
	o.LineHeight = 1.3
	return o
end
function Controls.tooltip(root, control, value)
	local tip
	local function hide()
		if tip then
			tip:Destroy()
			tip = nil
		end
	end
	control.MouseEnter:Connect(function()
		hide()
		tip = make('TextLabel', root, {
			Name = 'Tooltip',
			ZIndex = 100,
			BackgroundColor3 = C.button,
			BorderSizePixel = 0,
			TextColor3 = C.text,
			Text = value,
			Font = Enum.Font.Gotham,
			TextSize = 12,
			TextWrapped = true,
			Size = UDim2.fromOffset(260, 48),
		})
		local p = control.AbsolutePosition - root.AbsolutePosition
		tip.Position = UDim2.fromOffset(
			math.clamp(p.X, 8, math.max(8, root.AbsoluteSize.X - 268)),
			math.min(p.Y + control.AbsoluteSize.Y + 8, root.AbsoluteSize.Y - 56)
		)
		make('UICorner', tip, { CornerRadius = UDim.new(0, 6) })
		make('UIPadding', tip, { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) })
	end)
	control.MouseLeave:Connect(hide)
	if control:IsA('GuiButton') then
		control.Activated:Connect(hide)
	elseif control:IsA('TextBox') then
		control.Focused:Connect(hide)
	end
	control.Destroying:Connect(hide)
end
function Controls.menu(root, anchor, entries)
	local old = root:FindFirstChild('MenuLayer')
	if old then
		old:Destroy()
		return
	end
	local layer = make('TextButton', root, {
		Name = 'MenuLayer',
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = '',
		ZIndex = 50,
		AutoButtonColor = false,
	})
	layer.Activated:Connect(function()
		layer:Destroy()
	end)
	local h = math.min(#entries * 38 + 16, math.max(80, root.AbsoluteSize.Y - 16))
	local p = anchor.AbsolutePosition - root.AbsolutePosition
	local list = make('ScrollingFrame', layer, {
		Name = 'Options',
		ZIndex = 51,
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(
			math.clamp(p.X, 8, math.max(8, root.AbsoluteSize.X - 288)),
			math.clamp(p.Y + anchor.AbsoluteSize.Y + 6, 8, math.max(8, root.AbsoluteSize.Y - h - 8))
		),
		Size = UDim2.fromOffset(280, h),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
	})
	make('UICorner', list, { CornerRadius = UDim.new(0, 8) })
	make('UIStroke', list, { Color = C.border })
	make('UIPadding', list, {
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 8),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
	})
	Controls.column(list, 4)
	for _, entry in entries do
		local b = Controls.button(list, entry[1], function()
			if entry[4] then
				return
			end
			layer:Destroy()
			entry[2]()
		end, 1, entry[3])
		b.Size = UDim2.new(1, -4, 0, 34)
		b.ZIndex = 52
		b.Active = not entry[4]
		b.AutoButtonColor = not entry[4]
		b.TextTransparency = entry[4] and 0.55 or 0
	end
	return layer
end
function Controls.dialog(root, title, value, apply, destructive)
	local previous = root:FindFirstChild('DialogLayer')
	if previous then
		previous:Destroy()
	end
	local layer = make('Frame', root, {
		Name = 'DialogLayer',
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.4,
		Active = true,
		ZIndex = 100,
	})
	local dialogHeight = math.min(190, math.max(144, root.AbsoluteSize.Y - 16))
	local box = make('Frame', layer, {
		Name = title,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(math.min(440, root.AbsoluteSize.X - 24), dialogHeight),
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		ZIndex = 101,
	})
	make('UICorner', box, { CornerRadius = UDim.new(0, 8) })
	local heading = Controls.text(box, title, 28, C.text)
	heading.Position = UDim2.fromOffset(20, 16)
	heading.Size = UDim2.new(1, -40, 0, 28)
	heading.ZIndex = 102
	heading.TextSize = 16
	local input
	if destructive then
		input = Controls.text(box, value, 52, C.text)
		input.Position = UDim2.fromOffset(20, 54)
		input.Size = UDim2.new(1, -40, 0, math.min(52, dialogHeight - 124))
		input.TextWrapped = true
		input.ZIndex = 102
	else
		input = make('TextBox', box, {
			Name = 'AnimationName',
			Position = UDim2.fromOffset(20, 58),
			Size = UDim2.new(1, -40, 0, 34),
			Text = value,
			ClearTextOnFocus = false,
			BackgroundColor3 = C.bg,
			BorderSizePixel = 0,
			TextColor3 = C.text,
			Font = Enum.Font.Gotham,
			TextSize = 14,
			ZIndex = 102,
		})
	end
	local function commit()
		if apply(input.Text) then
			layer:Destroy()
		end
	end
	local cancel = Controls.button(box, 'Cancel', function()
		layer:Destroy()
	end, 0)
	cancel.Position = UDim2.new(1, -224, 1, -52)
	cancel.Size = UDim2.fromOffset(96, 32)
	cancel.ZIndex = 102
	local accept = Controls.button(box, destructive and 'Delete' or 'Save', commit, 0, true)
	accept.Position = UDim2.new(1, -116, 1, -52)
	accept.Size = UDim2.fromOffset(96, 32)
	accept.ZIndex = 102
	if destructive then
		accept.BackgroundColor3 = C.danger
	else
		input.FocusLost:Connect(function(enter)
			if enter and layer.Parent then
				commit()
			end
		end)
		task.defer(function()
			if layer.Parent then
				input:CaptureFocus()
			end
		end)
	end
	return layer
end
return Controls
