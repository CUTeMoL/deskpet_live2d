extends Node2D

# ====================== 可配置参数（在主场景也能改） ======================
@export var default_container_width: float = 400.0  # 默认显示宽度
@export var default_container_height: float = 600.0 # 默认显示高度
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
    GlobalSignal.motion_play.connect(live2d_model.start_motion)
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
    var file_name = dir.get_next()
    while file_name != "":
        if dir.current_is_dir():
            model3_search(dirname.path_join(file_name))
        else:
            if file_name.ends_with(".model3.json"):
                print(dirname.path_join(file_name))
                $DebugUI/ItemListModel.add_item(dirname.path_join(file_name))
        file_name = dir.get_next()


func setup(pathname: String = ""):
    # 1. 初始化容器尺寸（SubViewportContainer 唯一支持的尺寸控制方式）
    if model_container.offset_right <= 40.0 and model_container.offset_bottom <= 40.0:
        model_container.offset_right = default_container_width
        model_container.offset_bottom = default_container_height
    print("容器X:"+str(model_container.offset_right))
    
    # 记录初始尺寸
    _last_container_size = Vector2(model_container.offset_right, model_container.offset_bottom)
    
    # 2. 视口尺寸和容器保持一致
    model_viewport.size = _last_container_size
    
    # 3. 控制调试UI显示
    debug_ui.visible = show_debug_ui
    
    # 填充动作列表
    if pathname != "":
        target_point.set_target(Vector2(0, 0))
        live2d_model.assets = pathname
        
    var idx = 0
    var dict_motion = live2d_model.get_motions()
    $DebugUI/ItemListMotion.clear()
    for k in dict_motion.keys():
        for v in range(dict_motion[k]):
            
            idx = $DebugUI/ItemListMotion.add_item("%s_%d" % [k, v])
            $DebugUI/ItemListMotion.set_item_metadata(idx, {"group": k, "no": v})
            #idx += 1
            print(idx)
    print(dict_motion)
    # 填充表情列表
    $DebugUI/ItemListExpression.clear()
    for item in live2d_model.get_expressions():
        $DebugUI/ItemListExpression.add_item(item)
    recalc_model_position()

    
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
    var model_scale = min(container_size.x / model_size.x, container_size.y / model_size.y)
    var headArea2D_scale = min( container_size.x, container_size.y)
    print("container_size: "+str(container_size))
    print("scale: "+str(model_scale))
    print("model_size: "+str(model_size))
    # 模型在自己的容器里居中
    live2d_model.scale = Vector2(model_scale, model_scale)
    live2d_model.position = container_size / 2.0
    
    #$ModelContainer/ModelViewport/HeadArea2D.scale = Vector2(headArea2D_scale, headArea2D_scale)
    #print("HeadArea2D_scale:"+str($ModelContainer/ModelViewport/HeadArea2D.scale))

    $ModelContainer/HeadArea2D.position = container_size / 2.0
    print("HeadArea2D_position:"+str($ModelContainer/HeadArea2D.position))
    # 同步更新视口尺寸
    model_viewport.size = container_size
    target_point.set_target(Vector2(0, 0))
    if $DebugUI/ItemListMotion.item_count != 0:
        var dict_motion = live2d_model.get_motions()
        for k in dict_motion.keys():
            for v in range(dict_motion[k]):
                GlobalSignal.motion_play.emit(k,v,live2d_model.PRIORITY_NORMAL)
    _is_fitted = true

