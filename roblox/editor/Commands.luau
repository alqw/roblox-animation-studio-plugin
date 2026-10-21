local Input = game:GetService('UserInputService')
local Run = game:GetService('RunService')
local Keyframes = require(script.Parent.Keyframes)
local Commands = {}
Commands.__index = Commands
Commands.labels = {
	Play = 'Play / Pause     Space',
	Delete = 'Delete Selected     Del / Backspace',
	Copy = 'Copy     Ctrl+C',
	Paste = 'Paste     Ctrl+V',
	Duplicate = 'Duplicate     Ctrl+D',
	Ease = 'Easy Ease     F9',
	EaseIn = 'Ease In     Shift+F9',
	EaseOut = 'Ease Out     Ctrl+Shift+F9',
	Constant = 'Constant',
	Linear = 'Linear',
	Bezier = 'Bezier',
	Link = 'Link Velocity Handles',
	Unlink = 'Split Velocity Handles',
	Velocity = 'Keyframe Velocity...',
	Presets = 'Curve Presets...',
	SelectAll = 'Select Track Keys     Ctrl+A',
	PreviousKey = 'Previous Key     J',
	NextKey = 'Next Key     K',
	PreviousFrame = 'Previous Frame     PageUp',
	NextFrame = 'Next Frame     PageDown',
	BackTen = 'Back 10 Frames     Shift+PageUp',
	ForwardTen = 'Forward 10 Frames     Shift+PageDown',
	Start = 'Clip Start     Home',
	End = 'Clip End     End',
	Insert = 'Insert Key     I',
	Cancel = 'Cancel     Esc',
}
function Commands.resolve(key, ctrl, shift, alt)
	if alt then
		return nil
	end
	if key == 'F9' then
		return if ctrl and shift
			then 'EaseOut'
			elseif shift and not ctrl then 'EaseIn'
			elseif not ctrl then 'Ease'
			else nil
	end
	if ctrl then
		return ({ C = 'Copy', V = 'Paste', D = 'Duplicate', A = 'SelectAll' })[key]
	end
	if key == 'PageUp' then
		return shift and 'BackTen' or 'PreviousFrame'
	end
	if key == 'PageDown' then
		return shift and 'ForwardTen' or 'NextFrame'
	end
	if shift then
		return nil
	end
	return ({
		Space = 'Play',
		Delete = 'Delete',
		Backspace = 'Delete',
		J = 'PreviousKey',
		K = 'NextKey',
		Home = 'Start',
		End = 'End',
		I = 'Insert',
		Escape = 'Cancel',
	})[key]
end
function Commands.new(plugin, ui)
	local self = setmetatable({
		ui = ui,
		app = ui.app,
		focused = false,
		connections = {},
		actions = {},
		held = {},
		seen = setmetatable({}, { __mode = 'k' }),
	}, Commands)
	for id, title in Commands.labels do
		local action = plugin:CreatePluginAction(
			'AnimationStudio.' .. id,
			title,
			'Animation Studio: ' .. title,
			'',
			true
		)
		table.insert(self.actions, action)
		table.insert(
			self.connections,
			action.Triggered:Connect(function()
				self:invoke(id)
			end)
		)
	end
	table.insert(
		self.connections,
		ui.widget.WindowFocused:Connect(function()
			self:setFocused(true)
		end)
	)
	table.insert(
		self.connections,
		ui.widget.WindowFocusReleased:Connect(function()
			self:setFocused(false)
			ui:cancelGesture()
		end)
	)
	table.insert(
		self.connections,
		Input.InputBegan:Connect(function(input)
			self:input(input)
		end)
	)
	table.insert(
		self.connections,
		ui.root.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.MouseButton2
			then
				self:setFocused(true)
			end
			self:input(input)
		end)
	)
	table.insert(
		self.connections,
		Input.InputEnded:Connect(function(input)
			self:release(input)
		end)
	)
	table.insert(
		self.connections,
		ui.root.InputEnded:Connect(function(input)
			self:release(input)
		end)
	)
	return self
end
function Commands:accepts()
	return not self.destroyed
		and self.focused
		and self.ui.widget.Enabled
		and Run:IsEdit()
		and not Input:GetFocusedTextBox()
end
function Commands:setFocused(focused)
	self.focused = focused
	for _, record in self.held do
		if record.connection then
			record.connection:Disconnect()
		end
	end
	self.held = {}
	self.seen = setmetatable({}, { __mode = 'k' })
end
function Commands:release(input)
	local key = input.KeyCode.Name
	local record = self.held[key]
	if record and record.connection then
		record.connection:Disconnect()
	end
	self.held[key] = nil
	self.seen[input] = nil
end
function Commands:resolveInput(input)
	return Commands.resolve(
		input.KeyCode.Name,
		Input:IsKeyDown(Enum.KeyCode.LeftControl) or Input:IsKeyDown(Enum.KeyCode.RightControl),
		Input:IsKeyDown(Enum.KeyCode.LeftShift) or Input:IsKeyDown(Enum.KeyCode.RightShift),
		Input:IsKeyDown(Enum.KeyCode.LeftAlt) or Input:IsKeyDown(Enum.KeyCode.RightAlt)
	)
