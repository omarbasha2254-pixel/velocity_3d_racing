extends Node3D

const TRACK_HALF := 7.0
const TRACK_LENGTH := 520.0
var player: CharacterBody3D
var camera: Camera3D
var speed := 0.0
var distance := 0.0
var race_time := 0.0
var game_over := false
var hud: Label
var message: Label
var opponents: Array[Dictionary] = []

func _ready() -> void:
    _setup_input()
    _build_world()
    _build_player()
    _build_opponents()
    _build_ui()

func _setup_input() -> void:
    var binds := {
        "accelerate": [KEY_W, KEY_UP],
        "brake": [KEY_S, KEY_DOWN],
        "left": [KEY_A, KEY_LEFT],
        "right": [KEY_D, KEY_RIGHT],
        "restart": [KEY_R]
    }
    for action in binds:
        if not InputMap.has_action(action):
            InputMap.add_action(action)
        for keycode in binds[action]:
            var ev := InputEventKey.new()
            ev.physical_keycode = keycode
            InputMap.action_add_event(action, ev)

func _mat(color: Color, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = roughness
    m.metallic = metallic
    return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, material: Material, collision := false) -> MeshInstance3D:
    var mesh := BoxMesh.new()
    mesh.size = size
    var inst := MeshInstance3D.new()
    inst.mesh = mesh
    inst.position = pos
    inst.material_override = material
    parent.add_child(inst)
    if collision and parent is StaticBody3D:
        var shape := CollisionShape3D.new()
        var box := BoxShape3D.new()
        box.size = size
        shape.shape = box
        shape.position = pos
        parent.add_child(shape)
    return inst

func _build_world() -> void:
    var env := WorldEnvironment.new()
    var e := Environment.new()
    e.background_mode = Environment.BG_SKY
    e.sky = Sky.new()
    e.sky.sky_material = ProceduralSkyMaterial.new()
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color = Color(0.65, 0.72, 0.82)
    e.ambient_light_energy = 0.65
    e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.environment = e
    add_child(env)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -25, 0)
    sun.light_energy = 1.25
    sun.shadow_enabled = true
    add_child(sun)

    var grass := _mat(Color(0.12, 0.29, 0.16))
    var asphalt := _mat(Color(0.075, 0.085, 0.10), 0.95)
    var white := _mat(Color(0.92, 0.92, 0.86))
    var red := _mat(Color(0.82, 0.12, 0.08))
    var rail := _mat(Color(0.65, 0.70, 0.74), 0.35, 0.65)

    var ground := StaticBody3D.new()
    add_child(ground)
    _box(ground, Vector3(180, 1, TRACK_LENGTH + 100), Vector3(0, -0.7, -TRACK_LENGTH * 0.42), grass, true)

    var road := StaticBody3D.new()
    add_child(road)
    _box(road, Vector3(TRACK_HALF * 2.0, 0.18, TRACK_LENGTH), Vector3(0, -0.08, -TRACK_LENGTH * 0.42), asphalt, true)

    # Road edges and segmented red/white safety barriers
    for side in [-1.0, 1.0]:
        _box(road, Vector3(0.45, 0.22, TRACK_LENGTH), Vector3(side * (TRACK_HALF - 0.25), 0.04, -TRACK_LENGTH * 0.42), white)
        for i in range(52):
            var z := -i * 10.0
            var block := _box(road, Vector3(0.6, 0.75, 7.0), Vector3(side * (TRACK_HALF + 1.1), 0.28, z), red if i % 2 == 0 else white)
            block.material_override = red if i % 2 == 0 else white
        _box(road, Vector3(0.35, 1.0, TRACK_LENGTH), Vector3(side * (TRACK_HALF + 1.65), 0.48, -TRACK_LENGTH * 0.42), rail)

    # Dashed center line
    for i in range(65):
        _box(self, Vector3(0.16, 0.025, 3.2), Vector3(0, 0.025, -i * 8.0), white)

    # Start/finish stripe
    for i in range(14):
        var x := -TRACK_HALF + (i + 0.5) * (TRACK_HALF * 2.0 / 14.0)
        _box(self, Vector3(TRACK_HALF * 2.0 / 14.0, 0.04, 1.2), Vector3(x, 0.035, -3.0), white if i % 2 == 0 else asphalt)

    # Trackside trees and floodlight poles
    var trunk_mat := _mat(Color(0.25, 0.13, 0.07))
    var leaf_mat := _mat(Color(0.06, 0.25, 0.12))
    for i in range(34):
        for side in [-1.0, 1.0]:
            var z := -12.0 - i * 15.0
            var x := side * (12.0 + float(i % 3) * 2.0)
            var trunk := MeshInstance3D.new()
            var cyl := CylinderMesh.new()
            cyl.top_radius = 0.22
            cyl.bottom_radius = 0.32
            cyl.height = 2.2
            trunk.mesh = cyl
            trunk.position = Vector3(x, 1.1, z)
            trunk.material_override = trunk_mat
            add_child(trunk)
            var crown := MeshInstance3D.new()
            var sphere := SphereMesh.new()
            sphere.radius = 1.5
            sphere.height = 3.0
            crown.mesh = sphere
            crown.position = Vector3(x, 3.0, z)
            crown.material_override = leaf_mat
            add_child(crown)