# 关键修正：鼠标跟随只在自己的容器内生效，导入主场景不会错位
func _input(event):
    if not _is_fitted:
        return

    if event is InputEventMouseMotion :
        # ✅ 第一步：先把全局鼠标坐标转换成【容器的局部坐标】
        # 这是最关键的一步！容器没有缩放，坐标永远准确
        
        var container_local_pos = model_container.get_local_mouse_position()
        
        # ✅ 第二步：把容器坐标转换成【视口的相对坐标】(0~1范围)
        # 这样完全不受模型缩放和位置的影响，切换人物永远正常
        var relative_x = container_local_pos.x / model_container.offset_right
        var relative_y = container_local_pos.y / model_container.offset_bottom
        
        # ✅ 第三步：转换成模型需要的-1~1范围，并Y轴翻转
        # 模型坐标系：中心是(0,0)，Y轴朝上
        var target_x = (relative_x - 0.5) * 2.0
        var target_y = (0.5 - relative_y) * 2.0
        #print("container_local_pos:"+str(container_local_pos))
        #print("容器的局部坐标:"+str(container_local_pos))
        #print("视口的相对坐标:"+str(relative_x)+","+str(relative_y))
        #print("模型坐标系:"+str(target_x)+","+str(target_y))
        
        # ✅ 限制在-1~1范围内，防止鼠标移出容器后模型过度转动
        target_x = clamp(target_x, -1.0, 1.0)
        target_y = clamp(target_y, -1.0, 1.0)
        
        # 设置目标点
        print(Vector2(target_x, target_y))
        if container_local_pos.x < model_container.offset_right:
            target_point.set_target(Vector2(target_x, target_y))
        
        
    
# 鼠标离开自己的容器时回到正面
func _on_model_container_mouse_exited() -> void:
    target_point.set_target(Vector2.ZERO)
    if $DebugUI/ItemListMotion.item_count != 0:
        _on_item_list_motion_item_selected( randi() % $DebugUI/ItemListMotion.item_count)

func _process(_delta):
    pass

func print_live2d_params(prefix: String = "") -> void:
    print(
        prefix,
        " ParamAngleX=", live2d_model.get("ParamAngleX"),
        " ParamAngleY=", live2d_model.get("ParamAngleY"),
        " ParamAngleZ=", live2d_model.get("ParamAngleZ"),
        " ParamBodyAngleX=", live2d_model.get("ParamBodyAngleX"),
        " ParamBodyAngleY=", live2d_model.get("ParamBodyAngleY"),
        " ParamEyeBallX=", live2d_model.get("ParamEyeBallX"),
        " ParamEyeBallY=", live2d_model.get("ParamEyeBallY")
    )

# 选择动作并播放
func _on_item_list_motion_item_selected(index):
    var motion = $DebugUI/ItemListMotion.get_item_metadata(index)
    live2d_model.start_motion(motion.group, motion.no, live2d_model.PRIORITY_FORCE)
    print("播放:"+str(motion))

# 选择表情并播放
func _on_item_list_expression_item_selected(index):
    var expression_id = $DebugUI/ItemListExpression.get_item_text(index)
    live2d_model.start_expression(expression_id)
    print("播放:"+str(expression_id))

# ====================== 公共方法（主场景调用更方便） ======================
# 在主场景里调用这个方法来设置模型显示尺寸
func set_container_size(width: float, height: float):
    model_container.offset_right = width
    model_container.offset_bottom = height


func _on_DebugUI_item_list_motion_item_clicked(index: int, at_position: Vector2, mouse_button_index: int) -> void:
    var motion = $DebugUI/ItemListMotion.get_item_metadata(index)
    live2d_model.start_motion(motion.group, motion.no, live2d_model.PRIORITY_FORCE)



func _on_DebugUI_item_list_expression_item_clicked(index: int, at_position: Vector2, mouse_button_index: int) -> void:
    var expression_id = $DebugUI/ItemListExpression.get_item_text(index)
    live2d_model.start_expression(expression_id)


func _on_item_list_model_item_selected(index: int) -> void:
    print(index)
    target_point.set_target(Vector2(0, 0))
    setup($DebugUI/ItemListModel.get_item_text(index))




func _on_head_area_2d_mouse_entered() -> void:
    print("鼠标在身体上...")


func _on_head_area_2d_mouse_exited() -> void:
    print("鼠标退出检查区...")
