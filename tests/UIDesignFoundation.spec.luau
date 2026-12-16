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
 elseif class=="TextBox" then
  instance.Focused=signal()
  instance.FocusLost=signal()
  instance.SelectionGained=signal()
  instance.SelectionLost=signal()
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

do
 local Landing=require("ArenaLanding")
 local codeSubmitted,gameSelected,reviewRequested,queuedFormat,queuedType
 local started=false
 local interior=require("Footlocker").interior(root)
 assert(interior.Position.X.Scale>0 and interior.Position.X.Scale+interior.Size.X.Scale<1)
 assert(interior.Position.Y.Scale>0 and interior.Position.Y.Scale+interior.Size.Y.Scale<1)
 local view=Landing.mount(interior,{
  browse=function(format)queuedFormat=format end,
  public=function(format,gameTypeId)queuedFormat,queuedType=format,gameTypeId end,catalog=function()end,back=function()end,saved=function()end,reconnect=function()end,
  reviewRace=function() reviewRequested=true end,
  start=function()started=true end,
  join=function(code) codeSubmitted=code end,
  create=function(game) gameSelected=game.id end,
 })
 view.home({invited={}})
 local format=last("TextButton","2v2")
 assert(format.Size.Y.Scale==1 and format.Parent.Size.Y.Offset==48)
 format.Activated:Fire()
 assert(format.BackgroundColor3==Theme.palettes.Military.Selection)
 local find=last("TextButton","Find a Match")
 assert(find.Parent==format.Parent.Parent and find.Size.X.Scale==1 and find.Active)
 find.Activated:Fire()
 assert(queuedFormat=="two_vs_two")
 local individual=last("TextButton","No Teams")
 individual.Activated:Fire()
 find.Activated:Fire()
 assert(queuedFormat=="no_teams" and individual.BackgroundColor3==Theme.palettes.Military.Selection,
  "Find a Match carries the selected No Teams playlist")
 local public=last("Frame","PublicMatchmakingCard")
 local private=last("Frame","PrivateMatchesCard")
 assert(public.Parent.Parent==private.Parent.Parent)
 assert(last("Frame","IncomingInvitations").Parent==private)
 local columns=public.Parent.Parent
 local arrangement
 for _,item in instances do
  if item.ClassName=="UIListLayout" and item.Parent==columns then arrangement=item;break end
 end
 columns.AbsoluteSize=Vector2.new(760,450)
 columns:GetPropertyChangedSignal("AbsoluteSize"):Fire()
 assert(arrangement.FillDirection==Enum.FillDirection.Horizontal)
 columns.AbsoluteSize=Vector2.new(330,450)
 columns:GetPropertyChangedSignal("AbsoluteSize"):Fire()
 assert(arrangement.FillDirection==Enum.FillDirection.Vertical)
 local field=last("TextBox","Invitation code")
 local join=last("TextButton","Join with Code")
 assert(field.Parent.Parent==join.Parent and join.Position.X.Scale==1)
 join.Activated:Fire()
 assert(codeSubmitted==nil)
 field.Text=" abc "
 field:GetPropertyChangedSignal("Text"):Fire()
 view.home({invited={{host="Alice",code="other"}}})
 assert(last("TextBox","Invitation code")==field,"invitation updates preserve typed input")
 join.Activated:Fire()
 assert(codeSubmitted=="abc")

 view.browse({groups={{id="Race",name="Race",format="no_teams",matches={{capacity=4,remaining=12,members={{name="Alice"}}}}}}},"no_teams")
 local group=last("TextButton","Race ▾")
 assert(group.Text=="Race ▾")
 group.Activated:Fire()
 assert(group.Text=="Race ▸")
 group.Activated:Fire()
 last("TextButton","Join Matchmaking").Activated:Fire()
 assert(queuedFormat=="no_teams" and queuedType=="Race")
 view.catalog({developer=false,games={{id="published",name="Course",worldName="Hills",formats={"one_vs_one"}}}})
 last("TextButton","Choose a game type").Activated:Fire()
 last("TextButton","Team Battle").Activated:Fire()
 local continue=last("TextButton","Continue")
 continue.Activated:Fire()
 assert(gameSelected==nil)
 last("TextButton","Select").Activated:Fire()
 continue.Activated:Fire()
 assert(gameSelected=="published")
 for _,instance in instances do assert(instance.Name~="My Saved Worlds") end
 view.catalog({developer=true,games={}})
 assert(last("TextButton","My Saved Worlds"))
 view.catalog({studioReview=true,games={},unavailable=true})
 last("TextButton","Load Test Track Sprint").Activated:Fire()
 assert(reviewRequested)
 view.catalog({saved=true,games={{id="saved",name="Mode",worldName="My World",formats={"one_vs_one"}}}})
 last("TextButton","Select").Activated:Fire()
 last("TextButton","Continue").Activated:Fire()
 assert(gameSelected=="saved")
 local setup=view.prepare({id="owned",name="Scout",format="2v2",waiting=3})
 local start=last("TextButton","Start Battle")
 start.Activated:Fire()
 assert(started and start.Size.X.Scale==1)
 assert(view.prepare({id="owned",name="Scout",format="2v2",waiting=4})==setup)
 print("Arena landing preserves code entry during invitation updates and gates catalog actions")
