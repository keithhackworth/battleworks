local Style=require("InteractionStyle")
local Theme=require("Theme")
local Controls=require("Controls")
local Windows=require("Windows")

local original=Instance.new
local instances={}
function Instance.new(class)
 local instance=original(class)
 if class=="TextButton" then
  instance.MouseButton1Down=signal()
  instance.MouseButton1Up=signal()
 end
 table.insert(instances,instance)
 return instance
end
local function last(class,name)
 for i=#instances,1,-1 do
  local item=instances[i]
  if item.ClassName==class and (not name or item.Name==name) then return item end
 end
 error("Missing "..class)
end
local selectedChanged=signal()
function GuiService:GetPropertyChangedSignal() return selectedChanged end
local binding
local contextActions={
 BindActionAtPriority=function(_,_,callback) binding=callback end,
 UnbindAction=function() binding=nil end,
}
local service=game.GetService
function game:GetService(name)
 if name=="ContextActionService" then return contextActions end
 return service(self,name)
end

local root=Instance.new("Frame")
Style.setTheme(root,"Military")
local group=Controls.create(root,"Frame")
assert(Style.palette(group)==Theme.palettes.Military)
local activated=0
local action,enable=Controls.button(group,"Apply","Primary",function() activated+=1 end,{touch=true})
local edge=last("UIStroke")
assert(action.FontFace.Family=="Montserrat" and action.TextSize==14 and action.Size.Y.Offset==48)
assert(action.BackgroundColor3==Theme.palettes.Military.PrimaryAction)
action.SelectionGained:Fire()
assert(edge.Thickness==2 and edge.Color==Theme.palettes.Military.Focus)
enable(false)
action.Activated:Fire()
assert(activated==0 and not action.Active and not action.Selectable and not action.Interactable)
assert(action.BackgroundColor3==Theme.palettes.Military.DisabledSurface)
enable(true)
action.Activated:Fire()
assert(activated==1)
assert(Controls.text(group,"25%","Telemetry").FontFace.Family=="RobotoMono")

local selected
Controls.tabs(group,{"Programs","Bus"},"Programs",function(name) selected=name end,true)
last("TextButton","Bus").Activated:Fire()
assert(selected=="Bus")
assert(last("TextButton","Programs").BackgroundColor3==Theme.palettes.Military.Card)
assert(last("TextButton","Bus").BackgroundColor3==Theme.palettes.Military.Selection)

assert(Controls.columnCount(900,145,8,6)==5)
assert(Controls.columnCount(305,145,8,6)==2)
assert(Controls.columnCount(120,145,8,6)==1)
local compact=Controls.button(group,"Compact","Secondary",nil,{size="Compact"})
local standard=Controls.button(group,"Standard","Secondary")
local large=Controls.button(group,"Large","Secondary",nil,{size="Large"})
assert(compact.Size.Y.Offset==28 and standard.Size.Y.Offset==36 and large.Size.Y.Offset==48)
assert(compact.AutomaticSize==Enum.AutomaticSize.X and standard.AutomaticSize==Enum.AutomaticSize.X)
assert(Style.spacing.xxs==2 and Style.spacing.xl==24)
local expected={[compact]={28,8},[standard]={36,12},[large]={48,12},[action]={48,12}}
for control,dimensions in expected do
 local constraint,padding
 for _,item in instances do
  if item.Parent==control and item.ClassName=="UISizeConstraint" then constraint=item end
  if item.Parent==control and item.ClassName=="UIPadding" then padding=item end
 end
 assert(constraint.MinSize.Y==dimensions[1] and constraint.MaxSize.Y==dimensions[1])
 assert(padding.PaddingLeft.Offset==dimensions[2] and padding.PaddingRight.Offset==dimensions[2])
 assert(padding.PaddingTop.Offset==0 and padding.PaddingBottom.Offset==0)
end
local toolbar=Controls.toolbar(group)
assert(Controls.toolbarButton(toolbar,"Apply","Primary").Size.Y.Offset==28)

local workspace=Windows.open(root,{kind="Workspace",title="Configure Tank",tabs=true,toolbar=true})
assert(workspace.tabs and workspace.toolbar and not workspace.footer)
local closed=0
GuiService.SelectedObject=action
local modal=Windows.open(root,{kind="Modal",title="Unsaved changes",compact=true,touch=true,
 closed=function() closed+=1 end,
 actions={{label="Cancel",variant="Secondary",run=function(window) window:close() end}}})
assert(modal.footer and modal.frame.SelectionGroup and GuiService.SelectedObject~=action)
assert(binding)
binding(nil,Enum.UserInputState.Begin)
assert(modal.root.destroyed and not binding and closed==1 and GuiService.SelectedObject==action)
modal:close()
assert(closed==1)
workspace:close()
print("UI design foundation passed: inherited palette, fonts, touch size, disabled activation, persistent tabs and modal focus restoration")


local adapter=Instance.new("TextButton")
Style.paintAction(adapter,"Selection",Theme.palettes.Engineering)
local idle=adapter.BackgroundColor3
adapter.GuiState=Enum.GuiState.Hover
adapter:GetPropertyChangedSignal("GuiState"):Fire()
assert(adapter.BackgroundColor3~=idle,"hover derives from the current native state")
adapter.GuiState=Enum.GuiState.Idle
adapter:GetPropertyChangedSignal("GuiState"):Fire()
assert(adapter.BackgroundColor3==idle,"returning to idle restores selection without a MouseLeave event")
local sentinel=Color3.fromRGB(1,2,3)
adapter.BackgroundColor3=sentinel
Style.paintAction(adapter,"Selection",Theme.palettes.Engineering)
assert(adapter.BackgroundColor3==sentinel,"unchanged style requests do not repaint")


local exact=Color3.fromRGB(18,52,86)
local swatch,mark=Style.swatch(group,"123456",exact)
local border=last("UIStroke")
for _,state in {Enum.GuiState.Hover,Enum.GuiState.Press,Enum.GuiState.Idle} do
 swatch.GuiState=state
 swatch:GetPropertyChangedSignal("GuiState"):Fire()
 assert(swatch.BackgroundColor3==exact,"interaction never tints the swatch fill")
end
mark(true)
assert(border.Thickness==Style.metrics.focusBorder and swatch.BackgroundColor3==exact)
mark(false)
assert(border.Thickness==Style.metrics.border)