end
function Commands:input(input)
	if not self:accepts() then
		return
	end
	local id = self:resolveInput(input)
	local key = input.KeyCode.Name
	if not id or self.seen[input] then
		return
	end
	local previous = self.held[key]
	if previous and previous.connection then
		previous.connection:Disconnect()
	end
	self.seen[input] = true
	local record = { input = input }
	self.held[key] = record
	-- Docked panels may receive no global UIS InputEnded. Follow the actual
	-- InputObject as well as local release; a fresh press never inherits a latch.
	if input.GetPropertyChangedSignal then
		record.connection = input:GetPropertyChangedSignal('UserInputState'):Connect(function()
			if
				input.UserInputState == Enum.UserInputState.End
				or input.UserInputState == Enum.UserInputState.Cancel
			then
				self:release(input)
			end
		end)
	end
	self.lastCommand, self.lastAt = id, os.clock()
	self:run(id)
end
function Commands:invoke(id)
	if not self:accepts() then
		return
	end
	if self.lastCommand == id and os.clock() - (self.lastAt or 0) < 0.05 then
		return
	end
	self.lastCommand, self.lastAt = id, os.clock()
	self:run(id)
end
function Commands:allowed(id)
	local app = self.app
	if id == 'Cancel' then
		return true
	end
	if not app:clip() or app.draft or app.pathEditing then
		return false
	end
	if id == 'Paste' then
		return #app.clipboard > 0
	end
	if table.find({ 'Delete', 'Copy', 'Duplicate' }, id) then
		return next(app.selected) ~= nil
	end
	if
		table.find({
			'Ease',
			'EaseIn',
			'EaseOut',
			'Constant',
			'Linear',
			'Bezier',
			'Link',
			'Unlink',
			'Velocity',
			'Presets',
		}, id)
	then
		for _, track in app:clip().tracks do
			if Keyframes.numeric(track) then
				for _, key in track.keys do
					if app.selected[key.id] then
						return true
					end
				end
			end
		end
		return false
	end
	return true
end
function Commands:run(id)
	if not self:allowed(id) then
		return
	end
	local app, ui = self.app, self.ui
	app:guard(function()
		if id == 'Cancel' then
			ui:cancelGesture()
		elseif id == 'Play' then
			app:play()
		elseif id == 'Delete' then
			app:deleteKeys()
		elseif id == 'Insert' then
			app:insertKey()
		elseif id == 'Copy' then
			app:copyKeys()
		elseif id == 'Paste' then
			app:pasteKeys()
		elseif id == 'Duplicate' then
			app:copyKeys()
			app.time = app:quantize(app.time + 1 / app:clip().fps)
			app:pasteKeys()
		elseif id == 'Ease' or id == 'EaseIn' or id == 'EaseOut' then
			app:ease(({ Ease = 'Both', EaseIn = 'In', EaseOut = 'Out' })[id])
		elseif id == 'Velocity' then
			ui:showVelocity()
		elseif id == 'Presets' then
			ui:presetMenu(ui.presetButton)
		elseif id == 'Link' or id == 'Unlink' then
			app:editKeys(function(key, track)
				if not Keyframes.numeric(track) then
					return
				end
				Keyframes.freeze(track, key)
				local side = if Keyframes.index(track, key) < #track.keys then 'out' else 'in'
				local influence = if id == 'Link' then key[side .. 'Influence'] or 1 / 3 else nil
				for c = 1, #require(script.Parent.AnimationStudio.Value).components[track.valueType] do
					Keyframes.setVelocity(
						track,
						key,
						side,
						c,
						Keyframes.velocity(track, key, side, c),
						influence,
						id == 'Link'
					)
				end
				if track.spatial then
					Keyframes.setVelocity(
						track,
						key,
						side,
						0,
						Keyframes.velocity(track, key, side, 0),
						influence,
						id == 'Link'
					)
				end
			end, 'Velocity handles')
		elseif id == 'Constant' or id == 'Linear' or id == 'Bezier' then
			app:editKeys(function(key, track)
				if not Keyframes.numeric(track) then
					return
				end
				if id == 'Bezier' then
					Keyframes.bezier(track, Keyframes.index(track, key))
				else
					key.interpolation = id
				end
			end, id .. ' interpolation')
		elseif id == 'SelectAll' then
			app.selected = {}
			local track = app:track()
			if track then
				for _, key in track.keys do
					app.selected[key.id] = true
				end
			end
			app:emit()
		else
			local clip = app:clip()
			if id == 'Start' then
				app:seek(0)
			elseif id == 'End' then
				app:seek(clip.duration)
			elseif id == 'PreviousKey' or id == 'NextKey' then
				local track, target = app:track(), nil
				if track then
					for _, key in track.keys do
						if id == 'PreviousKey' and key.time < app.time - 1e-6 then
							target = math.max(target or 0, key.time)
						end
						if id == 'NextKey' and key.time > app.time + 1e-6 then
							target = math.min(target or clip.duration, key.time)
						end
					end
				end
				if target then
					app:seek(target)
				end
			else
				local frames = ({ PreviousFrame = -1, NextFrame = 1, BackTen = -10, ForwardTen = 10 })[id]
				if frames then
					app:seek(math.clamp(app.time + frames / clip.fps, 0, clip.duration))
				end
			end
		end
	end)
end
function Commands:Destroy()
	self:setFocused(false)
	self.destroyed = true
	for _, c in self.connections do
		c:Disconnect()
	end
	for _, action in self.actions do
		action:Destroy()
	end
end
return Commands
