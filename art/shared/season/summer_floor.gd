extends RefCounted
## G–I have their own summer stands. Keep the approved brushwork and place the
## brightest, most open leaves on the sunlit slopes above the moist ravines.
const GRASS := {
	"g": Color(.85, 1.0, 1.06),
	"h": Color(.81, .985, 1.12),
	"i": Color(.955, 1.015, .96),
}

func herb(p: Vector2, slope: Vector2, f: float, sweep: float, shade: float) -> String:
	# Ferns, hostas and clubmoss in coherent shade patches. Leave paths
	# legible and limit the warm daylily accents to the sunward slopes.
	var patch := sin(.36*p.x + .21*p.y) + .73*sin(.45*p.y - .17*p.x)
	if shade > .39 and sweep > -.58:
		if f < .30:
			return "rockfern" if slope.length() > .49 else "fern"
		if f < .39 and slope.length() < .32:
			return "hosta" if patch > .05 else "clubmat"
	elif patch > .72 and sweep > .06:
		if f < .06:
			return "daylily"
		if f < .15:
			return "flower"
	return "grass"
