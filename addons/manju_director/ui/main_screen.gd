@tool
extends Control

## 漫剧导演台主工作区根节点。
## 布局全部由容器节点完成:顶部工具栏、左侧素材库、中间舞台、右侧属性设置、
## 底部(分镜列表 / 指令时间轴 / 播放控制)。窗口缩放时容器自动重新布局,
## 不重叠、不溢出。
## 接入:新建分镜(追加 ShotData)、保存(ResourceSaver 写 .tres)、
## 加载(ResourceLoader 读回并刷新分镜列表)。撤销/预览/导出保持 disabled。
## 接入:固定尺寸舞台 + 四类地图图层。数据模型驱动:
## 左侧「地图」分区按 StageData.layers 动态生成图层行(单选当前图层 + 显隐勾选),
## 中间舞台视口内固定放置 4 个 TileMapLayer(地面/墙体/装饰/前景)与之对应;
## 工具条「新建舞台」弹窗输入宽高后创建全新 StageData,并同步 SubViewport 分辨率。
## 接入:瓦片集导入与地图绘制。素材库「地图」分区提供
## 「导入瓦片集」(FileDialog 选图 → 弹窗输瓦片宽高 → TilesetFactory 建 TileSet),
## 导入后显示瓦片集列表(可选中)与瓦片选择网格(每瓦片一个按钮);
## 舞台上左键按下/拖动在「当前图层」绘制当前瓦片,右键按下/拖动擦除,
## 鼠标坐标经容器缩放换算回舞台坐标再取整为瓦片坐标。
## 接入:演员系统。素材库「演员」分区「导入演员」
## (FileDialog 选图 → ActorDefinition,名称=文件名去扩展名)与可拖拽条目;
## 条目拖到舞台容器(StageDropTarget)在 drop 位置创建 ActorInstanceData + Sprite2D。
## 舞台工具条「选择/绘制」模式切换:绘制模式(默认)保留 左绘右擦;
## 选择模式下左键点选/拖动演员(含 Y 排序遮挡:StageActors 容器 y_sort_enabled,
## 同 z_index 下引擎按全局 Y 排序,脚底靠下者遮挡靠上者),点空白取消选中。
## 右侧属性面板编辑位置/缩放/翻转,「删除演员」按钮或键盘 Delete 删除。
## 接入:持久化扩展。保存时把各图层瓦片数据(tile_map_data_as_array)
## 写入 MapLayerData.tile_data,瓦片集/演员纹理落盘为 user://assets/ 下 PNG 并记录
## image_path 元数据;加载时按路径重建 ImageTexture 与 TileSet(经 TilesetFactory,
## tile_size 一致保证绘制坐标换算不变),恢复瓦片数据、演员素材库与实例并全量刷新 UI。
## 素材归属调整:演员素材库(ActorDefinition)上移至 EpisodeData(跨分镜共用),
## 「新建舞台」清空演员实例但保留素材库;瓦片集元数据留在 StageData(分镜级素材)。
## 接入:指令时间轴。底部时间轴区含播放头滑块 + 时间标签
## (「当前:X.X 秒 / 总长:Y.Y 秒」)、「添加指令」菜单(等待/移动/转向/播放动作)
## 与排序后的指令列表(选中显示属性表单,行内删除按钮或 Delete 键删除);
## 右侧「属性设置」面板按指令类型显示开始时间/演员/持续时间/目标坐标/
## 水平翻转/动作选项,表单值变更即写回 CommandData(撤销在 接入,
## 写回统一经 _on_command_prop_changed 方法);
## 拖动播放头用 PlaybackController.compute_state 即时预览舞台
## (位置/翻转/动作视觉,仅预览不写数据);无演员时添加指令提示
## 「请先在舞台上摆放演员」。
## 接入:播放控制与撤销/重做。播放/暂停/停止/从头播放按钮
## 启用:播放从当前播放头位置按 _process(delta) 推进,到分镜总时长自动停止
## 并保持末尾画面;暂停冻结;停止回 0 秒并恢复初始画面;从头播放回 0 并立即
## 播放;拖动播放头时若正在播放则暂停并退出播放态(拖动定位属预览,不入栈)。
## 撤销/重做覆盖分镜增删改排与指令增删改(按对象引用记录,不按数组下标,
## refresh_shot_commands_list 会原地重排 commands);播放头/选择/模式切换
## 不入撤销栈;加载后清空撤销历史;撤销/重做按钮可用态由 has_undo/has_redo
## 驱动(监听 UndoRedo.version_changed)。预览/导出保持 disabled( )。
## 接入:字幕条 + 对白 + 打斗组合模板。舞台视口外包一层
## StageViewportWrap(Control),底部叠加 SubtitleOverlay 字幕条;「添加指令」
## 菜单新增「添加对白」(id 4,按字符数估算时长)与「添加打斗组合」(id 5,
## 弹 FightComboPopup 选攻击方/受击方/开始时间,单 undo action 生成
## attack/take_hit/play_sound/camera_shake 4 条指令);舞台预览应用
## attack_forward/knockback 位移(沿面朝方向)、镜头震动偏移(固定种子 42
## 确定性)与 say 字幕(subtitle 非空时显示,空说话者显示「旁白:文本」)。
## 接入:指令属性表单按类型补专属控件——对白(说话者下拉
## 含「旁白」+ 文本多行输入 + 持续时间)、受击(后退距离)、镜头震动(强度)、
## 音效占位(只读提示「音频由后期剪辑添加」);_apply_command_prop 支持
## text/knockback/intensity/sound_name/sound_path 写回;指令摘要全部中文。
## 接入:导出弹窗 + 异步进度 + 字幕安全区。工具栏「导出」
## 启用:弹窗选画布预设(16:9/9:16)与帧率(24/25/30)后启动独立 Godot 渲染
## 进程(GUI 版 exe,窗口模式——headless + Movie Writer 首帧崩溃,见
## EXPORT_GODOT_EXE 注释),每 0.2s 轮询输出目录 PNG 帧数推进进度条;
## 渲染结束且检测到 FFmpeg 时异步合成 MP4,否则保留 PNG 序列 + WAV;
## 可取消(保留已生成帧)。舞台工具条「显示字幕安全区」开关控制底部 15%
## 处的浅色参考线(仅编辑器预览,不进入导出)。

## 剧集数据保存路径(user:// 为项目用户数据目录,避免污染项目仓库)。
const SAVE_PATH := "user://episode.tres"
## 瓦片集纹理与演员纹理的落盘目录(保存时写入,加载时按 image_path 读回重建)。
const ASSETS_TILES_DIR := "user://assets/tiles"
const ASSETS_ACTORS_DIR := "user://assets/actors"
const BUTTON_FEEDBACK_SECONDS := 1.5
## 擦除用的无效瓦片源 id。Godot 4.7 的 TileSet 没有 INVALID_SOURCE 常量
## (实测 get_constant_list 无此项),官方擦除写法即 set_cell(coords, -1)。
const INVALID_SOURCE_ID := -1
const TILE_DEFAULT_SIZE := 32
const TILE_PICKER_ICON_SIZE := 44
const TILE_GRID_MAX_COLUMNS := 8
## 舞台操作模式:绘制(默认,左键画瓦片/右键擦除)与选择(点选/拖动演员)。
const STAGE_MODE_DRAW := 0
const STAGE_MODE_SELECT := 1
## 素材库演员条目脚本(按钮,含拖拽数据)。
const ACTOR_ENTRY_SCRIPT := preload("res://addons/manju_director/ui/actor_library_entry.gd")
## 选中演员的立绘色调(轻微蓝白提亮,作为选中反馈)。
const SELECTED_ACTOR_TINT := Color(0.75, 0.88, 1.0)
## 镜头震动固定种子( ):同一时间恒同偏移,确定性预览。
const SHAKE_SEED := 42
## 打斗组合模板固定参数( ):attack 0.5s@t、take_hit 0.3s@t+0.1s 后退 60、
## play_sound 0.5s@t 音效名「打斗音效」、camera_shake 0.3s@t+0.1s 强度 12。
const COMBO_ATTACK_DURATION := 0.5
const COMBO_HIT_DURATION := 0.3
const COMBO_SOUND_DURATION := 0.5
const COMBO_SHAKE_DURATION := 0.3
const COMBO_HIT_DELAY := 0.1
const COMBO_KNOCKBACK := 60.0
const COMBO_SOUND_NAME := "打斗音效"
const COMBO_SHAKE_INTENSITY := 12.0
## 对白说话者下拉中的「旁白」选项( ):旁白 say 的 actor_id 为空串。
const NARRATOR_NAME := "旁白"
## 导出渲染进程( ):必须使用 GUI 版 Godot 窗口模式运行——headless +
## Movie Writer 在首帧抓屏时崩溃(dummy 渲染器 null 纹理, 实测)。
const EXPORT_GODOT_EXE := "C:/Program Files/Godot/Godot_v4.7-stable_win64.exe"
## 导出进度轮询间隔(秒):渲染期间每 0.2s 统计一次输出目录 PNG 帧数。
const EXPORT_POLL_INTERVAL := 0.2
## 导出输出文件名(不含扩展):PNGWAV writer 输出 <名>%08d.png + <名>.wav。
const EXPORT_OUT_BASE := "episode"
## 字幕安全区参考线锚点高度(底部 15% 处,即 top 锚点 0.85,仅预览)。
const SAFE_AREA_TOP_RATIO := 0.85

var episode: EpisodeData = EpisodeData.new()
var stage: StageData = StageData.new()

var new_shot_button: Button
var save_button: Button
var load_button: Button
var undo_button: Button
var redo_button: Button
var shots_list: ItemList
var shots_empty: Label
var copy_shot_button: Button
var rename_shot_button: Button
var move_up_button: Button
var move_down_button: Button
var delete_shot_button: Button
var rename_shot_popup: Popup
var rename_line_edit: LineEdit
var rename_confirm_button: Button
var rename_cancel_button: Button
var delete_shot_popup: Popup
var delete_shot_hint: Label
var delete_confirm_button: Button
var delete_cancel_button: Button

## 指令时间轴( ):播放头滑块 + 时间标签 + 添加指令菜单 + 指令列表。
var playhead_slider: HSlider
var time_label: Label
var add_command_menu: MenuButton
var timeline_empty: Label
var command_list: VBoxContainer
## 指令属性表单(右侧「属性设置」面板,与演员属性共用同一面板)。
var command_props_box: VBoxContainer
var command_start_row: HBoxContainer
var command_actor_row: HBoxContainer
var command_duration_row: HBoxContainer
var command_target_x_row: HBoxContainer
var command_target_y_row: HBoxContainer
var command_flip_row: HBoxContainer
var command_anim_row: HBoxContainer
var command_start_spin: SpinBox
var command_actor_option: OptionButton
var command_duration_spin: SpinBox
var command_target_x_spin: SpinBox
var command_target_y_spin: SpinBox
var command_flip_check: CheckButton
var command_anim_option: OptionButton
var command_delete_button: Button
## 指令专属表单行( ):对白文本多行输入、受击后退距离、镜头震动强度、
## 音效占位只读提示。
var command_say_text_row: HBoxContainer
var command_say_text_edit: TextEdit
var command_knockback_row: HBoxContainer
var command_knockback_spin: SpinBox
var command_intensity_row: HBoxContainer
var command_intensity_spin: SpinBox
var command_sound_hint_row: HBoxContainer
## 播放控制( ):播放/暂停/停止/从头播放按钮。
var play_button: Button
var pause_button: Button
var stop_button: Button
var restart_button: Button
## 字幕条与打斗组合弹窗( ):底部字幕叠加层 + 组合模板弹窗。
var subtitle_overlay: SubtitleOverlay
var fight_combo_popup: FightComboPopup
## 导出与字幕安全区( ):导出按钮/弹窗、ffmpeg 可用性、异步渲染进程状态。
var export_button: Button
var export_popup: ExportPopup
var safe_area_check: CheckButton
var _safe_area_line: ColorRect
## AI 剧本弹窗( ):工具栏按钮与弹窗引用(接线见 _ready 末尾)。
var ai_button: Button
var ai_popup: AiPopup
## ffmpeg 检测结果(弹窗打开时检测一次,影响 MP4 合成提示)。
var _ffmpeg_available: bool = false
## 是否正在导出(渲染或 MP4 合成阶段),期间导出按钮与「开始导出」禁用。
var _exporting: bool = false
## 当前渲染/合成进程 pid(-1 表示无)。
var _export_pid: int = -1
## 导出阶段:"render" 渲染帧序列 / "compose" ffmpeg 合成 MP4。
var _export_stage: String = ""
## 本次导出是否尝试过 MP4 合成(合成失败时提示真实原因而非误报未装 ffmpeg)。
var _compose_attempted: bool = false
## 导出设置与进度状态(输出前缀 = 输出目录 + EXPORT_OUT_BASE)。
var _export_fps: int = 30
var _export_total_frames: int = 0
var _export_dir: String = ""
var _export_out_prefix: String = ""
## 本次导出是否使用了 9:16 临时项目副本(收尾/取消时清理)。
var _export_vertical_project: bool = false
var _export_poll_timer: Timer

var stage_size_label: Label
var stage_layer_label: Label
var stage_new_button: Button
var stage_viewport_container: StageDropTarget
var stage_viewport_wrap: Control
var stage_viewport: SubViewport
var stage_root: Node2D
var stage_background: ColorRect
var stage_settings_popup: Popup
var stage_width_spin: SpinBox
var stage_height_spin: SpinBox
var stage_confirm_button: Button
var stage_cancel_button: Button
var stage_hint_label: Label
var maps_list: VBoxContainer
var import_tileset_button: Button
var tileset_file_dialog: FileDialog
var tile_size_popup: Popup
var tile_width_spin: SpinBox
var tile_height_spin: SpinBox
var tileset_list: VBoxContainer
var tile_picker_box: VBoxContainer
var tile_grid: GridContainer

var mode_toggle_button: Button
var stage_actors: Node2D
var import_actor_button: Button
var actor_file_dialog: FileDialog
var actors_list: VBoxContainer
var actors_empty: Label
var actor_props_box: VBoxContainer
var actor_props_name: Label
var actor_props_pos_x: SpinBox
var actor_props_pos_y: SpinBox
var actor_props_scale_x: SpinBox
var actor_props_scale_y: SpinBox
var actor_props_flip_h: CheckButton
var actor_props_flip_v: CheckButton
var actor_props_delete: Button
var properties_placeholder: Label

## MapLayerData.layer_type -> 舞台视口内的 TileMapLayer 节点。
var _tilemap_by_type: Dictionary = {}
## 「地图」分区图层选择按钮的共用按钮组(单选高亮)。
var _layer_button_group: ButtonGroup
## 当前编辑图层类型(仅 UI 状态,不随 StageData 持久化)。
var _current_layer_type: int = MapLayerData.TYPE_GROUND

## 已导入瓦片集条目(仅内存态):{"name": 显示名, "tileset": TileSet,
## "image": 源图, "asset": TilesetAssetData 元数据}。
## image 单独留存用于生成瓦片选择网格的小图;TileSet 不入 StageData
## (StageData.tilesets 只存可序列化的 TilesetAssetData 元数据)。
var _tileset_entries: Array[Dictionary] = []
## 分镜级瓦片集运行时条目的按舞台缓存( ,投影切换用):
## StageData 实例 -> Array[Dictionary](与 _tileset_entries 同构)。
## 切换分镜时优先取本缓存,未保存的瓦片集(无 image_path)也能在切换后继续编辑;
## 仅 UI 状态,不随项目数据持久化。
var _tileset_entries_cache: Dictionary = {}
## 当前绘制瓦片集及其 Atlas 源 id、当前选中瓦片格、上次输入提示的瓦片尺寸。
var _current_tileset: TileSet
var _current_source_id: int = -1
var _current_atlas_coords: Vector2i = Vector2i(-1, -1)
var _last_tile_size := Vector2i(TILE_DEFAULT_SIZE, TILE_DEFAULT_SIZE)
## 瓦片选择按钮共用按钮组。
var _tile_button_group: ButtonGroup
## 瓦片集列表条目按钮共用按钮组。
var _tileset_button_group: ButtonGroup
## 导入流程的中间态:已选图片在等待弹窗确认瓦片尺寸。
var _pending_import_image: Image
var _pending_import_name: String
## 舞台绘制状态:当前按下的鼠标键(-1 表示未按下)与上次绘制的瓦片格(拖动去重)。
var _paint_button: int = -1
var _last_paint_cell := Vector2i(-1, -1)
## 当前舞台操作模式(绘制/选择),绘制为默认,保证 行为不变。
var _stage_mode: int = STAGE_MODE_DRAW
## 当前选中演员实例与其实例数据 → Sprite2D 的映射(节点生命周期由本界面管理)。
var _selected_actor: ActorInstanceData
var _actor_sprite_by_data: Dictionary = {}
## 选择模式拖动状态:按下时记录演员位置与鼠标的偏移。
var _dragging_actor: bool = false
var _drag_actor_offset := Vector2.ZERO
## 属性面板回写防递归:程序性刷新 SpinBox/CheckButton 时置位,跳过 value_changed。
var _updating_props: bool = false

