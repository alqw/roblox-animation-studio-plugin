-- Place in src/client/controllers/AnimationController.luau of _template.
-- Loader discovers the controller. It creates a player lazily on the first Play.
local RS = game:GetService('ReplicatedStorage')
local AnimationStudio = require('@pkg/AnimationStudio')
local Controller = { Name = 'AnimationController', Priority = 10 }

function Controller:Play(name, options)
	if not self.player then
		self.player =
			AnimationStudio.new(RS:WaitForChild('AnimationStudioLibrary'), nil, { Context = 'Client' })
		self.player.Error:Connect(warn)
	end
	return self.player:Play(name, options)
end
function Controller:Pause()
	if self.player then
		self.player:Pause()
	end
end
function Controller:Resume()
	if self.player then
		self.player:Resume()
	end
end
function Controller:Seek(seconds)
	if self.player then
		self.player:Seek(seconds)
	end
end
function Controller:Stop()
	if self.player then
		self.player:Stop()
	end
end
function Controller:Destroy()
	if self.player then
		self.player:Destroy()
		self.player = nil
	end
end
return Controller
