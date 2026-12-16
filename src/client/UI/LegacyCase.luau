-- Adapter for modes whose activity lifecycle still uses ScreenManager.
local Standard=require(script.Parent.Layouts.Standard)
local Assets=require(game.ReplicatedStorage.Shared.UIAssets)
local Responsive=require(script.Parent.Responsive)
local Theme=require(script.Parent.Theme)
local Style=require(script.Parent.InteractionStyle)
local Controls=require(script.Parent.Components.Controls)
local Windows=require(script.Parent.Components.Windows)
local Input=game:GetService("UserInputService")
local LegacyCase={}

function LegacyCase.new(playerGui,content,shell,homeScreen)
 local player=game:GetService("Players").LocalPlayer
 local gui=Controls.create(playerGui,"ScreenGui",{
  Name="BattleWorksLegacyCase",ResetOnSpawn=false,DisplayOrder=shell.gui.DisplayOrder+1,
  ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets,ZIndexBehavior=Enum.ZIndexBehavior.Sibling,
 })
 Style.setTheme(gui,"Military")
 local items={{id=homeScreen,text=if homeScreen=="InnovationLab" then "Tech Catalog" else "Home"}}
 if homeScreen~="InnovationLab" then
  for _,entry in {{"Lobby","Battle Lobby"},{"Garage","Garage"},{"BattleHistory","Battle History"},
   {"Store","Store"},{"Preferences","Settings"},{"Manuals","Manuals"},{"WorldEditor","World Editor"}} do
   table.insert(items,{id=entry[1],text=entry[2]})
  end
 end
 local layout,dialog,screen
 local controller={}
 local function switch(target)
  if target==homeScreen then shell.home() else shell.manager:show(target) end
 end
 local function modal(title,message,actions)
  if dialog then return end
  layout:setNavigationLocked(true)
  dialog=Windows.open(gui,{kind="Modal",title=title,touch=Input.TouchEnabled,actions=actions,
   closed=function() dialog=nil;layout:setNavigationLocked(playerGui:GetAttribute("BattleWorksConfigurationOpen")==true) end})
  return Controls.text(dialog.content,message,"Body")
 end
 local function select(item)
  if item.id==screen then return false end
  if screen=="WorldEditor" then
   shell.manager:get("WorldEditor"):confirmLeave(function()switch(item.id)end)
  elseif screen=="Battle" then
   modal("Leave activity?","Leave this activity and return to the selected destination.",{
    {label="Stay",variant="Secondary",run=function(window)window:close()end},
    {label="Leave",variant="Primary",run=function(window)
     window:close()
     local testing=shell.playtest~=nil
     shell.exitBattle()
     if not testing and item.id~=homeScreen then switch(item.id) end
    end},
   })
  elseif screen=="Garage" and shell.manager:get("Garage"):hasPendingConfiguration() then
   local message
   message=modal("Unsaved changes","Apply the tank configuration before leaving?",{
    {label="Stay",variant="Secondary",run=function(window)window:close()end},
    {label="Apply & Leave",variant="Primary",run=function(window)
     local saved=shell.manager:get("Garage"):applyPendingConfiguration()
     if dialog~=window or screen~="Garage" then return end
     if saved then window:close();switch(item.id)
     elseif message then message.Text="The configuration could not be saved. Stay in the Garage to review it." end
    end},
   })
  elseif screen=="Lobby" and shell.session.mode=="Joining" then
   return false
  else
   switch(item.id)
  end
  return false
 end
 layout=Standard.new(gui,{persistentNavigation=true,theme=Theme,assets=Assets,items=items,
  onSelect=select,onPresentation=function(state)
   player:SetAttribute("BattleWorksLegacyNavigationOpen",gui.Enabled and screen=="Battle" and state=="Expanded" or nil)
  end})
 layout.root.Visible=true
 content.Parent=layout.content
 local function resize()
  layout:resize(Responsive.measure(layout.root.AbsoluteSize,Theme))
 end
 local resized=layout.root:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
 local function visibility()
  local inRoutedShell=playerGui:GetAttribute("BattleWorksRoutedShellOpen")==true
  gui.Enabled=screen~=nil and not inRoutedShell
  if not gui.Enabled then player:SetAttribute("BattleWorksLegacyNavigationOpen",nil) end
  playerGui:SetAttribute("BattleWorksLegacyCaseActive",gui.Enabled and screen=="Battle" or nil)
  layout:setNavigationLocked(dialog~=nil or playerGui:GetAttribute("BattleWorksConfigurationOpen")==true)
 end
 local routed=playerGui:GetAttributeChangedSignal("BattleWorksRoutedShellOpen"):Connect(visibility)
 local configuration=playerGui:GetAttributeChangedSignal("BattleWorksConfigurationOpen"):Connect(visibility)
 function controller:show(name)
  if dialog then dialog:close() end
  screen=name
  visibility()
  if not name then return end
  layout:setPlayground(false,name=="WorldEditor")
  local focused=name=="Battle" or name=="WorldEditor" or name=="Garage"
  layout:setNavigationPresentation(if focused then "Retracted" else "Expanded",
   if name=="Battle" then "gameplay" else "workspace")
  layout:setSelected(name)
  resize()
 end
 function controller:ownsSelection(selected)
  return gui.Enabled and (dialog~=nil or (selected and selected:IsDescendantOf(layout.root)))
 end
 function controller:destroy()
  self:show(nil)
  resized:Disconnect();routed:Disconnect();configuration:Disconnect()
  layout:destroy();gui:Destroy()
 end
 resize()
 return controller
end

return LegacyCase
