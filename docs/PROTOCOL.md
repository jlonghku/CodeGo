# CodeGo 通信协议 v1

手机 App（客户端）与电脑端 `codego` 守护进程（服务端）之间的约定。默认走局域网 IP；设置了中转服务器时也可以从外面连入，见第 5 节。

## 1. 传输与安全

- 服务端监听 `0.0.0.0:47600`（可配置），同一端口提供 **HTTPS** 与 **WSS**。
- 证书为首次启动时生成的自签名证书。客户端不校验主机名和 CA，只校验**证书指纹**：
  `fp` = 服务端叶子证书 DER 的 SHA-256，小写十六进制，64 字符。指纹不符必须断开。
- "短指纹" = `fp` 前 8 位，大写，格式 `XXXX-XXXX`，用于人工比对。
- 除 `/v1/info` 与 `/v1/pair` 外，所有请求都要带 `Authorization: Bearer <token>`。
- mDNS/Bonjour 广播：服务类型 `_codego._tcp`，TXT 记录 `id=<deviceId>` `name=<显示名>` `fp=<fp>` `v=1`。

## 2. 配对

配对码只在有人配对时存在，由下面三种方式之一产生：

- 手机请求（`POST /v1/pair/request`）：电脑弹出窗口，显示手机名、6 位配对码和短指纹。
- 在电脑上双击「CodeGo 配对」：弹出的窗口里还有二维码。
- 在终端运行 `codego pair`：显示二维码、配对码、短指纹与本机局域网 IP。

配对码最长 10 分钟有效，用过即失效；由窗口产生的配对码在窗口关闭时一并失效。其余时间一律拒绝配对。连续输错 5 次，配对码作废并锁定 60 秒。

二维码内容：

```
codego://pair?id=<deviceId>&n=<urlencoded 名称>&h=<ip1>,<ip2>&p=<port>&c=<code>&fp=<fp>[&r=<中转>]
```

`r` 只在电脑设置了中转时出现：`<key>.<secret>@<host>:<port>`，含义见第 5 节。

三种入口：

1. **局域网发现**：NSD 发现 `_codego._tcp`，从 TXT 取 `fp`，请电脑弹出配对窗口，用户比对短指纹并输入配对码。
2. **扫码**：用户先在电脑上打开二维码。指纹来自二维码，全程已认证。
3. **手动输入** IP 与端口：先以"暂不校验"方式 `GET /v1/info` 取得 `fp`，之后与第 1 种相同。

### `GET /v1/info`（免认证）

```json
{ "app": "codego", "v": 1, "deviceId": "…", "name": "我的 MacBook", "os": "macOS 27.3", "fp": "…" }
```

### `POST /v1/pair/request`（免认证）

请电脑弹出配对窗口。请求 `{ "clientId": "<App 安装时生成的 UUID>", "clientName": "Pixel 9" }`

- `200` `{ "shown": true }`：窗口已在屏幕上（同一台手机重复请求、或二维码窗口已开着时，沿用现有窗口）。`false` 表示窗口打不开。
- `403` `{ "error": "outside" }`：请求是从中转进来的，只有局域网里的手机能请电脑弹窗。
- `403` `{ "error": "ignored" }`：电脑上点了「忽略」，10 分钟内不再为这台手机弹窗。
- `429` `{ "error": "locked", "retryAfter": 60 }`：输错次数过多；`{ "error": "busy" }`：10 分钟内弹窗已达 10 次。
- 旧版电脑端没有这个接口，返回 `401`。

### `POST /v1/pair/cancel`（免认证）

手机上取消了配对。请求 `{ "clientId": "…" }`，只会关闭由这个 `clientId` 请求弹出的窗口，总是返回 `200`。

### `POST /v1/pair`（免认证）

请求 `{ "code": "123456", "clientId": "<App 安装时生成的 UUID>", "clientName": "Pixel 9" }`

- `200` `{ "token": "…", "deviceId": "…", "name": "…" }`
- `403` `{ "error": "bad_code" }`：配对码不对、已失效，或此刻没有人在电脑上配对
- `429` `{ "error": "locked", "retryAfter": 60 }`

客户端保存 `{deviceId, name, hosts[], port, token, fp, relay}`。IP 变化时用 NSD 按 `deviceId` 重新定位。

## 3. HTTP 接口（需认证）

| 接口 | 说明 |
| --- | --- |
| `POST /v1/upload?name=<urlencoded 文件名>` | 请求体为原始字节，`Content-Type` 为文件 MIME，上限 50 MB。返回 `{ "id", "name", "mime", "size" }`，`id` 用于 `session.send` 的 `attachments`。 |
| `POST /v1/transcribe?lang=<语言标签或 auto>` | 语音输入的后备方式：实时连接（见 4.4）用不了时，把整段录音一次性上传。请求体为一段 16 kHz 单声道 16 位 PCM 的 WAV 录音（上限 16 MB），由电脑在本地转写。返回 `{ "text" }`，没有听到人声时 `text` 为空串；电脑上没有语音识别时返回 503 `{ "error": "unavailable", "message" }`。 |
| `GET /v1/blob/<blobId>` | 取回附件原始字节（消息里带 `blobId` 的附件）。 |
| `GET /v1/export?sessionId=<id>&format=md\|json` | 下载完整上下文。`md` 为 Markdown 文本，`json` 为 `{ session, messages }`（消息不截断）。 |
| `GET /v1/files/<list\|recent\|search\|info\|raw>` | 只读查看会话的项目文件夹，见下。 |
| `POST /v1/files/upload` | 往会话的项目文件夹里放一个新文件，见下。 |
| `POST /v1/files/tree` | 一次读出项目里的很多个文件夹，见下。 |
| `POST /v1/files/rename` | 给项目文件夹里的文件或文件夹改名，见下。 |
| `POST /v1/files/move` | 把项目文件夹里的文件或文件夹移到里面的另一个文件夹，见下。 |
| `POST /v1/files/weigh`、`POST /v1/files/delete` | 删除项目文件夹里的文件和文件夹，见下。 |
| `GET /v1/folders`、`POST /v1/folders` | 新建会话时在电脑上选文件夹，见下。 |

