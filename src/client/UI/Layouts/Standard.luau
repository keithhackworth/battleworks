local Components = script.Parent.Parent.Components
local DogTagMenu = require(Components.DogTagMenu)
local Footlocker = require(Components.Footlocker)
local Header = require(Components.Header)

local Style = require(script.Parent.Parent.InteractionStyle)

local Standard = {}

-- Focused panes keep their geometry when the rail must open as an overlay.
function Standard.navigationGeometry(width,navWidth,surface,expanded)
 local overlay=surface=="gameplay" or width<620
 return if expanded and not overlay then navWidth else 0, expanded and overlay
end

function Standard.new(parent, options, spacing)
	spacing = spacing or {}
	local margin = spacing.margin or 0
	local headerGap = math.clamp(spacing.headerGap or 2, 0, 4)
	local columnGap = spacing.columnGap or 4
	local root = Instance.new("Frame")
	root.Name = "Standard"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = false
	root.Parent = parent

	local header = Header.new(root, options.theme, options.assets, options.onClose)
	local navigationLocked=false
	local menu = DogTagMenu.new(root, options.items, options.theme, options.assets, function(item)
		if navigationLocked then return false end
		if options.onSelect then return options.onSelect(item) end
	end)
	local panel, content, setSurfaceVisible = Footlocker.new(root, options.theme, options.assets)
	local layout = { root = root, content = content, toolbar = header.toolbar }

	local toggle = Instance.new("TextButton")
	toggle.Name = "ToggleDogTags"
	toggle.Font = options.theme.font
	toggle.TextSize = 14
	toggle.TextColor3 = options.theme.text
	toggle.BackgroundColor3 = options.theme.panel
	toggle.BorderSizePixel = 0
	local toggleBorder = Style.surface(toggle)
	toggle.ZIndex = 5
	toggle.Parent = root
	header.root.ZIndex = 4
	menu.root.ZIndex = 3
	local boxAsset = options.assets.get("branding/menu_box2.png")
	local artwork
	if boxAsset then
		toggle.BackgroundTransparency = 1
		toggle.AutoButtonColor = false
		artwork = Instance.new("ImageLabel")
		artwork.Name = "MenuBox"
		artwork.Image = boxAsset.image
		artwork.BackgroundTransparency = 1
		artwork.Size = UDim2.fromScale(1, 1)
		artwork.ScaleType = Enum.ScaleType.Fit
		artwork.Parent = toggle
	end

	local playground, editor, expanded = false, false, true
	local workspace=false
	local lastState
	local persistent=options.persistentNavigation
	local surface=options.surface or "page"
	local overlayRail
	if persistent then
		expanded=options.presentation~="Retracted"
		overlayRail=Instance.new("Frame")
		overlayRail.Name="NavigationRail"
		Style.fill(overlayRail,options.theme.background)
		overlayRail.ZIndex=2
		overlayRail.Active=true
		overlayRail.Parent=root
	end
	function layout:setNavigationLocked(locked)
		navigationLocked=locked==true
		toggle.Interactable=not navigationLocked
		toggle.Selectable=not navigationLocked
		menu.root.Interactable=not navigationLocked
	end
	local function fullWidth()
		return workspace and (not lastState or lastState.viewport.X < 900)
	end
	local function showsChest()
		return boxAsset ~= nil and (editor or not playground)
	end
	local function update()
		if editor then
			header.root.Visible=false
			toggle.Visible=false
			menu.root.Visible=false
			menu:setRetracted(true,true)
			setSurfaceVisible(false)
			if overlayRail then overlayRail.Visible=false end
			if lastState then layout:resize(lastState) end
			if options.onEditorMenu then options.onEditorMenu(false) end
			return
		end
		toggle.Visible=true
		menu.root.Visible=true
		if persistent then
			toggle.Text=if artwork then "" else "Menu"
			toggle.Name=if expanded then "Retract Main Menu" else "Expand Main Menu"
			header.root.Visible=surface=="page"
			setSurfaceVisible(surface=="page")
			menu:setRetracted(not expanded,not lastState)
			if lastState then layout:resize(lastState) end
			if options.onPresentation then options.onPresentation(if expanded then "Expanded" else "Retracted") end
			return
		end
		header.root.Visible = not fullWidth() and (not playground or expanded)
		toggle.Visible = not fullWidth()
		menu.root.Visible = not fullWidth()
		local showBox = showsChest()
		if artwork then artwork.Visible = showBox end
		toggleBorder.Enabled = not showBox
		toggle.BackgroundTransparency = if showBox then 1 else 0
		toggle.AutoButtonColor = not showBox
		toggle.Text = if showBox then "" elseif playground then "MENU" elseif expanded then "Hide Menu" else "Menu"
		setSurfaceVisible(not workspace and not playground and not editor)
		menu:setRetracted(fullWidth() or not expanded)
		if lastState then layout:resize(lastState) end
		if editor then
			if options.onEditorMenu then options.onEditorMenu(expanded) end
		elseif options.onGameplayView then options.onGameplayView(playground and not expanded) end
	end
	function layout:setNavigationPresentation(presentation,surfaceKind)
		if not persistent or navigationLocked then return false end
		assert(presentation=="Expanded" or presentation=="Retracted","Unknown navigation presentation")
		expanded=presentation=="Expanded"
		surface=surfaceKind or surface
		update()
		return true
	end
	local toggled = toggle.Activated:Connect(function()
		if navigationLocked then return end
		expanded = not expanded
		update()
	end)
	update()
	function layout:setPlayground(value, editing)
		if playground == value and editor == editing then return end
		local enteringEditor = editing and not editor
		playground, editor = value, editing
		expanded = not (value or editing)
		if enteringEditor then menu:setRetracted(true, true) end
		update()
	end

	function layout:setWorkspace(value)
		if workspace==value then return end
		workspace=value
		update()
	end

	function layout:resize(state)
		lastState = state
		local width = math.max(0, state.viewport.X - 2 * margin)
		if editor then
			local top=state.topbarBottom+margin
			panel.Position=UDim2.fromOffset(margin,top)
			panel.Size=UDim2.fromOffset(width,math.max(0,state.viewport.Y-top-margin))
			menu.onTagHeightChanged=nil
			return
		end
		if persistent then
			local rail=math.min(width,math.max(state.navWidth,168))
			local reserved,overlay=Standard.navigationGeometry(width,rail,surface,expanded)
			local separation=math.max(columnGap,Style.spacing.lg)
			local caseWidth=math.min(rail,120)
			local caseHeight=if boxAsset then caseWidth*boxAsset.height/boxAsset.width else 48
			local top=state.topbarBottom+margin
			local caseTop=top-math.max(0,caseHeight-48)*.1
			toggle.Position=UDim2.fromOffset(margin,caseTop)
			toggle.Size=UDim2.fromOffset(caseWidth,math.max(48,caseHeight))
			local menuTop=math.max(top+48,caseTop+caseHeight)
			overlayRail.Visible=overlay
			overlayRail.Position=UDim2.fromOffset(margin,top)
			overlayRail.Size=UDim2.fromOffset(rail,math.max(0,state.viewport.Y-top))
			local left=margin+reserved+(if reserved>0 then separation else 0)
			local headerLeft=math.max(left,if reserved>0 then left else margin+caseWidth+columnGap)
			local headerWidth=math.max(0,width-headerLeft+margin)
			local bodyTop=if surface=="workspace" and reserved==0 then menuTop+headerGap else top
			if surface=="page" then
				header.root.Position=UDim2.fromOffset(headerLeft,top)
				header.root.Size=UDim2.fromOffset(headerWidth,state.headerHeight)
				bodyTop=top+math.max(48,state.headerHeight)+headerGap
			end
			menu.onTagHeightChanged=function(tagHeight)
				local contentTop=bodyTop
				if surface=="page" then
					local headerHeight=header:resize(headerWidth,state.headerHeight,state.scale,tagHeight)
					contentTop=math.max(bodyTop,top+headerHeight+headerGap)
				end
				panel.Position=UDim2.fromOffset(left,contentTop)
				panel.Size=UDim2.fromOffset(math.max(0,width-left+margin),math.max(0,state.viewport.Y-contentTop-margin))
			end
			menu:resize(Vector2.new(margin,menuTop),Vector2.new(rail,math.max(0,state.viewport.Y-menuTop-margin)),state,
				Vector2.new(margin+caseWidth*.5,caseTop+caseHeight*.49),
				Vector2.new(margin+caseWidth*.105,caseTop+caseHeight*.88))
			return
		end
		local wideWorkspace = workspace and not fullWidth()
		if content:GetAttribute("HasDogTagNavigation") ~= wideWorkspace then
			content:SetAttribute("HasDogTagNavigation", wideWorkspace)
		end
		header.root.Visible = not fullWidth() and (not playground or expanded)
		toggle.Visible = not fullWidth()
		menu.root.Visible = not fullWidth()
		if fullWidth() then
			local top=math.max(state.topbarBottom,state.headerTop)+4
			panel.Position=UDim2.fromOffset(margin+6,top)
			panel.Size=UDim2.fromOffset(math.max(0,width-12),math.max(0,state.viewport.Y-top-6))
			menu.onTagHeightChanged=nil
			return
		end
		local navWidth = math.min(state.navWidth, width)
		local showBox = showsChest()
		local toggleWidth = if playground or (editor and not expanded) then math.min(navWidth,72) else navWidth
		local toggleHeight = if showBox then toggleWidth * boxAsset.height / boxAsset.width elseif playground then 32 else 29
		local visibleToggleTop = state.topbarBottom + 1
		-- The visible lid starts below the transparent band in menu_box2.png.
		local topPadding = if showBox then toggleHeight * (91 / 896) else 0
		local toggleTop = visibleToggleTop - topPadding
		toggle.Position = UDim2.fromOffset(margin, toggleTop)
		toggle.Size = UDim2.fromOffset(toggleWidth, toggleHeight)

		local headerLeft = state.headerLeft
		if state.headerTop + state.headerHeight > visibleToggleTop then
			headerLeft = math.max(headerLeft, margin + toggleWidth + columnGap)
		end
		local headerWidth = math.max(0, state.headerRight - headerLeft)
		header.root.Position = UDim2.fromOffset(headerLeft, state.headerTop)
		header.root.Size = UDim2.fromOffset(headerWidth, state.headerHeight)

		local top = state.headerTop + state.headerHeight + headerGap
		local expandedHeight = if boxAsset then navWidth * boxAsset.height / boxAsset.width else 29
		local menuTop = if editor then math.max(top, visibleToggleTop + expandedHeight * 0.90) else math.max(top, toggleTop + toggleHeight)
		local parking = Vector2.new(margin + toggleWidth / 2, toggleTop + toggleHeight * 0.49)
		local boxHook = if showBox then Vector2.new(margin + toggleWidth * 0.105, toggleTop + toggleHeight * 0.88)
			elseif playground then Vector2.new(margin + toggleWidth / 2, toggleTop + toggleHeight) else nil
		menu.onTagHeightChanged = function(tagHeight)
			local headerHeight = header:resize(headerWidth, state.headerHeight, state.scale, tagHeight)
			local panelTop = state.headerTop + headerHeight + headerGap
			if editor then panelTop = math.max(panelTop, visibleToggleTop + 30) end
			local panelLeft = if editor then margin else margin + navWidth + columnGap
			panel.Position = UDim2.fromOffset(panelLeft, panelTop)
			panel.Size = UDim2.fromOffset(if editor then width else math.max(0, width - navWidth - columnGap),
				math.max(0, state.viewport.Y - panelTop - margin))
		end
		local menuHeight = math.max(0, state.viewport.Y - menuTop - margin)
		if wideWorkspace then menu:setRetracted(not expanded) end
		menu:resize(Vector2.new(margin, menuTop), Vector2.new(navWidth, menuHeight), state, parking, boxHook)
	end

	function layout:setSelected(id)
		header:setTagArtwork(menu:setSelected(id))
		if lastState then layout:resize(lastState) end
	end
	function layout:setHeader(content)
		header:setContent(content)
		if lastState then layout:resize(lastState) end
	end
	function layout:destroy()
		toggled:Disconnect()
		menu:destroy()
		header:destroy()
		root:Destroy()
	end
	return layout
end

return Standard
