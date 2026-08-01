# Claude Desktop / Claude Code 中文语言包

为 Claude Desktop 和 Claude Code 各渠道提供简体中文原生语言包与一键打补丁工具，覆盖 Windows、macOS 和 Linux。

## 支持矩阵

| 渠道 | 支持程度 | 说明 |
| --- | --- | --- |
| Claude Desktop（微软商店 MSIX，Windows） | 完整 | 主进程菜单/弹窗 + Web UI + Claude Code 面板 |
| Claude Desktop（Squirrel / Setup.exe，Windows） | 完整 | 自动定位 `app-*\resources\app.asar` 并重打包 |
| Claude Desktop（macOS） | 完整 | 自动定位 `Claude.app/Contents/Resources/app.asar`，支持 `--resign` |
| VS Code 扩展（Windows/macOS/Linux） | 清单级 | 命令面板、菜单、视图和设置项中文 |
| VS Code WebView（实验性） | 部分 | 替换已收录的高频界面文案，带备份与语法校验 |
| Claude Code CLI（npm / 原生二进制） | 兼容层 | 当前 2.1.x 无官方语言包机制，提供 `claude-zh` 未来兼容启动器 |
| Codespaces / 远程容器 | 视环境 | 在容器内运行 `localize.sh`，自动检测 VS Code 与 CLI 渠道 |

## Windows 快速使用

解压 Release 后，以普通用户运行：

```text
双击 localize-all.bat
```

脚本会自己调用 PowerShell、绕过执行策略、请求一次 UAC 管理员权限，并把执行日志显示在窗口里。失败时窗口会停在当前页面，方便查看原因。

也可以在 PowerShell 中手动执行：

```powershell
powershell -ExecutionPolicy Bypass -File .\localize.ps1 -Channel all
```

回滚直接双击 `restore-all.bat`。

如果 Claude 更新后语言包键位变了，可双击 `update-language-pack.bat`：脚本会自动快照当前版本英文基线、用 `translate.config.json` 中的 DeepSeek 配置增量翻译缺失文案、校验后重新打补丁。

常用参数：

```powershell
# 只补桌面版（会请求一次 UAC）
powershell -ExecutionPolicy Bypass -File .\localize.ps1 -Channel desktop

# 只补 VS Code 扩展
powershell -ExecutionPolicy Bypass -File .\localize.ps1 -Channel vscode

# VS Code 扩展 + 实验性 WebView 文案
powershell -ExecutionPolicy Bypass -File .\localize.ps1 -Channel vscode -ExperimentalWebview

# 查看检测结果但不写入
powershell -ExecutionPolicy Bypass -File .\localize.ps1 -Channel all -DryRun
```

`repatch.ps1` 保留为旧版桌面入口，等价于 `localize.ps1 -Channel desktop`。

## macOS / Linux 快速使用

先安装 Node.js，并在项目目录执行：

```bash
npm install
bash localize.sh --channel all
```

桌面版打补丁后会破坏应用签名，建议追加 `--resign` 做临时签名：

```bash
bash localize.sh --channel desktop --resign
```

其他参数：

```bash
bash localize.sh --channel vscode --experimental-webview
bash localize.sh --channel all --dry-run
bash localize.sh --restore
```

## VS Code 扩展汉化范围

`tools/vscode-nls.js` 会为扩展目录生成 `package.nls.zh-cn.json`，让 VS Code 本地化命令面板、右键菜单、侧边栏标题和设置项。

WebView 内部界面目前没有官方 i18n 接口，`--experimental-webview` 会替换已收录的高频文案，并在修改前备份原文件。扩展更新后会覆盖补丁，重新运行一次即可。

## Claude Code CLI 说明

Claude Code CLI（2.1.x）是单文件二进制，内部没有语言包文件，也不响应 `LANG` / `CLAUDE_CODE_LOCALE`。项目提供 `bin\claude-zh.cmd` 和 `bin/claude-zh` 启动器，设置中文环境变量并转发参数，等官方开放语言机制后可直接生效。

## 回滚

```powershell
powershell -ExecutionPolicy Bypass -File .\localize.ps1 -Channel all -Restore
```

```bash
bash localize.sh --channel all --restore
```

备份保存在 `workspace\backup`，不会提交到 GitHub。

## 项目结构

```text
dist/                            翻译产物
  resources/zh-CN.json           主进程语言包
  i18n/zh-CN.json                Web UI 语言包
  i18n/dynamic/zh-CN.json        动态文案
  i18n/zh-CN.overrides.json      兼容占位
tools/
  translate.js                   批量机翻（OpenAI 兼容接口，支持 DeepSeek）
  validate.js                    语言包校验
  patch-k0.js                    k0 语言白名单补丁
  vscode-nls.js                  VS Code 清单汉化生成器
  vscode-webview-zh.js           WebView 实验补丁
  asar-apply.js                  app.asar 解包/补丁/重打包
  snapshot.ps1                   重新快照英文基线
localize.ps1                     Windows 多渠道脚本
localize.sh                      macOS/Linux 多渠道脚本
bin/claude-zh*                   CLI 兼容启动器
```

## 原理简述

Claude Desktop 文案分为主进程原生文案 `app\resources\{locale}.json` 和 Web UI 文案 `app\resources\ion-dist\i18n\{locale}.json`，应用按系统语言自动加载对应 JSON。官方未提供 `zh-CN`，本项目补齐文件并给 `k0` 语言白名单追加 `zh-CN`，使语言选择器与 locale 校验接受中文。

## 免责声明

本项目是非官方汉化补丁，与 Anthropic 无关。修改安装目录存在被自动更新覆盖、应用自检修复、macOS 签名失效等风险，使用前请自行备份。更新后重新运行对应脚本即可恢复中文。

## License

MIT
