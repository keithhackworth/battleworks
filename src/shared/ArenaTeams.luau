-- Team identity is shared by the Arena HUD and world marker presentation.
local Teams={}
function Teams.name(names,team)
 if not team then return nil end
 return (names or {})[team] or (if team=="alpha" then "Team A" elseif team=="bravo" then "Team B" else team)
end
function Teams.color(team)
 if team=="alpha" then return Color3.fromRGB(130,199,255) end
 if team=="bravo" then return Color3.fromRGB(255,208,130) end
 local hue=0
 for index=1,#team do hue=(hue*31+team:byte(index))%360 end
 return Color3.fromHSV(hue/360,.67,.95)
end
return Teams