**选文件夹。** `hello` 里的 `device.folders` 为 `true` 时才有。只有文件夹的名字，没有文件；出错时和「项目文件」一样返回 `{ "error", "message" }`。

- `GET /v1/folders`：从哪里开始找。返回 `{ places[] }`，每项 `{ name, path, kind }`，`kind` 是 `home`（主目录）、`folder`（桌面、文稿、下载）、`cloud`（云盘）或 `volume`（其他磁盘）。
- `GET /v1/folders?path=<完整路径>`：这个文件夹里的下一层文件夹。返回 `{ name, path, folders[], partial }`，`folders` 每项 `{ name, path }`；`path` 都已解析软链接。不列隐藏的、依赖文件夹（`node_modules` 等）、应用和媒体资料库。最多列 1000 个，还有更多时 `partial` 为 `true`。
- `POST /v1/folders?path=<完整路径>&name=<名字>`：在里面新建一个文件夹，返回它的 `{ name, path }`。名字不合适时返回 400 `bad_name`，已有同名的时返回 409 `exists`。

**项目文件。** 这几个接口都要带 `sessionId`，范围是这个会话的 `cwd`；`path` 相对于它。解析软链接之后落在文件夹外面的路径一律返回 403 `outside`；`cwd` 是用户主目录或其上级时返回 403 `too_wide`。
出错时返回 `{ "error", "message" }`，`message` 可以直接显示；404 而没有 `message` 说明电脑端版本太旧，没有这组接口。

- `list?path=&offset=0&limit=200&sort=name|time&hidden=0|1`：一层文件夹，文件夹在前。返回 `{ path, entries[], total, hidden }`，`hidden` 是没有列出的隐藏文件和依赖文件夹（`node_modules` 等）的个数。`limit` 上限 500。
- `recent?limit=60`：整个项目里最近修改的文件，新的在前，不含隐藏文件、依赖和构建产物。返回 `{ entries[], partial }`；最多找 4 秒，没找完时 `partial` 为 `true`。
- `search?q=&limit=60`：路径里包含 `q` 中每个词（空格分隔，不分大小写）的文件，文件名就匹配的在前，其次新的在前。返回格式和范围同 `recent`。0.3.9 及更早的电脑端没有这个接口。
- `info?path=`：查一个文件。`path` 可以是助手回复里的写法：绝对路径、`file://` 链接、百分号编码、带行号（`a.ts:12`、`a.ts#L12`），或者只有文件名（取项目里最近修改的同名文件）。返回一个 entry，另有 `mime`、`kind`（`image` | `markdown` | `table` | `text` | `other`）和可缺省的 `line`。
- `raw?path=`：文件的原始字节，支持单段 `Range`。带 `Range` 和 `Accept-Encoding: gzip`、并且这一段不超过 4 MB 时，压得小的会用 gzip 压缩（`Content-Encoding: gzip`），`Content-Range` 按压缩之前算。分几段取时，`ETag` 说明它们是不是同一份内容：`"<文件编号>-<修改时间>"`。

**一次读出很多个文件夹。** `hello` 里的 `device.fileTree` 为 `true` 时才有；`sessionId`、范围和出错时的返回同上。用来全部展开，和刷新展开着的那些文件夹。

- `POST /v1/files/tree`：请求体 `{ "paths": [], "deep": false, "hidden": false }`，空串是项目文件夹本身。`deep` 为 `true` 时连同里面的所有文件夹，一层一层读；软链接、隐藏的、依赖和构建产物的文件夹只列出来，不往里面读，除非它自己就在 `paths` 里。
- 返回 `{ folders[], partial }`，`folders` 每项 `{ path, entries[], total, hidden, next }`，排序同 `list`；每个文件夹最多给 200 项，但里面的文件夹都在，`next` 是下一页的 `offset`，等于 `total` 时没有了。读不出来的那一项是 `{ path, error }`。一共最多约 20000 项、6 秒，超过时最深的几层没有读，`partial` 为 `true`。带 `Accept-Encoding: gzip` 时压缩。

**上传到项目文件夹。** `hello` 里的 `device.uploads` 为 `true` 时才有；`sessionId`、范围和出错时的返回同上。

