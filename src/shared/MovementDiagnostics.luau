local Diagnostics={}
local lastReports=setmetatable({},{__mode="k"})
local function vectorText(value)
 value=value or Vector3.zero
 return string.format("(%.3f, %.3f, %.3f)",value.X,value.Y,value.Z)
end
local function supportText(label,support)
 if not support then return label.."=unavailable" end
 return string.format("%s height=%.3f normal=%s slope=%.1fdeg kind=%s asset=%s",
  label,support.height,vectorText(support.normal),support.slope,tostring(support.kind or "unknown"),
  tostring(support.asset or "none"))
end
function Diagnostics.enabled(isStudio,attribute)
 return isStudio==true and attribute==true
end
function Diagnostics.begin(state,tankId,enabled)
 state.movementDiagnostic=nil
 if not enabled then return end
 state.movementDiagnostic={
  tankId=tankId,startPosition=state.position,currentVelocity=state.linearVelocity or Vector3.zero,
  poweredRiseGuardRejected=false,stepClearanceEvaluated=false,stepClearanceFailed=false,obstacleContactBlocked=false,
  stepClearanceChecks={},obstacleContacts={},
 }
end
function Diagnostics.direction(movement,normal)
 local horizontal=Vector3.new(movement.X,0,movement.Z)
 if horizontal.Magnitude<=.001 then return "lateral" end
 local downhill=Vector3.new(normal.X,0,normal.Z)
 if downhill.Magnitude<=.02 then return "lateral" end
 local alignment=horizontal.Unit:Dot(downhill.Unit)
 if alignment>.25 then return "downhill" end
 if alignment<-.25 then return "uphill" end
 return "lateral"
end
function Diagnostics.recordObstacle(state,body,nx,nz,impulse,stepCheck)
 local diagnostic=state.movementDiagnostic
 if not diagnostic or impulse<=1e-6 then return end
 local movement=diagnostic.requestedMovement
 if not movement or movement.X*nx+movement.Z*nz>=-1e-6 then return end
 diagnostic.obstacleContactBlocked=true
 local id=tostring(body.id or "unknown")
 local contact=diagnostic.obstacleContacts[id]
 if not contact then
  contact={
   bodyId=id,assetPath=body.assetPath,placementId=body.placementId,
   primitiveId=body.primitiveId,normalImpulse=0,stepClearanceFailed=false,
  }
  diagnostic.obstacleContacts[id]=contact
 end
 contact.normalImpulse+=impulse
 if stepCheck then
  diagnostic.stepClearanceEvaluated=true
  contact.stepClearanceFailed=stepCheck.stepClearanceFailed==true
  contact.stepHeight=stepCheck.pointY and stepCheck.support and stepCheck.pointY-stepCheck.support
  contact.pointY=stepCheck.pointY
  contact.clearance=stepCheck.clearance
  contact.maxStep=stepCheck.maxStep
  diagnostic.stepClearanceFailed=diagnostic.stepClearanceFailed or contact.stepClearanceFailed
 end
end
function Diagnostics.finish(state,finalPosition,carryVelocity,dt)
 local diagnostic=state.movementDiagnostic
 state.movementDiagnostic=nil
 if not diagnostic or not diagnostic.requestedMovement then return nil end
 local movement=diagnostic.requestedMovement
 local actual=finalPosition-diagnostic.startPosition
 if carryVelocity and dt then
  actual-=Vector3.new(carryVelocity.X*dt,0,carryVelocity.Z*dt)
 end
 local requested=Vector3.new(movement.X,0,movement.Z)
 local requestedLength=requested.Magnitude
 if requestedLength<=.001 then return nil end
 diagnostic.actualMovement=actual
 diagnostic.direction=Diagnostics.direction(requested,diagnostic.currentSupport and diagnostic.currentSupport.normal or Vector3.new(0,1,0))
 diagnostic.lostDistance=requestedLength-actual:Dot(requested.Unit)
 if diagnostic.lostDistance<=.02 then return nil end
 diagnostic.rejected=true
 return diagnostic
end
function Diagnostics.shouldReport(state,diagnostic,now,interval)
 local ids={}
 for id in diagnostic.obstacleContacts do table.insert(ids,id) end
 table.sort(ids)
 local key=table.concat({
  tostring(diagnostic.tankId),diagnostic.direction,
  tostring(diagnostic.poweredRiseGuardRejected),tostring(diagnostic.stepClearanceFailed),
  tostring(diagnostic.obstacleContactBlocked),table.concat(ids,","),
 },"\31")
 local previous=lastReports[state]
 if previous and previous.key==key and now-previous.time<(interval or 1) then return false end
 lastReports[state]={key=key,time=now}
 return true
end
function Diagnostics.format(diagnostic)
 local contacts={}
 for _,contact in diagnostic.obstacleContacts do table.insert(contacts,contact) end
 table.sort(contacts,function(a,b)return a.bodyId<b.bodyId end)
 local stepStatus=if not diagnostic.stepClearanceEvaluated then "not-evaluated"
  elseif diagnostic.stepClearanceFailed then "failed" else "passed"
 local lines={
  string.format("[BattleWorks movement blocked] tank=%s requested=%s velocity=%s actual=%s lost=%.3f direction=%s",
   tostring(diagnostic.tankId),vectorText(diagnostic.requestedMovement),vectorText(diagnostic.currentVelocity),
   vectorText(diagnostic.actualMovement),diagnostic.lostDistance,diagnostic.direction),
  supportText("current-support",diagnostic.currentSupport),
  supportText("proposed-support",diagnostic.proposedSupport),
  string.format("guards powered-rise=%s step-clearance-1.5=%s obstacle-contact=%s",
   tostring(diagnostic.poweredRiseGuardRejected),stepStatus,
   tostring(diagnostic.obstacleContactBlocked)),
 }
 if #contacts==0 then
  table.insert(lines,"blocking-primitive=none")
 else
  for _,contact in contacts do
   table.insert(lines,string.format(
    "blocking-primitive asset=%s placement=%s primitive=%s body=%s impulse=%.4f step-clearance-failed=%s step-height=%s point-y=%s clearance=%s max-step=%s",
    tostring(contact.assetPath or "unknown"),tostring(contact.placementId or "unknown"),
    tostring(contact.primitiveId or "unknown"),contact.bodyId,contact.normalImpulse,
    tostring(contact.stepClearanceFailed),tostring(contact.stepHeight or "n/a"),
    tostring(contact.pointY or "n/a"),
    tostring(contact.clearance or "n/a"),tostring(contact.maxStep or "1.5")))
  end
 end
 return table.concat(lines,"\n[BattleWorks movement blocked] ")
end
return Diagnostics