## 指令时间轴状态( ):播放头当前位置(秒)与选中指令。
## 拖动播放头仅做即时预览(compute_state),不写数据、不入撤销栈( )。
var _playhead_time: float = 0.0
var _selected_command: CommandData
var _playback_controller: PlaybackController = PlaybackController.new()
## 播放控制状态( ):是否正在播放(由 _process 推进播放头)。
var _playback_active: bool = false
## 撤销/重做历史(可注入):编辑器环境懒解析 EditorUndoRedoManager 主历史
## (get_history_undo_redo(INVALID_HISTORY) 在 4.7.1 实际返回 null,见报告),
## 取不到时自建 UndoRedo.new();测试注入独立实例。
var undo_redo: UndoRedo
## 指令列表条目选择按钮共用按钮组(单选高亮,与图层/瓦片集按钮同模式)。
var _command_button_group: ButtonGroup = ButtonGroup.new()

## 各按钮首次反馈前记录的原始文字,用于 1.5 秒后恢复。
## 只在首次反馈时捕获一次:若每次点击都从当前文字取原标题,
## 快速连点时第二次会把反馈文字(如「已保存」)误当成原标题,导致恢复后卡住。
var _button_original_texts: Dictionary = {}


func _ready() -> void:
	new_shot_button = $RootLayout/RootVBox/Toolbar/NewShotButton
	save_button = $RootLayout/RootVBox/Toolbar/SaveButton
	load_button = $RootLayout/RootVBox/Toolbar/LoadButton
	undo_button = $RootLayout/RootVBox/Toolbar/UndoButton
	redo_button = $RootLayout/RootVBox/Toolbar/RedoButton
	shots_list = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/ShotsColumn/ShotsList
	shots_empty = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/ShotsColumn/ShotsEmpty
	copy_shot_button = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/ShotsColumn/ShotButtons/CopyShotButton
	rename_shot_button = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/ShotsColumn/ShotButtons/RenameShotButton
	move_up_button = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/ShotsColumn/ShotButtons/MoveUpButton
	move_down_button = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/ShotsColumn/ShotButtons/MoveDownButton
	delete_shot_button = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/ShotsColumn/ShotButtons/DeleteShotButton
	rename_shot_popup = $RenameShotPopup
	rename_line_edit = $RenameShotPopup/RenameVBox/RenameLineEdit
	rename_confirm_button = $RenameShotPopup/RenameVBox/RenameButtons/RenameConfirmButton
	rename_cancel_button = $RenameShotPopup/RenameVBox/RenameButtons/RenameCancelButton
	delete_shot_popup = $DeleteShotPopup
	delete_shot_hint = $DeleteShotPopup/DeleteVBox/DeleteShotHint
	delete_confirm_button = $DeleteShotPopup/DeleteVBox/DeleteButtons/DeleteConfirmButton
	delete_cancel_button = $DeleteShotPopup/DeleteVBox/DeleteButtons/DeleteCancelButton
	new_shot_button.pressed.connect(_on_new_shot_pressed)
	save_button.pressed.connect(_on_save_pressed)
	load_button.pressed.connect(_on_load_pressed)
	undo_button.pressed.connect(undo_action)
	redo_button.pressed.connect(redo_action)
	copy_shot_button.pressed.connect(_on_copy_shot_pressed)
	rename_shot_button.pressed.connect(_on_rename_shot_pressed)
	move_up_button.pressed.connect(_on_move_shot_up_pressed)
	move_down_button.pressed.connect(_on_move_shot_down_pressed)
	delete_shot_button.pressed.connect(_on_delete_shot_pressed)
	rename_confirm_button.pressed.connect(_on_rename_confirmed)
	rename_cancel_button.pressed.connect(_on_rename_cancel_pressed)
	delete_confirm_button.pressed.connect(_on_delete_confirmed)
	delete_cancel_button.pressed.connect(_on_delete_cancel_pressed)
	# 点击分镜列表条目即切换当前分镜(舞台投影切换到该分镜自己的 stage)。
	shots_list.item_selected.connect(select_shot)
	# 指令时间轴( ):播放头滑块、添加指令菜单、指令列表。
	playhead_slider = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/TimelineColumn/PlayheadRow/PlayheadSlider
	time_label = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/TimelineColumn/PlayheadRow/TimeLabel
	add_command_menu = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/TimelineColumn/AddCommandMenu
	timeline_empty = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/TimelineColumn/TimelineEmpty
	command_list = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/TimelineColumn/CommandList
	command_props_box = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox
	command_start_row = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandStartRow
	command_actor_row = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandActorRow
	command_duration_row = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandDurationRow
	command_target_x_row = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandTargetXRow
	command_target_y_row = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandTargetYRow
	command_flip_row = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandFlipRow
	command_anim_row = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandAnimRow
	command_start_spin = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandStartRow/CommandStartSpin
	command_actor_option = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandActorRow/CommandActorOption
	command_duration_spin = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandDurationRow/CommandDurationSpin
	command_target_x_spin = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandTargetXRow/CommandTargetXSpin
	command_target_y_spin = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandTargetYRow/CommandTargetYSpin
	command_flip_check = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandFlipRow/CommandFlipCheck
	command_anim_option = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandAnimRow/CommandAnimOption
	command_say_text_row = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandSayTextRow
	command_say_text_edit = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandSayTextRow/CommandSayTextEdit
	command_knockback_row = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandKnockbackRow
	command_knockback_spin = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandKnockbackRow/CommandKnockbackSpin
	command_intensity_row = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandIntensityRow
	command_intensity_spin = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandIntensityRow/CommandIntensitySpin
	command_sound_hint_row = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandSoundHintRow
	command_delete_button = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/CommandPropsBox/CommandDeleteButton
	playhead_slider.value_changed.connect(_on_playhead_changed)
	var command_menu := add_command_menu.get_popup()
	command_menu.add_item("添加等待", 0)
	command_menu.add_item("添加移动", 1)
	command_menu.add_item("添加转向", 2)
	command_menu.add_item("添加播放动作", 3)
	command_menu.add_item("添加对白", 4)
	command_menu.add_item("添加打斗组合", 5)
	command_menu.id_pressed.connect(_on_add_command_menu_id_pressed)
	fight_combo_popup = $FightComboPopup
	# 注意:combo_confirmed 是脚本附加信号,用字符串 connect 避免类缓存成员解析
	# 不一致导致的 "Invalid access to property or key" 运行时错误(与 actor_dropped 同因)。
	fight_combo_popup.connect("combo_confirmed", _on_fight_combo_confirmed)
	command_start_spin.value_changed.connect(_on_command_start_changed)
	command_actor_option.item_selected.connect(_on_command_actor_selected)
	command_duration_spin.value_changed.connect(_on_command_duration_changed)
	command_target_x_spin.value_changed.connect(_on_command_target_x_changed)
	command_target_y_spin.value_changed.connect(_on_command_target_y_changed)
	command_flip_check.toggled.connect(_on_command_flip_toggled)
	command_anim_option.item_selected.connect(_on_command_anim_selected)
	command_say_text_edit.text_changed.connect(_on_command_say_text_changed)
	command_knockback_spin.value_changed.connect(_on_command_knockback_changed)
	command_intensity_spin.value_changed.connect(_on_command_intensity_changed)
	command_delete_button.pressed.connect(_delete_selected_command)
	playhead_slider.drag_started.connect(_on_playhead_drag_started)
	refresh_shots_list()

	stage_size_label = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageToolbar/StageSizeLabel
	stage_layer_label = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageToolbar/StageLayerLabel
	stage_new_button = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageToolbar/StageNewButton
	stage_viewport_container = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/StageViewportContainer
	stage_viewport_wrap = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap
	stage_viewport = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/StageViewportContainer/StageViewport
	stage_root = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot
	stage_background = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot/StageBackground
	subtitle_overlay = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/SubtitleOverlay
	stage_settings_popup = $StageSettingsPopup
	stage_width_spin = $StageSettingsPopup/PopupVBox/WidthRow/WidthSpin
	stage_height_spin = $StageSettingsPopup/PopupVBox/HeightRow/HeightSpin
	stage_confirm_button = $StageSettingsPopup/PopupVBox/PopupButtons/ConfirmButton
	stage_cancel_button = $StageSettingsPopup/PopupVBox/PopupButtons/CancelButton
	stage_hint_label = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageToolbar/StageHintLabel
	maps_list = $RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionMaps/SectionMapsBody/SectionMapsInner/SectionMapsList
	import_tileset_button = $RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionMaps/SectionMapsBody/SectionMapsInner/ImportTilesetButton
	tileset_file_dialog = $TilesetFileDialog
	tile_size_popup = $TileSizePopup
	tile_width_spin = $TileSizePopup/SizePopupVBox/TileWidthRow/TileWidthSpin
	tile_height_spin = $TileSizePopup/SizePopupVBox/TileHeightRow/TileHeightSpin
	tileset_list = $RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionMaps/SectionMapsBody/SectionMapsInner/SectionTilesetList
	tile_picker_box = $RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionMaps/SectionMapsBody/SectionMapsInner/TilePickerBox
	tile_grid = $RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionMaps/SectionMapsBody/SectionMapsInner/TilePickerBox/TileGrid
	mode_toggle_button = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageToolbar/ModeToggleButton
	stage_actors = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot/StageActors
	import_actor_button = $RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionActors/SectionActorsBody/SectionActorsInner/ImportActorButton
	actor_file_dialog = $ActorFileDialog
	actors_list = $RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionActors/SectionActorsBody/SectionActorsInner/ActorList
	actors_empty = $RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionActors/SectionActorsBody/SectionActorsInner/ActorEmptyLabel
	actor_props_box = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/ActorPropsBox
	actor_props_name = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/ActorPropsBox/ActorPropsName
	actor_props_pos_x = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/ActorPropsBox/ActorPropsPosXRow/PosXSpin
	actor_props_pos_y = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/ActorPropsBox/ActorPropsPosYRow/PosYSpin
	actor_props_scale_x = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/ActorPropsBox/ActorPropsScaleXRow/ScaleXSpin
	actor_props_scale_y = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/ActorPropsBox/ActorPropsScaleYRow/ScaleYSpin
	actor_props_flip_h = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/ActorPropsBox/ActorPropsFlipRow/FlipHCheck
	actor_props_flip_v = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/ActorPropsBox/ActorPropsFlipRow/FlipVCheck
	actor_props_delete = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/ActorPropsBox/ActorPropsDeleteButton
	properties_placeholder = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox/PropertiesPlaceholder

	_tilemap_by_type = {
		MapLayerData.TYPE_GROUND: $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot/LayerGround,
		MapLayerData.TYPE_WALL: $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot/LayerWall,
		MapLayerData.TYPE_DECOR: $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot/LayerDecor,
		MapLayerData.TYPE_FOREGROUND: $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot/LayerForeground,
	}
	_layer_button_group = ButtonGroup.new()
	_layer_button_group.allow_unpress = false
	_tile_button_group = ButtonGroup.new()
	_tile_button_group.allow_unpress = false
	_tileset_button_group = ButtonGroup.new()
	_tileset_button_group.allow_unpress = false

	stage_new_button.pressed.connect(_on_stage_new_pressed)
	stage_confirm_button.pressed.connect(_on_stage_create_confirmed)
	stage_cancel_button.pressed.connect(_on_stage_cancel_pressed)
	stage_viewport.size_changed.connect(_sync_stage_scale)
	import_tileset_button.pressed.connect(_on_import_tileset_pressed)
	tileset_file_dialog.file_selected.connect(_on_tileset_file_selected)
	$TileSizePopup/SizePopupVBox/SizePopupButtons/SizeConfirmButton.pressed.connect(_on_tileset_size_confirmed)
	$TileSizePopup/SizePopupVBox/SizePopupButtons/SizeCancelButton.pressed.connect(_on_tileset_size_cancel_pressed)
	$LoadConfirmPopup/LoadConfirmVBox/LoadConfirmButtons/LoadConfirmButton.pressed.connect(_on_load_confirmed)
	$LoadConfirmPopup/LoadConfirmVBox/LoadConfirmButtons/LoadCancelButton.pressed.connect(_on_load_cancel_pressed)
	stage_viewport_container.gui_input.connect(_on_stage_gui_input)
	# 注意:actor_dropped 是脚本附加信号,用字符串 connect 避免类缓存成员解析
	# 不一致导致的 "Invalid access to property or key" 运行时错误。
	stage_viewport_container.connect("actor_dropped", _on_actor_dropped)
	mode_toggle_button.pressed.connect(_on_mode_toggle_pressed)
	import_actor_button.pressed.connect(_on_import_actor_pressed)
	actor_file_dialog.file_selected.connect(_on_actor_file_selected)
	actor_props_pos_x.value_changed.connect(_on_actor_props_pos_x_changed)
	actor_props_pos_y.value_changed.connect(_on_actor_props_pos_y_changed)
	actor_props_scale_x.value_changed.connect(_on_actor_props_scale_x_changed)
	actor_props_scale_y.value_changed.connect(_on_actor_props_scale_y_changed)
	actor_props_flip_h.toggled.connect(_on_actor_props_flip_h_toggled)
	actor_props_flip_v.toggled.connect(_on_actor_props_flip_v_toggled)
	actor_props_delete.pressed.connect(_delete_selected_actor)
	# Y 排序:StageActors 下所有演员同 z_index(默认 0),引擎按全局 Y 排序,
	# 脚底靠下(屏幕下方)者遮挡靠上者;演员挂在此容器下即获得前后遮挡。
	stage_actors.y_sort_enabled = true
	refresh_actor_list()
	update_props_panel()
	refresh_stage_ui()
	refresh_shot_commands_list()
	# 播放控制( ):播放/暂停/停止/从头播放。
	play_button = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/PlaybackColumn/PlaybackButtons/PlayButton
	pause_button = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/PlaybackColumn/PlaybackButtons/PauseButton
	stop_button = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/PlaybackColumn/PlaybackButtons/StopButton
	restart_button = $RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/PlaybackColumn/PlaybackButtons/RestartButton
	play_button.pressed.connect(_start_playback)
	pause_button.pressed.connect(_pause_playback)
	stop_button.pressed.connect(_stop_playback)
	restart_button.pressed.connect(_restart_playback)
	# 撤销/重做( ):历史懒解析(首次撤销操作时创建),按钮初始不可用。
	_refresh_undo_redo_buttons()
	# 导出与字幕安全区( ):导出按钮启用,弹窗信号接线,安全区参考线。
	export_button = $RootLayout/RootVBox/Toolbar/ExportButton
	export_button.pressed.connect(_on_export_pressed)
	export_popup = $ExportPopup
	# 注意:export_started/export_finished 是脚本附加信号,用字符串 connect
	# 避免类缓存成员解析不一致导致的运行时错误(与 combo_confirmed 同因)。
	export_popup.connect("export_started", _on_export_started)
	export_popup.connect("export_finished", _on_export_finished)
	export_popup.connect("cancel_requested", _on_export_cancel_pressed)
	safe_area_check = $RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/SafeAreaRow/SafeAreaCheck
	safe_area_check.toggled.connect(_on_safe_area_toggled)
	_create_safe_area_line()
	# AI 剧本弹窗( ):按钮接线与 apply_requested 确认回调。
	ai_button = $RootLayout/RootVBox/Toolbar/AiButton
	ai_button.pressed.connect(_on_ai_pressed)
	ai_popup = $AiPopup
	# 注意:apply_requested 是脚本附加信号,用字符串 connect 避免类缓存成员
	# 解析不一致导致的运行时错误(与 combo_confirmed 同因)。
	ai_popup.connect("apply_requested", _on_ai_apply_requested)


