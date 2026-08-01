# 项目进度

## v1.0.0 已完成

- 微软商店版 Claude Desktop `1.21459.3.0` 简体中文语言包已生成并验证生效。
- 已开源到 `https://github.com/211231fei/claude-desktop-zh-cn`，Release `v1.0.0`。

## v1.1.0 多渠道与 macOS 适配

- [x] 统一的 Windows 渠道脚本 `localize.ps1`（桌面 MSIX、Squirrel asar、VS Code、CLI）。
- [x] macOS/Linux 脚本 `localize.sh`（桌面 asar、VS Code、CLI；macOS 需实机验证）。
- [x] VS Code 扩展清单汉化 `package.nls.zh-cn.json` 生成器，已应用到本机扩展。
- [x] VS Code WebView 实验性文案补丁（带备份与语法校验），已应用到本机扩展。
- [x] CLI 兼容启动器 `bin/claude-zh`。
- [x] 更新 README、提交并发布 v1.1.0。

## v1.1.1 一键启动与日志

- [x] 新增 `localize-all.bat` / `restore-all.bat`，双击即可运行并绕过 PowerShell 执行策略。
- [x] UAC 提权改为等待完成并回显 `workspace/last-run.log`，不再出现“点了没反应”。
- [x] `repatch.ps1` 同步支持日志回显。

## v1.1.2 隐藏窗口日志兼容

- [x] `Start-Transcript` 失败时不再中断汉化，改为提示后继续执行。

## v1.1.3 新版安装包兼容

- [x] 不再依赖固定文件名 `c6eedc03a-*.js`，改为按内容扫描所有 JS 中的语言白名单数组。
- [x] 找不到白名单时不再整体中断，先完成语言文件复制并给出提示。

## v1.2.0 任意版本自动更新

- [x] 新增 `tools/snapshot-any-version.ps1`，自动快照新版英文基线。
- [x] `translate.js` 自动剔除旧版本多余键，只补新版本缺失键。
- [x] `repatch.ps1` 一次修补所有语言白名单 JS，不再只改第一个。
- [x] 新增 `update-language-pack.bat` 一键“快照 + 翻译 + 校验 + 打补丁”。
- [x] 用 `1.24012.9.0` 实测：已补齐 473/19913/49 键并写入安装目录，三个 JS 白名单均含 `zh-CN`。
