# CodeGo

离开电脑后，用 Android 手机继续电脑上 VS Code 里的 AI 编程会话（Claude Code、Codex、Antigravity）。手机与电脑在局域网内直连；不在同一个局域网时，可以经过你自己的中转服务器，内容端到端加密。

## 下载

- Android 安装包：在 [Releases](https://github.com/jlonghku/CodeGo/releases/latest) 下载最新的 `CodeGo-x.y.z.apk`，需要 Android 8.0 及以上。装好之后，App 会自己检查并提示新版本。
- 本仓库里的 [dist/CodeGo.apk](dist/CodeGo.apk) 是同一个安装包的最新版本。

## 使用条件

- 一台运行着 CodeGo 电脑端服务的 Mac，上面已经装好并登录了要用的 VS Code 插件。
- 手机和电脑在同一个局域网，或同一个 VPN / Tailscale 网络里，或者在电脑端设置了中转服务器。

电脑端服务目前没有在这里发布。

## 文档

- [docs/PROTOCOL.md](docs/PROTOCOL.md)：手机与电脑端服务之间的通信协议。
