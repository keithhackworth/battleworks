-- One HSV picker shared by all three paint fields in the configuration bay.
local UIS = game:GetService("UserInputService")
local Paint = require(game.ReplicatedStorage.Shared.TankPaint)
local Picker = {}

local function make(class, parent, properties)
	local object = Instance.new(class)
	for key, value in pairs(properties) do object[key] = value end
	object.Parent = parent
	return object
end

local function marker(parent, size)
	local node = make("Frame", parent, {
		Size = size, AnchorPoint = Vector2.new(.5, .5), BackgroundTransparency = 1, ZIndex = 4,
	})
	make("UIStroke", node, {Color = Color3.fromRGB(255, 255, 255), Thickness = 2})
	return node
end

function Picker.new(card, scroll, connect, onChange, cardHeight, onDone, toGuiPoint)
	local closedHeight = cardHeight or 163
	local openHeight = closedHeight + 178
	local panel = make("Frame", card, {
		Name = if onDone then "ShapePickerControls" else "TankColorPicker", BackgroundColor3 = Color3.fromRGB(16, 34, 44), BorderSizePixel = 0,
		Position = UDim2.new(.04, 0, 0, closedHeight), Size = UDim2.new(.92, 0, 0, 173), Visible = false,
	})
	local plane = make("Frame", panel, {
		Name = if onDone then "ShapeSaturationValue" else "SaturationValue", Active = true, BorderSizePixel = 0,
		Position = UDim2.new(0, 8, 0, 8), Size = UDim2.new(1, -16, 0, 99),
	})
	for index, shade in ipairs({Color3.fromRGB(255, 255, 255), Color3.fromRGB(0, 0, 0)}) do
		local overlay = make("Frame", plane, {
			BackgroundColor3 = shade, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		})
		make("UIGradient", overlay, {
			Rotation = if index == 1 then 0 else 90,
			Transparency = NumberSequence.new(if index == 1 then 0 else 1, if index == 1 then 1 else 0),
		})
	end
	local crosshair = marker(plane, UDim2.fromOffset(8, 8))
	local hue = make("Frame", panel, {
		Name = if onDone then "ShapeHue" else "Hue", Active = true, BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 115), Size = UDim2.new(1, -16, 0, 18),
	})
	for i = 0, 5 do
		local band = make("Frame", hue, {
			Position = UDim2.fromScale(i / 6, 0), Size = UDim2.fromScale(1 / 6, 1),
			BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0,
		})
		make("UIGradient", band, {Color = ColorSequence.new(Color3.fromHSV(i / 6, 1, 1), Color3.fromHSV((i + 1) / 6, 1, 1))})
	end
	local hueMarker = marker(hue, UDim2.fromOffset(5, 22))
	local sample = make(if onDone then "TextBox" else "TextLabel", panel, {
		Name = if onDone then "ShapeColorPreview" else "ColorPreview", BackgroundColor3 = Color3.fromRGB(28, 49, 59), BorderSizePixel = 0,
		TextColor3 = Color3.fromRGB(255, 255, 255), TextStrokeTransparency = 0,
		Font = Enum.Font.Code, TextSize = 14, Position = UDim2.fromOffset(8, 141), Size = UDim2.new(.52, -8, 0, 24),
	})
	if onDone then
		sample.ClearTextOnFocus = false
		sample.PlaceholderText = "#RRGGBB"
	end
	local done = make("TextButton", panel, {
		Name = "Done", Text = "Done", Font = Enum.Font.GothamMedium, TextSize = 14, BorderSizePixel = 0,
		TextColor3 = Color3.fromRGB(237, 239, 224), BackgroundColor3 = Color3.fromRGB(40, 64, 76),
		Position = UDim2.new(.57, 0, 0, 141), Size = UDim2.new(.43, -8, 0, 24),
	})
	local role, active
	local h, s, v = 0, 0, 1
	local previousScrolling
	local function render()
		plane.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		crosshair.Position = UDim2.fromScale(s, 1 - v)
		hueMarker.Position = UDim2.fromScale(h, .5)
		local color = Color3.fromHSV(h, s, v)
		sample.BackgroundColor3 = color
		sample.Text = "#" .. color:ToHex()
	end
	local function applyHex()
		local hex = sample.Text:match("^#?(%x%x%x%x%x%x)$")
		if hex then h, s, v = Paint.color(hex):ToHSV() end
		render()
	end
	if onDone then connect(sample.FocusLost, applyHex) end
	local function stopDrag()
		if active then
			active = nil
			scroll.ScrollingEnabled = previousScrolling
		end
	end
	local function update(position)
		if toGuiPoint then position = toGuiPoint(position) end
		local control = active.control
		local size, origin = control.AbsoluteSize, control.AbsolutePosition
		if size.X <= 0 or size.Y <= 0 then return end
		local x = math.clamp((position.X - origin.X) / size.X, 0, 1)
		if control == hue then h = x
		else s = x; v = 1 - math.clamp((position.Y - origin.Y) / size.Y, 0, 1) end
		render()
		onChange(role, sample.Text)
	end
	for _, control in ipairs({hue, plane}) do
		connect(control.InputBegan, function(input)
			local touch = input.UserInputType == Enum.UserInputType.Touch
			if not role or active or (not touch and input.UserInputType ~= Enum.UserInputType.MouseButton1) then return end
			if onDone and UIS:GetFocusedTextBox() == sample then sample:ReleaseFocus() end
			active = {control = control, input = input, touch = touch}
			previousScrolling = scroll.ScrollingEnabled
			scroll.ScrollingEnabled = false
			update(input.Position)
		end)
	end
	connect(UIS.InputChanged, function(input)
		if active and (if active.touch then input == active.input else input.UserInputType == Enum.UserInputType.MouseMovement) then
			update(input.Position)
		end
	end)
	connect(UIS.InputEnded, function(input)
		if active and (if active.touch then input == active.input else input.UserInputType == Enum.UserInputType.MouseButton1) then stopDrag() end
	end)
	connect(UIS.WindowFocusReleased, stopDrag)
	local self = {}
	function self:close()
		stopDrag()
		role = nil
		if onDone and UIS:GetFocusedTextBox() == sample then sample:ReleaseFocus() end
		panel.Visible = false
		card.Size = UDim2.new(1, -4, 0, closedHeight)
	end
	function self:open(nextRole, hex)
		if role == nextRole then self:close(); return end
		stopDrag()
		role = nextRole
		h, s, v = Paint.color(hex):ToHSV()
		render()
		panel.Visible = true
		card.Size = UDim2.new(1, -4, 0, openHeight)
		task.defer(function()
			if role ~= nextRole or not card.Parent then return end
			local offset = card.AbsolutePosition.Y - scroll.AbsolutePosition.Y + closedHeight
			local needed = offset - math.max(0, scroll.AbsoluteSize.Y - 173)
			if needed > 0 then
				local canvas = scroll.CanvasPosition
				scroll.CanvasPosition = Vector2.new(canvas.X, canvas.Y + needed)
			end
		end)
	end
	connect(done.Activated, function()
		if onDone then applyHex() end
		local selectedRole, hex = role, sample.Text
		self:close()
		if onDone and selectedRole then onDone(selectedRole, hex) end
	end)
	return self
end

return Picker
