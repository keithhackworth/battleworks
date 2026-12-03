local Data=require(script.Parent.ArenaData)
local Rules={}
local numeric={integer=true,decimal=true}

local function valid(rule,value,resolveReference)
 if rule.kind=="id" then return value=="" or Data.id(value) end
 if rule.kind=="boolean" then return type(value)=="boolean" end
 if numeric[rule.kind] then
  return Data.finite(value) and (rule.kind~="integer" or value%1==0) and value>=rule.min and value<=rule.max
 end
 if rule.kind=="enum" then return type(value)=="string" and table.find(rule.values,value)~=nil end
 return Data.reference(value) and resolveReference~=nil and resolveReference(rule.reference,value)==true
end

function Rules.checkSchema(schema,resolveReference)
 assert(type(schema)=="table","Missing rule schema")
 for id,rule in schema do
  assert(Data.id(id),"Invalid rule ID")
  Data.keys(rule,{kind=true,default=true,min=true,max=true,values=true,reference=true,worldOverride=true,privateOverride=true,label=true,description=true})
  assert(rule.kind=="boolean" or numeric[rule.kind] or rule.kind=="enum" or rule.kind=="reference" or rule.kind=="id","Unknown rule type")
  if numeric[rule.kind] then
   assert(Data.finite(rule.min) and Data.finite(rule.max) and rule.min<=rule.max,"Invalid rule bounds")
  elseif rule.kind=="enum" then
   Data.ids(rule.values,64)
  elseif rule.kind=="reference" then
   assert(Data.id(rule.reference),"Invalid rule reference type")
  end
  assert((rule.worldOverride==nil or type(rule.worldOverride)=="boolean") and (rule.privateOverride==nil or type(rule.privateOverride)=="boolean"),"Invalid override permission")
  if rule.label then Data.text(rule.label,100,true) end
  if rule.description then Data.text(rule.description,1000,false) end
  assert(valid(rule,rule.default,resolveReference),"Invalid default for "..id)
 end
end

function Rules.resolve(schema,defaults,overrides,resolveReference,options)
 options=options or {}
 local result={}
 for id,rule in schema do
  assert(valid(rule,rule.default,resolveReference),"Unavailable default for "..id)
  result[id]=rule.default
 end
 for index,values in {
  if defaults==nil then {} else defaults,
  if overrides==nil then {} else overrides,
  if options.privateRules==nil then {} else options.privateRules,
 } do
  assert(type(values)=="table","Rules must be a record")
  for id,value in values do
   local rule=schema[id]
   assert(rule,"Unknown rule: "..tostring(id))
   if index==2 then
    assert(rule.worldOverride and (not options.worldPermissions or table.find(options.worldPermissions,id)),
     "World override is not allowed for "..id)
   elseif index==3 then
    assert(rule.privateOverride and options.privatePermissions and table.find(options.privatePermissions,id),
     "Private match override is not allowed for "..id)
   end
   assert(valid(rule,value,resolveReference),"Invalid value for "..id)
   result[id]=value
  end
 end
 return result
end

return Rules
