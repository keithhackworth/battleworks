local Style={
 navy=Color3.fromRGB(12,24,37),panel=Color3.fromRGB(18,36,54),edge=Color3.fromRGB(46,76,103),
 recess=Color3.fromRGB(8,18,29),muted=Color3.fromRGB(169,190,210),gold=Color3.fromRGB(241,181,75),
 selected=Color3.fromRGB(9,95,168),primary=Color3.fromRGB(186,86,17),
 destructive=Color3.fromRGB(153,62,39),ink=Color3.fromRGB(239,233,219),
}
function Style.fill(object,color)
 object.BackgroundColor3=color
 object.BorderSizePixel=0
end

function Style.surface(object,fill,edge,radius)
 Style.fill(object,fill or Style.panel)
 local stroke=Instance.new("UIStroke")
 stroke.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
 stroke.Color=edge or Style.edge
 stroke.Parent=object
 local corner=Instance.new("UICorner")
 corner.CornerRadius=UDim.new(0,radius or 5)
 corner.Parent=object
 return stroke
end

function Style.header(frame)
 Style.surface(frame,Color3.new(1,1,1))
 local finish=Instance.new("UIGradient")
 finish.Rotation=90
 finish.Color=ColorSequence.new(Color3.fromRGB(30,53,76),Style.panel)
 finish.Parent=frame
end

function Style.control(button,role)
 Style.surface(button)
 button.Font=Enum.Font.GothamMedium
 Style.action(button,role)
end

function Style.gameplayMenu(button)
 Style.control(button,"panel")
 button.AnchorPoint=Vector2.zero
 button.Position=UDim2.fromOffset(12,60)
 button.Size=UDim2.fromOffset(120,44)
 button.TextSize=14
end

function Style.action(button,role,enabled)
 button.BackgroundColor3=Style[role] or Style.panel
 button.TextColor3=Style.ink
 button.Active=enabled~=false
 button.Selectable=enabled~=false
 button.TextTransparency=if enabled==false then .45 else 0
end

-- Legacy adapters above retain their appearance until their screens migrate.
local Theme=require(script.Parent.Theme)

local spacing=table.freeze({xxs=2,xs=4,sm=8,md=12,lg=16,xl=24})
Style.spacing=spacing
Style.metrics=table.freeze({
 windowPadding=spacing.lg,sectionGap=spacing.lg,panelPadding=spacing.md,cardPadding=spacing.md,
 cardGap=spacing.sm,labelGap=spacing.xs,formGap=spacing.sm,buttonGap=spacing.sm,
 buttonPadding=spacing.md,compactButtonPadding=spacing.sm,
 windowRadius=10,cardRadius=8,controlRadius=6,border=1,focusBorder=2,scrollbar=6,
 control=36,compact=28,large=48,touch=48,field=36,checkbox=18,icon=16,largeIcon=20,
 title=44,tabs=40,footer=56,modalWidth=420,
})
local regular,medium,bold="Regular","Medium","Bold"
Style.typography=table.freeze({
 Countdown={48,bold},Heading1={26,bold},Heading2={20,bold},Heading3={16,medium},WindowTitle={20,bold},
 TabLabel={16,medium},ButtonLabel={14,medium},Body={14,regular},FieldLabel={14,medium},
 Caption={12,regular},FinePrint={11,regular},Code={14,regular,"RobotoMono"},
 Telemetry={12,regular,"RobotoMono"},
})
Style.variants=table.freeze({
 Primary={"PrimaryAction","OnPrimary"},Secondary={"Card","TextPrimary"},
 Selection={"Selection","OnSelection"},Positive={"PositiveAction","OnPositive"},
 Destructive={"DestructiveAction","OnDanger"},Stop={"DestructiveAction","OnDanger"},
 Icon={"Card","TextPrimary"},
})
Style.stateBlend=table.freeze({Hover=.10,Pressed=.12})
function Style.setTheme(root,name)
 assert(Theme.palettes[name],"Unknown BattleWorks theme")
 root:SetAttribute("BattleWorksUITheme",name)
end

