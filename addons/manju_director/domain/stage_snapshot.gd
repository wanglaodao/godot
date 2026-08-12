class_name StageSnapshot
extends RefCounted

## 深复制 StageData 及其嵌套 Resource(图层/瓦片集元数据/演员实例)。
## 注意:函数名不能用 duplicate_deep——Godot 4.7 的 Resource 新增了内置
## duplicate_deep(mode: DeepDuplicateMode),会遮蔽同名用户静态函数
## (实测:经类名调用时报 "Invalid argument ... Resource.DeepDuplicateMode")。
static func duplicate_stage(stage: StageData) -> StageData:
	var copy: StageData = stage.duplicate(true)
	copy.layers = []
	for layer in stage.layers:
		copy.layers.append(layer.duplicate(true))
	copy.tilesets = []
	for ts in stage.tilesets:
		copy.tilesets.append(ts.duplicate(true))
	copy.actors = []
	for actor in stage.actors:
		copy.actors.append(actor.duplicate(true))
	return copy

## 深复制 ShotData(stage + commands)。
static func duplicate_shot(shot: ShotData) -> ShotData:
	var copy: ShotData = shot.duplicate(true)
	copy.stage = duplicate_stage(shot.stage) if shot.stage else null
	copy.commands = []
	for cmd in shot.commands:
		copy.commands.append(cmd.duplicate(true))
	return copy