## 「新建分镜」:深复制当前选中分镜(无选中取最后一个;无分镜则新建空白)。
## 起分镜携带独立舞台与指令,新建沿用当前内容,便于连续编排;
## 追加入撤销栈( ,undo 移除该分镜)。
func _on_new_shot_pressed() -> void:
	_append_shot_undoable(_build_new_shot(), "新建分镜")


## 构建新分镜(深复制当前选中分镜;空列表时继承当前投影 stage)。
func _build_new_shot() -> ShotData:
	var new_shot: ShotData
	if episode.shots.is_empty():
		new_shot = ShotData.new()
 # 空列表时仍可能已通过「新建舞台」构建了舞台(stage 无分镜可挂);
 # 让新分镜继承当前投影 stage,保住先建舞台后建分镜的流程。
		new_shot.stage = stage
	else:
		var source_idx := _selected_shot_index()
		if source_idx < 0:
			source_idx = episode.shots.size() - 1
		new_shot = StageSnapshot.duplicate_shot(episode.shots[source_idx])
		_seed_tileset_cache_for_copy(new_shot, episode.shots[source_idx])
	new_shot.shot_name = "分镜 %d" % (episode.shots.size() + 1)
	return new_shot


## 追加分镜入撤销栈:do 追加并选中,undo 移除(按快照时的下标与对象引用)。
## 播放期间拒绝新建/复制(分镜与舞台数据播放中不可写)。
func _append_shot_undoable(shot: ShotData, action_name: String) -> void:
	if _playback_active:
		_show_stage_hint("播放中不可编辑")
		return
	var index := episode.shots.size()
	var ur := _resolve_undo_redo()
	ur.create_action(action_name, UndoRedo.MERGE_DISABLE)
	ur.add_do_method(_do_append_shot.bind(shot))
	ur.add_undo_method(_remove_shot_at.bind(index))
	ur.commit_action()
	_refresh_undo_redo_buttons()


func _do_append_shot(shot: ShotData) -> void:
	episode.shots.append(shot)
	refresh_shots_list()
	select_shot(episode.shots.size() - 1)


## 撤销「追加分镜」:按追加时下标移除该分镜并选中相邻分镜。
## 允许恢复真实前态(空分镜列表:列表显示「暂无分镜」占位、指令列表显示
## 「暂无指令」、舞台投影保持原状——新建分镜时该 stage 与投影为同一对象)。
func _remove_shot_at(index: int) -> void:
	if index < 0 or index >= episode.shots.size():
		return
	episode.shots.remove_at(index)
	refresh_shots_list()
	if episode.shots.is_empty():
		_selected_command = null
		refresh_shot_commands_list()
		return
	select_shot(mini(index, episode.shots.size() - 1))


## 撤销「删除分镜」:按下标(越界钳到最后)重新插入被删分镜并选中相邻分镜。
func _undo_remove_shot(index: int, shot: ShotData) -> void:
	episode.shots.insert(mini(index, episode.shots.size()), shot)
	refresh_shots_list()
	select_shot(mini(index, episode.shots.size() - 1))


## 「保存」:把当前内存状态完整落盘(与导出共用 _save_episode_to_disk)。
## 任一环节失败均反馈「保存失败」。
func _on_save_pressed() -> void:
	if _save_episode_to_disk() != OK:
		_show_button_feedback(save_button, "保存失败")
		return
	_show_button_feedback(save_button, "已保存")


## 把当前内存状态完整落盘(保存按钮与导出共用同一代码路径):
## 1) 落盘瓦片数据与瓦片集/演员纹理(assets 目录);2) 同步 stage 后连同
## 素材库写 episode.tres。返回首个错误,全部成功返回 OK。
func _save_episode_to_disk() -> Error:
	var err := _persist_stage_assets()
	if err != OK:
		return err
	episode.stage = stage
	return ResourceSaver.save(episode, SAVE_PATH)


## 「加载」:加载会覆盖当前未保存内容(舞台/地图/演员),先弹确认框,
## 用户确认后才读回 EpisodeData 重建舞台(尺寸/图层/瓦片集/瓦片数据/演员实例)、
## 恢复演员素材库,并全量刷新 UI(图层列表、瓦片集列表、演员列表、分镜列表)。
func _on_load_pressed() -> void:
	if not ResourceLoader.exists(SAVE_PATH):
		_show_button_feedback(load_button, "暂无存档")
		return
	$LoadConfirmPopup.popup_centered(Vector2i(360, 160))


## 加载确认弹窗「确定」:执行加载并反馈结果。
func _on_load_confirmed() -> void:
	$LoadConfirmPopup.hide()
	var loaded: EpisodeData = ResourceLoader.load(SAVE_PATH)
	if loaded == null:
		_show_button_feedback(load_button, "加载失败")
		return
	episode = loaded
	restore_episode_state()
	_show_button_feedback(load_button, "已加载")


## 加载确认弹窗「取消」:放弃加载,保留当前内容。
func _on_load_cancel_pressed() -> void:
	$LoadConfirmPopup.hide()


## ---- 持久化( )----

## 保存前把当前舞台内容落盘:
## 1) 各图层 TileMapLayer 瓦片数据 → MapLayerData.tile_data;
## 2) 瓦片集源图 → user://assets/tiles/ 并写回元数据 image_path;
## 3) 演员素材纹理 → user://assets/actors/ 并写回 image_path。
## 返回首个错误,全部成功返回 OK。
func _persist_stage_assets() -> Error:
	for layer in stage.layers:
		var tilemap: TileMapLayer = _tilemap_by_type.get(layer.layer_type)
		if tilemap != null:
			layer.tile_data = tilemap.get_tile_map_data_as_array()
	var err := _persist_tileset_images()
	if err != OK:
		return err
	return _persist_actor_images()


## 瓦片集源图落盘(Image.save_png;重名自动加 _1/_2 后缀避免互相覆盖)。
func _persist_tileset_images() -> Error:
	var mk_err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ASSETS_TILES_DIR))
	if mk_err != OK:
		return mk_err
	var used_names: Dictionary = {}
	for entry in _tileset_entries:
		var image: Image = entry.image
		if image == null or image.is_empty():
			continue
		var file_name := _unique_png_name(entry.name.get_basename(), used_names)
		var path := ASSETS_TILES_DIR + "/" + file_name
		var err := image.save_png(path)
		if err != OK:
			return err
		(entry.asset as TilesetAssetData).image_path = path
	return OK


## 演员素材纹理落盘(从定义纹理取图;重名自动加后缀)。
func _persist_actor_images() -> Error:
	var mk_err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ASSETS_ACTORS_DIR))
	if mk_err != OK:
		return mk_err
	var used_names: Dictionary = {}
	for definition in episode.actor_definitions:
		if definition.texture == null:
			continue
		var image := definition.texture.get_image()
		if image == null or image.is_empty():
			continue
		var file_name := _unique_png_name(definition.actor_name, used_names)
		var path := ASSETS_ACTORS_DIR + "/" + file_name
		var err := image.save_png(path)
		if err != OK:
			return err
		definition.image_path = path
	return OK


## 生成不与其他已用文件名冲突的 PNG 文件名(<名>.png,重名时 <名>_1.png ...)。
func _unique_png_name(stem: String, used_names: Dictionary) -> String:
	var base := stem + ".png"
	if not used_names.has(base):
		used_names[base] = true
		return base
	for index in range(1, 1000000):
		var candidate := "%s_%d.png" % [stem, index]
		if not used_names.has(candidate):
			used_names[candidate] = true
			return candidate
	return base


## 把刚加载的 EpisodeData 完整同步到舞台 UI:演员素材库纹理、瓦片集重建、
## 舞台尺寸/图层/瓦片数据/演员实例、素材库与分镜列表。无舞台字段的旧存档
## 只恢复素材库与分镜列表,保留当前舞台。加载后清空撤销历史( ,
## 撤销栈只属于当前会话,不跨加载)。播放态一并退出。
func restore_episode_state() -> void:
	_playback_active = false
	_playhead_time = 0.0
	_tileset_entries_cache.clear()
	_backfill_missing_actor_ids()
	_rebuild_actor_definition_textures()
	if episode.stage == null:
		refresh_actor_list()
		refresh_shots_list()
		_clear_undo_history()
		return
	stage = episode.stage
	_current_layer_type = stage.layers[0].layer_type if not stage.layers.is_empty() \
		else MapLayerData.TYPE_GROUND
	_deselect_actor()
	clear_actor_sprites()
	clear_tileset_state()
	rebuild_tileset_entries_from_assets()
	refresh_stage_ui()
	restore_layer_tile_data()
	restore_actor_sprites()
	refresh_actor_list()
	refresh_shots_list()
	_clear_undo_history()


## 旧档兼容:为每个分镜内 actor_id 为空的演员实例按序补生成稳定标识
## ("actor_%d" % (idx + 1),每个分镜内独立计数)。
func _backfill_missing_actor_ids() -> void:
	for shot in episode.shots:
		if shot.stage == null:
			continue
		for idx in shot.stage.actors.size():
			var actor: ActorInstanceData = shot.stage.actors[idx]
			if actor.actor_id.is_empty():
				actor.actor_id = "actor_%d" % (idx + 1)


## 从 image_path 重建演员定义纹理(Image.load_from_file → ImageTexture)。
func _rebuild_actor_definition_textures() -> void:
	for definition in episode.actor_definitions:
		if definition.image_path.is_empty():
			continue
		var image := Image.load_from_file(definition.image_path)
		if image == null or image.is_empty():
			continue
		definition.texture = ImageTexture.create_from_image(image)


## 从 StageData.tilesets(TilesetAssetData 元数据)重建内存瓦片集条目:
## 按 image_path 读图 → ImageTexture → TilesetFactory 重建 TileSet(tile_size 一致,
## 保证加载后绘制坐标换算不变),并选中第一个条目(全部图层统一设回该瓦片集)。
## 重建结果按 stage 写入 _tileset_entries_cache,供分镜切换投影复用。
func rebuild_tileset_entries_from_assets() -> void:
	_tileset_entries = []
	for asset in stage.tilesets:
		if asset.image_path.is_empty():
			continue
		var image := Image.load_from_file(asset.image_path)
		if image == null or image.is_empty():
			continue
		var tileset := TilesetFactory.create_from_image(image, asset.tile_width, asset.tile_height)
		if tileset == null:
			continue
		_tileset_entries.append({
			"name": asset.asset_name,
			"tileset": tileset,
			"image": image,
			"asset": asset,
		})
	_tileset_entries_cache[stage] = _tileset_entries
	refresh_tileset_list()
	if not _tileset_entries.is_empty():
		select_tileset(_tileset_entries[0].tileset)
	else:
		tile_picker_box.visible = false


## 把 MapLayerData.tile_data 写回各图层 TileMapLayer(重建后的 TileSet 已就位)。
func restore_layer_tile_data() -> void:
	for layer in stage.layers:
		var tilemap: TileMapLayer = _tilemap_by_type.get(layer.layer_type)
		if tilemap == null:
			continue
		tilemap.set_tile_map_data_from_array(layer.tile_data)


## 按 stage.actors 重建舞台演员节点(定义纹理已重建,position 即脚底位置)。
func restore_actor_sprites() -> void:
	for data in stage.actors:
		_create_actor_sprite(data)


## 删除现有演员实例的舞台节点(实例数据保留在 stage.actors)。
func clear_actor_sprites() -> void:
	for sprite in _actor_sprite_by_data.values():
		if is_instance_valid(sprite):
			(sprite as Sprite2D).queue_free()
	_actor_sprite_by_data.clear()


## 按钮文字临时反馈(如「已保存」),随后恢复原标题。
func _show_button_feedback(button: Button, feedback_text: String) -> void:
	if not _button_original_texts.has(button):
		_button_original_texts[button] = button.text
	button.text = feedback_text
	get_tree().create_timer(BUTTON_FEEDBACK_SECONDS).timeout.connect(func() -> void:
		if is_instance_valid(button):
			button.text = _button_original_texts[button]
	)


## 按当前 episode 刷新分镜列表;列表非空时隐藏「暂无分镜」占位。
func refresh_shots_list() -> void:
	shots_list.clear()
	for shot in episode.shots:
		shots_list.add_item(shot.shot_name)
	shots_empty.visible = episode.shots.is_empty()
	shots_list.visible = not episode.shots.is_empty()
	_update_shot_buttons_state()


## ---- 分镜管理( )----

## 当前选中分镜(列表选中项;无选中或索引越界返回 null)。
func _current_shot() -> ShotData:
	var idx := _selected_shot_index()
	if idx < 0:
		return null
	return episode.shots[idx]


## 当前选中分镜在 episode.shots 中的下标;无选中返回 -1。
func _selected_shot_index() -> int:
	var selected := shots_list.get_selected_items()
	if selected.is_empty() or selected[0] < 0 or selected[0] >= episode.shots.size():
		return -1
	return selected[0]


## 切换当前分镜:列表选中 + 舞台投影替换为该分镜自己的 stage(不复制),
## 并全量重建舞台 UI(尺寸/图层/瓦片集/瓦片数据/演员实例/素材库/指令列表)。
## 提示「已切换到:分镜 N」。索引越界直接忽略。
func select_shot(index: int) -> void:
	if index < 0 or index >= episode.shots.size():
		return
	shots_list.select(index)
	stage = episode.shots[index].stage
	_current_layer_type = stage.layers[0].layer_type if not stage.layers.is_empty() \
		else MapLayerData.TYPE_GROUND
	# 切换分镜:上一分镜的指令选中与播放头定位不跨分镜继承,归零重来。
	_selected_command = null
	_playhead_time = 0.0
	_deselect_actor()
	clear_actor_sprites()
	_apply_tileset_projection()
	refresh_stage_ui()
	restore_layer_tile_data()
	restore_actor_sprites()
	refresh_tileset_list()
	refresh_actor_list()
	refresh_shot_commands_list()
	_update_shot_buttons_state()
	_update_stage_preview()
	_show_stage_hint("已切换到:分镜 %d" % (index + 1))


## 刷新指令时间轴:数据数组按 (start_time, creation_index) 排序( ),
## 逐条渲染「[开始时间] 类型 → 演员」条目(行内带删除小按钮);
## 同步播放头滑块范围与时间标签;无指令时显示「暂无指令」。
## 指令条目以按钮组单选,选中态与 _selected_command 保持一致。
func refresh_shot_commands_list() -> void:
	var shot := _current_shot()
	if shot == null:
		timeline_empty.visible = true
		command_list.visible = false
		_selected_command = null
		_update_playhead_range()
		_update_command_form()
		return
	var sorted := PlaybackController.sort_commands(shot.commands)
	shot.commands.clear()
	shot.commands.append_array(sorted)
	for child in command_list.get_children():
		child.queue_free()
	for cmd in shot.commands:
		_create_command_row(cmd)
	timeline_empty.visible = shot.commands.is_empty()
	command_list.visible = not shot.commands.is_empty()
	_update_playhead_range()
	if _selected_command != null and not shot.commands.has(_selected_command):
		_selected_command = null
		_update_command_form()
	elif _selected_command != null:
		_select_command_row(_selected_command)


