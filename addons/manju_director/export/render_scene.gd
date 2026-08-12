class_name RenderScene
extends Node2D

## 导出渲染场景( ):以 `--episode=` 用户参数加载剧集存档,重建舞台,
## 由 Godot Movie Writer(`--write-movie out.png --fixed-fps N`)在固定帧率下
## 确定性逐帧渲染,输出 PNG 序列 + WAV。渲染逻辑与编辑预览同源
## (PlaybackController.compute_state),震动/动作视觉/字幕与 一致。
##
## 用法(命令由 ExportService.build_render_command 构造):
## godot --path <项目> res://addons/manju_director/export/render_scene.tscn \
## --write-movie out.png --fixed-fps 30 -- \
## --episode=user://episode.tres --preset=16_9 --fps=30
## 注意:导出进程必须窗口模式运行,`--headless` 下 dummy renderer 会让
## Movie Writer 崩溃(集成验收已核实)。
##
## 节点结构:RenderRoot(Node2D,本脚本) > Background(ColorRect 全屏深灰)
## + StageFit(Node2D,等比缩放居中) > StageContent(Node2D)
## > 四 TileMapLayer(LayerGround/Wall/Decor/Foreground)
## + Actors(Node2D,y_sort) + SubtitleBar(SubtitleOverlay)。

const SHAKE_SEED := 42
## 画布预设:16:9=1920×1080、9:16=1080×1920(导出时 stage 等比缩放 letterbox)。
const PRESETS := {
	"16_9": Vector2i(1920, 1080),
	"9_16": Vector2i(1080, 1920),
}
const DEFAULT_PRESET := "16_9"
## 字幕条高度(舞台底部安全区,占舞台高度比例)。
const SUBTITLE_BAR_HEIGHT_RATIO := 0.1

var _controller: PlaybackController = PlaybackController.new()
var _episode: EpisodeData
var _canvas_size := PRESETS[DEFAULT_PRESET]
## 导出帧率(--fps,默认 30);每帧固定推进时间 = 1/fps(见 frame_step 注释)。
var _fps := 30
var _step := 1.0 / 30.0
## 当前分镜已渲染帧数 / 应渲染帧数(ceil(时长×fps − 1e-6),整数计数驱动,
## 无浮点漂移)。
var _shot_frame := 0
var _shot_frames := 0
## 当前 StageContent 属于的分镜下标(-1 = 尚未构建)。分镜切换时舞台重建
## 推迟到下一分镜首帧渲染前,保证上一分镜计数的最后一帧仍按旧舞台绘制。
var _stage_shot := -1
var _stage_fit: Node2D
var _stage_content: Node2D
var _actors_root: Node2D
var _subtitle_bar: SubtitleOverlay
var _background: ColorRect
var _tilemap_by_type: Dictionary = {}
var _sprite_by_id: Dictionary = {}
## 当前分镜的舞台(用于 shot 切换重建)。
var _shot_index := 0
var _shot_time := 0.0


## 解析 `--` 之后的用户参数:`--episode=<路径> --preset=16_9|9_16 --fps=<N>`。
## 缺失的参数不出现在返回的字典中。
func parse_args() -> Dictionary:
	var result := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--episode="):
			result["episode"] = arg.substr("--episode=".length())
		elif arg.begins_with("--preset="):
			result["preset"] = arg.substr("--preset=".length())
		elif arg.begins_with("--fps="):
			result["fps"] = int(arg.substr("--fps=".length()))
	return result


