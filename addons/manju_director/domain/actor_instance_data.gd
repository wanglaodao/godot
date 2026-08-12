class_name ActorInstanceData
extends Resource

## 舞台上的演员实例数据:引用哪个 ActorDefinition + 位置/缩放/翻转/层级。
## 直接引用 definition(Resource 引用,序列化最简,保存扩展 处理纹理落盘)。
## @export 使字段可被 ResourceSaver 序列化。

@export var definition: ActorDefinition
## 稳定标识(跨分镜/指令引用演员的依据)。 起导入/创建实例时由
## main_screen 生成("actor_%d" % 时间戳),旧档缺省的实例加载时按序补。
@export var actor_id: String = ""
@export var position: Vector2 = Vector2.ZERO
@export var scale: Vector2 = Vector2.ONE
@export var flip_h: bool = false
@export var flip_v: bool = false
## 层级:与 Y 排序的关系——演员统一挂在 y_sort_enabled 的容器下,
## 同 z_index(默认 0)时引擎按全局 Y 排序;手动抬高 z_index 可强制压在更前。
## MVP 属性面板不暴露此项,保持默认 0,遮挡完全由 Y 排序决定。
@export var z_index: int = 0
