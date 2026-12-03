local Authorization={}

function Authorization.new(configuredIds)
 local developers={}
 local count=0
 for token in string.gmatch(configuredIds or "", "[^,%s]+") do
  local id=tonumber(token)
  if token:match("^%d+$") and id and id>0 and id<=9007199254740991 and not developers[id] then
   developers[id]=true
   count+=1
  end
 end
 return function(actor,action,subject)
  local developer=developers[actor]==true
  local owner=subject.source and subject.source.owner==actor
  if action=="editWorld" then return owner==true end
  if action=="publishWorld" or action=="publishGame" then return developer and owner==true end
  if action=="readDraft" and subject.source then return owner==true end
  return developer
 end,count
end

return Authorization