- `POST /v1/files/upload?path=<文件夹，空为根目录>&name=<文件名>&key=<客户端生成的 id>`：请求体为原始字节，大小不限。返回新文件的 entry，`name` 是它在电脑上的名字：已有同名的时，名字后面加上 ` (2)`、` (3)`……，不改动原来的文件；不能用的字符换成 `_`。
- 应带 `Expect: 100-continue`：电脑先检查能不能收，能收才回 `100`，客户端这时再发内容；不能收时直接返回原因，例如 507 `no_space`（磁盘空间不够）、404 `not_found`（文件夹不在了）、403 `denied`。
- 收完整了才出现在项目里。重传时 `key` 不变：其实已经收完、只是答复没有送到的，直接返回上次的 entry，不会多出一份。90 秒没有收到新的内容时，电脑断开连接。

**分段上传。** `hello` 里的 `device.uploadPieces` 为 `true` 时，`/v1/files/upload` 和 `/v1/upload` 都可以把一个文件切成几段，用几条连接同时传，先后不限：

- 每段一个请求，`key` 相同，另带 `at=<这一段从文件的第几个字节开始>`；最后一段带 `last=1`。`/v1/files/upload` 可以再带 `size=<整个文件的大小>`，用来检查磁盘空间；`/v1/upload` 的文件类型改用 `mime=` 给出。
- 请求体可以用 gzip 压缩，带 `Content-Encoding: gzip`；`at` 按压缩之前算。
- 还没收齐时返回 `{ "arrival": "<id>" }`，收齐的那一次返回和整个上传时一样的结果。`arrival` 和之前的不同，说明电脑上已经没有之前收到的各段了（重新启动过，或者停了一个小时以上），要从头补。
- 断了只需重传没有得到答复的那几段；同一段传两次没有关系。

**改名。** `hello` 里的 `device.fileRename` 为 `true` 时才有；`sessionId`、范围和出错时的返回同上。

- `POST /v1/files/rename`：请求体 `{ "path", "name" }`，文件和文件夹都行，留在原来的文件夹里；返回改名后的 entry。已有同名的时返回 409 `exists`，不改动任何东西（只改大小写可以）；名字不能用时返回 400 `bad_name`；项目文件夹本身返回 403 `root`。软链接只改链接本身。

**移动。** `hello` 里的 `device.fileMove` 为 `true` 时才有；`sessionId`、范围和出错时的返回同上。

- `POST /v1/files/move`：请求体 `{ "path", "folder" }`，把 `path` 移到 `folder` 里，名字不变，文件和文件夹都行；`folder` 是空串时移到项目文件夹的最外层。返回移过去以后的 entry；本来就在那里时什么也不做，同样返回 entry。那里已有同名的时返回 409 `exists`，不改动任何东西；放进自己里面返回 400 `into_itself`；项目文件夹本身返回 403 `root`；那个文件夹在另一个磁盘上时返回 409 `other_disk`。软链接只移链接本身。

**删除项目文件。** `hello` 里的 `device.fileDelete` 为 `true` 时才有；`sessionId`、范围和出错时的返回同上。两个接口的请求体都是 `{ "paths": [] }`，1 到 500 个相对路径，文件和文件夹都行；已经包含在另一个里面的不重复算。其中有一个不在项目里（403 `outside`），或者是项目文件夹本身（403 `root`），就一个也不删。

- `POST /v1/files/weigh`：删除之前看看有多少，不改动任何东西。返回 `{ files, partial, synced }`：`files` 是其中的文件夹里一共有多少个文件，包括隐藏的；最多数 3 秒，没数完时 `partial` 为 `true`；`synced` 为 `true` 说明项目在云盘里，其他电脑上的也会跟着删除。
- `POST /v1/files/delete`：放进电脑的废纸篓。软链接只删链接本身。返回 `{ deleted[], kept[] }`：`deleted` 是已经不在了的路径，包括本来就没有的；`kept` 每项 `{ path, message }`，是没有删掉的和原因，例如所在的磁盘没有废纸篓。

entry 为 `{ "name", "path", "dir", "size", "mtime", "cloud" }`；`cloud` 可缺省，为 `true` 时文件只在云盘上，读取时电脑要先下载。

## 4. WebSocket

`wss://<host>:<port>/v1/ws`，握手时带 `Authorization: Bearer <token>`。认证失败以关闭码 `4401` 断开。
每帧是一个 JSON 对象，字段 `t` 为类型。服务端每 30 秒发 WS ping。
客户端支持时启用 `permessage-deflate` 压缩：`stream` 每次都带累计全文，压缩之后只比新增的部分多一点。语音和通话的连接不压缩。

### 4.1 数据结构

**Session**

