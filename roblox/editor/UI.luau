local Selection = game:GetService('Selection')
local Storage = require(script.Parent.Storage)
local Value = require(script.Parent.AnimationStudio.Value)
local Keyframes = require(script.Parent.Keyframes)
local Commands = require(script.Parent.Commands)
local Targets = require(script.Parent.AnimationStudio.Targets)
local Canvas = require(script.Parent.Canvas)
local UI = {}
UI.__index = UI
local Controls = require(script.Parent.Controls)
local C = Controls.colors
local make, text, column, row, button, field, section =
	Controls.make,
	Controls.text,
	Controls.column,
	Controls.row,
	Controls.button,
	Controls.field,
	Controls.section
local function asset(textValue)
	return if textValue:match('^%d+$') then 'rbxassetid://' .. textValue else textValue
end
function UI.new(plugin, app)
	local self = setmetatable({
		app = app,
		connections = {},
		propertyFilter = '',
		tab = 'Properties',
		advanced = false,
		trackSettings = false,
		inspectorVisible = false,
		plugin = plugin,
	}, UI)
	local savedOK, saved = pcall(function()
		return plugin:GetSetting('AnimationStudio.Compact')
	end)
	if savedOK and type(saved) == 'boolean' then
		self.layoutPreference = saved
	end
	local widget = plugin:CreateDockWidgetPluginGuiAsync(
		'AnimationStudio_v2',
		DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Bottom, false, false, 1400, 560, 520, 180)
	)
	widget.Title = 'Animation Studio 1.10.4'
	self.widget, app.widget = widget, widget
	self.root = make('Frame', widget, {
		Name = 'AnimationStudio',
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.bg,
		BorderSizePixel = 0,
		Active = true,
	})
	local root = self.root
	self.toolbar = plugin:CreateToolbar('Animation Studio')
	self.toggle =
		self.toolbar:CreateButton('Animation Studio', 'Open Animation Studio', 'rbxassetid://4458901886')
	self.toggle.Click:Connect(function()
		widget.Enabled = not widget.Enabled
	end)
	widget:GetPropertyChangedSignal('Enabled'):Connect(function()
		if not self.destroyed then
			self:setVisible(widget.Enabled)
		end
	end)
	local function bar(name, y, bottom)
		local panel = make('Frame', root, {
			Name = name,
			Position = bottom and UDim2.new(0, 10, 1, y) or UDim2.fromOffset(10, y),
			Size = UDim2.new(1, -20, 0, 30),
			BackgroundTransparency = 1,
		})
		make('UIListLayout', panel, {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 6),
			VerticalAlignment = Enum.VerticalAlignment.Center,
		})
		return panel
	end
	local function fixed(parent, title, fn, width, primary, tip)
		local b = button(parent, title, function()
			app:guard(fn)
		end, 0, primary)
		b.Size = UDim2.fromOffset(width, 30)
		if tip then
			Controls.tooltip(root, b, tip)
		end
		return b
	end
	local top = bar('PlaybackAndAnimation', 8)
	self.playbackBar = top
	self.modeButton = fixed(top, 'Compact', function()
		self:setCompact(not self.compact)
	end, 82, false, 'Switch between full and compact layouts. The choice is remembered.')
	self.startButton = fixed(top, '|<', function()
		self.commands:run('Start')
	end, 30, false, 'Clip start')
	self.previousButton = fixed(top, '<', function()
		self.commands:run('PreviousFrame')
	end, 26, false, 'Previous frame')
	self.playButton = fixed(top, 'Play', function()
		self.commands:run('Play')
	end, 58, true, 'Play / pause. Space works while the panel has focus.')
	self.stopButton = fixed(top, 'Stop', function()
		app:stop()
		app:emit()
	end, 48, false, 'Stop and restore the scene')
	self.nextButton = fixed(top, '>', function()
		self.commands:run('NextFrame')
	end, 26, false, 'Next frame')
	self.timeLabel = make('TextBox', top, {
		Name = 'PlayheadSeconds',
		Size = UDim2.fromOffset(78, 30),
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		TextColor3 = C.gold,
		Font = Enum.Font.Code,
		TextSize = 13,
		ClearTextOnFocus = false,
		Text = '0.000 s',
	})
	self.timeLabel.FocusLost:Connect(function()
		local n = tonumber(self.timeLabel.Text:match('[%-%d%.]+'))
		if n then
			app:seek(n)
		end
	end)
	local animationLabel = text(top, 'Animation', 30)
	self.animationLabel = animationLabel
	animationLabel.Size = UDim2.fromOffset(68, 30)
	self.clipButton = fixed(top, 'Choose animation', function()
		self:clipMenu()
	end, 220, false, 'Choose an animation clip')
	Controls.chevron(self.clipButton)
	self.newButton = fixed(top, 'New', function()
		app:newClip()
		self.canvas:fit()
	end, 50, true, 'Create a new animation')
	self.renameButton = fixed(top, 'Rename', function()
		self:renameAnimation()
	end, 68, false, 'Rename this animation')
	self.duplicateButton = fixed(top, 'Duplicate', function()
		app:duplicateClip()
		self.canvas:fit()
	end, 78, false, 'Duplicate this animation')
	self.deleteClipButton = fixed(top, 'Delete', function()
		self:deleteAnimation()
	end, 66, false, 'Delete this entire animation clip')
	local more
	more = fixed(top, '...', function()
		if self.compact or root.AbsoluteSize.X < 960 then
			self:compactMenu(more)
			return
		end
		Controls.menu(root, more, {
			{
				'Animation settings',
				function()
					self:setTab('Clip')
				end,
			},
			{
				'Wally runtime setup',
				function()
					self:setTab('Help')
					app:message(
						'Wally package: alqw/animation-studio@0.1.0. See Quick Help and the package README.'
					)
				end,
			},
			{
				'Install standalone runtime',
				function()
					app:edit('Install Animation Studio runtime', Storage.install, false)
					app:message('Runtime installed in ReplicatedStorage.AnimationStudio')
				end,
			},
			{
				'Create example scene',
				function()
					app:edit('Create Animation Studio demo', function()
						require(script.Parent.Demo)(app)
					end, false)
				end,
			},
			{
				'Quick Help',
				function()
					self:setTab('Help')
				end,
			},
		})
	end, 42, false, 'More animation commands')
	local tools = bar('TrackTools', 46)
	self.trackBar, self.moreButton = tools, more
	self.addButton = fixed(tools, '+ Add Selected', function()
		app:addSelection()
	end, 126, true, 'Add the selected object and its first key')
	self.addTrackButton = fixed(tools, '+ Track', function()
		self:setTab('Add')
	end, 78, false, 'Add a property, sound, event, animation or camera shot track')
	self.keyButton = fixed(tools, 'Insert Key', function()
		self.commands:run('Insert')
	end, 100, true, 'Record the current property value at the playhead')
	self.auto = fixed(tools, 'Auto Key: Off', function()
		app.autoKey = not app.autoKey
		app:emit()
	end, 110, false, 'Automatically key completed Studio edits on armed tracks')
	self.deleteButton = fixed(tools, 'Delete Keys', function()
		self.commands:run('Delete')
	end, 108, false, 'Delete selected keys. This does not delete the animation.')
	self.selectionLabel = text(tools, '0 keys', 30)
	self.selectionLabel.Size = UDim2.fromOffset(68, 30)
	self.camerasButton = fixed(tools, 'Cameras', function()
		self:setTab('Cameras')
	end, 80, false, 'Create and edit shot cameras')
	self.inspectorButton = fixed(tools, 'Inspector', function()
		self.inspectorVisible = not self.inspectorVisible
		self:layout()
		if self.inspectorVisible then
			self:renderInspector()
		end
	end, 88, false, 'Show / hide property inspector')
	self.helpButton = fixed(tools, 'Quick Help', function()
		self:setTab('Help')
	end, 82)
	self.durationLabel = fixed(tools, 'Duration', function()
		self:setTab('Clip')
	end, 110, false, 'Set the total timeline duration and FPS')
	self.canvasParent = make('Frame', root, {
		Name = 'TimelineWorkspace',
		Position = UDim2.fromOffset(0, 86),
		Size = UDim2.new(1, 0, 1, -150),
		BackgroundTransparency = 1,
	})
	self.canvas = Canvas.new(self.canvasParent, app)
	local searchBar = make('Frame', self.canvas.root, {
		Name = 'TrackSearchBar',
		Size = UDim2.fromOffset(239, 30),
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		ZIndex = 25,
	})
	self.searchBar = searchBar
	local add = button(searchBar, '+', function()
		self:setTab('Add')
	end, 0)
	self.searchAdd = add
	add.Position = UDim2.fromOffset(4, 3)
	add.Size = UDim2.fromOffset(26, 24)
	add.ZIndex = 26
	self.trackFilter = make('TextBox', searchBar, {
		Name = 'FilterTracks',
		Position = UDim2.fromOffset(38, 3),
		Size = UDim2.fromOffset(170, 24),
		BackgroundTransparency = 1,
		Text = '',
		PlaceholderText = 'Filter tracks',
		TextColor3 = C.text,
		PlaceholderColor3 = C.muted,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		ZIndex = 26,
	})
	self.trackFilter:GetPropertyChangedSignal('Text'):Connect(function()
		self.canvas.filter = self.trackFilter.Text
		self.canvas.scroll = 0
		self.canvas:render()
	end)
	local clearFilter = button(searchBar, '×', function()
		self.trackFilter.Text = ''
	end, 0)
	self.clearFilter = clearFilter
	clearFilter.Position = UDim2.fromOffset(211, 3)
	clearFilter.Size = UDim2.fromOffset(24, 24)
	clearFilter.ZIndex = 26
	self.right = make('Frame', root, {
		Name = 'InspectorPanel',
		Position = UDim2.new(1, -320, 0, 86),
		Size = UDim2.new(0, 320, 1, -150),
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Visible = false,
	})
	local tabs = make(
		'Frame',
		self.right,
		{ Position = UDim2.fromOffset(10, 8), Size = UDim2.new(1, -20, 0, 30), BackgroundTransparency = 1 }
	)
	make('UIListLayout', tabs, { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4) })
	self.tabs = {}
	for _, tab in { 'Properties', 'Cameras', 'Clip' } do
		self.tabs[tab] = button(tabs, tab, function()
			self:setTab(tab)
		end, 1 / 3)
	end
	self.inspector = make('ScrollingFrame', self.right, {
		Name = 'InspectorContents',
		Position = UDim2.fromOffset(10, 46),
		Size = UDim2.new(1, -16, 1, -50),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
	})
	column(self.inspector, 12)
	self.inspectorTabs = tabs
	self.closeInspector = button(self.right, '×', function()
		self.inspectorVisible = false
		self:layout()
	end, 0)
	self.closeInspector.Position = UDim2.new(1, -28, 0, 4)
	self.closeInspector.Size = UDim2.fromOffset(24, 24)
	self.closeInspector.ZIndex = 32
	local footer = bar('TimelineTools', -60, true)
	self.footer = footer
	self.compactView = fixed(footer, 'Timeline', function()
		self:viewMenu()
	end, 80, false, 'Timeline / Value Graph / Speed Graph')
	Controls.chevron(self.compactView)
	self.compactAdd = fixed(footer, '+', function()
		Controls.menu(root, self.compactAdd, {
			{
				'Add selected object',
				function()
					app:addSelection()
				end,
			},
			{
				'Add property / track...',
				function()
					self:setTab('Add')
				end,
			},
		})
	end, 28, false, 'Add selected object or a property / cutscene track')
	self.viewButtons = {}
	for _, view in { 'Dope Sheet', 'Value Graph', 'Speed Graph' } do
		local title = ({ ['Dope Sheet'] = 'Timeline', ['Value Graph'] = 'Value', ['Speed Graph'] = 'Speed' })[view]
		self.viewButtons[view] = fixed(footer, title, function()
			app.view = view
			if view == 'Speed Graph' and app:track() and app:track().spatial then
				app.component = 0
			end
			app:emit()
		end, view == 'Dope Sheet' and 90 or 64, false, view)
	end
	self.snap = fixed(footer, 'Snap: On', function()
		app.snap = not app.snap
		app:emit()
	end, 82, false, 'Snap to frames, keys and markers. Alt temporarily bypasses snapping.')
	self.loop = fixed(footer, 'Loop clip: Off', function()
		local clip = app:clip()
		if clip then
			app:settings(clip.duration, clip.fps, not clip.loop)
		end
	end, 108, false, 'Repeat the whole timeline from its start.')
	self.fitButton = fixed(footer, 'Fit', function()
		self.canvas:fit()
	end, 40, false, 'Fit the entire animation in view')
	self.units = fixed(footer, 'Seconds', function()
		self.canvas.timeUnits = self.canvas.timeUnits == 'Seconds' and 'Frames' or 'Seconds'
		self.units.Text = self.canvas.timeUnits
		self.canvas:render()
	end, 78, false, 'Ruler units: seconds / frames')
	self.componentButton = fixed(footer, 'Choose channel', function()
		self:channelMenu()
	end, 190, false, 'Choose the graph channel')
	Controls.chevron(self.componentButton)
	self.graphBar = self.componentButton
	self.presetButton = fixed(footer, 'Presets', function()
		self.commands:run('Presets')
	end, 84, false, 'Apply a ready-made curve to the selected keys. Curves stay editable.')
	Controls.chevron(self.presetButton)
	self.speedLock = fixed(
		footer,
		'Speed Y: Locked',
		function()
			if not app.draft then
				app.speedLocked = app.speedLocked == false
				app:emit()
			end
		end,
		108,
		false,
		'Locked: drag horizontally for time / Influence. Free: also edit speed vertically. Numerical velocity fields always remain available.'
	)
	self.zoomOut = fixed(footer, '−', function()
		app.zoom = math.max(20, app.zoom / 1.25)
		self.canvas:render()
	end, 28, false, 'Zoom out')
	self.zoomIn = fixed(footer, '+', function()
		app.zoom = math.min(1800, app.zoom * 1.25)
		self.canvas:render()
	end, 28, false, 'Zoom in')
	self.status = text(root, app.status, 22)
	self.status.Position = UDim2.new(0, 12, 1, -25)
	self.status.Size = UDim2.new(1, -24, 0, 22)
	self.status.TextSize = 12
	self.normalControls = {}
	for _, toolbar in { top, tools, footer } do
		local order = 0
		for _, control in toolbar:GetChildren() do
			if control:IsA('GuiObject') then
				order += 10
				control.LayoutOrder = order
				self.normalControls[control] =
					{ parent = toolbar, size = control.Size, order = order, textSize = control.TextSize }
			end
		end
	end
	local function reflow()
		self:layout()
	end
	root:GetPropertyChangedSignal('AbsoluteSize'):Connect(reflow)
	app.requestAdd = function()
		app:addSelection()
	end
	app.requestNew = function()
		app:newClip()
		self.canvas:fit()
	end
	app:onChange(function(kind)
		if self.destroyed then
			return
		end
		self.status.Text = app.status
		if kind == 'status' then
			return
		end
		self:updateTop()
		if kind == 'draft' then
			self:updateDraftFields()
			app.cameras:path(app:track(), Storage.bindings())
		elseif kind ~= 'time' then
			self:renderInspector()
		end
	end)
	table.insert(
		self.connections,
		Selection.SelectionChanged:Connect(function()
			if widget.Enabled then
				self:renderInspector()
			end
		end)
	)
	self.commands = Commands.new(plugin, self)
	app.requestKeyMenu = function(position, hit)
		self:keyMenu(position, hit)
	end
	app.requestTrackMenu = function(position, hit)
		self:trackMenu(position, hit)
	end
	app.cancelGesture = function()
		self:cancelGesture()
	end
	self:setVisible(widget.Enabled)
	reflow()
	self:updateTop()
	self:renderInspector()
	return self
