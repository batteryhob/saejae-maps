"""S1 tests/handoff and tests/collision fixture families, bound to actual map ids."""


RECORDER = """extends Node3D
var observed := ""
func on_state(state: String):
    observed = state
"""
SHELL = """[gd_scene format=3]

[ext_resource type="Script" path="res://art/record.gd" id="1"]

[sub_resource type="BoxMesh" id="Unit"]
size = Vector3(0.1, 0.1, 0.1)

[sub_resource type="BoxShape3D" id="StrayBox"]
size = Vector3(160, 10, 160)

[node name="Fixture" type="Node3D"]
script = ExtResource("1")

[node name="UnitMesh" type="MeshInstance3D" parent="."]
mesh = SubResource("Unit")
"""
STRAY = """
[node name="StrayCamera" type="Camera3D" parent="."]
current = true

[node name="StrayBody" type="StaticBody3D" parent="."]

[node name="Shape" type="CollisionShape3D" parent="StrayBody"]
position = Vector3(0, 4, 0)
shape = SubResource("StrayBox")
"""