```jsonc
{
  "id": "claude:0b1c…",          // "<agent>:<nativeId>"
  "agent": "claude",             // "claude" | "codex" | "antigravity"
  "nativeId": "0b1c…",
  "title": "修复登录超时",
  "cwd": "/Users/me/proj/app",
  "project": "app",              // cwd 的最后一段
  "status": "idle",              // "idle" | "running" | "waiting"(等待审批/回答) | "error"
  "onlyAgents": true,            // 可选：自己的一轮已经结束，status 是 running / waiting 只是因为还有子 Agent（包括叫来的别家助手）没做完。这时发送指令直接开始新的一轮，session.interrupt 停掉这些子 Agent
  "updatedAt": 1798181791289,    // 毫秒：上一轮结束的时刻（完成、出错或被中断）。列表按它排序；一轮进行中、或只是在电脑上打开会话时都不变
  "preview": "最后一条消息的摘要",
  "origin": "vscode",            // "vscode" | "cli" | "desktop" | "codego" | "unknown"
  "live": true,                  // 空闲时：是否正开在电脑上的某个窗口/终端里（不含守护进程自己）；运行中恒为 true
  "driver": "none",              // "none" | "codego"(本守护进程在驱动) | "external"(电脑上的 IDE 在驱动)
  "fromPhone": false,            // 上一轮（或正在进行的这一轮）是否由手机发起；客户端只把手机发起的算作未读，电脑上做的默认已看过。旧版服务端没有这一项，客户端按 true 处理
  "queued": 0,                   // 已排队、尚未送达的手机指令数
  "settings": { "mode": "auto" },// 在手机上为这个会话选过的 model / effort / mode。没选过模型时 model 为空串（effort 没选过时也是），表示沿用会话自己上次用的；其余没选过的字段不出现，沿用助手的默认
  "usedModel": "Opus 5.6",       // 最近一次实际使用的模型名，未知时为空串
  "usedEffort": "超高"            // 最近一次实际使用的思考强度（显示名），未知时为空串
}
```

**AgentOptions**：一个助手可选的模型与权限模式，放在 `agents[].options` 里。旧版服务端没有这一项，客户端此时不显示选择器。

```jsonc
{
  "models": [                    // 第一项的 id 为空串，表示"默认：交给助手自己决定"；读取失败时为空数组
    { "id": "opus", "name": "Opus 5.6", "description": "…",
      "efforts": [ { "id": "high", "name": "高" } ],   // 可选的思考强度，可能为空
      "defaultEffort": "high",   // 可缺省：选了模型但没选强度时使用；第一项（默认）上是电脑当前设置的强度
      "more": true }             // 可缺省：不常用的模型，建议折叠
  ],
  "moreLabel": "其他模型",       // 可缺省：折叠起来的那些模型的统称，缺省为「旧版模型」
  "keepsEffort": true,           // 0.3.71 起不再发送，等于 true：没选过强度的会话沿用它上次的强度；false 时用会话所用模型的 defaultEffort
  "modes": [
    { "id": "auto", "name": "自动模式", "description": "…",
      "kind": "auto" }           // "ask" | "edits" | "plan" | "auto" | "full"（从不询问，客户端应二次确认）
  ],
  "defaults": { "model": "", "effort": "", "mode": "auto" }  // 新会话在这台电脑上使用的设置；mode 对没单独选过的老会话也有效，没设过时是 auto，助手没有 auto 时是它的询问模式
}
```

实际生效的设置 = 会话的 `settings` 逐字段覆盖 `options.defaults`；已经不在列表里的模型、模式，以及所选模型不支持的强度，都当作没有选过。
`settings.model` 为空串与字段不出现含义不同：前者是沿用会话自己的模型（新会话则是跟随电脑上的设置），后者是沿用 `defaults`。

**SubAgent**：会话里的助手自己派出去干活的一个子 Agent。它们不作为会话出现在 `sessions.list` 里。
会话请来帮忙的另一家助手（用户说「让 Codex 审一下」时）也在其中，带有 `agent`。它的对话同样用 `session.fetch` 加 `agentId` 读取；它要确认的操作以所属会话的 `sessionId` 发出，标题以「Codex 子 Agent · 」这样的前缀开头，`agent` 是它自己；中断或删除所属会话时它一起中断或删除。

```jsonc
{
  "id": "a57c62be…",             // 在所属会话内唯一，用作 session.fetch / message.detail 的 agentId
  "title": "Review the diff",    // 任务名或角色名
  "type": "general-purpose",     // 子 Agent 的种类，可能为空串；有 agent 时是那个助手的名字
  "agent": "codex",              // 可缺省：另一家助手，"claude" | "codex" | "antigravity"；所属会话的助手自己的子 Agent 没有这一项
  "model": "Opus 5.6",           // 显示名，未知时为空串
  "effort": "超高",               // 显示名，未知时为空串
  "status": "running",           // "running" | "done" | "error" | "stopped"（没做完就被停下）
  "startedAt": 1798181791289,    // 毫秒，未知时为 0
  "endedAt": 0,                  // 还在运行或未知时为 0
  "preview": "最近说的话或做的事"  // 可能为空串
}
```

**AgentUsage**：一个助手的账号额度，放在 `agents[].usage` 里。还没读到、账号没有额度限制，或服务端是旧版时没有这一项。

```jsonc
{
  "windows": [                   // 各项限额，至少一项；name 以“N 小时”“N 分钟”开头的是短窗口，App 在首页画成内圈，其余画成外圈
    { "name": "5 小时", "used": 42.5,       // 已用百分比，0–100
      "resetsAt": 1798224600000 }           // 恢复时间；0 = 未知或还没开始计
  ],
  "note": "点数余额 28,376",      // 需要单独说一句的情况，可能为空串
  "at": 1798218000000,           // 读取时间
  "account": "3f9c0a52b17de846"  // 账号的代号（散列值，不含邮箱）；同一个账号在每台电脑上都一样，App 据此只显示一次。认不出账号时没有这一项
}
```

**Message**

