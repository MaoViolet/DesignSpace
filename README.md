# DesignSpec

本机 macOS 设计资产库。SwiftUI App 和 stdio MCP 读取同一份风格、元素、HTML 原型与 Markdown 文档。第一版支持 Codex 查参考后直接修改当前项目，或将设计交付为库内原型。

## 本地安装

需要 macOS 14 或以上及支持 Swift 6.1 的开发工具。在仓库根目录运行以下命令。

~~~sh
./scripts/install.sh
open "$HOME/Applications/DesignSpec.app"
~~~

App 左下角选择「连接 Codex」，可一键登记或复制配置。在当前项目打开新的 Codex 会话，指定页面后说“帮我设计一下这个页面”。Codex 可查询本地参考，在写入前让你选「直接改项目」或「先做独立原型」。资产默认位于 ~/Documents/DesignSpec/。通过 `DESIGNSPEC_LIBRARY` 环境变量可为开发验证指定另一目录，接入配置会带上当前库的位置。

## 生成与修订

- 在 Codex 指定现有界面，根据真实页面信息选参考，并选择「直接改项目」或「先做独立原型」。
- 在 App 里新建原型可添加本地图片、HTML 及混搭要求。创建后将已复制的指令发给 Codex，按同一 ID 继续。
- 独立原型写入工作副本。先记录 `get_prototype` 返回的内容摘要，离线操作通过后用 `publish_prototype` 提交该摘要和检查结果。若 Codex 的写入范围只有当前项目，可以授予返回的草稿目录写入权限，按原 ID 继续。App 展示正式版本。PRD 按关联模板写入 doc.md。
- 当前兼容工具为首周的 11 项。加页、浏览器扩展、旧库迁移和模型 Key 等后续功能见[开发任务](docs/tickets.md)。

## 验证

运行 `./scripts/test.sh` 执行 Swift 测试。安装后运行 `python3 Tests/stdio_smoke.py`，在临时库中检查真实协议握手、全部首版工具和失败恢复。首批 Airtable 风格规范来自 VoltAgent/awesome-design-md，许可和固定版本来源随风格卡提供。风格预览、表格元素和 PRD 模板为本项目示例。
