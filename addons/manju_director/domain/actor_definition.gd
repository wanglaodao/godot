class_name ActorDefinition
extends Resource

## 演员定义(素材库条目):显示名 + 立绘纹理 + 脚底定位点 + 纹理落盘路径。
## MVP 只做静态立绘(立绘 = Sprite2D 纹理);方向动画、动作集合属于 -4。
## 持久化( ):texture(ImageTexture)为运行时态,不参与 .tres 序列化;
## 源图按 image_path 落盘(user://assets/actors/<名称>.png),保存时写入、
## 加载时由 main_screen 从 image_path 重建 ImageTexture。
## @export 使字段可被 ResourceSaver 序列化。

@export var actor_name: String = "演员"
## 立绘纹理(运行时态):导入/加载时由 main_screen 从 image_path 重建,
## 不作为存档字段,避免 ImageTexture 原始像素内联进 .tres。
var texture: Texture2D
## 立绘源图落盘路径(user://assets/actors/<名称>.png),保存时写入、加载时读回。
@export var image_path: String = ""
## 脚底定位点,相对 Sprite2D 中心(正值表示脚底在中心下方)。
## 创建演员节点时以 sprite.offset = -foot_offset 应用,使节点 position 落在脚底,
## Y 排序遮挡以脚底为准。MVP 固定为默认值,不开放属性面板编辑。
@export var foot_offset: Vector2 = Vector2.ZERO