## 指令条目行:选中按钮(显示摘要)+ 行内「删除」小按钮(删除该条指令)。
func _create_command_row(cmd: CommandData) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.set_meta("cmd", cmd)
	var select_button := Button.new()
	select_button.text = _command_summary(cmd)
	select_button.tooltip_text = "点击编辑此指令属性"
	select_button.toggle_mode = true
	select_button.button_group = _command_button_group
	select_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	select_button.pressed.connect(select_command.bind(cmd))
	row.add_child(select_button)
	var delete_button := Button.new()
	delete_button.text = "删除"
	delete_button.flat = true
	delete_button.tooltip_text = "删除此指令(可通过撤销恢复)"
	delete_button.pressed.connect(delete_command_undoable.bind(cmd))
	row.add_child(delete_button)
	command_list.add_child(row)
	if cmd == _selected_command:
		select_button.button_pressed = true


## 指令条目摘要(全部简体中文):通用「0.5 秒 移动 → 阿青」;对白追加
## 说话者与文本,空说话者显示「旁白」(「0.5 秒 对白 → 旁白:掌柜,住店。」);
## 镜头震动无目标演员(「0.5 秒 镜头震动」);音效占位标注待添加音频
## (「0.5 秒 音效:打斗音效(待添加音频)」);未知类型回退显示类型原文。
func _command_summary(cmd: CommandData) -> String:
	match cmd.command_type:
		CommandData.TYPE_SAY:
			var speaker := _actor_display_name(cmd.actor_id)
			if speaker.is_empty():
				speaker = NARRATOR_NAME
			return "%.1f 秒 对白 → %s:%s" % [cmd.start_time, speaker, cmd.text]
		CommandData.TYPE_CAMERA_SHAKE:
			return "%.1f 秒 镜头震动" % cmd.start_time
		CommandData.TYPE_PLAY_SOUND:
			var sound := cmd.sound_name
			if sound.is_empty():
				sound = "未命名"
			return "%.1f 秒 音效:%s(待添加音频)" % [cmd.start_time, sound]
		_:
			return "%.1f 秒 %s → %s" % [
				cmd.start_time, _command_type_display_name(cmd.command_type), _actor_display_name(cmd.actor_id)]


func _command_type_display_name(command_type: String) -> String:
	match command_type:
		CommandData.TYPE_WAIT:
			return "等待"
		CommandData.TYPE_MOVE_TO:
			return "移动"
		CommandData.TYPE_FACE:
			return "转向"
		CommandData.TYPE_PLAY_ANIMATION:
			return "播放动作"
		CommandData.TYPE_SAY:
			return "对白"
		CommandData.TYPE_ATTACK:
			return "攻击"
		CommandData.TYPE_TAKE_HIT:
			return "受击"
		CommandData.TYPE_CAMERA_SHAKE:
			return "镜头震动"
		CommandData.TYPE_PLAY_SOUND:
			return "音效占位"
		_:
			return command_type


## 演员显示名:优先取 ActorDefinition.actor_name,缺定义时回退 actor_id;
## 指令目标演员已从当前分镜舞台删除时显示「演员不存在」(空 actor_id
## 表示无目标,如等待指令,仍回退原值)。
func _actor_display_name(actor_id: String) -> String:
	if actor_id.is_empty():
		return actor_id
	var shot := _current_shot()
	if shot != null:
		for actor in shot.stage.actors:
			if actor.actor_id == actor_id:
				if actor.definition != null and not actor.definition.actor_name.is_empty():
					return actor.definition.actor_name
				return actor_id
	return "演员不存在"


## 播放头拖动/程序性取值:记录时间(夹紧到滑块范围)、刷新时间标签、
## 即时预览当前时刻画面。仅预览,不写分镜数据,不进撤销栈。
## :程序性取值不在此暂停播放(拖动暂停由 drag_started 信号处理)。
func _on_playhead_changed(value: float) -> void:
	_playhead_time = clampf(value, 0.0, playhead_slider.max_value)
	_update_playhead_label()
	_update_stage_preview()


## 拖动播放头开始:若正在播放则暂停并退出播放态(拖动定位属预览,不入栈)。
func _on_playhead_drag_started() -> void:
	if _playback_active:
		_pause_playback()
		_show_stage_hint("已暂停播放")


## 时间标签:「当前:X.X 秒 / 总长:Y.Y 秒」。
func _update_playhead_label() -> void:
	time_label.text = "当前:%.1f 秒 / 总长:%.1f 秒" % [_playhead_time, playhead_slider.max_value]


## 播放头滑块范围 = PlaybackController.get_shot_duration(当前分镜),并夹紧当前时间。
func _update_playhead_range() -> void:
	var shot := _current_shot()
	var duration := _playback_controller.get_shot_duration(shot) if shot != null else 10.0
	playhead_slider.max_value = maxf(duration, 0.1)
	_playhead_time = clampf(_playhead_time, 0.0, playhead_slider.max_value)
	playhead_slider.value = _playhead_time
	command_start_spin.max_value = maxf(duration, 0.1)
	_update_playhead_label()


## 按 _playhead_time 用 compute_state 更新舞台预览:
## 演员位置/水平翻转取该时刻状态;动作视觉按 state.animation 应用
## (待机=恒等;行走=横向脉动;挥手=脚底 ±15 度摆动;攻击=前倾挥击;
## 受击=后仰抖动),动作窗口外状态即「待机」,自动恢复恒等( 语义,
## 调用方只对活动窗口应用视觉)。
## 扩展:攻击前移/受击后退沿面朝方向叠加到脚底位置;
## 镜头震动仅在 shake>0 时用固定种子偏移舞台根节点,否则还原原点;
## say 字幕非空时显示(subtitle.speaker 为原始 actor_id,经 _actor_display_name
## 映射为角色名,空说话者显示「旁白」),否则隐藏字幕条。
## 没有对应精灵的演员跳过;预览只改节点显示,不改实例数据。
func _update_stage_preview() -> void:
	var shot := _current_shot()
	if shot == null:
		return
	var state := _playback_controller.compute_state(shot, _playhead_time)
	var actors: Dictionary = state["actors"]
	for data in shot.stage.actors:
		if not actors.has(data.actor_id):
			continue
		var actor_state: Dictionary = actors[data.actor_id]
		var sprite := _actor_sprite_by_data.get(data) as Sprite2D
		if sprite == null:
			continue
		var pos: Vector2 = actor_state["position"]
		var facing := -1.0 if actor_state["flip_h"] else 1.0
		pos.x += facing * (float(actor_state["attack_forward"]) - float(actor_state["knockback"]))
		sprite.position = pos
		sprite.flip_h = actor_state["flip_h"]
		var visual: Dictionary = _playback_controller.animation_visual(
			actor_state["animation"], _playhead_time, data.scale, 0.0)
		sprite.scale = visual["scale"]
		sprite.rotation = visual["rotation"]
	# 镜头震动:仅 shake>0 时把固定种子偏移加到舞台根位置,否则还原原点。
	var shake: float = state["shake"]
	if shake > 0.0:
		stage_root.position = _playback_controller.shake_offset(SHAKE_SEED, shake, _playhead_time)
	else:
		stage_root.position = Vector2.ZERO
	# 字幕:subtitle 非空时显示(subtitle.speaker 为原始 actor_id,
	# 映射为角色显示名;空说话者显示「旁白:文本」),否则隐藏。
	var subtitle: Variant = state["subtitle"]
	if subtitle != null:
		subtitle_overlay.show_subtitle(_actor_display_name(subtitle["speaker"]), subtitle["text"])
	else:
		subtitle_overlay.hide_subtitle()


## ---- 播放控制与撤销/重做( )----

## 开始播放:从当前播放头位置起,由 _process(delta) 推进。
## 播放不写数据(舞台预览始终由 compute_state 驱动),不入撤销栈。
func _start_playback() -> void:
	if _current_shot() == null:
		_show_stage_hint("请先选择分镜")
		return
	_playback_active = true
	_update_playhead_range()
	_update_stage_preview()


## 暂停播放:冻结推进,保留当前时间与画面。
func _pause_playback() -> void:
	_playback_active = false


## 停止播放:回 0 秒,恢复分镜初始画面,退出播放态。
func _stop_playback() -> void:
	_playback_active = false
	_playhead_time = 0.0
	_update_playhead_range()
	_update_stage_preview()


## 从头播放:回 0 秒并立即播放。
func _restart_playback() -> void:
	_playhead_time = 0.0
	_playback_active = true
	_update_playhead_range()
	_update_stage_preview()


## 播放推进:每帧累加 delta,到分镜总时长(get_shot_duration)自动停止并
## 保持末尾画面(报告取舍:推荐保持末尾,便于观察最后时刻的最终状态)。
## 滑块 value_changed 会即时刷新标签与舞台预览;播放结束即恢复编辑模式
## (绘制/选择模式按钮状态不受影响)。
func _process(delta: float) -> void:
	if not _playback_active:
		return
	var shot := _current_shot()
	if shot == null:
		_stop_playback()
		return
	_playhead_time += delta
	var duration := _playback_controller.get_shot_duration(shot)
	if _playhead_time >= duration:
		_playhead_time = duration
		_playback_active = false
	playhead_slider.value = _playhead_time
	_update_playhead_label()
	_update_stage_preview()


## 撤销/重做历史懒解析(可注入):默认自建 UndoRedo.new(),测试注入独立实例。
## brief 原设计「EditorUndoRedoManager 主历史」经引擎源码核实不可行:
## 1) EditorUndoRedoManager.get_singleton() 是 C++ 静态方法,未绑定 GDScript
## (editor_undo_redo_manager.cpp _bind_methods 无此绑定,调用即报错);
## 2) get_history_undo_redo(INVALID_HISTORY) 在 4.7.1 恒 ERR_FAIL 返回 null
## (INVALID_HISTORY 历史从未被 get_or_create_history 创建,源码 58-61 行)。
## 故插件使用自包含私有历史实例;懒解析保证编辑器启动时不创建对象。
## 监听 UndoRedo.version_changed 刷新按钮可用态(brief 原文 history_changed
## 是 EditorUndoRedoManager 的信号,UndoRedo 核心类 4.7 只有 version_changed,
## 已按引擎源码修正)。
func _resolve_undo_redo() -> UndoRedo:
	if undo_redo == null:
		undo_redo = UndoRedo.new()
		undo_redo.version_changed.connect(_on_undo_history_changed)
	return undo_redo


## 撤销:执行 undo 并全量刷新 UI(分镜列表 + 舞台 + 指令列表 + 按钮可用态)。
## 刷新前记录当前选中下标:undo 回调未恢复选中(或被列表重建清除)时,
## 用它兜底恢复,保证撤销后选中不跳回分镜 0。
func undo_action() -> void:
	var ur := _resolve_undo_redo()
	if not ur.has_undo():
		return
	var pre_idx := _selected_shot_index()
	ur.undo()
	_refresh_after_undo_redo(pre_idx)


## 重做:执行 redo 并全量刷新 UI。
func redo_action() -> void:
	var ur := _resolve_undo_redo()
	if not ur.has_redo():
		return
	var pre_idx := _selected_shot_index()
	ur.redo()
	_refresh_after_undo_redo(pre_idx)


## 撤销/重做后的 UI 全量刷新:分镜列表 + 舞台投影 + 指令列表 + 按钮可用态。
## 各 undo/do 方法已各自恢复选中,此处兜底:优先取恢复后的选中,缺失时用
## undo/redo 前记录的下标;下标越界(如撤销新建分镜导致列表缩短)时钳到
## 列表末尾,仅列表为空(真实前态)才放弃恢复,绝不强制跳回分镜 0。
func _refresh_after_undo_redo(pre_idx: int = -1) -> void:
	var idx := _selected_shot_index()
	if idx < 0:
		idx = pre_idx
	refresh_shots_list()
	if idx >= 0 and idx < episode.shots.size():
		select_shot(idx)
		return
	if not episode.shots.is_empty():
		select_shot(mini(maxi(idx, 0), episode.shots.size() - 1))
	_refresh_undo_redo_buttons()


## 清空撤销历史(加载后调用):undo_redo.clear_history()。
func _clear_undo_history() -> void:
	var ur := _resolve_undo_redo()
	ur.clear_history()
	_refresh_undo_redo_buttons()


## 撤销/重做按钮可用态 = has_undo / has_redo(UndoRedo.version_changed 驱动)。
func _refresh_undo_redo_buttons() -> void:
	if undo_button == null:
		return
	if undo_redo == null:
		undo_button.disabled = true
		redo_button.disabled = true
		return
	undo_button.disabled = not undo_redo.has_undo()
	redo_button.disabled = not undo_redo.has_redo()


func _on_undo_history_changed() -> void:
	_refresh_undo_redo_buttons()


## 添加指令(非撤销核心入口):当前分镜无演员时拒绝并提示
## 「请先在舞台上摆放演员」;否则追加并分配唯一 creation_index
## (排序次要键,取现有最大 +1,加载旧档后仍单调)。 撤销
## 包装 add_command_undoable 的 do 路径也经此。
func add_command(cmd: CommandData) -> void:
	var shot := _current_shot()
	if shot == null:
		_show_stage_hint("请先选择分镜")
		return
	if shot.stage.actors.is_empty():
		_show_stage_hint("请先在舞台上摆放演员")
		return
	_append_command_to_shot(shot, cmd)


## 按分镜对象追加指令:分配 creation_index、追加、刷新列表并选中;
## 末尾更新舞台预览( 遗留修正:添加指令后即时预览当前时刻画面)。
func _append_command_to_shot(shot: ShotData, cmd: CommandData) -> void:
	cmd.creation_index = _next_command_creation_index_in(shot)
	shot.commands.append(cmd)
	refresh_shot_commands_list()
	select_command(cmd)
	_update_stage_preview()


## 添加指令撤销版:do 按分镜对象追加,undo 按对象引用移除。
## 普通 UI(添加指令菜单)也走此路径,保证所有指令增删改可撤销。
func add_command_undoable(cmd: CommandData) -> void:
	var shot := _current_shot()
	if shot == null:
		_show_stage_hint("请先选择分镜")
		return
	if shot.stage.actors.is_empty():
		_show_stage_hint("请先在舞台上摆放演员")
		return
	var ur := _resolve_undo_redo()
	ur.create_action("添加指令", UndoRedo.MERGE_DISABLE)
	ur.add_do_method(_append_command_to_shot.bind(shot, cmd))
	ur.add_undo_method(_undo_remove_command.bind(shot, cmd))
	ur.commit_action()
	_refresh_undo_redo_buttons()


## 撤销「添加指令」:从记录的分镜移除该指令对象并刷新。
func _undo_remove_command(shot: ShotData, cmd: CommandData) -> void:
	if shot == null or not shot.commands.has(cmd):
		return
	shot.commands.erase(cmd)
	if _selected_command == cmd:
		_selected_command = null
		update_props_panel()
	refresh_shot_commands_list()


## 唯一 creation_index:指定分镜现有指令最大 creation_index + 1(单调递增)。
func _next_command_creation_index_in(shot: ShotData) -> int:
	var max_index := 0
	if shot != null:
		for cmd in shot.commands:
			max_index = maxi(max_index, cmd.creation_index)
	return max_index + 1


## 「添加指令」菜单(id 0 等待 / 1 移动 / 2 转向 / 3 播放动作 / 4 对白 / 5 打斗组合):
## 按当前播放头时间创建指令,演员默认第一个,随后在属性表单修改。
## :id 4 创建 say(时长按文本字符数估算,初始为空文本即 2 秒);
## id 5 打开打斗组合弹窗。播放期间所有菜单项均拦截( 约束覆盖新类型)。
func _on_add_command_menu_id_pressed(id: int) -> void:
	if _playback_active:
		_show_stage_hint("播放中不可编辑")
		return
	var shot := _current_shot()
	if shot == null:
		_show_stage_hint("请先选择分镜")
		return
	if shot.stage.actors.is_empty():
		_show_stage_hint("请先在舞台上摆放演员")
		return
	if id == 5:
		_open_fight_combo_popup()
		return
	var cmd := CommandData.new()
	cmd.start_time = _playhead_time
	cmd.actor_id = shot.stage.actors[0].actor_id
	match id:
		0:
			cmd.command_type = CommandData.TYPE_WAIT
			cmd.duration = 1.0
		1:
			cmd.command_type = CommandData.TYPE_MOVE_TO
			cmd.duration = 1.0
			cmd.target_position = shot.stage.actors[0].position
		2:
			cmd.command_type = CommandData.TYPE_FACE
			cmd.flip_h = shot.stage.actors[0].flip_h
		3:
			cmd.command_type = CommandData.TYPE_PLAY_ANIMATION
			cmd.duration = 1.0
			cmd.animation_name = PlaybackController.ANIM_WAVE
		4:
			cmd.command_type = CommandData.TYPE_SAY
			cmd.text = ""
			cmd.duration = _estimate_dialogue_duration("")
	add_command_undoable(cmd)
	_show_stage_hint("已添加指令")


