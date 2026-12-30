#!/usr/bin/env bash
# gg-vps.sh —— gg 自己的 VPS 一键脚本：系统调教 + sing-box 节点搭建
# 功能灵感来源：科技lion kejilion/sh（Apache-2.0，VPS 管理工具箱思路）、
#               老王 eooce/Sing-box（MIT，sing-box 多协议节点思路）。
# 本脚本为原创实现，未复制上述项目代码，不使用其名称/logo 作为品牌。
# 无任何统计上报/遥测。破坏性操作均二次确认，改系统文件前自动备份。
# 用法：gg（菜单）| gg info | gg nodes | gg restart | gg dd | gg yg | gg help
# DD 重装为菜单壳，调用上游开源脚本（下载后运行，不嵌入其代码）：
#   bin456789/reinstall（GPL-3.0）、leitbogioro/Tools InstallNET.sh，感谢两位作者。
# 甬哥五合一精装桶同为菜单壳集成：yonggekkk/sing-box-yg（GPL-3.0），感谢甬哥。
set -u

VERSION="2.2.0"
GGBOX_DIR="${GGBOX_DIR:-/etc/ggbox}"            # 节点目录（可环境变量覆盖，便于测试）
GGBOX_BIN="${GGBOX_BIN:-$GGBOX_DIR/bin/sing-box}"
CONF="$GGBOX_DIR/config.json"
STATE="$GGBOX_DIR/state.env"
LINKS="$GGBOX_DIR/links.txt"
SUBFILE="$GGBOX_DIR/sub.txt"
CLASHFILE="$GGBOX_DIR/clmi.yaml"   # Clash/Mihomo 订阅
SBOXFILE="$GGBOX_DIR/sbox.json"    # sing-box 客户端订阅
CERT_DIR="$GGBOX_DIR/cert"
BACKUP_DIR="${GG_BACKUP_DIR:-/root/ggbox-backups}"
if [ "$GGBOX_DIR" != "/etc/ggbox" ]; then DD_DIR="${GG_DD_DIR:-$GGBOX_DIR/dd}"
else DD_DIR="${GG_DD_DIR:-/root/ggbox-dd}"; fi   # DD 上游脚本下载目录
DD_REINSTALL_URL="https://raw.githubusercontent.com/bin456789/reinstall/main/reinstall.sh"
DD_INSTALLNET_URL="https://raw.githubusercontent.com/leitbogioro/Tools/master/Linux_reinstall/InstallNET.sh"
if [ "$GGBOX_DIR" != "/etc/ggbox" ]; then YG_DIR="${GG_YG_DIR:-$GGBOX_DIR/yg}"
else YG_DIR="${GG_YG_DIR:-/root/ggbox-yg}"; fi   # 甬哥上游脚本下载目录
YG_URL="https://raw.githubusercontent.com/yonggekkk/sing-box-yg/main/sb.sh"
YG_SBOX_DIR="${GG_YG_SBOX_DIR:-/etc/s-box}"      # 甬哥配置目录（上游固定路径）
LW_DIR="${GG_LW_DIR:-/etc/sing-box}"             # 老王配置目录（上游固定路径）
YG_SHORTCUT="${GG_YG_SHORTCUT:-/usr/local/bin/yg}"   # 甬哥快捷命令（复制件，与老王互不覆盖）
LW_SHORTCUT="${GG_LW_SHORTCUT:-/usr/local/bin/lw}"   # 老王快捷命令（复制件）
# sb 入口候选：甬哥/老王都装 /usr/bin/sb 互相覆盖；老王真身在 /etc/sing-box/sb.sh（sb 是指向它的软链）
SB_CANDIDATES="${GG_SB_PATHS:-/usr/bin/sb /usr/local/bin/sb $HOME/bin/sb $LW_DIR/sb.sh}"
SERVICE="gg-singbox"
SYSTEMD_DIR="${GG_SYSTEMD_DIR:-/etc/systemd/system}"  # systemd 单元目录（可覆盖，便于测试）
CERT_CN="www.microsoft.com"                          # 自签证书域名默认值（hy2/tuic/anytls 用；免流切换后跟随 SNI 并持久化到 state.env）

# ---------- 基础工具 ----------
if [ -t 1 ]; then
  C_R=$'\033[31m'; C_G=$'\033[32m'; C_Y=$'\033[33m'; C_B=$'\033[36m'
  C_P=$'\033[35m'; C_DIM=$'\033[2m'; C_BOLD=$'\033[1m'; C_0=$'\033[0m'
else
  C_R=""; C_G=""; C_Y=""; C_B=""; C_P=""; C_DIM=""; C_BOLD=""; C_0=""
fi
msg() { # 菜单行 "N. 文字" 自动美化：编号高亮，0 号灰显
  local s="$*"
  if [[ "$s" =~ ^([0-9]+)\.\ (.+)$ ]]; then
    local n="${BASH_REMATCH[1]}" t="${BASH_REMATCH[2]}"
    if [ "$n" = 0 ]; then printf '  %s[%s]%s %s%s%s\n' "$C_DIM" "$n" "$C_0" "$C_DIM" "$t" "$C_0"
    else printf '  %s%s[%s]%s %s%s%s\n' "$C_BOLD" "$C_B" "$n" "$C_0" "$C_Y" "$t" "$C_0"; fi
  else printf '%s\n' "$s"; fi
}
ok()   { printf '%s✔%s %s\n' "$C_G" "$C_0" "$*"; }
warn() { printf '%s⚠%s %s\n' "$C_Y" "$C_0" "$*"; }
err()  { printf '%s✘%s %s\n' "$C_R" "$C_0" "$*" >&2; }
sep(){ printf '%s~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~%s\n' "$C_R" "$C_0"; }
title(){ printf '\n%s%s▸ %s%s\n' "$C_BOLD" "$C_P" "$*" "$C_0"; sep; }
kv() { # kv 标签 值：标签灰显，按显示宽度对齐（中文算2宽）
  local label="$1" w=0 i c pad=""
  for ((i=0; i<${#label}; i++)); do c="${label:i:1}"
    if [[ "$c" =~ [^[:ascii:]] ]]; then w=$((w+2)); else w=$((w+1)); fi
  done
  while [ "$w" -lt 11 ]; do pad="$pad "; w=$((w+1)); done
  printf '  %s%s%s%s %s\n' "$C_DIM" "$label" "$pad" "$C_0" "$2"
}
bar()  { # bar 百分比 -> 10 格进度条
  local pct="${1:-0}" i filled out=""
  case "$pct" in ''|*[!0-9]*) pct=0 ;; esac
  [ "$pct" -gt 100 ] && pct=100
  filled=$(( (pct + 5) / 10 ))
  for i in 1 2 3 4 5 6 7 8 9 10; do
    if [ "$i" -le "$filled" ]; then out="${out}▓"; else out="${out}░"; fi
  done
  printf '%s%s%s %s%%' "$C_G" "$out" "$C_0" "$pct"
}
banner() {
  sep
  printf '%s%s  gg VPS 工具箱%s  %sv%s%s\n' "$C_BOLD" "$C_P" "$C_0" "$C_DIM" "$VERSION" "$C_0"
  printf '  %sGitHub项目  : github.com/ooosnsn/gg-vps%s\n' "$C_DIM" "$C_0"
  printf '  %s快捷方式    : gg（甬哥=yg，老王=lw）%s\n' "$C_DIM" "$C_0"
  sep
  printf '%s%s  Reality、Hysteria2、TUIC、VMess、AnyTLS、SS2022、Snell 七协议共存脚本%s\n' "$C_BOLD" "$C_B" "$C_0"
  printf '  %s系统调教 · 一键免流 · 端口跳跃 · 无统计上报%s\n' "$C_DIM" "$C_0"
  sep
}
status_block() { # 主菜单下方状态区（甬哥风）：版本/VPS/节点关键信息，IP 与地区只查一次缓存
  load_state
  local kern_ver="未安装"
  [ -x "$GGBOX_BIN" ] && kern_ver=$("$GGBOX_BIN" version 2>/dev/null | head -1 | awk '{print $NF}')
  printf '当前 gg 脚本版本：%s%sv%s（已安装）%s\n' "$C_B" "$C_BOLD" "$VERSION" "$C_0"
  printf '当前 Sing-box 内核：%s%s%s\n' "$C_B" "$kern_ver" "$C_0"
  sep
  if [ -z "${_GG_IP4:-}" ]; then
    _GG_IP4=$(public_ip 4); _GG_IP6=$(public_ip 6)
    _GG_REGION=$(curl -s --max-time 3 "http://ip-api.com/line/$_GG_IP4?fields=country,regionName,city" 2>/dev/null | paste -sd', ' -)
    [ -n "$_GG_REGION" ] || _GG_REGION="未知"
    _GG_OS="未知"; [ -r /etc/os-release ] && _GG_OS=$(. /etc/os-release; echo "${PRETTY_NAME:-$NAME}")
  fi
  printf '%sVPS状态如下：%s\n' "$C_BOLD" "$C_0"
  printf '系统:%s  内核:%s  处理器:%s  BBR算法:%s\n' "$_GG_OS" "$(uname -r | cut -d- -f1)" "$(uname -m)" "$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || echo 未知)"
  printf '本地IPV4地址：%s  本地IPV6地址：%s\n' "$_GG_IP4" "$_GG_IP6"
  printf '服务器地区：%s\n' "$_GG_REGION"
  if svc_active "$SERVICE"; then printf 'Sing-box状态：%s运行中%s\n' "$C_G" "$C_0"
  elif [ -f "$CONF" ]; then printf 'Sing-box状态：%s已搭建未运行%s\n' "$C_Y" "$C_0"
  else printf 'Sing-box状态：%s未搭建%s\n' "$C_DIM" "$C_0"; fi
  if [ -n "${PORT_REALITY:-}" ]; then
    printf '\n%sSing-box节点关键信息、免流情况如下：%s\n' "$C_BOLD" "$C_0"
    printf '🚀【 %-10s 】端口:%-6s Reality域名SNI：%s\n' "Reality" "$PORT_REALITY" "$SNI"
    printf '🚀【 %-10s 】端口:%-6s 证书形式:自签证书  转发多端口：%s\n' "Hysteria2" "$PORT_HY2" "${HY2_HOP:-未添加}"
    printf '🚀【 %-10s 】端口:%-6s 证书形式:自签证书  转发多端口：%s\n' "TUIC" "$PORT_TUIC" "${TUIC_HOP:-未添加}"
    printf '🚀【 %-10s 】端口:%-6s Argo状态：%s\n' "VMess-WS" "$PORT_VMESS" "$([ -n "${ARGO_DOMAIN:-}" ] && echo 已开启 || echo 未开启)"
    [ "$ENABLE_ANYTLS" = 1 ] && printf '🚀【 %-10s 】端口:%-6s 证书形式:自签证书\n' "AnyTLS" "$PORT_ANYTLS"
    [ "$ENABLE_SS" = 1 ] && printf '🚀【 %-10s 】端口:%-6s\n' "SS2022" "$PORT_SS"
    [ "$ENABLE_SNELL" = 1 ] && printf '🚀【 %-10s 】端口:%-6s 版本:v6 模式:default\n' "Snell" "$PORT_SNELL"
    [ "$ENABLE_SOCKS" = 1 ] && printf '🚀【 %-10s 】端口:%-6s\n' "Socks5" "$PORT_SOCKS"
    printf '\n免流SNI：%s%s%s（节点管理 9 一键切换，全协议同步）\n' "$C_Y" "$SNI" "$C_0"
    if svc_active gg-sub; then printf '订阅服务：%s运行中%s（端口 %s，三份订阅：Clash/Sing-box/聚合）\n' "$C_G" "$C_0" "$SUB_PORT"
    else printf '订阅服务：%s未开启%s（搭建节点时默认自动开启）\n' "$C_DIM" "$C_0"; fi
  fi
  sep
}
pause(){ read -r -p "按回车继续..." _ || true; }

confirm() { # confirm "提示" —— 默认否
  local ans
  read -r -p "$1 [y=是 / 回车或0=返回] " ans || return 1
  case "$ans" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}
need_root() {
  if [ "$(id -u)" -ne 0 ]; then err "此功能需要 root，请用 sudo 或 root 运行。"; return 1; fi
}
has() { command -v "$1" >/dev/null 2>&1; }

pkg_mgr() {
  if has apt-get; then echo apt
  elif has dnf; then echo dnf
  elif has yum; then echo yum
  elif has apk; then echo apk
  else echo none; fi
}
pkg_install() { # pkg_install 包名...
  case "$(pkg_mgr)" in
    apt) DEBIAN_FRONTEND=noninteractive apt-get update -y && DEBIAN_FRONTEND=noninteractive apt-get install -y "$@" ;;
    dnf) dnf install -y "$@" ;;
    yum) yum install -y "$@" ;;
    apk) apk add --no-cache "$@" ;;
    *) err "未识别的包管理器，请手动安装：$*"; return 1 ;;
  esac
}
backup_file() { # 改系统文件前备份：原文件.时间戳.bak
  [ -f "$1" ] && cp -a "$1" "$1.$(date +%Y%m%d%H%M%S).bak" && msg "已备份 $1"
}
rand_str() { tr -dc 'A-Za-z0-9' </dev/urandom | head -c "${1:-16}"; }
rand_port() {
  local p
  while :; do
    p=$(( ((RANDOM << 15) | RANDOM) % 64512 + 1024 ))  # 1024-65535 全范围随机
    if has ss && ss -tuln 2>/dev/null | grep -q ":$p "; then continue; fi
    echo "$p"; return
  done
}
valid_port() { case "$1" in ''|*[!0-9]*) return 1 ;; esac; [ "$1" -ge 1 ] && [ "$1" -le 65535 ]; }
ask_port() { # ask_port 名称 默认值 -> 输出端口
  local name="$1" def="$2" p
  read -r -p "$name 端口（回车随机 $def，0=取消搭建）: " p || p=""
  [ "$p" = 0 ] && { echo 0; return; }
  p="${p:-$def}"
  if valid_port "$p"; then echo "$p"; else warn "端口不合法，使用随机端口" >&2; rand_port; fi
}
public_ip() { # public_ip 4|6
  if [ "$1" = 6 ]; then
    curl -s6 --max-time 4 https://api6.ipify.org 2>/dev/null || echo "未知"
  else
    curl -s4 --max-time 4 https://api.ipify.org 2>/dev/null || curl -s4 --max-time 4 https://ifconfig.me 2>/dev/null || echo "未知"
  fi
}
svc_active() { has systemctl && systemctl is-active --quiet "$1" 2>/dev/null; }

# ---------- 1. 系统概览 ----------
sys_info() {
  title "系统概览"
  local os="未知" kern cpu cores mem mem_pct disk disk_pct load upt
  [ -r /etc/os-release ] && os=$(. /etc/os-release; echo "${PRETTY_NAME:-$NAME}")
  kern=$(uname -r)
  cpu=$(grep -m1 'model name' /proc/cpuinfo 2>/dev/null | cut -d: -f2- | sed 's/^ //' | sed 's/  */ /g')
  cores=$(nproc 2>/dev/null || echo "?")
  mem=$(free -h 2>/dev/null | awk '/^Mem:/{print $3" / "$2}')
  mem_pct=$(free 2>/dev/null | awk '/^Mem:/{printf "%d", $3*100/$2}')
  disk=$(df -h / 2>/dev/null | awk 'NR==2{print $3" / "$2}')
  disk_pct=$(df / 2>/dev/null | awk 'NR==2{gsub(/%/,"",$5); print $5}')
  load=$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null)
  upt=$(uptime -p 2>/dev/null | sed 's/^up //' || uptime)
  kv "系统" "$os"
  kv "内核" "$kern ($(uname -m))"
  kv "CPU" "${cpu:-未知} × $cores 核"
  kv "内存" "${mem:-未知}  $(bar "$mem_pct")"
  kv "磁盘 /" "${disk:-未知}  $(bar "$disk_pct")"
  kv "负载" "$load"
  kv "运行时间" "$upt"
  kv "公网 IPv4" "$(public_ip 4)"
  kv "公网 IPv6" "$(public_ip 6)"
  kv "BBR" "拥塞控制=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || echo 未知)  队列=$(sysctl -n net.core.default_qdisc 2>/dev/null || echo 未知)"
  if has docker; then kv "Docker" "${C_G}●${C_0} 已安装 $(docker --version 2>/dev/null | awk '{print $3}' | tr -d ,)"
  else kv "Docker" "${C_DIM}○ 未安装${C_0}"; fi
  if svc_active "$SERVICE"; then kv "sing-box" "${C_G}● 运行中${C_0}（$SERVICE）"
  elif [ -f "$CONF" ]; then kv "sing-box" "${C_Y}● 已搭建但未运行${C_0}"
  else kv "sing-box" "${C_DIM}○ 未搭建${C_0}"; fi
}

