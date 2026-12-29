#!/bin/bash
# 安装或更新 CodeGo 电脑端：
#
#   curl -fsSL https://raw.githubusercontent.com/jlonghku/CodeGo/main/install.sh | bash
#
# 带选项时：curl -fsSL …/install.sh | bash -s -- --with-voice
#
#   --no-service   只安装，不设置登录时自动启动
#   --no-voice     不装本地语音识别（约 170 MB，默认会装）：语音输入改用手机系统识别，不能语音通话
#   --with-voice   以前选过不装，现在要装
#   --uninstall    卸载程序、codego 命令和登录服务；保留设置和配对
#   --purge        与 --uninstall 一起用：设置、配对、上传的文件和语音模型也删掉
#
# 在 Mac 上会自带一份 Node.js，只给 CodeGo 用，不需要先装，也不影响电脑上已有的。
# 不使用 sudo，只写这几处：~/.codego、~/.local/bin/codego、~/Library/LaunchAgents。
# CodeGo 启动后，还会在 VS Code 的用户设置里加上 chatgpt.cliExecutable（装有 Codex 插件时），
# 在 ~/.claude/settings.json 里加上审批钩子（装有 Claude Code 时）。
#
# 可以用环境变量改变位置：
#   CODEGO_HOME      数据和程序的文件夹（默认 ~/.codego）
#   CODEGO_BIN_DIR   放 codego 命令的文件夹（默认 ~/.local/bin）
#   CODEGO_PACKAGE   安装包的来源：放着 codego-daemon.json 和 codego-daemon.tar.gz 的文件夹或网址
set -euo pipefail

DATA="${CODEGO_HOME:-${HOME:?}/.codego}"
BIN_DIR="${CODEGO_BIN_DIR:-$HOME/.local/bin}"
PACKAGE="${CODEGO_PACKAGE:-https://github.com/jlonghku/CodeGo/releases/latest/download}"
LAUNCHCTL="${CODEGO_LAUNCHCTL:-/bin/launchctl}"
PLIST="$HOME/Library/LaunchAgents/dev.codego.daemon.plist"
MARK="# CodeGo command, made by install.sh"
RERUN="curl -fsSL https://raw.githubusercontent.com/jlonghku/CodeGo/main/install.sh | bash"

say() { printf '%s\n' "$*"; }
step() { printf '\n▸ %s\n' "$*"; }
die() { printf '\n✗ %s\n' "$*" >&2; exit 1; }
quoted() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

# download 选项… 网址。自己重试，不用 curl 的 --retry：macOS 自带的 curl 8.14 加了它之后，遇到 404 也返回成功
download() {
  local try
  for try in 1 2 3; do
    [ "$try" = 1 ] || sleep 2
    curl -fL --connect-timeout 20 "$@" </dev/null && return 0
  done
  return 1
}

# ---- Node.js -------------------------------------------------------------

NODE=
# macOS 按签名和位置记住「允许访问文件夹」的回答。Homebrew 的 Node.js 每更新一次两样都会变，就要重新允许一遍；
# 官网的有开发者签名，放在固定的位置，更新之后仍然有效。所以在 Mac 上自带一份官网的。
NODE_VERSION=26.15.1
NODE_SUM_ARM64=61736b6519adcc3142aba5a7cffe0763cd750f96b58a27ea4c95f109d9fe6515
NODE_SUM_X64=e03baed9ebdf74d98987bff133984d3546458ace517fe6669c6e995ff0c61a32
NODE_URL="${CODEGO_NODE_URL:-https://nodejs.org/dist/v$NODE_VERSION}"
NODE_WORK=

# 键盘和鼠标两分钟没有动过
nobody_here() {
  local idle
  idle="$(ioreg -c IOHIDSystem 2>/dev/null | sed -n 's/.*"HIDIdleTime" = //p' | tail -1)"
  [[ "$idle" =~ ^[0-9]+$ ]] && [ "$idle" -gt 120000000000 ]
}

