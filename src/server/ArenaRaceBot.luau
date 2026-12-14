-- The stock racer uses the same course information and commands as a Bunny player.
return {
 name="Stock Racer",
 source=[[
function await_turn(const command):
    if command.status == "fail":
        return
    deadline = get_clock().time + 5
    state = command_status(command.commandId)
    while (state.state == "accepted" or state.state == "queued" or state.state == "running") and get_clock().time < deadline:
        wait_for_clock(get_clock().time + 0.1)
        state = command_status(command.commandId)

function heading_to(x, z):
    north = 0 - z
    ax = x
    az = north
    if ax < 0:
        ax = 0 - ax
    if az < 0:
        az = 0 - az
    if ax + az < 0.001:
        return get_tank_direction().world_direction
    if ax <= az:
        ratio = ax / az
        angle = ratio / (1 + 0.28 * ratio * ratio) * 57.29578
    else:
        ratio = az / ax
        angle = 90 - ratio / (1 + 0.28 * ratio * ratio) * 57.29578
    if north < 0:
        angle = 180 - angle
    if x < 0:
        angle = 360 - angle
    return angle

while true:
    race = get_race_state()
    if race.authorized and race.next_checkpoint != null:
        here = get_current_coordinates()
        target = race.next_checkpoint.position
        heading = heading_to(target.x - here.x, target.z - here.z)
        error = heading - get_tank_direction().world_direction
        if error > 180:
            error = error - 360
        if error < -180:
            error = error + 360
        if error > 7 or error < -7:
            stop()
            if error > 0:
                await_turn(turn_right(error))
            else:
                await_turn(turn_left(0 - error))
            wait_for_clock(get_clock().time + 0.35)
        else:
            forward()
    wait_for_clock(get_clock().time + 0.15)
]],
}
