// 맑은 날·새벽·노을의 바림과 갈필. paper는 산과 소나무에 쓰는 한지다.
// 종이의 가로 감김 수는 정수, 정수리에서는 평면으로 바꿔 이음매와 쏠림을 피한다.
vec3 cloud_fibre(vec3 d, float bearing){
    float turn = bearing / TAU;
    float high = smoothstep(.64,.95,d.y);
    float lean = d.y+.062*d.x-.04*d.z+.019*sin(5.*bearing+3.*d.y);
    vec2 fan = vec2(turn,-turn);
    vec2 crossway = vec2(.52,1.)*lean;
    float wet = textureLod(paper,fan+crossway*.79,1.8).r;
    float drag = textureLod(paper,vec2(3.,2.)*fan+crossway*2.05+.32,1.5).r;
    float end = textureLod(paper,vec2(6.,5.)*fan+crossway*5.3+.61,2.1).r;
    vec3 sheet = vec3(wet,drag,end);
    if(high>0.){
        vec2 cap=d.xz;
        sheet=mix(sheet,vec3(textureLod(paper,.32*cap,1.8).r,textureLod(paper,.85*cap,2.1).r,
            textureLod(paper,1.62*cap,2.5).r),high);
    }
    return clamp((sheet-.57)*4.5,vec3(-1.),vec3(1.));
}

// 붓 배와 붓 끝의 너비를 달리한다. x는 안료가 닿은 양, y는 획의 윗면.
void cloud_pull(vec2 p, vec3 grain, vec4 span, vec2 bend, inout vec2 cloud){
    float x=mod(p.x-span.x+PI,TAU)-PI;
    float u=x/span.z;
    if(abs(u)>1.1)return;
    float v=(p.y-span.y-x*(bend.x+bend.y*u))/span.w;
    float body=1.-u*u+.13*grain.y;
    float pressure=v+.23*grain.x+.12*grain.y;
    float width=body*(.81-.26*u);
    float tip=.40*grain.x+.37*grain.y+.24*grain.z;
    float load=width-abs(pressure)+tip;
    float a=smoothstep(-.13,.17,load)*smoothstep(-.055,.33,body);
    a*=.83+.18*grain.y+.11*grain.z;
    float rim=smoothstep(-.52,.62,pressure+.28*grain.y);
    cloud=mix(cloud,vec2(1.,rim),clamp(a,0.,1.));
}

// 크고 작은 획이 겹치는 구름장과 한 줄만 남기는 자리를 번갈아 둔다.
vec2 cloud_scroll(vec2 p,vec3 g){
    vec2 c=vec2(0.);
    if(p.y<.09 || p.y>.94)return c;
    cloud_pull(p,g,vec4(-2.87,.325,.46,.040),vec2(.02,.046),c);
    cloud_pull(p,g,vec4(-2.48,.475,.47,.108),vec2(-.21,.030),c);
    cloud_pull(p,g,vec4(-2.26,.404,.37,.036),vec2(-.15,.020),c);
    cloud_pull(p,g,vec4(-1.92,.293,.38,.043),vec2(-.062,.018),c);
    cloud_pull(p,g,vec4(-1.73,.226,.21,.014),vec2(-.030,.025),c);

    cloud_pull(p,g,vec4(-1.16,.580,.48,.110),vec2(.16,.064),c);
    cloud_pull(p,g,vec4(-.91,.427,.45,.086),vec2(.115,.065),c);
    cloud_pull(p,g,vec4(-1.20,.396,.32,.045),vec2(-.04,.034),c);
    cloud_pull(p,g,vec4(-1.14,.323,.34,.018),vec2(-.022,.028),c);
    cloud_pull(p,g,vec4(-1.35,.190,.205,.013),vec2(.023,.037),c);
    cloud_pull(p,g,vec4(-.58,.266,.41,.035),vec2(-.12,.021),c);
    cloud_pull(p,g,vec4(-.21,.213,.25,.013),vec2(-.02,.024),c);

    cloud_pull(p,g,vec4(-.18,.475,.39,.082),vec2(-.135,-.028),c);
    cloud_pull(p,g,vec4(.42,.326,.43,.066),vec2(.12,.098),c);
    cloud_pull(p,g,vec4(.29,.259,.26,.021),vec2(.02,.03),c);
    cloud_pull(p,g,vec4(.84,.512,.51,.092),vec2(.18,-.045),c);
    cloud_pull(p,g,vec4(1.33,.393,.40,.057),vec2(-.03,.047),c);
    cloud_pull(p,g,vec4(1.50,.225,.30,.020),vec2(-.057,.05),c);

    cloud_pull(p,g,vec4(1.92,.574,.51,.131),vec2(-.17,.052),c);
    cloud_pull(p,g,vec4(2.27,.392,.42,.075),vec2(-.16,.075),c);
    cloud_pull(p,g,vec4(2.18,.306,.34,.026),vec2(-.13,.064),c);
    cloud_pull(p,g,vec4(2.60,.237,.29,.020),vec2(.01,.015),c);
    cloud_pull(p,g,vec4(2.91,.488,.54,.055),vec2(.12,.045),c);
    cloud_pull(p,g,vec4(-2.08,.762,.70,.079),vec2(-.03,-.078),c);
    cloud_pull(p,g,vec4(.13,.733,.59,.101),vec2(.07,-.029),c);
    return c*smoothstep(.09,.19,p.y)*(1.-smoothstep(.72,.94,p.y));
}
