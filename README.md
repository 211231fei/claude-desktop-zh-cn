# Claude Desktop 原生中文语言包

为微软商店版 Claude Desktop 提供简体中文原生语言包，支持一键打补丁、更新后重打和回滚。

## 特性

- 覆盖主进程菜单/弹窗与 Web UI（含 Claude Code 面板）全部可见文案
- 不修改 `app.asar`，只补齐官方语言包机制缺失的 `zh-CN` 文件
- 自动定位最新 `Claude_*` 安装目录
- 自动提权、备份、打补丁、校验
- 更新被覆盖后重新运行一次即可恢复中文

## 支持版本

- Claude Desktop（微软商店 MSIX 版）
- 当前验证版本：`1.21459.3.0`
- 系统语言需为中文（`zh-CN`），应用会自动加载语言包

## 快速使用

在 Release 下载 zip，解压后以普通用户运行：

```powershell
powershell -ExecutionPolicy Bypass -File .\repatch.ps1
```

脚本会：

1. 请求一次 UAC 管理员权限
2. 自动关闭 Claude
3. 定位 `C:\Program Files\WindowsApps\Claude_*`
4. 备份原文件并复制 `zh-CN` 语言包
5. 补丁语言白名单 `k0`
6. 校验文件完整性

完成后重新打开 Claude 即可看到中文界面。

## 更新后恢复

Claude 自动更新会覆盖语言文件，重新执行：

```powershell
powershell -ExecutionPolicy Bypass -File .\repatch.ps1
```

## 回滚

```powershell
powershell -ExecutionPolicy Bypass -File .\repatch.ps1 -Restore
```

回滚会使用 `workspace\backup` 中最近一次补丁前的原文件。

## 项目结构

```text
dist/
  resources/zh-CN.json             主进程语言包
  i18n/zh-CN.json                  Web UI 语言包
  i18n/dynamic/zh-CN.json          动态文案
  i18n/zh-CN.overrides.json        兼容占位
tools/
  translate.js                     批量机翻（OpenAI 兼容接口）
  validate.js                      语言包校验
  patch-k0.js                      k0 语言白名单补丁
  snapshot.ps1                     重新快照英文基线
  glossary.json                    术语表
repatch.ps1                        一键打补丁/回滚
```

## 维护者：重新翻译

复制配置示例并填写 API：

```powershell
Copy-Item translate.config.example.json translate.config.json
```

配置 DeepSeek 示例：

```json
{
  "baseUrl": "https://api.deepseek.com/v1",
  "apiKey": "sk-...",
  "model": "deepseek-chat"
}
```

生成并校验：

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\snapshot.ps1
node tools/translate.js
node tools/validate.js
```

`translate.config.json` 已被 gitignore，不会提交到仓库。

## 原理简述

Claude Desktop 的文案分为两层：

- 主进程原生文案：`app\resources\{locale}.json`
- Web UI 文案：`app\resources\ion-dist\i18n\{locale}.json`

应用按系统语言自动加载对应 JSON。官方未提供 `zh-CN`，本项目的语言包补齐了这一缺失，并给 `k0` 语言白名单追加 `zh-CN`，使语言选择器与 locale 校验接受中文。

## 免责声明

本项目是非官方汉化补丁，与 Anthropic 无关。修改微软商店安装目录内的文件存在被自动更新覆盖、应用自检修复等风险，使用前请自行备份。商店更新后请重新运行 `repatch.ps1`。

## License

MIT
