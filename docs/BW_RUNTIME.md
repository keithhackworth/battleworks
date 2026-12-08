# BW runtime documentation index

The runtime contract is decomposed by independently testable responsibility:

- [Scheduling and lifecycle](bw/runtime/SCHEDULING.md): 60 Hz simulation, 10 Hz grants, threads, waits, cancellation, cleanup, and limits.
- [Devices and queues](bw/runtime/DEVICES.md): hardware profiles, bus allocation, command ownership, queues, replacement, and completion.
- [Values and observation](bw/runtime/VALUES.md): immutable values, scanner dictionaries, snapshots, timestamps, and authority.
- [Editor and program isolation](bw/runtime/EDITOR.md): source transactions, execution identity, histories, focus, and live editor state.
- [Vehicle integration](bw/runtime/INTEGRATION.md): motion, components, scanner integration, physics boundaries, and native verification.

The runtime uses the existing authoritative simulation and device adapters. It does not add task-based gameplay scheduling, client authority, automatic targeting, or a second movement engine. For syntax and player-visible command contracts use [BW_LANGUAGE.md](BW_LANGUAGE.md).

## Executable examples

`scripts/check.mjs` extracts these Python blocks in order. The order is part of the fixture because it selects different hardware profiles for specific examples. Keep every example valid when changing the runtime contract.

```python
with thread(1):
    ready = true
with thread(2):
    wait_for(ready)
    print("ready")
```

```python
move = forward(100)      # accepted, immediately starts drive
turn = turn_right(90)    # queues behind move
observation = Scanner(0) # waits for this observation only; drive continues
```

```python
accepted = forward(10)
print(accepted.status)
print(accepted.commandId)
state = command_status(accepted.commandId)
print(state.state)
```

```python
data = {"shots": 0}
data.shots = data.shots + 1
print(data["shots"])
```

```python
scan = Scanner(0)
if scan.status == "success":
    print(scan.count)
    print(scan.range)
    if scan.count > 0:
        print(scan.detections[0].type)
        print(scan.detections[0].distance)
```

```python
move = forward(10)
aim = turret_right(45)
clock = get_clock()
wait_for_clock(clock.time + 2)
print(command_status(move.commandId))
fire()
```

```python
with thread(1):
    target = Scanner(0)

with thread(2):
    wait_for(target)
    if target.status == "success" and target.type == "tank":
        if target.relation == "enemy":
            aim = turret_right(to=target.world_direction)
            clock = get_clock()
            wait_for_clock(clock.time + 2)
            state = command_status(aim.commandId)
            if state.status == "success" and state.state == "completed":
                fire()
```

```python
with thread(1):
    clock = get_clock()
    wait_for_clock(clock.time + 0.5)
    ready = true
with thread(2):
    wait_for(ready)
    print(ready)
    print(variable_has_changed(ready)) # already observed by wait_for
```

```python
a = forward(100)
b = turn_right(90)
c = back(5)
if c.status == "fail" and c.reason == "deviceQueueFull":
    print("Drive queue full; other devices still work")
turret_left(45)
fire(1)
```

```python
first = Scanner(0)
clock = get_clock()
wait_for_clock(clock.time + 0.5)
second = Scanner(0)
if first.status == "success" and second.status == "success":
    if first.type == "tank" and second.type == "tank":
        if first.player == second.player:
            dt = second.timestamp - first.timestamp
            if dt > 0:
                vx = (second.point.x - first.point.x) / dt
                vz = (second.point.z - first.point.z) / dt
                print(vx)
                print(vz)
                print(second.relative_direction)
                print(second.world_direction)
```

```python
with thread(1):
    forward(100)
    turn_right(90)
    fire(2)
with thread(2):
    clock = get_clock()
    wait_for_clock(clock.time + 0.5)
    print(clear_queue("drivetrain"))
    print(abort_command("drivetrain"))
    print(abort_command("weapon"))
```

```python
position = 4
remaining = 2
while remaining:
    result = Scanner(position=position)
    print(result)
    remaining = remaining - 1
```

```python
steer_right(20)
forward()
clock = get_clock()
wait_for_clock(clock.time + 3)
steer_left(20)
clock = get_clock()
wait_for_clock(clock.time + 3)
steer_center()
clock = get_clock()
wait_for_clock(clock.time + 1)
stop()
```

```python
function await_command(const id):
    state = command_status(id)
    while state.state == "running" or state.state == "accepted" or state.state == "queued":
        clock = get_clock()
        wait_for_clock(clock.time + 0.1)
        state = command_status(id)
    return state

function drive_and_wait(const distance):
    accepted = forward(distance)
    if accepted.status == "fail":
        return accepted
    return await_command(accepted.commandId)

move = drive_and_wait(10)
print(move)
```
