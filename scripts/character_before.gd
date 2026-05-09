# SPDX-License-Identifier: MIT
# SPDX-FileCopyrightText: 2025 MizunagiKB <mizukb@live.jp>
extends Node2D


const DEFAULT_ASSET: String = "res://addons/gd_cubism/example/res/live2d/mao_pro_jp/runtime/mao_pro.model3.json"
var color_h: float = 0.0


func recalc_model_position(model: GDCubismUserModel):
    # 取画布信息和场景屏幕大小,自适应缩放
    if model.assets == "":
        return
    var canvas_info: Dictionary = model.get_canvas_info()
    if canvas_info.is_empty() != true:
        print("执行变换："+str(canvas_info))
        var vct_viewport_size = Vector2(get_viewport_rect().size)
        var scale: float = vct_viewport_size.y / max(canvas_info.size_in_pixels.x, canvas_info.size_in_pixels.y)
        model.position = vct_viewport_size / 2.0
        model.scale = Vector2(scale, scale)

func _ready() -> void:
    if $GDCubismUserModel.assets == "":
        $GDCubismUserModel.assets = DEFAULT_ASSET

    var motions: Dictionary = $GDCubismUserModel.get_motions()

    for group in motions.keys():
        for no in range(motions[group]):
            print("Group: %s, No: %d" % [group, no])
            
    setup()

func setup():
    recalc_model_position($GDCubismUserModel)
    # 鼠标离开视口时回到正面
    get_viewport().mouse_exited.connect(_on_viewport_mouse_exited)
    # 填充 Motion 列表
    var idx = 0
    var dict_motion = $GDCubismUserModel.get_motions()
    $ItemListMotion.clear()
    for k in dict_motion.keys():
        for v in range(dict_motion[k]):
            $ItemListMotion.add_item("%s_%d" % [k, v])
            $ItemListMotion.set_item_metadata(idx, {"group": k, "no": v})
            idx += 1

    # 填充 Expression 列表
    $ItemListExpression.clear()
    for item in $GDCubismUserModel.get_expressions():
        $ItemListExpression.add_item(item)
        
func _on_viewport_mouse_exited():
    # 鼠标离开视口，回到正面
    $GDCubismUserModel/GDCubismEffectTargetPoint.set_target(Vector2.ZERO)

func _process(delta):
    pass

func _input(event):
    if event is InputEventMouseMotion:
        # 转换为模型局部坐标，并 Y 轴翻转（因为 Godot Y 轴朝上）
        var local_pos = $GDCubismUserModel.to_local(event.position) * Vector2(1, -1)
        # 归一化到 -1~1 范围
        $GDCubismUserModel/GDCubismEffectTargetPoint.set_target(local_pos.normalized())


# 选择 Motion 并播放
func _on_item_list_motion_item_selected(index):
    var motion = $ItemListMotion.get_item_metadata(index)
    $GDCubismUserModel.start_motion(motion.group, motion.no, GDCubismUserModel.PRIORITY_FORCE)

# 选择 Expression 并播放
func _on_item_list_expression_item_selected(index):
    var expression_id = $ItemListExpression.get_item_text(index)
    $GDCubismUserModel.start_expression(expression_id)
