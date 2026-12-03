"""Motion demos: each snippet runs in its own offline document."""
def demos(add):
    add("motion-island-expand", "用胶囊的展开和收回显示临时任务状态。", "在任务事件发生时展开，收回后保留简短状态。为读屏提供同一条状态文本。",
        '<div class="island"><b>●</b><span>同步完成</span></div><button>查看同步状态</button>',
        '.island{margin:auto;display:flex;align-items:center;justify-content:center;gap:9px;background:#17221c;color:white;border-radius:32px;width:56px;height:40px;overflow:hidden;transition:width .45s cubic-bezier(.22,1.3,.4,1)}.island span{display:none;white-space:nowrap}.island.open{width:180px}.open span{display:inline}',
        """
        let timer;
        $('button').onclick = () => {
          const el = $('.island');
          el.classList.add('open');
          clearTimeout(timer);
          timer = setTimeout(() => el.classList.remove('open'), 2200)
        }
        """)
    add("motion-number-roll", "逐位滚动展示计数变化，保持数字宽度稳定。", "为余额或数量保留单位，按真实数值更新。辅助技术读取最终数量即可。",
        '<small>本周已归档</small><div class="counter big number" aria-label="128 件">128</div><button>归档一件</button>',
        '.counter{display:flex;align-items:start;height:1.15em;overflow:hidden}.digit{display:grid;transition:transform .55s cubic-bezier(.18,.72,.22,1)}.digit i{font-style:normal;height:1.15em;line-height:1.15}',
        """
        let n = 128;
        const counter = $('.counter');
        counter.textContent = '';
        function draw() {
          const digits = String(n);
          while (counter.children.length < digits.length) {
            const col = document.createElement('span');
            col.className = 'digit';
            col.setAttribute('aria-hidden', 'true');
            col.innerHTML = Array.from({length: 10}, (_, i) => '<i>' + i + '</i>').join('');
            counter.prepend(col)
          }
          [...counter.children].forEach(
              (col, i) => col.style.transform = 'translateY(-' + Number(digits[i]) * 10 + '%)');
          counter.setAttribute('aria-label', n + ' 件')
        }
        draw();
        $('button').onclick = () => {
          n++;
          draw()
        }
        """)
    add("motion-notify-stack", "多条进度通知按发生顺序叠放，最近一条在前。", "给连续通知保留来源与时间。限制堆叠数量，让首条仍然可读。",
        '<div class="pile"><div class="panel">校对稿已保存</div></div><button>添加通知</button>',
        '.pile{height:74px;position:relative}.pile .panel{position:absolute;inset:0 0 auto;transform-origin:top;transition:transform .3s;box-shadow:0 4px 10px #23372a16}.pile .panel:first-child{z-index:3;animation:arrive .3s}.pile .panel:nth-child(2){transform:translateY(12px) scale(.95);z-index:2}.pile .panel:nth-child(3){transform:translateY(24px) scale(.90)}@keyframes arrive{from{opacity:0;transform:translateY(-10px)}}',
        """
        let seq = 1;
        $('button').onclick = () => {
          const n = document.createElement('div');
          n.className = 'panel';
          n.textContent = '第 ' + (++seq) + ' 版校对稿已保存';
          const p = $('.pile');
          p.prepend(n);
          if (p.children.length > 3) p.lastChild.remove()
        }
        """)
    add("motion-like-burst","收藏时用短促回弹和粒子反馈确认状态。","给收藏按钮提供可逆状态，同时改变图形和文字。只在加入收藏时播放粒子。",
        '<button class="like" aria-pressed="false">♡ 收藏</button>',
        '.like{position:relative;justify-self:center;color:#84244b;background:#fceaf1;padding:14px 24px}.like i{--angle:0deg;position:absolute;top:45%;left:49%;width:5px;height:5px;border-radius:50%;background:#cd426f;animation:pop .48s forwards}@keyframes pop{to{transform:rotate(var(--angle)) translateX(46px);opacity:0}}',
        """
        const b = $('button');
        b.onclick = () => {
          const yes = b.getAttribute('aria-pressed') === 'false';
          b.setAttribute('aria-pressed', yes);
          b.textContent = yes ? '♥ 已收藏' : '♡ 收藏';
          if (yes)
            for (let i = 0; i < 8; i++) {
              const dot = document.createElement('i');
              dot.style.setProperty('--angle', i * 45 + 'deg');
              b.append(dot);
              dot.onanimationend = () => dot.remove()
            }
        }
        """)
    add("motion-skeleton-reveal","用相同尺寸的占位和正文完成加载切换。","真实数据就绪时才离开加载态。占位和内容共享几何尺寸，避免列表跳动。",
        '<div class="item"><b>山脊步道</b><p>沿溪段 · 4.8 公里</p></div><button>重新载入路线</button>',
        '.item{min-height:64px;padding:8px}.item.busy>*{color:transparent;background:#dce3da;border-radius:4px;width:65%}.item.busy p{width:42%;margin-top:5px}.item:not(.busy){animation:reveal .35s}@keyframes reveal{from{opacity:.1}}',
        """
        $('button').onclick = e => {
          const item = $('.item');
          const b = e.currentTarget;
          b.disabled = true;
          item.classList.add('busy');
          item.setAttribute('aria-busy', 'true');
          setTimeout(() => {
            item.classList.remove('busy');
            item.setAttribute('aria-busy', 'false');
            b.disabled = false
          }, 850)
        }
        """)
    add("motion-ring-check","环形进度走满后切换为完成勾号。","将进度、完成、失败分开处理，只有任务成功时显示勾号。实际进度来自任务事件。",
        '<div class="ring"><b>0%</b></div><button>演示导出</button>',
        '.ring{--p:0%;border-radius:50%;width:82px;height:82px;margin:auto;display:grid;place-items:center;background:conic-gradient(var(--accent) var(--p),#e4ece5 0)}.ring b{border-radius:50%;width:66px;height:66px;display:grid;place-items:center;background:var(--card)}',
        """
        $('button').onclick = e => {
          const b = e.currentTarget;
          b.disabled = true;
          let v = 0;
          const timer = setInterval(() => {
            v += 10;
            $('.ring').style.setProperty('--p', v + '%');
            $('.ring b').textContent = v < 100 ? v + '%' : '✓ 完成';
            if (v === 100) {
              clearInterval(timer);
              b.disabled = false
            }
          }, 80)
        }
        """)
    add("motion-swipe-delete","滑动一行露出删除操作，保留显式按钮入口。","手势只揭示操作。使用者再点删除时才移除该行，给键盘用户提供相同入口。",
        '<div class="swipe"><button class="del" tabindex="-1" aria-hidden="true">删除</button><button class="record secondary" aria-expanded="false">草稿 · 采购清单　‹</button></div><button class="restore" hidden>恢复草稿</button>',
        '.swipe{position:relative;overflow:hidden;border-radius:9px;background:#a62c42}.swipe .del{position:absolute;inset:0 0 0 auto;background:#a62c42}.record{width:100%;position:relative;text-align:left;touch-action:pan-y;transition:transform .2s}.swipe.show .record{transform:translateX(-68px)}',
        """
        const box = $('.swipe'), row = $('.record'), del = $('.del');
        let x, drag = false;
        function show(value) {
          box.classList.toggle('show', value);
          row.setAttribute('aria-expanded', value);
          del.tabIndex = value ? 0 : -1;
          del.setAttribute('aria-hidden', !value)
        }
        row.onpointerdown = e => {
          x = e.clientX;
          row.setPointerCapture(e.pointerId);
          drag = false
        };
        row.onpointerup = e => {
          if (Math.abs(e.clientX - x) > 24) {
            drag = true;
            show(e.clientX < x)
          }
        };
        row.onclick = () => {
          if (!drag) show(!box.classList.contains('show'));
          drag = false
        };
        del.onclick = () => {
          box.hidden = true;
          $('.restore').hidden = false
        };
        $('.restore').onclick = e => {
          box.hidden = false;
          e.currentTarget.hidden = true;
          show(false)
        }
        """)
    add("motion-liquid-toggle","开关切换时改变轨道色，并让旋钮短暂拉伸。","开关文字写清控制的设置，暴露开关状态。位置、文字和颜色共同反馈。",
        '<button class="switch" role="switch" aria-checked="false"><i></i><span>到期提醒 · 关</span></button>',
        '.switch{display:flex;align-items:center;gap:10px;background:transparent;color:var(--ink)}.switch i{position:relative;width:46px;height:26px;background:#789080;border-radius:18px}.switch i::after{content:"";position:absolute;left:3px;top:3px;width:20px;height:20px;background:white;border-radius:50%;transition:transform .3s cubic-bezier(.2,1.5,.4,1)}.switch[aria-checked=true] i{background:var(--accent)}.switch[aria-checked=true] i::after{transform:translateX(20px)}.switch:active i::after{width:24px}',
        """
        $('button').onclick = e => {
          const b = e.currentTarget;
          const on = b.getAttribute('aria-checked') === 'false';
          b.setAttribute('aria-checked', on);
          $('span').textContent = '到期提醒 · ' + (on ? '开' : '关')
        }
        """)
    add("motion-subtle","展开摘要时使用短距离、低幅度过渡。","保留按钮位置，用内容显隐解释变化。减少动态效果时直接切换。",
        '<button class="secondary" aria-expanded="false">配送说明</button><p hidden>每周三发货，预计两天内送达。</p>',
        'p{animation:in .18s ease-out}@keyframes in{from{opacity:.15;transform:translateY(-3px)}}',
        """
        $('button').onclick = e => {
          const p = $('p');
          p.hidden = !p.hidden;
          e.currentTarget.setAttribute('aria-expanded', !p.hidden)
        }
        """)
    add("motion-press","让按钮在触按时下沉，松开时回到原位。","点击面积保持固定，缩放只作用于视觉层。成功结果需要另外反馈。",
        '<button class="press">登记到场</button><output>尚未登记</output>',
        '.press{padding:13px;box-shadow:0 4px #173d2b;transition:transform .12s,box-shadow .12s}.press:active{transform:translateY(3px) scale(.98);box-shadow:0 1px #173d2b}',
        """
        $('button').onclick = () => $('output').textContent = '已登记到场'
        """)
    add("motion-stagger","按阅读顺序依次呈现同一批列表项。","将错峰时间限制在很短的窗口，列表可立即访问。长列表只处理新出现的一组。",
        '<ul class="rows"><li>核对合同编号</li><li>复核费用明细</li><li>提交结算单</li></ul><button>重播列表</button>',
        '.play li{animation:step .32s backwards}.play li:nth-child(2){animation-delay:.07s}.play li:nth-child(3){animation-delay:.14s}@keyframes step{from{opacity:0;transform:translateY(8px)}}',
        """
        $('button').onclick = () => {
          const u = $('ul');
          u.classList.remove('play');
          void u.offsetWidth;
          u.classList.add('play')
        }
        """)
    add("motion-shimmer","在固定尺寸的骨架条上扫过加载高光。","加载完成时用数据替换占位。隐藏装饰光带的读屏输出，并提供文字状态。",
        '<div aria-hidden="true" class="bars"><i></i><i></i><i></i></div><output>正在载入记录</output><button class="secondary">切换状态</button>',
        '.bars i{display:block;height:12px;margin:7px 0;border-radius:5px;background:linear-gradient(100deg,#e0e5de 25%,#fafcf9 45%,#e0e5de 65%);background-size:220%;animation:shine 1.5s linear infinite}.bars i:last-child{width:55%}@keyframes shine{to{background-position:-200% 0}}',
        """
        $('button').onclick = () => {
          const bars = $('.bars');
          bars.hidden = !bars.hidden;
          $('output').textContent = bars.hidden ? '记录已就绪' : '正在载入记录'
        }
        """)
    add("motion-blur-text","用短暂的清晰度变化强调新出现的标题。","在短标题上使用，正文直接可读。切勿让模糊层延迟点击。",
        '<h1 class="big">沿河而行</h1><p>周末路线手记</p><button>重播标题</button>',
        '.play{animation:focus .55s ease-out}@keyframes focus{from{filter:blur(9px);opacity:.15;transform:translateY(4px)}}',
        """
        $('button').onclick = () => {
          const h = $('h1');
          h.classList.remove('play');
          void h.offsetWidth;
          h.classList.add('play')
        }
        """)
    add("motion-modal","对话框出现时从较小比例过渡到真实尺寸。","用原生对话框管理焦点，保留退出快捷键。打开动画应足够短。",
        '<h2>发货清单</h2><button>查看批次</button><dialog><div class="stack"><b>批次 024</b><p>8 件 · 明日出库</p><button>关闭</button></div></dialog>',
        'dialog[open]{animation:scale-in .2s ease-out}@keyframes scale-in{from{opacity:.1;transform:scale(.92)}}',
        """
        $('main>button').onclick = () => $('dialog').showModal();
        $('dialog button').onclick = () => $('dialog').close()
        """)
    add("motion-tab-pill","让选中背景在两个分段间平滑移动。","滑块与当前选项保持同步，每次切换也更新可读的选择状态和内容。",
        '<div class="segments"><button aria-pressed="true">按日</button><button aria-pressed="false">按周</button></div><output>今日新增 8 项</output>',
        '.segments{position:relative;display:flex;isolation:isolate;border-radius:20px;background:#e6ece5;padding:3px}.segments:before{content:"";position:absolute;inset:3px auto 3px 3px;width:calc(50% - 3px);background:white;border-radius:20px;z-index:-1;transition:transform .24s;box-shadow:0 1px 3px #0002}.segments.right:before{transform:translateX(100%)}.segments button{background:transparent;color:var(--ink);width:50%}',
        """
        const buttons = [...document.querySelectorAll('button')];
        buttons.forEach((b, i) => b.onclick = () => {
          buttons.forEach(x => x.setAttribute('aria-pressed', x === b));
          $('.segments').classList.toggle('right', i === 1);
          $('output').textContent = i ? '本周新增 36 项' : '今日新增 8 项'
        })
        """)
    add("motion-card-lift","悬停或键盘聚焦时，让可打开的卡片轻微抬起。","仅给可操作的卡片加抬升反馈，保留清晰的焦点轮廓与点击结果。",
        '<button class="lift secondary"><b>北岸观鸟路线</b><br><small>查看 3 处观察点 ↗</small></button><output></output>',
        '.lift{transition:transform .18s,box-shadow .18s;text-align:left;padding:15px!important}.lift:is(:hover,:focus-visible){transform:translateY(-4px);box-shadow:0 8px 18px #142b2822}',
        """
        $('button').onclick = () => $('output').textContent = '湿地入口 · 芦苇湾 · 观景台'
        """)
    add("motion-toast-rise","将操作结果从底部轻轻送入视野。","成功提示使用状态区播报。需要用户决策的错误应持续展示。",
        '<button>保存备注</button><output class="toast" hidden>✓ 备注已保存</output>',
        '.toast{justify-self:center;background:var(--ink);color:white;padding:7px 14px;border-radius:18px;animation:rise .24s}@keyframes rise{from{opacity:0;transform:translateY(15px)}}',
        """
        let timer;
        $('button').onclick = () => {
          const o = $('output');
          o.hidden = false;
          clearTimeout(timer);
          timer = setTimeout(() => o.hidden = true, 2500)
        }
        """)
    add("motion-aurora-border","让渐变沿卡片边缘缓慢移动，突出正在处理的对象。","只强调当前任务，停止时回到静态边框。状态同时提供文字。",
        '<div class="aura"><div class="panel"><b>素材归档</b><p>正在整理索引</p></div></div><button class="secondary">暂停</button>',
        '.aura{background:linear-gradient(100deg,#35beaa,#7976dc,#e18fb2,#35beaa);background-size:300%;padding:2px;border-radius:12px;animation:travel 3s linear infinite}.aura .panel{border:none}@keyframes travel{to{background-position:150% 0}}.paused{animation-play-state:paused}',
        """
        $('button').onclick = e => {
          const yes = $('.aura').classList.toggle('paused');
          e.currentTarget.textContent = yes ? '继续' : '暂停';
          $('p').textContent = yes ? '索引已暂停' : '正在整理索引'
        }
        """)
    add("motion-shiny-text","一束高光横扫状态文字。","将高光限制在短标签，停止后保持足够的前景对比度。",
        '<b class="big gleam">报告已就绪</b><button>重播高光</button>',
        '.gleam{background:linear-gradient(100deg,#214c35 32%,#97ae85 48%,#214c35 65%);background-size:260%;background-clip:text;color:transparent}.gleam.play{animation:sweep 1s}@keyframes sweep{to{background-position:150% 0}}',
        """
        $('button').onclick = () => {
          const b = $('b');
          b.classList.remove('play');
          void b.offsetWidth;
          b.classList.add('play')
        }
        """)
    add("motion-spotlight-card","局部光斑跟随指针标出卡片的交互区域。","保留键盘焦点效果，移动设备仍能通过点击打开内容。",
        '<button class="spot"><b>材质样本 06</b><br>磨砂铝 · 查看参数</button><output></output>',
        '.spot{text-align:left;min-height:92px;background:radial-gradient(circle at var(--x,35%) var(--y,45%),#54796f,#233e35 60%)}',
        """
        const b = $('button');
        b.onpointermove = e => {
          const r = b.getBoundingClientRect();
          b.style.setProperty('--x', e.clientX - r.left + 'px');
          b.style.setProperty('--y', e.clientY - r.top + 'px')
        };
        b.onclick = () => $('output').textContent = '厚度 2.0 mm · 哑光表面'
        """)
    add("motion-marquee-strip","在窄区域连续展示一排标识，并允许暂停。","重复的视觉副本从读屏中隐藏。动效减弱时允许用户横向浏览。",
        '<div class="clip" tabindex="0"><div class="track"><b>Field　 /　 KITE　 /　 LINO　 /　</b><b aria-hidden="true">Field　 /　 KITE　 /　 LINO　 /　</b></div></div><button class="secondary">暂停滚动</button>',
        '.clip{overflow:hidden}.track{width:max-content;display:flex;font-size:22px;animation:march 8s linear infinite}.track.pause{animation-play-state:paused}@media(prefers-reduced-motion:reduce){.clip{overflow-x:auto}.track{animation:none}.track [aria-hidden]{display:none}}@keyframes march{to{transform:translateX(-50%)}}',
        """
        $('button').onclick = e => {
          const p = $('.track').classList.toggle('pause');
          e.currentTarget.textContent = p ? '继续滚动' : '暂停滚动'
        }
        """)
    add("motion-copy-morph","复制值后将按钮图形短暂切换为勾号。","剪贴板成功写入才报告成功。权限受限时让用户选择可复制的原文。",
        '<code>DS-1042</code><button>▢ 复制编号</button><output></output>',
        '.ok{animation:tick .24s}@keyframes tick{from{transform:scale(.92)}}',
        """
        let timer;
        $('button').onclick = async e => {
          const b = e.currentTarget;
          try {
            await navigator.clipboard.writeText($('code').textContent);
            b.classList.add('ok');
            b.textContent = '✓ 已复制';
            clearTimeout(timer);
            timer = setTimeout(() => {
              b.textContent = '▢ 复制编号';
              b.classList.remove('ok')
            }, 1800)
          } catch {
            const r = document.createRange();
            r.selectNodeContents($('code'));
            getSelection().removeAllRanges();
            getSelection().addRange(r);
            $('output').textContent = '编号已选中，可按 ⌘C 复制'
          }
        }
        """)
    add("motion-status-pulse","用扩散圆环标识实时连接，并展示连接文字。","根据真实连接状态切换。离线时停止脉冲，文字显示断开。",
        '<div class="row"><i class="dot"></i><output>实时连接中</output></div><button class="secondary">断开连接</button>',
        '.dot{width:11px;height:11px;border-radius:50%;background:#298356;box-shadow:0 0 0 0 #29835650;animation:pulse 1.6s infinite}.dot.off{background:#888;animation:none}@keyframes pulse{80%,100%{box-shadow:0 0 0 10px transparent}}',
        """
        $('button').onclick = e => {
          const off = $('.dot').classList.toggle('off');
          $('output').textContent = off ? '已断开' : '实时连接中';
          e.currentTarget.textContent = off ? '重新连接' : '断开连接'
        }
        """)

