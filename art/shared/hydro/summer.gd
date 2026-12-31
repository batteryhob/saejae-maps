extends RefCounted
## A와 F에서 J까지의 물. 물길의 높이와 빠르기와 낙차는 water.gd에서, 바위와 땅은 실제 충돌면에서 읽는다. 여기서 만드는 것은 그 위에 얹는
## 그림뿐이고 충돌, 판정, 카메라는 갖지 않는다. 물길은 course.gd, 낙수는 drop.gd가 놓는다.

const Yeoul = preload("res://art/shared/hydro/d_water.gd")
const Film = preload("res://art/shared/hydro/film.gd")
const Course = preload("res://art/shared/hydro/course.gd")
const Drop = preload("res://art/shared/hydro/drop.gd")
const CHANNEL = preload("res://art/shared/hydro/summer_channel.gdshader")
const CURTAIN = preload("res://art/shared/hydro/summer_fall.gdshader")
const DEEP = preload("res://art/shared/hydro/summer_deep.gdshader")
const SPRAY = preload("res://art/d/fall/spray.gdshader")
const Vapour = preload("res://art/shared/hydro/vapour.gd")
const PAPER = preload("res://art/shared/hanji.png")
const POOLS := 4  # 한 맵의 낙차 수. summer_channel.gdshader의 배열과 같다

class SummerChannel extends Yeoul.Channel:
	var survey: RefCounted
	var deep: ShaderMaterial  # 카메라가 물에 잠긴 동안만 수면의 재질 뒤에 잇는다

	func _process(delta: float) -> void:
		super(delta)
		var lens := get_viewport().get_camera_3d()
		if lens == null:
			return
		var at := lens.global_position
		var cut: Dictionary = survey.at(at.x, at.z)
		var sunk: bool = cut.get("wet", false) and cut.kind != "fall" and at.y < cut.surface and at.y > cut.surface - 3.
		if sunk != (water.next_pass != null):
			water.next_pass = deep if sunk else null

	func _at_bank(point: Vector3) -> bool:
		var cut: Dictionary = survey.at(point.x, point.z)
		return cut.get("wet", false) and cut.kind != "fall" and absf(point.y - cut.surface) < .56


func build(stage, parent: Node3D, water: RefCounted) -> void:
	var river := Film.new()
	var sheet := Film.new()
	var mist := Yeoul.Surface.new()
	var pearls := Yeoul.Surface.new()
	var course := Course.new()
	course.lay(water, stage.ground, stage.data.bounds, river)
	var drop := Drop.new()
	drop.setup(stage, water, river, sheet)
	# 장마가 드는 G–I의 물안개는 vapour.gd가 맡는다. 나머지 맵은 봄 폭포의 물안개를 함께 쓴다.
	var vapour: Vapour = null
	if parent.index in ["g", "h", "i"]:
		vapour = Vapour.new()
		vapour.setup(stage.ground)
	var falls := PackedStringArray()
	var pools := PackedVector4Array()
	var feet := PackedVector4Array()
	var jets := PackedVector4Array()
	for fall: Dictionary in water.falls():
		var landing := drop.hang(fall, course.ends[fall.from], course.head(fall.to))
		var below: Dictionary = water.sections(fall.to)[0]
		var radius := minf(1.42 * fall.width, .57 * below.width)
		var center: Vector3 = landing.foot + below.dir * (.26 * radius)
		falls.append(fall.id)
		pools.append(Vector4(center.x, landing.foot.y, center.z, radius))
		feet.append(Vector4(landing.foot.x, landing.foot.y, landing.foot.z, landing.half))
		jets.append(Vector4(landing.side.x, landing.side.z, clampf(.45 + .05 * fall.drop, .5, 2.4), landing.spread))
		if vapour:
			vapour.rise(fall, landing, course._rows[fall.to], below.flow)
		else:
			_impact(mist, pearls, landing, fall.drop, hash(fall.id))
	if pools.size() > POOLS:
		push_error("More summer drops than receiving pool uniforms")
	for list: PackedVector4Array in [pools, feet, jets]:
		list.resize(POOLS)
	var mesh := ArrayMesh.new()
	mesh.set_meta("reaches", course.names)
	mesh.set_meta("falls", falls)
	river.emit(mesh, "channel")
	sheet.emit(mesh, "fall")
	if vapour:
		vapour.emit(mesh)
	else:
		mist.emit(mesh, "spray")
		pearls.emit(mesh, "pearls")
	var model := SummerChannel.new()
	model.name = "SummerWater"
	model.survey = water
	model.player = stage.player
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.extra_cull_margin = 12.0
	model.mesh = mesh
	# 눈이 남은 골의 물은 푸른 눈석임물이고 나머지는 옥빛이다.
	var climate = parent.get("climate")
	var cold := smoothstep(.2, .6, float(climate)) if climate != null else 0.
	var deepest := 0.
	for id: String in course.names:
		for cut: Dictionary in water.sections(id):
			deepest = maxf(deepest, cut.depth)
	for i in mesh.get_surface_count():
		var mat := ShaderMaterial.new()
		match mesh.surface_get_name(i):
			"channel":
				mat.shader = CHANNEL
				mat.render_priority = -1  # 물속에 비치는 먹선(-4)과 낙수의 발치 다음에 그린다
				mat.set_shader_parameter("footprints", model.prints)
				mat.set_shader_parameter("pools", pools)
				mat.set_shader_parameter("feet", feet)
				mat.set_shader_parameter("jets", jets)
				mat.set_shader_parameter("cold", cold)
				mat.set_shader_parameter("rich", lerpf(1.95, 1., smoothstep(.3, .7, deepest)))
				model.water = mat
				for bed in [false, true]:
					var inside := ShaderMaterial.new()
					inside.shader = DEEP
					inside.render_priority = 1  # 물 밖의 것이 다 그려진 다음 그 앞에 낀다
					inside.set_shader_parameter("bed", bed)
					inside.set_shader_parameter("pools", pools)
					inside.set_shader_parameter("cold", cold)
					inside.set_shader_parameter("paper", PAPER)
					inside.next_pass = model.deep
					model.deep = inside
					if not bed:
						model.paints.append(inside)
			"fall":
				mat.shader = CURTAIN
				mat.render_priority = -2
				mat.set_shader_parameter("cold", cold)
			"spray", "pearls", "skim":
				if vapour:
					mat.shader = Vapour.SHADER
					mat.set_shader_parameter("feet", feet)
					mat.set_shader_parameter("jets", jets)
				else:
					mat.shader = SPRAY
					mat.set_shader_parameter("kind", int(mesh.surface_get_name(i) == "pearls"))
		mat.set_shader_parameter("paper", PAPER)
		model.paints.append(mat)
		model.set_surface_override_material(i, mat)
	parent.add_child(model)


