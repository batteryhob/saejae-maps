// 지은 것에 남은 눈. built.gd가 1스테이지(A–C)에서만 기와와 돌에 얹는다. sansu.gdshaderinc 다음에 부른다.
// 하늘을 보는 면에만 앉고, 양은 그 골의 추위(vale의 B)를 따른다. A는 지붕을 거의 덮고 C는 기와골과 돌턱에 조금 남는다.
// up_: 법선의 y. open_: 정점색에 적힌 트인 정도. 처마 밑과 굴 안은 0에 가깝다. hand_: 붓 얼룩 -1..1.
float ss_cap(float up_,float open_,float hand_,float cold_){
    float lie_=.86*up_+.17*hand_;
    float from_=mix(1.02,.50,sqrt(cold_));
    return smoothstep(.02,.10,cold_)*smoothstep(from_-.05,from_+.07,lie_)*smoothstep(.34,.56,open_);
}
// 돌에 얹힌 눈(art/d/stone/stone.gdshader)과 같은 물감
vec3 ss_capped(vec3 own_,float cover_,float key_,float hand_){
    return mix(own_,mix(vec3(.625,.810,.980),SS_SNOW,smoothstep(.10,.62,key_+.12*hand_)),cover_);
}
