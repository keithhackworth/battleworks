local Math = require(game.ReplicatedStorage.Shared.WorldEditorMath)
local Heightfield = require(game.ReplicatedStorage.Shared.WorldHeightfield)
local Document = require(game.ReplicatedStorage.Shared.WorldEditorDocument)
local Markers = require(game.ReplicatedStorage.Shared.GameplayMarkers)
-- Layout and presentation for the existing World Editor controls.
local Skin = require(script.Parent.WorldEditorSkin)
local WorldSettings = require(game.ReplicatedStorage.Shared.WorldSettings)
local Controls = require(script.Parent.Parent.UI.Components.Controls)
local Windows = require(script.Parent.Parent.UI.Components.Windows)
local Style = require(script.Parent.Parent.UI.InteractionStyle)
local Input = game:GetService("UserInputService")
local Guides = require(script.Parent.WorldEditorZoneGuides)
local Presentation = {}
local dark, olive, cream, gold = Skin.recess, Skin.olive, Skin.ink, Skin.gold

local function area(object, x, y, width, height)
	object.Position = UDim2.fromOffset(x, y)
	object.Size = UDim2.fromOffset(math.max(0, width), math.max(0, height))
end

local function append(list, ...)
	for _, object in ipairs({...}) do table.insert(list, object) end
end