# Continuous CSS effects already run when the live cover opens. Other studies
# demonstrate one local transition, without focusing a control or using the clipboard.
GALLERY_ACTIONS = {
    'motion-island-expand': "$('button').click()",
    'motion-number-roll': "$('button').click()",
    'motion-notify-stack': "$('button').click()",
    'motion-like-burst': "$('button').click()",
    'motion-skeleton-reveal': "$('button').click()",
    'motion-ring-check': "$('button').click()",
    'motion-swipe-delete': "$('.record').click()",
    'motion-liquid-toggle': "$('button').click()",
    'motion-subtle': "$('button').click()",
    'motion-press': "$('.press').animate([{transform:'scale(1)'},{transform:'scale(.94)'},{transform:'scale(1)'}],450)",
    'motion-stagger': "$('button').click()",
    'motion-blur-text': "$('button').click()",
    'motion-modal': "$('dialog').setAttribute('open','')",
    'motion-tab-pill': "$('.segments button:last-child').click()",
    'motion-card-lift': "$('.lift').animate([{transform:'translateY(0)'},{transform:'translateY(-5px)'}],{duration:300,fill:'forwards'})",
    'motion-toast-rise': "$('button').click()",
    'motion-shiny-text': "$('button').click()",
    'motion-spotlight-card': "$('.spot').style.backgroundSize='160% 160%'; $('.spot').animate([{backgroundPosition:'left'},{backgroundPosition:'right'}],{duration:650,fill:'forwards'})",
    'motion-copy-morph': "$('button').textContent='✓ 已复制'; $('button').classList.add('ok')",
}
