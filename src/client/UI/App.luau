local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIAssets = require(Shared:WaitForChild("UIAssets"))
local Router = require(script.Parent.Router)
local Routes = require(script.Parent.Routes)
local Responsive = require(script.Parent.Responsive)
local Theme = require(script.Parent.Theme)
local Style = require(script.Parent.InteractionStyle)
local Controls = require(script.Parent.Components.Controls)
local Windows = require(script.Parent.Components.Windows)
local Grounds = require(script.Parent.TrainingGrounds)
local Standard = require(script.Parent.Layouts.Standard)

local App = {}
App.__index = App

function App.new(parent, options)
	options = options or {}
	local theme = options.theme or Theme
	local assets = options.assets or UIAssets
	local routes = options.routes or Routes
	local layouts = options.layouts or { standard = Standard }
	local pages = options.pages or script.Parent.Parent.Pages

	local gui = Instance.new("ScreenGui")
	gui.Name = "BattleWorksUI"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = options.displayOrder or 20
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local root = Instance.new("Frame")
	root.Name = "Shell"
	root.BackgroundColor3 = theme.background
	root.BorderSizePixel = 0
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = gui
	gui.Parent = parent
	parent:SetAttribute("BattleWorksRoutedShellOpen",true)

	local resized = Instance.new("BindableEvent")
	local responsive = { current = Responsive.measure(root.AbsoluteSize, theme), changed = resized.Event }
	local instances = {}
	local visibleLayout
	local router
	local editorView = false
	local activePage,activeContext,presentation,wasPlaying
	local navigationPrompt
	local editorMenuExpanded = false
	local function updateVisibility()
		local playing = parent:GetAttribute("BattleWorksGameplayActive") == true
		local routedCase=activePage~=nil and not editorView
		gui.Enabled=not (editorView and playing)
		parent:SetAttribute("BattleWorksCaseActive",routedCase and playing)
		if routedCase and visibleLayout then
			local suppress=playing
			if activeContext then activeContext.content.Visible=not suppress end
			root.BackgroundTransparency=if suppress then 1 else 0
			if visibleLayout.setNavigationLocked then
				visibleLayout:setNavigationLocked(navigationPrompt~=nil or activeContext.content:GetAttribute("BattleWorksRouteModal")==true
					or parent:GetAttribute("BattleWorksConfigurationOpen")==true)
			end
			if playing~=wasPlaying and visibleLayout.setNavigationPresentation then
				local changed=visibleLayout:setNavigationPresentation(
					if playing then "Retracted" else activePage.navigation or "Expanded",
					if playing then "gameplay" elseif activePage.immersive then "workspace" else "page")
				if changed then wasPlaying=playing end
			end
		end
		if editorView and options.onEditorMenu then options.onEditorMenu(editorMenuExpanded and not playing) end
	end
	local gameplayChanged = parent:GetAttributeChangedSignal("BattleWorksGameplayActive"):Connect(updateVisibility)

	local configurationChanged=parent:GetAttributeChangedSignal("BattleWorksConfigurationOpen"):Connect(updateVisibility)
	local function getLayout(name,page)
		local key=if page.editor then name.."/editor" else name
		if instances[key] then return instances[key] end
		local factory = assert(layouts[name], "Unknown layout: " .. tostring(name))
		local layout = factory.new(root, {
			assets = assets,
			theme = theme,
			items = routes.items,
			persistentNavigation=not page.editor,
			onPresentation=function(state)
				presentation=state
				if parent:GetAttribute("BattleWorksGameplayActive")==true and options.onGameplayView then
					options.onGameplayView(presentation=="Retracted")
				end
			end,
			onClose = options.onClose,
			onGameplayView = options.onGameplayView,
			onEditorMenu = function(expanded)
				editorMenuExpanded = expanded
				updateVisibility()
			end,
			onSelect = function(item)
				local function navigate()
					local ok, err = router:navigate(item.route)
					if not ok then warn("[BattleWorks UI]", err) end
					return ok
				end
				if editorView and item.route ~= router:current() then
					require(script.Parent.WorldEditorAccess).confirmExit(function()
						if navigate() and item.onSelect then item.onSelect(item) end
					end)
					return false
				end
				if item.route==router:current() and parent:GetAttribute("BattleWorksGameplayActive")~=true then return false end
				if activeContext and activeContext.confirmNavigation then
					activeContext.confirmNavigation(navigate)
					return false
				end
				if parent:GetAttribute("BattleWorksGameplayActive")==true and not editorView then
					if navigationPrompt then return false end
					navigationPrompt=Windows.open(root,{kind="Modal",title="Leave activity?",touch=game:GetService("UserInputService").TouchEnabled,
						closed=function() navigationPrompt=nil;updateVisibility() end,
						actions={
							{label="Stay",variant="Secondary",run=function(window)window:close()end},
							{label="Leave",variant="Primary",run=function(window)
								window:close()
								if item.route=="battle" then
									Grounds.leave()
									navigate()
								elseif navigate() and parent:GetAttribute("BattleWorksGameplayActive")==true then
									Grounds.leave()
								end
							end},
						}})
					Controls.text(navigationPrompt.content,"Return to the selected destination and leave the current activity.")
					updateVisibility()
					return false
				end
				return navigate()
			end,
		})
		layout:resize(responsive.current)
		instances[key] = layout
		return layout
	end

	local function showLayout(layout, page, context)
		if visibleLayout and visibleLayout ~= layout then
			if visibleLayout.setPlayground then visibleLayout:setPlayground(false, false) end
			visibleLayout.root.Visible = false
		end
		visibleLayout = layout
		activePage,activeContext=page,context
		context.scope:add(context.content:GetAttributeChangedSignal("BattleWorksRouteModal"):Connect(updateVisibility))
		local preferred
		context.setNavigationPreference=function(nextState)
			if activeContext~=context or preferred==nextState then return end
			preferred=nextState
			if layout.setNavigationPresentation then layout:setNavigationPresentation(nextState,"workspace") end
		end
		wasPlaying=nil
		Style.setTheme(root,page.uiTheme or "Military")
		editorView = page.editor == true
		root.BackgroundTransparency = if page.playground and not editorView then 1 else 0
		if editorView then
			if layout.setWorkspace then layout:setWorkspace(false) end
			if layout.setPlayground then layout:setPlayground(page.playground==true,true) end
		elseif options.onGameplayView and parent:GetAttribute("BattleWorksGameplayActive")~=true then
			options.onGameplayView(false)
		end
		updateVisibility()
		layout.root.Visible = true
	end

	router = Router.new(pages, { assets = assets, theme = theme, layout = responsive }, getLayout, showLayout, routes.items)
	local watcher = Responsive.observe(root, theme, function(state)
		responsive.current = state
		for _, layout in pairs(instances) do layout:resize(state) end
		resized:Fire(state)
	end)

	local app = setmetatable({
		gui = gui,
		router = router,
		layouts = instances,
		watcher = watcher,
		gameplayChanged = gameplayChanged,
		configurationChanged=configurationChanged,
		parent=parent,
		resized = resized,
	}, App)

	local ok, err = router:navigate(routes.initialRoute)
	if not ok then
		app:destroy()
		error(err, 2)
	end
	return app
end

function App:destroy()
	if self.destroyed then return end
	self.destroyed = true
	self.gameplayChanged:Disconnect()
	self.configurationChanged:Disconnect()
	self.parent:SetAttribute("BattleWorksCaseActive",nil)
	self.parent:SetAttribute("BattleWorksRoutedShellOpen",nil)
	self.watcher()
	self.router:destroy()
	for _, layout in pairs(self.layouts) do layout:destroy() end
	self.resized:Destroy()
	self.gui:Destroy()
end

return App
