-- Exercise the real Home-owned gallery lifecycle with authorization and
-- viewport rendering isolated at their existing boundaries.
local Gallery=require("TankClassGallery")
local Renderer=require("TankRenderer")
local Armor=require("ArmorSurface")
Renderer.new=function() return {resetPose=function() end,update=function() end,setPaint=function() end} end
Armor.prepareStudio=function() end
local originalNew=Instance.new
local created={}
Instance.new=function(class)
 local item=originalNew(class)
 table.insert(created,item)
 function item:ClearAllChildren()
  for _,child in created do if child.Parent==self then child:Destroy() end end
 end
 function item:Destroy()
  self:ClearAllChildren()
  self.Parent=nil;self.destroyed=true
 end
 return item
end
local function child(parent,name)
 for _,item in created do if item.Parent==parent and item.Name==name then return item end end
end
local queued={}
task.defer=function(fn) table.insert(queued,fn) end
local function finish()
 local pending=queued;queued={}
 for _,fn in pending do fn() end
end
local allowed,requests=false,0
local remote={InvokeServer=function(_,action)
 assert(action=="ArenaPermissions")
 requests+=1
 return {ok=true,developer=allowed}
end}
local network={FindFirstChild=function(_,name) return if name=="PlayerWorlds" then remote else nil end}
game.ReplicatedStorage.FindFirstChild=function(_,name) return if name=="TankNetwork" then network else nil end
player.FindFirstChildOfClass=function(_,name) return if name=="PlayerGui" then playerGui else nil end
local route="home"
local router={current=function() return route end}
local function home()
 local scope={items={}}
 function scope:add(item) table.insert(self.items,item) end
 function scope:destroy()
  self.closed=true
  for i=#self.items,1,-1 do
   local item=self.items[i]
   if type(item)=="function" then item()
   elseif item.Disconnect then item:Disconnect()
   else item:Destroy() end
  end
 end
 local context={scope=scope,content=Instance.new("Frame"),router=router}
 context.content.Visible=true
 Gallery.mount(context)
 return context
end
local function f8(processed)
 UIS.InputBegan:Fire({KeyCode=Enum.KeyCode.F8},processed)
end
local ordinary=home()
finish();f8()
assert(not child(ordinary.content,"OpenTankClasses") and not child(ordinary.content,"TankClassGallery") and requests==1,
 "server-denied player has neither the entry button nor keyboard access")
ordinary.scope:destroy()
allowed=true
local stale=home()
stale.scope:destroy()
route="training"
finish();f8()
assert(not child(stale.content,"OpenTankClasses") and requests==1,"leaving Home cancels pending access")
route="home"
local developer=home()
finish()
local launcher=assert(child(developer.content,"OpenTankClasses"))
UIS.focusedTextBox={}
f8()
UIS.focusedTextBox=nil
f8(true)
assert(not child(developer.content,"TankClassGallery"),"typing and consumed input cannot open the gallery")
f8()
local opened=assert(child(developer.content,"TankClassGallery"))
assert(not launcher.Visible,"authorized Home opens the gallery inside its page")
f8()
assert(opened.destroyed and launcher.Visible,"closing removes the panel and restores the Home launcher")
launcher.Activated:Fire()
opened=assert(child(developer.content,"TankClassGallery"))
playerGui:SetAttribute("BattleWorksGameplayActive",true)
playerGui:GetAttributeChangedSignal("BattleWorksGameplayActive"):Fire()
assert(opened.destroyed and not launcher.Visible,"gameplay entry closes the panel and hides Home access")
f8()
assert(not child(developer.content,"TankClassGallery"),"F8 is inactive during gameplay")
playerGui:SetAttribute("BattleWorksGameplayActive",nil)
playerGui:GetAttributeChangedSignal("BattleWorksGameplayActive"):Fire()
f8()
opened=assert(child(developer.content,"TankClassGallery"))
developer.scope:destroy()
for _,destination in {"training","garage","editor","arena"} do
 route=destination;f8()
 assert(opened.destroyed and launcher.destroyed and not child(developer.content,"TankClassGallery"),
  "leaving Home destroys the panel, launcher and shortcut")
end
print("Developer Home authorization, scoped F8, gameplay entry and route teardown passed")