```jsonc
{
  "id": "…",                     // 会话内稳定；同 id 再次出现表示更新
  "seq": 12,                     // 会话内顺序，从 0 递增
  "ts": 1798181791289,          // 毫秒；0 表示助手没有提供时间（不要显示）
  "role": "user",                // "user" | "assistant" | "system"
  "kind": "text",                // "text" | "thinking" | "tool" | "notice"
  "text": "Markdown 正文",       // kind=tool 时可省略
  "tool": {                      // 仅 kind=tool
    "name": "Bash",
    "title": "npm test",         // 一行摘要
    "input": "…",                // 命令 / diff / 参数
    "output": "…",
    "status": "ok",              // "running" | "ok" | "error" | "declined"
    "truncated": false           // true 时可用 message.detail 取全文
  },
  "attachments": [ { "name": "a.png", "mime": "image/png", "blobId": "…" } ]  // blobId 可缺省
}
```

列表与推送里的 `text` 截断到 100 000 字符，`tool.input`、`tool.output` 各自截断到 8000 字符。
被截断时消息顶层的 `truncated` 与 `tool.truncated` 为 `true`，可用 `message.detail` 取全文。

`attachments[].mime` 可能是通配形式（如 `image/*`）。手机上传、但助手不能直接内嵌的文件
（非图片）在历史里同样以 `attachments` 出现，`blobId` 即上传 id。

**Approval**

```jsonc
{
  "id": "…",
  "sessionId": "claude:0b1c…",
  "agent": "claude",
  "kind": "command",             // "command" | "edit" | "tool" | "question"
  "title": "Bash",
  "detail": "rm -rf node_modules",
  "options": ["allow", "allow_always", "deny"],
  "ts": 1798181791289
}
```

### 4.2 服务端 → 客户端推送

| `t` | 字段 | 说明 |
| --- | --- | --- |
| `hello` | `device{id,name,os,version,general,folders,deleteLater,uploads,uploadPieces,fileDelete,fileTree,fileRename,fileMove,update}`, `agents[]`, `approvals[]`, `net`, `serverTime` | 连接成功后的第一帧。`net` 见下一行。`device.general` 是不属于任何项目的会话（通用会话）共用的目录，旧版服务端没有这一项。`device.folders` 为 `true` 时可以用 `/v1/folders` 选文件夹。`device.deleteLater` 为 `true` 时 `sessions.delete` 可以带 `later`。`device.version` 是电脑端的版本号，`device.update` 见 4.3 的「更新电脑端」，旧版服务端都没有。`agents[]` 每项 `{ "id", "name", "available", "version", "detail", "options", "usage" }`。`approvals` 为当前全部待处理审批。服务刚启动、还在首次扫描会话时连上来的客户端，要等扫描结束（最多 20 秒）才会收到这一帧，所以收到 `hello` 之后再请求 `sessions.list` 拿到的就是完整列表。 |
| `net` | `net{hosts[], port, relay}` | 找到这台电脑的所有办法，客户端应记下来供以后重连。`relay` 为 `{ "host", "port", "key", "secret" }`，没有设置中转时为 `null`（客户端应清掉旧的）。电脑上改了中转设置时单独推送一次。 |
| `agents` | `agents[]` | 助手的可用状态、可选模型、默认设置或额度在 `hello` 之后发生了变化（例如某个助手启动得特别慢，或模型列表刚刚读到）。格式同 `hello.agents`。 |
| `update` | `update` | 电脑端自己的更新有了变化，见 4.3 的「更新电脑端」。发给所有连接。 |
| `session.upsert` | `session` | 会话新增或变化，发给所有连接。首次扫描期间不逐条推送。客户端应保证它与 `sessions.list` 的应答按到达顺序生效：应答之后到达的推送比应答里的列表新。 |
| `session.remove` | `sessionId` | 会话被删除，或者等电脑上关掉后就删除。 |
| `msg.upsert` | `sessionId`, `message` | 只发给已 `session.open` 的连接。 |
| `stream` | `sessionId`, `text` | 助手正在生成的临时文本（累计全文）。`text=null` 表示清除。收到同会话 assistant 的 `msg.upsert` 或状态离开 `running` 时也应清除。 |
| `subagents` | `sessionId`, `agents[]` | 这个会话的全部子 Agent（SubAgent，按开始时间排列），每次都是完整列表。`session.open` 之后有子 Agent 时推送一次，之后有变化就再推送；只发给已 `session.open` 的连接。 |
| `approval.request` | `approval` | 发给所有连接。 |
| `approval.resolved` | `approvalId`, `sessionId`, `outcome` | `outcome`: `allow` \| `deny` \| `expired` \| `elsewhere`（已在电脑上处理）。 |
| `notify` | `nid`, `kind`, `sessionId`, `title`, `body`, `ts` | `kind`: `done` \| `error` \| `approval` \| `input`。发给所有连接，由 App 决定是否弹系统通知。 |

### 4.3 客户端 → 服务端请求

请求带数字 `id`，服务端以 `{ "t": "res", "id", "ok": true, … }` 或
`{ "t": "res", "id", "ok": false, "error": { "code", "message" } }` 应答。

