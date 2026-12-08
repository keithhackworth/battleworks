# World Editor audio and motion

## Waypoint editing

Numeric waypoint fields show world coordinates and store them relative to the object. Clicking the first waypoint while drawing can close an eligible path. Dragging either end of a closed path preserves closure. Preview may follow attached children or a selected sound object's moving parent. Path enable remains independent of automatic rotation.

## Audio

Audio is a first-class tool. A selected object may expose existing audio attachment, trigger, Sound Block, and painted-trail operations. Audio edits preserve object relationships and use the existing sound data model. Sound Blocks remain independently selectable. Objects without audio expose only supported creation or attachment actions.

Supported activation modes are Always Active, On Entry, On Exit, and While Occupied. Playback modes are Once per activation, Loop while active, and Repeat while active. Roll-off supports Inverse, Linear, LinearSquare, and InverseTapered. Trigger filters support Tanks, Moving Assets, Both, Specific Assets, and Terrain. Origin is Block or Trigger. Repeat interval defaults to 3 seconds with a 0.1–3600 range. Cooldown defaults to 0.5 seconds with a 0–3600 range. Volume is 0.6 with a 0–10 range. Playback speed is 1 with a 0.1–4 range. Minimum and maximum audible distance default to 8 and 100 studs, with ranges 0–1000 and 1–2000. Maximum must be at least minimum. Repeat interval is shown only for Repeat playback. Specific Assets supports at most 32 selected triggers.

Paint Audio, Paint Bucket, Follow Collision, Select Trigger Assets, and Snap & Lock to Asset preserve existing attachment, collision-following, trail, picker, category, search, and validation behavior. Sound import commands are routed from [SFX/README.md](../../SFX/README.md).

## Motion

Motion operates on the current world selection. Automatic Rotation supports Local or World axis space, Continuous or Swing mode, axis components from −1 to 1, speed from 1–360 degrees/second, swing angle from 1–360 degrees when applicable, and pause from 0–3600 seconds. Motion Path supports enabled state, speed from 1–60 studs/second, endpoint pause from 0–10 seconds, Maintain Orientation, and Face Movement.

Paths contain 2–32 waypoints. Preserve dragging, selection, visualization, closed-loop detection, open-path traversal, preview/stop, disable/remove, and waypoint validation. Automatic rotation and motion preview do not change authored geometry or create a second physics system.

Source/tests use `WorldMotion`, `WorldSound`, `WorldSoundBlocks`, `WorldEditorScene`, and the corresponding editor, world-object, sound, and native Studio checks.

## Tool defaults and transaction lifecycle

Sound Block and Paint Audio are catalog asset types with separate placement behavior. Paint Audio creates trails on queryable collision surfaces; bucket fills connected surfaces. Follow Collision is a Sound Block move preference, and affects duplication. Finish commits a non-empty trail; Escape restores the draft on cancel. Editor previews use the sound catalog and clear on exit or selection change.

Effect picker supports category/search, assign, preview and close. The target picker adds/removes up to 32 eligible placed assets. The current defaults are empty effect, Always, Loop, InverseTapered, Tanks, Block. Repeat interval only appears for Repeat; specific target selection only for Specific. Preserve the documented numeric limits, min/max ordering, unavailable clip feedback and preview stop. Snap & Lock can use an existing snap target or request a viewport parent. Detach preserves the current pose.

Add/remove spin (initial local +Y, 30°/s, zero pause; Swing starts at 90°). Continuous pause is after a turn. Swing pause is at each end. Motion Path uses Draw/Edit/Finish with preview/stop, remove path, enable, orientation, and waypoint add/select/drag/numeric edit/delete. While drawing, clicking the first waypoint can close an eligible path and dragging either end of a closed path keeps closure. Numeric waypoint fields are world coordinates, stored relative to the object. Preview can follow attached children or the selected sound object's moving parent.