# ---------- 2. 系统调教 ----------
tune_update() {
  need_root || return
  confirm "执行系统更新？" || return
  case "$(pkg_mgr)" in
    apt) apt-get update -y && DEBIAN_FRONTEND=noninteractive apt-get upgrade -y ;;
    dnf) dnf upgrade -y ;; yum) yum update -y ;; apk) apk update && apk upgrade ;;
    *) err "未识别的包管理器" ;;
  esac
}
tune_clean() {
  need_root || return
  confirm "清理无用软件包与缓存？" || return
  case "$(pkg_mgr)" in
    apt) apt-get autoremove -y; apt-get clean ;;
    dnf) dnf autoremove -y; dnf clean all ;;
    yum) yum autoremove -y; yum clean all ;;
    apk) apk cache clean ;;
  esac
  has journalctl && journalctl --vacuum-time=7d
  ok "清理完成"; df -h /
}
tune_bbr() {
  msg "当前：拥塞控制=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null) 队列=$(sysctl -n net.core.default_qdisc 2>/dev/null)"
  lsmod 2>/dev/null | grep -q tcp_bbr && msg "tcp_bbr 模块：已加载" || msg "tcp_bbr 模块：未加载"
  need_root || return
  confirm "开启 BBR（写入 /etc/sysctl.d/99-gg-bbr.conf）？" || return
  backup_file /etc/sysctl.d/99-gg-bbr.conf
  cat >/etc/sysctl.d/99-gg-bbr.conf <<'EOF'
net.core.default_qdisc=fq
net.ipv4.tcp_congestion_control=bbr
EOF
  sysctl --system >/dev/null 2>&1
  ok "BBR 已开启：$(sysctl -n net.ipv4.tcp_congestion_control)"
}
tune_swap() {
  free -h | grep -i swap
  need_root || return
  local size
  read -r -p "虚拟内存大小 GB（回车=2，d=删除 swapfile，0=返回）: " size || size=""
  [ "$size" = 0 ] && return
  size="${size:-2}"
  if [ "$size" = d ]; then
    confirm "删除 /swapfile？" || return
    swapoff /swapfile 2>/dev/null; rm -f /swapfile
    backup_file /etc/fstab; sed -i '\|/swapfile|d' /etc/fstab
    ok "已删除"; return
  fi
  case "$size" in ''|*[!0-9]*) err "请输入数字"; return ;; esac
  confirm "创建 ${size}G swapfile？" || return
  swapoff /swapfile 2>/dev/null
  if has fallocate; then fallocate -l "${size}G" /swapfile || dd if=/dev/zero of=/swapfile bs=1M count=$((size*1024)) status=none
  else dd if=/dev/zero of=/swapfile bs=1M count=$((size*1024)) status=none; fi
  chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile
  grep -q '/swapfile' /etc/fstab || { backup_file /etc/fstab; echo '/swapfile none swap sw 0 0' >>/etc/fstab; }
  ok "swap 已启用"; free -h | grep -i swap
}
tune_timezone() {
  msg "当前时区：$(timedatectl 2>/dev/null | awk -F': ' '/Time zone/{print $2}' || date +%Z)"
  need_root || return
  confirm "设置时区为 Asia/Shanghai？" || return
  if has timedatectl; then timedatectl set-timezone Asia/Shanghai
  else ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime; fi
  ok "当前时间：$(date '+%F %T %Z')"
}
tune_dns() {
  msg "当前 /etc/resolv.conf："; cat /etc/resolv.conf 2>/dev/null
  need_root || return
  confirm "DNS 改为 8.8.8.8 + 1.1.1.1（自动备份）？" || return
  backup_file /etc/resolv.conf
  if [ -L /etc/resolv.conf ]; then warn "resolv.conf 是软链（systemd-resolved），改为写 resolved 配置"
    mkdir -p /etc/systemd/resolved.conf.d
    printf '[Resolve]\nDNS=8.8.8.8 1.1.1.1\n' >/etc/systemd/resolved.conf.d/gg-dns.conf
    systemctl restart systemd-resolved 2>/dev/null
  else
    printf 'nameserver 8.8.8.8\nnameserver 1.1.1.1\n' >/etc/resolv.conf
  fi
  ok "DNS 已更新"
}
tune_ssh_port() {
  need_root || return
  local cur new
  cur=$(grep -E '^Port ' /etc/ssh/sshd_config 2>/dev/null | awk '{print $2}' | head -1); cur="${cur:-22}"
  msg "当前 SSH 端口：$cur"
  read -r -p "新 SSH 端口（0=返回）: " new || return
  [ "$new" = 0 ] && return
  valid_port "$new" || { err "端口不合法"; return; }
  warn "改 SSH 端口有锁死风险：先确认云厂商安全列表已放行 TCP $new，且不要关当前会话！"
  confirm "确认把 SSH 端口改成 $new？" || return
  backup_file /etc/ssh/sshd_config
  if grep -qE '^#?Port ' /etc/ssh/sshd_config; then
    sed -i -E "s/^#?Port .*/Port $new/" /etc/ssh/sshd_config
  else echo "Port $new" >>/etc/ssh/sshd_config; fi
  # Ubuntu socket activation 兼容
  if systemctl list-unit-files ssh.socket >/dev/null 2>&1; then
    mkdir -p /etc/systemd/system/ssh.socket.d
    printf '[Socket]\nListenStream=\nListenStream=%s\n' "$new" >/etc/systemd/system/ssh.socket.d/gg-port.conf
    systemctl daemon-reload
  fi
  if has ufw && ufw status 2>/dev/null | grep -q 'Status: active'; then ufw allow "$new/tcp" >/dev/null; fi
  systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || service ssh restart
  ok "SSH 端口已改为 $new。先用新端口开一个新会话验证成功，再关旧会话！"
}
tune_fail2ban() {
  need_root || return
  confirm "安装并启用 fail2ban（SSH 防爆破）？" || return
  pkg_install fail2ban || return
  mkdir -p /etc/fail2ban/jail.d
  cat >/etc/fail2ban/jail.d/gg-sshd.local <<'EOF'
[sshd]
enabled = true
maxretry = 5
bantime = 1h
EOF
  systemctl enable --now fail2ban 2>/dev/null || service fail2ban start
  ok "fail2ban 状态：$(systemctl is-active fail2ban 2>/dev/null || echo 已启动)"
}
fw_menu() {
  title "防火墙"
  if has ufw; then ufw status numbered 2>/dev/null || ufw status
  elif has iptables; then iptables -L INPUT -n --line-numbers | head -30
  else warn "未安装 ufw/iptables"; fi
  msg "1. 开放端口"
  msg "2. 关闭端口"
  msg "3. 启用 ufw"
  msg "0. 返回"
  local c p proto
  read -r -p "请输入数字 :" c || return
  case "$c" in
    1|2)
      need_root || return
      read -r -p "端口（0=返回）: " p; [ "$p" = 0 ] && return; valid_port "$p" || { err "端口不合法"; return; }
      read -r -p "协议 tcp/udp/both（回车 both，0=返回）: " proto; [ "$proto" = 0 ] && return; proto="${proto:-both}"
      if has ufw; then
        if [ "$c" = 1 ]; then [ "$proto" = both ] && ufw allow "$p" || ufw allow "$p/$proto"
        else [ "$proto" = both ] && ufw delete allow "$p" || ufw delete allow "$p/$proto"; fi
      elif has iptables; then
        local act="-A"; [ "$c" = 2 ] && act="-D"
        [ "$proto" != udp ] && iptables $act INPUT -p tcp --dport "$p" -j ACCEPT
        [ "$proto" != tcp ] && iptables $act INPUT -p udp --dport "$p" -j ACCEPT
        warn "iptables 规则重启后可能失效，请自行持久化"
      fi
      ok "完成" ;;
    3) need_root || return
       has ufw || pkg_install ufw || return
       warn "启用 ufw 前请确保已放行 SSH 端口！"
       confirm "启用 ufw？" && ufw --force enable ;;
    0) return ;;
  esac
}
tune_tools() {
  need_root || return
  confirm "安装常用工具（curl wget git vim htop unzip jq socat）？" || return
  pkg_install curl wget git vim htop unzip jq socat
}
tune_sysctl() {
  need_root || return
  confirm "写入内核网络优化参数（/etc/sysctl.d/99-gg-net.conf，自动备份）？" || return
  backup_file /etc/sysctl.d/99-gg-net.conf
  cat >/etc/sysctl.d/99-gg-net.conf <<'EOF'
net.core.somaxconn=8192
net.ipv4.tcp_max_syn_backlog=8192
net.ipv4.tcp_fastopen=3
net.ipv4.tcp_fin_timeout=30
net.ipv4.tcp_keepalive_time=600
net.ipv4.ip_local_port_range=1024 65535
fs.file-max=1048576
EOF
  sysctl --system >/dev/null 2>&1
  ok "已应用"
}
tune_hostname() {
  msg "当前主机名：$(hostname)"
  need_root || return
  local h; read -r -p "新主机名（0=返回）: " h || return
  [ -n "$h" ] && [ "$h" != 0 ] || return
  confirm "改主机名为 $h？" || return
  if has hostnamectl; then hostnamectl set-hostname "$h"; else echo "$h" >/etc/hostname; hostname "$h"; fi
  ok "已修改（重新登录后提示符生效）"
}
tune_reboot() {
  need_root || return
  warn "即将重启服务器！"
  confirm "确认重启？" || return
  confirm "再确认一次，真的重启？" || return
  reboot
}
tune_menu() {
  while :; do
    title "系统调教"
    msg "1. 系统更新"
    msg "2. 垃圾清理"
    msg "3. BBR 开启/检查"
    msg "4. 虚拟内存 swap"
    msg "5. 时区上海"
    msg "6. DNS 优化"
    msg "7. SSH 端口修改"
    msg "8. fail2ban"
    msg "9. 防火墙端口"
    msg "10. 常用工具"
    msg "11. 内核参数优化"
    msg "12. 改主机名"
    msg "13. 重启服务器"
    msg "0. 返回"
    local c; read -r -p "请输入数字 :" c || return
    case "$c" in
      1) tune_update;; 2) tune_clean;; 3) tune_bbr;; 4) tune_swap;;
      5) tune_timezone;; 6) tune_dns;; 7) tune_ssh_port;; 8) tune_fail2ban;;
      9) fw_menu;; 10) tune_tools;; 11) tune_sysctl;; 12) tune_hostname;;
      13) tune_reboot;; 0) return;; *) warn "无效选择";;
    esac
    pause
  done
}

# ---------- 3. Docker 管理 ----------
docker_install() {
  need_root || return
  has docker && { ok "Docker 已安装"; docker --version; return; }
  confirm "安装 Docker（官方脚本 get.docker.com）？" || return
  curl -fsSL https://get.docker.com | sh || { err "安装失败，尝试包管理器"; pkg_install docker.io || pkg_install docker; }
  systemctl enable --now docker 2>/dev/null
  ok "Docker：$(docker --version 2>/dev/null)"
}
docker_pick() { # 输出容器名
  docker ps -a --format '{{.Names}}\t{{.Status}}\t{{.Image}}' | nl -w2 -s'. '
  local n name
  read -r -p "输入序号或容器名（0=返回）: " n || return 1
  [ "$n" = 0 ] && return 1
  case "$n" in ''|*[!0-9]*) name="$n" ;;
    *) name=$(docker ps -a --format '{{.Names}}' | sed -n "${n}p") ;; esac
  [ -n "$name" ] || return 1
  echo "$name"
}
docker_uninstall() { # 卸载 Docker 本体（同科技lion 20：删全部容器/镜像/网络/卷+卸包）
  need_root || return
  has docker || { warn "Docker 未安装"; return; }
  confirm "确定卸载 Docker 环境吗？全部容器/镜像/网络/数据卷都会删除" || return
  docker ps -a -q 2>/dev/null | xargs -r docker rm -f
  docker images -q 2>/dev/null | xargs -r docker rmi -f
  docker network prune -f; docker volume prune -f
  systemctl stop docker docker.socket containerd 2>/dev/null
  systemctl disable docker docker.socket containerd 2>/dev/null
  if has apt-get; then
    DEBIAN_FRONTEND=noninteractive apt-get purge -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin docker.io docker-doc docker-compose podman-docker 2>/dev/null
    DEBIAN_FRONTEND=noninteractive apt-get autoremove -y 2>/dev/null
  elif has dnf; then dnf remove -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin docker 2>/dev/null
  elif has yum; then yum remove -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin docker 2>/dev/null; fi
  rm -f /etc/docker/daemon.json
  ok "Docker 已卸载"
}
docker_status() {
  docker -v; docker compose version 2>/dev/null
  echo; msg "Docker镜像: $(docker images -q 2>/dev/null | wc -l)"; docker image ls
  echo; msg "Docker容器: $(docker ps -a -q 2>/dev/null | wc -l)"; docker ps -a
  echo; msg "Docker卷: $(docker volume ls -q 2>/dev/null | wc -l)"; docker volume ls
  echo; msg "Docker网络: $(docker network ls -q 2>/dev/null | wc -l)"; docker network ls
}
docker_pick_list() { # $1=列表命令输出(每行一项) 显示编号并读选择，输出选中项
  local items=() line i=0
  while IFS= read -r line; do [ -n "$line" ] && items+=("$line"); done
  [ "${#items[@]}" -eq 0 ] && return 1
  for line in "${items[@]}"; do i=$((i+1)); printf '  [%d] %s\n' "$i" "$line" >&2; done
  local c; read -r -p "请输入序号（0=返回）: " c || return 1
  case "$c" in ''|*[!0-9]*|0) return 1 ;; esac
  [ "$c" -le "${#items[@]}" ] || return 1
  echo "${items[$((c-1))]}"
}
docker_ps_menu() { # 3. 容器管理
  while :; do
    title "Docker容器管理"
    local name
    name=$(docker ps -a --format '{{.Names}}  {{.Status}}  {{.Ports}}' 2>/dev/null | docker_pick_list) || return
    name=${name%% *}
    while :; do
      title "容器：$name"
      docker ps -a --filter "name=^${name}$" --format '状态: {{.Status}}  镜像: {{.Image}}  端口: {{.Ports}}'
      msg "1. 启动"; msg "2. 停止"; msg "3. 重启"
      msg "4. 查看日志（Ctrl+C 退出）"; msg "5. 删除容器【数据卷保留】"; msg "0. 返回"
      local c; read -r -p "请输入你的选择: " c || return
      case "$c" in
        1) docker start "$name" ;; 2) docker stop "$name" ;; 3) docker restart "$name" ;;
        4) docker logs --tail 100 -f "$name" ;;
        5) confirm "删除容器 $name？" && { docker rm -f "$name" && ok "已删除 $name"; break; } ;;
        0) break ;; *) warn "无效的输入!" ;;
      esac
      pause
    done
  done
}
docker_image_menu() { # 4. 镜像管理
  while :; do
    title "Docker镜像管理"
    local img
    img=$(docker images --format '{{.Repository}}:{{.Tag}}  {{.Size}}  {{.ID}}' 2>/dev/null | docker_pick_list) || return
    img=${img%% *}
    confirm "删除镜像 $img？" && docker rmi "$img"
    pause
  done
}
docker_network_menu() { # 5. 网络管理
  while :; do
    title "Docker网络管理"
    docker network ls
    msg "1. 创建网络"; msg "2. 删除网络"; msg "0. 返回"
    local c n; read -r -p "请输入你的选择: " c || return
    case "$c" in
      1) read -r -p "网络名称: " n; [ -n "$n" ] && docker network create "$n" ;;
      2) n=$(docker network ls --format '{{.Name}}' | docker_pick_list) && confirm "删除网络 $n？" && docker network rm "$n" ;;
      0) return ;; *) warn "无效的输入!" ;;
    esac
    pause
  done
}
docker_volume_menu() { # 6. 卷管理
  while :; do
    title "Docker卷管理"
    local v
    v=$(docker volume ls --format '{{.Name}}' 2>/dev/null | docker_pick_list) || return
    confirm "删除数据卷 $v？（数据不可恢复）" && docker volume rm "$v"
    pause
  done
}
docker_daemon_set() { # 写 daemon.json 键值并重启 docker（python3 改 JSON）
  need_root || return
  mkdir -p /etc/docker
  python3 - "$1" "$2" <<'PYEOF'
import json,sys,os
p='/etc/docker/daemon.json'
d={}
if os.path.exists(p):
    try: d=json.load(open(p))
    except Exception: d={}
k,v=sys.argv[1],sys.argv[2]
if v=='__DELETE__': d.pop(k,None)
elif v in ('true','false'): d[k]=(v=='true')
elif v.startswith('['): d[k]=json.loads(v)
else: d[k]=v
json.dump(d,open(p,'w'),indent=2)
print(open(p).read())
PYEOF
  systemctl restart docker && ok "Docker 已重启，配置生效"
}
docker_mirror_menu() { # 8. 更换Docker源
  title "更换Docker源"
  msg "1. 官方源（清除加速）"
  msg "2. DockerProxy 加速"
  msg "3. 1ms 加速"
  msg "0. 返回"
  local c; read -r -p "请输入你的选择: " c || return
  case "$c" in
    1) docker_daemon_set registry-mirrors __DELETE__ ;;
    2) docker_daemon_set registry-mirrors '["https://dockerproxy.net"]' ;;
    3) docker_daemon_set registry-mirrors '["https://docker.1ms.run"]' ;;
    0) return ;; *) warn "无效的输入!" ;;
  esac
}
docker_menu() { # 同科技lion Docker管理布局与编号
  while :; do
    title "Docker管理"
    has docker && docker ps -a --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}' 2>/dev/null | head -15 || msg "Docker 未安装"
    sep
    msg "1.   安装更新Docker环境 ★"
    sep
    msg "2.   查看Docker全局状态 ★"
    sep
    msg "3.   Docker容器管理 ★"
    msg "4.   Docker镜像管理"
    msg "5.   Docker网络管理"
    msg "6.   Docker卷管理"
    sep
    msg "7.   清理无用的docker容器和镜像网络数据卷"
    sep
    msg "8.   更换Docker源"
    msg "9.   编辑daemon.json文件"
    sep
    msg "11.  开启Docker-ipv6访问"
    msg "12.  关闭Docker-ipv6访问"
    sep
    msg "19.  备份Docker环境（打包 /var/lib/docker）"
    msg "20.  卸载Docker环境"
    sep
    msg "0.   返回主菜单"
    sep
    local c; read -r -p "请输入你的选择: " c || return
    case "$c" in
      1) docker_install ;;
      2) has docker && docker_status || warn "先安装 Docker" ;;
      3) has docker && docker_ps_menu || warn "先安装 Docker" ;;
      4) has docker && docker_image_menu || warn "先安装 Docker" ;;
      5) has docker && docker_network_menu || warn "先安装 Docker" ;;
      6) has docker && docker_volume_menu || warn "先安装 Docker" ;;
      7) need_root && confirm "清理无用的容器/镜像/网络/数据卷？" && docker system prune -a --volumes -f ;;
      8) has docker && docker_mirror_menu || warn "先安装 Docker" ;;
      9) need_root && { mkdir -p /etc/docker; [ -f /etc/docker/daemon.json ] || echo '{}' > /etc/docker/daemon.json; ${EDITOR:-nano} /etc/docker/daemon.json; confirm "重启 Docker 使配置生效？" && systemctl restart docker; } ;;
      11) docker_daemon_set ipv6 true ;;
      12) docker_daemon_set ipv6 false ;;
      19) need_root && confirm "打包备份 /var/lib/docker 到 /root/docker-backup.tar.gz？" && { systemctl stop docker; tar -czf /root/docker-backup.tar.gz -C /var/lib docker; systemctl start docker; ok "备份完成 /root/docker-backup.tar.gz"; } ;;
      20) docker_uninstall ;;
      0) return ;;
      *) warn "无效的输入!" ;;
    esac
    pause
  done
}

# ---------- 4. 网络测试 ----------
net_menu() {
  while :; do
    title "网络测试"
    msg "1. ping 常用目标"
    msg "2. 下载测速"
    msg "3. IP 信息"
    msg "4. 端口监听"
    msg "5. 回程路由"
    msg "0. 返回"
    local c; read -r -p "请输入数字 :" c || return
    case "$c" in
      1) for h in 8.8.8.8 1.1.1.1 www.google.com; do
           msg "--- ping $h"; ping -c 4 -W 2 "$h" 2>/dev/null | tail -2 || warn "$h 不通"; done ;;
      2) msg "下载测速（Cloudflare 100MB，测速即停）..."
         curl -o /dev/null -s --max-time 20 -w '平均速度: %{speed_download} B/s  用时: %{time_total}s\n' \
           'https://speed.cloudflare.com/__down?bytes=100000000' || warn "测速失败" ;;
      3) msg "IPv4: $(public_ip 4)"; msg "IPv6: $(public_ip 6)"
         curl -s --max-time 5 https://ipinfo.io/json 2>/dev/null | head -20 ;;
      4) has ss && ss -tulnp 2>/dev/null | head -40 || ss -tuln | head -40 ;;
      5) local t; read -r -p "目标 IP/域名（回车 8.8.8.8，0=返回）: " t; [ "$t" = 0 ] && { pause; continue; }; t="${t:-8.8.8.8}"
         if has mtr; then mtr -rwc 5 "$t"
         elif has traceroute; then traceroute -w 2 -q 1 "$t"
         elif has tracepath; then tracepath "$t"
         else warn "无 mtr/traceroute/tracepath，请先装常用工具"; fi ;;
      0) return ;; *) warn "无效选择" ;;
    esac
    pause
  done
}