func _make_car(color: Color, parent: Node3D) -> void:
    var body_mat := _mat(color, 0.32, 0.25)
    var glass := _mat(Color(0.045, 0.12, 0.17), 0.18, 0.45)
    var dark := _mat(Color(0.025, 0.03, 0.04))
    _box(parent, Vector3(1.85, 0.48, 3.7), Vector3(0, 0.65, 0), body_mat)
    _box(parent, Vector3(1.38, 0.48, 1.65), Vector3(0, 1.08, -0.22), glass)
    for x in [-0.98, 0.98]:
        for z in [-1.15, 1.15]:
            var wheel := MeshInstance3D.new()
            var cyl := CylinderMesh.new()
            cyl.top_radius = 0.39
            cyl.bottom_radius = 0.39
            cyl.height = 0.22
            wheel.mesh = cyl
            wheel.rotation_degrees.z = 90
            wheel.position = Vector3(x, 0.43, z)
            wheel.material_override = dark
            parent.add_child(wheel)
    var lightmat := _mat(Color(1.0, 0.82, 0.45), 0.3, 0.0)
    _box(parent, Vector3(0.42, 0.13, 0.08), Vector3(-0.55, 0.68, -1.88), lightmat)
    _box(parent, Vector3(0.42, 0.13, 0.08), Vector3(0.55, 0.68, -1.88), lightmat)

func _build_player() -> void:
    player = CharacterBody3D.new()
    player.position = Vector3(0, 0.0, 8)
    add_child(player)
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(1.8, 1.4, 3.5)
    shape.shape = box
    shape.position.y = 0.72
    player.add_child(shape)
    _make_car(Color(0.02, 0.48, 0.95), player)

    camera = Camera3D.new()
    camera.position = Vector3(0, 5.0, 10.5)
    camera.rotation_degrees = Vector3(-17, 0, 0)
    camera.current = true
    player.add_child(camera)

func _build_opponents() -> void:
    var colors := [Color(0.88, 0.12, 0.08), Color(0.95, 0.58, 0.04), Color(0.55, 0.22, 0.85)]
    for i in range(3):
        var car := Node3D.new()
        add_child(car)
        car.position = Vector3([-3.5, 0.0, 3.5][i], 0, -28.0 - i * 26.0)
        _make_car(colors[i], car)
        opponents.append({"node": car, "lane": [-3.5, 0.0, 3.5][i], "phase": float(i) * 1.7, "base": -28.0 - i * 26.0})

func _build_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    hud = Label.new()
    hud.position = Vector2(22, 18)
    hud.add_theme_font_size_override("font_size", 24)
    hud.add_theme_color_override("font_color", Color.WHITE)
    hud.text = "السرعة 0 كم/س   |   المسافة 0 م"
    layer.add_child(hud)
    message = Label.new()
    message.anchor_left = 0.5
    message.anchor_right = 0.5
    message.anchor_top = 0.5
    message.anchor_bottom = 0.5
    message.position = Vector2(-270, -70)
    message.size = Vector2(540, 140)
    message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    message.add_theme_font_size_override("font_size", 30)
    message.add_theme_color_override("font_color", Color(0.35, 0.9, 1.0))
    message.text = "VELOCITY 3D\nاستعد للسباق!"
    layer.add_child(message)

func _physics_process(delta: float) -> void:
    if game_over:
        if Input.is_action_just_pressed("restart"):
            get_tree().reload_current_scene()
        return

    race_time += delta
    var target := 0.0
    if Input.is_action_pressed("accelerate"):
        target = 52.0
    elif Input.is_action_pressed("brake"):
        target = 10.0
    else:
        target = 27.0
    speed = move_toward(speed, target, 24.0 * delta)
    var steer := Input.get_axis("left", "right")
    player.position.x += steer * (5.8 + speed * 0.045) * delta
    player.position.x = clamp(player.position.x, -5.3, 5.3)
    player.position.z -= speed * delta
    distance += speed * delta

    # Keep the road visually continuous by wrapping the player back after a lap.
    if player.position.z < -TRACK_LENGTH + 12.0:
        player.position.z = 8.0
        distance += 100.0

    for item in opponents:
        var car: Node3D = item.node
        var phase: float = item.phase
        var lane: float = item.lane
        car.position.x = lane + sin(race_time * 0.65 + phase) * 0.55
        car.position.z += (speed * 0.82 + 7.0) * delta
        if car.position.z > player.position.z + 22.0:
            car.position.z = player.position.z - 110.0 - randf() * 60.0
            car.position.x = [-3.5, 0.0, 3.5][randi() % 3]

        if abs(car.position.z - player.position.z) < 3.0 and abs(car.position.x - player.position.x) < 1.65:
            speed = max(8.0, speed * 0.48)
            message.text = "اصطدام! خفف السرعة وتفادَ المنافسين"
            message.visible = true
        elif message.visible and race_time > 3.0:
            message.visible = false

    hud.text = "السرعة: %d كم/س     المسافة: %d م     الزمن: %02d:%02d" % [int(speed * 4.0), int(distance), int(race_time / 60.0), int(fmod(race_time, 60.0))]
    camera.position = camera.position.lerp(Vector3(0, 5.0 + speed * 0.012, 10.5), delta * 2.0)
    camera.look_at(player.global_position + Vector3(0, 0.6, -8.0), Vector3.UP)
