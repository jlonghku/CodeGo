# CodeGo

离开电脑后，用 Android 手机继续电脑上 VS Code 里的 AI 编程会话（Claude Code、Codex、Antigravity）。手机与电脑在局域网内直连；不在同一个局域网时，可以经过你自己的中转服务器，内容端到端加密。

## 下载

- Android 安装包：在 [Releases](https://github.com/jlonghku/CodeGo/releases/latest) 下载最新的 `CodeGo-x.y.z.apk`，需要 Android 8.0 及以上。装好之后，App 会自己检查并提示新版本。
- 本仓库里的 [dist/CodeGo.apk](dist/CodeGo.apk) 是同一个安装包的最新版本。

- 电脑端用一条命令安装，见下一节。

## 安装电脑端

在 Mac 的「终端」里运行：

```sh
curl -fsSL https://raw.githubusercontent.com/jlonghku/CodeGo/main/install.sh | bash
```

它会下载最新版本并核对校验值，装好依赖，设置成登录时自动启动，最后在终端里显示配对二维码：在手机 App 里点「添加电脑」，扫一下就连上了。整个过程不需要 sudo，也不用手动改 VS Code 的设置（装有 Codex 插件时，CodeGo 第一次启动会自动在用户设置里加上 `chatgpt.cliExecutable`）。

- 需要 Node.js 22.18 或更高。没有的话，装了 [Homebrew](https://brew.sh/) 的电脑会自动装上；没有 Homebrew 时会提示你先从 [nodejs.org](https://nodejs.org/) 安装，再运行一次上面的命令。
- 如果 macOS 弹出「node 想访问…中的文件」，请点允许，否则助手读不到放在「文稿」「桌面」或网盘里的项目。
- 如果提示 `codego` 命令不在 PATH 里，照着它给出的那一行运行一次即可。

| 想做的事 | 命令 |
| --- | --- |
| 再配对一部手机 | `codego pair` |
| 查看运行状态 | `codego status` |
| 更新到最新版本 | `codego update`（重新运行安装命令也可以） |
| 不设置自动启动 | 安装命令末尾的 `bash` 换成 `bash -s -- --no-service`，之后用 `codego start` 手动启动 |
| 同时装好语音输入和语音通话 | 末尾换成 `bash -s -- --with-voice`（需要 Homebrew，模型约 580 MB） |
| 卸载，保留设置和配对 | 末尾换成 `bash -s -- --uninstall` |
| 卸载并删除设置和配对 | 末尾换成 `bash -s -- --uninstall --purge` |

程序装在 `~/.codego`，命令在 `~/.local/bin/codego`。更新和卸载会中断手机上正在进行的任务。

## 使用条件

- 一台装了 CodeGo 电脑端的 Mac，上面已经装好并登录了要用的 VS Code 插件。
- 手机和电脑在同一个局域网，或同一个 VPN / Tailscale 网络里，或者在电脑端设置了中转服务器。

## 文档

- [docs/PROTOCOL.md](docs/PROTOCOL.md)：手机与电脑端服务之间的通信协议。