## 对白持续时间估算:2 秒基础 + 每 10 字 0.5 秒(向上取整)。
func _estimate_dialogue_duration(text: String) -> float:
	return 2.0 + ceil(text.length() / 10.0) * 0.5


## 打开打斗组合弹窗:填充当前分镜演员下拉,开始时间默认当前播放头。
func _open_fight_combo_popup() -> void:
	var shot := _current_shot()
	fight_combo_popup.populate_actors(shot.stage.actors if shot != null else [])
	fight_combo_popup.start_spin.value = _playhead_time
	fight_combo_popup.popup_centered(Vector2i(380, 300))


## 打斗组合「确定」:校验分镜/播放态/演员后,在单个撤销动作内生成
## attack 0.5s@t、take_hit 0.3s@t+0.1s(knockback 60)、play_sound 0.5s@t
## (sound_name「打斗音效」)、camera_shake 0.3s@t+0.1s(intensity 12)
## 共 4 条指令;撤销一次移除全部 4 条。无演员/未选攻击方受击方时
## 提示「请先选择攻击方与受击方」,不生成。
func _on_fight_combo_confirmed(attacker_id: String, victim_id: String, start_time: float) -> void:
	var shot := _current_shot()
	if shot == null:
		_show_stage_hint("请先选择分镜")
		return
	if _playback_active:
		_show_stage_hint("播放中不可编辑")
		return
	if shot.stage.actors.is_empty() or attacker_id.is_empty() or victim_id.is_empty():
		_show_stage_hint("请先选择攻击方与受击方")
		return
	var ur := _resolve_undo_redo()
	ur.create_action("添加打斗组合", UndoRedo.MERGE_DISABLE)
	for cmd in _build_fight_combo_commands(attacker_id, victim_id, start_time):
		ur.add_do_method(_append_command_to_shot.bind(shot, cmd))
		ur.add_undo_method(_undo_remove_command.bind(shot, cmd))
	ur.commit_action()
	_refresh_undo_redo_buttons()
	_show_stage_hint("已添加打斗组合")


## 构建打斗组合 4 条指令(纯数据,无副作用)。
func _build_fight_combo_commands(attacker_id: String, victim_id: String, start_time: float) -> Array[CommandData]:
	var attack := CommandData.new()
	attack.command_type = CommandData.TYPE_ATTACK
	attack.actor_id = attacker_id
	attack.start_time = start_time
	attack.duration = COMBO_ATTACK_DURATION
	var hit := CommandData.new()
	hit.command_type = CommandData.TYPE_TAKE_HIT
	hit.actor_id = victim_id
	hit.start_time = start_time + COMBO_HIT_DELAY
	hit.duration = COMBO_HIT_DURATION
	hit.knockback = COMBO_KNOCKBACK
	var sound := CommandData.new()
	sound.command_type = CommandData.TYPE_PLAY_SOUND
	sound.start_time = start_time
	sound.duration = COMBO_SOUND_DURATION
	sound.sound_name = COMBO_SOUND_NAME
	var shake := CommandData.new()
	shake.command_type = CommandData.TYPE_CAMERA_SHAKE
	shake.start_time = start_time + COMBO_HIT_DELAY
	shake.duration = COMBO_SHAKE_DURATION
	shake.intensity = COMBO_SHAKE_INTENSITY
	return [attack, hit, sound, shake]


## 选中指令:清空演员选中(二者共用右侧属性面板),刷新属性表单并高亮条目。
func select_command(cmd: CommandData) -> void:
	_selected_command = cmd
	_deselect_actor()
	_update_command_form()
	_select_command_row(cmd)


func _select_command_row(cmd: CommandData) -> void:
	for row in command_list.get_children():
		var select_button := row.get_child(0) as Button
		select_button.button_pressed = row.get_meta("cmd") == cmd


## 指令属性表单:按指令类型显示通用(开始时间/演员)+ 类型专属字段。
## 程序性写入控件时置 _updating_props,避免 value_changed 回写造成递归。
func _update_command_form() -> void:
	_sync_props_panel_visibility()
	var cmd := _selected_command
	if cmd == null:
		return
	_updating_props = true
	command_start_spin.value = cmd.start_time
	command_duration_spin.value = cmd.duration
	command_flip_check.button_pressed = cmd.flip_h
	command_target_x_spin.value = cmd.target_position.x
	command_target_y_spin.value = cmd.target_position.y
	command_say_text_edit.text = cmd.text
	command_knockback_spin.value = cmd.knockback
	command_intensity_spin.value = cmd.intensity
	command_actor_option.clear()
	# 说话者下拉:对白指令额外提供「旁白」选项(id 元数据为空串,
	# 选中后经 _on_command_actor_selected 映射为空的 actor_id)。
	var narrator_index := -1
	if cmd.command_type == CommandData.TYPE_SAY:
		narrator_index = command_actor_option.item_count
		command_actor_option.add_item(NARRATOR_NAME)
		command_actor_option.set_item_metadata(narrator_index, "")
	var shot := _current_shot()
	if shot != null:
		for actor in shot.stage.actors:
			var index := command_actor_option.item_count
			command_actor_option.add_item(_actor_display_name(actor.actor_id))
			command_actor_option.set_item_metadata(index, actor.actor_id)
			if actor.actor_id == cmd.actor_id:
				command_actor_option.selected = index
	if narrator_index >= 0 and cmd.actor_id.is_empty():
		command_actor_option.selected = narrator_index
	command_anim_option.clear()
	command_anim_option.add_item(PlaybackController.ANIM_IDLE)
	command_anim_option.add_item(PlaybackController.ANIM_WALK)
	command_anim_option.add_item(PlaybackController.ANIM_WAVE)
	var anim_index := [
		PlaybackController.ANIM_IDLE, PlaybackController.ANIM_WALK,
		PlaybackController.ANIM_WAVE].find(cmd.animation_name)
	command_anim_option.selected = anim_index if anim_index >= 0 else 0
	# 类型专属字段可见性( ):等待/移动/播放动作有持续时间;移动有目标
	# X/Y;转向有水平翻转;播放动作有动作选项;对白=说话者+文本+持续时间;
	# 攻击=演员+持续时间;受击=演员+持续时间+后退距离;镜头震动=持续时间+
	# 强度(无演员);音效占位=只读提示(不显示可编辑行)。
	command_start_row.visible = cmd.command_type != CommandData.TYPE_PLAY_SOUND
	command_actor_row.visible = cmd.command_type != CommandData.TYPE_CAMERA_SHAKE \
		and cmd.command_type != CommandData.TYPE_PLAY_SOUND
	command_duration_row.visible = cmd.command_type == CommandData.TYPE_WAIT \
		or cmd.command_type == CommandData.TYPE_MOVE_TO \
		or cmd.command_type == CommandData.TYPE_PLAY_ANIMATION \
		or cmd.command_type == CommandData.TYPE_SAY \
		or cmd.command_type == CommandData.TYPE_ATTACK \
		or cmd.command_type == CommandData.TYPE_TAKE_HIT \
		or cmd.command_type == CommandData.TYPE_CAMERA_SHAKE
	command_target_x_row.visible = cmd.command_type == CommandData.TYPE_MOVE_TO
	command_target_y_row.visible = cmd.command_type == CommandData.TYPE_MOVE_TO
	command_flip_row.visible = cmd.command_type == CommandData.TYPE_FACE
	command_anim_row.visible = cmd.command_type == CommandData.TYPE_PLAY_ANIMATION
	command_say_text_row.visible = cmd.command_type == CommandData.TYPE_SAY
	command_knockback_row.visible = cmd.command_type == CommandData.TYPE_TAKE_HIT
	command_intensity_row.visible = cmd.command_type == CommandData.TYPE_CAMERA_SHAKE
	command_sound_hint_row.visible = cmd.command_type == CommandData.TYPE_PLAY_SOUND
	_updating_props = false


## 右侧属性面板可见性协调:演员属性 / 指令属性 / 占位文案三者互斥。
func _sync_props_panel_visibility() -> void:
	command_props_box.visible = _selected_command != null
	properties_placeholder.visible = _selected_actor == null and _selected_command == null


## 属性写回核心(按指令对象):写回后刷新指令列表。do/undo 与
## 直接写回路径共用,保证撤销/重做不依赖当前选中项。
func _apply_command_prop(cmd: CommandData, prop: String, value: Variant) -> void:
	match prop:
		"start_time":
			cmd.start_time = value
		"duration":
			cmd.duration = value
		"actor_id":
			cmd.actor_id = value
		"target_position":
			cmd.target_position = value
		"flip_h":
			cmd.flip_h = value
		"animation_name":
			cmd.animation_name = value
		"text":
			cmd.text = value
		"knockback":
			cmd.knockback = value
		"intensity":
			cmd.intensity = value
		"sound_name":
			cmd.sound_name = value
		"sound_path":
			cmd.sound_path = value
	refresh_shot_commands_list()


## 属性表单写回统一入口(直接写当前选中指令,不进撤销栈):
## 通用 start_time/duration/actor_id,移动 target_position,转向 flip_h,
## 播放动作 animation_name,对白 text,受击 knockback,镜头震动 intensity,
## 音效 sound_name/sound_path;写回后刷新指令列表。
func _on_command_prop_changed(prop: String, value: Variant) -> void:
	if _selected_command == null:
		return
	_apply_command_prop(_selected_command, prop, value)


## 属性表单写回撤销版:记录旧值,do/undo 均按对象引用写回。
## 普通 UI(表单各控件)也走此路径;值未变化时不入栈。
## merge=true 时用专名「编辑对白文本」+ MERGE_ENDS:连续按键并入同一 undo
## 动作,单次撤销整组恢复到输入前旧值(UndoRedo 撤销按逆序执行 undo 回调,
## 首个回调捕获的旧值收尾,4.7 实测验证)。
func _on_command_prop_changed_undoable(prop: String, value: Variant, merge: bool = false) -> void:
	if _selected_command == null:
		return
	var cmd := _selected_command
	var old_value: Variant = cmd.get(prop)
	if old_value == value:
		return
	var ur := _resolve_undo_redo()
	if merge:
		ur.create_action("编辑对白文本", UndoRedo.MERGE_ENDS)
	else:
		ur.create_action("修改指令属性", UndoRedo.MERGE_DISABLE)
	ur.add_do_method(_apply_command_prop.bind(cmd, prop, value))
	ur.add_undo_method(_apply_command_prop.bind(cmd, prop, old_value))
	ur.commit_action()
	_refresh_undo_redo_buttons()


func _on_command_start_changed(value: float) -> void:
	if _updating_props or _selected_command == null:
		return
	_on_command_prop_changed_undoable("start_time", value)


func _on_command_duration_changed(value: float) -> void:
	if _updating_props or _selected_command == null:
		return
	_on_command_prop_changed_undoable("duration", value)


func _on_command_target_x_changed(value: float) -> void:
	if _updating_props or _selected_command == null:
		return
	var pos := _selected_command.target_position
	pos.x = value
	_on_command_prop_changed_undoable("target_position", pos)


func _on_command_target_y_changed(value: float) -> void:
	if _updating_props or _selected_command == null:
		return
	var pos := _selected_command.target_position
	pos.y = value
	_on_command_prop_changed_undoable("target_position", pos)


func _on_command_flip_toggled(pressed: bool) -> void:
	if _updating_props or _selected_command == null:
		return
	_on_command_prop_changed_undoable("flip_h", pressed)


## 演员下拉:选项 id 经 set_item_metadata 映射回 actor_id。
func _on_command_actor_selected(index: int) -> void:
	if _updating_props or _selected_command == null:
		return
	_on_command_prop_changed_undoable("actor_id", command_actor_option.get_item_metadata(index))


## 动作下拉:选项按 待机/行走/挥手 顺序建项,索引即动画名数组下标。
func _on_command_anim_selected(index: int) -> void:
	if _updating_props or _selected_command == null:
		return
	var names := [
		PlaybackController.ANIM_IDLE, PlaybackController.ANIM_WALK, PlaybackController.ANIM_WAVE]
	if index < 0 or index >= names.size():
		return
	_on_command_prop_changed_undoable("animation_name", names[index])


## 对白文本写回(TextEdit 文本变化);merge=true 使连续按键合并为单次撤销。
func _on_command_say_text_changed() -> void:
	if _updating_props or _selected_command == null:
		return
	_on_command_prop_changed_undoable("text", command_say_text_edit.text, true)


## 受击后退距离写回。
func _on_command_knockback_changed(value: float) -> void:
	if _updating_props or _selected_command == null:
		return
	_on_command_prop_changed_undoable("knockback", value)


## 镜头震动强度写回。
func _on_command_intensity_changed(value: float) -> void:
	if _updating_props or _selected_command == null:
		return
	_on_command_prop_changed_undoable("intensity", value)


## 删除选中指令(属性表单「删除指令」按钮 / 列表行内按钮 / Delete 键共用)。
## 中文确认省略:删除可通过撤销恢复( ),与分镜删除确认口径区分,报告已说明。
func _delete_selected_command() -> void:
	if _selected_command == null:
		return
	delete_command_undoable(_selected_command)


## 删除指定指令(非撤销核心):从当前分镜 commands 移除;若为选中指令则清除
## 选中并刷新表单。do 路径与直接调用共用,撤销按对象引用恢复。
func delete_command(cmd: CommandData) -> void:
	var shot := _current_shot()
	if shot == null or not shot.commands.has(cmd):
		return
	_remove_command_from_shot(shot, cmd)


## 按分镜对象移除指令并刷新列表。
func _remove_command_from_shot(shot: ShotData, cmd: CommandData) -> void:
	shot.commands.erase(cmd)
	if _selected_command == cmd:
		_selected_command = null
		update_props_panel()
	refresh_shot_commands_list()


## 删除指令撤销版:do 移除,undo 按对象引用恢复(重新追加并选中,
## 排序由 refresh 完成;creation_index 恢复时重新分配,避免与新增指令冲突)。
## 普通 UI(行内删除按钮 / Delete 键 / 表单删除按钮)也走此路径。
func delete_command_undoable(cmd: CommandData) -> void:
	var shot := _current_shot()
	if shot == null or not shot.commands.has(cmd):
		return
	var ur := _resolve_undo_redo()
	ur.create_action("删除指令", UndoRedo.MERGE_DISABLE)
	ur.add_do_method(_remove_command_from_shot.bind(shot, cmd))
	ur.add_undo_method(_append_command_to_shot.bind(shot, cmd))
	ur.commit_action()
	_refresh_undo_redo_buttons()


## 舞台瓦片集投影:优先取该舞台的运行时条目缓存(未保存的瓦片集在切换分镜后
## 仍可继续编辑),无缓存时从 StageData.tilesets 元数据重建并缓存。
func _apply_tileset_projection() -> void:
	_paint_button = -1
	_last_paint_cell = Vector2i(-1, -1)
	if _tileset_entries_cache.has(stage):
 # 缓存值为未类型化 Array,逐元素转回 Array[Dictionary]。
		var cached: Array = _tileset_entries_cache[stage]
		_tileset_entries = []
		for entry in cached:
			_tileset_entries.append(entry)
		if _tileset_entries.is_empty():
			_current_tileset = null
			_current_source_id = -1
			_current_atlas_coords = Vector2i(-1, -1)
			for type in _tilemap_by_type:
				_tilemap_by_type[type].tile_set = null
			refresh_tileset_list()
			rebuild_tile_grid()
		else:
			select_tileset(_tileset_entries[0].tileset)
	else:
		clear_tileset_state()
		rebuild_tileset_entries_from_assets()


