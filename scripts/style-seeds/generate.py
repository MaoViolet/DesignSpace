#!/usr/bin/env python3
"""Regenerate the 48 locally authored style cards. No network or installed app required."""
import json
import re
import sys
from html import escape
from pathlib import Path

sys.dont_write_bytecode = True
from artwork import drawing

HERE = Path(__file__).resolve().parent
SEED = HERE.parents[1] / 'Sources/DesignLibrary/Seed/styles'
UPSTREAM = 'https://github.com/VoltAgent/awesome-design-md/tree/fcc70284932276d085f01ef9f83edde90b1258cb/design-md/'
REPO = 'https://github.com/MaoViolet/DesignSpace/tree/main/scripts/style-seeds'
PROJECTS = {
    'ant-design-web': 'ant-design/ant-design',
    'arco-design-web': 'arco-design/arco-design',
    'tdesign-web': 'Tencent/tdesign',
    'tdesign-mobile-app': 'Tencent/tdesign-mobile-vue',
    'tdesign-miniapp': 'Tencent/tdesign-miniprogram',
    'semi-dark-app': 'DouyinFE/semi-design',
    'vant-mobile-app': 'youzan/vant',
    'nutui-commerce-miniapp': 'jd-opensource/nutui',
    'weui-miniapp': 'Tencent/weui',
}

# Headline metrics for the dashboard samples. Counts and transactions are fictional.
METRICS = {
    'ant-design-web': [('待分配','12'),('处理中','38'),('今日完成','16')],
    'arco-design-web': [('独立访客','24,103'),('渠道数','8'),('转化率','5.6%')],
    'tdesign-web': [('待指派','8'),('待复核','13'),('本周关闭','49')],
    'linear-dark-web': [('In progress','14'),('Review','6'),('Done','32')],
    'stripe-fintech-web': [('已结算','¥ 72,320'),('待结算','¥ 10,130'),('退款','¥ 640')],
    'supabase-dark-web': [('Tables','18'),('Queries / min','346'),('P95 latency','27 ms')],
    'vercel-mono-web': [('Ready','24'),('Building','2'),('Failed','1')],
}
STRUCTURE = {
    'table': '顶栏、页面标题、关键指标、状态明细依次排列。指标数字使用等宽数字，密集列表以行分隔线组织。',
    'ledger': '本期金额是最大字号，趋势图和结算状态列次之。交易记录中的金额右对齐，保留收支符号。',
    'hero': '桌面首屏并列展示主标题和单件视觉作品，下一段横排三个主题入口。标题与插图之间保留连续空白。',
    'poster': '宽幅封面将任务名称、场景图和关键规格连在一起。短标题采用紧凑行高，次级数据使用固定基线。',
    'journal': '刊名、栏目、主题标题、条目目录按阅读次序排列。标题用系统衬线字体，目录行用编号或栏目分隔。',
    'stays': '先显示目的地或门店和房源图，再给出价格、房型和评价或规格。图与文字共用同一边界。',
    'gallery': '作品占据大部分浏览面积，标题、编号或栏目贴近对应图片。按照作品比例排布图块，保留完整点击区域。',
    'stack': '当前空间置于顶栏，下方按固定与最近浏览分组，卡片层叠不能遮住当前条目的标题。',
    'voice': '当前会话状态与波形居中，时长和最近几轮记录紧随其后。说话人和语句使用不同的文字层级。',
    'steps': '单元名称、连续学习时间、关卡路线和各关状态分层显示。当前可学习关卡需要清晰的文字提示。',
    'stats': '今日运动环与总时长组成摘要，详细负荷数据逐行展示。训练中的数字和单位保持在一起。',
    'player': '作品视觉、当前播放位置和队列依次排列。时长使用等宽数字，暂停与继续沿用同一操作位。',
    'list': '页面任务在上，当前分组和连续列表在下。每行只突出一个对象名，右侧为状态、时间或动作。',
    'answer': '问题、短答案、阅读来源顺序排列。来源列表使用可辨认的标题与资料类型，长答案维持易读行长。',
    'balance': '账户名与余额同组，卡面辅助辨认账户。交易名称左对齐，金额右对齐，保留正负号及精度。',
    'route': '当前行程置顶，路线图与起终点摘要紧邻。用易读图例与文字保留关键距离、预计时间或费用。',
    'booking': '门店、服务名和可预约时段按办理顺序排列。不可选时段标出原因，确认前保留选择结果。',
    'shop': '当前门店与取货方式常驻上方，商品视觉和价格紧邻。菜单卡保持商品名、单价和选项的阅读顺序。',
    'dashboard': '先按房间展示环境摘要，再分设备展示运行模式。当前设备状态使用可朗读文字。',
}
CSS = (HERE/'preview.css').read_text()

