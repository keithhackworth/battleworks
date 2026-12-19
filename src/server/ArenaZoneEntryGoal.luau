local Goal={
 name="Zone entry scoring",
 defaultScope="Everyone",
 parameters={
  enteringTeam={kind="enum",label="Eligible entering team",default="AnyTeam",values={"AnyTeam","TeamA","TeamB"}},
  points={kind="integer",label="Points per entry",default=1,min=-10000,max=10000},
  recipient={kind="enum",label="Award points to",default="OpposingTeam",values={"Individual","EnteringTeam","OpposingTeam","TeamA","TeamB"}},
  repeatPolicy={kind="enum",label="Repeat policy",default="OnceMatch",values={"OnceMatch","OnceDeployment","Rearm"}},
  checkpointRequired={kind="boolean",label="Require an active checkpoint attempt",default=false},
  resetCheckpoint={kind="boolean",label="Reset checkpoint attempts on credited entry",default=false},
  suppressEnvironmentalCredit={kind="boolean",label="Suppress later environmental kill points for this deployment",default=false},
  completeGoal={kind="boolean",label="Complete the objective after enough entries",default=false},
  finishCount={kind="integer",label="Credited entries required to complete the goal",default=1,min=1,max=10000},
  outsideTime={kind="decimal",label="Minimum seconds outside before rearming",default=0,min=0,max=300},
 },
 objectives={capabilities={"ScoringZone"},min=1,max=32},
 evaluate=function() end,
}

function Goal.event(ctx,goal,state,event,subject)
 local details=event.details
 if event.kind~="ZoneEntered" or not details or details.goal~=goal.id or type(details.contact)~="number" or type(details.deployment)~="number" then return end
 local entrant
 for _,slot in ctx.config.participants do
  if slot.id==event.participant then entrant=slot;break end
 end
 if not entrant or (subject and subject.kind=="Participant" and subject.id~=entrant.id)
  or (subject and subject.kind=="Team" and subject.id~=entrant.team) then return end
 local teams=ctx.config.teamOrder
 if not teams then
  teams={}
  for id in ctx.config.teams do table.insert(teams,id) end
  table.sort(teams)
 end
 local params=goal.parameters
 local named={TeamA=teams[1],TeamB=teams[2]}
 if params.enteringTeam~="AnyTeam" and entrant.team~=named[params.enteringTeam] then return end
 if params.checkpointRequired and (not ctx.checkpointAttempt or not ctx.checkpointAttempt(entrant.id)) then
  ctx.note("ZoneEntryRejected",{goal=goal.id,participant=entrant.id,reason="No checkpoint attempt"})
  return
 end
 local recipient=if params.recipient=="Individual" then entrant.id elseif params.recipient=="EnteringTeam" then entrant.team else named[params.recipient]
 if params.recipient=="OpposingTeam" then
  for _,id in teams do
   if id~=entrant.team and ctx.relationship(id,entrant.team)=="Hostile" then
    if recipient then return end
    recipient=id
   end
  end
 end
 if not recipient then return end
 state.credits=state.credits or {}
 local prior=state.credits[entrant.id]
 if prior and (params.repeatPolicy=="OnceMatch" or details.contact<=prior.contact
  or (params.repeatPolicy=="OnceDeployment" and details.deployment<=prior.deployment)) then
  ctx.note("ZoneEntryDuplicate",{goal=goal.id,participant=entrant.id})
  return
 end
 state.credits[entrant.id]={contact=details.contact,deployment=details.deployment}
 state.progress+=1
 state.completions=state.progress
 if (goal.endsMatch or params.completeGoal) and state.progress>=(params.finishCount or 1) then state.status="Complete" end
 if params.points~=0 then ctx.score(recipient,params.points,goal.name,params.recipient=="Individual") end
 if params.points~=0 and details.effectZone and ctx.recordZoneCredit then ctx.recordZoneCredit(entrant.id,details.deployment,details.effectZone) end
 if params.suppressEnvironmentalCredit and ctx.suppressEnvironmentalCredit then ctx.suppressEnvironmentalCredit(entrant.id,details.deployment) end
 if params.resetCheckpoint then ctx.goalEvent({kind="CheckpointProgressReset",participant=entrant.id,details={reason="Zone"}}) end
 ctx.note("ZoneEntryCredited",{goal=goal.id,participant=entrant.id,recipient=recipient,points=params.points})
end

return Goal