# ---------- 5/6. 节点（sing-box） ----------
# state.env 保存全部节点参数，改端口/增删协议/SNI 切换都靠它重新生成配置与链接
load_state() { [ -f "$STATE" ] && . "$STATE"; CERT_CN="${CERT_CN:-www.microsoft.com}"; HY2_HOP="${HY2_HOP:-}"; TUIC_HOP="${TUIC_HOP:-}"; NODE_FLAG="${NODE_FLAG:-}"; ENABLE_SNELL="${ENABLE_SNELL:-0}"; }
save_state() {
  mkdir -p "$GGBOX_DIR"
  {
    for v in UUID PASSWORD PORT_REALITY PORT_HY2 PORT_TUIC PORT_VMESS PORT_ANYTLS \
             PORT_SS PORT_SOCKS REALITY_PRIV REALITY_PUB SHORT_ID SNI CERT_CN WS_PATH \
             SS_PASSWORD SOCKS_USER SOCKS_PASS ENABLE_ANYTLS ENABLE_SS ENABLE_SOCKS \
             PORT_SNELL SNELL_PSK ENABLE_SNELL \
             ARGO_DOMAIN SUB_PORT SUB_TOKEN SUB_DOMAIN HY2_HOP TUIC_HOP NODE_FLAG; do
      printf '%s=%q\n' "$v" "${!v:-}"
    done
  } >"$STATE"
  chmod 600 "$STATE"
}
init_state() { # 首次生成参数（已有则保留）
  load_state
  UUID="${UUID:-$("$GGBOX_BIN" generate uuid 2>/dev/null || cat /proc/sys/kernel/random/uuid)}"
  PASSWORD="${PASSWORD:-$(rand_str 16)}"
  PORT_REALITY="${PORT_REALITY:-$(rand_port)}"
  PORT_HY2="${PORT_HY2:-$(rand_port)}"
  PORT_TUIC="${PORT_TUIC:-$(rand_port)}"
  PORT_VMESS="${PORT_VMESS:-$(rand_port)}"
  PORT_ANYTLS="${PORT_ANYTLS:-$(rand_port)}"
  PORT_SS="${PORT_SS:-$(rand_port)}"
  PORT_SOCKS="${PORT_SOCKS:-$(rand_port)}"
  PORT_SNELL="${PORT_SNELL:-$(rand_port)}"
  SNELL_PSK="${SNELL_PSK:-$(rand_str 32)}"   # Snell v6 PSK 要求 12-255 字节
  SNI="${SNI:-www.microsoft.com}"
  SHORT_ID="${SHORT_ID:-$(openssl rand -hex 8 2>/dev/null || rand_str 16)}"
  WS_PATH="${WS_PATH:-/$(rand_str 8)}"
  SS_PASSWORD="${SS_PASSWORD:-$(openssl rand -base64 16 2>/dev/null)}"
  SOCKS_USER="${SOCKS_USER:-gg$(rand_str 4)}"
  SOCKS_PASS="${SOCKS_PASS:-$(rand_str 12)}"
  ENABLE_ANYTLS="${ENABLE_ANYTLS:-0}"; ENABLE_SS="${ENABLE_SS:-0}"; ENABLE_SOCKS="${ENABLE_SOCKS:-0}"; ENABLE_SNELL="${ENABLE_SNELL:-0}"
  if [ -z "${REALITY_PRIV:-}" ]; then
    local kp
    kp=$("$GGBOX_BIN" generate reality-keypair) || { err "生成 Reality 密钥失败"; return 1; }
    REALITY_PRIV=$(echo "$kp" | awk '/PrivateKey/{print $2}')
    REALITY_PUB=$(echo "$kp" | awk '/PublicKey/{print $2}')
  fi
  save_state
}
ensure_singbox() { # 从官方 GitHub Release 下载内核到 $GGBOX_BIN
  [ -x "$GGBOX_BIN" ] && return 0
  need_root || return 1
  local arch tag url tmp
  case "$(uname -m)" in
    x86_64|amd64) arch=amd64 ;; aarch64|arm64) arch=arm64 ;;
    *) err "不支持的架构 $(uname -m)"; return 1 ;;
  esac
  tag=$(curl -s --max-time 10 https://api.github.com/repos/SagerNet/sing-box/releases/latest \
        | grep -m1 '"tag_name"' | cut -d'"' -f4)
  [ -n "$tag" ] || { err "获取 sing-box 最新版失败（网络？）"; return 1; }
  url="https://github.com/SagerNet/sing-box/releases/download/$tag/sing-box-${tag#v}-linux-$arch.tar.gz"
  msg "下载 sing-box $tag ($arch)..."
  tmp=$(mktemp -d)
  curl -fsSL --max-time 120 -o "$tmp/sb.tar.gz" "$url" || { err "下载失败"; rm -rf "$tmp"; return 1; }
  tar -xzf "$tmp/sb.tar.gz" -C "$tmp" || { err "解压失败"; rm -rf "$tmp"; return 1; }
  mkdir -p "$(dirname "$GGBOX_BIN")"
  install -m 755 "$tmp"/sing-box-*/sing-box "$GGBOX_BIN" || { err "安装内核失败"; rm -rf "$tmp"; return 1; }
  rm -rf "$tmp"
  ok "sing-box 已安装：$("$GGBOX_BIN" version | head -1)"
}
cert_cn_of() { # 读现有证书 CN（读不到输出空）
  has openssl || return 0
  openssl x509 -noout -subject -nameopt RFC2253 -in "$CERT_DIR/cert.pem" 2>/dev/null \
    | sed -n 's/.*CN=\([^,]*\).*/\1/p'
}
cert_fingerprint() { # 证书 SHA256 指纹（冒号转 %3A，供 hy2 链接 pinSHA256）
  has openssl || return 0
  openssl x509 -noout -fingerprint -sha256 -in "$CERT_DIR/cert.pem" 2>/dev/null \
    | cut -d= -f2 | tr ':' '%' | sed 's/%/%3A/g'
}
gen_cert() { # hy2/tuic/anytls 自签证书；现有证书 CN 与 $CERT_CN 一致则保留（指纹稳定），不一致才重生成
  mkdir -p "$CERT_DIR"
  if [ -f "$CERT_DIR/cert.pem" ] && [ -f "$CERT_DIR/key.pem" ]; then
    local cur; cur=$(cert_cn_of)
    [ -z "$cur" ] || [ "$cur" = "$CERT_CN" ] && return 0
    msg "证书域名 $cur → $CERT_CN，重新生成自签证书..."
  fi
  has openssl || pkg_install openssl || return 1
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$CERT_DIR/key.pem" -out "$CERT_DIR/cert.pem" \
    -subj "/CN=$CERT_CN" -addext "subjectAltName=DNS:$CERT_CN" >/dev/null 2>&1 \
    || openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$CERT_DIR/key.pem" -out "$CERT_DIR/cert.pem" -subj "/CN=$CERT_CN" >/dev/null 2>&1 \
    || { err "生成自签证书失败"; return 1; }
  chmod 600 "$CERT_DIR/key.pem"
}
write_config() { # 按 state 生成 config.json（DNS/路由带 gg 实测修复设置）
  load_state
  local extra=""
  [ "$ENABLE_ANYTLS" = 1 ] && extra="$extra,
    {\"type\":\"anytls\",\"tag\":\"anytls-in\",\"listen\":\"::\",\"listen_port\":$PORT_ANYTLS,
     \"users\":[{\"name\":\"gg\",\"password\":\"$PASSWORD\"}],
     \"tls\":{\"enabled\":true,\"certificate_path\":\"$CERT_DIR/cert.pem\",\"key_path\":\"$CERT_DIR/key.pem\"}}"
  [ "$ENABLE_SS" = 1 ] && extra="$extra,
    {\"type\":\"shadowsocks\",\"tag\":\"ss-in\",\"listen\":\"::\",\"listen_port\":$PORT_SS,
     \"method\":\"2022-blake3-aes-128-gcm\",\"password\":\"$SS_PASSWORD\"}"
  [ "$ENABLE_SNELL" = 1 ] && extra="$extra,
    {\"type\":\"snell\",\"tag\":\"snell-in\",\"listen\":\"::\",\"listen_port\":$PORT_SNELL,
     \"version\":6,\"psk\":\"$SNELL_PSK\",\"mode\":\"default\"}"
  [ "$ENABLE_SOCKS" = 1 ] && extra="$extra,
    {\"type\":\"socks\",\"tag\":\"socks-in\",\"listen\":\"::\",\"listen_port\":$PORT_SOCKS,
     \"users\":[{\"username\":\"$SOCKS_USER\",\"password\":\"$SOCKS_PASS\"}]}"
  mkdir -p "$GGBOX_DIR"
  cat >"$CONF" <<EOF
{
  "log": {"level": "info", "timestamp": true},
  "dns": {
    "servers": [{"type": "udp", "tag": "google", "server": "8.8.8.8"}],
    "strategy": "ipv4_only",
    "final": "google"
  },
  "inbounds": [
    {"type": "vless", "tag": "reality-in", "listen": "::", "listen_port": $PORT_REALITY,
     "users": [{"name": "gg", "uuid": "$UUID", "flow": "xtls-rprx-vision"}],
     "tls": {"enabled": true, "server_name": "$SNI",
       "reality": {"enabled": true,
         "handshake": {"server": "$SNI", "server_port": 443},
         "private_key": "$REALITY_PRIV", "short_id": ["$SHORT_ID"]}}},
    {"type": "hysteria2", "tag": "hy2-in", "listen": "::", "listen_port": $PORT_HY2,
     "users": [{"name": "gg", "password": "$PASSWORD"}],
     "masquerade": "https://$CERT_CN",
     "tls": {"enabled": true, "alpn": ["h3"],
       "certificate_path": "$CERT_DIR/cert.pem", "key_path": "$CERT_DIR/key.pem"}},
    {"type": "tuic", "tag": "tuic-in", "listen": "::", "listen_port": $PORT_TUIC,
     "users": [{"name": "gg", "uuid": "$UUID", "password": "$PASSWORD"}],
     "congestion_control": "bbr",
     "tls": {"enabled": true, "alpn": ["h3"],
       "certificate_path": "$CERT_DIR/cert.pem", "key_path": "$CERT_DIR/key.pem"}},
    {"type": "vmess", "tag": "vmess-in", "listen": "::", "listen_port": $PORT_VMESS,
     "users": [{"name": "gg", "uuid": "$UUID", "alterId": 0}],
     "transport": {"type": "ws", "path": "$WS_PATH"}}$extra
  ],
  "outbounds": [{"type": "direct", "tag": "direct"}],
  "route": {
    "rules": [
      {"action": "sniff"},
      {"action": "resolve", "strategy": "ipv4_only"}
    ],
    "auto_detect_interface": true,
    "final": "direct"
  }
}
EOF
  chmod 600 "$CONF"
}
node_ip() { # 链接里用的服务器地址（优先 v4）
  local ip; ip=$(public_ip 4)
  [ "$ip" = "未知" ] && ip=$(public_ip 6)
  echo "$ip"
}
write_links() { # 生成全部节点链接 + base64 订阅
  load_state
  local ip host vmess_json pin mport="" fp="" pp=""
  # 节点名国旗前缀（手动指定，纠正小火箭等客户端按 IP 库误判国旗，如澳洲机显示台湾）
  [ -n "${NODE_FLAG:-}" ] && { fp="${NODE_FLAG}%20"; pp="${NODE_FLAG} "; }
  ip=$(node_ip); host="$ip"
  pin=$(cert_fingerprint); [ -n "$pin" ] && pin="&pinSHA256=$pin"
  [ -n "${HY2_HOP:-}" ] && mport="&mport=$HY2_HOP"   # HY2 端口跳跃范围（TUIC 链接不带 mport，见端口跳跃菜单说明）
  case "$ip" in *:*) host="[$ip]" ;; esac   # IPv6 加括号
  {
    echo "vless://$UUID@$host:$PORT_REALITY?encryption=none&flow=xtls-rprx-vision&security=reality&sni=$SNI&fp=chrome&pbk=$REALITY_PUB&sid=$SHORT_ID&type=tcp#${fp}Reality"
    echo "hysteria2://$PASSWORD@$host:$PORT_HY2?sni=$CERT_CN&insecure=1$pin$mport#${fp}Hysteria2"
    echo "tuic://$UUID:$PASSWORD@$host:$PORT_TUIC?sni=$CERT_CN&congestion_control=bbr&alpn=h3&allow_insecure=1#${fp}TUIC"
    # TUIC 链接无 mport 字段：跳跃开启时额外生成一个范围内端口的节点，客户端直接选它
    if [ -n "${TUIC_HOP:-}" ]; then
      echo "tuic://$UUID:$PASSWORD@$host:${TUIC_HOP%%-*}?sni=$CERT_CN&congestion_control=bbr&alpn=h3&allow_insecure=1#${fp}TUIC-跳跃${TUIC_HOP}"
    fi
    if [ -n "${ARGO_DOMAIN:-}" ]; then
      vmess_json="{\"v\":\"2\",\"ps\":\"${pp}VMess-Argo\",\"add\":\"$ARGO_DOMAIN\",\"port\":\"443\",\"id\":\"$UUID\",\"aid\":\"0\",\"scy\":\"auto\",\"net\":\"ws\",\"type\":\"none\",\"host\":\"$ARGO_DOMAIN\",\"path\":\"$WS_PATH\",\"tls\":\"tls\",\"sni\":\"$ARGO_DOMAIN\"}"
    else
      vmess_json="{\"v\":\"2\",\"ps\":\"${pp}VMess-WS\",\"add\":\"$ip\",\"port\":\"$PORT_VMESS\",\"id\":\"$UUID\",\"aid\":\"0\",\"scy\":\"auto\",\"net\":\"ws\",\"type\":\"none\",\"host\":\"\",\"path\":\"$WS_PATH\",\"tls\":\"\",\"sni\":\"\"}"
    fi
    echo "vmess://$(printf '%s' "$vmess_json" | base64 -w0)"
    [ "$ENABLE_ANYTLS" = 1 ] && \
      echo "anytls://$PASSWORD@$host:$PORT_ANYTLS?sni=$CERT_CN&insecure=1#${fp}AnyTLS"
    [ "$ENABLE_SS" = 1 ] && \
      echo "ss://$(printf '%s' "2022-blake3-aes-128-gcm:$SS_PASSWORD" | base64 -w0)@$host:$PORT_SS#${fp}SS2022"
    if [ "$ENABLE_SNELL" = 1 ]; then
      # 小火箭格式（fscarmen 实测写法）：base64("chacha20-ietf-poly1305:PSK@host:port")，明文 PSK@host 导入后密码为空
      local snell_b64; snell_b64=$(printf 'chacha20-ietf-poly1305:%s@%s:%s' "$SNELL_PSK" "$host" "$PORT_SNELL" | base64 -w0)
      echo "snell://$snell_b64?tfo=1&version=6&reuse=1&mode=default&udp=1#${fp}Snell-v6"
    fi
    [ "$ENABLE_SOCKS" = 1 ] && \
      echo "socks://$(printf '%s' "$SOCKS_USER:$SOCKS_PASS" | base64 -w0)@$host:$PORT_SOCKS#${fp}Socks5"
  } >"$LINKS"
  base64 -w0 "$LINKS" >"$SUBFILE"; echo >>"$SUBFILE"
  write_clash "$ip" "$pp"
  write_sbox_client "$ip" "$pp"
  chmod 600 "$LINKS" "$SUBFILE" "$CLASHFILE" "$SBOXFILE"
  # 订阅 HTTP 已开启时同步 www 副本（切免流/改端口后订阅链接内容自动最新）
  if [ -n "${SUB_TOKEN:-}" ] && [ -d "$GGBOX_DIR/www/$SUB_TOKEN" ]; then
    cp "$SUBFILE" "$GGBOX_DIR/www/$SUB_TOKEN/sub.txt"
    cp "$CLASHFILE" "$GGBOX_DIR/www/$SUB_TOKEN/clmi.yaml"
    cp "$SBOXFILE" "$GGBOX_DIR/www/$SUB_TOKEN/sbox.json"
  fi
}
write_clash() { # Clash/Mihomo 订阅 clmi.yaml（Snell v6 Mihomo 不支持，不放入）
  local ip="$1" pp="$2" pin_yaml=""
  local pin; pin=$(cert_fingerprint | sed 's/%3A/:/g') # Clash fingerprint 要原始冒号格式，不能用链接的 %3A 编码
  [ -n "$pin" ] && pin_yaml="    fingerprint: "$pin""
  {
    echo "mixed-port: 7890"
    echo "allow-lan: false"
    echo "mode: rule"
    echo "log-level: info"
    echo "ipv6: false"
    echo "dns:"
    echo "  enable: true"
    echo "  enhanced-mode: fake-ip"
    echo "  nameserver: [https://dns.google/dns-query, https://cloudflare-dns.com/dns-query]"
    echo "proxies:"
    echo "  - name: \"${pp}Reality\""
    echo "    type: vless"
    echo "    server: $ip"
    echo "    port: $PORT_REALITY"
    echo "    uuid: $UUID"
    echo "    network: tcp"
    echo "    tls: true"
    echo "    udp: true"
    echo "    flow: xtls-rprx-vision"
    echo "    servername: $SNI"
    echo "    client-fingerprint: chrome"
    echo "    reality-opts:"
    echo "      public-key: $REALITY_PUB"
    echo "      short-id: $SHORT_ID"
    echo "  - name: \"${pp}Hysteria2\""
    echo "    type: hysteria2"
    echo "    server: $ip"
    echo "    port: $PORT_HY2"
    [ -n "${HY2_HOP:-}" ] && echo "    ports: \"$HY2_HOP\""
    echo "    password: $PASSWORD"
    echo "    sni: $CERT_CN"
    echo "    skip-cert-verify: true"
    [ -n "$pin_yaml" ] && echo "$pin_yaml"
    echo "  - name: \"${pp}TUIC\""
    echo "    type: tuic"
    echo "    server: $ip"
    echo "    port: $PORT_TUIC"
    echo "    uuid: $UUID"
    echo "    password: $PASSWORD"
    echo "    sni: $CERT_CN"
    echo "    alpn: [h3]"
    echo "    skip-cert-verify: true"
    echo "    congestion-controller: bbr"
    if [ -n "${ARGO_DOMAIN:-}" ]; then
      echo "  - name: \"${pp}VMess-Argo\""
      echo "    type: vmess"
      echo "    server: $ARGO_DOMAIN"
      echo "    port: 443"
      echo "    uuid: $UUID"
      echo "    alterId: 0"
      echo "    cipher: auto"
      echo "    network: ws"
      echo "    tls: true"
      echo "    servername: $ARGO_DOMAIN"
      echo "    ws-opts:"
      echo "      path: $WS_PATH"
      echo "      headers: {Host: $ARGO_DOMAIN}"
    else
      echo "  - name: \"${pp}VMess-WS\""
      echo "    type: vmess"
      echo "    server: $ip"
      echo "    port: $PORT_VMESS"
      echo "    uuid: $UUID"
      echo "    alterId: 0"
      echo "    cipher: auto"
      echo "    network: ws"
      echo "    ws-opts:"
      echo "      path: $WS_PATH"
    fi
    if [ "$ENABLE_ANYTLS" = 1 ]; then
      echo "  - name: \"${pp}AnyTLS\""
      echo "    type: anytls"
      echo "    server: $ip"
      echo "    port: $PORT_ANYTLS"
      echo "    password: $PASSWORD"
      echo "    sni: $CERT_CN"
      echo "    skip-cert-verify: true"
      echo "    udp: true"
    fi
    if [ "$ENABLE_SS" = 1 ]; then
      echo "  - name: \"${pp}SS2022\""
      echo "    type: ss"
      echo "    server: $ip"
      echo "    port: $PORT_SS"
      echo "    cipher: 2022-blake3-aes-128-gcm"
      echo "    password: $SS_PASSWORD"
      echo "    udp: true"
    fi
    if [ "$ENABLE_SOCKS" = 1 ]; then
      echo "  - name: \"${pp}Socks5\""
      echo "    type: socks5"
      echo "    server: $ip"
      echo "    port: $PORT_SOCKS"
      echo "    username: $SOCKS_USER"
      echo "    password: $SOCKS_PASS"
      echo "    udp: true"
    fi
    # 三个基础代理组（同 Clash Verge 常用配置）：负载均衡 / 自动选择 / 选择代理节点
    local names=("${pp}Reality" "${pp}Hysteria2" "${pp}TUIC")
    [ -n "${ARGO_DOMAIN:-}" ] && names+=("${pp}VMess-Argo") || names+=("${pp}VMess-WS")
    [ "$ENABLE_ANYTLS" = 1 ] && names+=("${pp}AnyTLS")
    [ "$ENABLE_SS" = 1 ] && names+=("${pp}SS2022")
    [ "$ENABLE_SOCKS" = 1 ] && names+=("${pp}Socks5")
    echo "proxy-groups:"
    echo "  - name: 负载均衡"
    echo "    type: load-balance"
    echo "    strategy: consistent-hashing"
    echo "    url: https://www.gstatic.com/generate_204"
    echo "    interval: 300"
    echo "    proxies:"
    for n in "${names[@]}"; do echo "      - \"$n\""; done
    echo "  - name: 自动选择"
    echo "    type: url-test"
    echo "    url: https://www.gstatic.com/generate_204"
    echo "    interval: 300"
    echo "    tolerance: 50"
    echo "    proxies:"
    for n in "${names[@]}"; do echo "      - \"$n\""; done
    echo "  - name: 🌐选择代理节点"
    echo "    type: select"
    echo "    proxies:"
    echo "      - 自动选择"
    echo "      - 负载均衡"
    for n in "${names[@]}"; do echo "      - \"$n\""; done
    echo "      - DIRECT"
    echo "rules:"
    echo "  - MATCH,🌐选择代理节点"
  } >"$CLASHFILE"
}
write_sbox_client() { # sing-box 客户端订阅 sbox.json（含 Snell v6）
  local ip="$1" pp="$2" pin_json=""
  # sing-box 的 pin 要 base64 原始字节（不是冒号十六进制），从证书公钥现算
  local pin_b64=""
  [ -f "$CERT_DIR/cert.pem" ] && pin_b64=$(openssl x509 -in "$CERT_DIR/cert.pem" -pubkey -noout 2>/dev/null | openssl pkey -pubin -outform der 2>/dev/null | openssl dgst -sha256 -binary 2>/dev/null | base64 -w0)
  [ -n "$pin_b64" ] && pin_json=",\"certificate_public_key_sha256\":[\"$pin_b64\"]"
  local obs="" tags=""
  obs="$obs{\"type\":\"vless\",\"tag\":\"${pp}Reality\",\"server\":\"$ip\",\"server_port\":$PORT_REALITY,\"uuid\":\"$UUID\",\"flow\":\"xtls-rprx-vision\",\"tls\":{\"enabled\":true,\"server_name\":\"$SNI\",\"utls\":{\"enabled\":true,\"fingerprint\":\"chrome\"},\"reality\":{\"enabled\":true,\"public_key\":\"$REALITY_PUB\",\"short_id\":\"$SHORT_ID\"}}}"
  tags="$tags\"${pp}Reality\""
  local hy2ports=""
  [ -n "${HY2_HOP:-}" ] && hy2ports=",\"server_ports\":[\"${HY2_HOP%%-*}:${HY2_HOP##*-}\"]"
  obs="$obs,{\"type\":\"hysteria2\",\"tag\":\"${pp}Hysteria2\",\"server\":\"$ip\",\"server_port\":$PORT_HY2$hy2ports,\"password\":\"$PASSWORD\",\"tls\":{\"enabled\":true,\"server_name\":\"$CERT_CN\",\"insecure\":true$pin_json}}"
  tags="$tags,\"${pp}Hysteria2\""
  obs="$obs,{\"type\":\"tuic\",\"tag\":\"${pp}TUIC\",\"server\":\"$ip\",\"server_port\":$PORT_TUIC,\"uuid\":\"$UUID\",\"password\":\"$PASSWORD\",\"congestion_control\":\"bbr\",\"tls\":{\"enabled\":true,\"server_name\":\"$CERT_CN\",\"insecure\":true,\"alpn\":[\"h3\"]}}"
  tags="$tags,\"${pp}TUIC\""
  if [ -n "${ARGO_DOMAIN:-}" ]; then
    obs="$obs,{\"type\":\"vmess\",\"tag\":\"${pp}VMess-Argo\",\"server\":\"$ARGO_DOMAIN\",\"server_port\":443,\"uuid\":\"$UUID\",\"security\":\"auto\",\"transport\":{\"type\":\"ws\",\"path\":\"$WS_PATH\",\"headers\":{\"Host\":\"$ARGO_DOMAIN\"}},\"tls\":{\"enabled\":true,\"server_name\":\"$ARGO_DOMAIN\"}}"
    tags="$tags,\"${pp}VMess-Argo\""
  else
    obs="$obs,{\"type\":\"vmess\",\"tag\":\"${pp}VMess-WS\",\"server\":\"$ip\",\"server_port\":$PORT_VMESS,\"uuid\":\"$UUID\",\"security\":\"auto\",\"transport\":{\"type\":\"ws\",\"path\":\"$WS_PATH\"}}"
    tags="$tags,\"${pp}VMess-WS\""
  fi
  if [ "$ENABLE_ANYTLS" = 1 ]; then
    obs="$obs,{\"type\":\"anytls\",\"tag\":\"${pp}AnyTLS\",\"server\":\"$ip\",\"server_port\":$PORT_ANYTLS,\"password\":\"$PASSWORD\",\"tls\":{\"enabled\":true,\"server_name\":\"$CERT_CN\",\"insecure\":true}}"
    tags="$tags,\"${pp}AnyTLS\""
  fi
  if [ "$ENABLE_SS" = 1 ]; then
    obs="$obs,{\"type\":\"shadowsocks\",\"tag\":\"${pp}SS2022\",\"server\":\"$ip\",\"server_port\":$PORT_SS,\"method\":\"2022-blake3-aes-128-gcm\",\"password\":\"$SS_PASSWORD\"}"
    tags="$tags,\"${pp}SS2022\""
  fi
  if [ "$ENABLE_SNELL" = 1 ]; then
    obs="$obs,{\"type\":\"snell\",\"tag\":\"${pp}Snell-v6\",\"server\":\"$ip\",\"server_port\":$PORT_SNELL,\"version\":6,\"psk\":\"$SNELL_PSK\",\"mode\":\"default\"}"
    tags="$tags,\"${pp}Snell-v6\""
  fi
  if [ "$ENABLE_SOCKS" = 1 ]; then
    obs="$obs,{\"type\":\"socks\",\"tag\":\"${pp}Socks5\",\"server\":\"$ip\",\"server_port\":$PORT_SOCKS,\"version\":\"5\",\"username\":\"$SOCKS_USER\",\"password\":\"$SOCKS_PASS\"}"
    tags="$tags,\"${pp}Socks5\""
  fi
  cat >"$SBOXFILE" <<EOF
{
  "log": {"level": "info"},
  "dns": {"servers": [{"type": "udp", "tag": "local", "server": "223.5.5.5"}, {"type": "https", "tag": "google", "server": "dns.google", "domain_resolver": "local", "detour": "GG"}], "strategy": "ipv4_only", "final": "google"},
  "inbounds": [{"type": "mixed", "tag": "mixed-in", "listen": "127.0.0.1", "listen_port": 2080}],
  "outbounds": [
    {"type": "selector", "tag": "GG", "outbounds": [$tags], "default": "${pp}Reality"},
    $obs,
    {"type": "direct", "tag": "direct"}
  ],
  "route": {"rules": [{"action": "sniff"}, {"action": "resolve", "strategy": "ipv4_only"}], "final": "GG", "auto_detect_interface": true, "default_domain_resolver": "local"}
}
EOF
}
show_links() {
  [ -f "$LINKS" ] || { warn "尚未搭建节点"; return; }
  title "节点链接"; cat "$LINKS"
  load_state
  if [ -n "${SUB_TOKEN:-}" ] && [ -n "${SUB_PORT:-}" ]; then
    title "订阅地址（本地IP）"
    msg "Clash/Mihomo本地IP订阅地址：http://$(node_ip):$SUB_PORT/$SUB_TOKEN/clmi.yaml"
    msg "Sing-box本地IP订阅地址：http://$(node_ip):$SUB_PORT/$SUB_TOKEN/sbox.json"
    msg "聚合协议本地IP订阅地址：http://$(node_ip):$SUB_PORT/$SUB_TOKEN/sub.txt"
    warn "明文 HTTP + 随机 token，链接别外传；云厂商安全列表需放行 TCP $SUB_PORT"
    if [ -n "${SUB_DOMAIN:-}" ]; then
      title "订阅地址（HTTPS）"
      msg "Clash/Mihomo订阅地址：https://$SUB_DOMAIN/$SUB_TOKEN/clmi.yaml"
      msg "Sing-box订阅地址：https://$SUB_DOMAIN/$SUB_TOKEN/sbox.json"
      msg "聚合协议订阅地址：https://$SUB_DOMAIN/$SUB_TOKEN/sub.txt"
    fi
  else
    title "base64 订阅内容"; cat "$SUBFILE"
  fi
  msg "文件位置：$LINKS / $SUBFILE / $CLASHFILE / $SBOXFILE"
}
install_service() {
  mkdir -p "$SYSTEMD_DIR"
  has systemctl || { warn "无 systemd，手动运行：$GGBOX_BIN run -c $CONF"; return; }
  cat >"$SYSTEMD_DIR/$SERVICE.service" <<EOF
[Unit]
Description=gg sing-box
After=network.target
[Service]
ExecStart=$GGBOX_BIN run -c $CONF -D $GGBOX_DIR
Restart=on-failure
RestartSec=3
LimitNOFILE=1048576
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable "$SERVICE" >/dev/null 2>&1
  systemctl restart "$SERVICE"
  sleep 1
  svc_active "$SERVICE" && ok "节点服务运行中" || { err "服务启动失败，看日志：journalctl -u $SERVICE -n 50"; }
}
open_fw_ports() { # ufw 活跃时放行节点端口
  load_state
  if has ufw && ufw status 2>/dev/null | grep -q 'Status: active'; then
    ufw allow "$PORT_REALITY/tcp" >/dev/null; ufw allow "$PORT_VMESS/tcp" >/dev/null
    ufw allow "$PORT_HY2/udp" >/dev/null; ufw allow "$PORT_TUIC/udp" >/dev/null
    [ "$ENABLE_ANYTLS" = 1 ] && ufw allow "$PORT_ANYTLS/tcp" >/dev/null
    [ "$ENABLE_SS" = 1 ] && { ufw allow "$PORT_SS/tcp" >/dev/null; ufw allow "$PORT_SS/udp" >/dev/null; }
    [ "$ENABLE_SOCKS" = 1 ] && ufw allow "$PORT_SOCKS/tcp" >/dev/null
    [ "$ENABLE_SNELL" = 1 ] && { ufw allow "$PORT_SNELL/tcp" >/dev/null; ufw allow "$PORT_SNELL/udp" >/dev/null; }
    [ -n "${HY2_HOP:-}" ] && ufw allow "${HY2_HOP/-/:}/udp" >/dev/null
    [ -n "${TUIC_HOP:-}" ] && ufw allow "${TUIC_HOP/-/:}/udp" >/dev/null
    ok "ufw 已放行节点端口"
  fi
}
oracle_warn() {
  load_state
  warn "重要：甲骨文等云厂商还要在控制台「安全列表/防火墙」放行以下端口，否则不通："
  msg "  TCP: $PORT_REALITY(Reality) $PORT_VMESS(VMess)$([ "$ENABLE_ANYTLS" = 1 ] && echo " $PORT_ANYTLS(AnyTLS)")$([ "$ENABLE_SS" = 1 ] && echo " $PORT_SS(SS2022)")$([ "$ENABLE_SOCKS" = 1 ] && echo " $PORT_SOCKS(Socks5)")$([ "$ENABLE_SNELL" = 1 ] && echo " $PORT_SNELL(Snell-v6)")"
  msg "  UDP: $PORT_HY2(Hysteria2) $PORT_TUIC(TUIC)$([ "$ENABLE_SS" = 1 ] && echo " $PORT_SS(SS2022)")"
  [ -n "${HY2_HOP:-}" ] && msg "  UDP 跳跃范围: $HY2_HOP(Hysteria2 端口跳跃，整个范围都要放行)"
  [ -n "${TUIC_HOP:-}" ] && msg "  UDP 跳跃范围: $TUIC_HOP(TUIC 端口跳跃，整个范围都要放行)"
  msg "  TUIC/HY2 是 UDP，只放 TCP 的话这两个协议用不了。"
}
HOP_LAST_OK=1
apply_nodes() { # 重新生成配置+链接并重启服务
  gen_cert && write_config && write_links
  "$GGBOX_BIN" check -c "$CONF" || { err "配置校验失败，未重启"; return 1; }
  open_fw_ports
  install_service
  load_state
  HOP_LAST_OK=1
  if [ -n "${HY2_HOP:-}" ] || [ -n "${TUIC_HOP:-}" ]; then
    hop_apply_all || { HOP_LAST_OK=0; err "端口跳跃规则下发失败（节点本身已启动，跳跃暂不生效）"; }
  fi
}
build_nodes() {
  need_root || return
  title "一键搭建节点（七协议默认全开）"
  msg "VLESS-Reality / Hysteria2 / TUIC / VMess-WS / AnyTLS / SS2022 / Snell v6"
  msg "Socks5 不默认搭建，需要时在节点管理里单独开启"
  ensure_singbox || return
  init_state || return
  load_state
  PORT_REALITY=$(ask_port "Reality(TCP)" "$PORT_REALITY");    [ "$PORT_REALITY" = 0 ] && { msg "已取消搭建，未做修改"; return; }
  PORT_HY2=$(ask_port "Hysteria2(UDP)" "$PORT_HY2");         [ "$PORT_HY2" = 0 ] && { msg "已取消搭建，未做修改"; return; }
  PORT_TUIC=$(ask_port "TUIC(UDP)" "$PORT_TUIC");            [ "$PORT_TUIC" = 0 ] && { msg "已取消搭建，未做修改"; return; }
  PORT_VMESS=$(ask_port "VMess-WS(TCP)" "$PORT_VMESS");      [ "$PORT_VMESS" = 0 ] && { msg "已取消搭建，未做修改"; return; }
  msg "SNI 当前：$SNI（一键免流可在节点管理里切，全协议同步）"
  ENABLE_ANYTLS=1; ENABLE_SS=1; ENABLE_SNELL=1   # 七协议默认全开
  HY2_HOP="${HY2_HOP:-20000-22999}"; TUIC_HOP="${TUIC_HOP:-30000-32999}"   # 端口跳跃默认开启
  PORT_SNELL="${PORT_SNELL:-$(rand_port)}"; SNELL_PSK="${SNELL_PSK:-$(rand_str 32)}"
  save_state
  apply_nodes || return
  hop_service_sync   # 跳跃规则开机恢复（gg-hop.service）
  sub_server_enable   # 默认生成订阅链接（Clash/Sing-box/聚合三份）
  show_links
  oracle_warn
}

node_status() {
  if svc_active "$SERVICE"; then ok "节点服务运行中"; else warn "节点服务未运行"; fi
  [ -x "$GGBOX_BIN" ] && msg "内核：$("$GGBOX_BIN" version 2>/dev/null | head -1)"
  load_state
  [ -n "${PORT_REALITY:-}" ] && kv "节点端口" "Reality $PORT_REALITY/tcp · HY2 $PORT_HY2/udp · TUIC $PORT_TUIC/udp · VMess $PORT_VMESS/tcp · SNI $SNI"
  [ "$ENABLE_SNELL" = 1 ] && msg "Snell v6：$PORT_SNELL/tcp（mode=default）"
  [ -n "${HY2_HOP:-}" ] && msg "HY2 端口跳跃：$HY2_HOP -> $PORT_HY2"
  [ -n "${TUIC_HOP:-}" ] && msg "TUIC 端口跳跃：$TUIC_HOP -> $PORT_TUIC"
}
change_port() {
  need_root || return; load_state
  msg "1. Reality"
  msg "2. Hysteria2"
  msg "3. TUIC"
  msg "4. VMess"
  msg "5. AnyTLS"
  msg "6. SS2022"
  msg "7. Socks5"
  msg "8. Snell"
  msg "0. 返回"
  local c p old_hy2="$PORT_HY2" old_tuic="$PORT_TUIC"
  read -r -p "改哪个: " c || return
  [ "$c" = 0 ] && return
  read -r -p "新端口（0=返回）: " p; [ "$p" = 0 ] && return; valid_port "$p" || { err "端口不合法"; return; }
  # 新端口不能落进已开启的跳跃范围（会被 DNAT 截走）
  if { [ -n "${HY2_HOP:-}" ] && hop_in_range "$p" "$HY2_HOP"; } || \
     { [ -n "${TUIC_HOP:-}" ] && hop_in_range "$p" "$TUIC_HOP"; }; then
    err "新端口 $p 在已开启的端口跳跃范围内，先改跳跃范围或换个端口"; return
  fi
  case "$c" in
    1) PORT_REALITY=$p;; 2) PORT_HY2=$p;; 3) PORT_TUIC=$p;; 4) PORT_VMESS=$p;;
    5) PORT_ANYTLS=$p;; 6) PORT_SS=$p;; 7) PORT_SOCKS=$p;; 8) PORT_SNELL=$p;; *) return;;
  esac
  # HY2/TUIC 改主端口：先删指向旧主端口的跳跃规则，apply_nodes 会按新主端口重下发
  [ "$PORT_HY2" != "$old_hy2" ] && [ -n "${HY2_HOP:-}" ] && hop_clear_port "$old_hy2"
  [ "$PORT_TUIC" != "$old_tuic" ] && [ -n "${TUIC_HOP:-}" ] && hop_clear_port "$old_tuic"
  save_state; apply_nodes && { show_links; oracle_warn; }
}
toggle_extra() { # toggle_extra anytls|ss|socks|snell
  need_root || return; load_state
  case "$1" in
    anytls) [ "$ENABLE_ANYTLS" = 1 ] && ENABLE_ANYTLS=0 || ENABLE_ANYTLS=1 ;;
    ss)     [ "$ENABLE_SS" = 1 ] && ENABLE_SS=0 || ENABLE_SS=1 ;;
    socks)  [ "$ENABLE_SOCKS" = 1 ] && ENABLE_SOCKS=0 || ENABLE_SOCKS=1 ;;
    snell)  PORT_SNELL="${PORT_SNELL:-$(rand_port)}"; SNELL_PSK="${SNELL_PSK:-$(rand_str 32)}"
            [ "$ENABLE_SNELL" = 1 ] && ENABLE_SNELL=0 || ENABLE_SNELL=1 ;;
  esac
  save_state; apply_nodes && show_links
}
valid_domain() { # 域名格式校验（免流自定义 SNI 用）
  printf '%s' "$1" | grep -Eq '^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,}$'
}
jetpac_sni() { # 一键免流 SNI 切换（Jetpac/Red Bull）：全协议同步 SNI+证书+masquerade+链接
  need_root || return; load_state
  title "一键免流 SNI（Jetpac/Red Bull/Travelgoogoo，当前：$SNI）"
  msg "切换后 Reality/HY2/TUIC/AnyTLS 的 SNI、自签证书、HY2 伪装站全部同步为所选域名，"
  msg "链接与订阅自动重新生成（HY2 带证书指纹 pinSHA256），客户端记得更新订阅。"
  local c domain=""
  while :; do
    msg "1. maps.google.com"
    msg "2. api.whatsapp.com"
    msg "3. grab.com"
    msg "4. wa.me"
    msg "5. a-trust.at（Red Bull 实测免流）"
    msg "6. venus.web.telegram.org（Travelgoogoo 免流）"
    msg "7. www.microsoft.com（恢复默认，回车）"
    msg "0. 返回"
    read -r -p "选择序号，或直接输入自定义域名: " c || return
    c=$(printf '%s' "$c" | tr 'A-Z' 'a-z' | tr -d ' ')
    case "$c" in
      1) domain="maps.google.com" ;;
      2) domain="api.whatsapp.com" ;;
      3) domain="grab.com" ;;
      4) domain="wa.me" ;;
      5) domain="a-trust.at" ;;
      6) domain="venus.web.telegram.org" ;;
      ""|7) domain="www.microsoft.com" ;;
      0) return ;;
      *) domain="$c" ;;
    esac
    valid_domain "$domain" && break
    err "域名不合法：$domain，请重新输入（或输 0 返回）"
  done
  SNI="$domain"; CERT_CN="$domain"
  save_state
  apply_nodes || return
  ok "免流 SNI 已切到 $domain，全协议链接与订阅已重新生成"
  warn "客户端请更新订阅/重新导入链接（HY2 证书指纹已变，旧链接 pin 会失效）"
  show_links
}
kernel_version() { # 当前内核版本 (无则输出 未安装)
  if [ -x "$GGBOX_BIN" ]; then
    "$GGBOX_BIN" version 2>/dev/null | awk '/version/{print $NF; exit}'
  else
    echo "未安装"
  fi
}
update_kernel() {
  need_root || return
  local cur latest
  cur="$(kernel_version)"
  latest=$(curl -s --max-time 10 https://api.github.com/repos/SagerNet/sing-box/releases/latest \
        | grep -m1 '"tag_name"' | cut -d'"' -f4)
  msg "当前内核：$cur"
  if [ -n "$latest" ]; then
    msg "最新正式版：${latest#v}"
    if [ "${latest#v}" = "$cur" ]; then ok "已是最新版，无需更新"; return; fi
  else
    warn "获取最新版失败（网络？），仍可尝试更新"
  fi
  confirm "更新 sing-box 内核 $cur → ${latest:-最新版}？" || return
  [ -x "$GGBOX_BIN" ] && cp -a "$GGBOX_BIN" "$GGBOX_BIN.bak"
  rm -f "$GGBOX_BIN"
  ensure_singbox || { mv "$GGBOX_BIN.bak" "$GGBOX_BIN" 2>/dev/null; err "更新失败，已恢复旧内核"; return; }
  systemctl restart "$SERVICE" 2>/dev/null
  ok "内核已更新：$("$GGBOX_BIN" version | head -1)"
}
uninstall_nodes() {
  need_root || return
  warn "卸载节点将停止服务并删除 $GGBOX_DIR（会先备份配置）"
  confirm "确认卸载？" || return
  backup_nodes
  load_state   # 卸载前清掉端口跳跃规则与开机服务，别留孤儿 DNAT
  [ -n "${HY2_HOP:-}" ] && hop_clear_port "$PORT_HY2"
  [ -n "${TUIC_HOP:-}" ] && hop_clear_port "$PORT_TUIC"
  HY2_HOP=""; TUIC_HOP=""; hop_service_sync
  systemctl disable --now "$SERVICE" 2>/dev/null
  systemctl disable --now gg-argo gg-sub 2>/dev/null
  rm -f "$SYSTEMD_DIR/$SERVICE.service" "$SYSTEMD_DIR/gg-argo.service" "$SYSTEMD_DIR/gg-sub.service"
  systemctl daemon-reload 2>/dev/null
  rm -rf "$GGBOX_DIR"
  ok "节点已卸载，备份在 $BACKUP_DIR"
}
argo_toggle() { # VMess-WS + cloudflared 快速隧道（免域名）
  need_root || return; load_state
  if svc_active gg-argo; then
    confirm "关闭 Argo 隧道？" || return
    systemctl disable --now gg-argo 2>/dev/null
    ARGO_DOMAIN=""; save_state; write_links; show_links; return
  fi
  confirm "开启 Argo 快速隧道（下载 cloudflared，VMess 走 443）？" || return
  local arch; case "$(uname -m)" in x86_64|amd64) arch=amd64;; aarch64|arm64) arch=arm64;; *) err "不支持架构"; return;; esac
  if [ ! -x "$GGBOX_DIR/bin/cloudflared" ]; then
    mkdir -p "$GGBOX_DIR/bin"
    curl -fsSL --max-time 120 -o "$GGBOX_DIR/bin/cloudflared" \
      "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$arch" \
      || { err "cloudflared 下载失败"; return; }
    chmod +x "$GGBOX_DIR/bin/cloudflared"
  fi
  cat >"$SYSTEMD_DIR/gg-argo.service" <<EOF
