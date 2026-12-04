# DesignSpec

本机 macOS 设计资产库。把需要改的界面告诉 Codex，它可以结合项目里的字段、组件和操作查找设计参考，再按你的选择直接改项目或先做独立原型。SwiftUI App 和 MCP 共用本地文件，可以打开同一份原型、风格卡或关联需求文档。

## 本地安装

需要 macOS 14 或以上及支持 Swift 6.1 的开发工具。在仓库根目录运行以下命令。

~~~sh
./scripts/install.sh
open "$HOME/Applications/DesignSpec.app"
~~~

App 左下角选择「连接 Codex」，可一键登记或复制配置。在当前项目打开新的 Codex 会话，指定页面后说“帮我设计一下这个页面”。Codex 可查询本地参考，在写入前让你选「直接改项目」或「先做独立原型」。资产默认位于 ~/Documents/DesignSpec/。通过 `DESIGNSPEC_LIBRARY` 环境变量可为开发验证指定另一目录，接入配置会带上当前库的位置。

## 灵感首页

打开 App 直接进入「素材 → 灵感库」。顶部可按作品分类筛选，搜索框可查标题或作者。点卡片可查看大图、播放作品附带的视频或打开原站。「素材 → 站点参考」有 28 条离线笔记，包括与 SpaceDesign 对齐的 27 个站点和原有的 GOV.UK 表格。App 和 Codex 都能按名称或用途搜索，多词用空格、逗号或顿号隔开。例如输入“筛选、表格”，找到候选后可读其适用场景和具体借鉴点。只读 Codex 会话可用 `search_catalog(kind="sites", query="筛选 表格")` 搜索，再将 query 换成候选 ID 读取完整笔记。打开原站需要联网。