function Presentation.install(view, context, ui)
	local make, button, text, scrolling = ui.make, ui.button, ui.text, ui.scrolling
	local frame = view.frame
	local toolbar = view.toolbar
	local function panel(parent, name)
		return make("Frame", parent, {Name = name, BackgroundColor3 = dark, BorderSizePixel = 0, Active = true})
	end
	local function flow(parent)
		local container = scrolling(parent, "Controls", UDim2.fromScale(1, 1), UDim2.fromOffset(0, 0))
		container.BackgroundTransparency = 1
		make("UIPadding", container, {PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5)})
		local grid = make("UIGridLayout", container, {CellSize = UDim2.fromOffset(122, 27), CellPadding = UDim2.fromOffset(4, 4), SortOrder = Enum.SortOrder.LayoutOrder})
		return container, grid
	end
	local function list(parent)
		local container = scrolling(parent, "Fields", UDim2.fromScale(1, 1), UDim2.fromOffset(0, 0))
		make("UIPadding", container, {PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 8)})
		make("UIListLayout", container, {Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder})
		return container
	end
	local function put(parent, controls)
		for index, control in ipairs(controls) do
			control.Parent = parent
			control.LayoutOrder = index
			if parent.Name:match("Actions$") and control:IsA("TextButton") then
				control.TextWrapped = true
				control.TextSize = 12
			end
		end
	end
	local function shield(name, z)
		local node = panel(frame, name)
		node.BackgroundColor3 = Color3.new(0, 0, 0)
		node.BackgroundTransparency = 0.45
		node.Size = UDim2.fromScale(1, 1)
		node.ZIndex = z
		node.Visible = false
		return node
	end

	view.left = panel(frame, "ToolRail")
	local quick = panel(view.left, "ControlStaging")
	local inspector = panel(frame, "Inspector")
	view.inspector = inspector
	local toolsBack = Skin.inset(inspector, "ToolSettingsRecess")
	local selectionBack = Skin.inset(inspector, "SelectionPropertiesRecess")
	local toolsHeader, toolsTitle = Skin.header(inspector, "TOOL SETTINGS")
	local selectionHeader, selectionTitle = Skin.header(inspector, "SELECTION PROPERTIES")
	local inspectorWidth, inspectorHeight = 0, 0
	local headerHeight = 22
	local chrome = Skin.inset(frame, "ViewportFrameMetal")
	chrome.BackgroundColor3 = olive
	Skin.metal(chrome, nil, 0.12)
	chrome.ZIndex = 1
	view.viewport.ZIndex = 2
	for _, x in ipairs({0, 1}) do
		for _, y in ipairs({0, 1}) do
			Skin.rivet(chrome, x, y, if x == 0 then 3 else -3, if y == 0 then 3 else -3)
		end
	end
	local footer = Skin.inset(frame, "EditorFooter")
	footer.BackgroundColor3 = olive
	Skin.metal(footer, Color3.fromRGB(222, 190, 153), 0.08)
	for _, x in ipairs({0, 1}) do
		Skin.rivet(footer, x, 0.5, if x == 0 then 7 else -7, 0)
	end
	local footerHazard = Skin.icon(footer, "hazard", UDim2.fromOffset(36, 32), UDim2.new(0, 10, 0.5, -16))
	footerHazard.ImageTransparency = 0.08
	local statusWell = Skin.inset(footer, "StatusWell")
	local hintWell = Skin.inset(footer, "ContextWell")
	view.saveStatus=text(hintWell,"SaveStatus","",16)
 view.saveStatus.TextTruncate=Enum.TextTruncate.AtEnd
 view.saveStatus.TextSize=11
 view.gameRules=button(hintWell,"GameRules","Game Rules",UDim2.fromScale(.46,1),UDim2.fromScale(.54,0))
 view.gameRules.Visible=false
 Skin.button(view,view.gameRules,{size=11})
 view.gameReadiness=button(hintWell,"GameReadiness","Game setup",UDim2.fromScale(.54,1),UDim2.fromOffset(0,0))
 view.gameReadiness.Visible=false
 Skin.button(view,view.gameReadiness,{size=11})
 local statusFlow = scrolling(statusWell, "StatusMessages", UDim2.fromScale(1, 1), UDim2.fromOffset(0, 0))
	statusFlow.BackgroundTransparency = 1
	statusFlow.ScrollBarThickness = 2
	view.status.Parent = statusFlow
	view.status.AutomaticSize = Enum.AutomaticSize.Y
	view.status.TextYAlignment = Enum.TextYAlignment.Top
	local hintFlow = scrolling(hintWell, "StatusContext", UDim2.fromScale(1, 1), UDim2.fromOffset(0, 0))
	hintFlow.BackgroundTransparency = 1
	hintFlow.ScrollBarThickness = 2
	view.hint.Parent = hintFlow
	view.hint.AutomaticSize = Enum.AutomaticSize.Y
	view.hint.TextYAlignment = Enum.TextYAlignment.Top
	view.status.BackgroundTransparency = 1
	view.status.Font = Skin.font
	view.hint.Font = Skin.font
	Skin.metal(toolbar, nil, 0.35)
	Skin.metal(view.left, nil, 0.75)
	view.selected.Parent = inspector
	view.instanceNameLabel.Parent = inspector
	view.instanceName.Parent = inspector
	make("UIPadding",view.instanceName,{PaddingLeft=UDim.new(0,7),PaddingRight=UDim.new(0,7)})
	view.selected.AutomaticSize = Enum.AutomaticSize.None
	view.selected.TextSize = 12
	local groups = {}
	local quickGroups = {}
	local subToolGroups = {}
	local categories = {"Placement", "Rotation", "Physics", "Motion", "Sound"}
	local toolMode = "Select"
	local selection
	local inspecting, inspectorOverride = true, nil
	for _, name in ipairs(categories) do
		groups[name] = list(inspector)
		groups[name].Name = name .. "Properties"
	end
	local function field(group, name)
		view.fieldLabels[name].Parent = groups[group]
		view.fields[name].Parent = groups[group]
	end
	for _, name in ipairs({"x", "y", "z", "scale", "sizeX", "sizeY", "sizeZ", "scaleX", "scaleY", "scaleZ"}) do field("Placement", name) end
	for _, name in ipairs({"pitch", "yaw", "roll"}) do field("Rotation", name) end
	local range=Heightfield.MaxPaintRadius-1
	view.paintRadiusSlider,view.setPaintRadiusSlider=Controls.slider(view.brushPanel,nil,0,1/range,function(fraction)
		local radius=1+math.round(fraction*range)
		if view.changePaintRadius then view.changePaintRadius(radius) end
		return (radius-1)/range
	end,nil,function(fraction) return string.format("%.4g studs",1+fraction*range) end)
	view.paintRadiusSlider.Name="PaintRadiusSlider"
	view.paintRadiusSlider.LayoutOrder=view.brushFields.paintRadius.LayoutOrder+1
	view.paintRadiusSlider.Visible=false
	view.transformSpace=Controls.button(groups.Placement,"Axes: World","Secondary",function() if view.toggleTransformSpace then view.toggleTransformSpace() end end)
	view.assetTint.Parent=groups.Placement
	view.shapeTransparency,view.setShapeTransparency=Controls.slider(groups.Placement,"Transparency",0,.01,function(value)
		if view.previewShapeTransparency then view.previewShapeTransparency(value) end
	end,Input.TouchEnabled,nil,function(value)
		if view.commitShapeTransparency then view.commitShapeTransparency(value) end
	end)
	view.shapeTransparency.Visible=false
	view.blockColor.Parent=groups.Placement
	field("Physics", "hp")
	put(groups.Physics, {view.fieldLabels.hp, view.fields.hp, view.regenerates, view.regenerationLabel,
		view.regenerationDelay, view.assetTractionLabel, view.assetTraction, view.influences})
 view.contactToggle.Parent=groups.Physics
 local contactControls={view.contactToggle}
 for _,row in view.contactButtons do row.control.Parent=groups.Physics;table.insert(contactControls,row.control) end
 view.durabilityToggle.Parent=groups.Physics;view.durabilityPreview.Parent=groups.Physics
 view.destructionBehavior.Parent=groups.Physics;view.startingHealthToggle.Parent=groups.Physics
 for _,choice in view.behaviorChoices do choice.Parent=groups.Physics end
 Skin.button(view,view.destructionBehavior,{dropdown=true})
 Skin.button(view,view.damageSources,{dropdown=true})
 view.damageSources.Parent=groups.Physics;view.damageSourceDefaults.Parent=groups.Physics
 for _,choice in view.damageSourceChoices do choice.Parent=groups.Physics end
 for _,row in view.durabilityFields do row.label.Parent=groups.Physics;row.field.Parent=groups.Physics end
 for _,row in view.contactFields do
  row.label.Parent=groups.Physics;row.field.Parent=groups.Physics
  table.insert(contactControls,row.label);table.insert(contactControls,row.field)
 end
 local contactOrders={}
 for _,control in contactControls do contactOrders[control]=control.LayoutOrder end
	for _, row in pairs(view.soundFields) do row.label.Parent, row.field.Parent = groups.Sound, groups.Sound end
	for _, row in pairs(view.spinFields) do row.label.Parent, row.field.Parent = groups.Motion, groups.Motion end
	for _, row in pairs(view.waypointFields) do row.label.Parent, row.field.Parent = groups.Motion, groups.Motion end
	for _, row in pairs(view.motionFields) do row.label.Parent, row.field.Parent = groups.Motion, groups.Motion end

	view.fitButtons = {}
	for _, mode in ipairs({"Move", "Stretch", "Scale"}) do
		view.fitButtons[mode] = button(quick, mode .. "ToSnap", mode .. " to Snap")
	end
	quickGroups.Placement = {view.fitButtons.Move, view.fitButtons.Stretch,
		view.fitButtons.Scale, view.pinA, view.pinB, view.releasePin, view.copyScale, view.pasteScale}
	subToolGroups.Rotation = {view.rotationAxes.Pitch, view.rotationAxes.Yaw, view.rotationAxes.Roll}
	quickGroups.Physics = {view.solid, view.destructible}
	subToolGroups.Motion = {view.spinToggle, view.motionDraw}
	quickGroups.Motion = {view.spinSpace, view.spinMode, view.motionPreview,
		view.motionRemove, view.motionPoint, view.motionFace, view.motionEnable}
	local sound = view.soundButtons
	view.addSoundBlock = button(quick, "AddSoundBlock", "Add Sound Block")
	view.addPaintAudio = button(quick, "AddPaintAudio", "Paint Audio")
	view.soundRelationships = list(inspector)
	view.soundRelationships.Name = "AudioRelationships"
	local relationshipLabel = text(view.soundRelationships, "RelationshipSummary", "", 100)
	local relationshipButton = button(view.soundRelationships, "SelectRelatedSound", "Select related audio")
	relationshipButton.LayoutOrder = 1
	view.selectRelatedSound = relationshipButton
	function view:setAudioRelationships(label, relatedId)
		relationshipLabel.Text = label
		relationshipButton.Visible = relatedId ~= nil
		self.relatedSoundId = relatedId
	end
	view.nextRelatedSound = button(view.soundRelationships, "NextRelatedSound", "Next relationship")
	view.nextRelatedSound.LayoutOrder = 2
	subToolGroups.Sound = {view.addSoundBlock, view.addPaintAudio}
	quickGroups.Sound = {sound.effect, sound.preview, sound.targets,
		sound.attach, sound.follow, sound.paint, view.finishPaint, view.paintBucket}
	put(groups.Sound, {sound.activation, sound.playback, sound.rollOff, sound.filter, sound.origin})
	local materialBar = panel(frame, "TerrainMaterials")
	materialBar.ZIndex = 4
	view.terrainMaterialBar = materialBar
	Skin.metal(materialBar, nil, 0.22)
	local materialChoices = {}
	for _, name in ipairs({"None", "Clear", "Grass", "Mud", "Ice", "Snow", "Pavement", "Water"}) do
		local control = view.surfaceTools[name] or button(materialBar, name, name)
		view.surfaceTools[name] = control
		control.Parent = materialBar
		table.insert(materialChoices, control)
	end
	local materialHeight = 50
	local markerDescriptions = {
		LegacyStart = "Numbered start: deploys up to three tanks in a world play test.",
		TeamSpawn = "Team spawn: deploys one tank for the assigned team.",
		TeamSpawnGroup = "Team spawn group: deploys several tanks for the assigned team.",
		IndividualSpawn = "Individual spawn: deploys one participant in a format without teams.",
		RaceStart = "Race start: forms a starting grid across the gate width and behind the line.",
		RaceCheckpoint = "Checkpoint: marks a stage on an ordered course.",
		RaceFinish = "Race finish: marks the finish line for a race course.",
		RaceRecovery = "Race recovery: provides a return point for a checkpoint recovery policy.",
		ObjectiveZone = "Objective zone: provides a destination target. Use a Scoring zone for entry scoring.",
		ScoringZone = "Scoring zone: binds to Zone entry scoring. Points are awarded on eligible entry.",
		OccupancyZone = "Occupancy zone: binds to Zone occupancy. Progress depends on who stays inside.",
		GroundLabel = "Ground marker: places a text label on the map.",
		ConfigurationZone = "Training configuration zone: places a pad for changing equipment in Training Grounds.",
	}
	view.startPlacement = button(view.left, "PlaceStart", "Place start zone")
	view.startPlacement.TextWrapped = true
	view.startPlacement.TextSize = 12
	view.markerTypes, view.markerChoices, view.markerSections = {}, {}, {}
	local markerList = Controls.scroll(view.left)
	markerList.Active = true
	markerList.Name = "GameplayZoneSections"
	view.markerList = markerList
	Controls.padding(markerList, Style.spacing.xs, Style.spacing.xs)
	Controls.stack(markerList, Style.spacing.xs)
	local function row(parent, caption, order, activate, base)
		base=base or "Secondary"
		local control, _, variant = Controls.button(parent, caption, base, activate,
			{size = "Large", touch = Input.TouchEnabled})
		control.AutomaticSize = Enum.AutomaticSize.None
		control.Size = UDim2.new(1, 0, 0, control.Size.Y.Offset)
		control.TextWrapped = true
		control.LayoutOrder = order
		return control, function(state) variant(if state=="Secondary" then base else state) end
	end
	local hoveredMarker, focusedMarker
	local function previewMarker()
		local choice = hoveredMarker or focusedMarker
		view:previewMessage(choice and markerDescriptions[choice.kind])
	end
	function view:closeZoneGuide(restoreFocus)
		if not self.zoneGuide then return false end
		self.zoneGuide:close(restoreFocus)
		return true
	end
	local function showGuide(section)
		if view:isModal() then return end
		local window = Windows.open(frame, {kind = "Modal", name = "GameplayZoneGuide",
			title = "Game setup", touch = Input.TouchEnabled, closed = function() view.zoneGuide = nil end})
		view.zoneGuide = window
		local body = Controls.scroll(window.content)
		body.Size = UDim2.fromScale(1, 1)
		body.Selectable = true
		Controls.stack(body, Style.spacing.sm)
		Controls.text(body, section.name, "Heading2").LayoutOrder = 1
		local paragraphs = table.clone(section.guide)
		table.insert(paragraphs, Guides.test)
		for i, paragraph in ipairs(paragraphs) do
			local card = Controls.card(body, paragraph[1])
			card.LayoutOrder = i + 1
			Controls.text(card, paragraph[2]).LayoutOrder = 1
		end
	end
	for index, section in ipairs(Guides.sections) do
		local group = Controls.card(markerList)
		group.LayoutOrder = index
		local header
		local entries
		header = row(group, section.name, 1, function()
			view.markerSections[section.id].expand(not entries.Visible)
		end)
		Style.text(header,"Heading3")
		entries = Controls.column(group, Style.spacing.xs)
		Controls.padding(entries,Style.spacing.sm,0)
		entries.LayoutOrder = 2
		local function expand(open)
			entries.Visible = open
			header.Text = (if open then "▾  " else "▸  ") .. section.name
			if not open then
				if hoveredMarker and hoveredMarker.section == section.id then hoveredMarker = nil end
				if focusedMarker and focusedMarker.section == section.id then focusedMarker = nil end
				previewMarker()
			end
		end
		local record = {expand = expand, header = header, entries = entries}
		view.markerSections[section.id] = record
		expand(section.id == "general")
		if section.guide then
			record.instructions = row(entries, "ⓘ  Game Setup Instructions", 1, function() showGuide(section) end)
		end
		for i, zone in ipairs(section.zones) do
			local kind, requirement = zone[1], zone[2]
			local caption = Markers.types[kind].label
			if requirement then caption ..= " · " .. requirement end
			local control, variant = row(entries, caption, i + 1,nil,if requirement and requirement:match("^Required") then "Primary" else "Secondary")
			control.Name = "MarkerType_" .. kind
			local choice = {kind = kind, button = control, variant = variant, section = section.id}
			view.markerTypes[kind] = view.markerTypes[kind] or control
			table.insert(view.markerChoices, choice)
			view:on(control.MouseEnter, function() hoveredMarker = choice; previewMarker() end)
			view:on(control.MouseLeave, function()
				if hoveredMarker == choice then hoveredMarker = nil; previewMarker() end
			end)
			view:on(control.SelectionGained, function() focusedMarker = choice; previewMarker() end)
			view:on(control.SelectionLost, function()
				if focusedMarker == choice then focusedMarker = nil; previewMarker() end
			end)
		end
	end
	function view:setZoneGame(mode)
		local section = Guides.relevant(mode)
		local gameId = mode and mode.id
		if section == self.markerSection and gameId == self.markerGameId then return end
		self.markerSection, self.markerGameId = section, gameId
		for id, record in self.markerSections do record.expand(id == section) end
		markerList.CanvasPosition = Vector2.zero
	end

	local contextPanels, actionGrids, subPanels, subGrids = {}, {}, {}, {}
	local sectionHeaders = {}
	local terrainIcons = {"terrain", "raise", "lower", "smooth", "flatten", "ravine", "tunnel"}
	local terrainOperations = {view.terrainTools["No Change"], view.terrainTools.Raise, view.terrainTools.Lower, view.terrainTools.Smooth,
		view.terrainTools.Flatten, view.surfaceTools["Carve Ravine"], view.surfaceTools.Tunnel}
	local extraTerrain = {view.tunnelNew, view.tunnelNext, view.tunnelDelete}
	quickGroups.Terrain = terrainOperations
	for i, control in ipairs(materialChoices) do
		Skin.button(view, control, if i > 2 then {swatch = i - 2, size = 11} else {size = 12})
	end
	for i, control in ipairs(terrainOperations) do
		if control == view.surfaceTools["Carve Ravine"] then control.Text = "Ravine" end
		Skin.button(view, control, {icon = terrainIcons[i], size = 10})
	end
	local function section(name, suffix, controls)
		local container, grid = flow(view.left)
		container.Name = name .. suffix
		put(container, controls)
		local title = if suffix == "SubTools" then "TOOL OPTIONS" else "OPERATIONS"
		if name == "Terrain" then title = if suffix == "SubTools" then "TERRAIN MATERIALS" else "TERRAIN OPERATIONS" end
		sectionHeaders[container] = Skin.header(view.left, title)
		return container, grid
	end
	for name, controls in pairs(quickGroups) do
		contextPanels[name], actionGrids[name] = section(name, "Actions", controls)
	end
	contextPanels.Start = markerList
	sectionHeaders[markerList] = Skin.header(view.left, "GAMEPLAY ZONES")
	for name, controls in pairs(subToolGroups) do
		subPanels[name], subGrids[name] = section(name, "SubTools", controls)
	end
	local tunnelPanel = flow(view.left)
	tunnelPanel.Name = "TunnelActions"
	put(tunnelPanel, extraTerrain)
	local tunnelHeader = Skin.header(view.left, "TUNNEL")
	function view:setTunnelControlsVisible(visible)
		tunnelPanel.Visible, tunnelHeader.Visible = visible, visible
	end
	quick:Destroy()

	local menuShield = shield("EditorMenuBackdrop", 5)
	menuShield.BackgroundTransparency = 1
	local dropdowns, dropdownCounts = {}, {}
	local menuNames = {"File", "World", "View", "Games", "Context", "Asset", "Game", "Test"}
	local menuButtons = {}
	local objectMenu
	local function closeDropdown()
		menuShield.Visible = false
		if objectMenu then objectMenu.Visible=false end
		for _, dropdown in pairs(dropdowns) do dropdown.Visible = false end
	end
	local closeMenu = make("TextButton", menuShield, {Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1)})
	view:on(closeMenu.Activated, closeDropdown)
	local function dropdown(name, controls)
		local window = scrolling(menuShield, name .. "Dropdown", UDim2.fromScale(1,1), UDim2.fromOffset(0,0))
		window.Visible = false
		window.ZIndex = 2
		make("UIListLayout", window, {Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder})
		put(window, controls)
		for _, control in ipairs(controls) do
			control.Size = UDim2.new(1, 0, 0, 31)
			if control:IsA("TextButton") and control ~= view.zoneVisibility then view:on(control.Activated, closeDropdown) end
		end
		dropdowns[name] = window
		dropdownCounts[name] = #controls
		return window
	end
	view.importMenu = button(toolbar, "ImportMenu", "Import JSON")
	view.terrainVisibility = button(toolbar, "TerrainVisibility", "Hide Terrain")
	view.scaleVisibility = button(toolbar, "ScaleVisibility", "Hide Tank Scale")
	view.markerVisibility = button(toolbar, "MarkerVisibility", "Hide Gameplay Markers")
	view.zoneVisibility = button(toolbar, "ZoneVisibility", "Zone Visibility  ›")
	local zones = dropdown("Zones", {})
	function view:showZoneVisibility(entries, hidden, change)
		closeDropdown()
		for _, row in zones:GetChildren() do
			if row:IsA("GuiObject") then row:Destroy() end
		end
		local all = button(zones, "AllZones", "")
		local rows = {}
		local function update()
			local allVisible = true
			for index, entry in ipairs(entries) do
				local visible = not hidden[entry.id]
				rows[index].Text = (if visible then "☑  " else "☐  ") .. entry.label
				allVisible = allVisible and visible
			end
			all.Text = if #entries == 0 then "No zone markers" elseif allVisible then "☑  Unselect all" else "☐  Select all"
			return allVisible
		end
		all.Size = UDim2.new(1,-5,0,31)
		for index, entry in ipairs(entries) do
			local row = button(zones, "ZoneMarker", "")
			row.LayoutOrder = index
			row.Size = all.Size
			row.TextTruncate = Enum.TextTruncate.AtEnd
			rows[index] = row
			row.Activated:Connect(function()
				change({entry}, not hidden[entry.id])
				update()
			end)
		end
		all.Activated:Connect(function()
			if #entries == 0 then return end
			change(entries, update())
			update()
		end)
		update()
		dropdownCounts.Zones = #entries + 1
		zones.CanvasPosition = Vector2.zero
		zones.Visible = true
		menuShield.Visible = true
		self:layout()
	end
	local fileControls = {view.newWorld, view.openWorld}
	if context.royale then table.insert(fileControls, view.openPlayground) end
	view.back.Text = if context.integratedEditor then "Leave Editor" else "Main Menu"
	view.deleteWorld=button(toolbar,"DeleteWorld","Delete World")
	view.deleteWorld.Visible=false
	append(fileControls, view.saveWorld, view.saveAs, view.importMenu, view.export, view.deleteWorld, view.back)
	dropdown("File", fileControls)
	local sensitivityLabel = text(toolbar, "SensitivityHeading", "Camera sensitivity", 24)
	view.focusSelected = button(toolbar, "FocusSelected", "Focus Selected  •  F")
	dropdown("View", {view.terrainVisibility, view.soundVisibility, sensitivityLabel, view.cameraSensitivity,
		view.frameWorld, view.focusSelected, view.scaleVisibility, view.markerVisibility, view.zoneVisibility, view.traversability, view.inspect})
	view.arenaGames = button(toolbar, "ArenaGameManager", "Game Mode Manager")
	dropdown("Games", {view.arenaGames})
	view.authoringDropdown=dropdown("Context", {})
	view.autoSnapRepeat=button(toolbar,"AutoSnapRepeat","Auto-Snap Repeat")
	dropdown("Asset",{view.autoSnapRepeat})
	view.gameDropdown=dropdown("Game",{})
	for _, name in ipairs(menuNames) do
		local control = if name == "Test" then view.worlds else button(toolbar, name:gsub(" ", ""), name)
		menuButtons[name] = control
		control.Parent = toolbar
		if name == "Test" then
			control.Text = "Test"
			control.TextColor3 = dark
			control.BackgroundColor3 = gold
			view:on(control.Activated, closeDropdown)
		elseif dropdowns[name] and name~="Context" and name~="Game" then
			view:on(control.Activated, function()
				local wasOpen = dropdowns[name].Visible
				closeDropdown()
				if not wasOpen then menuShield.Visible = true; dropdowns[name].Visible = true end
			end)
		end
		local menuIcons = {File = "folder", World = "world", View = "view", Games = "world", Test = "play"}
		Skin.button(view, control, {icon = menuIcons[name], side = name~="Context", dropdown = dropdowns[name] ~= nil, gold = name == "Test", size = 13})
	end

	view.fileMenu = menuButtons.File
	view.authoringContext = menuButtons.Context
	view.gameMenu = menuButtons.Game
	view.authoringContext.Text = "Global"
	view.authoringContext.TextTruncate = Enum.TextTruncate.AtEnd
 local authoringStyle={on=function(_,signal,callback) return signal:Connect(callback) end}
 function view:showAuthoringChoices(choices,menuName)
  menuName=menuName or "Context"
  local dropdown=dropdowns[menuName]
  local wasOpen=dropdown.Visible
  closeDropdown()
  if wasOpen then return end
  Skin.release(authoringStyle)
  for _,row in dropdown:GetChildren() do if row:IsA("GuiObject") then row:Destroy() end end
  for index,choice in choices do
   local row=if choice.action then button(dropdown,"ContextChoice",choice.text) else text(dropdown,"ContextNotice",choice.text,44)
   row.LayoutOrder=index
   row.Size=UDim2.new(1,-4,0,if choice.divider then Style.metrics.border else if choice.action then 31 else 44)
   if choice.divider then Style.fill(row,Skin.edge) end
   if choice.action then
    Skin.button(authoringStyle,row,{size=13})
    row.TextTruncate=Enum.TextTruncate.AtEnd
    row.Activated:Connect(function() closeDropdown();choice.action() end)
   else row.TextWrapped=true end
  end
  dropdownCounts[menuName]=#choices
  dropdown.Visible=true
  menuShield.Visible=true
  self:layout()
 end
	view.gamesMenu = menuButtons.Games
	view.gamesMenu.Visible = false
	function view:setArenaDeveloper(authorized)
		self.gamesMenu.Visible = authorized
		if not authorized and dropdowns.Games.Visible then closeDropdown() end
	end

	local settingsShield = shield("WorldSettingsModal", 18)
	local settingsOutside=make("TextButton",settingsShield,{Name="CancelOutside",Text="",BackgroundTransparency=1,Size=UDim2.fromScale(1,1)})
	local settings = panel(settingsShield, "WorldSettings")
	settings.AnchorPoint = Vector2.new(0.5, 0.5)
	settings.Position = UDim2.fromScale(0.5, 0.5)
	settings.Size = UDim2.new(0.84, 0, 0, 254)
	make("UISizeConstraint", settings, {MaxSize = Vector2.new(440, 370)})
	local settingsList = list(settings)
	put(settingsList, view.dimensionRows)
	local boundary = text(settingsList, "Boundary", "World boundary is always enabled.", 27)
	boundary.LayoutOrder = 6
	view.groundMaterial = button(settingsList, "GroundMaterial", "Ground material")
	view.groundMaterial.LayoutOrder = 7
	Skin.button(view, view.groundMaterial, {dropdown = true})
	local materialPicker = Skin.inset(settingsList, "GroundMaterialChoices")
	materialPicker.LayoutOrder = 8
	materialPicker.Size = UDim2.new(1, -10, 0, 120)
	materialPicker.Visible = false
	make("UIPadding", materialPicker, {
		PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), PaddingTop = UDim.new(0, 4),
	})
	make("UIGridLayout", materialPicker, {
		CellSize = UDim2.new(0.5, -2, 0, 25), CellPadding = UDim2.fromOffset(4, 4),
		FillDirectionMaxCells = 2, SortOrder = Enum.SortOrder.LayoutOrder,
	})
	view.groundMaterialChoices = {}
	for index, material in ipairs(WorldSettings.GroundMaterials) do
		local caption = if material == "WoodPlanks" then "Wood Planks" else material
		local choice = button(materialPicker, material, caption)
		choice.LayoutOrder = index
		Skin.button(view, choice)
		view.groundMaterialChoices[material] = choice
		view:on(choice.Activated, function() materialPicker.Visible = false end)
	end
	view:on(view.groundMaterial.Activated, function() materialPicker.Visible = not materialPicker.Visible end)
	function view:setGroundMaterial(material)
		local caption = if material == "WoodPlanks" then "Wood Planks" else material
		self.groundMaterial.Text = "Default terrain: " .. caption
		for name, choice in pairs(self.groundMaterialChoices) do Skin.select(choice, name == material) end
	end
	local colorLabel = text(settingsList, "GroundColorLabel", "Ground color (R, G, B)", 22)
	colorLabel.LayoutOrder = 9
	view.groundColor = make("TextBox", settingsList, {Name = "GroundColor", LayoutOrder = 10,
		Size = UDim2.new(1,-8,0,28), Text = "", ClearTextOnFocus = false,
		TextColor3 = cream, BackgroundColor3 = olive, Font = Enum.Font.Code, TextSize = 14})
	view.worldTraction = {}
	for index, material in ipairs({"Grass", "Mud", "Snow", "Ice"}) do
		local label = text(settingsList, material .. "TractionLabel", material .. " traction default (% of pavement)", 22)
		label.LayoutOrder = 9 + 2 * index
		view.worldTraction[material] = make("TextBox", settingsList, {Name = material .. "Traction",
			LayoutOrder = 10 + 2 * index, Size = UDim2.new(1,-8,0,28), Text = "", ClearTextOnFocus = false,
			TextColor3 = cream, BackgroundColor3 = olive, Font = Enum.Font.Code, TextSize = 14})
	end
	view.worldSpeed = {}
	for index, material in ipairs(require(game.ReplicatedStorage.Shared.TerrainMaterials).SpeedSurfaces) do
		local label = text(settingsList, material .. "SpeedLabel", material .. " max speed (%)", 22)
		label.LayoutOrder = 20 + 2 * index
		local field = make("TextBox", settingsList, {Name = material .. "MaxSpeed", LayoutOrder = 21 + 2 * index,
			Size = UDim2.new(1,-8,0,28), Text = "", PlaceholderText = "Terrain default", ClearTextOnFocus = false})
		Skin.field(view,field)
		view.worldSpeed[material] = field
	end
	view.worldProfile = button(settingsList, "WorldProfile", "World identity, eligibility & defaults")
	view.worldProfile.LayoutOrder = 20
	Skin.button(view,view.worldProfile)
	view:on(view.worldProfile.Activated,function() settingsShield.Visible=false end)
	local settingsClose = button(settings, "Done", "Done", UDim2.new(1,-16,0,30), UDim2.new(0,8,1,-35))
	settingsList.Size = UDim2.new(1,0,1,-42)
	settings.Size = UDim2.fromScale(0.84,0.85)
	view:on(settingsClose.Activated, function() materialPicker.Visible = false; settingsShield.Visible = false end)
	view:on(settingsOutside.Activated,function() materialPicker.Visible=false;settingsShield.Visible=false end)
	view:on(menuButtons.World.Activated, function()
  closeDropdown()
  if view.activeGame then view:message("Switch to Global to edit World Settings.");return end
  if view.flushWorld then view.flushWorld(function() settingsShield.Visible=true end) else settingsShield.Visible=true end
 end)

	local leaveShield = shield("LeaveEditorModal", 27)
	local leaveOutside=make("TextButton",leaveShield,{Name="CancelOutside",Text="",BackgroundTransparency=1,Size=UDim2.fromScale(1,1)})
	local leavePanel = panel(leaveShield, "LeaveEditor")
	leavePanel.AnchorPoint = Vector2.new(0.5, 0.5)
	leavePanel.Position = UDim2.fromScale(0.5, 0.5)
	leavePanel.Size = UDim2.new(0.85, 0, 0, 128)
	make("UISizeConstraint", leavePanel, {MaxSize = Vector2.new(420, 128)})
	local leaveText = text(leavePanel, "Message", "Unsaved changes. Save from File before leaving, or keep this draft for this session.", 66)
	leaveText.Position = UDim2.fromOffset(10, 8)
	local stay = button(leavePanel, "Stay", "Keep Editing", UDim2.new(0.48,-12,0,32), UDim2.fromOffset(8, 81))
	local leave = button(leavePanel, "Leave", "Leave Editor", UDim2.new(0.48,-12,0,32), UDim2.new(0.52,0,0,81))
	local exitAction
	view:on(stay.Activated, function() exitAction = nil; leaveShield.Visible = false end)
	view:on(leaveOutside.Activated,function() exitAction=nil;leaveShield.Visible=false end)
	view:on(leave.Activated, function()
		local action = exitAction
		exitAction = nil
		leaveShield.Visible = false
		if action then action() end
	end)
	function view:confirmExit(action,message,caption)
  leaveText.Text=message or "Unsaved changes. Save from File before leaving, or keep this draft for this session."
  leave.Text=caption or "Leave Editor"
  exitAction = action
		leaveShield.Visible = true
	end

	view.palette.Parent = view.left
	local catalogHeader = Skin.header(view.left, "ASSET CATALOG")
	Skin.field(view, view.search)
	view.recentAssets.Parent = view.left
	view.assetSelect = button(view.left, "PlaceAsset", "Place Asset")
 view.shapeTools=panel(view.left,"DrawShape")
 view.shapeButtons={}
 for index,kind in ipairs({"Rectangle","Circle","Polygon","Finish"}) do
  local control=button(view.shapeTools,kind,kind)
  control.Position=UDim2.new((index-1)/4,0,0,0);control.Size=UDim2.new(1/4,-2,0,24)
  Skin.button(view,control,{size=11});view.shapeButtons[kind]=control
 end
 local paintRectangle=button(view.shapeTools,"PaintRectangle","Paint Rectangle")
 paintRectangle.Position=UDim2.fromOffset(0,26)
 paintRectangle.Size=UDim2.new(.5,-2,0,23)
 Skin.button(view,paintRectangle,{size=11})
 view.shapeButtons.PaintRectangle=paintRectangle
 view.shapeColor=button(view.shapeTools,"ShapeColor","Shape Color")
 view.shapeColor.Position=UDim2.new(.5,0,0,26)
 view.shapeColor.Size=UDim2.new(.5,0,0,23)
 Skin.button(view,view.shapeColor,{size=12})
 local swatch=make("Frame",view.shapeColor,{Name="CurrentColor",BorderSizePixel=0,
  Position=UDim2.fromOffset(6,4),Size=UDim2.fromOffset(15,15),BackgroundColor3=Color3.fromRGB(118,126,82)})
 local colorShield=shield("ShapeColorPicker",25)
 local pickerBody=scrolling(colorShield,"ShapeColorControls",UDim2.fromScale(.9,.9),UDim2.fromScale(.5,.5))
 pickerBody.AnchorPoint=Vector2.new(.5,.5)
 make("UISizeConstraint",pickerBody,{MaxSize=Vector2.new(330,214)})
 local pickerCard=panel(pickerBody,"ShapeColorCard")
 local pickerTitle=text(pickerCard,"Title","Shape Color",27)
 pickerTitle.Size=UDim2.new(1,-10,0,27)
 local cancelColor=button(pickerCard,"Cancel","Cancel")
 cancelColor.Position=UDim2.new(1,-76,0,3)
 cancelColor.Size=UDim2.fromOffset(72,23)
 Skin.button(view,cancelColor,{size=12})
 local function colorPoint(position)
  local screen=game:GetService("GuiService"):GetInsetArea(Enum.ScreenInsets.None).Min
  return Math.guiPoint(Vector2.new(position.X,position.Y),screen)
 end
 local applyColor
 local picker=require(script.Parent.TankColorPicker).new(pickerCard,pickerBody,function(event, callback)
  view:on(event,callback)
 end,function() end,32,function(_,hex)
  colorShield.Visible=false
  local apply=applyColor or view.applyShapeColor
  applyColor=nil
  if apply then apply(hex:sub(2)) end
 end,colorPoint)
 local function closeColor()
  picker:close()
  applyColor=nil
  colorShield.Visible=false
 end
 view:on(cancelColor.Activated,closeColor)
 view:on(colorShield.InputBegan,function(input)
  if input.UserInputType~=Enum.UserInputType.MouseButton1 and input.UserInputType~=Enum.UserInputType.Touch then return end
  local point,origin,size=colorPoint(input.Position),pickerBody.AbsolutePosition,pickerBody.AbsoluteSize
  if point.X<origin.X or point.X>=origin.X+size.X or point.Y<origin.Y or point.Y>=origin.Y+size.Y then closeColor() end
 end)
 function view:openShapeColor(color,apply,title)
  applyColor=apply
  pickerTitle.Text=title or (if apply then "Asset Color" else "Shape Color")
  colorShield.Visible=true
  picker:close()
  picker:open("shape",color:ToHex())
 end
 function view:showShapeColor(color)
  swatch.BackgroundColor3=color
 end

	view.repeatPlacement.Parent = inspector
	local assetPreview = list(inspector)
	assetPreview.Name = "CatalogPreview"
	view.catalogPreview = assetPreview
	local previewBox = Skin.inset(assetPreview, "Preview")
	Skin.metal(previewBox, nil, 0.36)
	previewBox.Size = UDim2.new(1,-14,0,86)
	local assetDetails = text(assetPreview, "AssetDetails", "", 110)
	assetDetails.AutomaticSize = Enum.AutomaticSize.Y
	assetDetails.TextColor3 = cream
	local function clearPreview()
		for _, child in previewBox:GetChildren() do child:Destroy() end
		table.clear(view.thumbnails)
	end
 local placementPanel=Controls.column(assetPreview,Style.spacing.sm)
 placementPanel.Size=UDim2.new(1,-14,0,0)
 placementPanel.LayoutOrder=1
 local placementTouch=Input.TouchEnabled
 local placementItem,placementMode,placementFields
 function view:showPlacementSettings(item,properties,settings)
  if placementItem~=item or placementMode~=settings.mode then
   for _,child in placementPanel:GetChildren() do if child:IsA("GuiObject") then child:Destroy() end end
   placementItem,placementMode,placementFields=item,settings.mode,{}
   if not item or not item.available then return end
   Controls.text(placementPanel,"Placement · "..item.name,"Heading3")
   local function numberField(key,label,minimum,maximum)
    local function current() return (properties[key] or settings[key]) end
    local input=Controls.field(placementPanel,label,tostring(current()),placementTouch)
    placementFields[key]=input
    input:GetPropertyChangedSignal("Text"):Connect(function()
     local value=tonumber(input.Text)
     if value and value>=minimum and value<=maximum and view.onPlacementChanged then
      view.onPlacementChanged(key,value)
     end
    end)
    input.FocusLost:Connect(function()
     local value=tonumber(input.Text)
     if not value or value<minimum or value>maximum then
      input.Text=tostring(current())
      view:message(string.format("Use %g–%g for %s.",minimum,maximum,label:lower()),true)
     end
    end)
   end
   if settings.mode=="Auto-Snap Repeat" then
    numberField("yawOffset","Rotation offset (degrees)",-360,360)
    Controls.button(placementPanel,"Cancel Pending Placement","Secondary",function() view.onPlacementCancelled() end,{touch=placementTouch})
    return
   end
   if settings.mode=="Continuous Line" then
    numberField("tolerance","Snap tolerance (studs)",.1,50)
    Controls.button(placementPanel,"Cancel Pending Placement","Secondary",function() view.onPlacementCancelled() end,{touch=placementTouch})
   end
   if settings.mode=="Continuous Line" then numberField("spacing","Gap (studs)",0,100) end
   if not item.zone then
    local alignments={"Level","Upright","Slope"}
    Controls.dropdown(placementPanel,"Terrain alignment",alignments,table.find(alignments,settings.alignment),
     function(value) view.onPlacementChanged("alignment",value) end,placementTouch)
   end
   numberField("yaw",if settings.mode=="Continuous Line" then "Rotation offset (degrees)" else "Yaw (degrees)",-360,360)
   if not item.zone then
    numberField("pitch","Pitch (degrees)",-360,360)
    numberField("roll","Roll (degrees)",-360,360)
   end
   numberField("scale","Uniform scale",.001,1000)
   for axis,key in {"width","height","length"} do
    if Document.canResize(item,axis) then numberField(key,key:sub(1,1):upper()..key:sub(2).." factor",.001,1000) end
   end
   if Document.canTint(item) then
    Controls.button(placementPanel,"Placement Color","Secondary",function() view.onPlacementColor() end,{touch=placementTouch})
   end
   if Document.canSetTransparency(item) then
    local control
    local function caption() return if properties.transparent then "Transparency · On" else "Transparency · Off" end
    control=Controls.button(placementPanel,caption(),"Secondary",function()
     view.onPlacementChanged("transparent",not properties.transparent)
     control.Text=caption()
    end,{touch=placementTouch})
   end
  elseif placementFields and properties then
   for key,input in placementFields do
    if Input:GetFocusedTextBox()~=input then input.Text=tostring(properties[key] or settings[key]) end
   end
  end
 end

	function view:showCatalogAsset(item, assets)
		if self.previewedAsset ~= item then
			self.previewedAsset = item
			clearPreview()
			if item then self:thumbnail(previewBox, item, assets) end
		end
		local size = item and item.size
		local dimensions = if size then string.format("\n%.4g × %.4g × %.4g studs", size[1], size[2], size[3]) else ""
		local details = item and (item.loadError or item.collisionWarning)
		assetDetails.Text = if item then item.name.."\n"..item.model..dimensions..(if details then "\n"..details else "") else "Select an asset to preview it."
		self.assetSelect.Interactable = item ~= nil and item.available == true
		self.assetSelect.TextTransparency = if self.assetSelect.Interactable then 0 else 0.5
	end

	objectMenu = panel(menuShield, "ObjectContextMenu")
	objectMenu.Visible = false
	objectMenu.ZIndex = 3
	view.delete.Parent = objectMenu
	view.delete.Size = UDim2.new(1, 0, 0, 30)
	view.delete.Position = UDim2.fromOffset(0, 0)
	view:on(view.delete.Activated, function() objectMenu.Visible = false; closeDropdown() end)
	view.objectActions = button(inspector, "ObjectActions", "Object actions")
 view.restoreInheritance=button(objectMenu,"RestoreInheritance","Restore Global values",UDim2.new(1,0,0,30),UDim2.fromOffset(0,32))
 view.restoreInheritance.Visible=false
 view.gameObjectRules=button(objectMenu,"GameObjectRules","Gameplay rules",UDim2.new(1,0,0,30),UDim2.fromOffset(0,32))
 view.gameObjectRules.Visible=false
 view:on(view.gameObjectRules.Activated,closeDropdown)
 Skin.button(view,view.gameObjectRules)
 view:on(view.restoreInheritance.Activated,closeDropdown)
	view:on(view.objectActions.Activated, function()
		closeDropdown()
		local at = view.objectActions.AbsolutePosition - frame.AbsolutePosition
		local offset=32
  if view.restoreInheritance.Visible then offset+=32 end
  view.gameObjectRules.Position=UDim2.fromOffset(0,offset)
  area(objectMenu, at.X, at.Y + 26, view.objectActions.AbsoluteSize.X, offset+(if view.gameObjectRules.Visible then 31 else 0))
		objectMenu.Visible = true
		menuShield.Visible = true
	end)
	view:on(closeMenu.Activated, function() objectMenu.Visible = false end)
	local installedModal = view.isModal
	function view:isModal()
		return colorShield.Visible or (self.arenaDialog and self.arenaDialog.frame.Visible) or leaveShield.Visible or settingsShield.Visible or menuShield.Visible or installedModal(self)
	end
	function view:dismissPresentation()
		if self:closeZoneGuide() then return true end
		if colorShield.Visible then closeColor();return true end
		if self.arenaDialog and self.arenaDialog.frame.Visible then self.arenaDialog:hide();return true end
		if self.library and self.library.picker.Visible then self.library:hide();return true end
		if leaveShield.Visible then exitAction = nil; leaveShield.Visible = false; return true end
		if materialPicker.Visible then materialPicker.Visible = false; return true end
		if settingsShield.Visible then settingsShield.Visible = false; return true end
		if menuShield.Visible then objectMenu.Visible = false; closeDropdown(); return true end
		return false
	end
	function view:resetPresentation()
		Skin.release(authoringStyle)
		closeColor()
		self.previewedAsset = nil
		clearPreview()
		exitAction = nil
		leaveShield.Visible = false
		materialPicker.Visible = false
		settingsShield.Visible = false
		objectMenu.Visible = false
		closeDropdown()
	end

	view.tools.Assets = view.assets
	view.tools.Terrain = view.terrain
	view.tools.StartZones = view.placeStart
	view.tools.Audio = button(view.left, "Audio", "Audio")
	view.tools.Motion = button(view.left, "Motion", "Motion")
	view.tools.Physics = button(view.left, "Physics", "Physics")
	local rail = {
		{view.tools.Select, "select", "Select", "Select / Navigate"}, {view.tools.Assets, "assets", "Assets"},
		{view.tools.Move, "move", "Move"},
		{view.tools.Rotate, "rotate", "Rotate"}, {view.tools.Resize, "resize", "Resize"},
		{view.tools.Scale, "scale", "Scale"},
		{view.tools.Terrain, "terrain", "Terrain"}, {view.tools.Audio, "audio", "Audio"},
		{view.tools.Motion, "motion", "Motion"}, {view.tools.Physics, "physics", "Physics"},
		{view.tools.StartZones, "start", "Markers", "Gameplay Markers"},
	}
	local railHeading = Skin.header(view.left, "EDITOR TOOLS")
	local tooltip = text(view.left, "ToolTooltip", "", 20)
	tooltip.BackgroundTransparency = 0
	tooltip.BackgroundColor3 = dark
	tooltip.TextXAlignment = Enum.TextXAlignment.Center
	tooltip.ZIndex = 3
	tooltip.Visible = false
	local tooltipOwner
	local function bindTooltip(control, caption)
		view:on(control.MouseEnter, function()
			tooltipOwner = control
			tooltip.Text = caption
			tooltip.Visible = true
		end)
		view:on(control.MouseLeave, function()
			if tooltipOwner == control then tooltip.Visible = false end
		end)
	end
	for _, record in ipairs(rail) do
		local control = record[1]
		control.Parent = view.left
		control.Text = record[3]
		Skin.button(view, control, {icon = record[2], rivets = true})
		bindTooltip(control, record[4] or record[3])
	end
	for i, control in ipairs(terrainOperations) do
		bindTooltip(control, ({"No Change · paint without changing elevation", "Raise", "Lower", "Smooth", "Flatten", "Carve Ravine", "Tunnel"})[i])
	end
	local commands = panel(view.left, "CommonCommands")
	local deleteCommand = button(commands, "Delete", "Delete")
	Skin.metal(commands, nil, 0.45)
	local commandButtons = {view.undo, view.redo, view.duplicate, deleteCommand}
	for index, control in ipairs(commandButtons) do
		local captions = {"Undo", "Redo", "Duplicate", "Delete"}
		bindTooltip(control, captions[index])
		control.Parent = commands
		control.Text = captions[index]
		Skin.button(view, control, {icon = captions[index]:lower(), iconOnly = true})
	end
	view.deleteCommand = deleteCommand

	view.startPlacement.Text = "Place Next Start Zone"
	view.startDetails = text(inspector, "StartZoneDetails", "", 38)
	view.markerFields = {}
	view.configureSpecificTank=button(groups.Placement,"ConfigureSpecificTank","Configure tank")
	view.configureSpecificTank.LayoutOrder=150
	view.configureSpecificTank.Visible=false
	local properties = {}
	for _, definition in Markers.types do
		for key, field in definition.fields or {} do if field.kind~="tank" then properties[key] = field end end
	end
	local keys = {}
	for key in properties do table.insert(keys,key) end
	table.sort(keys)
	for i, key in keys do
		local label = text(groups.Placement, key .. "MarkerLabel", properties[key].label, 21)
		label.LayoutOrder = 100 + i * 2
		local field
		if key=="verticalMode" then
			field=Controls.button(groups.Placement,"Absolute","Secondary")
			field.Name=key.."MarkerField";field.AutomaticSize=Enum.AutomaticSize.None
			field.Size=UDim2.new(1,0,0,Style.metrics.control);field.LayoutOrder=101+i*2
		else
			field=make("TextBox", groups.Placement, {Name=key.."MarkerField", Size=UDim2.new(1,-8,0,26),
				Text="", ClearTextOnFocus=false, LayoutOrder=101+i*2, Font=Skin.font})
			Skin.field(view,field)
		end
		view.markerFields[key]={label=label,field=field}
	end


	view.objectiveFields = {}
	for index, entry in ipairs({{"id","Objective ID"},{"team","Objective team (optional)"},{"modeId","Objective game mode (optional)"},{"group","Objective group (optional)"}}) do
		local label = text(groups.Placement, entry[1].."ObjectiveLabel", entry[2], 21)
		label.LayoutOrder = 300 + index*2
		local field = make("TextBox", groups.Placement, {Name=entry[1].."ObjectiveField",Text="",ClearTextOnFocus=false,
			Size=UDim2.new(1,-8,0,26),LayoutOrder=301+index*2,Font=Skin.font})
		Skin.field(view,field)
		view.objectiveFields[entry[1]]={label=label,field=field}
	end
	view.saveObjective=button(groups.Placement,"SaveObjective","Save Asset Objective")
	view.removeObjective=button(groups.Placement,"RemoveObjective","Remove Asset Objective")
	view.saveObjective.LayoutOrder=310;view.removeObjective.LayoutOrder=311
	Skin.button(view,view.saveObjective);Skin.button(view,view.removeObjective)

	local shared = list(inspector)
	local gridHeading = text(shared, "GridIncrement", "Grid increment (studs)", 20)
	put(shared, {view.snap, gridHeading, view.grid, view.edgeSnap})
	local brushSettings = list(inspector)
	for index, key in ipairs({"radius", "strength", "falloff"}) do
		local row = panel(brushSettings, key .. "Row")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, -13, 0, 31)
		row.BackgroundTransparency = 1
		local label, field = view.brushLabels[key], view.brushFields[key]
		label.Parent, field.Parent = row, row
		label.Size = UDim2.new(0.63, -5, 1, 0)
		label.TextSize = 12
		field.AnchorPoint = Vector2.new(1, 0)
		field.Position = UDim2.fromScale(1, 0)
		field.Size = UDim2.new(0.37, 0, 0, 26)
	end
	view.grid.PlaceholderText = "Grid increment"
	view.grid.Size = UDim2.new(1,-8,0,28)
	view.frameWorld.Text = "Frame World  •  Home"
	view.pinA.Visible = true
	view.pinB.Visible = true

	view.snapReadout = text(groups.Placement, "SnapReadout", "", 42)
	view.snapReadout.LayoutOrder = 999

	for _, control in ipairs({view.snap, view.edgeSnap, view.repeatPlacement, view.assetSelect, view.recentAssets,
		view.fitButtons.Move, view.fitButtons.Stretch, view.fitButtons.Scale, view.traversability}) do
		Skin.button(view, control)
	end
	for _, axis in ipairs({"Pitch", "Yaw", "Roll"}) do
		Skin.button(view, view.rotationAxes[axis], {icon = "rotate", side = true})
	end
	for _, record in ipairs({{view.addSoundBlock, "audio"}, {view.addPaintAudio, "terrain"},
		{view.spinToggle, "rotate"}, {view.motionDraw, "motion"}, {view.startPlacement, "start"}}) do
		Skin.button(view, record[1], {icon = record[2], side = true})
	end
	for _, group in ipairs({quickGroups, subToolGroups}) do
		for _, buttons in pairs(group) do
			for _, control in ipairs(buttons) do Skin.button(view, control) end
		end
	end
	for _, control in ipairs(extraTerrain) do Skin.button(view, control) end
	for _, control in ipairs({sound.activation, sound.playback, sound.rollOff, sound.filter,
		sound.origin, view.regenerates, view.useWorldTraction, view.paintEntireWorld, view.worldPaint, view.worldPaintColor, view.eraseWorldPaint}) do
		Skin.button(view, control)
	end
	Skin.button(view, view.objectActions, {dropdown = true})
	Skin.button(view, view.restoreInheritance)
	for _, control in pairs(view.fields) do Skin.field(view, control) end
	for _, control in pairs(view.brushFields) do Skin.field(view, control) end
	for _, control in pairs(view.tunnelFields) do Skin.field(view, control) end
	for _, rows in ipairs({view.soundFields, view.spinFields, view.motionFields, view.waypointFields}) do
		for _, row in pairs(rows) do Skin.field(view, row.field) end
	end
	for _, control in ipairs({view.instanceName, view.grid, view.brushTraction, view.brushSpeed, view.assetTraction, view.regenerationDelay, view.cameraSensitivity}) do
		Skin.field(view, control)
	end
	for _, part in ipairs({shared, brushSettings, assetPreview, view.soundRelationships, view.brushPanel}) do
		part.BackgroundTransparency = 1
	end
	for _, group in pairs(groups) do group.BackgroundTransparency = 1 end
	local function layoutInspector(current, showShared, browsing, start)
		local w, h = inspectorWidth, inspectorHeight
		local terrain = current == "Terrain"
		if terrain then h = math.max(0, h - materialHeight) end
		local useTools = terrain or showShared or browsing
		toolsBack.Visible, toolsHeader.Visible = useTools, useTools
		local toolHeight = if not useTools then 0 elseif browsing then 60
			else math.min(if terrain then 138 else 154, math.floor(h * 0.56))
		local insetX, insetWidth = 3, math.max(0, w - 6)
		area(toolsBack, insetX, 2, insetWidth, toolHeight)
		area(toolsHeader, insetX, 2, insetWidth, headerHeight)
		area(shared, 4, 2 + headerHeight, w - 8, toolHeight - headerHeight)
		area(brushSettings, 4, 2 + headerHeight, w - 8, toolHeight - headerHeight)
		area(view.repeatPlacement, 8, 29, w - 16, 26)
		local y = if useTools then toolHeight + 7 else 2
		area(selectionBack, insetX, y, insetWidth, h - y - 3)
		area(selectionHeader, insetX, y, insetWidth, headerHeight)
		local content = y + headerHeight + 4
		area(view.selected, 9, content, w - 18, 34)
		area(view.objectActions, 9, content + 37, w - 18, 25)
		local nameHeight = if view.instanceName.Visible then 29 else 0
		area(view.instanceNameLabel, 9, content + 65, 51, 25)
		area(view.instanceName, 63, content + 65, w - 72, 25)
		area(view.startDetails, 9, content + 64 + nameHeight, w - 18, 39)
		local fieldsTop = content + nameHeight + (if start then 105 else 65)
		for _, group in pairs(groups) do area(group, 4, fieldsTop, w - 8, h - fieldsTop - 4) end
		area(view.soundRelationships, 4, fieldsTop, w - 8, h - fieldsTop - 4)
		area(view.brushPanel, 4, content, w - 8, h - content - 4)
		area(assetPreview, 4, content, w - 8, h - content - 4)
		local toolNames = {StartZones = "GAMEPLAY MARKERS"}
		local toolName = toolNames[toolMode] or toolMode:upper()
		toolsTitle.Text = if w < 170 then toolName .. " SETTINGS" else "TOOL SETTINGS - " .. toolName
		local contexts = {Placement = "OBJECT", Rotation = "ROTATION", Start = "GAMEPLAY MARKERS", Sound = "AUDIO", Terrain = "TERRAIN"}
		local propertyContext = contexts[current] or current:upper()
		selectionTitle.Text = if browsing then "ASSET PREVIEW" elseif w < 225 then propertyContext .. " PROPERTIES"
			else "SELECTION PROPERTIES - " .. propertyContext
	end

	function view:setControlSelected(control, selected)
		Skin.select(control, selected)
	end

	function view:setEditorMode(mode)
		toolMode = mode
		tooltip.Visible = false
		for name, button in pairs(self.tools) do Skin.select(button, name == mode) end
		self:applyContext()
	end
	function view:applyContext()
  local zone=Markers.isArenaZone(selection)
		local raceMarkerResize = toolMode == "Resize" and selection
			and (selection.kind == "RaceStart" or selection.kind == "RaceCheckpoint" or selection.kind == "RaceFinish")
		local current = if toolMode == "Terrain" then "Terrain"
			elseif (zone and (toolMode=="Resize" or toolMode=="Scale")) or raceMarkerResize or toolMode == "StartZones" or ((toolMode == "Move" or toolMode == "Select" or toolMode == "Rotate") and selection and (selection.slot or selection.kind)) then "Start"
			elseif toolMode == "Rotate" then "Rotation"
			elseif toolMode == "Audio" then "Sound"
			elseif toolMode == "Physics" or toolMode == "Motion" then toolMode else "Placement"
		materialBar.Visible = current == "Terrain"
		local browsing = toolMode == "Assets"
		self.palette.Visible = browsing
		self.shapeTools.Visible = browsing
		self.recentAssets.Visible = browsing
		self.assetSelect.Visible = browsing
		self.repeatPlacement.Visible = browsing
		assetPreview.Visible = browsing
		if not browsing and self.previewedAsset then
			self.previewedAsset = nil
			clearPreview()
		end
		catalogHeader.Visible = browsing
		local selected = selection ~= nil
		self.shapeTransparency.Visible=selected and selection.shape~=nil and current=="Placement" and not browsing
		local primitive=selected and (selection.shape~=nil or selection.type=="builtin.block" or selection.type=="builtin.crate")
		view.transformSpace.Parent=if toolMode=="Rotate" and not zone then groups.Rotation else groups.Placement
		view.transformSpace.Visible=(primitive or zone) and (toolMode=="Move" or toolMode=="Rotate")
		local start = current == "Start"
		local markerContact=start and selection and selection.kind=="ScoringZone"
		for _,control in contactControls do
			control.Parent=if markerContact then groups.Placement else groups.Physics
			control.LayoutOrder=contactOrders[control]+(if markerContact then 400 else 0)
		end
		local fitMode = if zone or raceMarkerResize then nil else ({Move="Move",Resize="Stretch",Scale="Scale"})[toolMode]
		local clipboard = not zone and not raceMarkerResize and (toolMode == "Resize" or toolMode == "Scale")
		for name, control in pairs(view.fitButtons) do control.Visible = name == fitMode end
		view.edgeSnap.Visible = fitMode ~= nil
		view.pinA.Visible, view.pinB.Visible, view.releasePin.Visible = fitMode ~= nil, fitMode ~= nil, fitMode ~= nil
		view.copyScale.Visible, view.pasteScale.Visible = clipboard, clipboard
		shared.Visible = (zone and (toolMode=="Move" or toolMode=="Rotate" or toolMode=="Resize" or toolMode=="Scale")) or (not start and (fitMode ~= nil or toolMode == "Rotate"))
		brushSettings.Visible = current == "Terrain"
		self.soundRelationships.Visible = current == "Sound" and not (selection and selection.sound)
		view.snapReadout.Visible = not start and fitMode ~= nil
		for name, group in pairs(groups) do
			local objectProperties = selected and name == current and (name ~= "Sound" or selection.sound ~= nil)
			local startProperties = start and name == "Placement" and selected
			group.Visible = not browsing and (objectProperties or startProperties)
		end
		for name, controls in pairs(contextPanels) do
			controls.Visible = name == current and not browsing and (selected or name ~= "Physics" and name ~= "Motion")
			if name == "Placement" and fitMode == nil then controls.Visible = false end
			sectionHeaders[controls].Visible = controls.Visible
		end
		self.startPlacement.Visible = contextPanels.Start.Visible and not raceMarkerResize
		if raceMarkerResize then contextPanels.Start.Visible=false;sectionHeaders[contextPanels.Start].Visible=false end
		if not self.startPlacement.Visible and (hoveredMarker or focusedMarker) then
			hoveredMarker, focusedMarker = nil, nil
			previewMarker()
		end
		for name, controls in pairs(subPanels) do
			controls.Visible = name == current and (selected or name ~= "Motion")
			sectionHeaders[controls].Visible = controls.Visible
		end
		for _, name in ipairs({"x", "y", "z", "sizeX", "sizeY", "sizeZ", "scaleX", "scaleY", "scaleZ", "scale", "yaw"}) do
			local isSize = name:match("^size") ~= nil
			local isFactor = name:match("^scale[XYZ]$") ~= nil
			local visible = if zone and start then
     (toolMode=="Scale" and (isFactor or name=="scale")) or (toolMode=="Resize" and isSize)
     or ((toolMode=="Move" or toolMode=="StartZones" or toolMode=="Select") and (name=="x" or name=="z"))
     or ((toolMode=="Rotate" or toolMode=="StartZones" or toolMode=="Select") and name=="yaw")
    elseif start then selected and (selection.slot~=nil or selection.kind~=nil) and (name == "x" or name == "z" or name == "yaw")
				elseif isFactor then toolMode=="Scale" and primitive elseif isSize then toolMode=="Resize" elseif name == "scale" then toolMode == "Scale"
				elseif name == "yaw" then false else toolMode ~= "Resize" and toolMode ~= "Scale"
			if name == "yaw" then
				local parent = if start then groups.Placement else groups.Rotation
				view.fieldLabels.yaw.Parent, view.fields.yaw.Parent = parent, parent
				if not start then visible = true end
			end
			view.fields[name].Visible, view.fieldLabels[name].Visible = visible, visible
		end

		local objective = toolMode=="StartZones" and selected and selection.asset~=nil and selection.sound==nil
		for _,record in self.objectiveFields do
			record.field.Visible=objective==true;record.label.Visible=objective==true
		end
		self.saveObjective.Visible=objective==true
		self.removeObjective.Visible=objective==true and self.assetObjective~=nil
		for key, record in self.markerFields do
			local definition = selection and Markers.types[selection.kind]
			local visible = start and definition and definition.fields and definition.fields[key] ~= nil
				and (selection.kind~="RaceStart" or key~="capacity")
    and (not raceMarkerResize or key=="width" or key=="depth" or key=="height")
    and (not zone or (toolMode~="Resize" and toolMode~="Scale"
     and (toolMode~="Rotate" or key=="pitch" or key=="roll")
     and (toolMode~="Move" or key=="elevation" or key=="bottomOffset" or key=="verticalMode")))
    and not (key=="elevation" and Markers.terrainRelative(selection))
			record.field.Visible = visible==true
			record.label.Visible = visible==true
			if visible then record.label.Text=if key=="bottomOffset" and Markers.terrainRelative(selection) then "Bottom offset from terrain" else definition.fields[key].label end
		end
		self.brushPanel.Visible = current == "Terrain"
		self.configureSpecificTank.Visible=start and selection~=nil and selection.kind=="SpecificTankStart"
		self.startDetails.Visible = start
		self.selected.Visible = not browsing and current ~= "Terrain" and (selected or not start)
		self.objectActions.Visible = not browsing and selected and current ~= "Terrain"
		local nameable = self.objectActions.Visible and (selection.asset ~= nil or selection.kind ~= nil)
		self.instanceNameLabel.Visible, self.instanceName.Visible = nameable, nameable
		for _, control in ipairs({self.duplicate, self.deleteCommand}) do
			control.Interactable = selected
			Skin.refresh(control)
		end
		layoutInspector(current, shared.Visible, browsing, start)
		for _, record in ipairs({view.edgeSnap,view.fitButtons.Move,view.fitButtons.Stretch,view.fitButtons.Scale,
			view.pinA,view.pinB,view.releasePin,view.copyScale,view.pasteScale}) do
			record.Interactable = selected
			Skin.refresh(record)
		end
	end
	function view:presentSelection(entry)
		selection = entry
		self:applyContext()
	end
	function view:setHistory(undo, redo)
		for index, control in ipairs({self.undo, self.redo}) do
			local allowed = if index == 1 then undo > 0 else redo > 0
			control.Interactable = allowed
			Skin.refresh(control)
		end
	end
	function view:setStartCount(count)
		local caption = string.format("Numbered starts (%d/5)", count)
		self.placeStart.Text = "Markers"
		self.startDetails.Text = caption .. "\nPlace on clear ground, 40 studs apart."
	end
	function view:showInspector()
		inspectorOverride = true
		self:layout()
	end
	view:on(view.inspect.Activated, function() inspectorOverride = not inspecting; view:layout() end)

	function view:layout()
		local size = frame.AbsoluteSize
		local w, h = size.X, size.Y
		local compact = w < 720
		inspecting = if inspectorOverride == nil then w >= 360 else inspectorOverride
		self.inspect.Text = if inspecting then "Hide Inspector" else "Show Inspector"
		local left = if compact and not markerList.Visible then math.clamp(w * 0.29, 96, 138) else 164
		local right = if inspecting then math.min(if compact then 155 else 248, w * (if compact then 0.34 else 0.26)) else 0
		local top, status = 38, 39

		local center = math.max(0, w - left - right)
		area(toolbar, 0, 0, w, top)
		local offset = 5
		local menuWidth = math.clamp(math.floor((w - 10) / #menuNames)-6, 26, if compact then 81 else 96)
		for _, name in ipairs(menuNames) do
			local control = menuButtons[name]
			local x = if name == "Test" then w - menuWidth - 5 else offset
			area(control, x, 4, menuWidth, 29)
			if dropdowns[name] then
				local count = dropdownCounts[name]
				local dropWidth = math.min(223, w)
				area(dropdowns[name], math.clamp(x, 0, math.max(0, w - dropWidth)), top, dropWidth, math.min(count * 33, h - top))
			end
			if name == "View" then
				local width = math.min(290, w)
				area(zones, math.clamp(x, 0, math.max(0, w - width)), top, width, math.min(dropdownCounts.Zones * 33, h - top))
			end
			offset += menuWidth + 6
		end
		area(self.left, 0, top, left, h - top - status)
		local available = math.max(0, h - top - status)
		local railTop = 18
		area(railHeading, 3, 2, left - 6, 15)
		local row = math.min(48, math.floor(available * 0.43 / 4))
		local column = left / 3
		for index, record in ipairs(rail) do
			local position = index - 1
			area(record[1], 3 + position % 3 * column, railTop + math.floor(position / 3) * row + 2, column - 6, row - 4)
		end
		local stripTop = railTop + row * 4
		area(commands, 0, stripTop, left, 28)
		area(tooltip, 2, stripTop + 28, left - 4, 21)
		for index, control in ipairs(commandButtons) do
			local width = left / #commandButtons
			area(control, (index - 1) * width + 2, 2, width - 4, 23)
		end
		local contextualTop = stripTop + 31
		local contextualHeight = math.max(0, available - contextualTop)
		local subWidth = math.max(0, left - 15)
		local terrainColumns = if compact then 2 else 3
		local terrainRows = math.ceil(#terrainOperations / terrainColumns)
		local terrainCellHeight = 40
		local terrainContentHeight = terrainRows * (terrainCellHeight + 4)
		local terrainHeight = math.min(terrainContentHeight, math.max(34, contextualHeight - materialHeight - 18))
		for name, controls in pairs(subPanels) do
			local hasOperations = contextPanels[name] ~= nil
			local availableHeight = if hasOperations then math.floor(contextualHeight * 0.38)
				else math.max(0, contextualHeight - 18)
			local contentHeight = #subToolGroups[name] * 31
			local subHeight = math.min(contentHeight, availableHeight)
			subGrids[name].CellSize = UDim2.fromOffset(subWidth, 27)
			controls.ScrollingDirection = Enum.ScrollingDirection.Y
			controls.ScrollingEnabled = contentHeight > subHeight
			area(sectionHeaders[controls], 3, contextualTop, left - 6, 18)
			area(controls, 0, contextualTop + 18, left, subHeight)
		end
		for name, controls in pairs(contextPanels) do
			local reserved = if subPanels[name] then subPanels[name].Size.Y.Offset + 19 else 0
			local sectionTop = contextualTop + reserved
			area(sectionHeaders[controls], 3, sectionTop, left - 6, 18)
			if name == "Start" then
				local buttonHeight = 36
				area(self.startPlacement, 5, sectionTop + 20, left - 10, buttonHeight)
				local listTop = sectionTop + 24 + buttonHeight
				area(controls, 0, listTop, left, available - listTop)
			elseif name == "Terrain" then
				actionGrids[name].CellSize = UDim2.fromOffset(math.floor((subWidth - (terrainColumns - 1) * 4) / terrainColumns), terrainCellHeight)
				controls.ScrollingDirection = Enum.ScrollingDirection.Y
				controls.ScrollingEnabled = terrainContentHeight > terrainHeight
				area(controls, 0, sectionTop + 18, left, terrainHeight)
				local tailTop = sectionTop + 19 + terrainHeight
				area(tunnelHeader, 3, tailTop, left - 6, 18)
				area(tunnelPanel, 0, tailTop + 18, left, available - tailTop - 18 - materialHeight)
			else
				actionGrids[name].CellSize = UDim2.fromOffset(subWidth, 27)
				area(controls, 0, sectionTop + 18, left, available - sectionTop - 18)
			end
		end
		area(chrome, left, top, center, available)
		area(self.viewport, left + 3, top + 3, center - 6, available - 6)
		inspector.Visible = inspecting
		area(inspector, w - right, top, right, available)
		inspectorWidth, inspectorHeight = right, available
		self.brushPanel.Parent = inspector
		area(materialBar, 0, h - status - materialHeight, w, materialHeight)
		local materialWidth = math.min(102, math.floor((w - 12) / #materialChoices))
		local materialStart = math.floor((w - materialWidth * #materialChoices) / 2)
		for index, control in ipairs(materialChoices) do
			area(control, materialStart + (index - 1) * materialWidth + 2, 4, materialWidth - 4, materialHeight - 8)
		end
		area(footer, 0, h - status, w, status)
		local footerInset = if compact then 30 else 51
		footerHazard.Size = UDim2.fromOffset(footerInset - 11, 32)
		local footerWidth = w - footerInset - 13
		local separateWells = w >= 1000
		local messageWidth = if separateWells then math.floor(footerWidth * 0.54) else footerWidth
		local messageHeight = if separateWells then status - 8 else 19
		local contextX = if separateWells then footerInset + messageWidth + 5 else footerInset
		local contextY = if separateWells then 4 else 23
		local contextWidth = if separateWells then footerWidth - messageWidth - 5 else footerWidth
		local contextHeight = if separateWells then status - 8 else 13
		area(statusWell, footerInset, 4, messageWidth, messageHeight)
		area(hintWell, contextX, contextY, contextWidth, contextHeight)
		self.status.TextSize = 12
		area(statusFlow, 0, 1, messageWidth, messageHeight - 2)
		area(self.saveStatus,contextWidth*.55,if separateWells then 6 else 0,contextWidth*.45-4,13)
		area(hintFlow,0,0,contextWidth*.55,contextHeight)
		area(self.gameReadiness,0,0,contextWidth*.28,contextHeight)
		area(self.gameRules,contextWidth*.28,0,contextWidth*.26,contextHeight)
		area(self.status, 6, if separateWells then 6 else 0, messageWidth - 16, 16)
		area(self.hint, 6, if separateWells then 6 else 0, contextWidth - 16, 13)
		self.hint.TextSize = if separateWells then 11 else 10
		area(catalogHeader, 3, contextualTop, left - 6, 18)
		area(self.recentAssets, 3, contextualTop + 21, left - 6, 24)
		area(self.shapeTools, 3, contextualTop + 47, left - 6, 50)
		area(self.palette, 0, contextualTop + 99, left, math.max(0,available - contextualTop - 128))
		area(self.assetSelect, 3, available - 28, left - 6, 25)
		self.import.Position = UDim2.new(0.50, 3, 0, 86)
		self.import.Size = UDim2.new(0.5, -19, 0, 30)
		self.generate.Size = UDim2.new(0.5, -19, 0, 30)
		self.import.TextSize, self.generate.TextSize = if compact then 11 else 13, if compact then 11 else 13
		self:applyContext()
	end
	view:on(frame:GetPropertyChangedSignal("AbsoluteSize"), function() view:layout() end)
	view:layout()
end

return Presentation