[Unit]
Description=gg Argo tunnel
After=network.target $SERVICE.service
[Service]
ExecStart=$GGBOX_DIR/bin/cloudflared tunnel --no-autoupdate --url http://127.0.0.1:$PORT_VMESS
Restart=on-failure
RestartSec=5
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload; systemctl enable --now gg-argo
  msg "等待隧道域名..."
  local i domain=""
  for i in $(seq 1 15); do
    sleep 2
    domain=$(journalctl -u gg-argo --no-pager -n 50 2>/dev/null | grep -oE '[a-z0-9-]+\.trycloudflare\.com' | tail -1)
    [ -n "$domain" ] && break
  done
  if [ -n "$domain" ]; then
    ARGO_DOMAIN="$domain"; save_state; write_links
    ok "Argo 域名：$domain（重启隧道域名会变，需重新取链接）"; show_links
  else warn "未取到隧道域名，看日志：journalctl -u gg-argo -n 50"; fi
}
sub_server_enable() { # 开启订阅 HTTP（随机 token 路径，三份订阅：clmi.yaml/sbox.json/sub.txt）
  load_state
  [ -f "$SUBFILE" ] || return 1
  SUB_PORT="${SUB_PORT:-$(rand_port)}"
  SUB_TOKEN="${SUB_TOKEN:-$(rand_str 24)}"
  save_state
  mkdir -p "$GGBOX_DIR/www/$SUB_TOKEN"
  cp "$SUBFILE" "$GGBOX_DIR/www/$SUB_TOKEN/sub.txt"
  cp "$CLASHFILE" "$GGBOX_DIR/www/$SUB_TOKEN/clmi.yaml" 2>/dev/null
  cp "$SBOXFILE" "$GGBOX_DIR/www/$SUB_TOKEN/sbox.json" 2>/dev/null
  cat >"$SYSTEMD_DIR/gg-sub.service" <<EOF
[Unit]
Description=gg subscription http
After=network.target
[Service]
ExecStart=/usr/bin/python3 -m http.server $SUB_PORT --directory $GGBOX_DIR/www
Restart=on-failure
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload; systemctl enable gg-sub >/dev/null 2>&1; systemctl restart gg-sub
  has ufw && ufw status 2>/dev/null | grep -q 'Status: active' && ufw allow "$SUB_PORT/tcp" >/dev/null
  ok "订阅服务已开启（端口 $SUB_PORT）"
}
sub_server_toggle() { # 订阅 HTTP 开关（搭建时默认自动开启）
  need_root || return; load_state
  if svc_active gg-sub; then
    confirm "关闭订阅 HTTP 服务？" || return
    systemctl disable --now gg-sub 2>/dev/null; ok "已关闭"; return
  fi
  [ -f "$SUBFILE" ] || { warn "先搭建节点"; return; }
  sub_server_enable && show_links
}

