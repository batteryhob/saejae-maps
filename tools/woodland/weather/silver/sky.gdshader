// 흐린 낮의 하늘. 산 위에 희끗하고 찬 회청색 구름이 층층이 깔리고 해는 보이지 않는다.
// 구름은 방위와 높이에 붙어 있어 시점을 돌려도 미끄러지지 않는다.
shader_type sky;
uniform sampler2D paper : filter_linear_mipmap, repeat_enable;

float seed(vec2 p){
    vec3 a=fract(p.xyx*vec3(.1031,.1030,.0973));
    a+=dot(a,a.yzx+33.33);
    return fract((a.x+a.y)*a.z);
}
float fleece(vec2 p){
    vec2 i=floor(p);
    vec2 f=p-i;
    f=f*f*(3.-2.*f);
    return mix(mix(seed(i),seed(i+vec2(1.,0.)),f.x),mix(seed(i+vec2(0.,1.)),seed(i+vec2(1.,1.)),f.x),f.y);
}
float bank(vec2 p){
    return .50*fleece(p)+.28*fleece(p*2.1+vec2(3.7,1.9))+.15*fleece(p*4.3+vec2(8.1,5.3))+.07*fleece(p*9.1);
}
void sky(){
    vec3 d=EYEDIR;
    float y=max(d.y,0.);
    // 지평선이 가장 밝다. 산등성이는 이 밝은 띠에 기대어 읽힌다.
    vec3 col=mix(vec3(.842,.886,.908),vec3(.690,.768,.820),smoothstep(0.,.34,y));
    col=mix(col,vec3(.545,.638,.710),smoothstep(.30,.95,y));
    vec2 deck=d.xz/(y+.20)+vec2(.006,.002)*TIME;
    float broad=bank(deck*vec2(1.1,1.5));
    float torn=bank(deck*vec2(2.6,3.9)+vec2(5.1,2.3));
    float tooth=clamp((texture(paper,deck*.11).r-.57)*3.9,-1.,1.);
    float white=smoothstep(.47,.66,.62*broad+.38*torn+.030*tooth);
    float under=1.-smoothstep(.34,.50,broad+.020*tooth);
    col=mix(col,vec3(.520,.612,.688),.42*under*smoothstep(.06,.40,y));
    col=mix(col,vec3(.922,.946,.957),.74*white*smoothstep(.02,.16,y));
    COLOR=col;
}
