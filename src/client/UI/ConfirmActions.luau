local Controls=require(script.Parent.Components.Controls)
local Windows=require(script.Parent.Components.Windows)

local Confirm={}
function Confirm.show(parent,name,message,actions,onDismiss)
 local scope=parent
 while scope and scope:GetAttribute("UsesPersistentCase")~=true do scope=scope.Parent end
 if scope then scope:SetAttribute("BattleWorksRouteModal",true) end
 local choices={}
 for _,action in actions do
  local variant=if action.role=="primary" then "Primary" elseif action.role=="destructive" then "Destructive" else "Secondary"
  table.insert(choices,{label=action.label,variant=variant,run=function(window)
   window:close()
   if action.run then action.run() end
  end})
 end
 local dialog=Windows.open(parent,{
  kind="Modal",title="Unsaved changes",name=name,overlayZIndex=35,
  touch=game:GetService("UserInputService").TouchEnabled,
  actions=choices,closed=function()
   if scope then scope:SetAttribute("BattleWorksRouteModal",nil) end
   if onDismiss then onDismiss() end
  end,
 })
 local scroll=Controls.scroll(dialog.content)
 scroll.Size=UDim2.fromScale(1,1)
 Controls.text(scroll,message,"Body")
 return dialog.root
end
return Confirm
