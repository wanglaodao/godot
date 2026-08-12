# tests(测试目录)

本目录用于存放自动化测试，覆盖「漫剧导演台」插件的核心逻辑。

- 当前使用 Godot 内置测试能力(脚本 `extends SceneTree`,不依赖第三方框架)。
- `tests/test_episode_data.gd`:阶段 1 主界面按钮流程与 EpisodeData/ShotData 保存-加载回环,共 28 项断言。
- `tests/test_stage_data.gd`:阶段 2 舞台/图层/新建舞台,共 41 项断言。
- `tests/test_tile_paint.gd`:瓦片集导入、瓦片绘制/擦除、坐标换算与提示,共 40 项断言。
- `tests/test_actor_system.gd`:演员导入/拖放/变换/Y 排序遮挡/属性面板/删除,共 68 项断言。
- `tests/test_persistence.gd`:持久化保存-加载深比较闭环,共 73 项断言。
- `tests/test_command_data.gd`:阶段 3/4 数据模型扩展(CommandData/ShotData 新字段、actor_id、StageSnapshot 深复制、say/attack/take_hit/camera_shake/play_sound 常量与字段)与保存-加载回环,共 30 项断言。
- `tests/test_playback_controller.gd`:确定性播放状态计算(指令排序/线性插值/内置动作/字幕/震动/攻击前移/受击后退),共 38 项断言。
- `tests/test_shot_management.gd`:分镜管理 UI(复制/重命名/上移下移/删除/选中切换投影),共 17 项断言。
- `tests/test_timeline_ui.gd`:指令时间轴 UI(播放头定位/添加指令/属性表单/删除),共 13 项断言。
- `tests/test_playback_controls.gd`:播放控制(播放/暂停/停止/从头播放)、撤销/重做(指令增删改、分镜删除)与加载清空历史,共 35 项断言。
- `tests/test_subtitle_overlay.gd`:阶段 4 字幕条/对白/打斗组合/属性表单(纯中文摘要、字幕窗口内显示窗口外隐藏、组合单次撤销、表单写回、连续输入合并单次撤销、对白时长估算),共 22 项断言。
- `tests/test_export_service.gd`:阶段 5 导出服务(ffmpeg 检测、渲染命令/MP4 合成命令构造、总帧数估算(逐分镜 ceil 求和)、存档与输出目录校验、9:16 临时项目副本准备),共 21 项断言。
- `tests/test_render_scene.gd`:阶段 5 导出渲染场景(场景加载、Background/StageFit/StageContent 节点结构、四图层、演员容器、字幕条、无演员构建、整数帧计数与分镜边界),共 11 项断言。
- `tests/test_export_popup.gd`:阶段 5 导出弹窗(节点与默认值、ffmpeg 检测存储、无存档自动保存后导出、内存编辑未保存自动落盘、9:16 竖屏提示、全新输出目录首次导出、渲染崩溃按失败上报),共 22 项断言。
- `tests/test_export_integration.gd`:阶段 5 集成验收(真实 Movie Writer 导出:3 分镜 × 1 秒 @10fps = 30 帧,重复导出两次帧数一致 + WAV 存在;导出进程使用窗口模式 GUI exe,`--headless` 下 Movie Writer 会崩溃),共 6 项断言。
- `tests/test_ai_settings.gd`:阶段 6 AI 本机设置(默认值、保存/加载回环、密钥文件位于项目目录之外、清空删除配置文件),共 11 项断言。
- `tests/test_fake_ai_provider.gd`:阶段 6 本地假数据 Provider(无演员/空剧本/已取消中文错误、按句生成候选分镜、说话者轮流、时间不越界、最多 5 分镜、JSON 可解析),共 18 项断言。
- `tests/test_script_validator.gd`:阶段 6 AI JSON→指令校验(合法转换/旁白/白名单/负数时间/超时长/未知角色/未知动画/缺台词/坏位置/非 JSON/多错误收集/creation_index 重置/缺省时长/空 shots 拒绝),共 30 项断言。
- `tests/test_openai_ai_provider.gd`:阶段 6 OpenAI 兼容 Provider(未配置立即中文错误不发网络、display_name、prompt 含剧本/演员/动画/指令/JSON 字样、URL 构造),共 11 项断言。
- `tests/test_ai_service.gd`:阶段 6 AI 编排服务(本地端到端生成候选、非 JSON 校验拒绝、可重试错误 3 次后成功、无 provider 中文错误、未配置 openai 中文错误),共 10 项断言。
- `tests/test_ai_popup.gd`:阶段 6 AI 建议弹窗(AI 按钮/弹窗节点、打开注入 context、本地演示生成 2 候选、应用追加分镜、撤销回退、空剧本提示、手动功能不受影响),共 16 项断言。
- 合计 21 套测试共 561 项断言。
- `tests/smoke_export_9_16.gd`:9:16 竖屏导出冒烟(经临时项目副本输出真实 1080×1920,30 帧 + WAV;窗口模式,耗时约 30 秒),不计入上述 15 套合计断言。
- 运行方法:`godot --headless --path . --script tests/<test>.gd`(退出码 0 表示全部通过;`test_export_integration.gd` 会启动两个窗口模式渲染进程,耗时约 1-2 分钟)。
