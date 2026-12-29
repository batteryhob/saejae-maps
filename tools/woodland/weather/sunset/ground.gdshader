// 해질녘 연구 전용. 게임의 지면 면과 마스크, ss_land의 붓질을 그대로 쓰고 눈을 걷은 뒤 물감만 바꾼다.
// 정점을 옮기지 않으므로 지형은 같다. 낙엽은 실제로 선 단풍나무의 발치에만 쌓인다.
// 한낮의 가을 색을 끝까지 칠한 다음, 마지막에 비낀 볕과 보랏빛 먹그늘로 가른다.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform sampler2D paths : filter_linear,repeat_disable;
uniform sampler2D wash_field : filter_linear_mipmap,repeat_disable;
uniform sampler2D root_mask : hint_default_black,filter_linear_mipmap,repeat_disable;
uniform sampler2D litter : hint_default_black,filter_linear,repeat_disable; // R 붉은 잎, G 노란 잎
uniform vec4 bounds;
uniform float aspect;
uniform bool wall;
uniform vec3 walker = vec3(0.,-9999.,0.);
varying vec3 world_p;
varying vec3 world_n;
varying vec3 direct;
varying float press;
varying vec4 figure;
varying float figure_z;
#include "dusk.gdshaderinc"
#include "res://art/shared/season/sansu_land.gdshaderinc"

float dab(vec2 at_){
    return clamp((texture(paper,at_).r-.57)*3.95,-1.,1.);
}

void vertex(){
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    vec4 foot=VIEW_MATRIX*vec4(walker,1.);
    vec4 head=VIEW_MATRIX*vec4(walker+vec3(0.,1.75,0.),1.);
    figure=ss_figure(PROJECTION_MATRIX*foot,PROJECTION_MATRIX*head);
    figure_z=-foot.z;
}