own_node() {
  local dir="$DATA/node" name sum bar=-sS
  [ "$("$dir/bin/node" -v </dev/null 2>/dev/null || true)" != "v$NODE_VERSION" ] || return 0
  # 第一次换过来时 macOS 会当成新程序重新询问，没有人点「允许」，手机上就读不到项目
  if [ ! -e "$dir" ] && [ -L "$APPS/current" ] && nobody_here; then
    say "现在没有人在电脑前，先沿用原来的 Node.js。回到电脑前运行一次 codego update，就会换成自带的，再把 macOS 的询问都点「允许」。"
    return 0
  fi
  if [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = 1 ]; then
    name="node-v$NODE_VERSION-darwin-arm64" sum="$NODE_SUM_ARM64"
  else
    name="node-v$NODE_VERSION-darwin-x64" sum="$NODE_SUM_X64"
  fi
  step "下载 Node.js ${NODE_VERSION}（约 60 MB，只给 CodeGo 用）"
  [ ! -t 2 ] || bar=--progress-bar
  mkdir -p "$DATA"
  chmod 700 "$DATA"
  NODE_WORK="$(mktemp -d "$DATA/.node.XXXXXX")"
  trap 'rm -rf "${NODE_WORK:?}"' EXIT
  if download "$bar" -o "$NODE_WORK/node.tar.gz" "$NODE_URL/$name.tar.gz" &&
     [ "$(shasum -a 256 "$NODE_WORK/node.tar.gz" | cut -d' ' -f1)" = "$sum" ] &&
     tar -xzf "$NODE_WORK/node.tar.gz" -C "$NODE_WORK" "$name/bin" "$name/lib" "$name/LICENSE" </dev/null &&
     [ "$("$NODE_WORK/$name/bin/node" -v </dev/null 2>/dev/null)" = "v$NODE_VERSION" ]; then
    # macOS 的询问里写的是程序的文件名：叫 CodeGo，才看得出是谁在问。签名在文件里面，改名不影响
    mv "$NODE_WORK/$name/bin/node" "$NODE_WORK/$name/bin/CodeGo"
    ln -s CodeGo "$NODE_WORK/$name/bin/node"
    rm -rf "$dir"
    mv "$NODE_WORK/$name" "$dir"
    CHANGED=1
  else
    say "没有下载成功，这次改用电脑上已有的 Node.js。以后更新它时，macOS 可能会再问一次权限。"
  fi
  rm -rf "$NODE_WORK"
}