end

do
 local View=require("ArenaPreMatch")
 local calls,configuration
 local actions={
  request=function(verb,args) calls={verb,args} end,
  configure=function(entry,lobby) configuration={entry.tankId,lobby.id,lobby.deadline} end,
  tankName=function() return "Scout" end,
 }
 local entry={format="one_vs_one",tankId="owned",fillDeadline=os.time()+30,capacity=2,members={{name="Alice",you=true}}}
 local waiting=View.render(root,{entry=entry},nil,actions)
 assert(waiting.label.TextSize==48 and waiting.label.Name=="Countdown" and waiting.deadline==entry.fillDeadline)

 local maps={}
 for i=1,3 do
  maps[i]={worldName="World "..i,modeName="Game "..i,thumbnail=tostring(i),category="Team Battle",
   format=entry.format,highlights={"Cannons only"},total=i}
 end
 local ballot={id="offer",phase="VoteWorld",deadline=os.time()+8,members={{name="Alice"},{name="Bob"}},
  ballot={id="maps",voted=1,selected=1,candidates=maps}}
 local voting=View.render(root,{entry=entry,lobby=ballot},nil,actions)
 local choices=last("Frame","MapChoices")
 local layout
 for _,item in instances do if item.Parent==choices and item:IsA("UIListLayout") then layout=item end end
 assert(last("ImageLabel","PublishedThumbnail").Image=="rbxassetid://3" and voting.label.TextSize==48)
 for _,width in {900,330} do
  choices.AbsoluteSize=Vector2.new(width,600)
  choices:GetPropertyChangedSignal("AbsoluteSize"):Fire()
  assert(layout.FillDirection==(if width>=720 then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical))
 end
 last("TextButton","Vote for this map").Activated:Fire()
 assert(calls[1]=="Vote" and calls[2].choice==3 and calls[2].ballot=="maps")
 last("TextButton","Abstain From Vote").Activated:Fire()
 assert(calls[2].choice==0)

 local selection=table.clone(maps[2])
 selection.rules={busDrivetrainMaximum=52,arbitraryInternalFlag="DO_NOT_DISPLAY"}
 local first=#instances+1
 local preparing={id="offer",phase="Prepare",deadline=os.time()+30,members={{name="Alice",ready=false}},selection=selection}
 local preparation=View.render(root,{entry=entry,lobby=preparing},nil,actions)
 assert(preparation.label.TextSize==48 and preparation.deadline==preparing.deadline)
 last("TextButton","Configure Tank").Activated:Fire()
 assert(configuration[1]=="owned" and configuration[2]=="offer" and configuration[3]==preparing.deadline)
 last("TextButton","Ready").Activated:Fire()
 assert(calls[1]=="Ready" and calls[2].tankId=="owned")
 for i=first,#instances do
  local caption=instances[i].Text
  assert(not caption or not caption:find("DO_NOT_DISPLAY",1,true))
  assert(not caption or not caption:find("busDrivetrainMaximum",1,true))
 end
 assert(require("ArenaRuleSummary").lines({arbitraryInternalFlag=true})[1]==nil)
 print("Arena pre-match views passed countdown, ballot layout, controls, and player-readable rules checks")
end