def rows_markup(pairs):
    out = []
    for label, value in pairs:
        out.append(f'<li><b>{escape(label)}</b><span>{escape(value)}</span></li>')
    return '<ul class="rows">'+''.join(out)+'</ul>'

def facts_markup(pairs):
    return '<div class="facts">'+''.join(f'<div><b>{escape(v)}</b><span>{escape(k)}</span></div>' for k,v in pairs)+'</div>'

def page(slug, platform, kind, motif, colors, brand, title, context, callout, pairs):
    a_brand,a_title,a_context,a_callout=map(escape,(brand,title,context,callout))
    art = '<div class="art">'+drawing(motif)+'</div>'
    lang = 'zh-CN' if re.search(r'[\u4e00-\u9fff]',brand+title+context) else 'en'
    head = f'<header><b>{a_brand}</b>'+('<i aria-hidden="true"></i>' if platform=='miniapp' else f'<small>{a_context}</small>')+'</header>'
    eyebrow = f'<p class="eyebrow">{a_context}</p>'
    anchor = f'<a class="index-link" href="#collection">{a_callout}</a>'
    commonrows = rows_markup(pairs)
    if platform=='web':
        cls = kind
        if kind in ('table','ledger'):
            cls+=' workspace'
            total = f'<p class="total">{a_callout}</p>' if kind=='ledger' else ''
            if slug=='ant-design-web':
                headings = '<tr><th scope="col">编号</th><th scope="col">事项</th><th scope="col">负责人</th><th scope="col">状态</th></tr>'
                records = ''.join(f'<tr><td>WO-{k}</td><th scope="row">{escape(label)}</th><td>{owner}</td><td>{escape(state)}</td></tr>'
                                  for (label,state),(k,owner) in zip(pairs,((1042,'尚未分配'),(1041,'林舟'),(1038,'岑青'))))
                detail = f'<table>{headings}{records}</table>'
            else:
                detail = commonrows
            body = (f'<div class="split"><div><h1>{a_title}</h1>{total}</div>{art}</div>'
                    +facts_markup(METRICS[slug])+f'<h2>{a_callout if kind=="table" else "近期交易"}</h2>'+detail)
        else:
            hero = f'<div class="split"><div><h1>{a_title}</h1>{anchor}</div>{art}</div>'
            section = commonrows if kind=='journal' else facts_markup([(value,label) for label,value in pairs])
            body = hero+f'<section id="collection">{section}</section>'
    else:
        cls = ('mini' if platform=='miniapp' else 'mobile')+' '+kind
        # Native-width layouts; no simulated OS chrome or external images.
        head = f'<header><b>{a_brand}</b>'+('<i aria-hidden="true"></i>' if platform=='miniapp' else '')+'</header>'
        heading=f'<div class="heading">{eyebrow}<h1>{a_title}</h1></div>'
        if kind in ('balance','stats','dashboard','shop'):
            desc={'balance':'可用余额','stats':'总时长','dashboard':'室内温度','shop':'当季推荐 · '+escape(pairs[0][0])}[kind]
            body=heading+f'<div class="split"><div><p class="label">{desc}</p><p class="total">{a_callout}</p></div>{art}</div>'+commonrows
        elif kind in ('player','voice'):
            icon = 'Ⅱ' if kind=='player' else '●'
            body=heading+art+f'<div class="control"><span class="playmark">{icon}</span><span class="track"></span><span>{a_callout}</span></div>'+commonrows
        elif kind in ('stays','route'):
            body=heading+art+f'<h2>{a_callout}</h2>'+commonrows
        elif kind=='gallery' and motif=='tiles':
            pins=''.join(f'<div class="pin">{drawing(icon)}<b>{escape(k)}</b><span>{escape(v)}</span></div>' for (k,v),icon in zip(pairs,('sun','hills','lens')))
            body=heading+f'<h2>{a_callout}</h2><div class="pincards">{pins}</div>'
        elif kind in ('gallery','journal','steps'):
            body=heading+art+f'<h2>{a_callout}</h2>'+commonrows
        elif kind=='answer':
            body=heading+'<div class="feature"><b>简要回答</b><p>月球和太阳的引力使不同位置的海水受到不同程度的拉动。海岸形状和水深也会影响当地的潮差。</p></div>'+f'<h2>{a_callout}</h2>'+commonrows
        elif kind in ('list','stack','booking'):
            if slug=='vant-mobile-app':
                orders = ''.join(f'<li><div><span class="label">订单 {code}</span><b>{escape(item)}</b></div><div><strong>{escape(state)}</strong><span>{fee}</span></div></li>'
                                 for (item,state),(code,fee) in zip(pairs,(('A317','¥ 36.00'),('A304','¥ 58.00'),('A286','¥ 22.00'))))
                body = heading+'<div class="tabs"><b>全部订单</b><span>待发货</span><span>配送中</span></div>'+f'<ul class="rows orders">{orders}</ul>'
            elif slug=='weui-miniapp':
                icons = ('<path d="m5 18 7-7m1-3 4-4 3 3-4 4-3 1-2-2Z"/>',
                         '<circle cx="10" cy="10" r="6"/><path d="m15 15 5 5"/>',
                         '<path d="M6 3h10l3 3v15H6Zm3 6h7m-7 4h7m-7 4h5"/>')
                quick = ''.join(f'<div><b><svg aria-hidden="true" viewBox="0 0 24 24" width="21" height="21" fill="none" stroke="currentColor" stroke-width="1.7">{path}</svg></b><span>{escape(label)}</span></div>'
                                for path,(label,_) in zip(icons,pairs))
                body = heading+f'<div class="quick">{quick}</div><h2>最近办理</h2><div class="feature"><b>公共楼道照明报修</b><p class="label">工单 WX-1203 · 已受理</p></div>'
            elif slug=='tdesign-mobile-app':
                body = heading+'<div class="feature"><span class="label">我的工作台</span><b>今日需处理 3 项审批</b></div>'+commonrows
            elif kind=='stack':
                body=heading+f'<div class="feature"><b>调研工作区</b><div class="label">{a_callout}</div></div>'+commonrows
            else:
                body=heading+f'<h2>{a_callout}</h2>'+commonrows
        else: raise ValueError(kind)
    bg,fg,accent,surface,secondary=colors
    vars=f'--bg:{bg};--fg:{fg};--a:{accent};--surface:{surface};--b:{secondary};--line:color-mix(in srgb,var(--fg) 18%,var(--surface));--soft:color-mix(in srgb,var(--fg) 76%,var(--surface));--tint:color-mix(in srgb,var(--a) 18%,var(--surface))'
    return f'<!doctype html>\n<html lang="{lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>{a_title} · {a_brand}</title><style>:root{{{vars}}}\n{CSS}</style></head>\n<body><main class="{cls}">{head}{body}</main></body></html>\n'