func _ready() -> void:
	var args := parse_args()
	_canvas_size = PRESETS.get(args.get("preset", DEFAULT_PRESET), PRESETS[DEFAULT_PRESET])
	var fps: int = args.get("fps", 30)
	if fps > 0:
		_fps = fps
		_step = 1.0 / float(_fps)
	if args.has("episode") and ResourceLoader.exists(args["episode"]):
		_episode = ResourceLoader.load(args["episode"]) as EpisodeData
	if _episode == null:
		_episode = EpisodeData.new()
	elif _episode.shots.is_empty():
		print("警告:剧集没有分镜,不执行导出")
	# 存档中纹理按 image_path 落盘(与 main_screen 加载逻辑同源:Image → ImageTexture)。
	_rebuild_actor_definition_textures()
	_background = $Background
	_background.size = Vector2(_canvas_size)
	# 设置渲染尺寸:Movie Writer 按窗口/视口尺寸输出,须在首帧前完成(先窗口后视口,
	# headless 下窗口无实体,视口尺寸直接生效;有窗口时两者同步为画布尺寸)。
	DisplayServer.window_set_size(_canvas_size)
	get_viewport().size = Vector2(_canvas_size)
	_stage_fit = Node2D.new()
	_stage_fit.name = "StageFit"
	add_child(_stage_fit)
	if not _episode.shots.is_empty():
		_shot_frames = ceili(_controller.get_shot_duration(_episode.shots[0]) * _fps - 1e-6)
		_stage_shot = 0
	build_stage(_episode)


## 重建舞台根(StageFit,含背景之外的 StageContent 四图层/演员/字幕条),
## 按首分镜舞台尺寸计算 letterbox 等比缩放并居中。返回 StageFit。
## 无分镜时用空 StageData 构建,保证节点结构完整。
func build_stage(episode: EpisodeData) -> Node2D:
	var stage: StageData
	if not episode.shots.is_empty():
		stage = episode.shots[0].stage
	if stage == null:
		stage = StageData.new()
	_apply_fit(stage)
	_rebuild_stage_content(stage)
	return _stage_fit


## 推进一帧:每帧固定推进 _step(1/fps)并渲染当前分镜;分镜结束切下一
## 分镜(舞台重建推迟到下一分镜首帧渲染前,见 _stage_shot);全部分镜完成
## 返回 true(调用方应退出),否则 false。
## 帧数由整数计数驱动(每分镜 ceil(时长×fps) 帧):总帧数严格确定,等于
## sum(ceil(分镜时长×fps)),重复导出帧数一致。ceili 前减 1e-6 容差:
## 指令 start+duration 的浮点累加可得到 0.30000000000000004 这类略高于
## 整数的值(如 0.1+0.2),裸 ceili 会多计 1 帧(实测 0.3s@30fps 按 10 帧
## 而非 9 帧);容差 1e-6 远小于任意可达时长×fps 与整数的偏差,不影响
## 真正的非整数取整。
## 不用引擎 delta 推进时间:fixed-fps 模式的 delta 会补偿实时停滞
## (窗口创建/缩放期实测偏移至 0.0958~0.0992),会导致分镜边界跨帧漂移、
## 总帧数不确定(实测 3 秒 10fps 出 32 帧);浮点累加 0.1×10 ≈ 0.999… 的
## 误差也会让「时间>=时长」判断错位,故跨界用帧计数而非时间比较。
## 退出时序(引擎源码 main.cpp + 集成实测):_process 中 quit() 后,当前
## Main::iteration 仍会 draw + movie_writer->add_frame(捕获本帧)并返回
## 退出,不存在额外的「退出迭代」;越过末帧的那一帧渲染的即是最终状态
## (compute_state 对超出时长的时间按终点钳制)。
## 无分镜的空剧集保持空闲(不退出):让进程保持可观测状态,由导出侧校验拦截。
func frame_step(delta: float) -> bool:
	if _episode == null or _episode.shots.is_empty():
		return false
	if _shot_index >= _episode.shots.size():
		return true
	var shot: ShotData = _episode.shots[_shot_index]
	# 舞台重建推迟到本帧渲染前:引擎在 _process 返回后才 draw + add_frame,
	# 若在上一分镜计数的最后一帧内就重建,该帧画面会提前 1 帧显示下一
	# 分镜的初始内容(末分镜正确,因为它在最后一帧直接返回 true 不重建)。
	if _stage_shot != _shot_index:
		_apply_fit(shot.stage)
		_rebuild_stage_content(shot.stage)
		_stage_shot = _shot_index
	_shot_time += _step
	_render_frame(shot, _shot_time)
	_shot_frame += 1
	if _shot_frame >= _shot_frames:
		_shot_index += 1
		if _shot_index >= _episode.shots.size():
			return true
		_shot_time = 0.0
		_shot_frame = 0
		var next: ShotData = _episode.shots[_shot_index]
		_shot_frames = ceili(_controller.get_shot_duration(next) * _fps - 1e-6)
	return false