port_busy() { ss -tln 2>/dev/null | grep -Eq ":$1 "; }

install_caddy() { # 系统源没有 caddy 时下载官方二进制 + systemd 单元
  has caddy && return 0
  pkg_install caddy 2>/dev/null && has caddy && return 0
  msg "系统源没有 caddy，下载官方二进制..."
  local arch ver tmp
  case "$(uname -m)" in x86_64) arch=amd64 ;; aarch64|arm64) arch=arm64 ;; *) err "不支持的架构 $(uname -m)"; return 1 ;; esac
  ver=$(curl -fsSL --max-time 20 https://api.github.com/repos/caddyserver/caddy/releases/latest | grep -m1 '"tag_name"' | cut -d'"' -f4 | tr -d v)
  [ -n "$ver" ] || ver=2.11.9
  tmp=$(mktemp -d)
  curl -fsSL --max-time 120 -o "$tmp/caddy.tar.gz" "https://github.com/caddyserver/caddy/releases/download/v${ver}/caddy_${ver}_linux_${arch}.tar.gz" \
    || { err "Caddy 下载失败"; rm -rf "$tmp"; return 1; }
  tar -xzf "$tmp/caddy.tar.gz" -C "$tmp" caddy || { err "Caddy 解压失败"; rm -rf "$tmp"; return 1; }
  install -m 755 "$tmp/caddy" /usr/local/bin/caddy
  rm -rf "$tmp"
  id caddy >/dev/null 2>&1 || useradd --system --home /var/lib/caddy --shell /usr/sbin/nologin caddy 2>/dev/null
  mkdir -p /etc/caddy /var/lib/caddy; chown -R caddy:caddy /var/lib/caddy 2>/dev/null
  [ -f /etc/caddy/Caddyfile ] || : > /etc/caddy/Caddyfile
  cat >/etc/systemd/system/caddy.service <<'UNIT'
[Unit]
Description=Caddy
After=network.target
[Service]
Type=notify
User=caddy
Group=caddy
ExecStart=/usr/local/bin/caddy run --environ --config /etc/caddy/Caddyfile
ExecReload=/usr/local/bin/caddy reload --config /etc/caddy/Caddyfile --force
TimeoutStopSec=5s
LimitNOFILE=1048576
PrivateTmp=true
ProtectSystem=full
AmbientCapabilities=CAP_NET_BIND_SERVICE
[Install]
WantedBy=multi-user.target
UNIT
  systemctl daemon-reload; systemctl enable caddy >/dev/null 2>&1
  ok "Caddy v$ver 已安装"
}

# 识别正在跑的 Caddy：不止服务名 caddy，NaiveProxy 常用 caddy-naive 占 443。
# 只认 caddy 会把 caddy-naive 误判为“443 被别的服务占”，转去橙云模式，
# 订阅域名永远写不进配置，HTTPS 握手直接 internal error（2026-12-30 美国02 实测）。
# 结果写入全局 CADDY_SVC / CADDY_FILE / CADDY_BIN；443 监听进程是 caddy-naive 时优先选它。
CADDY_SVC=""; CADDY_FILE=""; CADDY_BIN=""
detect_caddy() {
  local svc file bin order="caddy caddy-naive" execstart
  ss -tlnp 2>/dev/null | grep ':443 ' | grep -q 'caddy-naive' && order="caddy-naive caddy"
  for svc in $order; do
    svc_active "$svc" || continue
    execstart=$(systemctl show -p ExecStart --value "$svc" 2>/dev/null)
    file=$(printf '%s' "$execstart" | grep -oE -- '--config[= ][^ ;]+' | head -1 | sed 's/^--config[= ]//')
    [ -n "$file" ] || case "$svc" in
      caddy) file=/etc/caddy/Caddyfile ;;
      *)     file=/etc/caddy-naive/Caddyfile ;;
    esac
    bin=$(printf '%s' "$execstart" | grep -oE 'path=[^ ;]+' | head -1 | cut -d= -f2)
    [ -n "$bin" ] && [ -x "$bin" ] || bin=$(command -v caddy 2>/dev/null)
    CADDY_SVC="$svc"; CADDY_FILE="$file"; CADDY_BIN="$bin"
    return 0
  done
  CADDY_SVC=""; CADDY_FILE=""; CADDY_BIN=""
  return 1
}
caddy_remove_sub_block() { # 只删 gg 自己标记的订阅块，不碰 Naive 等其他站点
  [ -f "$1" ] && sed -i '/# gg-sub-begin/,/# gg-sub-end/d' "$1"
}
caddy_add_sub_block() { # caddy_add_sub_block 配置文件 域名 订阅端口 是否与他人共用Caddy(0/1)
  caddy_remove_sub_block "$1"
  if [ "${4:-0}" = 1 ]; then
    # 共用（如 caddy-naive）：只反代三份订阅路径，其余 404，不抢现有站点的流量
    cat >>"$1" <<EOF
# gg-sub-begin
$2 {
    @sub path /*/clmi.yaml /*/sbox.json /*/sub.txt
    handle @sub {
        reverse_proxy 127.0.0.1:$3
    }
    handle {
        respond "not found" 404
    }
}
# gg-sub-end
EOF
  else
    cat >>"$1" <<EOF
# gg-sub-begin
$2 {
    reverse_proxy 127.0.0.1:$3
}
# gg-sub-end
EOF
  fi
}
caddy_reload() { # 热重载优先，不重启、不打断 Naive 现有连接
  systemctl reload "$CADDY_SVC" 2>/dev/null || systemctl restart "$CADDY_SVC"
}

sub_https_menu() { # HTTPS 订阅：填域名自动配证书+反代（有 nginx 走 certbot，没有走 Caddy 自动证书）
  need_root || return; load_state
  [ -f "$SUBFILE" ] || { warn "先搭建节点"; return; }
  title "HTTPS 订阅"
  [ -n "${SUB_DOMAIN:-}" ] && msg "当前域名：$SUB_DOMAIN（https://$SUB_DOMAIN/$SUB_TOKEN/clmi.yaml）" || msg "当前未开启 HTTPS 订阅"
  msg "先把域名 A 记录指向本机 IP（Cloudflare 用灰云 DNS only，不要开橙云代理）"
  local domain; read -r -p "输入域名（0 返回，off 关闭 HTTPS）: " domain || return
  case "$domain" in 0|'') return ;; esac
  if [ "$domain" = off ]; then
    rm -f /etc/nginx/conf.d/gg-sub.conf
    caddy_remove_sub_block /etc/caddy/Caddyfile
    caddy_remove_sub_block /etc/caddy-naive/Caddyfile
    has nginx && nginx -t >/dev/null 2>&1 && systemctl reload nginx 2>/dev/null
    detect_caddy && caddy_reload 2>/dev/null
    SUB_DOMAIN=""; save_state; ok "HTTPS 订阅已关闭（证书保留，HTTP 订阅不受影响）"; return
  fi
  echo "$domain" | grep -Eq '^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?\.[a-zA-Z]{2,}$' || { err "域名格式不对"; return; }
  sub_server_enable >/dev/null; load_state   # 确保订阅服务/token/端口就绪
  local resolved myip
  resolved=$(python3 -c "import socket,sys;print(socket.gethostbyname(sys.argv[1]))" "$domain" 2>/dev/null)
  myip=$(node_ip)
  if [ "$resolved" != "$myip" ]; then
    warn "$domain 当前解析到 ${resolved:-无}，本机 IP 是 $myip，证书大概率申请失败"
    confirm "解析还没生效，仍继续？" || return
  fi
  if has ufw && ufw status 2>/dev/null | grep -q 'Status: active'; then ufw allow 80/tcp >/dev/null; ufw allow 443/tcp >/dev/null; ufw allow 2095/tcp >/dev/null; fi
  # 443 被别的服务占（且不是 Caddy 自己）-> 不碰现有服务，走 Cloudflare 橙云模式
  # 只有 80 被占、443 空闲 -> Caddy 只监听 443（TLS-ALPN 验证签证书），照样真证书
  local busy80=0 busy443=0
  ss -tln 2>/dev/null | grep -Eq ':80 ' && busy80=1
  ss -tln 2>/dev/null | grep -Eq ':443 ' && busy443=1
  # 已有 Caddy（含 caddy-naive）且订阅域名站点已在配置里（可能是手动修好的、无 gg 标记）：
  # 只验证不重复写，避免同名站点冲突，更不碰 Naive 站点
  if detect_caddy && grep -Eq "^${domain//./\\.}[[:space:],{]" "$CADDY_FILE" 2>/dev/null \
     && ! grep -q '# gg-sub-begin' "$CADDY_FILE"; then
    local exist_code
    exist_code=$(curl -sk -o /dev/null -w '%{http_code}' --resolve "$domain:443:127.0.0.1" "https://$domain/$SUB_TOKEN/clmi.yaml" 2>/dev/null)
    if [ "$exist_code" = 200 ]; then
      SUB_DOMAIN="$domain"; save_state
      ok "HTTPS 订阅已通（$CADDY_SVC 现有配置，未做任何改动）：https://$domain/$SUB_TOKEN/clmi.yaml"
      show_links; return
    fi
    warn "$CADDY_FILE 里已有 $domain 站点但订阅验证返回 ${exist_code:-无}，为免覆盖现有配置（含 Naive）未自动改动，请手动检查该站点"
    return
  fi
  if [ "$busy443" = 1 ] && ! detect_caddy; then
    msg "443 已被现有服务占用，不动它，走 Cloudflare 橙云模式"
    msg "订阅端口改到 2095（Cloudflare 代理支持的 HTTP 端口），HTTPS 由 Cloudflare 边缘提供"
    SUB_PORT=2095; for p in 2095 2086 2082 2052 8880 8080; do port_busy "$p" || { SUB_PORT=$p; break; }; done
    save_state; sub_server_enable >/dev/null; load_state
    SUB_DOMAIN="$domain"; save_state
    warn "还差 Cloudflare 两步：1) $domain 的 A 记录改成橙云（已代理） 2) SSL/TLS 加密模式选 Flexible（灵活）"
    msg "改完订阅地址：https://$domain/$SUB_TOKEN/clmi.yaml"
    show_links; return
  fi
  [ "$busy80" = 1 ] && ! detect_caddy && msg "80 被占用、443 空闲：Caddy 只走 443 申请证书，不动现有服务"
  if port_busy "$SUB_PORT" && ! ss -tlnp 2>/dev/null | grep ":$SUB_PORT " | grep -q python3; then
    warn "订阅端口 $SUB_PORT 被其他服务占用，换一个空闲端口"
    SUB_PORT=$(rand_port); save_state; sub_server_enable >/dev/null; load_state
  fi
  if detect_caddy; then
    msg "检测到现有 Caddy 服务 $CADDY_SVC，订阅站点追加进 $CADDY_FILE（不改其他站点）"
  else
    msg "走 Caddy 自动证书（自动申请+续期）"
    install_caddy || { err "Caddy 安装失败"; return; }
    CADDY_SVC=caddy; CADDY_FILE=/etc/caddy/Caddyfile; CADDY_BIN=$(command -v caddy 2>/dev/null)
  fi
  local shared=0; [ "$CADDY_SVC" != caddy ] && shared=1
  mkdir -p "$(dirname "$CADDY_FILE")"; touch "$CADDY_FILE"
  local caddy_bak="$CADDY_FILE.bak-ggsub-$(date +%Y%m%d%H%M%S)"
  cp -a "$CADDY_FILE" "$caddy_bak" 2>/dev/null
  [ "$shared" = 0 ] && sed -i '/^:80 { respond "ok" }$/d' "$CADDY_FILE"
  if [ "$shared" = 0 ] && [ "$busy80" = 1 ] && ! grep -q 'auto_https' "$CADDY_FILE"; then
    # 80 被占：关掉 Caddy 的 HTTP 跳转服务器，只监听 443（共用 Caddy 时不动全局设置）
    printf '{\n    auto_https disable_redirects\n}\n' | cat - "$CADDY_FILE" > /tmp/Caddyfile.gg && mv /tmp/Caddyfile.gg "$CADDY_FILE"
  fi
  caddy_add_sub_block "$CADDY_FILE" "$domain" "$SUB_PORT" "$shared"
  if [ -n "$CADDY_BIN" ] && [ -x "$CADDY_BIN" ] \
     && ! "$CADDY_BIN" validate --config "$CADDY_FILE" >/dev/null 2>&1; then
    cp -a "$caddy_bak" "$CADDY_FILE"
    err "新配置校验未通过，已还原 $CADDY_FILE（现有站点未受影响）"
    return
  fi
  if [ "$shared" = 0 ]; then
    systemctl enable --now caddy >/dev/null 2>&1; systemctl restart caddy \
      || { err "Caddy 启动失败，看日志：journalctl -u caddy -n 50"; return; }
  elif ! caddy_reload; then
    cp -a "$caddy_bak" "$CADDY_FILE"; caddy_reload 2>/dev/null
    err "$CADDY_SVC 重载失败，已还原原配置，看日志：journalctl -u $CADDY_SVC -n 50"
    return
  fi
  SUB_DOMAIN="$domain"; save_state
  msg "验证中（证书申请可能要等几十秒）..."
  local i code=""
  for i in 1 2 3 4 5 6; do
    code=$(curl -sk -o /dev/null -w '%{http_code}' --resolve "$domain:443:127.0.0.1" "https://$domain/$SUB_TOKEN/clmi.yaml" 2>/dev/null)
    [ "$code" = 200 ] && break; sleep 5
  done
  if [ "$code" = 200 ]; then ok "HTTPS 订阅已通：https://$domain/$SUB_TOKEN/clmi.yaml"
  else warn "本机验证返回 ${code:-无}，证书可能还在申请，等一分钟浏览器打开 https://$domain/$SUB_TOKEN/clmi.yaml 看"; fi
  show_links
}

# ---------- 端口跳跃（HY2/TUIC） ----------
# 原理：iptables/ip6tables nat PREROUTING 把 UDP 端口范围 DNAT 到协议主端口，
# 客户端在范围内跳端口，服务端只监听主端口。HY2 链接带 mport 客户端自动跳；
# TUIC 链接不带 mport（与甬哥做法一致），靠多端口复用，客户端手动用范围内端口。
hop_in_range() { # hop_in_range 端口 起始-结束
  local lo="${2%%-*}" hi="${2##*-}"
  [ "$1" -ge "$lo" ] 2>/dev/null && [ "$1" -le "$hi" ] 2>/dev/null
}
hop_validate() { # hop_validate 范围 hy2|tuic —— 校验格式/边界/重叠
  local range="$1" proto="$2" lo hi p other
  case "$range" in
    *[!0-9-]*|*-*'-'*|'') err "范围格式不对，应为 起始-结束，如 40000-41000"; return 1 ;;
  esac
  lo="${range%%-*}"; hi="${range##*-}"
  [ -n "$lo" ] && [ -n "$hi" ] || { err "范围格式不对，应为 起始-结束，如 40000-41000"; return 1; }
  [ "$lo" -ge 1000 ] && [ "$hi" -le 65535 ] || { err "范围须在 1000-65535 内"; return 1; }
  [ "$lo" -lt "$hi" ] || { err "起始端口必须小于结束端口"; return 1; }
  [ $((hi - lo)) -le 10000 ] || { err "范围太大（最多 10000 个端口）"; return 1; }
  load_state
  # 只查 UDP 协议端口（跳跃规则是 UDP DNAT，TCP 端口落在范围内不受影响）；
  # 自己主端口落在范围内允许（DNAT 到自身无害，客户端跳跃本就含主端口）
  local udp_ports="$PORT_TUIC"
  [ "$proto" = tuic ] && udp_ports="$PORT_HY2"
  [ "${ENABLE_SS:-0}" = 1 ] && udp_ports="$udp_ports $PORT_SS"
  for p in $udp_ports; do
    if [ -n "$p" ] && hop_in_range "$p" "$range"; then
      err "范围 $range 与本脚本 UDP 协议端口 $p 重叠，换个范围"; return 1
    fi
  done
  # 与其他脚本（如小钢炮）的 UDP DNAT 跳跃范围重叠会互相劫走流量，明确拒绝
  local cmd line dport target rlo rhi tport
  for cmd in iptables ip6tables; do
    has "$cmd" || continue
    while read -r line; do
      dport=$(printf '%s' "$line" | sed -n 's/.*--dport \([0-9:]*\).*/\1/p')
      target=$(printf '%s' "$line" | awk '{print $NF}'); tport="${target##*:}"
      [ -n "$dport" ] || continue
      [ "$tport" = "$PORT_HY2" ] || [ "$tport" = "$PORT_TUIC" ] && continue
      rlo="${dport%%:*}"; rhi="${dport##*:}"
      case "$target" in ":$PORT_HY2"|":$PORT_TUIC") ;; *) continue ;; esac
      if [ "$rlo" -le "$hi" ] && [ "$lo" -le "$rhi" ]; then
        err "范围 $range 与现有 UDP DNAT $rlo-$rhi -> $target 重叠（可能是其他脚本的端口跳跃），换个不重叠的范围"; return 1
      fi
    done <<EOF2
