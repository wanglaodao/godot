class_name TilesetFactory
extends RefCounted

## 从单张图片创建正方形网格 TileSet:瓦片数 = 图片尺寸按瓦片尺寸均分(columns × rows),
## 每个格子调用 TileSetAtlasSource.create_tile 生成瓦片。
## 参数无效(空图、瓦片尺寸 ≤ 0、图片放不下一个瓦片)时返回 null。
## UI 导入流程与自动化测试共用本函数,保证「导入瓦片集」逻辑只有一份。

static func create_from_image(image: Image, tile_width: int, tile_height: int) -> TileSet:
	if image == null or image.is_empty():
		return null
	if tile_width <= 0 or tile_height <= 0:
		return null
	var columns := int(image.get_width()) / tile_width
	var rows := int(image.get_height()) / tile_height
	if columns <= 0 or rows <= 0:
		return null
	var tileset := TileSet.new()
	tileset.set_tile_size(Vector2i(tile_width, tile_height))
	tileset.set_tile_shape(TileSet.TILE_SHAPE_SQUARE)
	var atlas := TileSetAtlasSource.new()
	atlas.set_texture(ImageTexture.create_from_image(image))
	atlas.set_texture_region_size(Vector2i(tile_width, tile_height))
	for y in rows:
		for x in columns:
			atlas.create_tile(Vector2i(x, y))
	tileset.add_source(atlas)
	return tileset
