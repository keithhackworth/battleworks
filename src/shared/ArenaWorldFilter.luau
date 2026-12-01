local Filter={}

function Filter.matches(info,filters)
 if not next(filters) then return true end
 info=info or {}
 local metadata=info.metadata or {}
 if filters.arena and not metadata.enabled then return false end
 if filters.private and not info.privateReady then return false end
 if filters.format and not table.find(metadata.formats or {},filters.format) then return false end
 local state=if info.publication and info.publication.active then (if info.changed then "changed" else "published")
  elseif info.publication then "withdrawn" else "unpublished"
 if filters.publication and filters.publication~=state then return false end
 if filters.mode or filters.assignment then
  local compatible,assigned=false,false
  for _,mode in info.modes or {} do
   if mode.id==filters.mode then
    for _,format in mode.formats do compatible=compatible or format.compatible end
   end
   if mode.id==filters.assignment then assigned=mode.assigned end
  end
  if filters.mode and not compatible or filters.assignment and not assigned then return false end
 end
 return true
end

return Filter