| `t` | 请求字段 | 应答字段 |
| --- | --- | --- |
| `sessions.list` | — | `sessions[]` |
| `session.open` | `sessionId`, `limit`(默认 60) | `session`, `messages[]`(最后 `limit` 条), `total`, `approvals[]`；并订阅该会话 |
| `session.fetch` | `sessionId`, 以及 `beforeSeq`+`limit` 或 `all:true`；`agentId`(可选) | `messages[]`, `total`；带 `agentId` 时是那个子 Agent 的对话，请来的另一家助手也一样 |
| `session.close` | `sessionId` | — |
| `session.handover` | `sources[]`, `back`(bool，可选) | `upload`(`id`, `name`, `size`；可能为 `null`), `seen`；见下。旧版服务端返回 `bad_request` |
| `session.prepare` | `sessionId`，或 `agent`+`cwd`+`settings`(可选) | —；见下。旧版服务端返回 `bad_request` |
| `session.send` | `sessionId`, `text`, `attachments[]`(upload id), `fork`(bool，可选), `quit`(`idle` / `anyway`，可选，见下), `key`(可选) | `queued`(bool)；`fork=true` 时另有 `sessionId`(新会话)；`again`(bool，可缺省) |
| `session.new` | `agent`, `cwd`, `text`, `attachments[]`, `settings`(可选), `key`(可选) | `sessionId`；`again`(bool，可缺省) |
| `session.configure` | `sessionId`, `settings`(只含要改的 `model` / `effort` / `mode`) | `session`, `live`(bool)：`false` 表示正在运行的这一轮不受影响，从下一轮开始生效 |
| `agent.configure` | `agent`, `settings`(同上) | `agents[]`；修改这个助手在这台电脑上的默认设置。`kind=full` 的模式不能设为默认，返回 `bad_request` |
| `device.wake` | — | —；有人正看着手机，见下。旧版服务端返回 `bad_request` |
| `usage.refresh` | — | —；重新读取各助手的额度，结果以 `agents` 推送给所有连接。距上次读取不到 1 分钟时不会再读。旧版服务端返回 `bad_request` |
| `update.check` | — | `update`；立刻看有没有新版本，不安装。见下 |
| `update.start` | `now`(bool，可选) | `update`；开始更新，马上应答，进度以 `update` 推送。见下 |
| `session.interrupt` | `sessionId` | — |
| `sessions.delete` | `sessionIds[]`, `later`(bool，可选) | `deleted[]`(会话 id), `later[]`(会话 id), `kept[]`；见下。旧版服务端返回 `bad_request` |
| `approval.respond` | `approvalId`, `decision`(`allow`\|`allow_always`\|`deny`), `note` | — |
| `message.detail` | `sessionId`, `messageId`, `agentId`(可选，消息属于某个子 Agent 时) | `message`(不截断) |

`session.send` 的语义：

- 会话空闲：立即开始新一轮。
- 本守护进程正在驱动的一轮进行中：作为**追加指令**送入（Codex 用 `turn/steer`，Claude 进入输入队列并在下一个工具边界生效，Antigravity 在当前这一步做完后读到）。助手这时收不了的先留着，`session.queued` 是留着的条数，能收了或者这一轮结束了就自动送达。
- 电脑上的 IDE 正在驱动：Claude Code 和 Antigravity 的窗口，守护进程连得上时，同样送进正在跑的一轮；其余情况排队，`queued=true`，等电脑上这一轮结束后自动发送。

**通用会话。** `session.new` 的 `cwd` 为空，或者等于 `hello` 里的 `device.general` 时，会话在这个共用目录里开始，目录不存在就先建好；
这些会话的 `project` 是「通用会话」。旧版服务端遇到空的 `cwd` 返回 `bad_request`。

**换助手接着做（`session.handover`）。** 把 `sources` 这几个会话里的对话整理成一个附件，客户端用得到的 `upload.id` 把它随下一条指令交给接着做的助手。
`sources` 每项为 `{ "sessionId", "known", "seenAt", "endings" }`：对方已经看过它的前 `known` 轮，和 `seenAt`（毫秒）之前的内容；`endings` 是第几轮在什么时刻做完（`{ "3": 1767196800000 }`），
给没有时间的消息排先后用。后三项都可以不带。`back=true` 表示对方以前做过这件事。应答的 `seen` 是 `{ "<sessionId>": { "turns", "at" } }`，即看完之后看到了哪里，下次作为 `known` 和 `seenAt` 带回来；
没有对方没看过的内容时 `upload` 为 `null`。附件是用户说的话和助手的答复，按先后排成一条线，长度控制在助手一次能读完；最后一轮没有做完时，也有这一轮执行的步骤。其余的写在电脑上的另一份文件里，附件里有它的路径。

**提前启动（`session.prepare`）。** 用户很快就要在这个会话里（或在这个文件夹里新建的会话里）发指令时可以先发它：助手从启动到能回答要几秒，
电脑马上开始启动，应答不等它完成。不会发给助手任何内容，会话的状态也不变；2 分钟内没有指令就收起来，Codex 的会话在客户端 `session.close` 之后约 10 秒就放开。发不发、成不成都不影响之后的 `session.send` 和 `session.new`；
新建时的 `settings` 和这里给的不同，Claude Code 会重新启动。会话在电脑的窗口里开着时什么也不做。