## 复制分镜:深复制当前分镜(舞台与指令独立),命名「原名 副本」,重名时
## 递增「原名 副本 2」「原名 副本 3」…,追加到末尾并选中投影;入撤销栈。
func _on_copy_shot_pressed() -> void:
	var source := _current_shot()
	if source == null:
		_show_stage_hint("请先选择要复制的分镜")
		return
	var copy := StageSnapshot.duplicate_shot(source)
	copy.shot_name = _copy_shot_name(source.shot_name)
	_seed_tileset_cache_for_copy(copy, source)
	_append_shot_undoable(copy, "复制分镜")
	_show_stage_hint("已复制分镜:%s" % copy.shot_name)


## 为「原名 副本」生成不与现有分镜重名的名称(遍历求最小递增序号)。
func _copy_shot_name(base_name: String) -> String:
	var used := {}
	for shot in episode.shots:
		used[shot.shot_name] = true
	var candidate := base_name + " 副本"
	if not used.has(candidate):
		return candidate
	for index in range(2, 1000000):
		candidate = "%s 副本 %d" % [base_name, index]
		if not used.has(candidate):
			return candidate
	return base_name + " 副本"


## 复制分镜后为新分镜的 stage 播种瓦片集运行时条目缓存:
## 条目按索引对齐到新 stage 自己的 TilesetAssetData 元数据(深复制产物),
## 保证后续保存时 image_path 写回各自分镜的元数据,加载后仍能重建。
func _seed_tileset_cache_for_copy(copy: ShotData, source: ShotData) -> void:
	if not _tileset_entries_cache.has(source.stage):
		return
	var source_entries: Array = _tileset_entries_cache[source.stage]
	var entries := []
	for index in mini(source_entries.size(), copy.stage.tilesets.size()):
		var entry: Dictionary = source_entries[index].duplicate()
		entry["asset"] = copy.stage.tilesets[index]
		entries.append(entry)
	_tileset_entries_cache[copy.stage] = entries


## 重命名:弹窗预填当前分镜名,确认后写回 shot_name 并刷新列表。
func _on_rename_shot_pressed() -> void:
	var shot := _current_shot()
	if shot == null:
		_show_stage_hint("请先选择分镜")
		return
	rename_line_edit.text = shot.shot_name
	rename_shot_popup.popup_centered(Vector2i(320, 160))


## 重命名弹窗「确定」:名称去首尾空白后写回;空名拒绝并提示。
## 写回与撤销均经 _set_shot_name(按分镜对象),入撤销栈。
func _on_rename_confirmed() -> void:
	var shot := _current_shot()
	rename_shot_popup.hide()
	if shot == null:
		return
	var new_name := rename_line_edit.text.strip_edges()
	if new_name.is_empty():
		_show_stage_hint("名称不能为空")
		return
	var index := episode.shots.find(shot)
	var old_name := shot.shot_name
	var ur := _resolve_undo_redo()
	ur.create_action("重命名分镜", UndoRedo.MERGE_DISABLE)
	ur.add_do_method(_set_shot_name.bind(shot, new_name, index))
	ur.add_undo_method(_set_shot_name.bind(shot, old_name, index))
	ur.commit_action()
	_refresh_undo_redo_buttons()
	_show_stage_hint("已重命名")


## 按分镜对象写回名称并刷新列表、恢复选中。
func _set_shot_name(shot: ShotData, name: String, index: int) -> void:
	shot.shot_name = name
	refresh_shots_list()
	if index >= 0 and index < episode.shots.size():
		select_shot(index)


func _on_rename_cancel_pressed() -> void:
	rename_shot_popup.hide()


## 上移:与前一格交换,选中项跟随移动;入撤销栈(交换是自身的逆操作)。
func _on_move_shot_up_pressed() -> void:
	var index := _selected_shot_index()
	if index <= 0:
		return
	_move_shot_undoable(index, index - 1)


## 下移:与后一格交换,选中项跟随移动;入撤销栈。
func _on_move_shot_down_pressed() -> void:
	var index := _selected_shot_index()
	if index < 0 or index >= episode.shots.size() - 1:
		return
	_move_shot_undoable(index, index + 1)


func _move_shot_undoable(a: int, b: int) -> void:
	var ur := _resolve_undo_redo()
	ur.create_action("移动分镜", UndoRedo.MERGE_DISABLE)
	ur.add_do_method(_do_swap_shots.bind(a, b))
	ur.add_undo_method(_do_swap_shots.bind(b, a))
	ur.commit_action()
	_refresh_undo_redo_buttons()


## 交换分镜 a/b 并刷新列表、选中 b(do 的选中目标)。
func _do_swap_shots(a: int, b: int) -> void:
	if a < 0 or b < 0 or a >= episode.shots.size() or b >= episode.shots.size():
		return
	_swap_shots(a, b)
	refresh_shots_list()
	select_shot(b)


func _swap_shots(a: int, b: int) -> void:
	var tmp := episode.shots[a]
	episode.shots[a] = episode.shots[b]
	episode.shots[b] = tmp


## 删除:中文确认弹窗(最后一个分镜不可删除,由 _delete_current_shot 拒绝)。
## 播放期间拒绝打开(删除分镜即写数据)。
func _on_delete_shot_pressed() -> void:
	if _playback_active:
		_show_stage_hint("播放中不可编辑")
		return
	var shot := _current_shot()
	if shot == null:
		_show_stage_hint("请先选择分镜")
		return
	delete_shot_hint.text = "确定删除分镜「%s」?此操作可通过撤销恢复" % shot.shot_name
	delete_shot_popup.popup_centered(Vector2i(380, 140))


func _on_delete_confirmed() -> void:
	delete_shot_popup.hide()
	_delete_current_shot()


func _on_delete_cancel_pressed() -> void:
	delete_shot_popup.hide()


## 删除当前选中分镜并选中相邻分镜(原下标或前一个);最后一个不可删除
## (始终保持至少一个分镜,满足「分镜最后一个不可删除」约束)。
## 普通 UI(确认弹窗)入口,委托撤销版;删除可通过撤销恢复。
func _delete_current_shot() -> void:
	_delete_current_shot_undoable()


## 删除分镜撤销版:do 按下标移除,undo 按对象引用恢复;
## 最后一个分镜拒绝(不入栈),选中项缺失时忽略;播放期间拒绝删除。
func _delete_current_shot_undoable() -> void:
	if _playback_active:
		_show_stage_hint("播放中不可编辑")
		return
	var index := _selected_shot_index()
	if index < 0:
		return
	if episode.shots.size() <= 1:
		_show_stage_hint("至少保留一个分镜")
		return
	var shot := episode.shots[index]
	var ur := _resolve_undo_redo()
	ur.create_action("删除分镜", UndoRedo.MERGE_DISABLE)
	ur.add_do_method(_do_delete_shot.bind(index))
	ur.add_undo_method(_undo_remove_shot.bind(index, shot))
	ur.commit_action()
	_refresh_undo_redo_buttons()


func _do_delete_shot(index: int) -> void:
	if index < 0 or index >= episode.shots.size():
		return
	episode.shots.remove_at(index)
	var neighbor := mini(index, episode.shots.size() - 1)
	refresh_shots_list()
	select_shot(neighbor)


## 按当前选择与分镜数刷新分镜操作按钮可用态:
## 复制/重命名/上下移需要选中项;删除在只剩一个分镜时禁用。
func _update_shot_buttons_state() -> void:
	if copy_shot_button == null:
		return
	var has_selection := _selected_shot_index() >= 0
	copy_shot_button.disabled = not has_selection
	rename_shot_button.disabled = not has_selection
	move_up_button.disabled = not has_selection
	move_down_button.disabled = not has_selection
	delete_shot_button.disabled = not has_selection or episode.shots.size() <= 1


## 「新建舞台」:弹窗预填当前尺寸,打开宽高编辑。
func _on_stage_new_pressed() -> void:
	if _playback_active:
		_show_stage_hint("播放中不可编辑")
		return
	stage_width_spin.value = stage.width
	stage_height_spin.value = stage.height
	stage_settings_popup.popup_centered(Vector2i(320, 240))


func _on_stage_cancel_pressed() -> void:
	stage_settings_popup.hide()


## 弹窗「确定」:以弹窗宽高创建全新 StageData(四类空图层)并应用到视口。
## 分镜级语义:同时写回当前分镜的 stage(舞台 UI 是当前分镜 stage 的投影)。
## 播放期间拒绝创建(舞台数据播放中不可写)。
func _on_stage_create_confirmed() -> void:
	if _playback_active:
		_show_stage_hint("播放中不可编辑")
		return
	var new_stage := StageData.new()
	new_stage.stage_name = "舞台"
	new_stage.width = stage_width_spin.value
	new_stage.height = stage_height_spin.value
	stage = new_stage
	var target_shot := _current_shot()
	if target_shot == null and not episode.shots.is_empty():
 # 无选中分镜(如加载后):附着到 shots[0],避免新舞台孤立于任何分镜,
 # 之后任意 select_shot 都不会丢弃用户刚建好的舞台。
		target_shot = episode.shots[0]
	if target_shot != null:
		target_shot.stage = new_stage
	_current_layer_type = MapLayerData.TYPE_GROUND
	stage_settings_popup.hide()
	clear_tileset_state()
	clear_actor_state()
	refresh_stage_ui()
	_show_button_feedback(stage_new_button, "已创建")


## 把当前 StageData 同步到舞台视口与左侧「地图」分区:
## 尺寸标签、舞台根缩放、舞台背景矩形、图层行、图层显隐、当前图层标签。
## 说明:SubViewportContainer 开启 stretch 后,SubViewport 分辨率跟随容器尺寸
## (手动设置会被忽略并告警),因此固定舞台尺寸通过缩放 StageRoot 实现:
## scale = 视口尺寸 / 舞台尺寸,保证 1920×1080(或任意设定)舞台始终填满面板,
## 窗口缩放不破坏舞台显示。
func refresh_stage_ui() -> void:
	stage_size_label.text = "%d × %d" % [int(stage.width), int(stage.height)]
	stage_background.size = Vector2(stage.width, stage.height)
	rebuild_layer_rows()
	sync_layer_nodes()
	update_current_layer_label()
	_sync_stage_scale()


func _sync_stage_scale() -> void:
	var viewport_size := stage_viewport.size
	if viewport_size.x <= 0 or viewport_size.y <= 0 or stage.width <= 0.0 or stage.height <= 0.0:
		stage_root.scale = Vector2.ONE
		return
	stage_root.scale = Vector2(viewport_size) / Vector2(stage.width, stage.height)


## 按 StageData.layers 重建「地图」分区图层行(选择按钮 + 显隐勾选)。
func rebuild_layer_rows() -> void:
	for child in maps_list.get_children():
		child.queue_free()
	var any_pressed := false
	for layer in stage.layers:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var select_button := Button.new()
		select_button.text = layer.layer_name
		select_button.toggle_mode = true
		select_button.button_group = _layer_button_group
		select_button.pressed.connect(_on_layer_select_pressed.bind(layer))
		row.add_child(select_button)
		var visible_check := CheckButton.new()
		visible_check.button_pressed = layer.visible
		visible_check.toggled.connect(_on_layer_visible_toggled.bind(layer))
		row.add_child(visible_check)
		maps_list.add_child(row)
		if layer.layer_type == _current_layer_type:
			select_button.button_pressed = true
			any_pressed = true
	if not any_pressed and not stage.layers.is_empty():
		var first_select := maps_list.get_child(0).get_child(0) as Button
		first_select.button_pressed = true
		_current_layer_type = stage.layers[0].layer_type


func _on_layer_select_pressed(layer: MapLayerData) -> void:
	_current_layer_type = layer.layer_type
	update_current_layer_label()
	# 切层后仍用当前瓦片集绘制(所有图层共用当前瓦片集,保证绘制立即可见)。
	if _current_tileset != null:
		var tilemap: TileMapLayer = _tilemap_by_type.get(layer.layer_type)
		if tilemap != null:
			tilemap.tile_set = _current_tileset


func _on_layer_visible_toggled(pressed: bool, layer: MapLayerData) -> void:
	layer.visible = pressed
	sync_layer_nodes()


## 按 StageData.layers 同步舞台视口内各 TileMapLayer 的可见性。
func sync_layer_nodes() -> void:
	for layer in stage.layers:
		var tilemap: TileMapLayer = _tilemap_by_type.get(layer.layer_type)
		if tilemap != null:
			tilemap.visible = layer.visible


func update_current_layer_label() -> void:
	stage_layer_label.text = "当前图层:%s" % MapLayerData.type_display_name(_current_layer_type)


## ---- 瓦片集导入 ----

## 「导入瓦片集」:打开图片文件选择对话框。
func _on_import_tileset_pressed() -> void:
	tileset_file_dialog.popup_centered(Vector2i(720, 480))


## 选定图片后:加载图片(编辑器插件环境下图片可能未 import,用 Image.load_from_file 绕过)。
## 注意 Godot 4.7 中 Image.load_from_file 为静态工厂方法,直接返回加载好的 Image,
## 失败返回 null(与旧版返回 Error 的实例方法签名不同,实测确认)。
func _on_tileset_file_selected(path: String) -> void:
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		_show_stage_hint("图片加载失败")
		return
	_pending_import_image = image
	_pending_import_name = path.get_file()
	tile_width_spin.value = _last_tile_size.x
	tile_height_spin.value = _last_tile_size.y
	tile_size_popup.popup_centered(Vector2i(300, 220))


func _on_tileset_size_cancel_pressed() -> void:
	tile_size_popup.hide()


## 弹窗「确定」:按输入的瓦片宽高创建 TileSet,加入 StageData 并选中。
func _on_tileset_size_confirmed() -> void:
	var tileset := TilesetFactory.create_from_image(
		_pending_import_image, int(tile_width_spin.value), int(tile_height_spin.value))
	if tileset == null:
		_show_stage_hint("图片放不下一个瓦片,导入失败")
		return
	_last_tile_size = Vector2i(int(tile_width_spin.value), int(tile_height_spin.value))
	tile_size_popup.hide()
	# StageData.tilesets 只存可序列化元数据;运行时 TileSet/Image 在 _tileset_entries。
	var asset := TilesetAssetData.new()
	asset.asset_name = _pending_import_name
	asset.tile_width = int(tile_width_spin.value)
	asset.tile_height = int(tile_height_spin.value)
	stage.tilesets.append(asset)
	_tileset_entries.append({
		"name": _pending_import_name,
		"tileset": tileset,
		"image": _pending_import_image,
		"asset": asset,
	})
	# 瓦片集归属当前分镜的 stage,写入投影缓存(分镜切换后可继续编辑)。
	_tileset_entries_cache[stage] = _tileset_entries
	refresh_tileset_list()
	select_tileset(tileset)
	_show_stage_hint("已导入瓦片集:%s" % _pending_import_name)


## 重建「地图」分区瓦片集列表(名称 = 文件名,单选高亮)。
func refresh_tileset_list() -> void:
	for child in tileset_list.get_children():
		child.queue_free()
	for entry in _tileset_entries:
		var button := Button.new()
		button.text = entry.name
		button.toggle_mode = true
		button.button_group = _tileset_button_group
		button.tooltip_text = "选择此瓦片集"
		button.set_meta("entry", entry)
		button.pressed.connect(_on_tileset_pressed.bind(entry))
		tileset_list.add_child(button)
		if entry.tileset == _current_tileset:
			button.button_pressed = true


func _on_tileset_pressed(entry: Dictionary) -> void:
	select_tileset(entry.tileset)


