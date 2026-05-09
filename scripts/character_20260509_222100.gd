# SPDX-License-Identifier: MIT
# SPDX-FileCopyrightText: 2025 MizunagiKB <mizukb@live.jp>
extends Node2D

# ====================== 可配置参数（在主场景也能改） ======================
@export var default_container_width: float = 600.0  # 默认显示宽度
@export var default_container_height: float = 800.0 # 默认显示高度
@export var show_debug_ui: bool = true # 是否显示动作/表情调试列表
@export var model_asset_path: String = "res://live2d/mao_pro_zh/runtime/mao_pro.model3.json"
# ===================================================================

# 节点自动绑定
@onready var model_container: SubViewportContainer = $ModelContainer
@onready var model_viewport: SubViewport = $ModelContainer/ModelViewport
@onready var live2d_model: GDCubismUserModel = $ModelContainer/ModelViewport/GDCubismUserModel
@onready var debug_ui: Control = $DebugUI
@onready var target_point: GDCubismEffectTargetPoint = $ModelContainer/ModelViewport/GDCubismUserModel/GDCubismEffectTargetPoint

var _is_fitted: bool = false
var _last_container_size: Vector2 = Vector2.ZERO # 记录上一次的容器尺寸
var color_h: float = 0.0

func _ready() -> void:
    # 1. 初始化容器尺寸（SubViewportContainer 唯一支持的尺寸控制方式）
    if model_container.offset_right <= 40.0 and model_container.offset_bottom <= 40.0:
        model_container.offset_right = default_container_width
        model_container.offset_bottom = default_container_height
    
    # 记录初始尺寸
    _last_container_size = Vector2(model_container.offset_right, model_container.offset_bottom)
    
    # 2. 视口尺寸和容器保持一致
    model_viewport.size = _last_container_size
    
    # 3. 控制调试UI显示
    debug_ui.visible = show_debug_ui
    
    # 4. 加载模型
    #if model_asset_path != "":
        #live2d_model.assets = model_asset_path
    model3_search("res://live2d")
    # 5. 执行初始化
    setup()


func model3_search(dirname: String):

    var dir: DirAccess = DirAccess.open(dirname)
    if dir == null:
        return

    dir.list_dir_begin()
    var name = dir.get_next()
    while name != "":
        if dir.current_is_dir():
            model3_search(dirname.path_join(name))
        else:
            if name.ends_with(".model3.json"):
                print(dirname.path_join(name))
                $DebugUI/ItemListModel.add_item(dirname.path_join(name))
        name = dir.get_next()


func setup(pathname: String = ""):
    # 填充动作列表
    if pathname != "":
        live2d_model.assets = pathname
    var idx = 0
    var dict_motion = live2d_model.get_motions()
    $DebugUI/ItemListMotion.clear()
    for k in dict_motion.keys():
        for v in range(dict_motion[k]):
            $DebugUI/ItemListMotion.add_item("%s_%d" % [k, v])
            $DebugUI/ItemListMotion.set_item_metadata(idx, {"group": k, "no": v})
            idx += 1
    
    # 填充表情列表
    $DebugUI/ItemListExpression.clear()
    for item in live2d_model.get_expressions():
        $DebugUI/ItemListExpression.add_item(item)

# 核心：模型自动适配（只适配自己的容器，和全局窗口无关）
func recalc_model_position():
    if live2d_model.assets == "":
        return
    
    var canvas_info: Dictionary = live2d_model.get_canvas_info()
    if canvas_info.is_empty():
        return
    
    print("执行模型适配：", canvas_info)
    var container_size = Vector2(model_container.offset_right, model_container.offset_bottom)
    
    var model_size = canvas_info.size_in_pixels
    
    # 计算缩放比例，保证模型完整显示在容器里
    var scale = min(container_size.x / model_size.x, container_size.y / model_size.y)
    print("container_size: "+str(container_size))
    print("scale: "+str(scale))
    print("model_size: "+str(model_size))
    # 模型在自己的容器里居中
    live2d_model.scale = Vector2(scale, scale)
    live2d_model.position = container_size / 2.0
    
    # 同步更新视口尺寸
    model_viewport.size = container_size
    
    _is_fitted = true

# 关键修正：鼠标跟随只在自己的容器内生效，导入主场景不会错位
func _input(event):
    if not _is_fitted:
        return
    
    if event is InputEventMouseMotion:
        # 先把全局鼠标位置转换成ModelContainer的局部坐标
        var container_local_pos = model_container.get_local_mouse_position()
        
        # 再转换成模型的局部坐标，并Y轴翻转
        var model_local_pos = live2d_model.to_local(container_local_pos) * Vector2(1, -1)
        
        # 归一化到-1~1范围
        target_point.set_target(model_local_pos.normalized())

# 鼠标离开自己的容器时回到正面
func _on_mouse_exited():
    target_point.set_target(Vector2.ZERO)

func _process(delta):
    # 1. 模型加载完成后自动执行一次适配
    if not _is_fitted:
        var canvas_info = live2d_model.get_canvas_info()
        if not canvas_info.is_empty():
            recalc_model_position()
    
    # 2. 检测容器尺寸变化，自动重新适配（替代不存在的rect_size_changed信号）
    var current_size = Vector2(model_container.offset_right, model_container.offset_bottom)
    if current_size != _last_container_size:
        _last_container_size = current_size
        recalc_model_position()

# 选择动作并播放
func _on_item_list_motion_item_selected(index):
    var motion = $DebugUI/ItemListMotion.get_item_metadata(index)
    live2d_model.start_motion(motion.group, motion.no, GDCubismUserModel.PRIORITY_FORCE)

# 选择表情并播放
func _on_item_list_expression_item_selected(index):
    var expression_id = $DebugUI/ItemListExpression.get_item_text(index)
    live2d_model.start_expression(expression_id)

# ====================== 公共方法（主场景调用更方便） ======================
# 在主场景里调用这个方法来设置模型显示尺寸
func set_container_size(width: float, height: float):
    model_container.offset_right = width
    model_container.offset_bottom = height


func _on_DebugUI_item_list_motion_item_clicked(index: int, at_position: Vector2, mouse_button_index: int) -> void:
    var motion = $DebugUI/ItemListMotion.get_item_metadata(index)
    live2d_model.start_motion(motion.group, motion.no, GDCubismUserModel.PRIORITY_FORCE)



func _on_DebugUI_item_list_expression_item_clicked(index: int, at_position: Vector2, mouse_button_index: int) -> void:
    var expression_id = $DebugUI/ItemListExpression.get_item_text(index)
    live2d_model.start_expression(expression_id)


func _on_item_list_model_item_selected(index: int) -> void:
    print(index)
    setup($DebugUI/ItemListModel.get_item_text(index))
