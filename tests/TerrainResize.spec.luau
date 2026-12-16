do
 local H=require("WorldHeightfield")
 local view=controller.view
 view.newWorld.Activated:Fire()
 view.dimensions.width.Text="48";view.dimensions.width.FocusLost:Fire()
 view.dimensions.depth.Text="48";view.dimensions.depth.FocusLost:Fire()
 view.terrain.Activated:Fire()
 local settings=controller.state.document.settings
 settings.terrain=H.new(48,48)
 check(view.dimensions.width.Parent.Parent.Name=="WorldSettings","world size controls stay in World Settings while sculpting")
 local oldTerrain=controller.state.document.settings.terrain
 oldTerrain.heights[H.index(oldTerrain,4,4)]=32
 oldTerrain.paint=table.create(64,0);oldTerrain.paint[37]=2
 oldTerrain.water=table.create(64,0);oldTerrain.water[37]=H.WaterOffset+40
 view.dimensions.width.Text="72";view.dimensions.width.FocusLost:Fire()
 local resized=controller.state.document.settings
 check(resized.width==72 and resized.depth==48 and resized.terrain.columns==12,"resize regenerates the terrain grid for the new width")
 check(controller.scene.terrainData==resized.terrain and controller.scene.floor.Size.X==72,"resize rebuilds the visible terrain at the new size")
 check(H.sample(resized.terrain,72,48,0,0)==H.sample(oldTerrain,48,48,0,0),"resize keeps the central elevation")
 local material,water=H.surface(resized.terrain,72,48,0,0)
 check(material=="Mud" and water==5,"resize carries paint and water to the new grid")
 controller:history(false)
 check(controller.state.document.settings.width==48 and table.concat(controller.state.document.settings.terrain.heights,",")==table.concat(oldTerrain.heights,","),"undo restores the original dimensions and exact samples")
 controller:history(true)
 local exported=require("WorldEditorDocument").export(controller.state.document,controller.catalog)
 controller:replaceDocument(exported)
 check(controller.state.document.settings.width==72 and controller.state.document.settings.terrain.columns==12,"resized terrain survives export and reopen")
end
do
 local Surface=require("WorldTerrainSurface")
 local H=require("WorldHeightfield")
 local terrain=H.new(25,25)
 terrain.heights[H.index(terrain,2,4)]=40*H.Unit
 terrain.water=table.create(terrain.columns*terrain.rows,0)
 terrain.water[1]=H.WaterOffset+8
 terrain.water[2]=H.WaterOffset+20
 terrain.water[3]=H.WaterOffset+32
 local settings={width=25,depth=25,terrain=terrain,ground={material="Grass",color={100,112,86}}}
 local world=Instance.new("Folder")
 local gameplay=Surface.new(world,settings,true)
 local overlay=Surface.new(world,settings,false,true)
 gameplay:all();overlay:all()
 local water={}
 for _,part in gameplay.folder:GetChildren() do
  if part.Name=="WaterSurface" then
   water[math.round(part.CFrame.Position.X*10)]=part
   check(not part.CanCollide and not part.CanQuery,"water appearance does not add collision or scanner geometry")
  else check(part.Material~=Enum.Material.Neon,"gameplay terrain has no editor slope tint") end
 end
 local keys={};for key in water do table.insert(keys,key) end;table.sort(keys)
 check(#keys==3 and water[keys[1]].Transparency>water[keys[2]].Transparency and water[keys[2]].Transparency>water[keys[3]].Transparency,"water renders intermediate appearance near the depth limit")
 local steep=false
 for _,part in overlay.folder:GetChildren() do
  if part.Shape==Enum.PartType.Wedge and part.CFrame.Position.Z>0 then steep=true end
 end
 check(steep,"editor overlay tints a dry steep slope")
 world:Destroy()
end
controller:destroy()
print("Terrain resize integration passed")

do
 local H=require("WorldHeightfield")
 local Surface=require("WorldTerrainSurface")
 local terrain=H.new(36,36)
 for z=0,terrain.rows do
  for x=0,terrain.columns do terrain.heights[H.index(terrain,x,z)]=math.min(x,terrain.columns-x)*16 end
 end
 assert(next((H.mark(terrain,36,36,Vector3.new(-1,0,-1),1,0xFFFFFF))))
 assert(next((H.mark(terrain,36,36,Vector3.new(1,0,-1),1,0x000000))))
 assert(terrain.markings["-1:-1"]==0xFFFFFF and terrain.markings["0:-1"]==0)
 assert(next((H.markLine(terrain,36,36,Vector3.new(-12,0,3),Vector3.new(12,0,3),1,0x3355EE))))
 for x=-6,6 do assert(terrain.markings[x..":1"]==0x3355EE,"line covers every cell across the hill") end

 assert(not terrain.paint and not terrain.tractionCells)
 H.validate(terrain,36,36)
 local parent=Instance.new("Folder")
 local renderer=Surface.new(parent,{width=36,depth=36,terrain=terrain,ground={material="Concrete",color={110,110,110}}},true)
 renderer:all()
 local found=0
 for _,part in renderer.folder:GetChildren() do
  if part.Name=="WorldPaint" then
   found+=1
   assert(not part.CanCollide and not part.CanQuery)
   assert(math.abs(part.CFrame.Position.Y-H.sample(terrain,36,36,part.CFrame.Position.X,part.CFrame.Position.Z)-.06)<.001)
  end
 end
 assert(found>=2,"both colors render on the slope at terrain height")
 assert(next((H.mark(terrain,36,36,Vector3.new(1,0,-1),1,nil))))
 assert(terrain.markings["0:-1"]==nil and terrain.markings["-1:-1"]==0xFFFFFF)
 assert(H.resize(terrain,36,36,48,48).markings["-1:-1"]==0xFFFFFF)
 renderer:destroy()
 parent:Destroy()
 print("World paint keeps arbitrary colors on sloped terrain without adding collision")
end

do
 local H=require("WorldHeightfield")
 local Surface=require("WorldTerrainSurface")
 local point=Vector3.zero
 for _,radius in {1,30,100} do
  local field=H.new(230,230)
  field.traction={Grass=25}
  local heights=field.heights
  local dirty,limited=H.mark(field,230,230,point,radius,0xABC123)
  local count=0
  for _ in field.markings do count+=1 end
  local expected=if radius==1 then 1 elseif radius==30 then 716 else 7860
  assert(count==expected and next(dirty) and not limited,"paint covers the selected radius")
  assert(field.heights==heights and field.traction.Grass==25 and not field.paint and not field.water)
  H.validate(field,230,230)
  if radius==100 then
   local parent=Instance.new("Folder")
   local renderer=Surface.new(parent,{width=230,depth=230,terrain=field,ground={material="Grass",color={100,112,86}}},true)
   renderer:all()
   local paintParts=0
   for _,part in renderer.folder:GetChildren() do
    if part.Name=="WorldPaint" then
     assert(not part.CanQuery and not part.CanCollide)
     paintParts+=1
    end
   end
   assert(paintParts>0 and paintParts<count/2,"large solid paint coalesces before rendering")
   renderer:destroy();parent:Destroy()
  end
 end
 print("World paint verifies 1, 30 and 100 stud coverage and merged gameplay rendering")
end
