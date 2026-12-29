---
name: PDF Locate & Screenshot
description: 在 PDF 里查找资料、定位关键词/章节/页码、提取单页文本、渲染整页或裁剪局部截图（数据手册的表格、图表、指令表等）。基于 Python + PyMuPDF，用本目录的 pdf.cmd 调用；适用 Windows。
---

# PDF 查找与截图（pdf-tools）

用于“在某份 PDF 里找描述、告诉我第几页、把某个表/图截给我”这类任务。
全部脚本在 `scripts/` 下，路径相对本目录（SKILL.md 所在目录）。

## 调用方式

统一通过 `scripts\pdf.cmd` 调用（它自动找带 PyMuPDF 的 python，并避开 PowerShell 执行策略 / 参数解析问题）：

```powershell
& "<skill_dir>\scripts\pdf.cmd" <子命令> <参数...>
```

- 在 OpenCode 的 shell 工具里直接用 `& '完整路径\scripts\pdf.cmd' ...`。
- 一律使用**长选项**（`--out`、`--dpi`、`--search` …），不要用 `-o` 之类短选项。
- 日期/版本较新的 PyMuPDF 导入名是 `pymupdf`；脚本已兼容 `fitz`。
- 输出 PNG 放到**当前工作目录**下的 `pdf_shots\`（如 `pdf_shots\xxx_p19.png`），不要写进 skill 目录。

## 标准流程

1. **看文档结构/文本层**（可选但推荐，一次就够）：
   ```
   pdf.cmd info "<pdf>"
   ```
   输出页数、书签数量、平均每页文本字符数。若显示 `text layer: little/none`，说明是扫描版，跳到第 5 步。

2. **定位描述**（先搜关键词，再结合 `toc` 的书签页码）：
   ```
   pdf.cmd search "<pdf>" "关键词1" "关键词2" --context 60 --bbox
   pdf.cmd toc "<pdf>" --depth 3
   ```
   - 默认忽略大小写；多个词之间允许跨空格/换行匹配；支持 `--regex`、`--case`、`--max N`。
   - 输出 `p.19: ...上下文...`（页码从 1 开始，即 PDF 阅读器页码），`--bbox` 额外给出首个命中框坐标。
   - 搜不到时换同义词/缩写/更短的词组；数据手册里的描述常出现在表格和 Figure 标题中。

3. **需要看原文细节**：`text` 取某页文字：
   ```
   pdf.cmd text "<pdf>" 19 --max-chars 6000
   ```

4. **渲染 / 截图**：
   - 整页：`pdf.cmd render "<pdf>" 19 --out pdf_shots\p19.png --dpi 160`
   - 按标题截取下方区域（表格/图，最常用）：
     ```
     pdf.cmd render "<pdf>" 19 --out pdf_shots\table1.png --search "Instruction Set Table 1" --full-width --above 24 --below 440 --dpi 200
     ```
     `--search` 取该页首个命中的文字框，`--full-width` 横向铺满整页，`--above/--below` 上下延伸（单位 pt，页高通常 792）。
   - 精确裁剪（先 `search --bbox` 看坐标）：
     ```
     pdf.cmd render "<pdf>" 19 --out pdf_shots\crop.png --clip 100,110,550,560 --dpi 200
     ```
   - 默认 dpi=200 已足够看清数据手册小字；文字很小或图很密时提到 300。

5. **扫描版 / 无文本层**：`text`、`search` 会提示无文本层。此时先整页渲染成 PNG（可多页、多张），用 `read` 工具查看图片找位置，再按 `--clip` 裁剪；如实告诉用户该 PDF 无文本层，无法直接关键词搜索。

6. **展示给用户**：用 `browser.preview({ path: "<裁剪后的 PNG 绝对路径>" })` 把图显示在 Review 面板；同时告诉用户：
   - 定位结果：**页码 + 章节号/标题**（页脚印刷页码可与 PDF 页码不同，两者都提一下更稳），必要时附原文引用；
   - 并说明图片保存路径。

## 注意

- 页码一律用 **1-based**（用户看到的 PDF 页码与 `render`/`text`/`search` 输出一致）。
- 裁剪前最好先用 `read` 看一眼生成的 PNG，确认没切掉标题或表格（几秒钟，避免返还错误的图）。
- 大文档（几百上千页）`search` 也很快；`--max` 默认 40，避免输出过长。
- 不依赖 Python 之外的任何工具；若提示找不到 Python，安装 Python 3 后 `pip install pymupdf`，或把 `PDF_SKILL_PYTHON` 设为带 pymupdf 的 `python.exe`。
- `scripts/ps/` 是备用 PowerShell 原生实现（仅 Windows，依赖 WinRT），仅在 Python 不可用时使用：`extract.ps1` 提取全文、`render.ps1` 渲染整页。