end
function UI:layout()
	if self.layingOut then
		return
	end
	self.layingOut = true
	local width, height = self.root.AbsoluteSize.X, self.root.AbsoluteSize.Y
	local compact = self.layoutPreference
	if compact == nil then
		compact = width < 960 or height < 340
	end
	if self.canvas.drag and self.compact ~= compact then
		self.canvas:cancel()
	end
	self.compact, self.canvas.compact = compact, compact
	for control, normal in self.normalControls do
		control.Parent, control.Size, control.LayoutOrder = normal.parent, normal.size, normal.order
		control.TextSize = compact and 11 or normal.textSize
		control.Visible = true
	end
	local margin, barHeight = compact and 6 or 10, compact and 24 or 30
	for _, toolbar in { self.playbackBar, self.trackBar, self.footer } do
		toolbar.Size = UDim2.new(1, -margin * 2, 0, barHeight)
		toolbar:FindFirstChildOfClass('UIListLayout').Padding = UDim.new(0, compact and 4 or 6)
	end
	self.playbackBar.Position = UDim2.fromOffset(margin, compact and 4 or 8)
	self.trackBar.Visible = not compact
	self.footer.Position = UDim2.new(0, margin, 1, compact and -28 or -60)
	self.status.Visible = not compact
	self.compactView.Visible, self.compactAdd.Visible = compact, compact
	self.viewButtons['Value Graph'].Text = compact and 'Value Graph' or 'Value'
	self.viewButtons['Speed Graph'].Text = compact and 'Speed Graph' or 'Speed'
	self.modeButton.Text = compact and 'Full UI' or 'Compact'
	local top, bottom = compact and 34 or 86, compact and 34 or 64
	self.canvasParent.Position = UDim2.fromOffset(0, top)
	self.canvasParent.Size =
		UDim2.new(1, not compact and self.inspectorVisible and -320 or 0, 1, -top - bottom)
	local panelWidth = compact and math.min(300, width - 20) or 320
	self.right.Visible = self.inspectorVisible
	self.right.Position = UDim2.new(1, -panelWidth, 0, top)
	self.right.Size = UDim2.new(0, panelWidth, 1, -top - bottom)
	self.right.ZIndex = 30
	self.right.Active = true
	self.closeInspector.Visible = compact
	self.inspectorTabs.Position = UDim2.fromOffset(10, compact and 4 or 8)
	self.inspectorTabs.Size = UDim2.new(1, compact and -48 or -20, 0, compact and 24 or 30)
	self.inspector.Position = UDim2.fromOffset(10, compact and 34 or 46)
	self.inspector.Size = UDim2.new(1, -16, 1, compact and -38 or -50)
	self:layerInspector()
	self.searchBar.Size = UDim2.fromOffset(self.canvas:left() - 1, self.canvas:ruler())
	self.searchAdd.Position = UDim2.fromOffset(4, compact and 2 or 3)
	self.searchAdd.Size = UDim2.fromOffset(26, compact and 20 or 24)
	self.canvas.head.Size = UDim2.fromOffset(14, compact and 18 or 22)
	self.trackFilter.Size = UDim2.fromOffset(self.canvas:left() - 70, compact and 22 or 30)
	self.trackFilter.TextSize = compact and 11 or 13
	self.clearFilter.Position = UDim2.fromOffset(self.canvas:left() - 29, compact and 0 or 3)
	if compact then
		for _, control in self.viewButtons do
			control.Visible = false
		end
		self.animationLabel.Visible = false
		local function small(control, w, order)
			control.Size = UDim2.fromOffset(w, 24)
			if order then
				control.LayoutOrder = order
			end
		end
		small(self.modeButton, 56)
		small(self.startButton, 22)
		small(self.previousButton, 22)
		small(self.playButton, 44)
		small(self.stopButton, 40)
		small(self.nextButton, 22)
		small(self.timeLabel, 60)
		small(self.clipButton, math.clamp(width - 286, 110, 260))
		small(self.newButton, 42)
		small(self.renameButton, 56)
		small(self.duplicateButton, 64)
		small(self.deleteClipButton, 50)
		self.camerasButton.Parent, self.inspectorButton.Parent, self.helpButton.Parent =
			self.playbackBar, self.playbackBar, self.playbackBar
		small(self.camerasButton, 60, 150)
		small(self.inspectorButton, 66, 160)
		small(self.helpButton, 60, 170)
		small(self.moreButton, 28)
		self.moreButton.LayoutOrder = 180
		for _, control in
			{ self.keyButton, self.auto, self.deleteButton, self.selectionLabel, self.durationLabel }
		do
			control.Parent = self.footer
		end
		local order = {
			self.compactView,
			self.viewButtons['Dope Sheet'],
			self.viewButtons['Value Graph'],
			self.viewButtons['Speed Graph'],
			self.compactAdd,
			self.keyButton,
			self.auto,
			self.deleteButton,
			self.selectionLabel,
			self.snap,
			self.loop,
			self.fitButton,
			self.units,
			self.presetButton,
			self.componentButton,
			self.speedLock,
			self.zoomOut,
			self.zoomIn,
			self.durationLabel,
		}
		local widths = { 80, 68, 82, 86, 28, 42, 44, 76, 48, 48, 96, 32, 64, 70, 112, 62, 28, 28, 110 }
		for i, control in order do
			small(control, widths[i], i * 10)
		end
	else
		local narrow = width < 1120
		self.clipButton.Size = UDim2.fromOffset(narrow and 160 or 220, 30)
		self.animationLabel.Visible, self.durationLabel.Visible = not narrow, not narrow
		self.componentButton.Size = UDim2.fromOffset(narrow and 110 or 190, 30)
		if width < 960 then
			for _, control in
				{
					self.renameButton,
					self.duplicateButton,
					self.deleteClipButton,
					self.helpButton,
					self.selectionLabel,
				}
			do
				control.Visible = false
			end
		end
	end
	self.inspectorButton.BackgroundColor3 = self.inspectorVisible and C.accent or C.button
	self:updateTop()
	self.layingOut = false
	self.canvas:render()