首次联网取用作品流时，DesignSpec 把公开清单保存到独立库的 `inspiration-feed/feed.json`。后续优先读取这份本地清单。已浏览并成功读取的海报、头像保存在同目录的 `media-cache/`。已有本地视频可以离线播放，其余视频播放时需要联网。首次离线且库中没有清单时，随包提供五个来自本项目页面或组件的预览。[公开作品清单](https://pub-325bddd3e16a47439141ff316ce3df95.r2.dev/feed.json)

在 Codex 里可以说“到灵感库找动效作品”。`list_inspirations(scope="works", category="动效")` 返回可翻页的作品清单，`get_inspiration(scope="works", site="作品 ID")` 可取作者、原站和预览地址。不传 `scope` 时沿用原有的站点参考查询。

## 元素库

「素材 → 元素库」提供 78 张离线示例，按动效（23）、组件（24）、图标（9）、配色（12）和字体（10）筛选。将鼠标停在动效卡上即可看演示，系统开启减少动态效果时显示静态封面。打开卡片可操作示例、读使用说明，或点「套入风格」另存为自己的卡。升级保留已有的五张示例和个人修改。

在 Codex 中可以说“先看当前页面有哪些状态，再从元素库找适合的筛选工具栏”。`list_elements` 查名称和用途，`get_element` 返回说明、单文件 HTML、来源和许可。字体卡注明内嵌样字或本机回退，图标卡各附三个可用 SVG 和对应许可。选配色元素套入风格会更新新卡的实际色板；如同时指定另一张风格卡供色，以明确指定的配色来源为准。

## 风格、Skill 与工具

全新资料库有 50 张风格卡，按网页/PPT（24）、App（18）和小程序（8）分组。每张可查看离线预览、色板和设计规范。「我的风格」初始收藏 Ant Design 企业中台、Vant 轻量移动应用和 WeUI 微信原生小程序。升级会给旧库补充缺少的卡，保留已有文件、Airtable 以及原型引用的旧标识。

在风格详情里可并排比较两张卡，或用「混搭另存」选配色和元素，保存成自己的风格。在 Codex 里也可以直接说“用 Figma 的布局、Resend 的配色和筛选工具栏，存成我的工单风格”。Codex 用新卡的 ID 创建原型，App 能看到同一张卡。个人卡可编辑规范、移入系统废纸篓。

「素材 → Skill 库」可搜作者或用途，查看来源并把使用说明复制给 Codex。「工具库」可按用途寻找工具、访问原站。Codex 也能用 `search_catalog` 检索同一份本地目录，例如 `kind="skills", query="无障碍"` 或 `kind="tools", query="Penpot"`。目录保存在 `library/catalog/`。

新建文档可选标准 PRD、一页纸需求、迭代变更说明或埋点需求。App 与 Codex 默认使用标准 PRD。通过 `list_docs` 可查看模板 ID，`create_doc` 返回所选模板和文档的本地路径。 打开已有文档可以复制提取指令给 Codex。Codex 从文档提炼章节与填写要求，用 `create_template` 保存到本地模板库。可在「模板管理」打开新模板，点击「用此模板写文档」，也可把新模板 ID 交给 `create_doc`。

## 生成与修订

- 在 Codex 指定现有界面，根据真实页面信息选参考，并选择「直接改项目」或「先做独立原型」。
- 在 App 侧栏打开「新建设计」，先选平台，再从「我的风格」或「全部风格」选择预览卡，也可借用其他平台的风格。展开「混搭」可以指定配色、字体、图标、组件和动效。参考区支持选图片或 HTML、粘贴截图和拖入文件。创建后到「我的设计」查回，或把复制的指令发给 Codex，按同一 ID 继续。
- 给已有原型加详情页时，Codex 用 `add_page` 取得新页的工作路径，在 `draft/` 中补上首页入口和返回链接。每页都是可离线打开的 HTML。中途退出可按同一原型 ID 续写。
- Codex 先记录 `get_prototype` 返回的草稿摘要，断网验证页面往返和关键操作，再用 `publish_prototype` 提交摘要和实测结果。整组发布后可从 App 或原有的首页书签打开。若 Codex 只能写当前项目，可以授予草稿目录写入权限。关联 PRD 按模板写入 `doc.md`。

打开已发布的原型后，可以用「点选元素」修改一处静态文字，或在该元素下保存批注。「批注」可以跳回对应页面并标出元素，也可以用「复制给 Codex」把修改交给 Codex。Codex 通过 `list_comments` 读取批注并核对工作稿。动态生成或位置无法确认的文字可以留批注。已有未发布修改时，App 会先提示处理工作稿。

## 从浏览器取参考

1. 在 DesignSpec 的「连接 Codex」中选择实际使用的浏览器，点「准备扩展」。在该浏览器的扩展管理页开启开发者模式，选择「加载已解压的扩展」，选中 Finder 显示的 `BrowserExtension` 文件夹。命令行也可以准备，例如 `"$HOME/Applications/DesignSpec.app/Contents/MacOS/designspec-mcp" --prepare-browser Ego` 会显示同一文件夹的路径。
2. 在目标网页点 DesignSpec 扩展。选择「提取风格」或「保存为原型」可单次入库。选择「共享此页给 Codex」则允许 Codex 再次读取该页，之后可以关掉弹窗、回到工作页。结束时在该页点「停止共享」。
3. 在 Codex 说“参考已共享的打样复核页，为当前列表设计状态筛选”。Codex 用 `list_capture_tabs` 找到该页，用 `capture_webpage` 按标识采集，再用 `extract_style` 提取风格或 `import_prototype` 生成原型。后两项也接受指定的本地图片或 HTML 路径。

也可以在 App 侧栏打开「提取风格」或「复刻页面」，选一份本地图片、HTML，或选中已通过扩展共享的标签页。保存后直接打开新资产。复刻 HTML 可预览工作稿，图片原型可以点「复制给 Codex」继续制作。

采集的来源、可见区域截图和 HTML 快照保存在 `library/captures/<id>/`。保存为原型后，完整的网页快照可直接在 App 打开。图片导入后由 Codex 据图生成页面。缺失图片、字体或待重建的交互会列在原型的「待补资源」中。Codex 在草稿中处理每项缺失，离线复核后用 `resolved_resources` 随发布提交逐项处理结果。

## 迁移旧资料库

在侧栏底部打开「迁移旧资料库」。检查默认的 SpaceDesign 资料库，或选择其他库目录。无冲突的条目默认选中，冲突默认跳过。可按条目选择「保留两份」或「替换并备份原条目」。替换会保留目标标识，结果会列出原条目的备份路径。再次导入相同文件会显示「已导入」。

风格、元素、站点参考、模板、多页原型和 Markdown 文档均在本地复制。导入后的关联使用旧库来源和标识匹配。缺少关联时，报告保留候选的源标识，补导缺项后会自动接回。可在 App 正常浏览已迁入的资产，也可用已有的 Codex 工具查回原型和关联文档。

## 解读设计和自带模型

从侧栏「设置与工具 → 解读截图」、风格卡的「解读设计」、已发布原型的「解读页面」或灵感作品的「解读作品」进入。选择「复制解读任务给 Codex」后，把任务发到 Codex。MCP 的 `analyze_design` 对本地截图和已缓存封面返回实际图片，对 HTML 返回需要离线渲染的页面路径。

在「模型设置」填写 OpenAI 兼容的完整 `/chat/completions` 地址和模型 ID。解读截图需要支持图片的模型。API Key 由系统钥匙串保存，发起模型操作时会显示接收所选材料的主机。新建原型、修改原型、提取或精修风格、生成文档和提取模板都可使用该模型。模型生成的原型保存在工作稿中，进入「预览工作稿」验证交互后发布。

## MCP 工具

共 27 项。13 项兼容工具覆盖原型创建、读取、检索、修订和加页，文档创建、读取和检索，风格与元素的读取和检索，以及灵感读取。另有 `analyze_design`、`publish_prototype`、`list_comments`、`list_inspirations`、`list_capture_tabs`、`capture_webpage`、`extract_style`、`import_prototype`，以及 `search_catalog`、`set_style_favorite`、`save_style`、`refine_style`、`trash_style` 和 `create_template`。各项实测进度见[开发任务](docs/tickets.md)。

## 验证

运行 `./scripts/test.sh` 执行 Swift 测试。安装后运行 `python3 Tests/stdio_smoke.py`，在临时库中验证 MCP 握手、13 项兼容工具、多页发布、文件导入和浏览器宿主收发。在 macOS 上，Ego Lite 0.6.3.17 与 Chrome 共用本机连接登记。已在 Ego 实测关掉弹窗后从 Codex 采集指定的后台页，结果与限制见[浏览器验收记录](docs/tickets.md#ds-08--从浏览器或-codex-指定正确的页面)。

初始风格名称和平台对照 SpaceDesign 1.2.9。48 张卡的规范和预览由本项目编写，引用资料随卡注明。Figma、Resend 沿用来自 VoltAgent/awesome-design-md 的 MIT 规范。旧版 Airtable 也保存在仓库示例目录。[风格来源与生成方式](scripts/style-seeds/README.md) · [Airtable 示例](Examples/styles/airtable)