## 选中瓦片集:记录为当前绘制来源,赋给全部图层(保证任何图层上绘制的瓦片立即渲染),
## 并重建瓦片选择网格。绘制结果归属 StageData.tilesets(导入时已 append)。
## 注意:这里只更新列表条目的选中态,不重建列表(避免导入流程中
## refresh_tileset_list 被连调两次时旧按钮仍在 queue_free 队列里造成重复)。
func select_tileset(tileset: TileSet) -> void:
	if tileset.get_source_count() <= 0:
		_show_stage_hint("瓦片集为空")
		return
	_current_tileset = tileset
	_current_source_id = tileset.get_source_id(0)
	_current_atlas_coords = Vector2i(-1, -1)
	for type in _tilemap_by_type:
		var tilemap: TileMapLayer = _tilemap_by_type[type]
		tilemap.tile_set = tileset
	_update_tileset_selection_states()
	rebuild_tile_grid()


## 按当前选中瓦片集更新瓦片集列表条目的按压态。
func _update_tileset_selection_states() -> void:
	for button in tileset_list.get_children():
		var entry: Dictionary = button.get_meta("entry")
		(button as Button).button_pressed = entry.tileset == _current_tileset


## 重建瓦片选择网格:每个瓦片一个按钮,显示瓦片小图,点击选中当前绘制瓦片。
## 瓦片集刚选中时自动选中第一个瓦片(has_tile 保证 (0,0) 存在)。
func rebuild_tile_grid() -> void:
	for child in tile_grid.get_children():
		child.queue_free()
	var image := _entry_image_for(_current_tileset)
	if _current_tileset == null or image == null:
		tile_picker_box.visible = false
		return
	var source := _current_tileset.get_source(_current_source_id)
	if source == null or not source is TileSetAtlasSource:
		tile_picker_box.visible = false
		return
	var atlas := source as TileSetAtlasSource
	var region := atlas.get_texture_region_size()
	var grid_size := atlas.get_atlas_grid_size()
	tile_grid.columns = clampi(grid_size.x, 1, TILE_GRID_MAX_COLUMNS)
	for y in grid_size.y:
		for x in grid_size.x:
			var coords := Vector2i(x, y)
			if not atlas.has_tile(coords):
				continue
			var button := Button.new()
			button.toggle_mode = true
			button.button_group = _tile_button_group
			button.tooltip_text = "选择此瓦片"
			button.custom_minimum_size = Vector2(TILE_PICKER_ICON_SIZE, TILE_PICKER_ICON_SIZE)
			button.icon = ImageTexture.create_from_image(
				image.get_region(Rect2(x * region.x, y * region.y, region.x, region.y)))
			button.pressed.connect(_on_tile_pressed.bind(coords))
			tile_grid.add_child(button)
	tile_picker_box.visible = true
	if tile_grid.get_child_count() > 0:
		(tile_grid.get_child(0) as Button).button_pressed = true
		_current_atlas_coords = Vector2i.ZERO


## 按瓦片集实例查源图(瓦片选择网格小图来源)。
func _entry_image_for(tileset: TileSet) -> Image:
	for entry in _tileset_entries:
		if entry.tileset == tileset:
			return entry.image
	return null


func _on_tile_pressed(coords: Vector2i) -> void:
	_current_atlas_coords = coords
	_show_stage_hint("已选择瓦片")


## 新建舞台后清空瓦片集相关状态(新 StageData 无瓦片集)。
## 注意:用「替换数组」而不是 in-place clear —— _tileset_entries 可能是
## 某分镜缓存的数组,原地清空会破坏其他分镜的投影缓存。
func clear_tileset_state() -> void:
	_current_tileset = null
	_current_source_id = -1
	_current_atlas_coords = Vector2i(-1, -1)
	_paint_button = -1
	_last_paint_cell = Vector2i(-1, -1)
	_tileset_entries = []
	tile_picker_box.visible = false
	for type in _tilemap_by_type:
		_tilemap_by_type[type].tile_set = null
	refresh_tileset_list()
	rebuild_tile_grid()


## ---- 地图绘制(舞台交互)----

## 舞台容器输入:按当前模式分发。
## 绘制模式(默认):左键按下/拖动绘制,右键按下/拖动擦除,作用于「当前图层」。
## 选择模式:左键点选/拖动演员,点空白取消选中;与绘制完全互斥(模式切换按钮)。
## 坐标换算:容器内鼠标位置 → 舞台坐标(SubViewportContainer stretch 会把舞台
## 等比缩放到容器,乘 舞台尺寸/容器尺寸 还原)→ 瓦片坐标(除以瓦片尺寸向下取整)。
func _on_stage_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) and not (event is InputEventMouseMotion):
		return
	if _playback_active:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			_show_stage_hint("播放中不可编辑")
		return
	if _stage_mode == STAGE_MODE_SELECT:
		_handle_select_mode_input(event)
		return
	var tile_size := _current_tileset.tile_size if _current_tileset != null else Vector2i(TILE_DEFAULT_SIZE, TILE_DEFAULT_SIZE)
	var cell := _container_pos_to_cell(event.position, tile_size)
	if event is InputEventMouseButton:
		var button_event := event as InputEventMouseButton
		if button_event.button_index == MOUSE_BUTTON_LEFT and button_event.pressed:
			_paint_button = MOUSE_BUTTON_LEFT
			_last_paint_cell = Vector2i(-1, -1)
			_paint_cell(cell)
		elif button_event.button_index == MOUSE_BUTTON_RIGHT and button_event.pressed:
			_paint_button = MOUSE_BUTTON_RIGHT
			_last_paint_cell = Vector2i(-1, -1)
			_erase_cell(cell)
		elif not button_event.pressed and button_event.button_index == _paint_button:
			_paint_button = -1
	elif event is InputEventMouseMotion and _paint_button != -1:
		if _paint_button == MOUSE_BUTTON_LEFT:
			_paint_cell(cell)
		elif _paint_button == MOUSE_BUTTON_RIGHT:
			_erase_cell(cell)


## 选择模式输入:左键按下命中演员则选中并开始拖动,未命中取消选中;
## 按住左键拖动移动选中演员(数据与节点同步更新);右键在选中模式无操作。
func _handle_select_mode_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button_event := event as InputEventMouseButton
		if button_event.button_index != MOUSE_BUTTON_LEFT:
			return
		if button_event.pressed:
			var stage_pos := _container_pos_to_stage_pos(button_event.position)
			var hit := _actor_at_stage_pos(stage_pos)
			if hit != null:
				select_actor(hit)
				_dragging_actor = true
				_drag_actor_offset = hit.position - stage_pos
			else:
				_deselect_actor()
				_dragging_actor = false
		else:
			_dragging_actor = false
	elif event is InputEventMouseMotion and _dragging_actor and _selected_actor != null \
			and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		var stage_pos := _container_pos_to_stage_pos((event as InputEventMouseMotion).position)
		_selected_actor.position = stage_pos + _drag_actor_offset
		apply_actor_transform(_selected_actor)
		_sync_props_position_values()


## 容器内坐标 → 舞台坐标(舞台坐标 = 容器坐标 × 舞台尺寸 ÷ 容器尺寸)。
func _container_pos_to_stage_pos(pos: Vector2) -> Vector2:
	var container_size := stage_viewport_container.size
	if container_size.x <= 0 or container_size.y <= 0:
		return Vector2(stage.width * 0.5, stage.height * 0.5)
	return pos * Vector2(stage.width, stage.height) / container_size


## 容器内坐标 → 瓦片坐标(复用舞台坐标换算)。
func _container_pos_to_cell(pos: Vector2, tile_size: Vector2i) -> Vector2i:
	var stage_pos := _container_pos_to_stage_pos(pos)
	return Vector2i(int(floor(stage_pos.x / tile_size.x)), int(floor(stage_pos.y / tile_size.y)))


## 在「当前图层」绘制一格;拖动去重(同一格不重复写)。
func _paint_cell(cell: Vector2i) -> void:
	if cell == _last_paint_cell:
		return
	_last_paint_cell = cell
	if _current_tileset == null:
		_show_stage_hint("请先导入瓦片集")
		return
	if _current_atlas_coords == Vector2i(-1, -1):
		_show_stage_hint("请先选择瓦片")
		return
	var tilemap: TileMapLayer = _tilemap_by_type.get(_current_layer_type)
	if tilemap == null:
		return
	tilemap.set_cell(cell, _current_source_id, _current_atlas_coords)


## 在「当前图层」擦除一格(写入无效源 id)。
func _erase_cell(cell: Vector2i) -> void:
	if cell == _last_paint_cell:
		return
	_last_paint_cell = cell
	var tilemap: TileMapLayer = _tilemap_by_type.get(_current_layer_type)
	if tilemap == null:
		return
	tilemap.set_cell(cell, INVALID_SOURCE_ID)


## 舞台工具条提示(1.5 秒后清除;期间若出现新提示则保留新提示)。
func _show_stage_hint(text: String) -> void:
	stage_hint_label.text = text
	get_tree().create_timer(BUTTON_FEEDBACK_SECONDS).timeout.connect(func() -> void:
		if is_instance_valid(stage_hint_label) and stage_hint_label.text == text:
			stage_hint_label.text = ""
	)


## ---- 演员系统 ----

## 舞台模式切换:绘制 ↔ 选择(按钮文字提示点击后进入的模式)。
func _on_mode_toggle_pressed() -> void:
	_stage_mode = STAGE_MODE_SELECT if _stage_mode == STAGE_MODE_DRAW else STAGE_MODE_DRAW
	mode_toggle_button.text = "绘制模式" if _stage_mode == STAGE_MODE_SELECT else "选择模式"
	_show_stage_hint("已切换到%s模式" % ("选择" if _stage_mode == STAGE_MODE_SELECT else "绘制"))


## 「导入演员」:打开角色图片选择对话框。
func _on_import_actor_pressed() -> void:
	actor_file_dialog.popup_centered(Vector2i(720, 480))


## 选定角色图片:加载图片创建 ActorDefinition(名称 = 文件名去扩展名),
## 加入素材库(episode.actor_definitions)并刷新「演员」分区列表。
func _on_actor_file_selected(path: String) -> void:
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		_show_stage_hint("图片加载失败")
		return
	var definition := ActorDefinition.new()
	definition.actor_name = path.get_file().get_basename()
	definition.texture = ImageTexture.create_from_image(image)
	episode.actor_definitions.append(definition)
	refresh_actor_list()
	_show_stage_hint("已导入演员:%s" % definition.actor_name)


## 重建「演员」分区列表:每个定义一个可拖拽条目(显示演员名)。
## 素材库归属 EpisodeData(跨分镜),新建舞台后仍保留。
func refresh_actor_list() -> void:
	for child in actors_list.get_children():
		child.queue_free()
	for definition in episode.actor_definitions:
		var entry: Button = ACTOR_ENTRY_SCRIPT.new()
		entry.definition = definition
		entry.pressed.connect(_on_actor_entry_pressed.bind(definition))
		actors_list.add_child(entry)
	actors_empty.visible = episode.actor_definitions.is_empty()


## 点击「演员」分区条目:给出提示(条目本身可拖拽创建实例)。
func _on_actor_entry_pressed(definition: ActorDefinition) -> void:
	_show_stage_hint("已选择演员:%s,拖到舞台创建实例" % definition.actor_name)


## 舞台容器收到素材库拖放:换算舞台坐标并创建演员实例,随后自动选中。
func _on_actor_dropped(definition: ActorDefinition, at_position: Vector2) -> void:
	if _playback_active:
		_show_stage_hint("播放中不可编辑")
		return
	var data := create_actor_instance(definition, _container_pos_to_stage_pos(at_position))
	select_actor(data)


## 创建演员实例:加入 StageData.actors 并创建对应 Sprite2D(挂在 StageActors 下)。
## 行为测试直接调用此函数模拟拖放。
func create_actor_instance(definition: ActorDefinition, stage_pos: Vector2) -> ActorInstanceData:
	var data := ActorInstanceData.new()
	data.definition = definition
	data.position = stage_pos
	if data.actor_id.is_empty():
		data.actor_id = "actor_%d" % Time.get_ticks_msec()
	stage.actors.append(data)
	_create_actor_sprite(data)
	return data


## 为实例创建舞台 Sprite2D 节点(offset 应用脚底定位点,节点位置即脚底位置)。
## 防御:definition 缺失(如旧档/手工构造数据的空定义)时跳过,不崩溃。
func _create_actor_sprite(data: ActorInstanceData) -> void:
	if data.definition == null:
		return
	var sprite := Sprite2D.new()
	sprite.texture = data.definition.texture
	sprite.offset = -data.definition.foot_offset
	stage_actors.add_child(sprite)
	_actor_sprite_by_data[data] = sprite
	apply_actor_transform(data)


## 数据 → 节点 的单一同步入口:位置/缩放/翻转/层级全部由实例数据驱动。
func apply_actor_transform(data: ActorInstanceData) -> void:
	var sprite := _actor_sprite_by_data.get(data) as Sprite2D
	if sprite == null:
		return
	sprite.position = data.position
	sprite.scale = data.scale
	sprite.flip_h = data.flip_h
	sprite.flip_v = data.flip_v
	sprite.z_index = data.z_index


## 舞台坐标命中测试:返回该点处的「最前」演员(Y 排序语义下 y 最大者 = 遮挡最前;
## 同名次时取树中靠后者),未命中返回 null。
func _actor_at_stage_pos(stage_pos: Vector2) -> ActorInstanceData:
	var best: ActorInstanceData
	var best_y := -INF
	for data in stage.actors:
		var sprite := _actor_sprite_by_data.get(data) as Sprite2D
		if sprite == null or sprite.texture == null:
			continue
		var half := Vector2((sprite.texture as Texture2D).get_size()) * data.scale.abs() * 0.5
		if stage_pos.x < data.position.x - half.x or stage_pos.x > data.position.x + half.x:
			continue
		if stage_pos.y < data.position.y - half.y or stage_pos.y > data.position.y + half.y:
			continue
		if data.position.y > best_y:
			best = data
			best_y = data.position.y
	return best


func select_actor(data: ActorInstanceData) -> void:
	_selected_actor = data
	# 演员与指令共用右侧属性面板,选中演员即收起指令表单。
	_selected_command = null
	update_props_panel()


func _deselect_actor() -> void:
	_selected_actor = null
	_dragging_actor = false
	update_props_panel()


## 刷新属性面板:无选中显示占位文案;有选中显示名称与位置/缩放/翻转控件。
## 程序性写入控件时置 _updating_props,避免 value_changed 回写造成递归。
func update_props_panel() -> void:
	actor_props_box.visible = _selected_actor != null
	_sync_props_panel_visibility()
	_update_selected_sprite_tint()
	if _selected_actor == null:
		return
	_updating_props = true
	actor_props_name.text = _selected_actor.definition.actor_name
	actor_props_pos_x.value = _selected_actor.position.x
	actor_props_pos_y.value = _selected_actor.position.y
	actor_props_scale_x.value = _selected_actor.scale.x
	actor_props_scale_y.value = _selected_actor.scale.y
	actor_props_flip_h.button_pressed = _selected_actor.flip_h
	actor_props_flip_v.button_pressed = _selected_actor.flip_v
	_updating_props = false


## 拖动移动时仅刷新位置两个 SpinBox(不触发回写)。
func _sync_props_position_values() -> void:
	if _updating_props or _selected_actor == null:
		return
	_updating_props = true
	actor_props_pos_x.value = _selected_actor.position.x
	actor_props_pos_y.value = _selected_actor.position.y
	_updating_props = false


## 选中反馈:选中演员立绘轻微蓝白提亮,取消选中恢复原色。
func _update_selected_sprite_tint() -> void:
	for data in _actor_sprite_by_data:
		var sprite := _actor_sprite_by_data[data] as Sprite2D
		if sprite != null:
			sprite.self_modulate = SELECTED_ACTOR_TINT if data == _selected_actor else Color.WHITE


func _on_actor_props_pos_x_changed(value: float) -> void:
	if _updating_props or _selected_actor == null:
		return
	_selected_actor.position.x = value
	apply_actor_transform(_selected_actor)


func _on_actor_props_pos_y_changed(value: float) -> void:
	if _updating_props or _selected_actor == null:
		return
	_selected_actor.position.y = value
	apply_actor_transform(_selected_actor)


