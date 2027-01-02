extends "res://boss/field.gd"
## 하상과 물목에서 수위를 구하고 탐험맵과 같은 물가 그물을 쓴다. 물에는 별도 충돌이 없다.

const Water := preload("res://src/geo/water.gd")
const Course := preload("res://art/shared/hydro/course.gd")
const Film := preload("res://art/shared/hydro/film.gd")

var water := Water.new()


func _ready() -> void:
	super()
	water.setup(data, ground, {}, data_script.PLAN)
	var film := Film.new()
	Course.new().lay(water, ground, data.bounds, film)
	var mesh := ArrayMesh.new()
	film.emit(mesh, "River")
	var river := MeshInstance3D.new()
	river.name = "River"
	river.mesh = mesh
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://boss/river.gdshader")
	river.material_override = material
	add_child(river)
