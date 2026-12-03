"""Source data for the color, type and icon specimens."""
import base64
import json
from html import escape
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = 'https://github.com/MaoViolet/DesignSpace/tree/main/scripts/element-seeds'
ICON_SOURCE = 'https://github.com/iconify/icon-sets/blob/9f6e674514a026841912112f9fe8b17ee3ff4489/json'

# Page, foreground, surface, accent (also used for a non-text color swatch).
PALETTES = {
    'indigo': ('#F2F4FF #192250 #FFFFFF #434FCA', '在浅色工作台标出主操作与当前筛选。'),
    'teal': ('#EAF7F3 #103C37 #FFFFFF #147264', '用偏蓝的绿色区分水域、健康与日程信息。'),
    'nord': ('#2E3440 #ECEFF4 #3B4252 #88C0D0', '在深色监控面板中用霜蓝提示当前读数。'),
    'latte': ('#EFF1F5 #4C4F69 #E6E9EF #8839EF', '用柔和底色分隔编辑区，紫色标记选中项。'),
    'warm-paper': ('#F4EDD9 #382C26 #FFFBF1 #94462E', '用纸张底色承载长段阅读和档案摘录。'),
    'mono': ('#F4F4F4 #171717 #FFFFFF #353535', '用明暗、字重与边线建立黑白目录层级。'),
    'forest': ('#E9EEE2 #233626 #F8FAF4 #426638', '给巡查记录、自然观察和路线卡片标色。'),
    'graphite': ('#202124 #ECEBEA #2E3035 #BFCAF2', '用浅灰正文配合低反光的暗色工具面板。'),
    'rose': ('#FFF0EC #4A2529 #FFFAF8 #A43A53', '在邀请和活动页面使用暖色强调日期。'),
    'espresso': ('#EEE1D0 #3F2A21 #FCF5E9 #894C2D', '以咖啡色强调实物目录中的价格与编号。'),
    'midnight-emerald': ('#102621 #E1F3E8 #18392E #73D9A2', '在夜间任务页用亮绿色标出采集状态。'),
    'ocean-slate': ('#182B39 #E8F1F4 #233E50 #86CFDA', '用低饱和蓝区分海况面板的不同读数。'),
}
FONTS = {
    'system': ('PingFang SC','sans-serif','系统界面的中文标签与说明','https://developer.apple.com/fonts/',None),
    'noto-sans': ('Noto Sans SC','sans-serif','多平台中文清单与操作文案','https://github.com/notofonts/noto-cjk','notosanssc'),
    'serif-title': ('Songti SC','serif','编辑型中文标题与黑体正文','https://developer.apple.com/fonts/',None),
    'inter': ('Inter','sans-serif','中英混排工具页的标题','https://rsms.me/inter/','inter'),
    'geist': ('Geist','sans-serif','开发工具的英文标题与编号','https://vercel.com/font','geist'),
    'satoshi': ('Satoshi','sans-serif','品牌展陈中的几何英文标题','https://www.fontshare.com/fonts/satoshi',None),
    'wenkai': ('LXGW WenKai','serif','访谈摘录与纸感中文标题','https://github.com/lxgw/LxgwWenKai',None),
    'mono-data': ('Menlo','monospace','编号、读数与等宽数据列','https://developer.apple.com/fonts/',None),
    'jakarta': ('Plus Jakarta Sans','sans-serif','面向消费者的产品标题','https://github.com/tokotype/PlusJakartaSans','plusjakartasans'),
    'playfair': ('Playfair Display','serif','杂志目录的英文衬线标题','https://github.com/clauseggers/Playfair-Display','playfairdisplay'),
}
ICONS = {'lucide':'lucide','phosphor':'ph','tabler':'tabler','remix':'ri','heroicons':'heroicons',
         'solar':'solar','radix':'radix-icons','iconoir':'iconoir','mingcute':'mingcute'}


