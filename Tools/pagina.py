# Escribe la página de Brisa en sus dos idiomas: docs/index.html (inglés) y docs/es/index.html (español).
# Uso: python3 Tools/pagina.py. Los estilos y las animaciones están en docs/estilos.css, demo.js y escenas.js.
from hashlib import sha256
from pathlib import Path
R='https://github.com/sergionvte/Brisa'
# Sin versión en el nombre: así el enlace baja siempre la última, sin pasar por GitHub.
D=R+'/releases/latest/download/Brisa.dmg'
ICONS={'clips':'M17 16h14M15 12h18v19a3 3 0 0 1-3 3H18a3 3 0 0 1-3-3zM20 9h8v5h-8zM20 21h8M20 27h5',
  'awake':'M13 18h17v9a6 6 0 0 1-6 6h-5a6 6 0 0 1-6-6zM30 20h2a4 4 0 0 1 0 8h-2M18 10v3M25 10v3',
  'scroll':'M17 34V14l-5 5M17 14l5 5M31 14v20l-5-5M31 34l5-5',
  'middle':'M16 19a8 8 0 0 1 16 0v10a8 8 0 0 1-16 0zM24 17v5',
  'gestures':'M24 11l-4 4M24 11l4 4M24 37l-4-4M24 37l4-4M11 24l4-4M11 24l4 4M37 24l-4-4M37 24l-4 4M24 24h.1',
  'edges':'M11 14h26v20H11zM17 20v8M31 20v8',
  'windows':'M12 12h16v14H12zM20 30v6h16V22h-4',
  'pocket':'M12 13h24v15l-12 8-12-8zM18 19h12',
  'notes':'M12 12h18v24H12zM17 19h8M17 25h8M36 15v5M36 27v5',
  'bar':'M12 12h24v24H12zM26 20l-5 5 5 5M31 17h.1',
  'lock':'M14 22h20v13H14zM18 22v-4a6 6 0 0 1 12 0v4'}

def version(name):
    # Cambia con el archivo: sin esto, el navegador junta la página nueva con los dibujos viejos durante diez minutos.
    return sha256((Path(__file__).parent.parent/'docs'/name).read_bytes()).hexdigest()[:8]