def main():
    check=sys.argv[1:]==['--check']
    if sys.argv[1:] and not check: raise SystemExit('usage: generate.py [--check]')
    ids=set()
    for line in (HERE/'cards.tsv').read_text().splitlines():
        if line.startswith('#') or not line:continue
        slug,name,ref,kind,motif,palette,brand,title,context,callout,examples,summary,rule=line.split('|')
        assert slug not in ids and re.fullmatch(r'[a-z0-9-]+',slug)
        ids.add(slug)
        platform=slug.rsplit('-',1)[1]
        platform_name={'web':'网页','app':'App','miniapp':'小程序'}[platform]
        colors=['#'+v for v in palette.split()]
        assert len(colors)==5 and all(re.fullmatch(r'#[0-9A-F]{6}',v) for v in colors)
        pairs=[tuple(item.split('=')) for item in examples.split(';')]
        assert len(pairs)==3 and all(len(pair)==2 for pair in pairs)
        # Lists, booking screens and answers are intentionally typographic.
        html=page(slug,platform,kind,motif,colors,brand,title,context,callout,pairs)
        source=REPO
        origin='配色、排版、示例数据和矢量预览均由 DesignSpec 编写。'
        if ref!='-':
            source=UPSTREAM+ref
            origin='视觉参考来自 VoltAgent 对该品牌的开源设计分析（MIT，固定版本）。本卡的中文规范、应用场景、预览和示例数据由 DesignSpec 独立编写。'
        elif slug in PROJECTS:
            source='https://github.com/'+PROJECTS[slug]
            origin='链接指向命名对应的公开组件项目。中文规范、示例数据、布局和预览均由 DesignSpec 编写。卡片不含该项目的组件代码、Logo 或演示素材。'
        meta=dict(name=name,slug=slug,platform=platform,palette=colors,license='DesignSpec 项目原创，自用示例',sourceURL=source,subtitle=summary,isBuiltIn=True)
        front='---\n'+'\n'.join(f'{k}: {json.dumps(v,ensure_ascii=False)}' for k,v in dict(name=name,slug=slug,platform=platform,palette=colors).items())+'\n---'
        metrics='桌面主体宽度上限 1160 px，外边距 22–60 px。' if platform=='web' else '单列主体宽度上限 430 px，左右边距 20 px，每个可触控列表行至少 44 px 高。'
        titlefont='Georgia、宋体或系统衬线字' if kind in ('gallery','journal') else '系统无衬线字体'
        doc=f'''{front}

# {name}

{summary}

## 适用场景

{platform_name}中的「{title}」。预览以{brand}的「{context}」为例。{rule}

## 排版与布局

{STRUCTURE[kind]}{metrics}主题标题使用{titlefont}。正文 14–16 px，说明 12–13 px。

## 配色角色

| 用途 | 颜色 |
| --- | --- |
| 页面背景 | `{colors[0]}` |
| 标题与正文 | `{colors[1]}` |
| 重点操作或图表 | `{colors[2]}` |
| 内容表面 | `{colors[3]}` |
| 辅助插图与图表 | `{colors[4]}` |

## 取用这张卡

核对当前页面需要展示的对象、状态与动作。预览中的{pairs[0][0]}、{pairs[1][0]}和{pairs[2][0]}是示例数据。替换为项目真实字段时，保留原项目的业务含义、操作权限和状态变化。

## 来源

{origin}详见 [来源记录](source/README.md)。同目录 [preview.html](preview.html) 可离线打开。
'''
        provenance=f'''# {name}

{origin}

[参考来源]({source}) · [预览与生成器来源]({REPO})

{brand}的示例页面只演示这张卡在{platform_name}上的应用。页面内的文字、数值和绘图为自用示例。品牌及产品名称用于识别参考对象。
'''
        files={'meta.json':json.dumps(meta,ensure_ascii=False,indent=2)+'\n','DESIGN.md':doc,'preview.html':html,'source/README.md':provenance}
        for filename,text in files.items():
            dest=SEED/slug/filename
            if check:
                if not dest.is_file() or dest.read_text()!=text: raise SystemExit(f'out of date: {dest}')
            else:
                dest.parent.mkdir(parents=True,exist_ok=True)
                dest.write_text(text)
    assert len(ids)==48
    order = json.loads((SEED.parent/'style-order.json').read_text())
    assert len(order)==50 and set(order)==ids|{'figma','resend'}, 'Style order does not match the cards'
    platforms = [json.loads((SEED/slug/'meta.json').read_text())['platform'] for slug in order]
    assert platforms==['web']*24+['app']*18+['miniapp']*8, 'Style order must preserve platform sections'
    print(f'{"Verified" if check else "Generated"} {len(ids)} style cards.')

if __name__=='__main__':main()