# find_node 22.18 → 把找到的第一个够新的 node 放进 NODE
find_node() {
  local file dirs
  IFS=: read -r -a dirs <<<"$PATH"
  for file in "$DATA/node/bin/node" "${dirs[@]/%//node}" /opt/homebrew/bin/node /usr/local/bin/node \
              /opt/homebrew/opt/node@*/bin/node /usr/local/opt/node@*/bin/node \
              "$HOME"/.nvm/versions/node/*/bin/node "$HOME/.volta/bin/node"; do
    [ -x "$file" ] || continue
    if "$file" -e 'const v = (s) => s.split(".").map(Number); const [a, b] = v(process.versions.node), [x, y] = v(process.argv[1]);
                   process.exit(a > x || (a === x && b >= y) ? 0 : 1)' "$1" </dev/null >/dev/null 2>&1; then
      NODE="$file"
      return 0
    fi
  done
  return 1
}

BREW=
find_brew() {
  local file
  for file in "$(command -v brew || true)" /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -n "$file" ] && [ -x "$file" ]; then BREW="$file"; return 0; fi
  done
  return 1
}

need_node() {
  find_node "$1" && return 0
  step "没有找到 Node.js $1 或更高的版本"
  if find_brew; then
    say "用 Homebrew 安装 Node.js…"
    "$BREW" install node </dev/null || die "Homebrew 没有装上 Node.js。请处理上面的问题后重新运行：$RERUN"
    find_node "$1" && return 0
  fi
  die "请先安装 Node.js $1 或更高的版本，再重新运行安装命令。
  · 从 https://nodejs.org/ 下载 LTS 安装包，双击安装；或者
  · 先装 Homebrew（https://brew.sh/），安装命令会用它自动装好 Node.js。
然后运行：$RERUN"
}

# ---- 下载 ----------------------------------------------------------------

fetch() {
  case "$PACKAGE" in
    http://*|https://*) download -sS -o "$2" "$PACKAGE/$1" ;;
    *) cp "$PACKAGE/$1" "$2" ;;
  esac || die "取不到 $PACKAGE/$1"
}

sha256() { "$NODE" -e 'console.log(require("node:crypto").createHash("sha256").update(require("node:fs").readFileSync(process.argv[1])).digest("hex"))' "$1"; }

field() { "$NODE" -e 'console.log(JSON.parse(require("node:fs").readFileSync(process.argv[1], "utf8"))[process.argv[2]] ?? "")' "$1" "$2"; }

# older 0.3.9 0.3.10 → 成立
older() {
  "$NODE" -e 'const [a, b] = process.argv.slice(1).map((s) => s.split(".").map(Number));
              const i = a.findIndex((n, k) => n !== b[k]); process.exit(i >= 0 && a[i] < b[i] ? 0 : 1)' "$1" "$2"
}

# same_packages 文件夹 文件夹 → 两份程序要的依赖完全相同时成立
same_packages() {
  "$NODE" -e 'const [a, b] = process.argv.slice(1).map((dir) => {
                const { packages } = JSON.parse(require("node:fs").readFileSync(`${dir}/package-lock.json`, "utf8"));
                delete packages[""].version;
                return JSON.stringify(packages);
              }); process.exit(a === b ? 0 : 1)' "$1" "$2" 2>/dev/null
}

# ---- 安装 ----------------------------------------------------------------

APPS="$DATA/app"
LAUNCHER="$APPS/current/bin/codego"
WORK=
CHANGED=0

install_app() {
  mkdir -p "$DATA" "$APPS"
  chmod 700 "$DATA"
  WORK="$(mktemp -d "$APPS/.new.XXXXXX")"
  trap 'rm -rf "${WORK:?}"' EXIT

  local version sum code node have="" have_sum="" have_code="" target="" dir
  fetch codego-daemon.json "$WORK/info.json"
  version="$(field "$WORK/info.json" version)" || die "读不懂发布信息：$PACKAGE/codego-daemon.json"
  sum="$(field "$WORK/info.json" sha256)"
  code="$(field "$WORK/info.json" code)" # 0.3.57 起才有
  node="$(field "$WORK/info.json" node)"
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$sum" =~ ^[0-9a-f]{64}$ && "$node" =~ ^[0-9]+\.[0-9]+ ]] ||
    die "发布信息不完整：$PACKAGE/codego-daemon.json"
  [ "$CHECK" = 1 ] || need_node "$node"

  if [ -L "$APPS/current" ]; then
    target="$(readlink "$APPS/current")"
    # 装坏了的不算数，会重新装一遍
    if have="$("$LAUNCHER" version </dev/null 2>/dev/null)"; then
      have="${have##* }"
      have_sum="$(cat "$APPS/current/.sha256" 2>/dev/null || true)"
      have_code="$(cat "$APPS/current/.code" 2>/dev/null || true)"
    else
      have=""
    fi
  fi
  if [ -n "$have" ] && [ "$have_sum" = "$sum" ]; then
    say "CodeGo $have 已经是最新版本。"
    return 0
  fi
  if [ -n "$have" ] && older "$version" "$have"; then
    say "本机的 CodeGo $have 比发布的 $version 还新，不需要更新。"
    return 0
  fi
  # 只有手机 App 或插件变了的版本：不下载，也就不用重启
  if [ -n "$have" ] && [ -n "$code" ] && [ "$have_code" = "$code" ]; then
    say "CodeGo $have 不需要更新：$version 的电脑端没有变化。"
    return 0
  fi
  if [ "$UPDATE$SERVICE" = 10 ] && [ "$(cat "$APPS/.bad" 2>/dev/null || true)" = "$sum" ]; then
    say "CodeGo $version 上次没有启动成功，不再自动安装。"
    return 0
  fi

  if [ "$CHECK" = 1 ]; then
    say "newer $version $sum"
    return 0
  fi

  if [ -n "$have" ]; then step "更新 CodeGo：$have → $version"; else step "安装 CodeGo $version"; fi
  fetch codego-daemon.tar.gz "$WORK/package.tar.gz"
  [ "$(sha256 "$WORK/package.tar.gz")" = "$sum" ] ||
    die "下载的安装包与发布信息里的 sha256 不一致，没有安装。可能是下载不完整，或者新版本正在发布，请过几分钟再试。"
  mkdir "$WORK/app"
  tar -xzf "$WORK/package.tar.gz" -C "$WORK/app" --strip-components 1 </dev/null
  # 依赖没变就用上一个版本的：不用上网，在 Mac 上克隆出来的也不多占空间
  if [ -z "$have" ] || ! same_packages "$APPS/current" "$WORK/app" || ! cp -cR "$APPS/current/node_modules" "$WORK/app/" 2>/dev/null; then
    rm -rf "$WORK/app/node_modules"
    say "从 npm 安装依赖…"
    # npm 自己也要用 node 来运行
    (cd "$WORK/app" && PATH="$(dirname "$NODE"):$PATH" npm ci --omit=dev --omit=optional --no-audit --no-fund --no-update-notifier --loglevel=error </dev/null) ||
      die "依赖没有装好，没有改动现有的安装。请检查网络后重试。"
  fi
  # 这里比正式的位置深一层，程序找不到自带的 Node.js，所以告诉它
  [ "$(PATH="$(dirname "$NODE"):$PATH" "$WORK/app/bin/codego" version </dev/null 2>&1)" = "CodeGo $version" ] || die "新版本运行不起来，没有改动现有的安装。"
  printf '%s\n' "$sum" >"$WORK/app/.sha256"
  printf '%s\n' "$code" >"$WORK/app/.code"

  # 正在用的那一份不动：同一个版本号重新发布过时，换一个文件夹名
  dir="$version"
  [ "$dir" != "$target" ] || dir="$version-${sum:0:8}"
  rm -rf "${APPS:?}/${dir:?}"
  mv "$WORK/app" "$APPS/$dir"
  # 新版本启动不了时，它按这个文件退回上一个版本（src/self-update.ts）
  rm -f "$APPS/.trial"
  [ -z "$have" ] || printf '%s\n' "$target" >"$APPS/.trial"
  "$NODE" -e 'const fs = require("node:fs"); const [to, link] = process.argv.slice(1);
              fs.rmSync(`${link}.new`, { force: true }); fs.symlinkSync(to, `${link}.new`); fs.renameSync(`${link}.new`, link)' "$dir" "$APPS/current"
  CHANGED=1

  # 留着上一个版本：还没重启的 CodeGo 正用着它
  local old
  for old in "$APPS"/[0-9]*; do
    old="${old##*/}"
    case "$old" in "$dir"|"$target") ;; *) rm -rf "${APPS:?}/${old:?}" ;; esac
  done
  say "已安装到 $APPS/$dir"
}