end
function UI:layerInspector()
	-- DockWidget uses global Z ordering: the panel must not cover its own fields.
	local function above(parent)
		for _, child in parent:GetChildren() do
			if child:IsA('GuiObject') then
				child.ZIndex = parent.ZIndex + 1
				above(child)
			end
		end
	end
	above(self.right)
	self.closeInspector.ZIndex = 45
end
function UI:fitCompactControls()
	local available = self.root.AbsoluteSize.X - 12
	local function fit(required, optional)
		local used, count = 0, 0
		local function include(group)
			local size = 0
			for _, control in group do
				size += control.Size.X.Offset + 4
			end
			if count == 0 then
				size -= 4
			end
			if used + size > available then
				return false
			end
			for _, control in group do
				control.Visible = true
			end
			used, count = used + size, count + #group
			return true
		end
		for _, group in optional do
			for _, control in group do
				control.Visible = false
			end
		end
		include(required)
		for _, group in optional do
			include(group)
		end
	end
	fit({
		self.modeButton,
		self.startButton,
		self.playButton,
		self.stopButton,
		self.timeLabel,
		self.clipButton,
		self.moreButton,
	}, {
		{ self.inspectorButton },
		{ self.newButton },
		{ self.camerasButton },
		{ self.previousButton, self.nextButton },
		{ self.deleteClipButton },
		{ self.renameButton },
		{ self.duplicateButton },
		{ self.helpButton },
	})
	local optional = { { self.auto } }
	if self.app.view ~= 'Dope Sheet' then
		table.insert(optional, { self.componentButton })
	end
	if self.app.view == 'Speed Graph' then
		table.insert(optional, { self.speedLock })
	end
	for _, group in
		{
			{ self.loop },
			{ self.units },
			{ self.zoomOut, self.zoomIn },
			{ self.selectionLabel },
			{ self.durationLabel },
		}
	do
		table.insert(optional, group)
	end
	local views =
		{ self.viewButtons['Dope Sheet'], self.viewButtons['Value Graph'], self.viewButtons['Speed Graph'] }
	-- Keep the selector stable when switching views, reserving room for graph tools.
	local reserved = -4
	for _, control in
		{
			views[1],
			views[2],
			views[3],
			self.compactAdd,
			self.keyButton,
			self.auto,
			self.deleteButton,
			self.snap,
			self.fitButton,
			self.presetButton,
			self.componentButton,
			self.speedLock,
		}
	do
		reserved += control.Size.X.Offset + 4
	end
	local expanded = reserved <= available
	self.compactView.Visible = not expanded
	for _, control in views do
		control.Visible = expanded
	end
	local required = expanded and views or { self.compactView }
	for _, control in
		{ self.compactAdd, self.keyButton, self.deleteButton, self.snap, self.fitButton, self.presetButton }
	do
		table.insert(required, control)
	end
	fit(required, optional)