def scenes(es):
    g='fill="none" stroke-linecap="round"'
    pointer='<path d="M0 0V26L7 20L12 31L17 29L12 18H21Z" fill="#fff" stroke="#0a2529" stroke-width="2" stroke-linejoin="round"/>'
    doc=lambda x,y,c,k='',i=0:f'<g class="{k}" style="--i:{i}"><path d="M{x} {y+6}a6 6 0 0 1 6-6h22l14 14v32a6 6 0 0 1-6 6h-30a6 6 0 0 1-6-6z" fill="{c}"/><path d="M{x+28} {y}v8a6 6 0 0 0 6 6h8z" fill="#fff" opacity=".45"/></g>'
    rows=''.join(f'<rect class="junk" style="--i:{i}" x="{x}" y="{y}" width="{w}" height="26" rx="8" fill="var(--c{c})"/>' for i,(x,y,w,c) in enumerate([(60,62,120,'hip'),(192,62,70,'ard2'),(274,62,140,'hip'),(60,100,80,'ard2'),(152,100,150,'hip'),(314,100,100,'ard2'),(60,138,170,'hip'),(242,138,90,'ard2'),(344,138,70,'hip')]))
    clean=f'''{rows}<path class="draw" pathLength="1" d="M-500 196H376A52 52 0 1 0 327 126" {g} stroke="var(--a)" stroke-width="30"/><path class="draw late" pathLength="1" d="M-500 240H220A24 24 0 1 1 197 272" {g} stroke="var(--r)" stroke-width="17"/><text class="after" x="56" y="100" font-size="50" font-weight="700" fill="#fff">3.23 GB</text><text class="after" x="58" y="134" font-size="20" fill="#fff" opacity=".8">{'libres otra vez' if es else 'free again'}</text>'''
    fold=''
    for i,(n,c) in enumerate(zip(['Imágenes','Audio','Videos'] if es else ['Images','Audio','Videos'],['var(--a)','var(--r)','#ffd9a8'])):
        x=36+i*140
        fold+=f'<path d="M{x} 186a12 12 0 0 1 12-12h34l12 14h58a12 12 0 0 1 12 12v60h-128z" fill="{c}" opacity=".55"/>'
        for j in range(2):
            k=i+j*3; dx,dy,r=[(150,-130,-14),(-90,-112,9),(-190,-138,20),(262,-66,12),(60,-60,-20),(-120,-58,-8)][k]
            fold+=f'<g class="file" style="--x:{dx}px;--y:{dy}px;--t:{r}deg;--i:{k}">{doc(x+22+j*42,166-j*8,c)}</g>'
        fold+=f'<rect x="{x}" y="206" width="128" height="64" rx="12" fill="{c}"/><text x="{x+64}" y="246" text-anchor="middle" font-size="19" font-weight="700" fill="var(--g)">{n}</text>'
    # Lo que asoma en el borde, y la barra con la que se pasa de una cosa a otra en la tarjeta.
    DOTS=['var(--r)','var(--a)','#ffd9a8']
    rest='<rect x="467" y="62" width="40" height="176" rx="12" fill="var(--chip)"/>'+''.join(f'<rect x="472" y="{y}" width="4.5" height="{h}" rx="2.2" fill="{c}"/>' for y,h,c in ((74,26,DOTS[0]),(108,26,DOTS[1]),(142,26,DOTS[2]),(182,10,'#fff'),(212,10,'#fff')))
    def bar(x,y,w,on):
        tray=lambda x:f'<path d="M{x} {y+13}l3-6h8l3 6v5h-14zM{x} {y+13}h4l1.5 2h3l1.5-2h4" {g} stroke="#fff" stroke-width="1.8" stroke-linejoin="round"/>'
        clip=lambda x:f'<rect x="{x}" y="{y+7}" width="10" height="12" rx="2.5" fill="none" stroke="#fff" stroke-width="1.8"/><rect x="{x+3}" y="{y+5}" width="4" height="3.5" rx="1" fill="#fff"/>'
        at={0:x+4,1:x+28,2:x+52,3:x+w-52,4:x+w-28}[on]
        return f'<rect x="{x}" y="{y}" width="{w}" height="26" rx="9" fill="var(--card)"/><rect x="{at}" y="{y+3}" width="24" height="20" rx="7" fill="var(--chip)"/>'+''.join(f'<circle cx="{x+16+i*24}" cy="{y+13}" r="5" fill="{c}"/>' for i,c in enumerate(DOTS))+tray(x+w-47)+clip(x+w-21)
    items=['Comprar pan','Llamar a Ana','Regar las plantas'] if es else ['Buy bread','Call Ana','Water the plants']
    chk=''.join(f'<rect x="196" y="{126+i*40}" width="24" height="24" rx="7" fill="none" stroke="var(--a)" stroke-width="3"/>'+(f'<g class="tick" style="--i:{i}"><rect x="196" y="{126+i*40}" width="24" height="24" rx="7" fill="var(--a)"/><path d="M202 {139+i*40}l5 5l8-11" {g} stroke="var(--g)" stroke-width="3.5"/></g>' if i<2 else '')+f'<text x="234" y="{145+i*40}" font-size="20" fill="#fff">{t}</text>' for i,t in enumerate(items))
    notes=f'''{rest}<g class="note"><rect x="170" y="44" width="286" height="212" rx="22" fill="var(--chip)"/>{bar(182,54,262,0)}<text x="194" y="107" font-size="22" font-weight="700" fill="#fff">{'Hoy' if es else 'Today'}</text>{chk}</g><g class="near" transform="translate(444 150)">{pointer}</g>'''
    pocket=f'''<rect x="-190" y="52" width="400" height="196" rx="20" fill="var(--card)"/><circle cx="-168" cy="74" r="5" fill="var(--a)"/><circle cx="-151" cy="74" r="5" fill="var(--a)" opacity=".6"/><circle cx="-134" cy="74" r="5" fill="var(--a)" opacity=".3"/>{''.join(f'<g opacity=".35">{doc(-160+i*62,100+j*70,"var(--a)")}</g>' for i in range(6) for j in range(2) if (i,j) not in ((3,0),(4,0),(4,1)))}{rest}<g class="pocket"><rect x="296" y="46" width="172" height="208" rx="26" fill="var(--chip)"/>{bar(308,58,148,3)}<rect x="310" y="94" width="144" height="146" rx="14" fill="none" stroke="var(--a)" stroke-width="3" stroke-dasharray="9 9"/></g><g class="drop">{doc(326,96,'var(--r)')}{doc(372,112,'#fff')}{doc(346,150,'var(--a)')}<g transform="translate(396 176)">{pointer}</g></g>'''
    wins=''
    for i,c in enumerate(['var(--r)','var(--a)','#ffd9a8']):
        x=40+i*140
        body=['<rect x="{0}" y="118" width="88" height="9" rx="4" fill="#fff" opacity=".7"/><rect x="{0}" y="136" width="60" height="9" rx="4" fill="#fff" opacity=".4"/><rect x="{0}" y="154" width="76" height="9" rx="4" fill="#fff" opacity=".4"/>','<circle cx="{1}" cy="138" r="24" fill="#fff" opacity=".85"/><path d="M{2} 127v22l18-11z" fill="var(--g)"/>','<rect x="{0}" y="116" width="40" height="48" rx="7" fill="#fff" opacity=".75"/><rect x="{3}" y="116" width="40" height="48" rx="7" fill="#fff" opacity=".4"/>'][i].format(x+16,x+60,x+54,x+64)
        wins+=f'<rect x="{x}" y="86" width="120" height="96" rx="13" fill="{c}" opacity=".5"/><circle cx="{x+14}" cy="100" r="3.5" fill="#fff"/><circle cx="{x+25}" cy="100" r="3.5" fill="#fff"/>{body}'
    key=lambda x,w,t:f'<g class="key"><rect x="{x}" y="224" width="{w}" height="44" rx="11" fill="var(--chip)"/><text x="{x+w/2}" y="253" text-anchor="middle" font-size="20" font-weight="600" fill="#fff">{t}</text></g>'
    windows=f'<rect x="20" y="60" width="440" height="148" rx="26" fill="var(--card)"/>{wins}<rect class="pick" x="312" y="78" width="136" height="112" rx="19" fill="none" stroke="var(--a)" stroke-width="5"/>{key(158,58,"⌘")}{key(226,96,"Tab")}'
    keys=''.join(f'<rect class="k" style="--i:{c+r}" x="{58+c*37+r*9}" y="{66+r*37}" width="30" height="30" rx="8" fill="var(--chip)"/>' for r in range(4) for c in range(9))
    lock=f'''<rect x="36" y="44" width="408" height="212" rx="26" fill="var(--card)"/>{keys}<rect class="k" style="--i:6" x="140" y="214" width="200" height="28" rx="8" fill="var(--chip)"/><g class="lock"><circle cx="240" cy="146" r="56" fill="var(--a)"/><path class="shackle" d="M222 142v-14a18 18 0 0 1 36 0v14" {g} stroke="var(--g)" stroke-width="8"/><rect x="212" y="140" width="56" height="40" rx="10" fill="var(--g)"/></g>'''
    # El portapapeles: se elige la segunda cosa y aparece en el documento.
    row=lambda y,mark:f'<g transform="translate(270 {y})">{mark}<rect x="42" y="5" width="112" height="8" rx="4" fill="#fff"/><rect x="42" y="20" width="70" height="8" rx="4" fill="#fff" opacity=".45"/></g>'
    photo='<rect width="32" height="32" rx="8" fill="#ffd9a8"/><circle cx="22" cy="11" r="4" fill="#fff"/><path d="M4 27l9-11 7 8 4-4 5 7z" fill="var(--g)"/>'
    text=f'<path d="M5 9h22M5 16h22M5 23h13" {g} stroke="#fff" stroke-width="3.5"/>'
    link=f'<g transform="rotate(-45 16 16)"><path d="M13 10H8a6 6 0 0 0 0 12h5M19 10h5a6 6 0 0 1 0 12h-5M12 16h8" {g} stroke="var(--r)" stroke-width="3.5"/></g>'
    clips=f'''<rect x="-120" y="40" width="330" height="220" rx="20" fill="var(--card)"/><circle cx="-98" cy="62" r="5" fill="var(--a)"/><circle cx="-81" cy="62" r="5" fill="var(--a)" opacity=".6"/><circle cx="-64" cy="62" r="5" fill="var(--a)" opacity=".3"/>{''.join(f'<rect x="20" y="{y}" width="{w}" height="9" rx="4" fill="var(--a)" opacity=".35"/>' for y,w in ((92,160),(110,120),(222,140)))}<g class="after"><rect x="20" y="132" width="160" height="76" rx="12" fill="#ffd9a8"/><circle cx="140" cy="154" r="9" fill="#fff"/><path d="M34 198l38-44 28 32 16-15 26 27z" fill="var(--g)"/></g>{rest}<g class="note"><rect x="250" y="44" width="206" height="212" rx="22" fill="var(--chip)"/>{bar(262,54,182,4)}<rect class="after" x="258" y="132" width="190" height="56" rx="14" fill="var(--a)" opacity=".3"/>{row(92,text)}{row(144,photo)}{row(198,link)}</g><g class="near" transform="translate(412 162)">{pointer}</g>'''
    # El menú: la última pasa a ser la primera y las demás le hacen sitio.
    w=lambda d:f'<path d="{d}" {g} stroke="var(--ic)" stroke-width="3.2" stroke-linejoin="round"/>'
    icons=[w(ICONS[k]) for k in ['clips', 'awake', 'scroll', 'middle', 'gestures', 'edges', 'windows', 'pocket']]
    menu='<rect x="36" y="36" width="408" height="228" rx="26" fill="var(--card)"/>'
    hand=f'<g transform="translate(112 106)">{pointer}</g>'
    for i,icon in reversed(list(enumerate(icons))):
        was=7 if i==0 else i-1; dx,dy=(was%4-i%4)*92,(was//4-i//4)*100; on=i in (0,2,3,6)
        menu+=f'<g class="file" style="--x:{dx}px;--y:{dy}px;--t:0deg;--i:{0 if i==0 else 2};--ic:{"var(--g)" if on else "#fff"}"><g transform="translate({66+i%4*92} {58+i//4*100}) scale(1.5)"><rect width="48" height="48" rx="13" fill="{"var(--a)" if on else "var(--chip)"}"/>{icon}</g>{hand if i==0 else ""}</g>'
    # El scroll: la rueda baja y los dedos suben, y las dos páginas avanzan igual.
    def sheet(x,name):
        lines=''.join(f'<rect x="{x+18}" y="{54+i*24}" width="{[150,118,150,86][i%4]}" height="{34 if i%4==2 else 9}" rx="{9 if i%4==2 else 4}" fill="{"var(--a)" if i%8==2 else "var(--r)" if i%4==2 else "#fff"}" opacity="{1 if i%4==2 else .55}"/>' for i in range(10) if i%4!=3)
        return f'<clipPath id="{name}"><rect x="{x}" y="28" width="186" height="128" rx="16"/></clipPath><rect x="{x}" y="28" width="186" height="128" rx="16" fill="var(--chip)"/><g clip-path="url(#{name})"><g class="paper">{lines}</g></g>'
    scroll=f'''<rect x="20" y="12" width="440" height="276" rx="26" fill="var(--card)"/>{sheet(40,'by-mouse')}{sheet(254,'by-pad')}<rect x="107" y="174" width="52" height="92" rx="26" fill="none" stroke="#fff" stroke-width="4"/><rect class="wheel" x="128" y="204" width="10" height="20" rx="5" fill="var(--a)"/><path d="M180 198v42M170 230l10 10 10-10" {g} stroke="var(--a)" stroke-width="5" stroke-linejoin="round"/><rect x="282" y="174" width="112" height="92" rx="14" fill="var(--chip)"/><g class="two" fill="var(--a)"><circle cx="326" cy="200" r="10"/><circle cx="350" cy="196" r="10"/></g><path d="M416 240v-42M406 208l10-10 10 10" {g} stroke="var(--a)" stroke-width="5" stroke-linejoin="round"/>'''
    # Las apps sueltas acaban en una sola lista, cada una con su interruptor.
    one='<rect x="84" y="22" width="312" height="256" rx="26" fill="var(--card)"/>'
    names=['Scroll','Clic central','Mac despierta','Ventanas'] if es else ['Scrolling','Middle click','Keep awake','Windows']
    for i,(k,n,c,on,x,y,t) in enumerate(zip(['scroll','middle','awake','windows'],names,['var(--a)','var(--r)','#ffd9a8','#fff'],[1,1,0,1],[-84,262,-70,250],[-14,-50,40,22],[-16,14,12,-12])):
        top=36+i*58
        one+=f'<g class="after"><text x="160" y="{top+32}" font-size="20" font-weight="600" fill="#fff">{n}</text><rect x="330" y="{top+11}" width="48" height="28" rx="14" fill="{"var(--a)" if on else "var(--chip)"}"/><circle cx="{364 if on else 344}" cy="{top+25}" r="10" fill="{"var(--g)" if on else "#fff"}"/></g><g class="file" style="--x:{x}px;--y:{y}px;--t:{t}deg;--i:{i};--ic:#0a2529"><g transform="translate(100 {top+1})"><rect width="48" height="48" rx="13" fill="{c}"/>{w(ICONS[k])}</g></g>'
    return dict(clean=('xMidYMid',clean),organize=('xMidYMid','<g transform="translate(0 -44)">'+fold+'</g>'),notes=('xMaxYMid',notes),pocket=('xMaxYMid',pocket),clips=('xMaxYMid',clips),windows=('xMidYMid',windows),menu=('xMidYMid',menu),lock=('xMidYMid',lock),scroll=('xMidYMid',scroll),one=('xMidYMid',one))

def mouse():
    # Con la mano: el ratón va a la derecha y entra el escritorio de la izquierda. En reposo se ve el final.
    win=lambda x,y,w,h,c:f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="11" fill="{c}"/><circle cx="{x+13}" cy="{y+12}" r="3.5" fill="var(--g)"/><circle cx="{x+24}" cy="{y+12}" r="3.5" fill="var(--g)"/>'
    return f'''<clipPath id="desk"><rect x="80" y="26" width="320" height="162" rx="18"/></clipPath><g clip-path="url(#desk)"><g class="swap"><rect x="80" y="26" width="320" height="162" fill="var(--chip)"/>{win(112,50,150,92,'var(--a)')}{win(222,82,140,86,'#fff')}<rect x="400" y="26" width="320" height="162" fill="var(--card2)"/>{win(460,48,200,118,'var(--r)')}</g></g><g class="hand"><path class="held" d="M259 246v-8a26 26 0 0 1 52 0v8z" fill="var(--a)"/><path d="M285 212v34M259 246h52" stroke="#fff" stroke-width="3"/><rect x="259" y="212" width="52" height="76" rx="26" fill="none" stroke="#fff" stroke-width="4"/></g>'''

def page(L):
    p,es=L['p'],L['lang']=='es'
    sl=lambda cls,kind,lab,now,mx,ori:f'<div class="edge {cls}" data-kind="{kind}" role="slider" tabindex="0" aria-label="{lab}" aria-valuemin="{1 if kind=="song" else 0}" aria-valuemax="{mx}" aria-valuenow="{now}" aria-orientation="{ori}"><span>{lab}</span></div>'
    li=lambda x:''.join(f'<li>{i}</li>' for i in x)
    facts=lambda x:''.join(f'\n        <div><h3>{a}</h3><p>{b}</p></div>' for a,b in x)
    drawn=scenes(es)
    dl=lambda x:''.join(f'\n        <div class="tool"><dt>{a}</dt><dd>{b}</dd><div class="scene" data-theme="brisa" data-follows aria-hidden="true"><svg viewBox="0 0 480 300" preserveAspectRatio="{drawn[k][0]} meet">{drawn[k][1]}</svg></div></div>' for k,a,b in x)
    more=''.join(f'\n        <div><dt><svg viewBox="8 7 32 32" aria-hidden="true"><path d="{ICONS[k]}"/></svg>{a}</dt><dd>{b}</dd></div>' for k,a,b in L['more'])
    def panel(k,n):
        r,d=drawn[k]
        return f'<div class="panel scene" role="tabpanel" id="panel-{k}" aria-labelledby="tab-{k}" data-theme="brisa" data-follows{"" if n==0 else " hidden"}><svg viewBox="0 0 480 300" preserveAspectRatio="{r} meet" aria-hidden="true">{d}</svg></div>'
    # A escala: la línea entera es un segundo de un núcleo.
    cost=''.join(f'<li><span>{t}</span><b>{v:.2f} s</b><i style="--v:{v}"></i></li>' for t,v in L['cost'])
    story=''.join(f'<li><time datetime="{d}">{w}</time><h3>{t}</h3><p>{x}</p></li>' for d,w,t,x in L['growth'])
    opts=lambda x,k:''.join(f'<li><button type="button" data-{k}="{i}" aria-pressed="false">{t}</button></li>' for i,t in zip(L['ids'][k],x))
    # Las capturas, en claro u oscuro según el Mac; escenas.js cambia el tema en la dirección.
    shot=lambda k,w,h,alt:f'<picture><source srcset="{p}imagenes/temas/{k}-{L["lang"]}-brisa-light.webp" media="(prefers-color-scheme: light)"><img src="{p}imagenes/temas/{k}-{L["lang"]}-brisa-dark.webp" width="{w}" height="{h}" loading="lazy" alt="{alt}"></picture>'
    hub=f'<a class="button quiet" href="{R}"><svg viewBox="0 0 16 16" width="20" height="20" fill="currentColor" aria-hidden="true"><path d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27s1.36.09 2 .27c1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.01 8.01 0 0 0 16 8c0-4.42-3.58-8-8-8Z"/></svg>{L["hub"]}</a>'
    gust='<svg viewBox="0 0 1024 1024" aria-hidden="true"><path d="M-80 585H660A171 171 0 1 0 499.3 355.5" stroke="var(--a)" stroke-width="118"/><path d="M-80 750H381A82 82 0 1 1 304 860" stroke="var(--r)" stroke-width="73"/></svg>'
    return f'''<!doctype html>
<html lang="{L['lang']}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{L['title']}</title>
<meta name="description" content="{L['desc']}">
<link rel="canonical" href="https://sergionvte.github.io/Brisa/{'es/' if es else ''}">
<link rel="alternate" hreflang="en" href="https://sergionvte.github.io/Brisa/">
<link rel="alternate" hreflang="es" href="https://sergionvte.github.io/Brisa/es/">
<meta property="og:type" content="website">
<meta property="og:title" content="{L['title']}">
<meta property="og:description" content="{L['desc']}">
<meta property="og:site_name" content="Brisa">
<meta property="og:url" content="https://sergionvte.github.io/Brisa/{'es/' if es else ''}">
<meta property="og:locale" content="{'es_MX' if es else 'en_US'}">
<meta property="og:image" content="https://sergionvte.github.io/Brisa/imagenes/compartir-{L['lang']}.png">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="{L['card']}">
<meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#cde8e3" media="(prefers-color-scheme: light)">
<meta name="theme-color" content="#0a2529" media="(prefers-color-scheme: dark)">
<link rel="icon" href="{p}imagenes/icono.png">
<link rel="stylesheet" href="{p}estilos.css?v={version('estilos.css')}">
<script src="{p}demo.js?v={version('demo.js')}" type="module"></script>
<script src="{p}escenas.js?v={version('escenas.js')}" type="module"></script>
</head>
<body>
<a class="skip" href="#main">{L['skip']}</a>
<header class="wrap top">
  <a class="brand" href="./"><img src="{p}imagenes/icono.png" width="36" height="36" alt="">Brisa</a>
  <a href="#support">{L['help']}</a>
  <a class="source" href="{R}">{L['code']}</a>
  <a href="{L['other'][1]}" hreflang="{L['other'][2]}" lang="{L['other'][2]}">{L['other'][0]}</a>
</header>
<main id="main">
  <div class="wrap hero">
    <div>
      <h1>{L['h1']}</h1>
      <p class="lead">{L['lead']}</p>
      <div class="actions"><a class="button" href="{D}">{L['get']}</a>{hub}<a href="#install">{L['how']}</a></div>
      <p class="fine">{L['fine']}</p>
    </div>
    <div class="mac">
      <div class="screen"><div class="view">
        <div class="tabs" role="tablist" aria-label="{L['show']}">{''.join(f'<button type="button" role="tab" id="tab-{k}" aria-controls="panel-{k}" aria-selected="{"true" if n==0 else "false"}"{"" if n==0 else " tabindex=-1"}>{t}</button>' for n,(k,t) in enumerate(zip(HERO,L['tabs'])))}</div>
        <div class="panel" data-theme="brisa" data-follows role="tabpanel" id="panel-edges" aria-labelledby="tab-edges">
          <div class="player" data-song="0">
            <svg class="gust" viewBox="20 110 880 880" aria-hidden="true"><path pathLength="1" stroke="var(--one)" stroke-width="86" d="M120 585H660A171 171 0 1 0 499.3 355.5"/><path pathLength="1" stroke="var(--two)" stroke-width="54" d="M120 750H381A82 82 0 1 1 304 860"/></svg>
            <div class="film" aria-hidden="true"><strong></strong><span>0:00</span><i><b></b></i></div>
            <div class="dim"></div>
            <div class="hud" aria-hidden="true"><div><span></span><b></b></div><svg viewBox="0 0 230 48"><path d="M10 40H220" fill="none" stroke="var(--chip)" stroke-width="7" stroke-linecap="round"/><path class="level" fill="none" stroke="var(--a)" stroke-width="7" stroke-linecap="round"/></svg></div>
          </div>
          <div class="pad" role="group" aria-label="{L['pad']}" data-songs="{'|'.join(L['songs'])}">
            {sl('h top-e','volume',L['e'][0],60,100,'horizontal')}
            {sl('v left-e','brightness',L['e'][1],100,100,'vertical')}
            {sl('v right-e','song',L['e'][2],1,3,'vertical')}
            {sl('h bottom-e','seek',L['e'][3],0,100,'horizontal')}
            <div class="finger"></div>
          </div>
        </div>
        {panel('scroll',1)}
        {panel('notes',2)}
        {panel('clean',3)}
      </div></div>
      <div class="hints" aria-live="polite">{''.join(f'<p data-for="{k}"{"" if n==0 else " hidden"}>{t}</p>' for n,(k,t) in enumerate(zip(HERO,L['hints'])))}</div>
    </div>
  </div>

  <section class="band">
    <div class="wrap story">
      <div><h2>{L['h2s']}</h2>{''.join(f'<p>{x}</p>' for x in L['story'])}</div>
      <div class="scene" data-theme="brisa" data-follows aria-hidden="true"><svg viewBox="0 0 480 300">{drawn['one'][1]}</svg></div>
    </div>
  </section>

  <section id="edges">
    <div class="wrap">
      <h2>{L['h2a']}</h2>
      <p class="intro">{L['ia']}</p>
      <div class="explorer">
        <div class="stage" data-theme="brisa" data-follows><svg viewBox="0 0 600 440" role="img" aria-label="{L['stage']}"></svg></div>
        <div class="options">
          <h3>{L['slide']}</h3><ul>{opts(L['slides'],'slide')}</ul>
          <h3>{L['tap']}</h3><ul>{opts(L['taps'],'tap')}</ul>
        </div>
      </div>
      <div class="facts">{facts(L['facts'])}
      </div>
      <div class="mouse flip">
        <div class="scene" data-theme="brisa" data-follows aria-hidden="true"><svg viewBox="0 0 480 300">{drawn['scroll'][1].replace('by-','own-')}</svg></div>
        <div><h3>{L['h3s']}</h3>{''.join(f'<p>{x}</p>' for x in L['is'])}</div>
      </div>
      <div class="mouse">
        <div class="scene" data-theme="brisa" data-follows aria-hidden="true"><svg viewBox="0 0 480 300">{mouse()}</svg></div>
        <div><h3>{L['h3m']}</h3><p>{L['im']}</p><ul>{li(L['ways'])}</ul></div>
      </div>
    </div>
  </section>

  <section class="windy">
    <svg class="breeze" viewBox="1110 40 330 330" preserveAspectRatio="xMaxYMid meet" aria-hidden="true"><path pathLength="1" d="M-900 214H1180A74 74 0 1 0 1110 115" stroke="var(--accent)" stroke-width="44"/><path pathLength="1" d="M-900 284H930A32 32 0 1 1 900 326" stroke="var(--review)" stroke-width="25"/></svg>
    <div class="wrap">
      <h2>{L['h2b']}</h2>
      <p class="intro">{L['ib']}</p>
      <dl class="rest">{dl(L['rest'])}
      </dl>
      <dl class="more">{more}
      </dl>
      <h2 class="also">{L['h2o']}</h2>
      <p class="intro">{L['io']}</p>
      <p class="notice">{L['care']}</p>
      <dl class="rest">{dl(L['tidy'])}
      </dl>
    </div>
  </section>

  <section class="band" id="usage">
    <div class="wrap">
      <div class="split">
        <div><h2>{L['h2c']}</h2>{''.join(f'<p>{x}</p>' for x in L['light'])}</div>
        <div><h3>{L['h3c']}</h3><ul class="cost">{cost}</ul><p class="fine">{L['scale']}</p></div>
      </div>
    </div>
  </section>

  <section id="themes">
    <div class="wrap">
      <h2>{L['h2t']}</h2>
      <p class="intro">{L['it']}</p>
      <div class="themes" role="group" aria-label="{L['h2t']}">{''.join(f'<button type="button" data-theme="{i}" data-pick="{i}" aria-pressed="{"true" if i=="brisa" else "false"}"><span>{gust}</span>{t}</button>' for i,t in zip(THEMES,L['themes']))}</div>
      <div class="shots">{shot('home',2000,1440,L['alt1'])}{shot('menu',680,1048,L['alt2'])}</div>
    </div>
  </section>

  <section id="growth">
    <div class="wrap">
      <h2>{L['h2g']}</h2>
      <ol class="growth">{story}</ol>
    </div>
  </section>

  <section class="band" id="install">
    <div class="wrap split">
      <div><h2>{L['h2e']}</h2><ol>{li(L['steps'])}</ol><p class="notice">{L['warn']}</p><a class="button" href="{D}">{L['get']}</a></div>
      <div><h2>{L['h2f']}</h2>{''.join(f'<p>{x}</p>' for x in L['lic'])}{hub}</div>
    </div>
  </section>

  <section>
    <div class="wrap">
      <h2>{L['h2d']}</h2>
      <div class="facts">{''.join(f'<p>{x}</p>' for x in L['priv'])}</div>
    </div>
  </section>

  <section class="band" id="support">
    <div class="wrap">
      <h2>{L['h2q']}</h2>
      <p class="intro">{L['iq']}</p>
      <div class="actions"><a class="button" href="mailto:{MAIL}?subject=Brisa">{L['write']}</a><a href="mailto:{MAIL}?subject=Brisa">{MAIL}</a></div>
    </div>
  </section>
</main>
<footer class="wrap"><a href="{R}">{L['code']}</a><a href="{R}/blob/main/CHANGELOG.md">{L['changes']}</a><a href="{R}/issues">{L['issues']}</a><a href="https://github.com/sergionvte/tools">{L['tools']}</a></footer>
</body>
</html>
'''
MAIL='brisa.support@icloud.com'
HERO=['edges','scroll','notes','clean']
THEMES=['brisa','oceano','lavanda','atardecer','bosque','grafito']
IDS=dict(slide='volume brightness keys seek track tabs windows desktop scroll undo cursor clips timer'.split(),tap='pause next previous mute last mission lock notes'.split())
B=R+'/blob/main/'
# Segundos de un núcleo por uso, los del último registro de rendimiento.
C=dict(organize=.03,windows=.07,panel=.1,note=.12,window=.5)
es=dict(ids=IDS,stage='Trackpad con el gesto elegido y lo que hace',h2t='Del color que prefieras',it='Brisa tiene seis temas, en claro y en oscuro. Elige uno y esta página cambia con él.',themes=['Brisa','Océano','Lavanda','Atardecer','Bosque','Grafito'],lang='es',p='../',title='Brisa: lo que le faltaba a tu Mac, en un solo lugar',desc='Atajos en los bordes del trackpad, notas, portapapeles y más utilidades en una sola app para Mac, pensada para consumir muy pocos recursos. También limpia y ordena.',card='Brisa: lo que le faltaba a tu Mac. Utilidades, limpieza y orden, consumiendo muy pocos recursos.',
 home='inicio.png',bar='barra.png',skip='Ir al contenido',code='Ver el código',other=('English','../','en'),
 h1='Lo que le faltaba a tu Mac, en un solo lugar',lead='El scroll como te gusta, atajos en los bordes del trackpad y tus notas siempre a la mano. Enciende solo lo que uses: está pensada para consumir muy pocos recursos. Y cuando haga falta, también limpia y ordena.',
 get='Descargar Brisa',hub='Ver en GitHub',how='Cómo se instala',fine='Gratis para uso personal. No se conecta a internet, salvo cuando tú decides actualizarla. Necesita macOS 26 o posterior.',show='Qué hace Brisa',tabs=['Bordes','Scroll','Notas','Limpiar'],songs=['Brisa','Lavanda','Atardecer'],hints=['Pruébalo: desliza por un borde de este trackpad.','El mouse en un sentido y el trackpad en el otro. Por fin.','Acerca el puntero al borde y tus notas aparecen.','Recupera espacio y ve antes qué se va a borrar.'],
 pad='Trackpad de demostración',e=['Volumen','Brillo','Canción','Adelantar'],
 h2s='Antes era una app para cada cosa',story=['Hice Brisa porque tenía una app para el scroll, otra para el clic central y otra para que la Mac no se durmiera. Ahora todo eso está en el mismo lugar, junto con lo que antes limpiaba y ordenaba a base de scripts.','Cada utilidad se enciende, se apaga y se ajusta por su cuenta. La que apagues no gasta nada.'],
 h2a='Tú eliges qué hace cada borde',ia='Desliza un dedo por un borde o toca dos veces una esquina. Elige una acción para verla o pruébala en el dibujo.',
 slide='Al deslizar por un borde',slides=['Volumen','Brillo','Luz del teclado','Adelantar o retroceder','Cambiar de canción','Cambiar de pestaña','Cambiar de ventana','Cambiar de escritorio','Recorrer la página','Deshacer y rehacer','Mover el cursor del texto','Pegar algo copiado','Poner un temporizador'],
 tap='Con dos toques en una esquina',taps=['Pausar o reanudar','Canción siguiente','Canción anterior','Silenciar','Ventana anterior','Mission Control','Bloquear la pantalla','Ver las notas'],
 facts=[('Distinto en cada app','El borde de abajo puede cambiar de pestaña en Safari y adelantar el video en la app TV. Las demás siguen como siempre.'),
  ('No salta sin querer','Solo cuenta un dedo apoyado en los últimos 4 milímetros. Si acabas de escribir o hay otro dedo en el trackpad, no hace nada.'),
  ('Se nota en el dedo','Cada paso da una vibración corta en los trackpads Force Touch. Si no te gusta, se apaga.')],
 h3s='Mouse y trackpad, cada uno a su manera',**{'is':['¿Te gusta cómo se mueve el trackpad, pero la rueda del mouse te va al revés? macOS usa el mismo ajuste para los dos. Con Brisa eliges el sentido de cada uno.','El Magic Mouse va con el trackpad.']},
 h3m='Los gestos del trackpad, también con mouse',im='Mantén presionados los dos botones y mueve el mouse: es como deslizar tres dedos por un trackpad.',ways=['<b>A los lados</b>, cambias de escritorio.','<b>Hacia arriba</b>, abres Mission Control.','<b>Hacia abajo</b>, ves todas las ventanas de la app.'],
 h2b='Y esto, para cuando te haga falta',ib='Con los bordes, el scroll y los gestos de arriba, son once utilidades. Todas se manejan desde la ventana o la barra de menús.',
 alt1='Pantalla de inicio de Brisa, con lo que se puede liberar y lo que va a pasar',alt2='Panel de Brisa en la barra de menús, con las carpetas y las utilidades',
 rest=[('notes','Notas en el borde','Anota algo sin salir de lo que estás haciendo. Con casillas, listas y títulos y, si quieres, también en tu iPhone.'),
  ('pocket','Bolsillo','Deja archivos en el borde mientras cambias de carpeta o de app, y sácalos donde los necesites.'),
  ('clips','Historial del portapapeles','¿Copiaste otra cosa encima? Las 30 últimas siguen ahí, a un clic. No salen de tu Mac y se borran al salir de Brisa.'),
  ('windows','Cambiar de ventana','Ve cada ventana antes de saltar a ella, como con Alt + Tab, y con el atajo que elijas.'),
  ('menu','Un menú a tu gusto','Pon en la barra de menús las utilidades que más enciendes y apagas, hasta ocho, en el orden que quieras.'),
  ('lock','Bloquear el teclado','Límpialo sin escribir nada por accidente. El mouse y el trackpad siguen funcionando.')],
 more=[('middle','Clic central','Con tres dedos en el trackpad o con los dos botones del mouse. Abre enlaces en otra pestaña y cierra pestañas.'),
  ('bar','Esconder íconos de la barra','Guarda los que nunca miras y sácalos con un clic en la flecha.'),
  ('awake','Mantener despierta','Tu Mac no se duerme durante el tiempo que elijas. Mientras tanto gasta más batería, así que apágala al terminar.')],
 care='<strong>Limpia con precaución.</strong> Las cachés, los registros y los simuladores se borran para siempre. Lo que va a la papelera se puede recuperar hasta que la vacíes. Brisa te dice cuál es cuál antes de que marques nada.',h2o='También limpia y ordena',io='Siempre ves lo que va a pasar antes de que pase.',
 tidy=[('clean','Limpiar','Quita cachés, registros y restos de apps que ya no tienes. Antes ves qué se va y cuánto espacio ganas.'),
  ('organize','Organizar','Pon en orden Descargas, Escritorio o Documentos, con cada tipo de archivo en su carpeta. Si no te convence, lo deshaces.')],
 h2c='Hecha para gastar poco',light=['Las utilidades apagadas no gastan nada. Las encendidas esperan, casi sin trabajo para el procesador, hasta que las usas.','Brisa ocupa unos 19 MB al arrancar con la Mac, y entre 45 y 66 MB con la ventana cerrada después de usarla. Con la ventana cerrada no escribe nada en el disco.',f'Medido en una MacBook con M2. <a href="{B}README.es.md#consumo">Ver todas las mediciones</a>.'],
 h3c='Lo que trabaja el procesador cada vez',scale='La línea entera es un segundo de un núcleo.',
 cost=[('Preparar 1,000 archivos para ordenarlos',C['organize']),('Cambiar de ventana',C['windows']),('Abrir el panel de la barra de menús',C['panel']),('Abrir y cerrar una nota',C['note']),('Abrir la ventana y analizar la Mac',C['window'])],
 h2g='Así fue creciendo',
 growth=[('2026-12-22','22 de diciembre de 2026','Una Mac más ligera','Limpiar a fondo, liberar memoria y cerrar lo que no se usa, viendo siempre qué se iba a borrar.'),
  ('2026-12-23','23 de diciembre','Las cosas pequeñas','El clic central con los dos botones, como en Linux Mint, el scroll al gusto y la Mac despierta.'),
  ('2026-12-26','26 de diciembre','Los bordes del trackpad','El volumen y el brillo con un dedo, justo en el borde para que no salten mientras trabajas.'),
  ('2026-12-28','28 de diciembre','Todo a la mano','Las ventanas en miniatura, como Alt + Tab en Windows, y las notas en el borde de la pantalla.'),
  ('2027-01-01','1 de enero de 2027','Un gesto y listo','Pegar algo copiado o poner un temporizador sin levantar la mano del trackpad.')],
 h2d='Funciona sin internet',priv=['Brisa solo se conecta cuando tú haces clic para buscar una versión nueva o instalarla. El resto del tiempo no se conecta a nada, y nunca lo hace por su cuenta.','Todo se queda en tu Mac: no hay cuentas, anuncios ni estadísticas de uso. Si eliges tener las notas en el iPhone, las sincroniza la app Notas de Apple.','Algunas utilidades, como los bordes o el scroll, necesitan el permiso de Accesibilidad. Brisa recibe toques, clics y desplazamientos, no lo que escribes.'],
 h2e='Instalar Brisa',steps=['Descarga <code>Brisa.dmg</code> y ábrelo.','Arrastra Brisa a la carpeta Aplicaciones que sale al lado.','Ábrela, entra en Utilidades y enciende lo que quieras. Si hace falta un permiso, macOS te lo pedirá.'],
 warn='Apple todavía no ha verificado Brisa, así que macOS puede bloquearla la primera vez. Para abrirla, ve a Configuración del Sistema → Privacidad y seguridad y busca abajo el botón para abrirla de todos modos. Hazlo solo si la descargaste de esta página.',
 h2f='Código disponible',lic=['Puedes leer el código, modificarlo y compartir gratis tu versión, siempre para fines no comerciales.',f'¿La quieres usar en una empresa? <a href="{R}/issues">Pide permiso</a>. Los detalles están en la <a href="{B}LICENSE.md">licencia</a>, en inglés.'],
 help='Soporte',h2q='¿Necesitas ayuda?',iq='Escribe si algo no funciona, si tienes una duda o si se te ocurre una idea. Si puedes, di qué versión de Brisa y de macOS tienes.',write='Escribir a soporte',changes='Novedades',issues='Reportar un problema',tools='Más herramientas')
en=dict(ids=IDS,stage='Trackpad showing the chosen gesture and what it does',h2t='In the color you like',it='Brisa has six themes, in light and dark. Choose one and this page changes with it.',themes=['Brisa','Ocean','Lavender','Sunset','Forest','Graphite'],lang='en',p='',title='Brisa: the little things your Mac was missing',desc='Trackpad shortcuts, notes, clipboard history and more utilities in one Mac app, designed to use very few resources. It cleans up and sorts your files, too.',card='Brisa: what your Mac was missing. Utilities, cleanup and tidy folders, designed to use very few resources.',
 home='home.png',bar='menubar.png',skip='Skip to content',code='View the code',other=('Español','es/','es'),
 h1='The little things your Mac was missing',lead='Scrolling that feels right on both mouse and trackpad, shortcuts along the edges and notes within reach, all in one app designed to use very few resources. Turn on what you like and skip the rest. It tidies up your Mac, too.',
 get='Download Brisa',hub='View on GitHub',how='How to install it',fine='Free for personal use. It doesn’t connect to the internet, except when you choose to update it. Requires macOS 26 or later.',show='What Brisa does',tabs=['Edges','Scroll','Notes','Clean'],songs=['Brisa','Lavender','Sunset'],hints=['Go on, slide along an edge of this trackpad.','Mouse one way, trackpad the other. At last.','Nudge the edge of the screen and there are your notes.','Get space back, and see what goes before it’s deleted.'],
 pad='Demo trackpad',e=['Volume','Brightness','Song','Skip'],
 h2s='One app instead of a handful',story=['I had one app to fix scrolling, another for middle click and another to keep my Mac awake, plus a few scripts to clean up and sort files. So I made Brisa and put it all in one place.','Every tool has its own switch and its own settings. Leave one off and it uses nothing at all.'],
 h2a='You choose what each edge does',ia='Slide a finger along an edge or tap a corner twice. Click an action to see it, or try it on the drawing.',
 slide='Sliding along an edge',slides=['Volume','Brightness','Keyboard light','Skip forward or back','Change song','Switch tabs','Switch windows','Switch desktops','Scroll the page','Undo and redo','Move the text cursor','Paste something you copied','Set a timer'],
 tap='Tapping a corner twice',taps=['Pause or resume','Next song','Previous song','Mute','Previous window','Mission Control','Lock the screen','Show your notes'],
 facts=[('Different in each app','The bottom edge can switch tabs in Safari and skip through a video in the TV app. The rest stay as they were.'),
  ('It doesn’t go off by accident','Only one finger resting on the outer 4 millimeters counts. If you’ve just been typing or there’s another finger on the trackpad, nothing happens.'),
  ('You feel it in your finger','Each step gives a short vibration on Force Touch trackpads. If you don’t like it, turn it off.')],
 h3s='Scrolling that makes sense on both',**{'is':['Love how the trackpad scrolls, but the mouse wheel feels upside down? macOS ties the two together. Brisa lets you set each one on its own.','Magic Mouse follows the trackpad.']},
 h3m='Trackpad gestures, with a mouse too',im='Hold down both buttons and move the mouse: it’s like sliding three fingers on a trackpad.',ways=['<b>Sideways</b> switches desktops.','<b>Up</b> opens Mission Control.','<b>Down</b> shows all the windows of the app.'],
 h2b='There’s more when you need it',ib='Eleven tools in all, counting the edges, scrolling and mouse gestures above. Run them from the window or straight from the menu bar.',
 alt1='Brisa’s home screen, with what can be freed up and what will happen',alt2='Brisa’s menu bar panel, with the folders and the utilities',
 rest=[('notes','Edge notes','Jot something down without leaving what you’re doing. Checkboxes, lists and headings included, and on your iPhone too if you like.'),
  ('pocket','Pocket','Park files at the edge of the screen while you switch folders or apps, then drop them where they belong.'),
  ('clips','Clipboard history','Copied over something you needed? Your last 30 copies are one click away. They stay on your Mac and are gone when you quit Brisa.'),
  ('windows','Switch windows','See every window before you jump to it, like Alt + Tab, with any shortcut you choose.'),
  ('menu','A menu of your own','Keep the tools you reach for most in the menu bar, up to eight, in any order.'),
  ('lock','Lock the keyboard','Wipe it down without typing gibberish. The mouse and trackpad keep working.')],
 more=[('middle','Middle click','Tap with three fingers or press both mouse buttons to open links in a new tab and close tabs.'),
  ('bar','Hide menu bar icons','Tuck away the ones you never look at. Click the arrow to bring them back.'),
  ('awake','Keep awake','Your Mac stays up for as long as you say. That uses more battery, so switch it off when you’re done.')],
 care='<strong>Clean with caution.</strong> Caches, logs and simulators are deleted forever. What goes to the Trash can be recovered until you empty it. Brisa tells you which is which before you select anything.',h2o='It cleans and tidies, too',io='You always see what’s going to happen before it does.',
 tidy=[('clean','Clean','Clear out caches, logs and leftovers from apps you no longer have. You see what goes, and how much space you get, first.'),
  ('organize','Organize','Sort Downloads, Desktop or Documents into folders by type. Not what you wanted? Undo it.')],
 h2c='Easy on your Mac',light=['Tools you turn off use nothing. The ones you turn on sit quietly, with next to no work for the processor, until you need them.','Brisa takes about 19 MB when it starts with your Mac, and between 45 and 66 MB with the window closed after you’ve used it. With the window closed it writes nothing to disk.',f'Measured on a MacBook with M2. <a href="{B}README.md#resource-usage">See all the measurements</a>.'],
 h3c='How long the processor works each time',scale='The full line is one second of one core.',
 cost=[('Prepare 1,000 files to organize them',C['organize']),('Switch windows',C['windows']),('Open the menu bar panel',C['panel']),('Open and close a note',C['note']),('Open the window and scan the Mac',C['window'])],
 h2g='How it grew',
 growth=[('2026-12-22','December 22, 2026','A lighter Mac','Cleaning thoroughly, freeing up memory and closing what isn’t in use, always seeing what would be deleted.'),
  ('2026-12-23','December 23','The small things','Middle click with both buttons, as in Linux Mint, scrolling your way and a Mac that stays awake.'),
  ('2026-12-26','December 26','The edges of the trackpad','Volume and brightness with one finger, right at the edge so they don’t go off while you work.'),
  ('2026-12-28','December 28','Everything within reach','Previews of your windows, like Alt + Tab on Windows, and notes at the edge of the screen.'),
  ('2027-01-01','January 1, 2027','One gesture and done','Pasting something you copied or setting a timer without lifting your hand from the trackpad.')],
 h2d='It works without the internet',priv=['Brisa only connects when you click to look for a new version or install it. The rest of the time it doesn’t connect to anything, and it never does so on its own.','Everything stays on your Mac: there are no accounts, ads or analytics. If you choose to have your notes on your iPhone, Apple’s Notes app syncs them.','Some tools, such as edges and scrolling, need the Accessibility permission. Brisa receives touches, clicks and scrolling, not what you type.'],
 h2e='Install Brisa',steps=['Download <code>Brisa.dmg</code> and open it.','Drag Brisa to the Applications folder next to it.','Open it, go to Utilities and turn on whatever you like. If a tool needs a permission, macOS will ask.'],
 warn='Apple hasn’t verified Brisa yet, so macOS may block it the first time. To open it, go to System Settings → Privacy &amp; Security and click “Open Anyway”. Only do this if you downloaded it from this page.',
 h2f='Source available',lic=['You can read the code, modify it and share your version for free, always for noncommercial purposes.',f'Want to use it at a company? <a href="{R}/issues">Ask for permission</a>. The details are in the <a href="{B}LICENSE.md">license</a>.'],
 help='Support',h2q='Need a hand?',iq='Write if something isn’t working, if you have a question or if you have an idea. If you can, say which versions of Brisa and macOS you have.',write='Email support',changes='What’s new',issues='Report a problem',tools='More tools')
docs=Path(__file__).parent.parent/'docs'
(docs/'index.html').write_text(page(en)); (docs/'es/index.html').write_text(page(es))
