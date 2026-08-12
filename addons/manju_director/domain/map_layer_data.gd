class_name MapLayerData
extends Resource

## 单个地图图层的数据:类型(地面/墙体/装饰/前景)、显示名、瓦片数据、显隐。
## tile_data 为 TileMapLayer.get_tile_map_data_as_array 的产物,瓦片绘制接入( )后填充;
## 本任务为空数组。@export 使字段可被 ResourceSaver 序列化。

const TYPE_GROUND := 0
const TYPE_WALL := 1
const TYPE_DECOR := 2
const TYPE_FOREGROUND := 3

const TYPE_DISPLAY_NAMES := {
	TYPE_GROUND: "地面",
	TYPE_WALL: "墙体",
	TYPE_DECOR: "装饰",
	TYPE_FOREGROUND: "前景",
}

@export var layer_type: int = TYPE_GROUND
@export var layer_name: String = "地面"
@export var tile_data: PackedByteArray = PackedByteArray()
@export var visible: bool = true


## 类型 -> 用户可见名称(产品术语:地图图层)。
static func type_display_name(type: int) -> String:
	return TYPE_DISPLAY_NAMES.get(type, "未知")


## 按类型创建图层并同步显示名(保证类型与名称一致)。
static func create(type: int) -> MapLayerData:
	var layer := MapLayerData.new()
	layer.layer_type = type
	layer.layer_name = type_display_name(type)
	return layer