$("$cmd" -t nat -S PREROUTING 2>/dev/null | grep -- '-j DNAT' | grep -- '-p udp')
EOF2
  done
  other=""; [ "$proto" = hy2 ] && other="${TUIC_HOP:-}" || other="${HY2_HOP:-}"
  if [ -n "$other" ]; then
    local olo="${other%%-*}" ohi="${other##*-}"
    if [ "$lo" -le "$ohi" ] && [ "$olo" -le "$hi" ]; then
      err "范围 $range 与另一协议已开启的跳跃范围 $other 重叠"; return 1
    fi
  fi
}
hop_clear_port() { # 删除指向某主端口的 UDP DNAT 跳跃规则（v4+v6，只动自己的，不 flush 别人的）
  local port="$1" cmd ranges r
  for cmd in iptables ip6tables; do
    has "$cmd" || continue
    ranges=$("$cmd" -t nat -S PREROUTING 2>/dev/null | awk -v p=":$port" \
      '$0 ~ /-j DNAT/ && $NF == p { for (i=1;i<=NF;i++) if ($i == "--dport") print $(i+1) }')
    for r in $ranges; do
      while "$cmd" -t nat -D PREROUTING -p udp --dport "$r" -j DNAT --to-destination ":$port" 2>/dev/null; do :; done
    done
  done
}
hop_add_rule() { # hop_add_rule iptables|ip6tables 范围 主端口（幂等：已存在不重复加）
  local cmd="$1" range="$2" port="$3" dport="${2/-/:}"
  "$cmd" -t nat -C PREROUTING -p udp --dport "$dport" -j DNAT --to-destination ":$port" 2>/dev/null && return 0
  "$cmd" -t nat -I PREROUTING 1 -p udp --dport "$dport" -j DNAT --to-destination ":$port"
}
hop_clear_range() { # 只删与某 UDP 范围重叠且指向本脚本主端口的残留 DNAT；其他脚本（如小钢炮）的规则绝不碰
  local range="$1" cmd line dport target lo hi rlo rhi
  lo="${range%%-*}"; hi="${range##*-}"
  for cmd in iptables ip6tables; do
    has "$cmd" || continue
    "$cmd" -t nat -S PREROUTING 2>/dev/null | grep -- '-j DNAT' | while read -r line; do
      dport=$(printf '%s' "$line" | sed -n 's/.*--dport \([0-9:]*\).*/\1/p')
      target=$(printf '%s' "$line" | awk '{print $NF}')
      [ -n "$dport" ] || continue
      rlo="${dport%%:*}"; rhi="${dport##*:}"
      if [ "$rlo" -le "$hi" ] && [ "$lo" -le "$rhi" ]; then
        while "$cmd" -t nat -D PREROUTING -p udp --dport "$dport" -j DNAT --to-destination "$target" 2>/dev/null; do :; done
      fi
    done
  done
}
hop_foreign_ranges() { # 列出其他脚本的 UDP DNAT 范围（排除指向本脚本主端口的）
  local cmd line dport target tport
  for cmd in iptables ip6tables; do
    has "$cmd" || continue
    "$cmd" -t nat -S PREROUTING 2>/dev/null | grep -- '-j DNAT' | grep -- '-p udp' | while read -r line; do
      dport=$(printf '%s' "$line" | sed -n 's/.*--dport \([0-9:]*\).*/\1/p')
      target=$(printf '%s' "$line" | awk '{print $NF}'); tport="${target##*:}"
      [ -n "$dport" ] || continue
      [ "$tport" = "$PORT_HY2" ] || [ "$tport" = "$PORT_TUIC" ] && continue
      printf '%s-%s\n' "${dport%%:*}" "${dport##*:}"
    done
  done | sort -u
}
hop_range_free() { # hop_range_free 起 止 —— 不与外来 DNAT 及另一协议跳跃重叠
  local lo="$1" hi="$2" r rlo rhi
  for r in $(hop_foreign_ranges) "${HY2_HOP:-}" "${TUIC_HOP:-}"; do
    [ -n "$r" ] || continue
    rlo="${r%%-*}"; rhi="${r##*-}"
    [ "$lo" -le "$rhi" ] && [ "$rlo" -le "$hi" ] && return 1
  done
  return 0
}
hop_resolve_conflicts() { # 与其他脚本跳跃重叠时自动把本脚本范围挪到空闲段（保留宽度），三台机器同一问题一键自愈
  load_state
  local proto range lo hi width start cand changed=0
  for proto in hy2 tuic; do
    if [ "$proto" = hy2 ]; then range="${HY2_HOP:-}"; else range="${TUIC_HOP:-}"; fi
    [ -n "$range" ] || continue
    lo="${range%%-*}"; hi="${range##*-}"; width=$((hi-lo))
    [ "$width" -gt 2999 ] && width=2999   # 跳跃范围缩小到 3000 个端口（如 20000-22999），少占段、少冲突
    # 先临时清空自身再判空闲，避免自己撞自己
    if [ "$proto" = hy2 ]; then HY2_HOP=""; else TUIC_HOP=""; fi
    local pref=20000; [ "$proto" = tuic ] && pref=30000
    local other_range=""; [ "$proto" = hy2 ] && other_range="${TUIC_HOP:-}" || other_range="${HY2_HOP:-}"
    if [ "$lo" -ne "$pref" ] && { [ -z "$other_range" ] || [ "$pref" -gt "${other_range##*-}" ] || [ "${other_range%%-*}" -gt $((pref+width)) ]; }; then
      warn "$proto 跳跃范围 $range 改到优选段 $pref-$((pref+width))（云安全列表记得放行新 UDP 范围）"
      range="$pref-$((pref+width))"; changed=1
      if [ "$proto" = hy2 ]; then HY2_HOP="$range"; else TUIC_HOP="$range"; fi
      continue
    fi
    if hop_range_free "$lo" $((lo+width)); then
      if [ $((lo+width)) -ne "$hi" ]; then
        warn "$proto 跳跃范围 $range 缩小为 $lo-$((lo+width))"
        range="$lo-$((lo+width))"; changed=1
      fi
      if [ "$proto" = hy2 ]; then HY2_HOP="$range"; else TUIC_HOP="$range"; fi
      continue
    fi
    cand=""
    for start in $pref 20000 23000 26000 29000 30000 33000 36000 39000 42000 45000 48000 51000 54000 57000 60000 62000; do
      if hop_range_free "$start" $((start+width)); then cand="$start-$((start+width))"; break; fi
    done
    if [ -n "$cand" ]; then
      warn "$proto 跳跃范围 $range 与其他脚本 DNAT 重叠，自动改到 $cand（云安全列表记得放行新 UDP 范围）"
      if [ "$proto" = hy2 ]; then HY2_HOP="$cand"; else TUIC_HOP="$cand"; fi
      changed=1
    else
      err "$proto 跳跃范围 $range 与其他脚本重叠且找不到空闲段，保持原样"
      if [ "$proto" = hy2 ]; then HY2_HOP="$range"; else TUIC_HOP="$range"; fi
    fi
  done
  [ "$changed" = 1 ] && { save_state; write_links; }
  return 0
}
hop_port_in_ranges() { # 端口是否落在外来跳跃/本脚本跳跃范围内
  local port="$1" r
  for r in $(hop_foreign_ranges) "${HY2_HOP:-}" "${TUIC_HOP:-}"; do
    [ -n "$r" ] || continue
    [ "$port" -ge "${r%%-*}" ] && [ "$port" -le "${r##*-}" ] && return 0
  done
  return 1
}
hop_fix_main_ports() { # 主端口避开所有跳跃范围：落在范围内就换到范围外空闲端口（订阅同步更新）
  load_state
  local proto port newp tries
  for proto in hy2 tuic; do
    if [ "$proto" = hy2 ]; then port="$PORT_HY2"; else port="$PORT_TUIC"; fi
    [ -n "$port" ] || continue
    # 自己跳跃范围包含自己主端口无害，只避外来范围与另一协议范围
    local bad=0 r other=""
    [ "$proto" = hy2 ] && other="${TUIC_HOP:-}" || other="${HY2_HOP:-}"
    for r in $(hop_foreign_ranges) "$other"; do
      [ -n "$r" ] || continue
      [ "$port" -ge "${r%%-*}" ] && [ "$port" -le "${r##*-}" ] && bad=1
    done
    [ "$bad" = 1 ] || continue
    newp=""; tries=0
    while [ $tries -lt 200 ]; do
      tries=$((tries+1))
      newp=$((10000 + RANDOM % 9000))
      hop_port_in_ranges "$newp" && continue
      ss -uln 2>/dev/null | grep -Eq ":$newp " && continue
      break
    done
    warn "$proto 主端口 $port 落在跳跃范围内，改到 $newp（云安全列表放行 $newp/udp，客户端更新订阅）"
    if [ "$proto" = hy2 ]; then PORT_HY2="$newp"; else PORT_TUIC="$newp"; fi
    HOP_MAIN_CHANGED=1
  done
  [ "${HOP_MAIN_CHANGED:-0}" = 1 ] && save_state
  return 0
}
hop_protect_ports() { # 主端口保护：本脚本 HY2/TUIC 主端口若被其他脚本跳跃 DNAT 覆盖、或同机其他 UDP 主端口被本脚本跳跃覆盖，
  # 在 PREROUTING 链头插入 RETURN 豁免（先匹配先赢），单端口节点不再被劫走（三台 VPS TUIC 单端口 -1 实测）
  load_state
  local cmd port r rlo rhi
  for cmd in iptables ip6tables; do
    has "$cmd" || continue
    # 保护自己的主端口
    for port in "$PORT_HY2" "$PORT_TUIC"; do
      [ -n "$port" ] || continue
      for r in $(hop_foreign_ranges); do
        rlo="${r%%-*}"; rhi="${r##*-}"
        if [ "$port" -ge "$rlo" ] && [ "$port" -le "$rhi" ]; then
          "$cmd" -t nat -C PREROUTING -p udp --dport "$port" -j RETURN 2>/dev/null || \
            "$cmd" -t nat -I PREROUTING 1 -p udp --dport "$port" -j RETURN 2>/dev/null
          warn "主端口 $port/udp 在其他脚本跳跃范围 $r 内，已加 RETURN 豁免保护"
        fi
      done
    done
    # 保护同机其他 UDP 监听端口（小钢炮 hy2/tuic 主端口等）不被本脚本跳跃劫走
    local lp
    for lp in $(ss -uln 2>/dev/null | awk 'NR>1{print $4}' | sed 's/.*://' | sort -un); do
      [ "$lp" = "$PORT_HY2" ] || [ "$lp" = "$PORT_TUIC" ] && continue
      for r in "${HY2_HOP:-}" "${TUIC_HOP:-}"; do
        [ -n "$r" ] || continue
        rlo="${r%%-*}"; rhi="${r##*-}"
        if [ "$lp" -ge "$rlo" ] && [ "$lp" -le "$rhi" ]; then
          "$cmd" -t nat -C PREROUTING -p udp --dport "$lp" -j RETURN 2>/dev/null || \
            "$cmd" -t nat -I PREROUTING 1 -p udp --dport "$lp" -j RETURN 2>/dev/null
          warn "同机 UDP 端口 $lp 在本脚本跳跃范围 $r 内，已加 RETURN 豁免保护"
        fi
      done
    done
  done
}
hop_apply_all() { # 按 state 重下发全部跳跃规则：先删指向主端口的旧规则再加，重复执行不堆积
  load_state
  has iptables || { err "未找到 iptables，端口跳跃无法下发（请先安装 iptables）"; return 1; }
  iptables -t nat -S PREROUTING >/dev/null 2>&1 || { err "iptables nat 表不可用（容器环境或权限不足），端口跳跃无法下发"; return 1; }
  hop_resolve_conflicts; load_state; HOP_MAIN_CHANGED=0; hop_fix_main_ports; load_state
  local rc=0 proto range port
  for proto in hy2 tuic; do
    if [ "$proto" = hy2 ]; then range="${HY2_HOP:-}"; port="$PORT_HY2"; else range="${TUIC_HOP:-}"; port="$PORT_TUIC"; fi
    [ -n "$port" ] || continue
    hop_clear_port "$port"
    [ -n "$range" ] || continue
    hop_clear_range "$range"   # 清掉同范围指向旧主端口的残留规则（重建改端口后旧规则会截走流量）
    # 主端口落在范围内允许：该端口 DNAT 到自身无害，客户端跳跃本就包含主端口
    hop_add_rule iptables "$range" "$port" || { err "$proto 跳跃规则下发失败（iptables）"; rc=1; }
    if has ip6tables; then
      hop_add_rule ip6tables "$range" "$port" || { err "$proto 跳跃规则下发失败（ip6tables）"; rc=1; }
    fi
  done
  hop_protect_ports   # RETURN 豁免最后插链头，盖过所有 DNAT
  if [ "${HOP_MAIN_CHANGED:-0}" = 1 ]; then
    gen_cert && write_config && write_links && systemctl restart "$SERVICE" 2>/dev/null
    warn "主端口已变更，配置与订阅已重新生成，客户端请更新订阅"
  fi
  return $rc
}
hop_service_sync() { # 开机持久化：有跳跃写 gg-hop.service 并 enable，都关则 disable 并删单元
  if [ -n "${HY2_HOP:-}" ] || [ -n "${TUIC_HOP:-}" ]; then
    has systemctl || { err "未找到 systemctl，无法设置开机自动恢复跳跃规则"; return 1; }
    install_shortcut
    mkdir -p "$SYSTEMD_DIR"
    cat >"$SYSTEMD_DIR/gg-hop.service" <<EOF
[Unit]
Description=gg HY2/TUIC port hopping rules
After=network.target
[Service]
Type=oneshot
ExecStart=${GG_SHORTCUT_PATH:-/usr/local/bin/gg} hop-apply
RemainAfterExit=yes
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable gg-hop >/dev/null 2>&1 || { err "gg-hop 服务 enable 失败"; return 1; }
  else
    has systemctl && systemctl disable gg-hop >/dev/null 2>&1
    rm -f "$SYSTEMD_DIR/gg-hop.service"
    has systemctl && systemctl daemon-reload
  fi
}
hop_precheck() { # 开启前检查环境，不满足明确报错、不假装成功
  has iptables || { err "未找到 iptables，请先安装（apt install iptables）再开端口跳跃"; return 1; }
  iptables -t nat -S PREROUTING >/dev/null 2>&1 || { err "iptables nat 表不可用（容器环境或权限不足），无法开端口跳跃"; return 1; }
  has systemctl || { err "未找到 systemctl，无法保证开机恢复跳跃规则，不开启"; return 1; }
}
hop_set() { # hop_set hy2|tuic —— 开启/修改跳跃范围
  need_root || return; load_state
  local proto="$1" name def range old
  if [ "$proto" = hy2 ]; then name="Hysteria2"; def="40000-41000"; old="${HY2_HOP:-}";
  else name="TUIC"; def="41001-42000"; old="${TUIC_HOP:-}"; fi
  read -r -p "$name 跳跃范围 起始-结束（回车默认 $def，0=返回）: " range || return
  [ "$range" = 0 ] && return
  range=$(printf '%s' "${range:-$def}" | tr -d ' ')
  hop_validate "$range" "$proto" || return
  hop_precheck || return
  if [ "$proto" = hy2 ]; then HY2_HOP="$range"; else TUIC_HOP="$range"; fi
  save_state; apply_nodes
  if [ "$HOP_LAST_OK" != 1 ] || ! hop_service_sync; then
    err "$name 端口跳跃开启失败，已回滚到之前状态"
    if [ "$proto" = hy2 ]; then HY2_HOP="$old"; else TUIC_HOP="$old"; fi
    save_state; apply_nodes; hop_service_sync
    return 1
  fi
  ok "$name 端口跳跃已开启：$range -> 主端口 $([ "$proto" = hy2 ] && echo "$PORT_HY2" || echo "$PORT_TUIC")（开机自动恢复）"
  warn "云厂商安全列表/防火墙必须放行整个 UDP 范围 $range，否则跳跃端口不通"
  if [ "$proto" = hy2 ]; then
    msg "HY2 链接已带 mport=$range，客户端更新订阅后自动跳端口"
  else
    msg "TUIC 链接不带 mport：客户端需手动把端口改到 $range 内任意端口，或用支持多端口的客户端配置"
  fi
  show_links
}
hop_unset() { # hop_unset hy2|tuic —— 关闭跳跃
  need_root || return; load_state
  local proto="$1" name port cur
  if [ "$proto" = hy2 ]; then name="Hysteria2"; port="$PORT_HY2"; cur="${HY2_HOP:-}";
  else name="TUIC"; port="$PORT_TUIC"; cur="${TUIC_HOP:-}"; fi
  [ -n "$cur" ] || { msg "$name 端口跳跃本来就没开"; return; }
  hop_clear_port "$port"
  if [ "$proto" = hy2 ]; then HY2_HOP=""; else TUIC_HOP=""; fi
  save_state; apply_nodes; hop_service_sync
  ok "$name 端口跳跃已关闭，规则已删除，链接/订阅已更新"
}
hop_menu() {
  need_root || return
  while :; do
    load_state
    title "端口跳跃（HY2/TUIC）"
    msg "原理：UDP 端口范围 DNAT 到主端口，客户端在范围内跳端口，抗封锁/绕 QoS。"
    msg "Hysteria2 主端口 $PORT_HY2/udp，跳跃：${HY2_HOP:-未开启}"
    msg "TUIC      主端口 $PORT_TUIC/udp，跳跃：${TUIC_HOP:-未开启}"
    msg "说明：HY2 链接带 mport 客户端自动跳；TUIC 链接不带 mport，需手动用范围内端口。"
    msg "1. 开启/修改 HY2 跳跃"
    msg "2. 开启/修改 TUIC 跳跃"
    msg "3. 关闭 HY2 跳跃"
    msg "4. 关闭 TUIC 跳跃"
    msg "0. 返回"
    local c; read -r -p "请输入数字 :" c || return
    case "$c" in
      1) hop_set hy2 ;; 2) hop_set tuic ;;
      3) hop_unset hy2 ;; 4) hop_unset tuic ;;
      0) return ;; *) warn "无效选择" ;;
    esac
    pause
  done
}