**叫醒电脑（`device.wake`）。** 睡着的 Mac 隔一阵会自己醒几秒到一分钟，连接可能正是这时建立的，随后它又会睡着。客户端在前台时，收到 `hello` 后和每次回到前台时发一次：
电脑只是半醒时就不再睡回去，屏幕不亮（用电池时会亮约一秒）；本来就醒着时什么也不做。在后台自动重连时不要发。`session.prepare`、`session.send`、`session.new`、`session.interrupt`、`approval.respond` 有同样的作用。

**重试（`key`）。** 没等到应答就断线时，客户端不知道指令有没有送到。`session.send` 和 `session.new` 可以带上客户端自己生成的
唯一编号 `key`，重试时用同一个：服务端 6 小时内收到过的不会再执行，直接给出第一次的结果，并带上 `again=true`。
第一次以错误告终的可以重试。编号只记在内存里，服务端重启后不再认得；不带 `key`（以及旧版服务端）时每次都当作新的指令。

**更新电脑端（`update.check`、`update.start`）。** `hello` 里有 `device.update` 时才能用，否则返回 `unsupported`（不是用安装命令装好、随登录启动的）；旧版服务端返回 `bad_request`。`update` 对象：

- `build`：现在运行的构建。同一个版本号可能发布过不止一次，所以比较它，不比较版本号。
- `latest{version, build}`：可以装、或正在装的新版本；没有这一项就是最新的。客户端连上时，电脑端隔一小时以上会自己再看一次，发现了就推送。
- `state`：`idle`；`installing` 正在下载安装；`waiting` 已装好，等正在运行的任务做完；`restarting` 马上重启，连接随后断开；`failed` 没有成功，原因在 `message`，可以再次 `update.start`。

有任务在运行时默认等它做完；`now=true` 不等，正在 `waiting` 时也可以再发一次来改主意，运行中的任务会被中断。重启后客户端照常重连：`hello` 里的 `build` 变了就是成功；断开前是 `restarting`、`build` 却没有变，说明新版本启动不了，已经自动退回，这个构建不会再提供。

**删除（`sessions.delete`）。** 一次可以删多个，能删的都删掉，每删一个就向所有连接推送 `session.remove`。没有删的列在 `kept` 里，每项为
`{ "sessionId", "code", "message" }`，`code` 为 `running`（正在运行）、`open`（正开在电脑上的窗口或终端里）或 `failed`（出错，`message` 是原因）。
带 `later: true` 时，没在运行、只是在电脑上开着的会话不进 `kept`，而是列在 `later` 里：马上推送 `session.remove`、不再出现在列表里，等电脑上没有窗口开着它了再真正删除（Codex 不允许别的程序动一个开着的会话）。在那之前它又有了新的一轮，就以 `session.upsert` 回到列表里，不再删除；服务端重启后仍然记得。
已经不存在的会话算作删除成功。项目没有单独的删除：把它的会话全部删掉，它就从列表里消失，项目文件夹不受影响。
助手自己的记录一起移走，但都能在电脑上找回：Claude Code 和 Antigravity 的放进废纸篓里的「CodeGo 删除的会话 …」文件夹，里面写明了原来的位置；Codex 的用它自己的归档功能移走。

**会话被占用（`locked`）与分支。** Codex 同一时间只允许一个程序写入同一个会话：会话在电脑上的
VS Code / Codex 窗口里打开着时（`live=true` 且不是本守护进程在驱动），`session.send` 返回错误码
`locked`。此时可以带 `fork: true` 重发同一条内容：守护进程创建一个带完整上下文的分支会话并在其中
开始这一轮，应答里的 `sessionId` 是新会话的 id，客户端应切换到它。
占着会话的是 Mac 上的 ChatGPT（Codex）桌面应用时，错误里还有 `quit`：`{ "app": "ChatGPT", "busy": false }`，`busy` 表示里面还有任务在运行。
这时也可以带 `quit` 重发：守护进程先像按 ⌘Q 那样退出这个应用，再在原会话里开始这一轮。`quit` 为 `"idle"` 时，里面有任务在运行就不退出，
再次返回 `locked`（`busy` 为 `true`）；为 `"anyway"` 时照样退出。应用没有退出（例如在屏幕上等人确认）返回 `failed`，不会强行结束它。Claude Code 与 Antigravity
不会返回 `locked`，对它们使用 `fork` 会得到 `failed`。

### 4.4 实时语音输入

`wss://<host>:<port>/v1/voice?lang=<语言标签或 auto>&sessionId=<会话 id，可选>`，认证方式与 `/v1/ws` 相同。
一条连接对应一次录音，由电脑在本地识别。带上 `sessionId` 时，电脑会从这个会话里取项目名、分支名、文件名等专有名词来提高准确率，并在说话停顿时和定稿之后，请这个会话的助手里最快的模型指出听错的词；不带时用最近用过的助手。

客户端发送：

- 二进制帧：16 kHz 单声道 16 位小端 PCM，边录边发，每帧长度随意。连接建立后即可发送，不必等 `ready`。
- 文本帧 `{ "t": "stop" }`：录音结束，请求定稿。直接断开连接表示放弃。

服务端发送：