end
function UI:setCompact(enabled)
	self.layoutPreference = enabled == true
	self:cancelGesture()
	pcall(function()
		self.plugin:SetSetting('AnimationStudio.Compact', self.layoutPreference)
	end)
	self:layout()
end
function UI:viewMenu()
	local entries = {}
	for _, view in { 'Dope Sheet', 'Value Graph', 'Speed Graph' } do
		table.insert(entries, {
			view == 'Dope Sheet' and 'Timeline' or view,
			function()
				self.app.view = view
				if view == 'Speed Graph' and self.app:track() and self.app:track().spatial then
					self.app.component = 0
				end
				self.app:emit()
			end,
			self.app.view == view,
		})
	end
	Controls.menu(self.root, self.compactView, entries)
end
function UI:compactMenu(anchor)
	local app = self.app
	local function item(title, fn, disabled)
		return {
			title,
			function()
				app:guard(fn)
			end,
			false,
			disabled,
		}
	end
	local function submenu(entries)
		Controls.menu(self.root, anchor, entries)
	end
	local clip = app:clip()
	Controls.menu(self.root, anchor, {
		item('Animation...', function()
			submenu({
				item('New animation', function()
					app:newClip()
					self.canvas:fit()
				end),
				item('Rename animation...', function()
					self:renameAnimation()
				end, not clip),
				item('Duplicate animation', function()
					app:duplicateClip()
					self.canvas:fit()
				end, not clip),
				item('Delete animation...', function()
					self:deleteAnimation()
				end, not clip),
				item('Duration / FPS / settings...', function()
					self:setTab('Clip')
				end),
			})
		end),
		item('Cameras', function()
			self:setTab('Cameras')
		end),
		item(self.inspectorVisible and 'Hide Inspector' or 'Show Inspector', function()
			self.inspectorVisible = not self.inspectorVisible
			self:layout()
			if self.inspectorVisible then
				self:renderInspector()
			end
		end),
		item('View options...', function()
			submenu({
				item('Choose graph channel...', function()
					self:channelMenu()
				end, app.view == 'Dope Sheet'),
				item('Speed Y: ' .. (app.speedLocked == false and 'Free' or 'Locked'), function()
					app.speedLocked = app.speedLocked == false
					app:emit()
				end),
				item(clip and clip.loop and 'Loop clip: On' or 'Loop clip: Off', function()
					if clip then
						app:settings(clip.duration, clip.fps, not clip.loop)
					end
				end, not clip),
				item('Ruler: ' .. self.canvas.timeUnits, function()
					self.canvas.timeUnits = self.canvas.timeUnits == 'Seconds' and 'Frames' or 'Seconds'
					self.units.Text = self.canvas.timeUnits
					self.canvas:render()
				end),
				item('Fit animation', function()
					self.canvas:fit()
				end),
				item('Zoom in · Ctrl+wheel', function()
					app.zoom = math.min(1800, app.zoom * 1.25)
					self.canvas:render()
				end),
				item('Zoom out · Ctrl+wheel', function()
					app.zoom = math.max(20, app.zoom / 1.25)
					self.canvas:render()
				end),
			})
		end),
		item('Track / key actions...', function()
			submenu({
				item('Add selected object', function()
					app:addSelection()
				end, not clip),
				item('Add property / track...', function()
					self:setTab('Add')
				end),
				item('Insert Key · I', function()
					self.commands:run('Insert')
				end, not clip),
				item('Delete selected keys', function()
					self.commands:run('Delete')
				end, not next(app.selected)),
				item('Delete selected track', function()
					app:deleteTrack()
				end, app:track() == nil),
				item(app.autoKey and 'Auto Key: On' or 'Auto Key: Off', function()
					app.autoKey = not app.autoKey
					app:emit()
				end),
			})
		end),
		item('Quick Help', function()
			self:setTab('Help')
		end),
		item('Runtime / examples...', function()
			submenu({
				item('Wally runtime setup', function()
					self:setTab('Help')
				end),
				item('Install standalone runtime', function()
					app:edit('Install Animation Studio runtime', Storage.install, false)
				end),
				item('Create example scene', function()
					app:edit('Create Animation Studio demo', function()
						require(script.Parent.Demo)(app)
					end, false)
				end),
				item('Create run + transform example', function()
					app:edit('Create run + transform example', function()
						require(script.Parent.RunDemo)(app)
					end, false)
					self:setTab('Properties')
				end),
			})
		end),
	})
end
function UI:renameAnimation()
	local clip = self.app:clip()
	if not clip then
		return
	end
	Controls.dialog(self.root, 'Rename Animation', clip.name, function(value)
		return self.app:renameClip(value)
	end, false)
end
function UI:deleteAnimation()
	local clip = self.app:clip()
	if not clip then
		return
	end
	Controls.dialog(
		self.root,
		'Delete Animation',
		'Delete "' .. clip.name .. '" and all its tracks? Undo is available.',
		function()
			return self.app:deleteClip()
		end,
		true
	)
end
function UI:setTab(tab)
	self.inspectorVisible = true
	self:layout()
	self.tab = tab
	self.inspector.CanvasPosition = Vector2.zero
	self:renderInspector()
end
function UI:clipMenu()
	local entries = {}
	for index, clip in self.app.clips do
		table.insert(entries, {
			clip.name,
			function()
				self.app:selectClip(index)
				self.canvas:fit()
			end,
			index == self.app.clipIndex,
		})
	end
	table.insert(entries, {
		'+ New Clip',
		function()
			self.app:newClip()
			self.canvas:fit()
		end,
	})
	Controls.menu(self.root, self.clipButton, entries)
