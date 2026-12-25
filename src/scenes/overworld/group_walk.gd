class_name GroupWalk
extends RefCounted
## What one enemy group did during a walk of the party, read from the events of the move, to be shown as the party
## marker walks: where it was, its notice meter and its mode after so many units walked by the party.

const _LEAD := 0.25 ## Its first step is shown over this many units walked, instead of as a jump.

var _path := PackedVector2Array()
var _path_walked := PackedFloat32Array()
var _meters := PackedFloat32Array()
var _meters_walked := PackedFloat32Array()
var _chases: Array[Dictionary] = [] ## Its chase_started and chase_ended events.
var _last_mode := EnemyMarch.Mode.CHASING ## After the walk. A group that was struck down was not on its way home.


## Object id -> GroupWalk, for every group that did something. `state` is the one after the move.
static func read(events: Array[Dictionary], state: OverworldState) -> Dictionary[int, GroupWalk]:
	var walks: Dictionary[int, GroupWalk] = {}
	for event in events:
		if event["type"] not in [OverworldState.EVENT_GROUP_MOVED, OverworldState.EVENT_GROUP_NOTICED,
				OverworldState.EVENT_CHASE_STARTED, OverworldState.EVENT_CHASE_ENDED]:
			continue
		var object_id: int = event["object_id"]
		if not walks.has(object_id):
			walks[object_id] = GroupWalk.new()
			if state.marches.has(object_id):
				walks[object_id]._last_mode = state.marches[object_id].mode
		walks[object_id]._add(event)
	return walks


func _add(event: Dictionary) -> void:
	match event["type"]:
		OverworldState.EVENT_GROUP_MOVED:
			_path = event["path"]
			_path_walked = event["walked"].duplicate()
			_path_walked[0] = maxf(0.0, _path_walked[0] - _LEAD)
		OverworldState.EVENT_GROUP_NOTICED:
			_meters = event["meters"]
			_meters_walked = event["walked"]
		_:
			_chases.append(event)


## For End Day, when the party stands still: the group is shown walking its own way evenly. Returns its length.
func use_own_length() -> float:
	var length := 0.0
	for i in _path.size():
		if i > 0:
			length += _path[i - 1].distance_to(_path[i])
		_path_walked[i] = length
	return length


func has_moved() -> bool:
	return _path.size() >= 2


func is_moving(walked: float) -> bool:
	return has_moved() and walked > _path_walked[0] and walked < _path_walked[-1]


func position_at(walked: float) -> Vector2:
	var at := _find(_path_walked, walked)
	return _path[floori(at)].lerp(_path[ceili(at)], at - floorf(at))


## The meter, or `unchanged` when it did not change during the walk.
func meter_at(walked: float, unchanged: float) -> float:
	if _meters.is_empty():
		return unchanged
	var at := _find(_meters_walked, walked)
	return lerpf(_meters[floori(at)], _meters[ceili(at)], at - floorf(at))


func mode_at(walked: float) -> EnemyMarch.Mode:
	if _chases.is_empty():
		var came_home := has_moved() and _last_mode == EnemyMarch.Mode.AT_HOME and walked < _path_walked[-1]
		return EnemyMarch.Mode.GOING_HOME if came_home else _last_mode
	var mode := EnemyMarch.Mode.AT_HOME if _chases[0]["type"] == OverworldState.EVENT_CHASE_STARTED else EnemyMarch.Mode.CHASING
	for event in _chases:
		if event["walked"] <= walked:
			mode = EnemyMarch.Mode.CHASING if event["type"] == OverworldState.EVENT_CHASE_STARTED else EnemyMarch.Mode.GOING_HOME
	return mode


## Where `walked` lies in a rising list, as an index with a fraction.
static func _find(list: PackedFloat32Array, walked: float) -> float:
	if walked <= list[0]:
		return 0.0
	for i in range(1, list.size()):
		if walked < list[i]:
			return i - 1 + (walked - list[i - 1]) / (list[i] - list[i - 1])
	return list.size() - 1
