"""One horizontal projection per grounded cell. Two pixels per cell on every map."""
from functools import lru_cache
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

NAVY, TEXT, MUTED = "#13333C", "#13333C", "#4A646B"
BG, GRID, RULE = "#F2F6F5", "#DDE7E5", "#CADAD7"
MAIN, SIDE = "#A1B3BF", "#C9DFD6"
ON, OFF, OTHER = "#C13F09", "#006557", "#7634AE"
IN, MISS = "#153748", "#BD253E"
SCALE = 2/1.5


@lru_cache(maxsize=24)
def face(size, bold):
    weight = "Bold" if bold else "Regular"
    path = Path("/usr/share/fonts/opentype/noto") / f"NotoSansCJK-{weight}.ttc"
    return ImageFont.truetype(str(path), size, index=1)


def draw(grids, report, dest):
    width, height, pitch = 2460, 3810, 1082
    image = Image.new("RGB", (width,height), BG)
    pen = ImageDraw.Draw(image)

    def label(x,y,s,size=26,color=TEXT,bold=False,align="l"):
        pen.text((x,y),s,color,font=face(size,bold),anchor=align+"m")

    def ring(x,y,r,entered):
        box = (x-r,y-r,x+r,y+r)
        if entered:
            pen.ellipse(box,outline=IN,width=3)
        else:
            for a in range(0,360,45):
                pen.arc(box,a,a+27,fill=MISS,width=3)

    def point(dx,dy,n,w,color):
        x,y = dx+2*(n%w),dy+2*(n//w)
        pen.rectangle((x,y,x+1,y+1),fill=color)

    def panel(x,y,key):
        row, field = report["fields"][key], grids[key]
        w,h = field["size"]
        dx,dy = x+398-w, y+532-h
        pen.rounded_rectangle((x,y,x+1184,y+1058),radius=22,fill="white",outline=RULE,width=2)
        pen.rounded_rectangle((x+15,y+15,x+781,y+1043),radius=12,fill="#F7F9F9")
        pen.rectangle((dx-1,dy-1,dx+2*w,dy+2*h),fill="#F2F6F6",outline=RULE,width=1)
        for offset in range(100,int(row["bounds_m"][0]),100):
            line = dx+round(offset*SCALE)
            pen.line((line,dy,line,dy+2*h-1),GRID)
        for offset in range(100,int(row["bounds_m"][1]),100):
            line = dy+round(offset*SCALE)
            pen.line((dx,line,dx+2*w-1,line),GRID)
        visited = {n for a,count in row["touched_rle"] for n in range(a,a+count)}
        for band, indices in field["bands"].items():
            for n in indices:
                color = (ON if band=="main" else OFF) if n in visited else (MAIN if band=="main" else SIDE)
                point(dx,dy,n,w,color)
        for n in visited - field["reach"]:
            point(dx,dy,n,w,OTHER)
        a,b = field["origin"]
        for name, arena in field["arenas"].items():
            i,_,j = arena["center"]
            ring(dx+round((i-a)*SCALE),dy+round((j-b)*SCALE),round(arena["radius"]*SCALE),
                 row["arena_contacts"][name] is not None)

        tx, right = x+809,x+1152
        def rowtext(at,left,right_text,color=TEXT):
            label(tx,y+at,left,24,MUTED)
            label(right,y+at,right_text,25,color,True,"r")

        def rule(at):
            pen.line((tx,y+at,right,y+at),RULE,2)

        label(tx,y+58,key.upper()+"    "+row["title"],41,TEXT,True)
        a,b = row["bounds_m"]
        label(tx,y+114,f"외곽  {a:.0f} × {b:.0f} m",25,MUTED)
        rule(156)
        bands = row["bands"]
        samples = sum(v["sampled"] for v in bands.values())
        total = sum(v["estimated"] for v in bands.values())
        label(tx,y+203,"접지 칸  /  보행 추정 칸",27,TEXT,True)
        label(tx,y+268,f"{samples:,} / {total:,}" if samples else "접지 표본 없음",40,TEXT,True)
        for i,(k,title) in enumerate((("main","주동선 안"),("near","밖 6 m 이내"),("far","밖 6 m 초과"))):
            value = bands[k]
            rowtext(345+61*i,title,f'{value["sampled"]:,} / {value["estimated"]:,}', ON if i==0 else OFF)
        rule(511)
        rowtext(553,"기록 없는 칸",f"{total-samples:,}")
        rowtext(607,"추정 밖 접지",f'{row["outside_reached"]:,}',OTHER)
        rule(651)
        label(tx,y+696,"추정 안 접지의 출발 조건",25,TEXT,True)
        rowtext(751,"새 게임에서",f'{sum(v["new_game"] for v in bands.values()):,}')
        rowtext(805,"구간 시작·재개에서만",f'{sum(v["map_or_resume_only"] for v in bands.values()):,}')
        rule(849)
        contact = row["arena_contacts"]
        rowtext(904,"전투터 진입",f"{sum(map(bool,contact.values()))} / {len(contact)}")
        missing = [k for k,v in contact.items() if not v]
        label(tx,y+976,("미확인   "+" · ".join(missing)) if missing else "모든 전투터에 접지 기록",22,
              MISS if missing else MUTED,True)

    total = report["counts"]
    pen.rectangle((0,0,width,208),fill=NAVY)
    label(45,48,"문경새재    /    패드 입력 재생     01 – 02",28,"#A6D7C8",True)
    label(39,131,"여섯 탐험맵에서 실제로 밟은 곳",59,"white",True)
    label(2411,60,"북쪽이 위    ·    옅은 눈금 100 m    ·    접지 한 칸 1.5 m × 1.5 m",29,"#D7E8E1",True,"r")
    label(2411,132,f'프로필 {total["profiles"]:,}개    ·    중복 제외 {total["ticks"]:,}프레임    ·    제외 프로필 {total["excluded"]:,}개',
          29,"white",True,"r")
    for x,color,name in ((43,MAIN,"주동선 추정"),(328,SIDE,"그 밖의 보행 추정"),(680,ON,"주동선 안 접지"),
                         (988,OFF,"주동선 밖 접지"),(1300,OTHER,"추정 밖 접지")):
        pen.rounded_rectangle((x,248,x+29,277),4,fill=color)
        label(x+44,261,name,28,TEXT,True)
    for x,flag,text in ((1643,True,"전투터 진입 확인"),(2036,False,"진입 미확인")):
        ring(x,263,18,flag)
        label(x+33,261,text,28,TEXT,True)
    for col,group in enumerate(("abc","def")):
        x = 33+1210*col
        label(x+12,351,f"{1+col}스테이지",37,TEXT,True)
        bar = x+1148
        pen.line((bar-133,353,bar,353),TEXT,4)
        for xx in (bar-133,bar):
            pen.line((xx,344,xx,362),TEXT,4)
        label(bar-156,351,"100 m",25,MUTED,True,"r")
        for idx,key in enumerate(group):
            panel(x,396+idx*pitch,key)
    label(44,3669,"색이 짙은 칸은 일시 정지·등반·공중 동작을 뺀 접지 위치입니다. 빈 칸의 통행 가능성이나 실제 플레이어의 탐험 성향은 판단할 수 없습니다.",28,TEXT,True)
    label(44,3720,"주동선은 본길이 참조한 바닥과 벽 아래·위의 띠입니다. 전투터 진입은 지정 바닥과 반경을 모두 확인하며 전투 성공을 뜻하지 않습니다.",26,MUTED)
    label(44,3770,f'Godot  {report["engine"]}    /    runtime  {report["runtime"][:16]}    /    두 번째 방문부터는 같은 칸을 다시 세지 않습니다.',24,MUTED)
    image.save(dest, format="PNG")
