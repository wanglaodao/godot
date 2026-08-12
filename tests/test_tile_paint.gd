extends SceneTree

## 行为验证:
## 1) TilesetFactory:小图片(64×64)存临时 png → 重新加载 → 建 TileSet(32×32,4 瓦片),
##    断言 atlas source 存在、tile_size 正确、4 个格子全部存在、非法输入返回 null;
## 2) 原始 TileMapLayer 单元格操作:set_cell → get_cell_source_id → 擦除(-1);
## 3) 主界面绘制流程:走真实导入流程(_on_tileset_size_confirmed)建瓦片集并选中 →
##    模拟左键点击/拖动绘制 → 断言 get_cell_source_id → 右键擦除 → 未选瓦片时提示 →
##    新建舞台清空瓦片集状态。

const TMP_IMAGE_PATH := "user://test_tileset_source.png"
const STAGE_VP := "RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox"
const STAGE_ROOT := "RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot"
const MAPS_INNER := "RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionMaps/SectionMapsBody/SectionMapsInner"

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_tileset_factory()
	_test_raw_tilemap_cells()
	await _test_main_screen_painting()
	if _failures.is_empty():
		print("PASS: all assertions passed")
		quit(0)
	else:
		for f in _failures:
			print("FAIL: " + f)
		quit(1)


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("ok: " + msg)


func _make_test_image(width: int, height: int) -> Image:
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.25, 0.5, 0.75))
	return image


func _test_tileset_factory() -> void:
	print("== tileset factory (import logic) ==")
	var image := _make_test_image(64, 64)
	var err := image.save_png(TMP_IMAGE_PATH)
	_check(err == OK, "save temp png (err=%d)" % err)
	var reloaded := Image.load_from_file(TMP_IMAGE_PATH)
	_check(reloaded != null and not reloaded.is_empty(), "Image.load_from_file reloaded png")
	_check(reloaded.get_width() == 64 and reloaded.get_height() == 64, "reloaded size 64x64")

	var tileset := TilesetFactory.create_from_image(reloaded, 32, 32)
	_check(tileset != null, "create_from_image(64x64, 32) returns TileSet")
	if tileset != null:
		_check(tileset.get_tile_size() == Vector2i(32, 32), "tile_size == 32x32")
		_check(tileset.get_source_count() == 1, "tileset has 1 source")
		var source: TileSetSource = tileset.get_source(tileset.get_source_id(0))
		_check(source != null and source is TileSetAtlasSource, "source is TileSetAtlasSource")
		if source is TileSetAtlasSource:
			var atlas := source as TileSetAtlasSource
			_check(atlas.get_tiles_count() == 4, "atlas has 4 tiles after create_tile grid")
			_check(atlas.has_tile(Vector2i(0, 0)), "tile (0,0) exists")
			_check(atlas.has_tile(Vector2i(1, 0)), "tile (1,0) exists")
			_check(atlas.has_tile(Vector2i(0, 1)), "tile (0,1) exists")
			_check(atlas.has_tile(Vector2i(1, 1)), "tile (1,1) exists")
			_check(atlas.get_texture() != null, "atlas texture assigned")

	_check(TilesetFactory.create_from_image(reloaded, 128, 128) == null, "tile size > image -> null")
	_check(TilesetFactory.create_from_image(reloaded, 0, 32) == null, "zero tile width -> null")
	_check(TilesetFactory.create_from_image(Image.new(), 32, 32) == null, "empty image -> null")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_IMAGE_PATH))


func _test_raw_tilemap_cells() -> void:
	print("== raw TileMapLayer cell ops ==")
	var tileset := TilesetFactory.create_from_image(_make_test_image(64, 64), 32, 32)
	var layer := TileMapLayer.new()
	layer.tile_set = tileset
	var source_id := tileset.get_source_id(0)
	layer.set_cell(Vector2i(5, 3), source_id, Vector2i(1, 0))
	_check(layer.get_cell_source_id(Vector2i(5, 3)) == source_id, "set_cell then get_cell_source_id matches")
	_check(layer.get_cell_atlas_coords(Vector2i(5, 3)) == Vector2i(1, 0), "get_cell_atlas_coords matches")
	layer.set_cell(Vector2i(5, 3), -1)
	_check(layer.get_cell_source_id(Vector2i(5, 3)) == -1, "erase with -1 -> get_cell_source_id == -1")
	layer.free()