node_flag_menu() { # 节点名国旗前缀：客户端 GeoIP 误判时手动纠正（如澳洲机被认成台湾）
  need_root || return; load_state
  title "节点国旗（名称前缀）"
  msg "当前：${NODE_FLAG:-未设置（客户端按 IP 库自动识别，可能认错）}"
  msg "1. 🇦🇺 澳大利亚"
  msg "2. 🇺🇸 美国"
  msg "3. 🇯🇵 日本"
  msg "4. 🇸🇬 新加坡"
  msg "5. 🇭🇰 香港"
  msg "6. 🇹🇼 台湾"
  msg "7. 🇬🇧 英国"
  msg "8. 🇰🇷 韩国"
  msg "9. 自定义（粘贴国旗 emoji）"
  msg "10. 清除国旗"
  msg "0. 返回"
  local c f=""
  read -r -p "请输入数字 :" c || return
  case "$c" in
    1) f="🇦🇺" ;; 2) f="🇺🇸" ;; 3) f="🇯🇵" ;; 4) f="🇸🇬" ;;
    5) f="🇭🇰" ;; 6) f="🇹🇼" ;; 7) f="🇬🇧" ;; 8) f="🇰🇷" ;;
    9) read -r -p "粘贴国旗 emoji（0=返回）: " f || return
       [ "$f" = 0 ] && return
       f=$(printf '%s' "$f" | tr -d ' \t\r\n')
       [ -n "$f" ] || { warn "没输入，不改"; return; } ;;
    10) f="" ;;
    0) return ;; *) warn "无效选择"; return ;;
  esac
  NODE_FLAG="$f"; save_state; write_links
  if [ -n "$f" ]; then ok "节点名已加国旗前缀：$f（链接/订阅已更新，客户端刷新订阅生效）"
  else ok "国旗前缀已清除（链接/订阅已更新，客户端刷新订阅生效）"; fi
}

node_manage_menu() {
  while :; do
    title "节点管理"; node_status
    msg "1. 查看链接/订阅"
    msg "2. 启动"
    msg "3. 停止"
    msg "4. 重启"
    msg "5. 改端口"
    msg "6. 增删 AnyTLS"
    msg "7. 增删 SS2022"
    msg "8. 增删 Socks5【单独选项，默认不开】"
    msg "9. 一键免流 SNI（Jetpac/Red Bull）"
    msg "10. Argo 隧道开关"
    msg "11. 订阅 HTTP 开关"
    msg "12. 更新内核【当前 $(kernel_version)】"
    msg "13. 卸载节点"
    msg "14. 端口跳跃（HY2/TUIC）"
    msg "15. 节点国旗"
    msg "16. 增删 Snell v6"
    msg "17. HTTPS 订阅（填域名自动配证书）"
    msg "0. 返回"
    local c; read -r -p "请输入数字 :" c || return
    case "$c" in
      1) show_links ;;
      2) need_root && systemctl start "$SERVICE" ;;
      3) need_root && systemctl stop "$SERVICE" ;;
      4) need_root && load_state && systemctl restart "$SERVICE" && hop_apply_all && ok "已重启（跳跃规则已重下发/自愈）" ;;
      5) change_port ;; 6) toggle_extra anytls ;; 7) toggle_extra ss ;;
      8) toggle_extra socks ;; 9) jetpac_sni ;; 10) argo_toggle ;;
      11) sub_server_toggle ;; 12) update_kernel ;; 13) uninstall_nodes ;;
      14) hop_menu ;; 15) node_flag_menu ;; 16) toggle_extra snell ;;
      17) sub_https_menu ;;
      0) return ;; *) warn "无效选择" ;;
    esac
    pause
  done
}