func _process(delta: float) -> void:
	if frame_step(delta):
		get_tree().quit()


## StageFit 等比缩放:scale = min(canvas_w/stage_w, canvas_h/stage_h),居中。
func _apply_fit(stage: StageData) -> void:
	var stage_w := stage.width if stage != null and stage.width > 0.0 else 1920.0
	var stage_h := stage.height if stage != null and stage.height > 0.0 else 1080.0
	var fit_scale := minf(float(_canvas_size.x) / stage_w, float(_canvas_size.y) / stage_h)
	_stage_fit.scale = Vector2(fit_scale, fit_scale)
	_stage_fit.position = Vector2(
		(float(_canvas_size.x) - stage_w * fit_scale) * 0.5,
		(float(_canvas_size.y) - stage_h * fit_scale) * 0.5)


## 重建 StageContent:释放旧的,按 stage 数据建四图层/演员/字幕条。
## 瓦片集从 TilesetAssetData.image_path 读图经 TilesetFactory 重建(与
## main_screen.rebuild_tileset_entries_from_assets 同源),瓦片数据写回各图层;
## 演员纹理已由 _rebuild_actor_definition_textures 恢复。
func _rebuild_stage_content(stage: StageData) -> void:
	if _stage_content != null:
		_stage_content.queue_free()
	_stage_content = Node2D.new()
	_stage_content.name = "StageContent"
	_stage_fit.add_child(_stage_content)
	_tilemap_by_type.clear()
	_sprite_by_id.clear()
	# 四类地图图层(地面/墙体/装饰/前景),顺序即绘制先后。
	for layer_type in [MapLayerData.TYPE_GROUND, MapLayerData.TYPE_WALL,
			MapLayerData.TYPE_DECOR, MapLayerData.TYPE_FOREGROUND]:
		var tilemap := TileMapLayer.new()
		tilemap.name = "Layer" + MapLayerData.type_display_name(layer_type)
		_stage_content.add_child(tilemap)
		_tilemap_by_type[layer_type] = tilemap
	# 瓦片集重建(取第一个可用瓦片集,与编辑器「全部图层统一设回该瓦片集」一致)。
	var tileset: TileSet = _rebuild_tileset(stage)
	for layer in stage.layers:
		var tilemap: TileMapLayer = _tilemap_by_type.get(layer.layer_type)
		if tilemap == null:
			continue
		if tileset != null:
			tilemap.tile_set = tileset
		tilemap.set_tile_map_data_from_array(layer.tile_data)
		tilemap.visible = layer.visible
	# 演员容器:y_sort 保证脚底靠下者遮挡靠上者(与编辑舞台同语义)。
	_actors_root = Node2D.new()
	_actors_root.name = "Actors"
	_actors_root.y_sort_enabled = true
	_stage_content.add_child(_actors_root)
	for actor in stage.actors:
		_create_actor_sprite(actor)
	# 字幕条:底部居中,半透明黑底(复用 SubtitleOverlay 组件)。
	_subtitle_bar = SubtitleOverlay.new()
	_subtitle_bar.name = "SubtitleBar"
	var bar_height := maxf(stage.height * SUBTITLE_BAR_HEIGHT_RATIO, 64.0)
	_subtitle_bar.position = Vector2(0.0, stage.height - bar_height)
	_subtitle_bar.size = Vector2(stage.width, bar_height)
	_stage_content.add_child(_subtitle_bar)