| `t` | 字段 | 说明 |
| --- | --- | --- |
| `ready` | — | 模型已加载。 |
| `partial` | `text`, `stable` | 到目前为止的全文（不是增量）。前 `stable` 个字符（UTF-16 单位）基本确定，其余还可能变；之前的文字也可能被更准的结果整体替换。 |
| `final` | `text` | 定稿，没有人声时为空串。不等听错的词检查完。之后可能还有一条 `fix`，所以由服务端关闭连接；客户端不需要改正时可以先断开。 |
| `fix` | `text` | 定稿之后又找到了听错的词：改好的全文，最多一条，一般在一两秒内。客户端只应替换用户没有动过的定稿。旧版客户端收到 `final` 就断开，不受影响。 |
| `error` | `code`, `message` | `unavailable`：电脑上没有语音识别（正在下载，或者用户选择了不装，`message` 里有说明）；`failed`：识别出错，可改用 `/v1/transcribe`。随后关闭连接。 |

20 秒收不到录音时服务端断开连接；录满 10 分钟时视同收到 `stop`。不支持本接口的旧版守护进程会直接断开，客户端应改用 `/v1/transcribe`。

### 4.5 语音通话

`wss://<host>:<port>/v1/call?agent=<助手>&model=<模型 id，空为最快的>&lang=<语言标签或 auto>&voice=<phone|computer>&sessionId=<会话 id，可选>`，认证方式与 `/v1/ws` 相同。一条连接就是一通电话，断开即挂断。断句、识别、提问和把回答切成句子都在电脑上完成。

客户端发送：

- 二进制帧：16 kHz 单声道 16 位小端 PCM。从接通起一直发，只在念回答时停。
- `{ "t": "listen" }`：回答念完了，或用户打断了它，轮到用户说话。
- `{ "t": "model", "agent", "model" }`：换模型接着聊。

服务端发送：

| `t` | 字段 | 说明 |
| --- | --- | --- |
| `model` | `agent`, `model`, `name` | 接电话的模型。 |
| `ready` | — | 识别模型已加载。 |
| `heard` | `text`, `done` | 到目前为止听到的话。`done=true` 表示用户停下来了，正在想怎么回答；在第一个 `say` 之前用户接着说，会再来 `heard`，前后合成一句重新回答。 |
| `say` | `text`，可选 `rate`, `bytes` | 要念出来的一句话。`voice=computer` 时带后两项，紧跟着的二进制帧就是这句话的声音（16 位单声道 PCM）。 |
| `done` | — | 这次回答说完了。客户端念完后发 `listen`。 |
| `listening` | — | 对 `listen` 的确认。发出 `listen` 之后、收到它之前的 `heard`、`say`、`done` 属于上一次回答，应丢弃。 |
| `end` | `message` | 通话结束的原因，随后关闭连接。 |

接通后助手会先打一声招呼（一次普通的回答）。3 分钟没有人说话时服务端挂断。不支持本接口的旧版守护进程会直接断开。

错误码：`unauthorized` `not_found` `agent_unavailable` `bad_request` `locked` `failed`。

## 5. 中转

手机和电脑都主动连到一台中转服务器（TCP，默认端口 47800），由它把两条连接接在一起。接通之后，上面跑的就是第 1 节的 TLS：客户端照样只认电脑的证书指纹，中转服务器只搬运密文。

一台服务器可以有多个密钥，每个密钥是 `key`（8 位十六进制）加 `secret`（32 位十六进制），写成一串就是：

```
codego-relay://<key>:<secret>@<host>[:<port>]
```

`room` 是电脑的 `deviceId`，只在同一个 `key` 内有效。手机拿到的不是 `secret`，而是只能呼叫这一台电脑的
`dialSecret = hex(HMAC-SHA256(secret, "dial " + room))` 的前 32 位；二维码的 `r` 和 `net.relay` 里的 `secret` 都是它。

每条连接的开头是几行 ASCII 文本，以 `\n` 结尾，每行不超过 512 字节：

1. 服务器：`codego-relay 1 <nonce>`，`nonce` 为 32 位十六进制，每条连接不同。
2. 客户端说明身份，10 秒内必须发出。`mac` 是 HMAC-SHA256 的十六进制：

| 谁 | 发送 | `mac` 的密钥和内容 |
| --- | --- | --- |
| 电脑，常驻连接 | `host <key> <room> <mac>` | `secret`，`host <nonce> <room>` |
| 手机，呼叫电脑 | `dial <key> <room> <mac>` | `dialSecret`，`dial <nonce> <room>` |
| 电脑，接听呼叫 | `accept <key> <room> <call> <mac>` | `secret`，`accept <nonce> <room> <call>` |

3. 服务器：`ok`，或 `err <原因>` 后断开。原因：`auth`（密钥不对或已停用）、`offline`（电脑不在线或 10 秒内没有接听）、`busy`（连接数已满）、`gone`（呼叫已取消）、`proto`（格式不对）。

`dial` 与 `accept` 在 `ok` 之后就是原始字节流，紧接着的第一个字节属于 TLS，读取前面几行时不能多读。任意一方断开，另一方随之断开。

电脑的常驻连接上，服务器继续发送：

- `open <call>`：有手机呼叫。电脑另开一条连接，用 `accept` 接听。
- `ping`：每 20 秒一次，电脑回 `pong`；50 秒没有回应视为离线。

同一个 `key` 与 `room` 再次以 `host` 连入时，新连接取代旧连接。
