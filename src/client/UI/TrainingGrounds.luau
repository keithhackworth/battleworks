local TrainingGrounds = {}
local admission, departure, showHome, returnRoute, privateAdmission

function TrainingGrounds.register(enter, leave)
	admission, departure = enter, leave
end

function TrainingGrounds.enter(tankId)
	if not admission then return false, "The Playground is available in Battle Royale mode." end
	return admission(tankId)
end

function TrainingGrounds.registerPrivate(enter)
 privateAdmission=enter
end

function TrainingGrounds.enterPrivate()
 if not privateAdmission then return false,"Private Arena is unavailable in this session." end
 return privateAdmission()
end

function TrainingGrounds.leave()
	if departure then departure() end
end

function TrainingGrounds.setHomeHandler(handler)
	showHome = handler
end

function TrainingGrounds.setReturnRoute(route)
	returnRoute = route
end

function TrainingGrounds.returnDestination()
	return returnRoute
end

function TrainingGrounds.openHome()
	return showHome and showHome(returnRoute) == true
end

return TrainingGrounds