## 물이 닿는 줄을 따라 이는 물안개와 물방울. 낮은 낙차에서는 적고 낮게 인다. 그림은 art/d/fall/spray.gdshader의 것을 그대로 쓴다.
func _impact(mist, pearls, landing: Dictionary, drop: float, salt: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var force := smoothstep(1.5, 22., drop)
	var span: float = landing.half
	for k in roundi(lerpf(12., 50., force)):
		var shape := Vector2(rng.randf(), rng.randf_range(lerpf(.35, .65, force), lerpf(.95, 2.7, force)))
		var p: Vector3 = landing.foot + landing.side * rng.randf_range(-1., 1.) * lerpf(1., 1.35, force) * span
		# 물안개는 셰이더에서 늘 같은 높이만큼 오른다. 낮은 낙차에서는 그만큼 물 밑에서 일어나게 한다.
		p += landing.out * rng.randf_range(.1, .5 + force) + Vector3.UP * (rng.randf_range(.05, .76) - 1.25 * (1. - force))
		# spray.gdshader의 물안개는 D의 폭포에 맞춰 늘 +z로 밀리고 x = -25에서 멀어진다. 그 길의 가운데가 이 폭포의 발치에 오도록 물린다.
		var slide := .5 * (1.68 + 1.7 * shape.x)
		p += landing.out * slide - Vector3(signf(p.x + 25.) * (.41 + .76 * float(shape.y >= 2.1)), 0., slide)
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			mist.point(p, corner, shape)
		mist.row(1)
	for k in roundi(lerpf(70., 360., force)):
		var p: Vector3 = landing.foot + landing.side * rng.randf_range(-1.1, 1.1) * span
		p += landing.out * rng.randf_range(.1, .5 + 1.1 * force) + Vector3.UP * .04
		# spray.gdshader는 이 값에서 튀는 시간과 빠르기를 뽑는다. 낮은 낙차에서는 짧게 튀는 것만 남긴다.
		var phase := rng.randf()
		while maxf(fposmod(17.62 * phase, 1.), fposmod(31.3 * phase, 1.)) > lerpf(.3, 1., force):
			phase = rng.randf()
		var shape := Vector2(phase, rng.randf_range(.018, lerpf(.055, .105, force)))
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			pearls.point(p, corner, shape)
		pearls.row(1)