end
function UI:channelMenu()
	local app = self.app
	local track = app:track()
	if not track or not Value.components[track.valueType] then
		app:message('Select a numeric property track first')
		return
	end
	local entries = {}
	if app.view == 'Speed Graph' and track.spatial then
		table.insert(entries, {
			'Path speed · studs/s',
			function()
				app.component = 0
				app:emit()
			end,
			app.component == 0,
		})
	end
	for c, name in Value.components[track.valueType] do
		if app.view == 'Speed Graph' and track.spatial and c <= 3 then
			continue
		end
		table.insert(entries, {
			name,
			function()
				app.component = c
				app:emit()
			end,
			app.component == c,
		})
	end
	Controls.menu(self.root, self.componentButton, entries)
end
function UI:presetMenu(anchor)
	local entries = {}
	local usable = false
	for _, track in self.app:clip().tracks do
		if #Keyframes.presetSegments(track, self.app.selected) > 0 then
			usable = true
			break
		end
	end
	for _, preset in Keyframes.presets do
		table.insert(entries, {
			preset.name,
			function()
				self.app:applyPreset(preset.id)
			end,
			false,
			not usable,
		})
	end
	Controls.menu(self.root, anchor, entries)
end
function UI:updateTop()
	local app = self.app
	local clip = app:clip()
	self.clipButton.Text = clip and clip.name or 'Choose a clip'
	self.playButton.Text = app.player and app.player.playing and 'Pause' or 'Play'
	self.auto.Text = app.autoKey and '● Auto Key: On' or 'Auto Key: Off'
	self.auto.BackgroundColor3 = app.autoKey and C.danger or C.button
	self.snap.Text = app.snap and 'Snap: On' or 'Snap: Off'
	self.loop.Text = clip and clip.loop and 'Loop clip: On' or 'Loop clip: Off'
	self.durationLabel.Text = clip and string.format('Duration: %g s', clip.duration) or 'Duration'
	local count = 0
	for _ in app.selected do
		count += 1
	end
	self.selectionLabel.Text = count .. (count == 1 and ' key' or ' keys')
	self.deleteButton.Active = count > 0
	self.deleteButton.TextTransparency = count > 0 and 0 or 0.55
	if not self.timeLabel:IsFocused() then
		self.timeLabel.Text = string.format('%.3f s', app.time)
	end
	for view, b in self.viewButtons do
		b.BackgroundColor3 = view == app.view and C.accent or C.button
	end
	local graph = app.view ~= 'Dope Sheet'
	self.graphBar.Visible = graph
	self.speedLock.Visible = app.view == 'Speed Graph'
	self.speedLock.Text = app.speedLocked == false and 'Speed Y: Free' or 'Speed Y: Locked'
	self.presetButton.Active = clip ~= nil and count > 0
	self.presetButton.TextTransparency = self.presetButton.Active and 0 or 0.55
	self.canvas.root.Position = UDim2.fromOffset(0, 0)
	self.canvas.root.Size = UDim2.fromScale(1, 1)
	local track = app:track()
	if track and Value.components[track.valueType] then
		if
			app.component > #Value.components[track.valueType] or (app.component == 0 and not track.spatial)
		then
			app.component = 1
		end
	end
	self.componentButton.Text = app.component == 0
			and (self.root.AbsoluteSize.X < 1120 and 'Path · studs/s' or 'Path speed · studs/s')
		or track and Value.components[track.valueType] and (Value.components[track.valueType][app.component] or 'Channel')
		or 'Choose channel'
	self.keyButton.Text = self.compact and 'Key' or 'Insert Key'
	if self.compact then
		self.compactView.Text = ({
			['Dope Sheet'] = 'Timeline',
			['Value Graph'] = 'Value',
			['Speed Graph'] = 'Speed',
		})[app.view]
		self.auto.Text = app.autoKey and 'Auto ●' or 'Auto'
		self.snap.Text = 'Snap'
		self.loop.Text = clip and clip.loop and 'Loop clip: On' or 'Loop clip: Off'
		self.speedLock.Text = app.speedLocked == false and 'Y: Free' or 'Y: Lock'
		self:fitCompactControls()
	end
	self.snap.BackgroundColor3 = self.compact and app.snap and C.accent or C.button
	for _, b in
		{
			self.keyButton,
			self.addButton,
			self.playButton,
			self.loop,
			self.renameButton,
			self.duplicateButton,
			self.deleteClipButton,
		}
	do
		b.Active = clip ~= nil
		b.AutoButtonColor = clip ~= nil
		b.TextTransparency = clip and 0 or 0.55
	end
end
function UI:renderInspector()
	if not self.widget.Enabled then
		return
	end
	local app = self.app
	for _, child in self.inspector:GetChildren() do
		if not child:IsA('UIListLayout') then
			child:Destroy()
		end
	end
	for tab, b in self.tabs do
		b.BackgroundColor3 = tab == self.tab and C.accent or C.button
	end
	app.cameras:path(app:track(), Storage.bindings())
	if self.tab == 'Help' then
		self:renderHelp()
	elseif self.tab == 'Clip' then
		self:renderClip()
	elseif self.tab == 'Cameras' then
		self:renderCameras()
	elseif self.tab == 'Add' then
		self:renderAdd()
	else
		self:renderProperties()
	end
	self:layerInspector()
end
function UI:renderClip()
	local app = self.app
	local clip = app:clip()
	if clip then
		local box = section(self.inspector, 'CLIP')
		field(box, 'Name', clip.name, function(v)
			if v ~= clip.name then
				app:renameClip(v)
			end
		end)
		field(box, 'Duration', clip.duration, function(v)
			app:settings(tonumber(v), clip.fps, clip.loop)
		end)
		field(box, 'FPS', clip.fps, function(v)
			app:settings(clip.duration, tonumber(v), clip.loop)
		end)
		local r = row(box)
		button(r, clip.loop and 'Loop ON' or 'Loop OFF', function()
			app:settings(clip.duration, clip.fps, not clip.loop)
		end)
		button(r, 'Delete Clip', function()
			app:deleteClip()
		end)
		field(box, 'Playhead', string.format('%.3f', app.time), function(v)
			if tonumber(v) then
				app:seek(tonumber(v))
			end
		end)
	end

	local snapSettings = section(self.inspector, 'Snapping')
	Controls.note(
		snapSettings,
		'Snap aligns to frames, nearby keys and markers. Hold Alt while dragging to bypass it.'
	)