function Style.palette(parent)
 local node=parent
 while node do
  local name=node:GetAttribute("BattleWorksUITheme")
  if Theme.palettes[name] then return Theme.palettes[name] end
  node=node.Parent
 end
 return Theme.palettes.Engineering
end

local faces={}
function Style.text(object,token,color)
 local spec=assert(Style.typography[token],token)
 local family=spec[3] or "Montserrat"
 local key=family..spec[2]
 if not faces[key] then faces[key]=Font.fromName(family,Enum.FontWeight[spec[2]]) end
 object.FontFace=faces[key]
 object.TextSize=spec[1]
 object.TextColor3=color or Style.palette(object).TextPrimary
 object.TextScaled=false
end

function Style.buttonColors(palette,variant,state)
 if state=="Disabled" then return palette.DisabledSurface,palette.DisabledText end
 local role=assert(Style.variants[variant],variant)
 local fill=palette[role[1]] or Theme.semantic[role[1]]
 local ink=palette[role[2]] or Theme.semantic[role[2]]
 if state=="Hover" then fill=fill:Lerp(Color3.new(1,1,1),Style.stateBlend.Hover)
 elseif state=="Pressed" then fill=fill:Lerp(Color3.new(0,0,0),Style.stateBlend.Pressed) end
 return fill,ink
end
-- Preserve geometry and signal ownership when adopting the shared treatment in
-- established layouts. The factory owns sizing for newly built controls.
function Style.textRole(size)
 if size>=26 then return "Heading1" end
 if size>=20 then return "Heading2" end
 if size>=16 then return "Heading3" end
 if size<=11 then return "FinePrint" end
 if size<=13 then return "Caption" end
 return "Body"
end

function Style.buttonState(button)
 if button.GuiState==Enum.GuiState.NonInteractable or button.Active==false then return "Disabled" end
 if button.GuiState==Enum.GuiState.Press then return "Pressed" end
 if button.GuiState==Enum.GuiState.Hover then return "Hover" end
 return "Normal"
end

local adapted=setmetatable({},{__mode="k"})
function Style.paintAction(button,variant,palette,token)
 palette=palette or Style.palette(button)
 local state=adapted[button]
 if not state then
  local border=Style.surface(button,palette.Card,palette.ControlBorder,Style.metrics.controlRadius)
  state={border=border}
  adapted[button]=state
  local function repaint()
   local visible=Style.buttonState(button)
   button.BackgroundColor3,button.TextColor3=Style.buttonColors(state.palette,state.variant,visible)
   border.Color=if state.focused then state.palette.Focus else state.palette.ControlBorder
   border.Thickness=if state.focused then Style.metrics.focusBorder else Style.metrics.border
  end
  state.repaint=repaint
  button:GetPropertyChangedSignal("GuiState"):Connect(repaint)
  button.SelectionGained:Connect(function() state.focused=true;repaint() end)
  button.SelectionLost:Connect(function() state.focused=false;repaint() end)
  button:GetPropertyChangedSignal("Active"):Connect(repaint)
  button.AutoButtonColor=false
 end
 token=token or "ButtonLabel"
 if state.palette==palette and state.variant==variant and state.token==token then return end
 state.palette,state.variant,state.token=palette,variant,token
 Style.text(button,token,palette.TextPrimary)
 state.repaint()
end

-- Paint samples carry data in their fill. Feedback belongs to the border.
function Style.swatch(parent,name,color,palette)
 palette=palette or Style.palette(parent)
 local button=Instance.new("TextButton")
 button.Name=name;button.Text="";button.AutoButtonColor=false;button.Selectable=true
 local border=Style.surface(button,color,palette.ControlBorder,Style.metrics.controlRadius)
 local selected,focused=false,false
 local function repaint()
  local emphatic=focused or selected
  border.Color=if emphatic then palette.Focus else palette.ControlBorder
  border.Thickness=if emphatic then Style.metrics.focusBorder else Style.metrics.border
 end
 button.SelectionGained:Connect(function() focused=true;repaint() end)
 button.SelectionLost:Connect(function() focused=false;repaint() end)
 button.Parent=parent
 return button,function(value)
  if selected==value then return end
  selected=value;repaint()
 end
end

return Style