def demos(add):
    for key, (tokens, use) in PALETTES.items():
        colors = tokens.split()
        paper, ink, card, accent = colors
        bars = ''.join(f'<div><i style="background:{value}"></i><small>{role}</small><code>{value}</code></div>'
                       for value, role in zip(colors, ('背景','正文','表面','强调')))
        body = f'<div class="sample"><small>河岸观测站</small><h2>沿线水位</h2><b class="big number">1.42 m</b></div><div class="swatches">{bars}</div>'
        css = f'body{{background:{paper}}}main{{background:{card};color:{ink}}}.sample{{border-left:4px solid {accent};padding-left:12px}}main small{{color:inherit}}'
        css += '.swatches{display:grid;grid-template-columns:repeat(4,1fr);gap:4px}.swatches div{display:grid;gap:2px}.swatches i{height:24px;border-radius:4px;border:1px solid #8886}code{font-size:11px}'
        attribution = {}
        if key in ('nord','latte'):
            url = 'https://github.com/nordtheme/nord' if key == 'nord' else 'https://github.com/catppuccin/palette'
            attribution = dict(source=url,license='原方案色值 · MIT',notice=(HERE/'licenses'/f'{key}.LICENSE').read_text())
        add('palette-'+key,use,'按背景、正文、表面、强调四个角色映射下列色值。状态同时给出文字。\n\n'+tokens,body,css,'',palette=colors,**attribution)

    for key,(family, fallback, use, url, font_id) in FONTS.items():
        text = '山间手记' if key in ('system','serif-title','wenkai','noto-sans') else 'Field Notes'
        if key == 'mono-data':
            text = '0123456789'
        options = dict(source=url)
        css = ''
        js = ''
        families = f'"{family}",'
        if font_id:
            data = (HERE/'fonts'/f'{font_id}.font').read_bytes()
            encoded = base64.b64encode(data).decode()
            mime = {b'wOFF':'font/woff',b'wOF2':'font/woff2',b'OTTO':'font/otf',b'\0\1\0\0':'font/ttf'}[data[:4]]
            css = f'@font-face{{font-family:Specimen;src:url(data:{mime};base64,{encoded})}}'
            families = 'Specimen,' + families
            state = f'{family} · 随附样字'
            guidance = f'样张内嵌 Google Fonts 分发的展示字子集。实际项目请为所需字符配置完整的 {family} 字体。'
            options.update(license='内嵌样字 · SIL OFL 1.1', notice=(HERE/'fonts'/f'{font_id}.LICENSE').read_text())
        else:
            state = f'优先使用本机 {family}'
            guidance = f'不附带字体文件。优先使用本机 {family}，未安装时使用 {fallback} 回退。'
            js = f"""new FontFace('LocalSample','local("{family}")').load().then(()=>{{$('output').textContent='{family} · 本机可用'}}).catch(()=>{{$('output').textContent='未能使用本机 {family}，显示回退字体'}})"""
            options['license'] = '不含字体文件，安装与使用请查阅原厂条款'
        css += f'.specimen{{font:400 clamp(30px,8vw,52px)/1.15 {families}{fallback};letter-spacing:-.035em}}'
        body = f'<small>{escape(use)}</small><h2 class="specimen">{text}</h2><p>河岸步道 · 十二月观测记录</p><output>{escape(state)}</output>'
        add('font-'+key,use+'。',guidance+' 正文沿用项目中文字体，核对数字与标点的对齐。',body,css,js,**options)

    for key, icon_id in ICONS.items():
        data=json.loads((HERE/'icons'/f'{icon_id}.json').read_text())
        author,license=data['author'],data['license']
        cells=[]
        labels = ('搜索','文件夹 · 线','文件夹 · 面') if key=='mingcute' else ('搜索','归档' if key=='radix' else '文件夹','确认')
        for icon, label in zip(data['icons'],labels):
            cells.append(f'<figure><svg aria-hidden="true" viewBox="0 0 {icon["width"]} {icon["height"]}">{icon["body"]}</svg><figcaption>{label}</figcaption></figure>')
        spdx = 'ISC + MIT (Feather)' if key=='lucide' else license['spdx']
        url = f'{ICON_SOURCE}/{icon_id}.json'
        guidance = (f'使用此套的原始 viewBox，让三个图形在同一尺寸下对齐。图标按钮需要独立的可访问名称。\n\n'
                    f'图形作者：{author["name"]} · {author["url"]}\n\n许可：{spdx} · {license["url"]}。'
                    f'本卡从固定版本选取三个 SVG 图形，仅调整显示尺寸和颜色。保留作者署名与随附许可。')
        body='<div class="icons">'+''.join(cells)+'</div><small>'+escape(author['name']+' · '+spdx)+'</small>'
        css='.icons{display:flex;justify-content:space-evenly;align-items:center}figure{display:grid;justify-items:center;gap:8px;margin:8px}svg{width:36px;height:36px}figcaption{font-size:13px}'
        uses = {
            'lucide':'圆端线条适合表单和日常工具栏。',
            'phosphor':'常规字重图标适合与正文并排的导航项。',
            'tabler':'24 单位网格的描边图形适合后台操作列。',
            'remix':'用线形图标为紧凑底栏提供一致的轮廓。',
            'heroicons':'在网页操作区用清晰轮廓搭配文字标签。',
            'solar':'细线与圆角适合留白较多的个人面板。',
            'radix':'精细小图形适合紧凑的编辑器工具条。',
            'iconoir':'用轻盈的几何轮廓组织文件操作。',
            'mingcute':'线面双态用于同一文件夹的默认与选中状态。',
        }
        add('icon-'+key,uses[key],guidance,body,css,'',
            source=url,license=spdx,notice=(HERE/'icons'/f'{icon_id}.LICENSE').read_text())