end
function UI:renderHelp()
	local box = section(self.inspector, 'Window layout')
	Controls.note(
		box,
		'Compact fits a low bottom dock; Full UI restores the main layout. Your choice is remembered. Timeline / Value Graph / Speed Graph switch views; narrow docks use a menu. Use + to add tracks and Key to record a keyframe. The top ... menu contains animation commands, cameras, view options and help. Inspector opens over the timeline; close it with x.'
	)
	box = section(self.inspector, 'Quick start')
	Controls.note(
		box,
		'1. New Clip. Select an object, then Add Selected.\n2. Move the playhead. Change the object with Studio tools.\n3. Insert Key records the new value.\n4. Play previews the clip; Stop restores the scene.\n5. Select keys and press F9, then shape the Speed Graph.'
	)
	box = section(self.inspector, 'Keyboard shortcuts')
	Controls.note(
		box,
		'Click this panel to focus it. Shortcuts pause while typing.\nSpace: play / pause\nDel / Backspace: delete keys\nF9: Easy Ease\nShift+F9: Ease In\nCtrl+Shift+F9: Ease Out\nCtrl+C / V / D: copy / paste / duplicate\nCtrl+A: select active track keys\nJ / K: previous / next track key\nPageUp / Down: previous / next frame\nShift+PageUp / Down: 10 frames\nHome / End: clip start / end\nI: Insert Key\nEsc: cancel gesture or close menu\nCtrl+Z / Y: Studio Undo / Redo\nRemap commands in Studio Customize Shortcuts.'
	)
	box = section(self.inspector, 'Graphs')
	Controls.note(
		box,
		'Value shows property values. Speed shows their derivative. Speed Y is Locked by default: keys move in time and yellow handles change Influence horizontally. Switch to Free for vertical speed editing; Keyframe Velocity fields always work. Influence is 0-100% and dragged handles stop at their neighbour. Yellow handles automatically fit graph height. Spatial speed uses studs/s; rotation uses degrees/s.\nPresets: select two keys, then choose Linear, Constant, Smooth, Strong, Sine, Quadratic or Cubic. Strong makes a sharper speed peak in the middle. Presets stay editable in both graphs.\nCtrl+wheel: time zoom. Hold middle mouse and drag: pan. Shift+wheel: pan. Alt+wheel: vertical zoom. Fit: reset view.'
	)
	box = section(self.inspector, 'Cameras and game playback')
	Controls.note(
		box,
		'Cameras > From View creates a saved camera. Align captures the Studio view. Lock lets Studio navigation move the camera; Return restores the editor view and commits navigation. Add a Camera Shot track to cut or blend shots. Camera shots need Client context; shared objects use a server Script. Closing this panel restores preview state and hides all Animation Studio guides.'
	)
	box = section(self.inspector, 'Wally runtime')
	Controls.note(
		box,
		'Package: alqw/animation-studio@0.1.0. After publishing, add AnimationStudio = "alqw/animation-studio@0.1.0" to your game dependencies and run wally install. Require ReplicatedStorage.Packages.AnimationStudio; in the supplied game template use require("@pkg/AnimationStudio"). Call AnimationStudio.new(library, nil, {Context = "Client"}):Play("My Animation"). Clips stay in ReplicatedStorage.AnimationStudioLibrary; save the place. See the package README for client/server examples and Rojo data roots. The standalone install command remains available for projects without Wally.'
	)
end

function UI:renderAdd()
	local app = self.app
	local intro = section(self.inspector, 'Add to this clip')
	local r = row(intro)
	button(r, '+ Add Selected', function()
		self.tab = 'Properties'
		app:addSelection()
	end, 1, true)
	Controls.note(
		intro,
		'Select an object in Explorer. Choose a property below to animate something other than movement.'
	)
	local add = section(self.inspector, 'Add a property')
	local selected = Selection:Get()[1]
	text(
		add,
		selected and selected.Name .. '  [' .. selected.ClassName .. ']' or 'Select an object in Explorer'
	)
	local propertyList = app:properties(selected)
	local search = field(add, 'Find property', self.propertyFilter, function(v)
		self.propertyFilter = v
		self:renderInspector()
	end)
	search.PlaceholderText = 'Color, brightness, UI...'
	local shown = 0
	for _, property in propertyList do
		if property:lower():find(self.propertyFilter:lower(), 1, true) then
			r = row(add)
			button(r, '+ ' .. property:gsub('%$', ''), function()
				app:propertyTrack(property)
				self:setTab('Properties')
			end, 1)
			shown += 1
			if shown >= 8 then
				break
			end
		end
	end
	if #propertyList > 8 and self.propertyFilter == '' then
		Controls.note(add, 'Search to find more properties.')
	end
	local media = section(self.inspector, 'Cutscene tracks')
	Controls.note(media, 'Add a clip or marker at the playhead, then edit it in Properties.')
	r = row(media)
	button(r, 'Camera Shot', function()
		app:addSpecial('CameraCut', { blend = 0 })
		self:setTab('Properties')
	end)
	button(r, 'Event Marker', function()
		app:addSpecial('Event', { name = 'Marker' })
		self:setTab('Properties')
	end)
	r = row(media)
	button(r, 'Sound Clip', function()
		app:addSpecial('Sound')
		self:setTab('Properties')
	end)
	button(r, 'Animation ID', function()
		app:addSpecial('Animation')
		self:setTab('Properties')
	end)
