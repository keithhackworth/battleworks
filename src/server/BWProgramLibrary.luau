local Compatibility=require(script.Parent.BWProgramCompatibility)
local Limits=require(game.ReplicatedStorage.Shared.BWConfig)
local Library={}

function Library.request(store,profile,operation,payload,vehicle,hardware,filterName)
 payload=if type(payload)=="table" then payload else {}
 local programs=profile.record.programLibrary or {}
 if operation=="Inspect" then
  if type(payload.source)~="string" or #payload.source>Limits.MaxSourceBytes then
   return {ok=false,message="Source exceeds the editor limit."}
  end
  return {ok=true,compatibility=Compatibility.inspect(payload.source,vehicle,hardware)}
 end
 if operation=="List" then
  local rows={}
  for id,program in programs do
   table.insert(rows,{id=id,name=program.name,revision=program.revision,
    compatibility=Compatibility.inspect(program.source,vehicle,hardware)})
  end
  table.sort(rows,function(a,b) return if a.name==b.name then a.id<b.id else a.name<b.name end)
  return {ok=true,programs=rows}
 end
 local id=if type(payload.id)=="string" then payload.id else nil
 local current=id and programs[id]
 if payload.id~=nil and not current then return {ok=false,message="Program unavailable."} end
 if operation=="Read" and current then
  return {ok=true,program={id=id,name=current.name,revision=current.revision,source=current.source}}
 end
 if operation~="Save" and operation~="Rename" and operation~="Duplicate" and operation~="Delete" then
  return {ok=false,message="Choose a program action."}
 end
 if (operation~="Save" and not current) or (current and current.revision~=payload.revision) then
  return {ok=false,message="Program changed. Reopen the library to see its latest revision."}
 end
 local change={id=id,revision=id and payload.revision}
 if operation=="Delete" then
  if payload.confirm~=true then return {ok=false,message="Confirm program deletion."} end
  change.delete=true
 else
  change.source=if operation=="Save" then payload.source else current.source
  if operation=="Duplicate" then change.id=nil;change.revision=nil end
  change.name=if current and operation=="Save" then current.name else filterName(payload.name)
  if not change.name then return {ok=false,message="Enter a valid program name of up to 32 characters."} end
 end
 local saved,reason,savedId=store:writeProgram(profile,change)
 if not saved then
  return {ok=false,message=if reason=="library_full" then "The program library is full."
   elseif reason=="invalid_program" then "Source exceeds the editor limit or contains invalid text."
   elseif reason=="program_changed" or reason=="reload_required" then "Program changed. Reopen the library and keep your draft."
   else "Save could not be confirmed. Your editor draft is still available."}
 end
 if change.delete then return {ok=true} end
 local program=saved.programLibrary[savedId]
 return {ok=true,program={id=savedId,name=program.name,revision=program.revision,source=program.source}}
end

return Library
