extends "res://boss/field.gd"
## 하상과 물목에서 수위를 구하고 탐험맵과 같은 물길과 낙수 그물을 쓴다.

const Water := preload("res://src/geo/water.gd")
const Course := preload("res://art/shared/hydro/course.gd")
const Drop := preload("res://art/shared/hydro/drop.gd")
const Film := preload("res://art/shared/hydro/film.gd")

var water := Water.new()


func _ready() -> void:
	super()
	water.setup(data, ground, {}, data_script.PLAN)
	var channel := Film.new()
	var sheet := Film.new()
	var course := Course.new()
	course.lay(water, ground, data.bounds, channel)
	var drop := Drop.new()
	drop.setup(self, water, channel, sheet)
	# 낙수의 시작과 같은 점을 공유하도록 물길의 끝을 먼저 이어 붙인다.
	for fall in water.falls():
		drop.hang(fall, course.ends[fall.from], course.head(fall.to))
	_surface("River", channel, preload("res://boss/river.gdshader"))
	_surface("Falls", sheet, preload("res://boss/falls.gdshader"))


func _surface(label: String, film: Film, shader: Shader) -> void:
	var mesh := ArrayMesh.new()
	film.emit(mesh, label)
	var surface := MeshInstance3D.new()
	surface.name = label
	surface.mesh = mesh
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = shader
	surface.material_override = material
	add_child(surface)
