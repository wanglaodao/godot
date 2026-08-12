class_name StageData
extends Resource

## 舞台数据:名称 + 固定画布尺寸(宽 × 高)+ 四类地图图层列表 + 瓦片集元数据 + 演员实例。
## @export 使字段可被 ResourceSaver 序列化(与 EpisodeData 同一模式)。
## 设计说明:舞台固定拥有四类图层(地面/墙体/装饰/前景),_init 中预建 4 个空图层,
## 保证 UI(SubViewport 内 4 个 TileMapLayer)与数据模型一一对应、始终一致;
## 反序列化时 _init 先跑、随后 @export 属性整体被存档值覆盖,不会产生重复图层。
## 素材归属( ):瓦片集(tilesets)为分镜级素材存于本类(当前 UI 绑定
## StageData, 单舞台语义足够);演员素材库(actor_definitions)已上移
## EpisodeData(跨分镜),本类只保留演员实例(actors)。

const DEFAULT_WIDTH := 1920.0
const DEFAULT_HEIGHT := 1080.0

@export var stage_name: String = "舞台"
@export var width: float = DEFAULT_WIDTH
@export var height: float = DEFAULT_HEIGHT
@export var layers: Array[MapLayerData] = []
## 本分镜导入的瓦片集元数据列表( 起为 TilesetAssetData 而非 TileSet:
## TileSet 含 ImageTexture 无法可靠随 .tres 序列化,纹理按 image_path 落盘重建)。
@export var tilesets: Array[TilesetAssetData] = []
## 本舞台上的演员实例列表(位置/缩放/翻转/层级,见 ActorInstanceData)。
@export var actors: Array[ActorInstanceData] = []


func _init() -> void:
	layers.append(MapLayerData.create(MapLayerData.TYPE_GROUND))
	layers.append(MapLayerData.create(MapLayerData.TYPE_WALL))
	layers.append(MapLayerData.create(MapLayerData.TYPE_DECOR))
	layers.append(MapLayerData.create(MapLayerData.TYPE_FOREGROUND))
