extends SceneTree

## 行为验证(持久化扩展):
## 完整闭环:导入瓦片集 → 画地图(地面/墙体两层,含擦除)→ 导入两个演员 →
## 摆放(一前一后,含翻转/缩放)→ 保存 → 全新会话重新加载 → 深比较
## (各层瓦片数据 PackedByteArray 相等、演员位置/翻转/缩放/顺序相等、
## 素材库列表相等、纹理按尺寸重建)→ 加载后绘制功能可用 → 新建舞台保留素材库
## 清空实例。结束后清理 episode.tres、assets 目录与临时图片,保证工作树干净。

const SAVE_PATH := "user://episode.tres"
const ASSETS_DIR := "user://assets"
const TMP_TILESET_IMAGE := "user://test_persist_tileset.png"
const TMP_ACTOR_A_IMAGE := "user://test_persist_actor_a.png"
const TMP_ACTOR_B_IMAGE := "user://test_persist_actor_b.png"

const STAGE_VP := "RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox"
const STAGE_ROOT := "RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot"
const MAPS_INNER := "RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionMaps/SectionMapsBody/SectionMapsInner"
const ACTORS_INNER := "RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionActors/SectionActorsBody/SectionActorsInner"

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_cleanup()
	await _run_persistence_loop()
	_cleanup()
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


func _make_image(width: int, height: int, color: Color) -> Image:
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image


func _cleanup() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	_remove_tree_recursive(ProjectSettings.globalize_path(ASSETS_DIR))
	for tmp_path in [TMP_TILESET_IMAGE, TMP_ACTOR_A_IMAGE, TMP_ACTOR_B_IMAGE]:
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))


