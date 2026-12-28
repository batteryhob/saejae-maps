// The hanji wash and tint seeds were sampled on the original stand, before
// wind. Use those samples as a field of pigment shared by neighbouring tufts.
// Role numbers and the root-to-tip coordinate come from brushmeadow/meadow.py.
void grass_wash(float part, float pool, inout vec3 a, inout vec3 b, inout vec3 c){
    float gold=smoothstep(-.30,.40,pool);
#ifdef SAJ_RIME
    // Frost reads blue on the shady bank, ochre on exposed dry stems.
    a=mix(a,mix(ink(70,102,151),ink(151,115,77),gold),.72);
    b=mix(b,mix(ink(151,182,214),ink(239,195,132),gold),.66);
    c=mix(c,mix(ink(222,243,255),ink(255,244,198),gold),.62);
#else
    if(part<.5 && !autumn){
        // Deep malachite below, young yellow-green splashes on the high side.
        a=mix(a,mix(ink(8,78,79),ink(45,133,72),gold),.84);
        b=mix(b,mix(ink(18,147,102),ink(125,201,60),gold),.81);
        c=mix(c,mix(ink(77,213,122),ink(206,240,83),gold),.79);
    }else if(part>=1. && part<=3.){
        a=mix(a,ink(105,84,66),.34);
        b=mix(b,mix(ink(149,151,87),ink(231,175,79),gold),.43);
        c=mix(c,ink(255,241,175),.17+.28*gold);
    }
#endif
}

// A broad pressure stroke follows the leaf roll. End one side earlier and
// let its other edge split into the dry tip. Never draw a line on the screen.
vec3 grass_tip(vec3 pigment, vec3 bone, vec2 uv, float t, float tooth,
               float halfpx, float key, float pool){
    float crease=uv.x+.23*(t-.5)+.095*tooth;
    float side=smoothstep(.43-halfpx,.54+halfpx,crease);
    float split=mix(side,.46,smoothstep(.22,.42,halfpx));
    float loaded=smoothstep(.25,.79,key+.34*pool+.12*tooth);
    float start=.83-.43*split-.19*loaded+.11*tooth;
    float tip=smoothstep(start-.055-.27*halfpx,start+.08+.27*halfpx,t);
    // Keep an ink seam under the folded stroke, then lift with a bone tint.
    vec3 fold=pigment*mix(vec3(.74,.82,.97),vec3(1.),smoothstep(.0,.56,t+.23*split));
    return mix(fold,bone,tip*(.08+.36*loaded));
}