void fragment(){
    vec3 p=world_p;
    vec3 px=dFdx(p);
    vec3 py=dFdy(p);
    vec3 n=normalize(world_n);
    float d=length(VERTEX);
    vec2 h=p.xz+vec2(.21,.41)*p.y;
    float wash=dab(.034*h);
    float stroke=dab(h*vec2(.165,.079)+.012*wash);
    float fibre=dab(h*vec2(.522,.414)+.014*stroke);
    float mass=dab(vec2(dot(p.xz,vec2(.81,.57))-.18*p.y,p.y+.28*p.z)*vec2(.023,.011));
    float sunlit=dot(n,SS_SUN);

    vec2 uv=(p.xz-bounds.xy)/bounds.zw;
    vec2 frame=min(uv,vec2(1.)-uv);
    float inside=step(0.,min(frame.x,frame.y));
    vec4 corridor=texture(paths,uv)*inside;
    vec4 survey=texture(wash_field,uv);
    float contact=texture(root_mask,uv).r;
    float wet=wall?0.:inside*smoothstep(.06,.68,survey.g);
    float dry_ground=wall?0.:inside*(1.-wet);

    float up=n.y+.089*mass+.067*stroke+.040*fibre;
    float soil=smoothstep(.685,.765,up);
    float path=wall?0.:smoothstep(.47,.73,corridor.r+.26*stroke+.143*fibre+.11*wash)*smoothstep(.62,.85,n.y);
    float pressure=.17*wash+.125*stroke+.046*fibre+.13*(survey.b-.52)*dry_ground;
    float shoot=smoothstep(.69,1.11,.51+pressure+.41*sunlit);

    // 걷는 땅에는 눈이 없다. 원화 오른쪽 위처럼 멀고 높은 바위 턱에만 잔설이 남는다.
    float perch=smoothstep(150.,300.,d)*smoothstep(34.,80.,ss_rise(p));
    float snow=perch*smoothstep(.40,.62,up)*smoothstep(.20,.46,.34*wash+.25*dab(h*.012+vec2(.31))+.22*(.62-sunlit));

    float cast=survey.r*dry_ground*(1.-.41*path);
    float root=max(contact,.45*survey.a)*dry_ground;
    vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-p);
    // 길은 게임에서와 같은 폭이다. 풀이 좁혀 들어와 사람이 밟는 줄만 남는다.
    float worn=smoothstep(.70,1.06,corridor.r+.24*stroke+.13*fibre+.10*wash);
    vec3 lit;
    vec3 shade;
    float nib;
    ss_land(p,px,py,n,eye,d,COLOR.r,wall?.62*soil:soil,path*worn,wet,snow,aspect,
            .15*(1.-shoot),cast,root,lit,shade,nib);
    press=nib*2.-1.;

    // 원화의 바탕은 식지 않은 녹색이다. 푸른 기를 덜고, 넓은 붓질 몇 번만 황록으로 기운다.
    float turf=soil*(1.-snow)*(1.-.8*path*worn)*(wall?.62:1.);
    float ripe=smoothstep(.10,.62,.62*wash+.30*stroke+.22*mass);
    vec3 dye=mix(vec3(1.035,.945,.800),vec3(1.200,.965,.680),.38*ripe);
    lit*=mix(vec3(1.),dye,turf);
    shade*=mix(vec3(1.),dye,turf);

    // 잔디에 드문드문 밴 살구색 붓질. 원화 앞쪽 풀 사이의 마른 자리다.
    float dry=.26*turf*smoothstep(.46,.78,dab(h*vec2(.083,.210)+vec2(.43,.19))+.30*fibre);
    lit=mix(lit,vec3(.935,.745,.415),dry);
    shade=mix(shade,vec3(.600,.480,.330),dry);

    // 낙엽과 낮은 떨기. 종이 위에서 크기가 같은 점을 무리 지어 찍고, 사이로는 바탕의 녹색을 남긴다.
    vec2 pile=texture(litter,uv).rg*inside;
    float heap=max(pile.r,pile.g);
    float drift=step(.02,heap)*smoothstep(.10,.85,heap+.34*stroke+.22*fibre);
    // 원화 오른쪽 가운데의 주황 띠. 비탈에서 등고선을 따라 길게 눕는다.
    float ledge=dab(vec2(.017*dot(p.xz,vec2(.74,-.67))+.21,.071*p.y+.013*dot(p.xz,vec2(.67,.74))));
    float band=smoothstep(.02,.52,ledge+.34*stroke+.16*fibre)*smoothstep(13.,28.,d)*(1.-smoothstep(.90,.975,n.y));
    float flock=max(drift,band)*smoothstep(.25,.70,turf);
    if(flock>.02){
        vec2 hx=px.xz+vec2(.21,.41)*px.y;
        vec2 hy=py.xz+vec2(.21,.41)*py.y;
        float speck=ss_mark(h*.74,hx*.74,hy*.74,d,1.,1.2);
        float tone=clamp(.5+.55*fibre+.75*ss_mark(h*.27+vec2(.61,.23),hx*.27,hy*.27,d,1.,1.),0.,1.);
        vec3 red=mix(vec3(.700,.215,.135),vec3(.915,.450,.200),tone);
        vec3 yellow=mix(vec3(.870,.590,.160),vec3(.985,.810,.275),tone);
        vec3 ember=mix(vec3(.800,.370,.165),vec3(.955,.635,.280),tone);
        vec3 leaf=mix(ember,mix(red,yellow,step(pile.r,pile.g)),step(band,drift));
        // 무리 한가운데는 절반쯤 덮고 가장자리로 갈수록 점이 드물어진다.
        float bar=mix(.80,-.04,flock);
        float cover=.94*smoothstep(bar,bar+.16,speck);
        float soaked=.30*flock;
        lit=mix(mix(lit,leaf,soaked),leaf,cover);
        shade=mix(mix(shade,leaf*vec3(.70,.60,.72),soaked),leaf*vec3(.720,.590,.720),cover);
    }

    float halo=ss_halo(SCREEN_UV,figure,VIEWPORT_SIZE.x/VIEWPORT_SIZE.y)*smoothstep(-.4,.8,d-figure_z);
    float moon=1.-halo*.17;
    lit*=moon;
    shade*=moon;

    // 풀밭은 풀잎과 같은 식으로 물든다. 드러난 바위만 볕에서 살구색, 그늘에서 보랏빛 먹이 된다.
    vec3 lens=INV_VIEW_MATRIX[3].xyz;
    vec3 gilt=dusk_gild(lit,dusk_toward(p-lens));
    vec3 cool=dusk_cool(shade,0.);
    float bare=.86*(1.-(wall?.62*soil:soil))*(1.-snow);
    float ink=dot(lit,DUSK_LUM);
    gilt=mix(gilt,dusk_cliff(ink,vec3(.360,.230,.270),vec3(.640,.430,.420),vec3(.910,.650,.530),vec3(.990,.805,.610)),bare);
    // 그늘에서는 볕의 도움이 없으므로 준법의 농담을 벌려 붓결이 남게 한다.
    // 같은 농담을 두 벌의 물감으로 칠한다. 해 쪽 먼 산은 장밋빛과 살구, 해에서 먼 산은 자줏빛이다.
    float glow=dusk_glow(p,d,lens);
    float grade=clamp(.50+1.45*(ink-.50)+.14*glow,0.,1.);
    vec3 plum=dusk_cliff(grade,vec3(.115,.095,.205),vec3(.325,.215,.390),vec3(.515,.360,.540),vec3(.710,.530,.660));
    vec3 rose=dusk_cliff(grade,vec3(.250,.160,.245),vec3(.720,.460,.485),vec3(.885,.620,.560),vec3(.975,.775,.640));
    cool=mix(cool,mix(plum,rose,glow),bare);
    // 낮은 해는 저를 보는 면만 스친다. 볕의 가장자리는 붓이 멎은 자리다.
    float rake=smoothstep(.02,.20,dot(n,DUSK_SUN)+.09*(2.*nib-1.)+.05*stroke)*dusk_open(p,d)
        *dusk_behind(p,d,lens,dot(n,eye));

    vec4 veil=dusk_veil(p,d,lens);
    gilt=mix(gilt,veil.rgb,veil.a);
    cool=mix(cool,veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=cool;
    direct=dusk_add(mix(cool,gilt,rake),cool);
}
void light(){
    float open=ATTENUATION+.24*press*(1.-abs(2.*ATTENUATION-1.));
    DIFFUSE_LIGHT+=direct*.195*smoothstep(.28,.78,open);
}
