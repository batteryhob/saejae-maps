extends RefCounted
## What each placeholder looks like, and the one place to change it.
##
## dressing.gd registers every swappable visual node here under its kind. This file knows those
## nodes and what their placeholders wear, nothing more. Colliders, placement, points and saves are
## out of its reach, so no swap can change how the stage plays. How to use it: docs/replacement.md

const GROUP := "look_"  # plus the kind: the group its visual nodes join
const FAR := -1  # variant of a batch's distant form
const SLACK := 0.3  # metres a mesh may stand out past its placeholder


class Slot:
	var node: GeometryInstance3D
	var variant := 0
	var mesh: Mesh  # as built. The kit shares it with the colliders, so it is assigned, never edited
	var paint: Material  # as built. Art without materials borrows it
	var worn: Material  # what the placeholder wears: `paint`, until repaint() changes it


var _slots: Dictionary = {}  # kind -> Array of Slot
var _room: Dictionary = {}  # kind -> AABB its placeholders fill, at scale 1


## For dressing.gd. `node` is a batch or a single mesh that already shows its placeholder.
func add(kind: String, node: GeometryInstance3D, variant: int) -> void:
	var slot := Slot.new()
	slot.node = node
	slot.variant = variant
	slot.mesh = _shown(node)
	slot.paint = node.material_override
	slot.worn = slot.paint
	var fills: AABB = slot.mesh.get_aabb()
	if _slots.has(kind):
		var room: AABB = _room[kind]
		_room[kind] = room.merge(fills)
	else:
		_slots[kind] = []
		_room[kind] = fills
	var list: Array = _slots[kind]
	list.append(slot)
	node.add_to_group(GROUP + kind)


## How many nodes draw this kind: batches, not trees. 0 when there is no such kind.
func count(kind: String) -> int:
	var list: Array = _slots.get(kind, [])
	return list.size()


## Shows `near` up close and `far` past the kind's reach. Variant i wears near[i % near.size()].
## Without `far` the placeholder keeps the distance. Each call states the whole look of the kind.
## Returns false, with nothing changed, when an argument cannot be used.
func replace(kind: String, near: Array, far: Mesh = null) -> bool:
	if not _slots.has(kind):
		push_error("looks.gd: no '%s' on the stage. Call once Main is ready, with one of %s" % [kind, _slots.keys()])
		return false
	if near.is_empty():
		push_error("looks.gd: '%s' needs at least one near mesh" % kind)
		return false
	var given: Array = near if far == null else near + [far]
	for shape: Variant in given:
		if not shape is Mesh or (shape as Mesh).get_surface_count() == 0:
			push_error("looks.gd: '%s' was given %s instead of a mesh with surfaces" % [kind, shape])
			return false
	var slots: Array = _slots[kind]
	var has_far: bool = slots.any(func(slot: Slot) -> bool: return slot.variant == FAR)
	if far != null and not has_far:
		push_warning("looks.gd: '%s' has no distant form, so its far mesh is not used" % kind)
	_measure(kind, given)
	for slot: Slot in slots:
		var shape: Mesh = far if slot.variant == FAR else near[slot.variant % near.size()]
		if shape == null:
			_wear(slot, slot.mesh, slot.worn)
		else:
			_wear(slot, shape, _paint_for(slot, shape))
	return true


## Back to the placeholder.
func restore(kind: String) -> void:
	for slot: Slot in _slots.get(kind, []):
		_wear(slot, slot.mesh, slot.worn)


## Changes what this kind's placeholders wear, now and whenever they come back. `coat` takes the
## paint a node was built with, null if none, and returns the new one. Art already on a node stays.
func repaint(kind: String, coat: Callable) -> void:
	for slot: Slot in _slots.get(kind, []):
		var bare: bool = _shown(slot.node) == slot.mesh and slot.node.material_override == slot.worn
		slot.worn = coat.call(slot.paint)
		if bare:
			slot.node.material_override = slot.worn


static func _shown(node: GeometryInstance3D) -> Mesh:
	var batch := node as MultiMeshInstance3D
	return batch.multimesh.mesh if batch != null else (node as MeshInstance3D).mesh


## Only the picture changes. Instances, transforms, draw distances and culling boxes stay.
static func _wear(slot: Slot, shape: Mesh, paint: Material) -> void:
	var batch := slot.node as MultiMeshInstance3D
	if batch != null:
		batch.multimesh.mesh = shape
	else:
		var single := slot.node as MeshInstance3D
		single.mesh = shape
	slot.node.material_override = paint


## A mesh wears its own materials. One without any borrows the placeholder's vertex-colour paint.
static func _paint_for(slot: Slot, shape: Mesh) -> Material:
	for i: int in shape.get_surface_count():
		if shape.surface_get_material(i) != null:
			return null
	return slot.paint if slot.paint != null else slot.mesh.surface_get_material(0)


## The stage was laid out around the placeholder's volume, so a mesh that leaves it is reported.
## This also catches a wrong unit, a wrong up axis, or a pivot in the middle of the mesh.
func _measure(kind: String, shapes: Array) -> void:
	var room: AABB = _room[kind]
	for shape: Mesh in shapes:
		if not room.grow(SLACK).encloses(shape.get_aabb()):
			push_warning("looks.gd: '%s' mesh fills %s, outside its placeholder %s. Colliders, sightlines and culling still follow the placeholder." % [kind, shape.get_aabb(), room])
