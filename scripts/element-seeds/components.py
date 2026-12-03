"""Small interactive component studies. Each document owns its local state."""
def demos(add):
    add("comp-bottom-sheet","从屏幕底部选择导出格式。","把当前选择带回触发按钮旁，允许取消和 Esc 关闭。",
        '<h2>导出清单</h2><output>格式 · CSV</output><button>选择格式</button><dialog><div class="stack"><b>文件格式</b><button value="CSV">CSV 表格</button><button value="PDF">PDF 文档</button><button value="" class="secondary">取消</button></div></dialog>',
        'dialog{margin:auto auto 0;width:min(100vw,460px);border-radius:18px 18px 0 0}',
        """
        const d = $('dialog');
        $('main>button').onclick = () => {
          d.returnValue = '';
          d.showModal()
        };
        for (const b of d.querySelectorAll('button')) b.onclick = () => d.close(b.value);
        d.onclose = () => {
          if (d.returnValue) $('output').textContent = '格式 · ' + d.returnValue
        }
        """)
    add("comp-onboarding","逐步介绍资料整理的三个动作。","每一页只介绍当前动作，进度以文字表达，保留返回入口。",
        '<small>1 / 3</small><h2>收集参考</h2><p>把一张页面截图放进资料夹。</p><div class="row"><button class="secondary" disabled>上一步</button><button id="next">下一步</button></div>','',
        """
        const steps = [
          ['收集参考', '把一张页面截图放进资料夹。'], ['整理线索', '标注希望借鉴的细节。'],
          ['取用资料', '在下一个项目里按用途查找。']
        ];
        let i = 0;
        function show() {
          const [title, body] = steps[i];
          $('h2').textContent = title;
          $('p').textContent = body;
          $('small').textContent = (i + 1) + ' / 3';
          $('.secondary').disabled = !i;
          $('#next').textContent = i === 2 ? '重新浏览' : '下一步'
        }
        $('#next').onclick = () => {
          i = (i + 1) % 3;
          show()
        };
        $('.secondary').onclick = () => {
          i--;
          show()
        }
        """)
    add("comp-mini-player","在紧凑面板中播放一段本地提示音。","使用带键盘控制的原生播放器。页面离开后停止播放。",
        '<small>FIELD NOTES　/　01</small><h2>归档提示音</h2><audio controls aria-label="播放归档提示音" src="@AUDIO@"></audio>',
        'main{background:#18342d;color:#fffcf1}main small{color:#b9d4c3}audio{width:100%}','')
    add("comp-otp","以四格视觉样式输入一次性验证码。","保留一个真实输入框，支持粘贴、自动填充和从中间修正。演示不发送验证码。",
        '<label for="otp">四位验证码</label><input id="otp" inputmode="numeric" autocomplete="one-time-code" placeholder="0000"><output>尚未输入</output>',
        '#otp{width:8em;letter-spacing:.55em;font:600 24px monospace}',
        """
        $('#otp').oninput = e => {
          const f = e.target;
          f.value = f.value.replace(/[^0-9]/g, '').slice(0, 4);
          $('output').textContent =
              f.value.length === 4 ? '四位已填齐' : f.value.length + ' / 4'
        }
        """)
    add("comp-avatar-stack","把参与评审的成员压缩到一行展示。","头像和名单使用同一份成员数据，剩余人数可展开。",
        '<h2>参与评审</h2><div class="row people"><b>林</b><b>夏</b><b>许</b><button aria-expanded="false">+2</button></div><p hidden>林悦、夏和、许宁、季舟、李青</p>',
        '.people{gap:0}.people>b{display:grid;place-items:center;width:40px;height:40px;border:2px solid white;border-radius:50%;background:#cce5dd;margin-right:-7px}.people>b:nth-child(2){background:#efcca4}.people>b:nth-child(3){background:#d9cdeb}.people button{margin-left:8px}',
        """
        $('button').onclick = e => {
          const p = $('p');
          p.hidden = !p.hidden;
          e.currentTarget.setAttribute('aria-expanded', !p.hidden)
        }
        """)
    add("comp-upload-drop","以拖放或文件选择添加本地文件。","显示选中的文件名。接入上传服务时应独立显示服务端结果。",
        '<label class="drop">拖放文件到这里，或选择文件<input type="file" multiple></label><output>尚未选择文件</output>',
        '.drop{display:grid;gap:12px;padding:22px;border:2px dashed #779989;border-radius:10px}.drop.over{background:var(--pale)}',
        """
        const zone = $('.drop');
        function files(list) {
          $('output').textContent = Array.from(list, f => f.name).join('、') || '尚未选择文件'
        }
        $('input').onchange = e => files(e.target.files);
        zone.ondragover = e => {
          e.preventDefault();
          zone.classList.add('over')
        };
        zone.ondragleave = () => zone.classList.remove('over');
        zone.ondrop = e => {
          e.preventDefault();
          zone.classList.remove('over');
          files(e.dataTransfer.files)
        }
        """)
    add("comp-order-summary","核对商品、数量和应付金额。","金额和数量同步变化。只在用户明确确认后变更订单状态。",
        '<h2>装订样册</h2><label>数量 <select><option>1</option><option>2</option><option>3</option></select></label><b class="big number">¥36</b><button>确认样例订单</button><output></output>','',
        """
        $('select').onchange = e => {
          $('b').textContent = '¥' + 36 * Number(e.target.value);
          $('output').textContent = ''
        };
        $('button').onclick = () => $('output').textContent =
            '已确认 ' + $('select').value + ' 本，共 ' + $('b').textContent
        """)
    add("comp-chat-typing","消息发出后展示等待与收到回复两个状态。","发送与回复使用独立记录。演示回复在本地生成。",
        '<div role="log" class="stack"><b>值班台</b><p>需要哪份清单？</p></div><div class="row"><input required aria-label="消息" placeholder="输入清单名称"><button>发送</button></div>',
        '[role=log] p{padding:6px 10px;background:var(--pale);border-radius:8px}',
        """
        $('input').onkeydown = e => {
          if (e.key === 'Enter' && !e.isComposing) $('button').click();
        };
        $('button').onclick = () => {
          const input = $('input'), v = input.value.trim();
          if (!v) return;
          const log = $('[role=log]'), sent = document.createElement('p'),
                reply = document.createElement('p');
          sent.textContent = v;
          reply.textContent = '对方正在输入…';
          log.append(sent, reply);
          input.value = '';
          setTimeout(() => reply.textContent = '已收到关于「' + v + '」的查询。', 750)
        }
        """)
    add("comp-cta","突出一项可以立即执行的首页操作。","使用能预告结果的动词，目的区提供下一步内容。",
        '<small>FIELD ATLAS</small><h1 class="big">沿河步行图集</h1><p>三条适合午后出发的河岸路线。</p><details><summary>查看第一条路线 →</summary><p>北桥至旧船坞 · 3.2 公里</p></details>',
        'main{background:#e1eee2}summary{cursor:pointer;font-weight:650}','')
    add("comp-empty","没有参考时展示添加第一项的入口。","空状态说明当前集合。首次添加后用真实内容替换空状态。",
        '<h2>参考夹</h2><p>还没有路线参考。</p><button>添加示例路线</button>','',
        """
        $('button').onclick = e => {
          $('p').textContent = '北岸步道 · 已加入参考夹';
          e.currentTarget.hidden = true
        }
        """)
    add("comp-ai-input","在多行输入中组织设计请求并检查空输入。","提交时展示本次请求的文本，演示不连接模型。",
        '<div class="stack"><label for="prompt">设计请求</label><textarea id="prompt" rows="3" required placeholder="例如，整理交班页面的信息层级"></textarea><button>查看请求</button></div><output></output>','',
        """
        $('button').onclick = () => {
          const v = $('textarea').value.trim();
          $('output').textContent = v ? '本地请求 · ' + v : '请输入设计请求'
        }
        """)
    add("comp-ai-result","让用户预览候选结果并明确是否采用。","结果与采用状态分开，保留撤销操作。",
        '<small>设计建议</small><h2>将待处理项排在列表开头</h2><p>当前任务优先，已完成记录折叠。</p><button aria-pressed="false">采用建议</button>','',
        """
        $('button').onclick = e => {
          const b = e.currentTarget, on = b.getAttribute('aria-pressed') === 'false';
          b.setAttribute('aria-pressed', on);
          b.textContent = on ? '已采用 · 撤销' : '采用建议'
        }
        """)
    add("comp-agent-steps","按顺序显示代理执行任务的当前进度。","真实接入时以每一步的执行结果推进，区分进行中和已完成。",
        '<h2>整理参考库</h2><ol><li>读取目录</li><li>归类参考</li><li>保存索引</li></ol><button>完成当前步骤</button><output>正在读取目录</output>',
        'li{padding:3px}.done{color:var(--muted);text-decoration:line-through}',
        """
        let i = 0;
        const rows = document.querySelectorAll('li');
        $('button').onclick = e => {
          rows[i++].classList.add('done');
          $('output').textContent =
              i < rows.length ? '正在' + rows[i].textContent : '索引已保存';
          e.currentTarget.disabled = i === rows.length
        }
        """)
    add("comp-pricing","在同一张卡片里对比按月和按年费用。","标出计费周期与总价，避免将折算月价当作实付金额。",
        '<small>工作室套餐</small><label>结算周期 <select><option>按月</option><option>按年</option></select></label><b class="big number">¥38</b><output>每月结算</output>','',
        """
        $('select').onchange = e => {
          const year = e.target.selectedIndex === 1;
          $('b').textContent = year ? '¥360' : '¥38';
          $('output').textContent = year ? '每年结算，折合 ¥30 / 月' : '每月结算'
        }
        """)
    add("comp-stats","让主指标与比较时段一同切换。","给数字写清单位，比较值说明基期。",
        '<label>已交付样册 <select><option>本周</option><option>本月</option></select></label><b class="big number">26 本</b><output>比上周多 4 本</output>','',
        """
        $('select').onchange = e => {
          const month = e.target.selectedIndex === 1;
          $('b').textContent = month ? '104 本' : '26 本';
          $('output').textContent = month ? '比上月多 12 本' : '比上周多 4 本'
        }
        """)
    add("comp-cmd-palette","用命令面板搜索并执行常用操作。","按钮与 ⌘K 共用入口，Tab 进入结果，Enter 执行，Esc 关闭。",
        '<button>查找命令　⌘K</button><output>尚未执行命令</output><dialog><div class="stack"><input aria-label="搜索命令" placeholder="输入命令"><div class="stack commands"><button>创建草稿</button><button>显示归档</button><button>整理标签</button></div><small hidden>没有匹配的命令</small></div></dialog>','',
        """
        const d = $('dialog'), field = $('input'),
              buttons = [...document.querySelectorAll('.commands button')];
        function match() {
          for (const b of buttons) b.hidden = !b.textContent.includes(field.value.trim());
          $('small').hidden = buttons.some(b => !b.hidden)
        }
        function openMenu() {
          field.value = '';
          match();
          d.showModal();
          field.focus()
        }
        $('main>button').onclick = openMenu;
        document.onkeydown = e => {
          if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') {
            e.preventDefault();
            if (d.open)
              d.close();
            else
              openMenu()
          }
        };
        field.oninput = match;
        field.onkeydown = e => {
          const b = buttons.find(b => !b.hidden);
          if (e.key === 'Enter' && !e.isComposing && b) {
            e.preventDefault();
            b.click();
          }
          if (e.key === 'ArrowDown' && b) {
            e.preventDefault();
            b.focus()
          }
        };
        for (const b of buttons)
        b.onclick = () => {
          $('output').textContent = '已执行 · ' + b.textContent;
          d.close()
        }
        """)
    add("comp-toast-undo","归档记录后可从提示条撤销。","撤销要恢复原记录与可操作状态。重要操作的撤销入口保留到下次操作。",
        '<div id="record" class="row spread"><b>河岸访谈</b><button>归档</button></div><div id="toast" hidden role="status">已归档河岸访谈　<button class="secondary">撤销</button></div>','',
        """
        const row = $('#record'), toast = $('#toast');
        row.querySelector('button').onclick = () => {
          row.hidden = true;
          toast.hidden = false;
          toast.querySelector('button').focus()
        };
        toast.querySelector('button').onclick = () => {
          row.hidden = false;
          toast.hidden = true;
          row.querySelector('button').focus()
        }
        """)
    add("comp-bento-grid","以不同跨度的网格组织主次功能入口。","主区域突出主要对象，每个次入口提供可独立理解的内容。",
        '<section class="tiles"><article><small>本期路线</small><h2>山地观测手册</h2></article><details><summary>装备</summary>轻装清单 6 项</details><details><summary>天气</summary>多云 · 18°C</details></section>',
        '.tiles{display:grid;grid-template-columns:1fr 1fr;gap:6px}.tiles>*{padding:14px;background:#e6ebdf;border-radius:9px}.tiles article{grid-column:span 2;background:#244d41;color:white}.tiles small{color:#c8dcd0}summary{cursor:pointer}','')
    add("comp-filter-bar","用状态筛选工作列表并核对字段。","按项目真实状态筛选，保留记录名称、状态和可见数量。",
        '<label>核对字段　<select><option>全部状态</option><option>待核对</option><option>已确认</option></select></label><table><thead><tr><th>事项</th><th>状态</th></tr></thead><tbody><tr><td>收件地址</td><td>待核对</td></tr><tr><td>配送时段</td><td>已确认</td></tr></tbody></table><output>2 条记录</output>','',
        """
        $('select').onchange = e => {
          const f = e.target;
          let count = 0;
          for (const r of document.querySelectorAll('tbody tr')) {
            r.hidden = f.selectedIndex > 0 && r.cells[1].textContent !== f.value;
            if (!r.hidden) count++
          }
          $('output').textContent = count + ' 条记录'
        }
        """)
    add("comp-ai-thinking","按需查看生成结果所依据的可核查信息。","列出实际检查过的材料，保持结论与依据可分别阅读。",
        '<h2>交班表保留负责人列</h2><details><summary>查看检查依据 · 2 项</summary><ul><li>交班记录包含负责人字段。</li><li>待处理任务可按负责人筛选。</li></ul></details>',
        'summary{cursor:pointer;color:var(--accent)}details[open] ul{margin-top:10px}','')
    add("comp-context-chips","提交前移除不需要的参考来源。","每个移除按钮标明具体引用，更新剩余数量。",
        '<small>附加到设计请求</small><div class="row"><button class="secondary" aria-label="移除交班表">交班表 ×</button><button class="secondary" aria-label="移除状态规范">状态规范 ×</button></div><output>2 项参考</output>','',
        """
        for (const b of document.querySelectorAll('button'))
        b.onclick = () => {
          b.remove();
          $('output').textContent = document.querySelectorAll('button').length + ' 项参考'
        }
        """)
    add("comp-floating-dock","将常用画布工具聚合为悬浮工具条。","图形配合动作名称，当前工具维持可见的选中状态。",
        '<output>当前工具 · 选择</output><div class="row dock" role="group" aria-label="画布工具"><button aria-pressed="true">选择</button><button aria-pressed="false">标记</button><button aria-pressed="false">便笺</button></div>',
        '.dock{margin:auto;background:#26332f;border-radius:18px;padding:6px;box-shadow:0 5px 16px #0002}.dock button{background:transparent}.dock [aria-pressed=true]{background:#d3e8cf;color:#18382a}',
        """
        const buttons = document.querySelectorAll('button');
        for (const b of buttons)
        b.onclick = () => {
          for (const item of buttons) item.setAttribute('aria-pressed', item === b);
          $('output').textContent = '当前工具 · ' + b.textContent
        }
        """)
    add("comp-changelog-card","让用户先读版本摘要，再展开逐项变化。","版本、日期和具体行为分开写，避免用抽象改进描述代替更新内容。",
        '<div class="row spread"><b>路线手册</b><span class="tag">v1.4</span></div><h2>支持离线保存路线</h2><time datetime="2026-03-12">2026 年 3 月 12 日</time><details><summary>展开更新记录</summary><ul><li>路线详情新增保存入口。</li><li>已保存路线显示最近更新时间。</li></ul></details>','summary{cursor:pointer}','')
    add("comp-diff-toggle","在同一位置比较同一份数据的两种布局。","前后使用同一内容，让布局变化容易辨认。",
        '<label>交接单　<select><option>改版前</option><option>改版后</option></select></label><div class="sample"><span>北岸路线</span><span>待复核</span><span>林悦</span></div>',
        '.sample{padding:12px;border:1px solid var(--line)}.sample span{margin-right:6px}.sample.after{display:grid;grid-template-columns:1fr auto;gap:7px;border-radius:10px}.after span:first-child{font-weight:700}.after span:nth-child(2){background:var(--pale);border-radius:6px;padding:0 6px}',
        """
        $('select').onchange = e =>
            $('.sample').classList.toggle('after', e.target.selectedIndex === 1)
        """)
