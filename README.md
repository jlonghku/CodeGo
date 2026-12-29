# CodeGo

离开电脑后，用 Android 手机继续电脑上 VS Code 或终端里的 AI 编程会话（Claude Code、Codex、Antigravity）。手机与电脑在局域网内直连；不在同一个局域网时，可以经过你自己的中转服务器，内容端到端加密。

## 下载

手机和电脑各装一个。安装包都在 [Releases](https://github.com/jlonghku/CodeGo/releases/latest) 里，只保留最近几个版本。

| 装在哪里 | 怎么装 |
| --- | --- |
| 手机 | 在 [最新的 Release](https://github.com/jlonghku/CodeGo/releases/latest) 下载 `CodeGo-x.y.z.apk`，需要 Android 8.0 及以上。装好之后，App 会自己检查并提示新版本 |
| 电脑，用 VS Code 插件 | 下载 [codego-vscode.vsix](https://github.com/jlonghku/CodeGo/releases/latest/download/codego-vscode.vsix)，见「[用 VS Code 插件安装和设置](#用-vs-code-插件安装和设置)」 |
| 电脑，用终端 | 运行一条命令，见「[安装电脑端](#安装电脑端)」 |

电脑上的两种方式装的是同一个程序，选一种就行。Release 里的 `codego-daemon` 两个文件由它们自动下载，不用手动下。

## 安装电脑端

在 Mac 的「终端」里运行：

```sh
curl -fsSL https://raw.githubusercontent.com/jlonghku/CodeGo/main/install.sh | bash
```

它会下载最新版本并核对校验值，装好依赖，设置成登录时自动启动，最后在终端里显示配对二维码：在手机 App 里点「添加电脑」，扫一下就连上了。整个过程不需要 sudo，也不用手动改 VS Code 的设置：装有 Codex 插件时，CodeGo 会自动在用户设置里加上 `chatgpt.cliExecutable`；装有 Claude Code 时，会在 `~/.claude/settings.json` 里加上审批钩子，让电脑上的权限确认也出现在手机上（不需要的话运行 `codego hooks uninstall`）。

没有 VS Code 也可以用：装助手的官方命令行版并登录就行，安装时会列出这台电脑上装了哪些、有没有登录、没装的怎么装（之后运行 `codego assistants` 也能看）。

CodeGo 和这些助手谁先装都可以：后装的助手，CodeGo 会在半分钟左右自己发现。助手要在电脑上登录之后才能用，没登录时手机上会显示「不可用」并写明怎么登录；登录后一两分钟会自动认出来（Antigravity 在没有手机连着时，最多十分钟左右）。Codex 插件是在 VS Code 开着时装的话，发现之后重新载入一次窗口。

- 不用先装 Node.js：在 Mac 上会自带一份官网的（约 60 MB，只给 CodeGo 用）。下载不成时改用电脑上已有的，需要 22.18 或更高。
- 装好后电脑上会接连弹出几个「CodeGo」的询问（「文稿」「桌面」「下载」、网盘、移动硬盘、本地网络），请都点「允许」。只问这一次，以后更新也不会再问，人不在电脑前时手机上的操作就不会被它卡住。点了「不允许」的，可以在「系统设置 → 隐私与安全性 → 文件与文件夹」里改。
- 如果提示 `codego` 命令不在 PATH 里，照着它给出的那一行运行一次即可。

| 想做的事 | 命令 |
| --- | --- |
| 再配对一部手机 | `codego pair` |
| 查看运行状态 | `codego status` |
| 查看装了哪些 AI 助手，没装的怎么装 | `codego assistants` |
| 更新到最新版本 | 会自动更新，见下。想马上更新，运行 `codego update`（重新运行安装命令也可以） |
| 不要自动更新 | `touch ~/.codego/no-auto-update`；用 VS Code 插件的，在菜单里关闭「自动更新」 |
| 不设置自动启动 | 安装命令末尾的 `bash` 换成 `bash -s -- --no-service`，之后用 `codego start` 手动启动 |
| 不装本地语音识别（约 170 MB，默认会装） | 末尾换成 `bash -s -- --no-voice`；已经装了的，运行 `codego voice remove`。之后语音输入可以在 App 的设置里改用「手机系统识别」，语音通话用不了；想再装，运行 `codego voice install` |
| 卸载，保留设置和配对 | 末尾换成 `bash -s -- --uninstall` |
| 卸载并删除设置和配对 | 末尾换成 `bash -s -- --uninstall --purge` |

程序装在 `~/.codego`，命令在 `~/.local/bin/codego`。手动更新和卸载会中断手机上正在进行的任务。

电脑端从 0.3.57 起会自动更新（需要设置了登录时自动启动）：每隔几小时看一次有没有新版本，等手机和电脑上都没有任务在运行时才装好并重启。只换程序本身（约 1 MB），语音识别、设置和配对都不动；新版本启动不了时，会自动退回上一个版本。

## 用 VS Code 插件安装和设置

不想用终端的话，可以装这个插件：它会装好同一个电脑端，并在状态栏里提供一个控制菜单。电脑端已经装好、正在运行的，插件会直接使用它，不会再装一份。

1. 下载 [codego-vscode.vsix](https://github.com/jlonghku/CodeGo/releases/latest/download/codego-vscode.vsix)。
2. 在 VS Code 的扩展面板右上角「…」里选「从 VSIX 安装…」，选中下载的文件。
3. 插件会自动装好并启动电脑端，右下角有进度，不想装可以取消。随后在后台下载本地语音识别（约 170 MB，可选，同样可以取消）。
4. 点状态栏里的「CodeGo」：可以配对手机、查看状态、设置中转、开关本地语音识别、启动、停止、重启、更新。装好后默认会在登录电脑时自动启动，可以在同一个菜单里关闭。

不在同一个局域网时也想连接，需要一个中转地址（`codego-relay://…`）：在菜单里选「中转」，粘贴进去按回车，能连上才会启用。

菜单里的「更新」会把电脑端和插件一起更新到最新版本；平时两者也会自动更新（插件 0.3.29 起，电脑端 0.3.57 起，可以在菜单里关闭），插件比 0.3.29 更早的，请重新下载安装一次。支持 macOS，暂不支持 Windows。

## 使用条件

- 一台装了 CodeGo 电脑端的 Mac，上面已经装好并登录了要用的助手（VS Code 插件或官方命令行版，至少一家）。
- 手机和电脑在同一个局域网，或同一个 VPN / Tailscale 网络里，或者在电脑端设置了中转服务器。

## 文档

- [docs/PROTOCOL.md](docs/PROTOCOL.md)：手机与电脑端服务之间的通信协议。
