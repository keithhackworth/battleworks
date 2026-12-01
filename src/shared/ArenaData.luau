local Data={}

function Data.copy(value)
 if type(value)~="table" then return value end
 local result={}
 for key,child in value do result[key]=Data.copy(child) end
 return result
end

function Data.id(value)
 return type(value)=="string" and #value<=40 and value:match("^[a-zA-Z][a-zA-Z0-9_-]*$")~=nil
end

function Data.reference(value)
 return type(value)=="string" and #value<=120 and value:match("^[%w][%w_%.%-%/]*$")~=nil
end

function Data.finite(value)
 return type(value)=="number" and value==value and math.abs(value)<math.huge
end

function Data.keys(value,allowed)
 assert(type(value)=="table","Expected a record")
 for key in value do assert(allowed[key],"Unknown field: "..tostring(key)) end
end

function Data.array(value,limit)
 assert(type(value)=="table" and #value<=limit,"Invalid list")
 for key in value do
  assert(type(key)=="number" and key%1==0 and key>=1 and key<=#value,"Invalid list index")
 end
 for index=1,#value do assert(value[index]~=nil,"Sparse list") end
end

function Data.ids(value,limit)
 Data.array(value,limit)
 local seen={}
 for _,id in value do
  assert(Data.id(id) and not seen[id],"Invalid or repeated ID")
  seen[id]=true
 end
 return seen
end

function Data.text(value,limit,required)
 assert(type(value)=="string" and #value<=limit and (not required or value:find("%S")),"Invalid text field")
end

function Data.asset(value)
 assert(value==nil or (type(value)=="string" and #value<=20 and value:match("^[1-9]%d*$")),"Invalid thumbnail asset ID")
end

return Data