func _on_actor_props_scale_x_changed(value: float) -> void:
	if _updating_props or _selected_actor == null:
		return
	_selected_actor.scale.x = value
	apply_actor_transform(_selected_actor)


func _on_actor_props_scale_y_changed(value: float) -> void:
	if _updating_props or _selected_actor == null:
		return
	_selected_actor.scale.y = value
	apply_actor_transform(_selected_actor)


func _on_actor_props_flip_h_toggled(pressed: bool) -> void:
	if _updating_props or _selected_actor == null:
		return
	_selected_actor.flip_h = pressed
	apply_actor_transform(_selected_actor)


func _on_actor_props_flip_v_toggled(pressed: bool) -> void:
	if _updating_props or _selected_actor == null:
		return
	_selected_actor.flip_v = pressed
	apply_actor_transform(_selected_actor)


## 属性面板「删除演员」按钮:删除选中实例。
func _delete_selected_actor() -> void:
	if _selected_actor != null:
		delete_actor(_selected_actor)


## 删除演员实例:从 StageData.actors 移除并释放舞台节点;若正选中则取消选中。
## 播放期间拒绝删除(舞台数据播放中不可写)。
func delete_actor(data: ActorInstanceData) -> void:
	if _playback_active:
		_show_stage_hint("播放中不可编辑")
		return
	if not stage.actors.has(data):
		return
	stage.actors.erase(data)
	var sprite := _actor_sprite_by_data.get(data) as Sprite2D
	if sprite != null and is_instance_valid(sprite):
		sprite.queue_free()
	_actor_sprite_by_data.erase(data)
	if _selected_actor == data:
		_selected_actor = null
		_dragging_actor = false
		update_props_panel()


## 键盘 Delete:优先删除选中指令(指令时间轴),否则删除选中演员。
## 焦点控件未消费该键时才触发(如属性 SpinBox 编辑中不删除);
## 属性面板按钮与列表行内按钮为主操作路径,快捷键为辅助。
func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo \
		and event.keycode == KEY_DELETE):
		return
	if _selected_command != null:
		_delete_selected_command()
		get_viewport().set_input_as_handled()
		return
	if _selected_actor != null:
		_delete_selected_actor()
		get_viewport().set_input_as_handled()


## 新建舞台后清空演员实例相关状态。素材库(episode.actor_definitions)跨分镜共用,
## 本函数只清空舞台实例、舞台节点与选中态,不触碰素材库( 归属语义)。
func clear_actor_state() -> void:
	_selected_actor = null
	_dragging_actor = false
	stage.actors.clear()
	clear_actor_sprites()
	refresh_actor_list()
	update_props_panel()


## ---- 导出( )----

## 「导出」:打开导出弹窗,并执行一次 ffmpeg 检测(结果影响 MP4 合成提示,
## PNG 序列 + WAV 始终可用,提示仅告知不设禁用)。
func _on_export_pressed() -> void:
	if _exporting:
		export_popup.status_label.text = "正在导出中,请稍候"
		return
	_ffmpeg_available = ExportService.check_ffmpeg()
	export_popup.prepare(_ffmpeg_available)
	export_popup.popup_centered(Vector2i(440, 380))


## 弹窗「开始导出」(export_started 信号):拒绝空剧集 → 自动保存最新内存
## 状态(用户改动后未按「保存」直接导出也不丢内容)→ 校验输出目录 →
## 清理旧输出 → 启动窗口模式渲染进程(不阻塞 UI)→ 开启进度轮询。
func _on_export_started(settings: Dictionary) -> void:
	if _exporting:
		return
	# 空剧集先拒绝:避免自动保存把空剧集覆盖到磁盘旧存档。
	if episode.shots.is_empty():
		export_popup.set_exporting(false, "请先创建分镜后再导出")
		return
	# 导出前自动保存:消除「磁盘存档 ≠ 内存编辑」的脱节。此后校验与帧数
	# 估算都基于刚落盘的状态(与内存一致),「存档不存在」仅剩防御意义。
	if _save_episode_to_disk() != OK:
		export_popup.set_exporting(false, "自动保存失败,无法导出")
		return
	var out_dir := str(settings.get("out_dir", ""))
	# 先创建输出目录再校验:全新用户数据目录首次导出时 user://exports 尚不存在,
	# validate_export 的 DirAccess.open 会失败而误报「输出目录不可用」。
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var validation := ExportService.validate_export(SAVE_PATH, out_dir)
	if not validation.ok:
		export_popup.set_exporting(false, str(validation.message))
		return
	if not FileAccess.file_exists(EXPORT_GODOT_EXE):
		export_popup.set_exporting(false, "未找到 Godot 引擎,无法启动导出")
		return
	var fps := int(settings.get("fps", 30))
	var preset := str(settings.get("preset", "16_9"))
	_export_fps = fps
	_export_dir = out_dir
	_export_total_frames = ExportService.estimate_total_frames(episode.shots, fps)
	_export_out_prefix = out_dir.trim_suffix("/") + "/" + EXPORT_OUT_BASE
	_purge_old_export_files()
	# 9:16 竖屏输出:Movie Writer 输出分辨率锁定项目设置(1920×1080),须用
	# 临时项目副本(视口 1080×1920)启动渲染进程,见 prepare_vertical_project。
	var project_path := ProjectSettings.globalize_path("res://")
	_export_vertical_project = preset == "9_16"
	if _export_vertical_project:
		project_path = ExportService.prepare_vertical_project()
		if project_path.is_empty():
			_export_vertical_project = false
			export_popup.set_exporting(false, "9:16 导出环境准备失败")
			return
	var cmd := ExportService.build_render_command(
		EXPORT_GODOT_EXE, project_path,
		SAVE_PATH, preset, fps, _export_out_prefix + ".png")
	_export_pid = OS.create_process(cmd[0], cmd.slice(1))
	if _export_pid <= 0:
		_export_pid = -1
		if _export_vertical_project:
			ExportService.remove_vertical_project()
			_export_vertical_project = false
		export_popup.set_exporting(false, "导出进程启动失败")
		return
	_exporting = true
	_export_stage = "render"
	_compose_attempted = false
	export_button.disabled = true
	var status := "正在渲染 %d 帧(%d fps)" % [_export_total_frames, fps]
	if preset == "9_16":
		status += "。9:16 竖屏 1080×1920 输出"
	export_popup.set_exporting(true, status)
	_start_export_poll()


func _start_export_poll() -> void:
	if _export_poll_timer == null:
		_export_poll_timer = Timer.new()
		_export_poll_timer.wait_time = EXPORT_POLL_INTERVAL
		_export_poll_timer.timeout.connect(_poll_export_progress)
		add_child(_export_poll_timer)
	_export_poll_timer.start()


## 进度轮询(每 0.2s):统计输出目录 PNG 帧数推进进度条;渲染进程结束后
## 若 ffmpeg 可用则异步合成 MP4(同一轮询驱动),否则直接收尾。
func _poll_export_progress() -> void:
	if not _exporting or _export_pid <= 0:
		return
	var count := _count_export_frames()
	if _export_stage == "render":
		var ratio := float(count) / float(maxi(_export_total_frames, 1))
		export_popup.progress_bar.value = clampf(ratio, 0.0, 1.0)
		export_popup.status_label.text = "渲染中:%d / %d 帧" % [count, _export_total_frames]
	if OS.is_process_running(_export_pid):
		return
	if _export_stage == "compose":
		_finish_export(count)
		return
	# 渲染进程已结束:有帧且 ffmpeg 可用则合成 MP4,否则直接完成。
	# 注意:ffmpeg 需要真实文件系统路径,user:// 前缀必须 globalize。
	if _ffmpeg_available and count > 0:
		_export_stage = "compose"
		_compose_attempted = true
		var base := ProjectSettings.globalize_path(_export_out_prefix)
		var ff_cmd := ExportService.build_ffmpeg_command(
			base + "%08d.png",
			base + ".wav",
			base + ".mp4",
			_export_fps)
		var ff_pid := OS.create_process(ff_cmd[0], ff_cmd.slice(1))
		if ff_pid <= 0:
			_finish_export(count)
			return
		_export_pid = ff_pid
		export_popup.status_label.text = "正在合成 MP4…"
		return
	_finish_export(count)


## 导出收尾:构造结果字典,经弹窗 export_finished 信号刷新完成状态
## (文件位置 + 打开文件夹按钮)并恢复按钮可用态。文件路径以真实
## 文件系统路径展示,方便用户直接前往。
func _finish_export(frame_count: int) -> void:
	_exporting = false
	_export_stage = ""
	_export_pid = -1
	if _export_vertical_project:
		ExportService.remove_vertical_project()
		_export_vertical_project = false
	if _export_poll_timer != null and _export_poll_timer.is_inside_tree():
		_export_poll_timer.stop()
	export_button.disabled = false
	var out_dir_abs := ProjectSettings.globalize_path(_export_dir)
	# 渲染进程退出但未产出任何帧:视为异常(进程崩溃 / 参数错误),不显示
	# 完成文案与打开文件夹按钮,进度条不强制置满。
	if frame_count <= 0:
		export_popup.export_finished.emit({
			"ok": false,
			"message": "渲染进程异常退出,未生成帧",
			"png_dir": out_dir_abs,
			"png_count": 0,
		})
		return
	var result := {"ok": true, "message": "", "png_dir": out_dir_abs, "png_count": frame_count}
	if _ffmpeg_available and frame_count > 0 \
			and FileAccess.file_exists(_export_out_prefix + ".mp4"):
		result["wav_path"] = ProjectSettings.globalize_path(_export_out_prefix + ".wav")
		result["mp4_path"] = ProjectSettings.globalize_path(_export_out_prefix + ".mp4")
		result["message"] = "完成:MP4 / PNG / WAV 已输出到 %s" % out_dir_abs
	else:
		result["wav_path"] = ProjectSettings.globalize_path(_export_out_prefix + ".wav")
		var kind := "PNG 序列 + WAV"
		if not _ffmpeg_available:
			kind += "(未检测到 FFmpeg)"
		elif _compose_attempted:
			kind += "(MP4 合成失败,请查看 FFmpeg 输出)"
		result["message"] = "完成:%s 已输出到 %s" % [kind, out_dir_abs]
	export_popup.export_finished.emit(result)


## 导出完成(弹窗 export_finished 信号):刷新弹窗状态与文件位置。
func _on_export_finished(result: Dictionary) -> void:
	export_popup.set_finished(result)


## 取消导出(弹窗「取消」/关闭按钮):结束渲染或合成进程,保留已生成帧,
## 状态提示「已取消导出」;非导出态直接关闭弹窗。
func _on_export_cancel_pressed() -> void:
	if _exporting:
		if _export_pid > 0:
			OS.kill(_export_pid)
		_exporting = false
		_export_stage = ""
		_export_pid = -1
		if _export_vertical_project:
			ExportService.remove_vertical_project()
			_export_vertical_project = false
		if _export_poll_timer != null and _export_poll_timer.is_inside_tree():
			_export_poll_timer.stop()
		export_button.disabled = false
		export_popup.set_exporting(false, "已取消导出,已生成帧保留在输出目录")
		return
	export_popup.hide()


## 统计输出目录中匹配当前输出前缀的 PNG 帧数(前缀 + 扩展名匹配,
## 兼容 PNGWAV writer 的 %08d 帧命名,不依赖具体位数)。
func _count_export_frames() -> int:
	var count := 0
	var dir := DirAccess.open(_export_dir)
	if dir == null:
		return 0
	dir.list_dir_begin()
	var file := dir.get_next()
	while file != "":
		if file.begins_with(EXPORT_OUT_BASE) and file.ends_with(".png"):
			count += 1
		file = dir.get_next()
	dir.list_dir_end()
	return count


## 导出前清理同名前缀的旧输出(PNG 帧 / WAV / MP4):Movie Writer 只清理
## 从 0 起连续存在的帧文件( 源码核实),更高序号残留帧会混入
## 本轮进度统计,故先整体清除。
func _purge_old_export_files() -> void:
	var dir := DirAccess.open(_export_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var file := dir.get_next()
	while file != "":
		if file.begins_with(EXPORT_OUT_BASE) \
				and (file.ends_with(".png") or file.ends_with(".wav") or file.ends_with(".mp4")):
			dir.remove(file)
		file = dir.get_next()
	dir.list_dir_end()


## ---- 字幕安全区( )----

## 创建字幕安全区参考线(浅色半透明横线,位于舞台底部 15% 处,仅编辑器
## 预览,不进入导出)。实现选择:半透明 ColorRect 挂在 StageViewportWrap
## (与 SubtitleOverlay 同层,锚点定位到 SAFE_AREA_TOP_RATIO 高度),比
## CanvasItem 自绘更简单,且随容器布局自动拉伸。
func _create_safe_area_line() -> void:
	_safe_area_line = ColorRect.new()
	_safe_area_line.name = "SafeAreaLine"
	_safe_area_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_area_line.color = Color(1.0, 1.0, 0.7, 0.35)
	_safe_area_line.anchor_left = 0.0
	_safe_area_line.anchor_right = 1.0
	_safe_area_line.anchor_top = SAFE_AREA_TOP_RATIO
	_safe_area_line.anchor_bottom = SAFE_AREA_TOP_RATIO
	_safe_area_line.offset_top = -1.0
	_safe_area_line.offset_bottom = 1.0
	stage_viewport_wrap.add_child(_safe_area_line)
	_safe_area_line.visible = safe_area_check.button_pressed


## 「显示字幕安全区」开关:显示/隐藏参考线(仅预览辅助)。
func _on_safe_area_toggled(pressed: bool) -> void:
	if _safe_area_line != null:
		_safe_area_line.visible = pressed


## ---- AI 剧本拆解( )----

## 「AI 剧本」:构造 context 注入弹窗并打开。context 含素材库演员名与
## 演员 id 映射、动画白名单(待机/行走/挥手/攻击/受击)、舞台尺寸与分镜
## 时长上限。演员名与 id 映射严格来自素材库/舞台实例,不做任何伪造:
## 素材库为空时 actor_names 为空数组,由 FakeAiProvider 如实提示
## 「素材库没有演员,请先导入演员再生成」(Fix round 1:移除「主角」回退)。
func _on_ai_pressed() -> void:
	## 播放中禁止打开 AI 弹窗:播放态应用分镜会被 _append_shot_undoable
	## 静默拒绝,先拦截避免「已应用」状态不符(Final review fix)。
	if _playback_active:
		_show_button_feedback(ai_button, "播放中不可使用 AI 剧本")
		return
	var actor_names: Array = []
	var actor_ids_by_name: Dictionary = {}
	for definition in episode.actor_definitions:
		if definition.actor_name.is_empty():
			continue
		actor_names.append(definition.actor_name)
	for actor in stage.actors:
		if actor.definition != null and not actor.definition.actor_name.is_empty():
			actor_ids_by_name[actor.definition.actor_name] = actor.actor_id
	var context := {
		"actor_names": actor_names,
		"actor_ids_by_name": actor_ids_by_name,
		"animation_names": [
			PlaybackController.ANIM_IDLE, PlaybackController.ANIM_WALK,
			PlaybackController.ANIM_WAVE, PlaybackController.ANIM_ATTACK,
			PlaybackController.ANIM_HIT],
		"stage_size": Vector2(stage.width, stage.height),
		"shot_duration_limit": 10.0,
	}
	ai_popup.prepare(context)
	ai_popup.popup_centered(Vector2(560, 640))


## 弹窗确认应用:把每个候选分镜追加到分镜列表(单步撤销逐条追加)。
## 候选分镜沿用当前分镜的舞台(深复制,与「新建分镜」同一语义);当前
## 分镜不存在(空剧集)时保持候选默认新舞台。AI 逻辑全部在弹窗内,
## 不改变任何既有手动功能路径。
func _on_ai_apply_requested(shots: Array[ShotData]) -> void:
	for shot in shots:
		var current := _current_shot()
		if current != null and current.stage != null:
			shot.stage = StageSnapshot.duplicate_stage(current.stage)
		_append_shot_undoable(shot, "应用 AI 分镜")
