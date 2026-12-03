# 初始风格内容

新建库包含 50 张风格卡，其中网页 24 张、App 18 张、小程序 8 张。[顺序清单](../../Sources/DesignLibrary/Seed/style-order.json)记录 SpaceDesign 1.2.9 图形界面三个分类中的实际卡片次序；每项均使用本库稳定的风格标识。品牌名称用于识别参考风格。

- 48 张卡的中文规范、示例页面和矢量插图由 DesignSpec 编写。每张卡的 `source/README.md` 记录来源。参考 VoltAgent 设计分析时使用固定版本；参考组件库时链接公开项目；其余标明为本项目自有示例。
- Figma 和 Resend 沿用已有的两张卡。其设计规范来自 VoltAgent/awesome-design-md 固定版本，附带原 MIT 许可和独立编写的预览。原版标识 `figma-blocks-web`、`resend-site-web` 分别对应本项目的 `figma`、`resend`。
- 历史示例 [Airtable](../../Examples/styles/airtable) 保存在仓库示例目录。已有本地库里的同名卡会保留。

维护初始卡时，在 `cards.tsv` 修改条目；场景布局、图形和样式分别在 `generate.py`、`artwork.py`、`preview.css`。运行 `python3 scripts/style-seeds/generate.py` 更新 48 张生成的卡，运行 `python3 scripts/style-seeds/generate.py --check` 检查文件是否与输入一致。两个命令均使用 Python 标准库，生成和浏览都能离线完成。两张沿用的卡独立维护。
