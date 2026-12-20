# antigravity-zh

简单粗暴开启 **Google Antigravity** 官方原生全局简体中文界面（Windows）。

Antigravity 2.42.0+ 本身已经内置了包括 `zh-CN` 在内的 30 份官方语言包（`7311` 条完整文案），只是客户端默认被 `enable-i18n` 实验开关锁住。本工具**不修改 `app.asar`、不修改语言包原文**，直接用三板斧硬核解锁：

## 它干了什么？

1. **提取官方内嵌前端资源**  
   直接从 `%LOCALAPPDATA%\Programs\Antigravity\resources\bin\language_server.exe` 末尾内嵌的 ZIP 中完整解压出官方 `webui`（包含原版 `i18n/zh-CN.json`、`index.html`、`main.js`）到 `%LOCALAPPDATA%\antigravity-zh\webui`。
2. **一刀放行 `enable-i18n` 开关**  
   在解压出来的 `webui/main.js` 中，将读取 `enable-i18n` 实验开关的异步判定函数直接改为 `return!0`，解锁多语言支持与 `Settings → Appearance → Language` 选项。
3. **原生透传包装器注入启动参数**  
   使用 Windows 系统自带 `.NET Framework` 的 `csc.exe` 现场编译一个零依赖的原生包装器替换 `language_server.exe`（原版保留为 `language_server_orig.exe`）：
   - 正常启动时自动注入 `--locale zh-CN` 和 `--web_bundle_path %LOCALAPPDATA%\antigravity-zh\webui`；
   - `--stamp` / `--help` 等探针参数原样透传，完美兼容升级检查与进程通信。

## 使用方法

1. 双击运行 **`install.bat`**（或命令行执行 `powershell -ExecutionPolicy Bypass -File apply-zh.ps1`）。
2. **彻底退出并重启 Antigravity**（确保右下角托盘也退出）。
3. 打开即享官方原版简体中文！以后 Antigravity 版本升级覆盖了 `language_server.exe`，再双击跑一遍 `install.bat` 即可。

## 一键还原

双击运行 **`uninstall.bat`**，会把 `language_server_orig.exe` 原封不动恢复为 `language_server.exe`。