end
function UI:renderProperties()
	local app = self.app
	local clip = app:clip()
	local track = app:track()
	local key = app:key()
	local r
	if not track then
		local box = section(self.inspector, clip and 'Animate an object' or 'Your first animation')
		Controls.note(
			box,
			clip
					and 'Select a Part, Model, light or UI object in Explorer, then click Add Selected. A track and the first key will be created for you.'
				or 'Create a clip to store your animation. Start with a moving object or a camera flight.'
		)
		r = row(box)
		button(r, clip and '+ Add Selected' or '+ New Clip', function()
			if clip then
				app:addSelection()
			else
				app:newClip()
			end
		end, 1, true)
		r = row(box)
		button(r, 'Create a camera', function()
			self:setTab('Cameras')
		end, 1)
		Controls.note(box, 'After adding an object: move the playhead, change the object, then Insert Key.')
		return
	end
	local context = section(self.inspector, track.name)
	Controls.note(
		context,
		track.kind == 'Property'
				and ('Property: ' .. track.property:gsub('%$', '') .. ' · ' .. #track.keys .. ' keys')
			or ('Track: ' .. track.kind .. ' · ' .. #track.keys .. ' keys')
	)
	r = row(context)
	button(r, 'Delete Track', function()
		app:deleteTrack(track.id)
	end, 1)
	if track.kind == 'Animation' and key then
		local isLooping = if key.loop == nil then clip.loop == true else key.loop == true
		r = row(context)
		button(r, isLooping and 'Loop animation: On' or 'Loop animation: Off', function()
			local loop = not isLooping
			app:editKeys(function(k, t)
				if t.kind == 'Animation' then
					k.loop = loop
				end
			end, 'Toggle animation loop')
		end, 1, isLooping)
		Controls.note(
			context,
			'Repeats this animation for its Duration. The bottom Loop button repeats the whole timeline.'
		)
	end
	if not key then
		Controls.note(context, 'Select a diamond on the timeline to edit its value and easing.')
	end
	if key and track then
		local box = section(self.inspector, 'Selected keyframes')
		field(
			box,
			track.kind == 'Animation' and 'Start · seconds' or 'Time · seconds',
			key.time,
			function(v)
				local t = tonumber(v)
				if t then
					app:moveKeys(t - key.time)
				end
			end
		)
		if track.kind == 'Animation' then
			field(
				box,
				'End · seconds',
				math.min(clip.duration, key.time + (key.duration or clip.duration)),
				function(v)
					local finish = tonumber(v)
					if finish then
						app:editKeys(function(k, t)
							if t.kind == 'Animation' then
								k.duration = math.clamp(
									finish - k.time,
									math.min(1 / clip.fps, clip.duration - k.time),
									clip.duration - k.time
								)
							end
						end, 'Resize animation')
					end
				end
			)
		end
		if track.kind == 'Property' then
			local components = Value.components[track.valueType]
			if components then
				if #components > 1 then
					Controls.vectorFields(box, components, key.value, function(c, n)
						app:editKeys(function(k)
							k.value[c] = n
						end)
					end)
				else
					field(box, 'Value', string.format('%.4f', key.value[1]), function(v)
						local n = tonumber(v)
						if n then
							app:editKeys(function(k)
								k.value[1] = n
							end)
						end
					end)
				end
				r = row(box)
				for _, mode in { 'Constant', 'Linear', 'Bezier' } do
					button(r, (key.interpolation == mode and '● ' or '') .. mode, function()
						self.commands:run(mode)
					end, 1 / 3)
				end
				r = row(box)
				for _, mode in { 'In', 'Both', 'Out' } do
					button(r, mode == 'Both' and 'Easy Ease' or 'Ease ' .. mode, function()
						self.commands:run(({ In = 'EaseIn', Both = 'Ease', Out = 'EaseOut' })[mode])
					end, 1 / 3)
				end
				r = row(box)
				button(r, 'Curve Presets...', function()
					self.commands:run('Presets')
				end, 1)
				r = row(box)
				button(r, self.advanced and '- Advanced curves' or '+ Advanced curves', function()
					self.advanced = not self.advanced
					self:renderInspector()
				end, 1)
				if self.advanced then
					local velocityTitle = text(box, 'Keyframe Velocity', 28, C.gold)
					velocityTitle.Name = 'VelocityAnchor'
					Controls.note(
						box,
						track.spatial
								and app.component <= 3
								and 'Path velocity · studs/s. Edit XYZ geometry in Value. Influence controls the time handles.'
							or 'Selected channel velocity · units/s (rotation: deg/s). Influence controls the time handles.'
					)
					local c = math.max(1, app.component)
					for _, side in { 'in', 'out' } do
						local path = track.spatial and app.component <= 3
						local velocity = Keyframes.velocity(track, key, side, path and 0 or c)
						field(box, side .. ' velocity', velocity, function(v)
							local n = tonumber(v)
							if n and Value.finite(n) then
								app:editKeys(function(k, t)
									if Keyframes.numeric(t) then
										Keyframes.setVelocity(t, k, side, path and 0 or c, n)
									end
								end, 'Keyframe velocity')
							end
						end)
						field(
							box,
							side .. ' influence %',
							math.round((key[side .. 'Influence'] or 1 / 3) * 10000) / 100,
							function(v)
								local n = tonumber(v)
								if n then
									app:editKeys(function(k, t)
										if Keyframes.numeric(t) then
											Keyframes.setVelocity(t, k, side, path and 0 or c, nil, n / 100)
										end
									end, 'Keyframe influence')
								end
							end
						)
					end
					r = row(box)
					button(r, 'Handles: ' .. (key.handleMode or 'Free'), function()
						if not key.handleMode or key.handleMode == 'Free' then
							self.commands:run('Link')
						else
							app:editKeys(function(k, t)
								if not Keyframes.numeric(t) then
									return
								end
								if k.handleMode == 'Auto' then
									Keyframes.freeze(t, k)
								else
									k.handleMode = 'Auto'
								end
							end, 'Handle mode')
						end
					end, 1)
					if track.spatial then
						text(box, 'Spatial handles · offsets in studs')
						for _, side in { 'pathIn', 'pathOut' } do
							field(box, side, table.concat(key[side] or { 0, 0, 0 }, ', '), function(v)
								local xyz = {}
								for n in v:gmatch('[^, ]+') do
									table.insert(xyz, tonumber(n))
								end
								if #xyz == 3 then
									app:editKeys(function(k)
										k[side] = xyz
									end)
								else
									app:message('Enter X, Y, Z')
								end
							end)
						end
					end
				end
			elseif track.valueType == 'boolean' then
				r = row(box)
				button(r, tostring(key.value), function()
					app:editKeys(function(k)
						k.value = not k.value
					end)
				end, 1)
			elseif track.valueType == 'string' then
				field(box, 'Value', key.value, function(v)
					app:editKeys(function(k)
						k.value = v
					end)
				end)
			elseif track.valueType == 'EnumItem' then
				field(box, 'Enum name', key.value[2], function(v)
					app:guard(function()
						local _ = Enum[key.value[1]][v]
						app:editKeys(function(k)
							k.value[2] = v
						end)
					end)
				end)
			end
		elseif track.kind == 'CameraCut' then
			field(box, 'Blend seconds', key.blend or 0, function(v)
				local n = tonumber(v)
				if n then
					app:editKeys(function(k)
						k.blend = math.max(0, n)
					end)
				end
			end)
			text(box, key.cameraBinding)
		elseif track.kind == 'Event' then
			field(box, 'Event name', key.name, function(v)
				app:editKeys(function(k)
					k.name = v
				end)
			end)
			field(box, 'Payload JSON', game:GetService('HttpService'):JSONEncode(key.payload), function(v)
				app:guard(function()
					local payload = game:GetService('HttpService'):JSONDecode(v)
					app:editKeys(function(k)
						k.payload = payload
					end)
				end)
			end)
		else
			field(box, 'Asset ID', key.assetId or '', function(v)
				app:editKeys(function(k)
					k.assetId = asset(v)
				end)
			end)
			for _, entry in
				{
					{ 'Duration', 'duration', 1 },
					{ 'Trim start', 'offset', 0 },
					{ 'Speed', 'speed', 1 },
					{
						track.kind == 'Sound' and 'Volume' or 'Weight',
						track.kind == 'Sound' and 'volume' or 'weight',
						1,
					},
				}
			do
				field(box, entry[1], key[entry[2]] or entry[3], function(v)
					local n = tonumber(v)
					if n then
						app:editKeys(function(k)
							k[entry[2]] = math.max(0, n)
						end)
					end
				end)
			end
		end
		field(box, 'Scale timing ×', 1, function(v)
			local n = tonumber(v)
			if n and n > 0 and n ~= 1 then
				app:moveKeys(0, n)
			end
		end)
		r = row(box)
		button(r, 'Copy', function()
			app:copyKeys()
		end, 1 / 3)
		button(r, 'Paste', function()
			app:pasteKeys()
		end, 1 / 3)
		button(r, 'Delete', function()
			app:deleteKeys()
		end, 1 / 3)
	end

	local options = section(self.inspector, 'Track')
	r = row(options)
	button(r, self.trackSettings and '- Track settings' or '+ Track settings', function()
		self.trackSettings = not self.trackSettings
		self:renderInspector()
	end, 1)
	r = row(options)
	button(r, '+ Another property', function()
		self:setTab('Add')
	end, 1)
	if track and self.trackSettings then
		local box = section(self.inspector, 'Track settings')
		field(box, 'Name', track.name, function(v)
			app:edit('Rename track', function()
				track.name = v
			end)
		end)
		if track.binding then
			field(box, 'Binding', track.binding, function(v)
				app:edit('Change binding', function()
					assert(Storage.bindings()[v], 'Unknown binding')
					track.binding = v
				end)
			end)
			r = row(box)
			button(r, 'Rebind selection', function()
				app:edit('Rebind target', function()
					Storage.rebind(track.binding, assert(Selection:Get()[1], 'Select a replacement object'))
				end)
			end, 1)
		end
		r = row(box)
		button(r, track.enabled ~= false and 'Enabled' or 'Muted', function()
			app:edit('Toggle track', function()
				track.enabled = not track.enabled
			end)
		end)
		button(r, 'Context: ' .. track.context, function()
			app:edit('Track context', function()
				track.context = ({ Client = 'Server', Server = 'Both', Both = 'Client' })[track.context]
			end)
		end)
		if track.kind == 'Property' then
			r = row(box)
			button(r, track.armed and 'Armed ●' or 'Arm ○', function()
				app:edit('Arm track', function()
					track.armed = not track.armed
				end)
			end)
			if track.valueType == 'CFrame' or track.valueType == 'Vector3' then
				button(r, track.spatial and 'Spatial path ON' or 'XYZ curves', function()
					app:edit('Spatial path mode', function()
						track.spatial = not track.spatial
					end)
				end)
			end
		end
		r = row(box)
		button(r, 'Select all keys', function()
			app.selected = {}
			for _, k in track.keys do
				app.selected[k.id] = true
			end
			app:emit()
		end)
		button(r, 'Delete Track', function()
			app:deleteTrack(track.id)
		end)
	end
end
function UI:renderCameras()
	local app = self.app
	local r
	local box = section(self.inspector, 'Shot cameras')
	Controls.note(box, 'Capture the Studio view, then select a camera to position or animate it.')
	r = row(box)
	button(r, '+ From View', function()
		app:createCamera(false)
	end)
	button(r, 'Duplicate', function()
		app:createCamera(true)
	end)
	for _, camera in app.cameras:list() do
		r = row(box, 32)
		button(r, (camera == app:selectedCamera() and '● ' or '') .. camera.Name, function()
			app.camera = camera
			Selection:Set({ camera })
			self:renderInspector()
		end, 1)
	end
	local camera = app:selectedCamera()
	if camera then
		local _, pose = Value.encode(camera:GetPivot())
		text(box, 'Position · studs / Rotation · degrees')
		Controls.vectorFields(box, Value.components.CFrame, pose, function(component, n)
			if not Value.finite(n) then
				return
			end
			app:edit('Camera transform', function()
				local _, values = Value.encode(camera:GetPivot())
				values[component] = n
				local frame = Value.decode('CFrame', values)
				camera:PivotTo(frame)
				if app.autoKey then
					app:putKey(app:addTrack(camera, '$Transform'), frame)
				end
			end)
		end)
		field(box, 'Name', camera.Name, function(v)
			app:edit('Rename camera', function()
				assert(#v > 0, 'Enter a name')
				camera.Name = v
			end)
		end)
		field(box, 'FOV', Targets.read(camera, 'FieldOfView'), function(v)
			local n = tonumber(v)
			if n then
				app:edit('Camera FOV', function()
					Targets.write(camera, 'FieldOfView', n)
					if app.autoKey then
						app:putKey(app:addTrack(camera, 'FieldOfView'), n)
					end
				end)
				app.cameras:refresh()
			end
		end)
		field(box, 'Roll', camera:GetAttribute('ASRoll') or 0, function(v)
			local n = tonumber(v)
			if n then
				app:edit('Camera roll', function()
					camera:SetAttribute('ASRoll', n)
					if app.autoKey then
						app:putKey(app:addTrack(camera, 'Roll'), n)
					end
				end)
			end
		end)
		r = row(box)
		button(r, 'View Camera', function()
			app:cameraAction('View')
		end)
		button(r, 'Align to View', function()
			app:cameraAction('Align')
		end)
		r = row(box)
		button(r, 'Lock to View', function()
			app:cameraAction('Lock')
		end)
		button(r, 'Return View', function()
			app:cameraAction('Return')
		end)
		r = row(box)
		button(r, 'Direction: ' .. (camera:GetAttribute('ASDirection') or 'Manual'), function()
			app:edit('Camera direction', function()
				camera:SetAttribute(
					'ASDirection',
					({ Manual = 'LookAt', LookAt = 'Path', Path = 'Manual' })[camera:GetAttribute(
						'ASDirection'
					) or 'Manual']
				)
			end)
		end, 1)
		r = row(box)
		button(r, 'Look at selection', function()
			local target = Selection:Get()[1]
			app:edit('Set camera target', function()
				assert(target and target ~= camera, 'Select the look-at object')
				local ref = camera:FindFirstChild('LookAt')
				if not ref then
					ref = Instance.new('ObjectValue')
					ref.Name = 'LookAt'
					ref.Parent = camera
				end
				ref.Value = target
				camera:SetAttribute('ASDirection', 'LookAt')
			end)
		end, 1)
	end
end
function UI:showVelocity()
	self.advanced = true
	self:setTab('Properties')
	task.defer(function()
		if self.destroyed or not self.widget.Enabled then
			return
		end
		local anchor = self.inspector:FindFirstChild('VelocityAnchor', true)
		if anchor then
			self.inspector.CanvasPosition = Vector2.new(
				0,
				math.max(
					0,
					anchor.AbsolutePosition.Y
						- self.inspector.AbsolutePosition.Y
						+ self.inspector.CanvasPosition.Y
						- 12
				)
			)
		end
	end)
end
function UI:cancelGesture()
	local dialog = self.root:FindFirstChild('DialogLayer')
	if dialog then
		dialog:Destroy()
	end
	local menu = self.root:FindFirstChild('MenuLayer')
	if menu then
		menu:Destroy()
	end
	if self.canvas then
		self.canvas:cancel()
	end
	self.app.cameras:finishPath(false)
end
function UI:setVisible(visible)
	self.toggle:SetActive(visible)
	self.app.visible = visible
	if not visible then
		if self.commands then
			self.commands:setFocused(false)
		end
		self:cancelGesture()
		self.app.pendingNative = nil
		self.app:stop()
	end
	self.app.cameras:setVisible(visible)
	if visible then
		self:renderInspector()
		self.canvas:render()
	end
end
function UI:trackMenu(position, hit)
	if not hit or not hit.track then
		return
	end
	local app, track = self.app, hit.track
	app.trackId = track.id
	app:emit()
	local old = self.root:FindFirstChild('MenuLayer')
	if old then
		old:Destroy()
	end
	Controls.menu(
		self.root,
		{ AbsolutePosition = self.canvas.root.AbsolutePosition + position, AbsoluteSize = Vector2.zero },
		{
			{
				'Delete Track',
				function()
					app:deleteTrack(track.id)
				end,
			},
			{
				'Track properties...',
				function()
					self:setTab('Properties')
				end,
			},
		}
	)
end
function UI:keyMenu(position, hit)
	if not hit or not hit.key then
		return
	end
	local app = self.app
	app.trackId = hit.track.id
	if not app.selected[hit.key.id] then
		app.selected = { [hit.key.id] = true }
	end
	app:emit()
	local entries = {}
	for _, id in
		{
			'Copy',
			'Paste',
			'Duplicate',
			'Delete',
			'Constant',
			'Linear',
			'Bezier',
			'Ease',
			'EaseIn',
			'EaseOut',
			'Link',
			'Unlink',
			'Velocity',
			'Presets',
		}
	do
		local enabled = self.commands:allowed(id)
		table.insert(entries, {
			Commands.labels[id],
			function()
				self.commands:run(id)
			end,
			false,
			not enabled,
		})
	end
	local old = self.root:FindFirstChild('MenuLayer')
	if old then
		old:Destroy()
	end
	Controls.menu(
		self.root,
		{ AbsolutePosition = self.canvas.root.AbsolutePosition + position, AbsoluteSize = Vector2.zero },
		entries
	)
end
function UI:updateDraftFields()
	local app = self.app
	local track, key = app:track(), app:key()
	if not track or not key then
		return
	end
	for _, box in self.inspector:GetDescendants() do
		if not box:IsA('TextBox') or box:IsFocused() then
			continue
		end
		local value
		if box.Name == 'Time · seconds' or box.Name == 'Start · seconds' then
			value = key.time
		elseif track.kind == 'Animation' and box.Name == 'End · seconds' then
			value = math.min(app:clip().duration, key.time + (key.duration or app:clip().duration))
		elseif track.kind == 'Animation' and box.Name == 'Duration' then
			value = key.duration
		elseif box.Name == 'Value' and Keyframes.numeric(track) then
			value = key.value[1]
		elseif Keyframes.numeric(track) then
			local c = table.find(Value.components[track.valueType], box.Name)
			if c then
				value = key.value[c]
			end
			for _, side in { 'in', 'out' } do
				if box.Name == side .. ' velocity' then
					value = Keyframes.velocity(
						track,
						key,
						side,
						if track.spatial and app.component <= 3 then 0 else app.component
					)
				end
				if box.Name == side .. ' influence %' then
					value = (key[side .. 'Influence'] or 1 / 3) * 100
				end
			end
		end
		if type(value) == 'number' then
			box.Text = string.format('%.4f', value)
		end
	end
end
function UI:Destroy()
	self:setVisible(false)
	self.commands:Destroy()
	self.destroyed = true
	for _, c in self.connections do
		c:Disconnect()
	end
	self.canvas:Destroy()
	self.widget:Destroy()
	self.toggle:Destroy()
	self.toolbar:Destroy()
end
return UI