func _test_main_screen_painting() -> void:
	print("== main screen painting flow ==")
	var scene: Control = load("res://addons/manju_director/ui/main_screen.tscn").instantiate()
	root.add_child(scene)
	await process_frame

	var container: SubViewportContainer = scene.get_node(STAGE_VP + "/StageViewportWrap/StageViewportContainer")
	var ground: TileMapLayer = scene.get_node(STAGE_ROOT + "/LayerGround")
	var hint_label: Label = scene.get_node(STAGE_VP + "/StageToolbar/StageHintLabel")
	var tileset_list: VBoxContainer = scene.get_node(MAPS_INNER + "/SectionTilesetList")
	_check(container.size.x > 0 and container.size.y > 0, "stage container has size (viewport laid out)")
	_check(scene.get_node(MAPS_INNER + "/ImportTilesetButton") != null, "导入瓦片集 button exists")
	_check(scene.get_node("TilesetFileDialog").title == "选择瓦片图片", "FileDialog title == 选择瓦片图片")
	_check(not scene.get_node(MAPS_INNER + "/TilePickerBox").visible, "tile picker hidden before import")

	# 走真实导入流程:预置待导入图片与瓦片尺寸,触发「确定」。
	var import_image := _make_test_image(64, 64)
	scene._pending_import_image = import_image
	scene._pending_import_name = "测试瓦片.png"
	scene.tile_width_spin.value = 32.0
	scene.tile_height_spin.value = 32.0
	scene._on_tileset_size_confirmed()

	_check(scene._current_tileset != null, "import flow builds and selects a tileset")
	_check(scene.stage.tilesets.size() == 1, "imported tileset stored in stage.tilesets")
	_check(ground.tile_set == scene._current_tileset, "import assigns tileset to ground layer")
	_check(tileset_list.get_child_count() == 1 and (tileset_list.get_child(0) as Button).text == "测试瓦片.png",
		"tileset list shows imported entry with filename")
	_check(scene.get_node(MAPS_INNER + "/TilePickerBox").visible, "tile picker visible after import")
	_check(scene.get_node(MAPS_INNER + "/TilePickerBox/TileGrid").get_child_count() == 4, "tile grid shows 4 tiles")
	_check(scene._current_atlas_coords == Vector2i.ZERO, "first tile auto-selected")
	_check(hint_label.text == "已导入瓦片集:测试瓦片.png", "import hint shown")

	var source_id: int = scene._current_source_id
	var click_pos := container.size * Vector2(0.3, 0.25)
	var expected_cell := Vector2i(
		int(floor(click_pos.x * scene.stage.width / container.size.x / 32.0)),
		int(floor(click_pos.y * scene.stage.height / container.size.y / 32.0)))

	var left_press := InputEventMouseButton.new()
	left_press.button_index = MOUSE_BUTTON_LEFT
	left_press.pressed = true
	left_press.position = click_pos
	container.gui_input.emit(left_press)
	_check(ground.get_cell_source_id(expected_cell) == source_id,
		"left click painted cell %s (source %d)" % [expected_cell, source_id])

	var drag_pos := container.size * Vector2(0.5, 0.5)
	var drag_cell := Vector2i(
		int(floor(drag_pos.x * scene.stage.width / container.size.x / 32.0)),
		int(floor(drag_pos.y * scene.stage.height / container.size.y / 32.0)))
	var motion := InputEventMouseMotion.new()
	motion.position = drag_pos
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	container.gui_input.emit(motion)
	_check(ground.get_cell_source_id(drag_cell) == source_id, "left drag painted cell %s" % drag_cell)
	_check(ground.get_cell_source_id(expected_cell) == source_id, "original cell untouched by drag")

	var right_press := InputEventMouseButton.new()
	right_press.button_index = MOUSE_BUTTON_RIGHT
	right_press.pressed = true
	right_press.position = click_pos
	container.gui_input.emit(right_press)
	_check(ground.get_cell_source_id(expected_cell) == -1, "right click erased cell %s" % expected_cell)
	_check(ground.get_cell_source_id(drag_cell) == source_id, "erase only removed right-clicked cell")

	hint_label.text = ""
	scene._current_atlas_coords = Vector2i(-1, -1)
	var no_tile := InputEventMouseButton.new()
	no_tile.button_index = MOUSE_BUTTON_LEFT
	no_tile.pressed = true
	no_tile.position = container.size * Vector2(0.2, 0.2)
	container.gui_input.emit(no_tile)
	_check(hint_label.text == "请先选择瓦片", "hint 请先选择瓦片 shown when no tile selected")
	scene._current_atlas_coords = Vector2i.ZERO

	var new_button: Button = scene.get_node(STAGE_VP + "/StageToolbar/StageNewButton")
	new_button.pressed.emit()
	var confirm_button: Button = scene.get_node("StageSettingsPopup/PopupVBox/PopupButtons/ConfirmButton")
	confirm_button.pressed.emit()
	await process_frame
	_check(ground.tile_set == null, "new stage clears tileset from layers")
	_check(scene._current_tileset == null, "new stage clears current tileset")
	_check(not scene.get_node(MAPS_INNER + "/TilePickerBox").visible, "tile picker hidden after new stage")

	scene.queue_free()
	await process_frame
	await process_frame