install_command() {
  local file="$BIN_DIR/codego" rc
  if [ -e "$file" ] || [ -L "$file" ]; then
    if ! grep -qF "$MARK" "$file" 2>/dev/null; then
      say "⚠️  $file 已经存在，而且不是 CodeGo 装的，没有改动它。请直接运行：$LAUNCHER"
      return 0
    fi
  fi
  mkdir -p "$BIN_DIR"
  {
    printf '#!/bin/sh\n%s\n' "$MARK"
    [ "$DATA" = "$HOME/.codego" ] || printf 'export CODEGO_HOME=%s\n' "$(quoted "$DATA")"
    printf 'exec %s "$@"\n' "$(quoted "$LAUNCHER")"
  } >"$file.new"
  chmod 755 "$file.new"
  mv -f "$file.new" "$file"
  case ":$PATH:" in
    *":$BIN_DIR:"*) say "命令：codego" ;;
    *)
      case "${SHELL:-}" in
        */zsh) rc="$HOME/.zprofile" ;;
        */bash) rc="$HOME/.bash_profile" ;;
        *) rc="$HOME/.profile" ;;
      esac
      say "命令：$file"
      say "想直接输入 codego，请运行下面这行，再打开一个新终端："
      say "  echo 'export PATH=\"$BIN_DIR:\$PATH\"' >> $(quoted "$rc")"
      ;;
  esac
}

install_voice() {
  if [ "$VOICE" = no ]; then
    "$LAUNCHER" voice remove </dev/null
    return 0
  fi
  # 以前选过不装的，重新安装时不改变它
  [ "$VOICE" = yes ] || [ ! -e "$DATA/no-voice" ] || return 0
  step "本地语音识别（可选，语音输入和语音通话用）"
  [ "$SERVICE" = 0 ] || say "现在就可以配对手机，不用等它。"
  # 没装好也不影响其他功能：第一次用语音时，守护进程会再下载
  "$LAUNCHER" voice install </dev/null || say "语音识别没有装好，第一次用语音输入时会自动重试。"
  say "不需要的话，可以移除：$LAUNCHER voice remove"
}

# ---- 卸载 ----------------------------------------------------------------

