extends Node3D
# Reuse the stock proxy for path interpolation, chip range and reset.
const BLOCKOUT=preload("res://src/view/blockout.gd")
const CRAFT=preload("res://art/d/trail/craft.gd")
var shell:Node3D
func _ready():
	var c=CRAFT.new()
	var piece=get_parent()
	shell=BLOCKOUT.Rock.new(piece)
	add_child(shell)
	c.boulder(Vector3.ZERO,Vector3(.581,.163,.526),c.WARM,.57,.67,11)
	c.bake(shell,"Hollow").position.y=-.065
	c.boulder(Vector3.ZERO,Vector3(.339,.293,.311),Color("43475b"),.5,.51,10,.0)
	for j in 17:
		var a=TAU*j/17.
		var b=TAU*(j+1)/17.
		var u=Vector3(sin(a)*.333,cos(a)*.298,.0)
		var v=Vector3(sin(b)*.333,cos(b)*.298,.0)
		c.reed(u,v,.027,.027,c.GOLD if (j%3) else c.RED,5)
		c.reed(Vector3(0,u.y,u.x),Vector3(0,v.y,v.x),.021,.021,c.RED,5)
	var lump=c.bake(self,"BoundStone",94.)
	remove_child(lump)
	shell.put(lump,Vector3.UP*.3,["set"])
	shell.rolling=lump.duplicate()
	shell.put(shell.rolling,Vector3.UP*.3)
	shell.rolling.hide()
	shell.embers=Node3D.new()
	for i in range(1,6):
		for dir in [-1,1]:
			c.boulder(Vector3.ZERO,Vector3(.138,.073,.085),c.STONE if i%2 else c.WARM,.3*i,.57,6)
			var chip=c.bake(shell.embers,"Pebble",36.)
			chip.position=Vector3(dir*piece.HALF_WIDTH,.0,-piece.REACH*i/5.)
	shell.put(shell.embers,Vector3.UP*.06)
	shell.embers.hide()
func on_state(state:String):
	if shell:shell.on_state(state)
