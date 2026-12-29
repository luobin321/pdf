# pdf-tools — Agent Skill：PDF 查找与截图

一个给编码 Agent（OpenCode 等支持 `SKILL.md` 的工具）用的本地 skill：在 PDF 中按关键词定位描述、给出页码/章节、提取文本、渲染页面并裁剪表格/图片截图。

底层用 **Python + PyMuPDF**，通过 `scripts/pdf.cmd` 启动，自动寻找本机带 `pymupdf` 的 Python，无需手工配置。

## 目录

```text
pdf-tools/
├── SKILL.md              # skill 正文（Agent 被触发时读取）
├── README.md
├── scripts/
│   ├── pdf.cmd           # 入口包装（转发参数给 pdf_tool.py）
│   ├── pdf_tool.py       # info / toc / search / text / render
│   ├── find_python.ps1   # 查找可用的 python.exe（含 Doubao 沙箱运行时）
│   └── ps/               # 备用 PowerShell 原生实现（extract.ps1 / render.ps1）
└── examples/             # 示例截图
```

## 依赖

- Windows（`pdf.cmd` 包装为批处理；Python 脚本本身跨平台）
- Python 3 + `pymupdf`：
  ```powershell
  pip install pymupdf
  ```
- 可选：环境变量 `PDF_SKILL_PYTHON` 指向带 pymupdf 的 `python.exe`。

## 常用命令

```powershell
# 文档信息、文本层检查
scripts\pdf.cmd info "D:\path\file.pdf"

# 书签目录
scripts\pdf.cmd toc "D:\path\file.pdf"

# 全页搜索（忽略大小写，多关键词分别统计）
scripts\pdf.cmd search "D:\path\file.pdf" "Instruction Set Table 1" --bbox --context 60

# 读某一页文本（页码从 1 开始）
scripts\pdf.cmd text "D:\path\file.pdf" 19

# 渲染整页
scripts\pdf.cmd render "D:\path\file.pdf" 19 --out pdf_shots\p19.png --dpi 160

# 从标题处截取下方整幅表格/图
scripts\pdf.cmd render "D:\path\file.pdf" 19 --out pdf_shots\table1.png --search "Instruction Set Table 1" --full-width --above 24 --below 440 --dpi 200

# 按坐标裁剪（x0,y0,x1,y1，单位 pt，原点左上）
scripts\pdf.cmd render "D:\path\file.pdf" 19 --out pdf_shots\crop.png --clip 100,110,550,560 --dpi 200
```

## 加载方式

- 把本目录放到 OpenCode 扫描的 skills 目录，例如 `~/.config/opencode/skills/pdf-tools/`；
- 或保留在任意位置，在全局 `opencode.json` 里登记父目录：
  ```jsonc
  {
    "$schema": "https://opencode.ai/config.json",
    "skills": ["D:/1System/3/Scripts"]
  }
  ```
- 之后新会话里说“在 xxx.pdf 里找 xxx 并截图”即可自动触发，也可用 `@pdf-tools` 显式加载。

## 示例

`examples/w25q128bv_instruction_set_table1.png` 是从 `W25Q128BV.PDF` 第 19 页裁出的 7.2.2 Instruction Set Table 1（Erase, Program Instructions）。
