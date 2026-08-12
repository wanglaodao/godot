class_name ShotData
extends Resource

## 单个分镜的数据:名称 + 时长 + 独立舞台 + 指令列表。
## 起每分镜拥有自己的 StageData 与 CommandData 列表,
## 播放控制器从分镜初始快照重建舞台;旧档(无 stage/commands)加载时由
## _init 补齐默认值(与 StageData._init 预建 4 图层同一模式)。
## @export 使字段可被 ResourceSaver 序列化。

@export var shot_name: String = ""
@export var duration: float = 10.0
@export var stage: StageData
@export var commands: Array[CommandData] = []


func _init() -> void:
	if stage == null:
		stage = StageData.new()