uninstall() {
  local command="$BIN_DIR/codego" icon="$HOME/Applications/CodeGo 配对.app" claude="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json" secret file
  step "卸载 CodeGo"
  if [ -f "$PLIST" ]; then
    if grep -qF "$LAUNCHER" "$PLIST"; then
      "$LAUNCHCTL" bootout "gui/$(id -u)/dev.codego.daemon" >/dev/null 2>&1 </dev/null || true
      rm -f "$PLIST"
      say "已移除登录服务。"
    else
      say "登录服务启动的不是这一份 CodeGo，没有改动它：$PLIST"
    fi
  fi
  if [ -x "$LAUNCHER" ]; then
    # Claude Code 里登记过的审批钩子指向这一份 CodeGo，留着只会报错
    secret="$(sed -n 's/.*"hookSecret": *"\([0-9a-f]*\)".*/\1/p' "$DATA/config.json" 2>/dev/null || true)"
    if [ -n "$secret" ] && grep -qF "$secret" "$claude" 2>/dev/null; then
      if CODEGO_HOME="$DATA" "$LAUNCHER" hooks uninstall </dev/null >/dev/null; then
        rm -f "$DATA/claude-hook.json" # 是卸载带走的，不是用户不要：重新安装后照常加上
      else
        say "⚠️  没能移除 $claude 里的审批钩子。"
      fi
    fi
    # VS Code 里的 Claude 经由 bin/claude-relay 启动时先改回去，否则删掉它之后 Claude 打不开
    for file in "$HOME/Library/Application Support"/{Code,Code\ -\ Insiders,Cursor}/User/settings.json \
                "${XDG_CONFIG_HOME:-$HOME/.config}"/{Code,Code\ -\ Insiders,Cursor}/User/settings.json; do
      if grep -qF "$DATA/bin/claude-relay" "$file" 2>/dev/null; then
        CODEGO_HOME="$DATA" "$LAUNCHER" claude-window off </dev/null || say "⚠️  没能移除 $file 里的 claudeCode.claudeProcessWrapper，请手动删掉那一行。"
        break
      fi
    done
    if grep -qF "$LAUNCHER" "$icon/Contents/MacOS/codego-pair" 2>/dev/null; then
      "$LAUNCHER" icon uninstall </dev/null >/dev/null || say "⚠️  没能移除 $icon"
    fi
    if CODEGO_HOME="$DATA" "$LAUNCHER" status </dev/null >/dev/null 2>&1; then
      say "⚠️  还有一个手动启动的 CodeGo 在运行，请在运行它的终端里按 Ctrl+C 结束它。"
    fi
  fi
  if grep -qF "$MARK" "$command" 2>/dev/null; then rm -f "$command"; fi
  rm -rf "${DATA:?}/app" "${DATA:?}/node"
  say "已移除程序和 codego 命令。"

  # VS Code 里的 Codex 可能仍经由 bin/codex-bridge 启动：它不依赖 CodeGo 也能用，但删掉它 Codex 就打不开了
  local bridge=""
  for file in "$HOME/Library/Application Support"/{Code,Code\ -\ Insiders,Cursor}/User/settings.json \
              "${XDG_CONFIG_HOME:-$HOME/.config}"/{Code,Code\ -\ Insiders,Cursor}/User/settings.json; do
    if grep -qF "$DATA/bin/codex-bridge" "$file" 2>/dev/null; then bridge="$file"; break; fi
  done
  if [ "$PURGE" = 1 ]; then
    # 只删 CodeGo 自己写的文件，文件夹里别的东西不动
    for file in config.json settings.json pairing.json codex-vscode.json claude-hook.json phone-turns.json daemon.log tls uploads models voice no-voice bridges claude call; do
      rm -rf "${DATA:?}/${file:?}"
    done
    if [ -z "$bridge" ]; then
      rm -rf "${DATA:?}/bin"
      rm -f "${DATA:?}"/vscode-settings.backup.*.json
    fi
    rmdir "$DATA" 2>/dev/null || true
    say "已删除设置、配对、上传的文件和语音模型。"
  elif [ -d "$DATA" ]; then
    say "设置和配对保留在 ${DATA}（重新安装后直接可用；想一并删除，运行 --uninstall --purge）。"
  fi
  if [ -n "$bridge" ]; then
    say "VS Code 的 Codex 仍通过 $DATA/bin/codex-bridge 启动，所以保留了它。想恢复原样，请删掉下面这个文件里的 chatgpt.cliExecutable 那一行，重载窗口，再删除 $DATA/bin："
    say "  $bridge"
  elif [ -d "$DATA" ] && [ "$PURGE" = 1 ]; then
    say "$DATA 里还有不是 CodeGo 写的文件，没有删除。"
  fi
}