# ---------- 7. 备份与恢复 ----------
backup_nodes() {
  [ -d "$GGBOX_DIR" ] || { warn "无节点目录可备份"; return 1; }
  mkdir -p "$BACKUP_DIR"
  local f="$BACKUP_DIR/ggbox-$(date +%Y%m%d%H%M%S).tar.gz"
  tar -czf "$f" -C "$(dirname "$GGBOX_DIR")" "$(basename "$GGBOX_DIR")" 2>/dev/null \
    && ok "已备份：$f" || err "备份失败"
}
backup_menu() {
  while :; do
    title "备份与恢复"
    msg "1. 备份节点配置"
    msg "2. 列出备份"
    msg "3. 恢复备份"
    msg "0. 返回"
    local c; read -r -p "请输入数字 :" c || return
    case "$c" in
      1) backup_nodes ;;
      2) ls -lh "$BACKUP_DIR" 2>/dev/null || warn "暂无备份" ;;
      3) need_root || { pause; continue; }
         ls "$BACKUP_DIR"/*.tar.gz 2>/dev/null | nl -w2 -s'. ' || { warn "暂无备份"; pause; continue; }
         local n f; read -r -p "输入序号（0=返回）: " n; [ "$n" = 0 ] && { pause; continue; }
         f=$(ls "$BACKUP_DIR"/*.tar.gz 2>/dev/null | sed -n "${n}p")
         [ -n "$f" ] || { warn "无效序号"; pause; continue; }
         confirm "恢复 $f 将覆盖当前节点配置，确认？" || { pause; continue; }
         backup_nodes
         tar -xzf "$f" -C "$(dirname "$GGBOX_DIR")" && ok "已恢复"
         apply_nodes ;;
      0) return ;; *) warn "无效选择" ;;
    esac
    pause
  done
}

# ---------- 8. 一键 DD 重装系统 ----------
# 菜单壳：下载上游脚本后运行，不嵌入上游代码，无统计上报。
# Linux/自定义DD/救援/netboot/Win7/Win11 ARM 走 bin456789/reinstall；
# Alpine 与主流 Windows 走 leitbogioro InstallNET.sh（与 kejilion 分工一致）。
DD_NAME=""; DD_BACKEND=""; DD_KIND=""; DD_ARGS=()

dd_header() {
  title "一键 DD 重装系统"
  printf '%s⚠ 警告：重装会清空整块硬盘全部数据！预计约 15 分钟，期间机器失联。%s\n' "$C_R" "$C_0"
  printf '%s⚠ 务必提前备份重要数据；装错/断电可能导致机器无法启动，需控制台救援。%s\n' "$C_R" "$C_0"
  printf '%s⚠ 甲骨文 ARM/UEFI 机器慎用 Windows；OpenVZ/LXC 容器不支持 DD。%s\n' "$C_R" "$C_0"
  local os="未知"
  [ -r /etc/os-release ] && os=$(. /etc/os-release; echo "${PRETTY_NAME:-$NAME}")
  msg "当前机器：主机名 $(hostname) | 系统 $os ($(uname -m)) | 公网 IPv4 $(public_ip 4)"
  warn "请确认上面就是你要重装的那台机器，别装错！"
  msg "感谢上游作者：bin456789 https://github.com/bin456789/reinstall"
  msg "              leitbogioro https://github.com/leitbogioro/Tools"
}

dd_select() { # dd_select 编号 -> 填 DD_NAME/DD_BACKEND/DD_KIND/DD_ARGS，返回1=无效/返回
  DD_ARGS=()
  case "$1" in
    1)  DD_NAME="Debian 13";        DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(debian 13) ;;
    2)  DD_NAME="Debian 12";        DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(debian 12) ;;
    3)  DD_NAME="Debian 11";        DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(debian 11) ;;
    4)  DD_NAME="Debian 10";        DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(debian 10) ;;
    11) DD_NAME="Ubuntu 26.04";     DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(ubuntu 26.04) ;;
    12) DD_NAME="Ubuntu 24.04";     DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(ubuntu 24.04) ;;
    13) DD_NAME="Ubuntu 22.04";     DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(ubuntu 22.04) ;;
    14) DD_NAME="Ubuntu 20.04";     DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(ubuntu 20.04) ;;
    21) DD_NAME="Rocky Linux 10";   DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(rocky) ;;
    22) DD_NAME="Rocky Linux 9";    DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(rocky 9) ;;
    23) DD_NAME="AlmaLinux 10";     DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(almalinux) ;;
    24) DD_NAME="AlmaLinux 9";      DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(almalinux 9) ;;
    25) DD_NAME="Oracle Linux 10";  DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(oracle) ;;
    26) DD_NAME="Oracle Linux 9";   DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(oracle 9) ;;
    27) DD_NAME="Fedora 44";        DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(fedora 44) ;;
    28) DD_NAME="Fedora 43";        DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(fedora 43) ;;
    29) DD_NAME="CentOS 10";        DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(centos 10) ;;
    30) DD_NAME="CentOS 9";         DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(centos 9) ;;
    31) DD_NAME="Alpine Linux";     DD_BACKEND=installnet; DD_KIND=alpine; DD_ARGS=(-alpine) ;;
    32) DD_NAME="Arch Linux";       DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(arch) ;;
    33) DD_NAME="Kali Linux";       DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(kali) ;;
    34) DD_NAME="openEuler";        DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(openeuler) ;;
    35) DD_NAME="openSUSE Tumbleweed"; DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(opensuse) ;;
    36) DD_NAME="fnOS 飞牛";        DD_BACKEND=reinstall; DD_KIND=linux; DD_ARGS=(fnos) ;;
    41) DD_NAME="Windows 11";       DD_BACKEND=installnet; DD_KIND=windows; DD_ARGS=(-windows 11 -lang cn) ;;
    42) DD_NAME="Windows 10";       DD_BACKEND=installnet; DD_KIND=windows; DD_ARGS=(-windows 10 -lang cn) ;;
    43) DD_NAME="Windows 7";        DD_BACKEND=reinstall; DD_KIND=windows
        DD_ARGS=(windows --iso="https://archive.org/download/en_windows_7_professional_with_sp1_x64_dvd_u_676939_201906/en_windows_7_professional_with_sp1_x64_dvd_u_676939.iso" --image-name="windows 7 professional") ;;
    44) DD_NAME="Windows Server 2025"; DD_BACKEND=installnet; DD_KIND=windows; DD_ARGS=(-windows 2025 -lang cn) ;;
    45) DD_NAME="Windows Server 2022"; DD_BACKEND=installnet; DD_KIND=windows; DD_ARGS=(-windows 2022 -lang cn) ;;
    46) DD_NAME="Windows Server 2019"; DD_BACKEND=installnet; DD_KIND=windows; DD_ARGS=(-windows 2019 -lang cn) ;;
    47) DD_NAME="Windows 11 ARM";   DD_BACKEND=reinstall; DD_KIND=windows
        DD_ARGS=(dd --img https://r2.hotdog.eu.org/win11-arm-with-pagefile-15g.xz) ;;
    48) DD_NAME="自定义 DD 镜像";   DD_BACKEND=reinstall; DD_KIND=custom; DD_ARGS=(dd) ;;
    49) DD_NAME="Alpine 救援系统";  DD_BACKEND=reinstall; DD_KIND=rescue; DD_ARGS=(alpine --hold=1) ;;
    50) DD_NAME="netboot.xyz";      DD_BACKEND=reinstall; DD_KIND=netboot; DD_ARGS=(netboot.xyz) ;;
    *) return 1 ;;
  esac
}

dd_default_cred() { # 显示上游默认账号密码（公开默认值，装完必须改）
  case "$DD_BACKEND:$DD_KIND" in
    reinstall:linux|reinstall:rescue|reinstall:netboot|reinstall:custom)
      msg "重装后默认：用户 root，密码 123@@@（除非下面自设），SSH 端口 22" ;;
    reinstall:windows)
      msg "重装后默认：用户 Administrator，密码 123@@@，远程桌面端口 3389" ;;
    installnet:alpine)
      msg "重装后默认：用户 root，密码 LeitboGi0ro，SSH 端口 22" ;;
    installnet:windows)
      msg "重装后默认：用户 Administrator，密码 Teddysun.com，远程桌面端口 3389" ;;
  esac
  printf '%s⚠ 默认密码是公开的，装完第一时间改密码，防止被扫爆破！%s\n' "$C_R" "$C_0"
}

dd_run() { # 已选好系统后：收集参数 -> 打印命令 -> 双重确认 -> 下载 -> 运行 -> 倒计时重启
  local script url display arg pw="" ssh_port="" img=""
  if [ "$DD_BACKEND" = reinstall ]; then script="reinstall.sh"; url="$DD_REINSTALL_URL"
  else script="InstallNET.sh"; url="$DD_INSTALLNET_URL"; fi

  title "重装为 $DD_NAME"
  dd_default_cred

  if [ "$DD_KIND" = custom ]; then
    read -r -p "输入 DD 镜像 URL（img/xz/gz 直链，0=返回）: " img || return
    [ "$img" = 0 ] && return
    case "$img" in http://*|https://*) ;; *) err "镜像 URL 不合法，已取消"; return ;; esac
    DD_ARGS+=(--img "$img")
  fi

  if [ "$DD_BACKEND" = reinstall ] && [ "$DD_KIND" = linux ]; then
    read -r -s -p "设置 root 密码（回车=默认 123@@@，输入不显示）: " pw; echo
    if [ -z "$pw" ]; then
      printf '%s⚠ 使用默认密码 123@@@，装完立刻用 passwd 改掉！%s\n' "$C_R" "$C_0"
    else
      DD_ARGS+=(--password "$pw")
    fi
    read -r -p "SSH 端口（回车=22，0=返回）: " ssh_port || ssh_port=""
  [ "$ssh_port" = 0 ] && return
    ssh_port="${ssh_port:-22}"
    valid_port "$ssh_port" || { err "SSH 端口不合法，已取消"; return; }
    if [ "$ssh_port" != 22 ]; then
      DD_ARGS+=(--ssh-port "$ssh_port")
      warn "记得先在云厂商控制台安全列表放行 TCP $ssh_port，否则装完连不上！"
    fi
    msg "静态 IP 机器装 Debian/Ubuntu/RHEL 系必须加 --ci（把当前网络配置带进新系统）；"
    msg "DHCP 自动获取 IP 的机器（如甲骨文默认）不要加。"
    if confirm "这台是静态 IP，需要加 --ci？"; then DD_ARGS+=(--ci); fi
  fi

  display="bash $script"
  for arg in "${DD_ARGS[@]}"; do
    if [ -n "$pw" ] && [ "$arg" = "$pw" ]; then display="$display ******"
    else display="$display $arg"; fi
  done
  title "即将执行（下载自 $url）"
  msg "$display"
  warn "执行后整盘数据将被清空，无法撤销！"
  local ans
  read -r -p "确认重装请输入大写 DD（其他任意输入=取消）: " ans || ans=""
  if [ "$ans" != "DD" ]; then msg "已取消，未下载、未运行任何脚本。"; return; fi
  if ! confirm "最后确认：真的要把这台机器重装成 $DD_NAME？"; then
    msg "已取消，未下载、未运行任何脚本。"; return
  fi

  need_root || return
  has curl || { err "需要 curl，请先装常用工具"; return; }
  mkdir -p "$DD_DIR" || { err "无法创建 $DD_DIR"; return; }
  msg "下载上游脚本到 $DD_DIR/$script ..."
  if ! curl -fsSL --max-time 60 -o "$DD_DIR/$script" "$url" || [ ! -s "$DD_DIR/$script" ]; then
    err "下载失败或文件为空，已中止，未运行。检查网络后重试。"
    rm -f "$DD_DIR/$script"; return
  fi
  head -1 "$DD_DIR/$script" | grep -q 'sh' || { err "下载内容不像 shell 脚本，已中止"; rm -f "$DD_DIR/$script"; return; }
  ok "下载完成，开始运行上游脚本（过程中按它的提示操作）..."
  local rc=0
  ( cd "$DD_DIR" && bash "$script" "${DD_ARGS[@]}" ) || rc=$?
  if [ "$rc" -ne 0 ]; then
    err "上游脚本退出码 $rc，未重启。请看上方报错，修正后再试。"
    return
  fi
  ok "上游脚本执行成功，重启后进入安装（约 15 分钟，期间失联）。"
  msg "10 秒后重启，按 Ctrl+C 可取消重启（取消后需手动 reboot 才会开始安装）..."
  local i cancelled=0
  trap 'cancelled=1' INT
  for i in 10 9 8 7 6 5 4 3 2 1; do
    [ "$cancelled" = 1 ] && break
    printf '\r%s 秒后重启... ' "$i"; sleep 1
  done
  trap - INT
  if [ "$cancelled" = 1 ]; then msg "已取消重启，手动执行 reboot 开始安装。"; return; fi
  echo; reboot
}

dd_menu() {
  while :; do
    dd_header
    msg "------------------------"
    msg "1. Debian 13            2. Debian 12"
    msg "3. Debian 11            4. Debian 10"
    msg "------------------------"
    msg "11. Ubuntu 26.04        12. Ubuntu 24.04"
    msg "13. Ubuntu 22.04        14. Ubuntu 20.04"
    msg "------------------------"
    msg "21. Rocky Linux 10      22. Rocky Linux 9"
    msg "23. AlmaLinux 10        24. AlmaLinux 9"
    msg "25. Oracle Linux 10     26. Oracle Linux 9"
    msg "27. Fedora 44           28. Fedora 43"
    msg "29. CentOS 10           30. CentOS 9"
    msg "------------------------"
    msg "31. Alpine Linux        32. Arch Linux"
    msg "33. Kali Linux          34. openEuler"
    msg "35. openSUSE Tumbleweed 36. fnOS 飞牛"
    msg "------------------------"
    msg "41. Windows 11          42. Windows 10"
    msg "43. Windows 7           44. Windows Server 2025"
    msg "45. Windows Server 2022 46. Windows Server 2019"
    msg "47. Windows 11 ARM"
    msg "------------------------"
    msg "48. 自定义 DD 镜像      49. Alpine 救援系统"
    msg "50. netboot.xyz         0. 返回"
    local c; read -r -p "请选择要重装的系统: " c || return
    [ "$c" = 0 ] && return
    if dd_select "$c"; then dd_run; else warn "无效选择"; fi
    pause
  done
}

# ---------- 甬哥五合一精装桶（菜单壳集成上游 yonggekkk/sing-box-yg） ----------
yg_installed() { [ -d "$YG_SBOX_DIR" ] || [ -x "$YG_SHORTCUT" ]; }

classify_sb() { # 读文件内容判归属：echo yg / lw / 空（判不出）
  [ -f "$1" ] || return 0
  if grep -q 'sing-box-yg\|/etc/s-box' "$1" 2>/dev/null; then echo yg
  elif grep -q 'eooce\|/etc/sing-box' "$1" 2>/dev/null; then echo lw; fi
}

fix_shortcuts() { # 把 sb 入口按归属复制为 yg（甬哥）/ lw（老王），原 sb 保留
  title "修复快捷命令（甬哥=yg，老王=lw）"
  local f kind target name found=0
  for f in $SB_CANDIDATES; do
    [ -e "$f" ] || continue
    kind=$(classify_sb "$f")
    case "$kind" in
      yg) target="$YG_SHORTCUT"; name="甬哥" ;;
      lw) target="$LW_SHORTCUT"; name="老王" ;;
      *) warn "判不出归属，未动：$f"; continue ;;
    esac
    found=1
    if [ -e "$target" ] && cmp -s "$f" "$target" 2>/dev/null; then
      ok "$name 快捷命令已是最新：$target（来源 $f）"; continue
    fi
    mkdir -p "$(dirname "$target")" 2>/dev/null
    if cp -L "$f" "$target" 2>/dev/null && chmod 755 "$target"; then
      ok "$name 快捷命令已就绪：输入 $(basename "$target") 进入${name}菜单（复制自 $f）"
    else
      err "复制失败：$f -> $target（需要 root？）"
    fi
  done
  if [ "$found" -eq 0 ]; then
    warn "没找到甬哥或老王的 sb 入口（未安装任何一套，或入口已被覆盖且真身不在）。"
    msg "先装甬哥（本菜单选 1）或老王脚本，再回来选 6 修复。"
    return 1
  fi
  msg "原 sb 入口保留兼容，但两家同名以最后安装的为准；以后请用 yg（甬哥）/ lw（老王）。"
}

yg_header() {
  title "甬哥五合一精装桶 sing-box-yg"
  msg "五协议：Vless-reality-vision / Vmess-ws(tls)+Argo / Hysteria-2 / Tuic-v5 / Anytls"
  msg "独家：自签/acme 双证书切换、Argo 固定+临时双隧道共存、Psiphon 赛风分流，"
  msg "      本地 IP 订阅、Mihomo 与 sing-box 客户端配置生成。"
  msg "上游作者：甬哥kkk，项目：github.com/yonggekkk/sing-box-yg（GPL-3.0）"
  msg "本菜单只是下载运行上游脚本，不嵌入其代码。配置在 /etc/s-box，快捷命令 yg。"
  msg "快捷命令：甬哥=yg、老王=lw（复制件，互不覆盖）。两家原装入口都叫 sb，"
  msg "后装的会覆盖先装的 sb（节点本身不互相删除）；装完选 6 修复即可，原 sb 保留兼容。"
  warn "与 gg 自带节点（/etc/ggbox）、老王（/etc/sing-box）可并存，但端口不能撞；"
  warn "甲骨文等云厂商控制台要放行它用的 TCP/UDP 端口（HY2/TUIC 是 UDP）。"
  msg "它与 gg 自带五协议功能重叠，独家价值在双证书切换、Argo 双隧道、Psiphon 分流、客户端配置。"
}

yg_install() { # 安装/更新：打印 URL 与命令 -> 确认 -> 下载校验 -> 运行上游
  title "安装/更新甬哥五合一精装桶"
  msg "将下载：$YG_URL"
  msg "保存到：$YG_DIR/sb.sh"
  msg "将运行：bash $YG_DIR/sb.sh（进入甬哥菜单后选 1 一键安装，或选 7 更新脚本）"
  warn "安装会写入 /etc/s-box 并注册 sing-box 服务；其 sb 入口会覆盖老王的 sb，装完自动修复为 yg/lw。"
  if ! confirm "确认下载并运行甬哥上游脚本？"; then
    msg "已取消，未下载、未运行任何脚本。"; return
  fi
  need_root || return
  has curl || { err "需要 curl，请先装常用工具"; return; }
  mkdir -p "$YG_DIR" || { err "无法创建 $YG_DIR"; return; }
  msg "下载上游脚本到 $YG_DIR/sb.sh ..."
  if ! curl -fsSL --max-time 60 -o "$YG_DIR/sb.sh" "$YG_URL" || [ ! -s "$YG_DIR/sb.sh" ]; then
    err "下载失败或文件为空，已中止，未运行。检查网络后重试。"
    rm -f "$YG_DIR/sb.sh"; return
  fi
  head -1 "$YG_DIR/sb.sh" | grep -q 'sh' || { err "下载内容不像 shell 脚本，已中止"; rm -f "$YG_DIR/sb.sh"; return; }
  ok "下载完成，开始运行上游脚本（过程中按它的提示操作）..."
  bash "$YG_DIR/sb.sh"
  msg "上游脚本已退出。正在修复快捷命令（甬哥=yg，老王=lw）..."
  fix_shortcuts || true
  msg "以后输入 yg 进入甬哥菜单（老王用 lw），或 gg yg 回到本菜单。"
}

yg_run_sb() { # 进入甬哥主菜单（$1=给用户的选单提示，可空）
  if ! yg_installed; then
    warn "还没安装甬哥五合一，请先选 1 安装。"; return
  fi
  need_root || return
  [ -n "${1:-}" ] && msg "$1"
  if [ -x "$YG_SHORTCUT" ]; then bash "$YG_SHORTCUT"
  elif [ -x /usr/bin/sb ] && [ "$(classify_sb /usr/bin/sb)" = "yg" ]; then bash /usr/bin/sb
  elif has sb && [ "$(classify_sb "$(command -v sb)")" = "yg" ]; then sb
  else err "找不到甬哥入口（yg/sb），请先选 1 安装/更新，或选 6 修复快捷命令。"; fi
}

yg_status() { # 只读状态检查
  title "甬哥五合一状态"
  if [ -d "$YG_SBOX_DIR" ]; then ok "配置目录存在：$YG_SBOX_DIR"
  else warn "配置目录不存在：$YG_SBOX_DIR（未安装）"; fi
  if [ -x "$YG_SHORTCUT" ]; then ok "甬哥快捷命令存在：$YG_SHORTCUT（输入 yg）"
  else warn "甬哥快捷命令 yg 不存在（未安装，或还没修复：选 6）"; fi
  if [ -x "$LW_SHORTCUT" ]; then ok "老王快捷命令存在：$LW_SHORTCUT（输入 lw）"
  else msg "老王快捷命令 lw 不存在（没装老王，或还没修复：选 6）"; fi
  if [ -e /usr/bin/sb ]; then msg "原 sb 入口：/usr/bin/sb（归属：$(classify_sb /usr/bin/sb)，保留兼容）"; fi
  if [ -x "$YG_SBOX_DIR/sing-box" ]; then
    msg "内核版本：$("$YG_SBOX_DIR/sing-box" version 2>/dev/null | awk '/version/{print $NF}' | head -1)"
  fi
  if has systemctl; then
    local svc_st
    svc_st=$(systemctl is-active sing-box 2>/dev/null || true); msg "sing-box 服务：${svc_st:-未知/未注册}"
    svc_st=$(systemctl is-active argo 2>/dev/null || true); msg "argo 服务：${svc_st:-未知/未注册}"
  fi
  if pgrep -f "$YG_SBOX_DIR/sing-box" >/dev/null 2>&1; then ok "sing-box 进程运行中（$YG_SBOX_DIR）"
  else warn "未发现 $YG_SBOX_DIR/sing-box 进程"; fi
  yg_installed || msg "提示：选 1 即可安装甬哥五合一。"
}

yg_uninstall() { # 警告后进甬哥菜单卸载，不自己删 /etc/s-box
  if ! yg_installed; then
    warn "还没安装甬哥五合一，无需卸载。"; return
  fi
  printf '%s⚠ 卸载会删除甬哥全部节点配置（/etc/s-box）、sing-box/argo 服务与 sb 入口，不可恢复！（yg 复制件需手动删：rm -f /usr/local/bin/yg）%s\n' "$C_R" "$C_0"
  msg "建议先备份：tar czf /root/s-box-backup-\$(date +%Y%m%d%H%M%S).tar.gz /etc/s-box"
  if ! confirm "确认要卸载甬哥五合一？"; then msg "已取消，未做任何修改。"; return; fi
  yg_run_sb "进入甬哥主菜单后选 2「删除卸载 Sing-box」完成卸载。"
}

yg_menu() {
  while :; do
    yg_header
    msg "------------------------"
    msg "1. 安装/更新甬哥五合一"
    msg "2. 进入甬哥主菜单"
    msg "3. 查看节点/订阅"
    msg "4. 服务状态"
    msg "5. 卸载甬哥五合一"
    msg "6. 修复快捷命令（甬哥=yg，老王=lw）"
    msg "0. 返回"
    local c; read -r -p "请输入数字 :" c || return
    case "$c" in
      1) yg_install ;;
      2) yg_run_sb ;;
      3) yg_run_sb "进入甬哥主菜单后选 9「刷新并查看节点」看节点/订阅/客户端配置。" ;;
      4) yg_status ;;
      5) yg_uninstall ;;
      6) fix_shortcuts ;;
      0) return ;;
      *) warn "无效选择" ;;
    esac
    pause
  done
}

# ---------- 入口 ----------
install_shortcut() {
  # 快捷命令 gg：root 运行菜单时自动安装/更新到 /usr/local/bin/gg，不再询问
  [ "$(id -u)" -eq 0 ] || return 0
  local self target="${GG_SHORTCUT_PATH:-/usr/local/bin/gg}"
  self=$(readlink -f "$0" 2>/dev/null || echo "$0")
  [ "$self" = "$target" ] && return 0
  if [ ! -f "$self" ]; then
    # 经 bash <(curl -sL gg.2788818.xyz) 运行时 $0 是管道，从短域名下载一份装为快捷命令
    if curl -fsSL --max-time 60 -o "$target" "https://gg.2788818.xyz" 2>/dev/null; then
      chmod 755 "$target" && ok "快捷命令 gg 已就绪，以后在任何目录输入 gg 即可打开菜单"
    fi
  elif [ ! -e "$target" ] || ! cmp -s "$self" "$target" 2>/dev/null; then
    install -m 755 "$self" "$target" 2>/dev/null \
      && ok "快捷命令 gg 已就绪，以后在任何目录输入 gg 即可打开菜单"
  fi
}
self_update() {
  need_root || return 1
  local tmp; tmp=$(mktemp) || return 1
  local ts; ts=$(date +%s)
  msg "当前版本 v$VERSION，正在拉取最新版..."
  # 短域名优先（Worker 转发 GitHub，带时间戳绕缓存），失败再试 GitHub raw
  if ! curl -fsSL --max-time 60 -o "$tmp" "https://gg.2788818.xyz/?t=$ts" || [ ! -s "$tmp" ]; then
    if ! curl -fsSL --max-time 60 -o "$tmp" "https://raw.githubusercontent.com/ooosnsn/gg-vps/main/gg-vps.sh?t=$ts" || [ ! -s "$tmp" ]; then
      err "下载失败，未做任何修改"; rm -f "$tmp"; return 1
    fi
  fi
  if ! bash -n "$tmp" 2>/dev/null || ! grep -q 'gg-vps.sh' "$tmp"; then
    err "下载的文件校验不通过，已丢弃"; rm -f "$tmp"; return 1
  fi
  local newver; newver=$(grep -m1 '^VERSION=' "$tmp" | cut -d'"' -f2)
  msg "下载到版本 v$newver"
  local self; self=$(readlink -f "$0" 2>/dev/null || echo "$0")
  install -m 755 "$tmp" "$self" || { err "写入 $self 失败"; rm -f "$tmp"; return 1; }
  install -m 755 "$tmp" "${GG_SHORTCUT_PATH:-/usr/local/bin/gg}" || warn "写入快捷命令失败"
  rm -f "$tmp"
  local installed; installed=$(grep -m1 '^VERSION=' "${GG_SHORTCUT_PATH:-/usr/local/bin/gg}" 2>/dev/null | cut -d'"' -f2)
  if [ "$installed" != "$newver" ]; then err "更新后校验失败：快捷命令版本 v${installed:-未知}，期望 v$newver"; return 1; fi
  "$self" regen >/dev/null 2>&1 # 更新后自动重新生成订阅文件（新配置立即生效）
  if [ "$newver" = "$VERSION" ]; then ok "已是最新版 v$VERSION"
  else ok "更新完成：v$VERSION → v$newver，正在以新版重开菜单..."; exec "$self" menu; fi
}
uninstall_script() { # 卸载 gg 脚本：可选只删脚本保留节点，或连节点/服务/跳跃规则一起清
  need_root || return
  title "卸载 gg 脚本"
  msg "1. 只卸载脚本（删 gg 快捷命令，节点和服务保留继续运行）"
  msg "2. 卸载脚本+节点（备份后删节点/服务/订阅/跳跃规则，再删 gg 命令）"
  msg "0. 返回"
  local c; read -r -p "请输入数字 : " c || return
  case "$c" in
    1) confirm "确认只卸载 gg 脚本命令？节点保留" || return ;;
    2) confirm "确认卸载 gg 脚本和全部节点？会先备份配置" || return
       uninstall_nodes ;;
    *) return ;;
  esac
  local target="${GG_SHORTCUT_PATH:-/usr/local/bin/gg}" self
  self=$(readlink -f "$0" 2>/dev/null || echo "$0")
  rm -f "$target"
  [ "$self" != "$target" ] && [ -f "$self" ] && rm -f "$self"
  ok "gg 脚本已卸载"
  exit 0
}
main_menu() {
  install_shortcut
  while :; do
    banner
    msg "1. 系统概览"
    msg "2. 系统调教【BBR/swap/SSH/防火墙/DNS】"
    sep
    msg "3. Docker 管理"
    msg "4. 网络测试【ping/测速/IP/回程路由】"
    msg "5. 节点搭建【七协议一键搭建】"
    msg "6. 节点管理【免流SNI/端口跳跃/国旗/订阅】"
    msg "7. 备份与恢复"
    sep
    msg "8. 一键DD重装系统【清空整盘，双重确认】"
    msg "9. 甬哥五合一精装桶【sing-box-yg】"
    sep
    msg "10. 更新脚本【拉取最新版】"
    msg "11. 卸载脚本"
    msg "0. 退出脚本"
    status_block
    local c; read -r -p "请输入数字 [0-10] :" c || return
    case "$c" in
      1) sys_info ;; 2) tune_menu ;; 3) docker_menu ;; 4) net_menu ;;
      5) build_nodes ;; 6) node_manage_menu ;; 7) backup_menu ;; 8) dd_menu ;;
      9) yg_menu ;; 10) self_update ;; 11) uninstall_script ;;
      0) msg "拜拜"; return ;; *) warn "无效选择" ;;
    esac
    pause
  done
}
usage() {
  cat <<EOF
gg-vps.sh v$VERSION —— VPS 调教 + sing-box 节点搭建（原创实现，无统计上报）
用法:
  gg            打开中文交互菜单
  gg info       系统概览（只读，不需 root）
  gg nodes      查看节点链接与订阅
  gg restart    重启节点服务
  gg dd         一键 DD 重装系统（清空整盘！菜单内双重确认）
  gg yg         甬哥五合一精装桶（sing-box-yg 菜单壳集成）
  gg update     从 GitHub 更新脚本到最新版（快捷命令 gg 同步更新）
  gg uninstall  卸载 gg 脚本（可选保留节点）
  gg genconfig  按当前/默认参数生成 config.json 与链接到 \$GGBOX_DIR（测试/离线用）
  gg help       本帮助
环境变量: GGBOX_DIR 节点目录(默认 /etc/ggbox)  GGBOX_BIN sing-box 内核路径
EOF
}
case "${1:-menu}" in
  menu) main_menu ;;
  info) sys_info ;;
  nodes) show_links ;;
  regen) load_state; [ -n "${UUID:-}" ] && write_links ;; # 隐藏：重新生成链接/订阅文件
  restart) need_root && load_state && systemctl restart "$SERVICE" && hop_apply_all && ok "节点服务已重启（跳跃规则已重下发/自愈）" ;;
  dd) dd_menu ;;
  yg) yg_menu ;;
  hop-apply) # 隐藏命令：gg-hop.service 开机重新下发端口跳跃规则
    need_root && load_state && hop_apply_all ;;
  update) self_update ;;
  uninstall) uninstall_script ;;
  genconfig) # 离线生成：不装服务、不改系统
    init_state && gen_cert && write_config && write_links \
      && ok "已生成 $CONF 与 $LINKS" && show_links ;;
  help|-h|--help) usage ;;
  *) err "未知参数：$1"; usage; exit 1 ;;
esac
