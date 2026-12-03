"""Original inline vector illustrations for the offline style samples."""
from math import sin

# Artwork uses a 320 × 180 frame. Colours inherit the card's palette.
def drawing(name):
    a, b, ink, paper = "var(--a)", "var(--b)", "var(--fg)", "var(--surface)"
    def path(d, color, more=""):
        return f'<path d="{d}" fill="{color}" {more}/>'
    def circle(x,y,r,fill,extra=""):
        return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}" {extra}/>'
    def rect(x,y,w,h,fill,extra=""):
        return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{fill}" {extra}/>'
    def stroke(d,c,w=2,extra=""):
        return path(d,"none",f'stroke="{c}" stroke-width="{w}" {extra}')
    if name in ("wave","ribbon"):
        parts = []
        for j in range(17):
            points = [f'{x} {90 + (32 + j*1.3) * sin(x/50 + j/10) + (j-8)*3:.1f}' for x in range(-10,339,4)]
            parts.append(stroke("M"+" L".join(points),a if j%4==0 else b,1.7 if name=="wave" else 3.4))
        shape = "".join(parts)
    elif name=="lens":
        shape = circle(171,95,74,b)+circle(162,88,68,ink)+circle(162,88,54,paper)+circle(162,88,43,ink)+circle(162,88,30,b)+circle(157,82,18,a)+circle(149,74,6,paper)
        shape += "".join(stroke(f'M 162 23 L 162 30',paper,1.5,f'transform="rotate({n*5} 162 88)"') for n in range(72))
    elif name=="car":
        shape = stroke("M0 142 H320",b)+path("M13 119 32 104 79 94 111 65Q125 56 167 62L209 82 281 90Q303 94 309 115L306 129 16 130Z",b)
        shape+=path("M91 92 119 68Q135 62 157 67L187 83Z",ink)+path("M163 68 199 83 185 84Z",paper)+stroke("M18 117 88 105 182 95 300 104",paper,2)
        for x in (66,253):shape+=circle(x,125,18,ink)+circle(x,125,9,paper)+circle(x,125,4,b)
    elif name=="orbits":
        shape = ""
        for deg in (-39,-20,0,20,39):
            shape+=f'<ellipse cx="162" cy="93" rx="118" ry="34" transform="rotate({deg} 162 93)" fill="none" stroke="{b}" stroke-width="1.5"/>'
        shape+=circle(162,93,21,a)+circle(86,123,6,paper)
    elif name=="fold":
        shape=path("M42 139 116 27 190 40 120 151Z",b)+path("M120 151 190 40 223 104 180 160Z",a)+path("M180 160 223 104 272 24 243 134Z",b)+stroke("M42 139 120 151 190 40",paper,1.5)
    elif name in ("sheets","notes","mail"):
        shape=rect(55,38,161,103,b,'transform="rotate(-10 140 90)"')+rect(92,49,165,104,paper,f'stroke="{ink}" stroke-width="2" transform="rotate(7 170 100)"')
        if name=="mail":shape+=stroke("M90 47 168 110 256 68 M99 143 146 103 M246 150 205 113",a,2.5)
        else:
            shape+=stroke("M119 73 209 84 M116 86 184 95 M111 113 215 126 M109 123 196 134",ink,2)
            shape+=circle(239,54,16,a)
    elif name=="flight":
        shape="".join(circle((i*61+14)%317, (i*43+3)%160, 0.8 if i%3 else 1.6, b) for i in range(43))
        shape+=stroke("M-10 172Q190 148 245 33",b,2)+path("M228 55 251 23 245 49 237 46Z",ink)+stroke("M0 179Q174 110 320 149",b,4)
    elif name=="track":
        shape="".join(stroke(f'M-22 {166-i*13}H112 C212 {166-i*13} 203 {54-i*6} 305 {34-i*8} L355 20',b if i%2 else a,3.4) for i in range(7))
        shape+=circle(236,64,13,ink)
    elif name in ("keys","grid"):
        shape="".join(stroke(f'M{x} 18V163',b,0.8) for x in range(21,320,21))+ "".join(stroke(f'M10 {y}H310',b,0.8) for y in range(18,180,21))
        if name=="keys":
            for x,y,ch in [(60,75,"⌘"),(126,61,"K"),(193,48,"↵")]:
                shape+=rect(x,y,57,54,ink,'rx="7"')+rect(x+3,y-5,52,52,paper,f'rx="6" stroke="{a}" stroke-width="2"')+f'<text x="{x+28}" y="{y+28}" text-anchor="middle" fill="{ink}" font-size="23">{ch}</text>'
        else:shape+=path("M55 146 158 31 165 146Z",ink)+path("M165 146 158 31 272 146Z",b)+stroke("M55 146H272",a,2)
    elif name=="hills":
        shape=rect(0,0,320,180,paper)+circle(239,48,26,b)+path("M0 98 55 60 100 94 148 41 212 98 264 67 320 103V180H0Z",b)+path("M0 132 77 99 134 131 216 87 320 120V180H0Z",a)+path("M0 162 65 149 145 160 222 132 320 151V180H0Z",ink)
        shape+=path("M182 129V108H204V129Z",paper)+path("M178 108 193 95 208 108Z",ink)
    elif name=="tiles":
        shape=rect(18,9,133,105,b,'rx="8"')+circle(77,62,30,a)+rect(161,9,140,64,a,'rx="8"')+path("M165 67 199 24 224 57 243 36 293 67Z",paper)+rect(161,81,140,92,b,'rx="8"')+circle(231,130,24,ink)+rect(18,122,133,51,ink,'rx="8"')
    elif name in ("rings","record","sun"):
        if name=="sun":
            shape=circle(160,91,58,b)+path("M0 117Q86 88 169 122T320 111V180H0Z",a)+path("M0 153Q99 125 166 149T320 139V180H0Z",b)
        elif name=="record":
            shape=rect(74,7,172,166,b)+circle(161,90,72,ink)
            shape+="".join(circle(161,90,r,"none",f'stroke="{paper}" opacity=".35"') for r in range(29,66,5))+circle(161,90,20,a)+circle(161,90,4,ink)
        else:
            shape="".join(circle(160,90,r,"none",f'stroke="{b}" stroke-width="9" opacity=".42"')+circle(160,90,r,"none",f'stroke="{a}" stroke-width="9" stroke-dasharray="{r*4.2:.1f} {r*2.1:.1f}" transform="rotate({-94+i*32} 160 90)"') for i,r in enumerate((65,47,29)))
    elif name=="map":
        shape=rect(0,0,320,180,paper)
        for x in range(-90,400,36): shape+=stroke(f'M{x} 0l90 180',b,3)
        for y in range(-50,260,34): shape+=stroke(f'M0 {y}l320 -73',b,3)
        shape+=stroke("M66 128 114 117 102 93 151 82 141 64 226 44 239 68",a,7,'stroke-linejoin="round"')+circle(66,128,8,ink)+circle(239,68,8,paper,f'stroke="{a}" stroke-width="4"')
    elif name=="path":
        shape=stroke("M50 139Q99 140 113 107T175 80Q210 87 212 58T272 33",b,9)
        for i,(x,y) in enumerate([(58,138),(119,98),(180,80),(229,43)]):
            shape+=circle(x,y,18,a if i<3 else b)+f'<text x="{x}" y="{y+6}" text-anchor="middle" fill="{paper}" font-size="16" font-weight="700">{i+1}</text>'
    elif name=="card":
        shape=rect(73,32,173,110,b,'rx="14" transform="rotate(-9 150 82)"')+rect(93,46,170,110,a,'rx="14"')+rect(109,69,24,18,paper,'rx="4"')+stroke("M110 130H170",paper,4)+circle(233,131,9,b)
    elif name=="box":
        shape=path("M72 69 159 25 248 68 162 118Z",b)+path("M72 69 162 118V164L72 116Z",a)+path("M162 118 248 68V118L162 164Z",ink)+stroke("M118 45 207 92V116",paper,8)
    elif name=="cup":
        shape=circle(167,95,74,b)+path("M100 65H219L199 153H124Z",paper)+path("M120 91H211L205 119H127Z",a)+rect(96,57,128,11,ink,'rx="4"')+stroke("M180 57 191 26 209 24",ink,6)
    elif name in ("bars","line"):
        shape="".join(stroke(f'M8 {y}H312',b,0.8) for y in (32,65,98,131,164))
        if name=="line":
            shape+=path("M9 128 47 117 86 127 124 74 158 87 201 60 244 78 309 25V164H9Z",b,'opacity=".35"')+stroke("M9 128 47 117 86 127 124 74 158 87 201 60 244 78 309 25",a,4)
        else:
            for i,h in enumerate((53,78,48,90,83,108,79,131)): shape+=rect(14+i*38,162-h,18,h,a if i%3==0 else b,'rx="2"')
    else: raise ValueError(name)
    return f'<svg viewBox="0 0 320 180" preserveAspectRatio="xMidYMid meet" aria-hidden="true">{shape}</svg>'