# ---- 入口 ----------------------------------------------------------------

SERVICE=1 VOICE=default UPDATE=0 CHECK=0 UNINSTALL=0 PURGE=0

main() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --no-service) SERVICE=0 ;;
      --with-voice) VOICE=yes ;;
      --no-voice) VOICE=no ;;
      --voice-later) VOICE=later ;; # VS Code 插件用的：后台启动之后，由它来装
      --uninstall) UNINSTALL=1 ;;
      --purge) PURGE=1 ;;
      --update) UPDATE=1 ;; # codego update 用的：只换程序，不动命令和服务的设置。自动更新时再加 --no-service：装好但不重启
      --check) CHECK=1 ;; # 与 --update 一起用：只看有没有新版本，不安装。有的话输出一行 newer <版本> <sha256>
      -h|--help) say "用法见 https://github.com/jlonghku/CodeGo ；选项：--no-service --no-voice --with-voice --uninstall [--purge]"; return 0 ;;
      *) die "未知选项：$1" ;;
    esac
    shift
  done
  [ "$PURGE" = 0 ] || [ "$UNINSTALL" = 1 ] || die "--purge 要和 --uninstall 一起用。"
  while [ "$DATA" != "${DATA%/}" ]; do DATA="${DATA%/}"; done
  case "$DATA" in ""|"$HOME") die "CODEGO_HOME 要是一个单独的文件夹。" ;; /*) ;; *) DATA="$PWD/$DATA" ;; esac
  case "$BIN_DIR" in /*) ;; *) BIN_DIR="$PWD/$BIN_DIR" ;; esac
  APPS="$DATA/app"
  LAUNCHER="$APPS/current/bin/codego"
  case "$PACKAGE" in *.tar.gz) PACKAGE="${PACKAGE%/*}" ;; esac

  case "$(uname -s)" in
    Darwin) [ "$(id -u)" != 0 ] || die "请不要用 sudo 或 root 运行：CodeGo 装在你自己的账号里。" ;;
    Linux)
      if [ "$SERVICE" = 1 ] && [ "$UNINSTALL$UPDATE" = 00 ]; then
        say "Linux 上只安装程序和 codego 命令；登录时自动启动请自己设置（例如 systemd 用户服务运行 codego start）。"
        SERVICE=0
      fi ;;
    *) die "CodeGo 电脑端支持 macOS（Linux 可以试用），不支持这个系统。" ;;
  esac

  if [ "$UNINSTALL" = 1 ]; then uninstall; return 0; fi

  [ "$(uname -s)$CHECK" != Darwin0 ] || own_node
  need_node 22.18
  install_app

  if [ "$UPDATE$CHECK" != 00 ]; then
    [ "$CHANGED$SERVICE" = 11 ] || return 0
    if [ -f "$PLIST" ] && grep -qF "$LAUNCHER" "$PLIST"; then
      CODEGO_HOME="$DATA" "$LAUNCHER" service restart </dev/null
    else
      say "更新完成。正在运行的 CodeGo 要重启之后才是新版本：在运行它的终端里按 Ctrl+C，再执行 codego start。"
    fi
    return 0
  fi

  install_command
  # 只有真的换了位置才传 CODEGO_HOME，服务的配置里就不会多出一项
  if [ "$DATA" = "$HOME/.codego" ]; then unset CODEGO_HOME; else export CODEGO_HOME="$DATA"; fi

  step "AI 助手"
  "$LAUNCHER" assistants </dev/null || true

  if [ "$SERVICE" = 0 ]; then
    [ "$VOICE" = later ] || install_voice
    step "安装完成"
    say "启动：$LAUNCHER start"
    say "配对手机：$LAUNCHER pair"
    return 0
  fi
  step "设置登录时自动启动"
  "$LAUNCHER" service install </dev/null || die "程序已经装好，但登录服务没有启动，原因见上。处理之后运行：$LAUNCHER service install"
  step "配对手机"
  "$LAUNCHER" pair </dev/null
  say ""
  say "安装完成。手机 App 在 https://github.com/jlonghku/CodeGo/releases/latest 下载。"
  install_voice
}

# 整个脚本读完才开始执行：下载中断时不会只运行一半
main "$@"
