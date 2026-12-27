// Shape branch axes and sprays together above the root flare.
// Values belong to stable world instances, never the camera or the wind.
void tree_envelope(inout vec3 tree_vertex, float tag) {
    if(tag<.10 || tag>.85 || tree_vertex.y<=.9) return;
    float height=tree_vertex.y-.9;
    float a=smoothstep(.9,5.2,tree_vertex.y);
    float turn=a*(1.-a);
    if(tag<.42){
        // Tighter, taller crown. Main leader straightens above a bent knee.
        tree_vertex.xz*=vec2(1.-.185*a,1.-.116*a);
        tree_vertex.x+=.088*height+1.14*turn;
        tree_vertex.z-=.083*height;
        tree_vertex.y+=.099*height*a;
    }else{
        // Low lateral spread with a swept shoulder.
        tree_vertex.xz*=vec2(1.+.118*a,1.+.039*a);
        tree_vertex.x-=.132*height;
        tree_vertex.z+=.92*turn;
        tree_vertex.y-=.128*height*a;
    }
}