## 从 stage.tilesets(TilesetAssetData)重建运行时 TileSet;无可用瓦片集返回 null。
func _rebuild_tileset(stage: StageData) -> TileSet:
	for asset in stage.tilesets:
		if asset.image_path.is_empty():
			continue
		var image := Image.load_from_file(asset.image_path)
		if image == null or image.is_empty():
			continue
		var tileset := TilesetFactory.create_from_image(image, asset.tile_width, asset.tile_height)
		if tileset != null:
			return tileset
	return null


## 从 image_path 重建演员定义纹理(存档纹理不序列化,按路径读回)。
func _rebuild_actor_definition_textures() -> void:
	for definition in _episode.actor_definitions:
		if definition.image_path.is_empty():
			continue
		var image := Image.load_from_file(definition.image_path)
		if image == null or image.is_empty():
			continue
		definition.texture = ImageTexture.create_from_image(image)


## 为实例创建 Sprite2D(offset 应用脚底定位点,节点位置即脚底位置)。
## 防御:definition 缺失时跳过,不崩溃。
func _create_actor_sprite(data: ActorInstanceData) -> void:
	if data.definition == null:
		return
	var sprite := Sprite2D.new()
	sprite.texture = data.definition.texture
	sprite.offset = -data.definition.foot_offset
	sprite.position = data.position
	sprite.scale = data.scale
	sprite.flip_h = data.flip_h
	sprite.flip_v = data.flip_v
	_actors_root.add_child(sprite)
	_sprite_by_id[data.actor_id] = sprite


## 按 compute_state 结果渲染当前帧:演员位置(含攻击前移/受击后退沿面朝方向)、
## 水平翻转、动作视觉(scale/rotation)、镜头震动(仅 StageContent 位移)与字幕。
func _render_frame(shot: ShotData, time: float) -> void:
	var state := _controller.compute_state(shot, time)
	var actors: Dictionary = state["actors"]
	for data in shot.stage.actors:
		if not actors.has(data.actor_id):
			continue
		var actor_state: Dictionary = actors[data.actor_id]
		var sprite := _sprite_by_id.get(data.actor_id) as Sprite2D
		if sprite == null:
			continue
		var pos: Vector2 = actor_state["position"]
		var facing := -1.0 if actor_state["flip_h"] else 1.0
		pos.x += facing * (float(actor_state["attack_forward"]) - float(actor_state["knockback"]))
		sprite.position = pos
		sprite.flip_h = actor_state["flip_h"]
		var visual: Dictionary = _controller.animation_visual(
			actor_state["animation"], time, data.scale, 0.0)
		sprite.scale = visual["scale"]
		sprite.rotation = visual["rotation"]
	# 镜头震动:仅 shake>0 时用固定种子偏移 StageContent,否则还原原点。
	var shake: float = state["shake"]
	if shake > 0.0:
		_stage_content.position = _controller.shake_offset(SHAKE_SEED, shake, time)
	else:
		_stage_content.position = Vector2.ZERO
	# 字幕:subtitle 非空时显示(speaker 为原始 actor_id,映射为角色显示名;
	# 空说话者由 SubtitleOverlay 显示「旁白:」),否则隐藏。
	var subtitle: Variant = state["subtitle"]
	if subtitle != null:
		_subtitle_bar.show_subtitle(_actor_display_name(shot, subtitle["speaker"]), subtitle["text"])
	else:
		_subtitle_bar.hide_subtitle()


## actor_id → 角色显示名:优先取该分镜舞台上实例定义的 actor_name,缺定义
## 回退 actor_id;空 id 原样返回(由字幕条按旁白处理)。
func _actor_display_name(shot: ShotData, actor_id: String) -> String:
	if actor_id.is_empty():
		return actor_id
	for actor in shot.stage.actors:
		if actor.actor_id == actor_id:
			if actor.definition != null and not actor.definition.actor_name.is_empty():
				return actor.definition.actor_name
			return actor_id
	return actor_id