func _remove_tree_recursive(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for entry in dir.get_directories():
		_remove_tree_recursive(path + "/" + entry)
	for entry in dir.get_files():
		dir.remove(entry)
	DirAccess.remove_absolute(path)


func _run_persistence_loop() -> void:
	print("== persistence round trip ==")
	var tile_image := _make_image(64, 64, Color(0.25, 0.5, 0.75))
	var actor_a_image := _make_image(64, 128, Color(0.6, 0.3, 0.5))
	var actor_b_image := _make_image(48, 96, Color(0.3, 0.6, 0.4))
	_check(tile_image.save_png(TMP_TILESET_IMAGE) == OK, "save temp tileset png")
	_check(actor_a_image.save_png(TMP_ACTOR_A_IMAGE) == OK, "save temp actor A png")
	_check(actor_b_image.save_png(TMP_ACTOR_B_IMAGE) == OK, "save temp actor B png")

	# ---- 会话 1:导入、绘制、摆演员、保存 ----
	var scene: Control = load("res://addons/manju_director/ui/main_screen.tscn").instantiate()
	root.add_child(scene)
	await process_frame

	# 导入瓦片集(真实导入流程:预置待导入图片与瓦片尺寸,触发「确定」)。
	scene._pending_import_image = Image.load_from_file(TMP_TILESET_IMAGE)
	scene._pending_import_name = "地面瓦片.png"
	scene.tile_width_spin.value = 32.0
	scene.tile_height_spin.value = 32.0
	scene._on_tileset_size_confirmed()
	_check(scene._current_tileset != null and scene.stage.tilesets.size() == 1,
		"tileset imported (metadata in stage.tilesets)")

	# 画地图:地面 (2,3) 与 (4,5),擦除 (4,5);墙体 (7,2)。
	var ground: TileMapLayer = scene.get_node(STAGE_ROOT + "/LayerGround")
	var wall: TileMapLayer = scene.get_node(STAGE_ROOT + "/LayerWall")
	scene._paint_cell(Vector2i(2, 3))
	scene._paint_cell(Vector2i(4, 5))
	scene._last_paint_cell = Vector2i(-1, -1)
	scene._erase_cell(Vector2i(4, 5))
	scene._on_layer_select_pressed(scene.stage.layers[1])
	scene._paint_cell(Vector2i(7, 2))
	var source_id: int = scene._current_source_id
	_check(ground.get_cell_source_id(Vector2i(2, 3)) == source_id, "ground cell painted")
	_check(ground.get_cell_source_id(Vector2i(4, 5)) == -1, "ground cell erased")
	_check(wall.get_cell_source_id(Vector2i(7, 2)) == source_id, "wall cell painted")

	# 导入两个演员并摆放(一前一后,含翻转/缩放)。
	scene._on_actor_file_selected(ProjectSettings.globalize_path(TMP_ACTOR_A_IMAGE))
	scene._on_actor_file_selected(ProjectSettings.globalize_path(TMP_ACTOR_B_IMAGE))
	_check(scene.episode.actor_definitions.size() == 2, "2 actor definitions imported (episode-level)")
	var def_a: ActorDefinition = scene.episode.actor_definitions[0]
	var def_b: ActorDefinition = scene.episode.actor_definitions[1]
	var back: ActorInstanceData = scene.create_actor_instance(def_a, Vector2(600, 500))
	var front: ActorInstanceData = scene.create_actor_instance(def_b, Vector2(620, 560))
	back.flip_h = true
	back.scale = Vector2(1.5, 1.5)
	front.flip_v = true
	front.scale = Vector2(0.8, 0.8)
	scene.apply_actor_transform(back)
	scene.apply_actor_transform(front)
	_check(scene.stage.actors.size() == 2, "2 actor instances on stage")

	# 保存。
	var save_button: Button = scene.get_node("RootLayout/RootVBox/Toolbar/SaveButton")
	save_button.pressed.emit()
	_check(save_button.text == "已保存", "save feedback 已保存")
	_check(ResourceLoader.exists(SAVE_PATH), "episode.tres written")
	_check(FileAccess.file_exists("user://assets/tiles/地面瓦片.png"), "tileset png persisted")
	_check(FileAccess.file_exists("user://assets/actors/test_persist_actor_a.png"), "actor A png persisted")
	_check(FileAccess.file_exists("user://assets/actors/test_persist_actor_b.png"), "actor B png persisted")

	# 快照保存后的状态(与加载后深比较)。
	var saved_stage_size := Vector2(scene.stage.width, scene.stage.height)
	var saved_layer_data: Array = []
	var saved_layer_names: Array = []
	for layer in scene.stage.layers:
		saved_layer_data.append(layer.tile_data)
		saved_layer_names.append(layer.layer_name)
	_check(not saved_layer_data[0].is_empty(), "ground layer tile_data written on save")
	_check(not saved_layer_data[1].is_empty(), "wall layer tile_data written on save")
	_check(saved_layer_data[2].is_empty() and saved_layer_data[3].is_empty(), "empty layers stay empty")
	var saved_actors: Array = []
	for data in scene.stage.actors:
		saved_actors.append([
			data.definition.actor_name, data.position, data.scale, data.flip_h, data.flip_v])
	var saved_library: Array = []
	for definition in scene.episode.actor_definitions:
		saved_library.append([definition.actor_name, definition.texture.get_size()])
	var saved_actor_image_paths := [def_a.image_path, def_b.image_path]
	_check(saved_actor_image_paths[0] == "user://assets/actors/test_persist_actor_a.png"
		and saved_actor_image_paths[1] == "user://assets/actors/test_persist_actor_b.png",
		"actor image_path metadata written")
	_check(scene.stage.tilesets[0].image_path == "user://assets/tiles/地面瓦片.png",
		"tileset image_path metadata written")

	# ---- 会话 2:全新实例加载 ----
	scene.queue_free()
	await process_frame
	var scene2: Control = load("res://addons/manju_director/ui/main_screen.tscn").instantiate()
	root.add_child(scene2)
	await process_frame

	var load_button: Button = scene2.get_node("RootLayout/RootVBox/Toolbar/LoadButton")
	var load_confirm_popup: Popup = scene2.get_node("LoadConfirmPopup")
	load_button.pressed.emit()
	_check(load_confirm_popup.visible, "load shows overwrite confirmation popup")
	var load_cancel_button: Button = scene2.get_node("LoadConfirmPopup/LoadConfirmVBox/LoadConfirmButtons/LoadCancelButton")
	load_cancel_button.pressed.emit()
	_check(not load_confirm_popup.visible and scene2.episode.stage == null,
		"load cancel aborts without touching episode")
	load_button.pressed.emit()
	var load_confirm_button: Button = scene2.get_node("LoadConfirmPopup/LoadConfirmVBox/LoadConfirmButtons/LoadConfirmButton")
	load_confirm_button.pressed.emit()
	_check(load_button.text == "已加载", "load feedback 已加载")

	# ---- 深比较:舞台数据 ----
	var stage2: StageData = scene2.episode.stage
	_check(stage2 != null, "loaded episode restores stage")
	_check(Vector2(stage2.width, stage2.height) == saved_stage_size, "stage size matches")
	_check(stage2.layers.size() == 4, "stage layers restored (no duplication)")
	for i in 4:
		_check(stage2.layers[i].layer_name == saved_layer_names[i], "layer %d name matches" % i)
		_check(stage2.layers[i].tile_data == saved_layer_data[i],
			"layer %d tile_data PackedByteArray identical" % i)

	# ---- 深比较:瓦片渲染与绘制可用 ----
	var ground2: TileMapLayer = scene2.get_node(STAGE_ROOT + "/LayerGround")
	var wall2: TileMapLayer = scene2.get_node(STAGE_ROOT + "/LayerWall")
	var source_id2: int = scene2._current_source_id
	_check(stage2.tilesets.size() == 1, "tileset metadata restored")
	var asset: TilesetAssetData = stage2.tilesets[0]
	_check(asset.asset_name == "地面瓦片.png", "tileset asset name matches")
	_check(asset.image_path == "user://assets/tiles/地面瓦片.png", "tileset asset path matches")
	_check(asset.tile_width == 32 and asset.tile_height == 32, "tile size metadata matches")
	_check(scene2._current_tileset != null
		and scene2._current_tileset.get_tile_size() == Vector2i(32, 32),
		"tileset rebuilt with tile_size 32x32 (coordinate math preserved)")
	_check(ground2.tile_set == scene2._current_tileset, "layers reassigned rebuilt tileset")
	_check(ground2.get_cell_source_id(Vector2i(2, 3)) == source_id2, "ground cell restored")
	_check(ground2.get_cell_source_id(Vector2i(4, 5)) == -1, "erased ground cell stays erased")
	_check(wall2.get_cell_source_id(Vector2i(7, 2)) == source_id2, "wall cell restored")
	_check(wall2.get_cell_source_id(Vector2i(7, 3)) == -1, "unpainted wall cell empty")
	var tileset_list: VBoxContainer = scene2.get_node(MAPS_INNER + "/SectionTilesetList")
	_check(tileset_list.get_child_count() == 1 and (tileset_list.get_child(0) as Button).text == "地面瓦片.png",
		"tileset list refreshed after load")
	_check(scene2.get_node(MAPS_INNER + "/TilePickerBox").visible
		and scene2.get_node(MAPS_INNER + "/TilePickerBox/TileGrid").get_child_count() == 4,
		"tile picker grid rebuilt after load")
	scene2._paint_cell(Vector2i(10, 12))
	_check(ground2.get_cell_source_id(Vector2i(10, 12)) == source_id2,
		"painting still works after load (painted cell (10,12))")

	# ---- 深比较:演员实例 ----
	_check(stage2.actors.size() == 2, "actor instances restored")
	for i in 2:
		var data: ActorInstanceData = stage2.actors[i]
		var saved: Array = saved_actors[i]
		_check(data.definition.actor_name == saved[0], "actor %d name matches" % i)
		_check(data.position.is_equal_approx(saved[1]), "actor %d position matches" % i)
		_check(data.scale.is_equal_approx(saved[2]), "actor %d scale matches" % i)
		_check(data.flip_h == saved[3], "actor %d flip_h matches" % i)
		_check(data.flip_v == saved[4], "actor %d flip_v matches" % i)
	_check(scene2._actor_sprite_by_data.size() == 2, "actor sprites rebuilt")
	var back2: ActorInstanceData = stage2.actors[0]
	var front2: ActorInstanceData = stage2.actors[1]
	var back_sprite: Sprite2D = scene2._actor_sprite_by_data[back2]
	var front_sprite: Sprite2D = scene2._actor_sprite_by_data[front2]
	_check(back_sprite.texture != null and back_sprite.flip_h and back_sprite.scale.is_equal_approx(Vector2(1.5, 1.5)),
		"back actor sprite rebuilt with flip/scale")
	_check(front_sprite.position.is_equal_approx(front2.position), "front actor sprite position matches")
	_check(front2.position.y > back2.position.y, "front actor y > back actor y (occlusion order kept)")
	_check(scene2._actor_at_stage_pos(Vector2(620, 560)) == front2,
		"overlap point picks front actor after load (y-sort)")

	# ---- 深比较:演员素材库 ----
	_check(scene2.episode.actor_definitions.size() == 2, "actor library restored")
	for i in 2:
		var definition: ActorDefinition = scene2.episode.actor_definitions[i]
		_check(definition.actor_name == saved_library[i][0], "library actor %d name matches" % i)
		_check(definition.texture != null and definition.texture.get_size() == saved_library[i][1],
			"library actor %d texture rebuilt with same size" % i)
	_check(stage2.actors[0].definition == scene2.episode.actor_definitions[0]
		and stage2.actors[1].definition == scene2.episode.actor_definitions[1],
		"instance definitions share library objects after load")
	var actors_list: VBoxContainer = scene2.get_node(ACTORS_INNER + "/ActorList")
	_check(actors_list.get_child_count() == 2, "actor library list refreshed after load")
	_check(stage2.layers[1].tile_data == saved_layer_data[1], "wall tile_data still identical after painting")

	# ---- 新建舞台:保留素材库、清空实例 ----
	var new_button: Button = scene2.get_node(STAGE_VP + "/StageToolbar/StageNewButton")
	new_button.pressed.emit()
	var confirm_button: Button = scene2.get_node("StageSettingsPopup/PopupVBox/PopupButtons/ConfirmButton")
	confirm_button.pressed.emit()
	await process_frame
	_check(scene2.episode.actor_definitions.size() == 2, "new stage keeps actor library")
	_check(scene2.stage.actors.is_empty() and scene2._actor_sprite_by_data.is_empty(),
		"new stage clears actor instances and sprites")
	_check(actors_list.get_child_count() == 2 and not scene2.get_node(ACTORS_INNER + "/ActorEmptyLabel").visible,
		"actor library list survives new stage")

	scene2.queue_free()
	await process_frame
	await process_frame
