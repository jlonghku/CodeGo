# CodeGo

离开电脑后，用 Android 手机继续电脑上 VS Code 里的 AI 编程会话（Claude Code、Codex、Antigravity）。手机与电脑在局域网内直连；不在同一个局域网时，可以经过你自己的中转服务器，内容端到端加密。

## 下载

- Android 安装包：在 [Releases](https://github.com/jlonghku/CodeGo/releases/latest) 下载最新的 `CodeGo-x.y.z.apk`，需要 Android 8.0 及以上。装好之后，App 会自己检查并提示新版本。
- 本仓库里的 [dist/CodeGo.apk](dist/CodeGo.apk) 是同一个安装包的最新版本。

- 电脑端用一条命令安装，也可以用 VS Code 插件安装，见下面两节。

## 安装电脑端

在 Mac 的「终端」里运行：

```sh
curl -fsSL https://raw.githubusercontent.com/jlonghku/CodeGo/main/install.sh | bash
```

它会下载最新版本并核对校验值，装好依赖，设置成登录时自动启动，最后在终端里显示配对二维码：在手机 App 里点「添加电脑」，扫一下就连上了。整个过程不需要 sudo，也不用手动改 VS Code 的设置：装有 Codex 插件时，CodeGo 会自动在用户设置里加上 `chatgpt.cliExecutable`；装有 Claude Code 时，会在 `~/.claude/settings.json` 里加上审批钩子，让电脑上的权限确认也出现在手机上（不需要的话运行 `codego hooks uninstall`）。

CodeGo 和这些助手谁先装都可以：后装的助手，CodeGo 会在半分钟左右自己发现。Codex 插件是在 VS Code 开着时装的话，发现之后重新载入一次窗口。

- 需要 Node.js 22.18 或更高。没有的话，装了 [Homebrew](https://brew.sh/) 的电脑会自动装上；没有 Homebrew 时会提示你先从 [nodejs.org](https://nodejs.org/) 安装，再运行一次上面的命令。
- macOS 可能在电脑上弹出「node 想访问…中的文件」，请点允许，否则助手读不到放在「文稿」「桌面」或网盘里的项目。最近 30 天用过的项目在这些地方时，装好后马上就会问；点错了可以在「系统设置 → 隐私与安全性 → 文件与文件夹」里改。
- 如果提示 `codego` 命令不在 PATH 里，照着它给出的那一行运行一次即可。

| 想做的事 | 命令 |
| --- | --- |
| 再配对一部手机 | `codego pair` |
| 查看运行状态 | `codego status` |
| 更新到最新版本 | `codego update`（重新运行安装命令也可以） |
| 不设置自动启动 | 安装命令末尾的 `bash` 换成 `bash -s -- --no-service`，之后用 `codego start` 手动启动 |
| 提前装好语音输入和语音通话 | 末尾换成 `bash -s -- --with-voice`（约 170 MB；不装的话，第一次用语音时自动下载） |
| 卸载，保留设置和配对 | 末尾换成 `bash -s -- --uninstall` |
| 卸载并删除设置和配对 | 末尾换成 `bash -s -- --uninstall --purge` |

程序装在 `~/.codego`，命令在 `~/.local/bin/codego`。更新和卸载会中断手机上正在进行的任务。

## 用 VS Code 插件安装和设置

不想用终端的话，可以装这个插件：它会装好同一个电脑端，并在状态栏里提供一个控制菜单。电脑端已经装好、正在运行的，插件会直接使用它，不会再装一份。

1. 下载 [codego-vscode.vsix](https://github.com/jlonghku/CodeGo/releases/latest/download/codego-vscode.vsix)。
2. 在 VS Code 的扩展面板右上角「…」里选「从 VSIX 安装…」，选中下载的文件。
3. 点状态栏里的「CodeGo」：可以安装并启动、配对手机、查看状态、设置中转、启动、停止、重启。装好后默认会在登录电脑时自动启动，可以在同一个菜单里关闭。

不在同一个局域网时也想连接，需要一个中转地址（`codego-relay://…`）：在菜单里选「中转」，粘贴进去按回车，能连上才会启用。

插件不会自动更新，新版本请重新下载安装。支持 macOS，暂不支持 Windows。

## 使用条件

- 一台装了 CodeGo 电脑端的 Mac，上面已经装好并登录了要用的 VS Code 插件。
- 手机和电脑在同一个局域网，或同一个 VPN / Tailscale 网络里，或者在电脑端设置了中转服务器。

## 文档

- [docs/PROTOCOL.md](docs/PROTOCOL.md)：手机与电脑端服务之间的通信协议。
