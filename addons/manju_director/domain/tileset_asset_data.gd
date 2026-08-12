class_name TilesetAssetData
extends Resource

## 瓦片集素材的持久化描述:显示名 + 落盘图片路径 + 瓦片宽高。
## TileSet 本身含 ImageTexture 纹理,无法可靠随 .tres 序列化( 实测:
## ImageTexture 虽能内联写入 .tres,但会以原始像素文本形式膨胀存档,且重建
## TileSet 坐标换算依赖 tile_size,故统一走「落盘 PNG + 路径元数据」方案):
## StageData.tilesets 存本元数据,运行时由 main_screen 按 image_path 读图,
## 经 TilesetFactory 重建 TileSet(保持 tile_size 一致,绘制坐标换算不变)。
## @export 使字段可被 ResourceSaver 序列化。

@export var asset_name: String = ""
## 源图落盘路径(user://assets/tiles/<名称>.png),保存时写入、加载时读回。
@export var image_path: String = ""
@export var tile_width: int = 32
@export var tile_height: int = 32
