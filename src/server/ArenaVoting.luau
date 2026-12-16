-- Pure ballot operations. The caller stores the ballot with its lobby and runs
-- these operations inside the same atomic update as membership and phase checks.
local Voting={}

function Voting.tally(ballot)
 local counts=table.create(ballot.count,0)
 local voted=0
 for _,choice in ballot.votes do
  if choice~=0 then counts[choice]+=1 end
  voted+=1
 end
 return counts,voted
end

function Voting.cast(ballot,user,choice,abstain)
 assert(type(choice)=="number" and choice%1==0 and choice>=(if abstain then 0 else 1) and choice<=ballot.count,"Invalid voting candidate")
 ballot.votes[user]=choice
end

function Voting.winner(ballot,roll)
 local counts=Voting.tally(ballot)
 local highest=0
 for _,count in counts do highest=math.max(highest,count) end
 local tied={}
 for index,count in counts do
  if count==highest then table.insert(tied,index) end
 end
 return tied[math.floor(roll*#tied)+1]
end

return Voting
