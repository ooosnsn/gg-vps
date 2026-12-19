# gg-vps.sh —— gg 自己的 VPS 一键脚本

VPS 系统调教 + sing-box 节点搭建，单文件 bash，中文菜单。
功能灵感来自科技lion kejilion/sh（Apache-2.0）的 VPS 管理思路与老王 eooce/Sing-box（MIT）的多协议节点思路；本脚本为原创实现，未复制其代码。**无任何统计上报/遥测。**

## 安装

在 VPS 上用 root 执行：

```bash
curl -fsSL -o gg-vps.sh https://raw.githubusercontent.com/ooosnsn/gg-vps/main/gg-vps.sh && chmod +x gg-vps.sh && ./gg-vps.sh
```

首次运行会询问是否安装快捷命令，装好后以后直接输入 `gg` 打开菜单。

命令行入口：

```bash
gg            # 中文交互菜单
gg info       # 系统概览（只读，不需 root）
gg nodes      # 查看节点链接与订阅
gg restart    # 重启节点服务
gg help       # 帮助
```

## 功能

主菜单：1 系统概览 / 2 系统调教 / 3 Docker 管理 / 4 网络测试 / 5 节点搭建 / 6 节点管理 / 7 备份与恢复

- **系统调教**：系统更新、垃圾清理、BBR、swap、时区 Asia/Shanghai、DNS 优化、SSH 端口修改、fail2ban、防火墙端口（ufw 优先）、常用工具、内核参数优化、改主机名、重启服务器。改系统文件前自动备份，破坏性操作二次确认。
- **Docker 管理**：安装、容器启停/重启/日志、镜像列表、清理无用镜像。
- **网络测试**：ping、下载测速、IP 信息、端口监听、回程路由。
- **节点搭建**：从 SagerNet/sing-box 官方 Release 下载最新内核（amd64/arm64 自动识别），独立目录 `/etc/ggbox`、systemd 服务 `gg-singbox`，不与老王原脚本的 `/etc/sing-box` 冲突。
  - 一键四协议：**VLESS-Reality / Hysteria2 / TUIC / VMess-WS**，可选加 **AnyTLS / SS2022 / Socks5**，可选 Argo cloudflared 快速隧道。
  - DNS/路由带实测修复设置：Google 8.8.8.8 + `ipv4_only`、route sniff + resolve、`auto_detect_interface`（缺这个会导致部分站点打不开）。
  - **Jetpac 免流 SNI**：节点管理里一键切 maps.google.com / api.whatsapp.com / grab.com / wa.me。
  - 输出全部链接 + base64 订阅，存 `/etc/ggbox/links.txt`、`sub.txt`；可选订阅 HTTP 服务（随机 token 路径）。
- **节点管理**：状态/启停/重启、看链接、改端口、增删可选协议、更新内核、卸载（先备份）。
- **备份与恢复**：`/etc/ggbox` 打包到 `/root/ggbox-backups/`，可列出/恢复。

## 注意事项

- **甲骨文等云厂商必须在控制台安全列表放行端口**：Reality/VMess/AnyTLS/SS2022/Socks5 是 TCP，Hysteria2/TUIC 是 **UDP**。只放 TCP 的话 HY2/TUIC 不通。脚本搭建完会明确列出要放行的端口。
- 改 SSH 端口前先在安全列表放行新端口，改完先用新端口开新会话验证，再关旧会话。
- hy2/tuic/anytls 用自签证书，客户端需开「允许不安全/跳过证书验证」（链接里已带 insecure 参数）。
- Argo 快速隧道域名重启后会变，变了要重新取链接（`gg nodes`）。
- 订阅 HTTP 是明文 + 随机 token，链接不要外传。
- 主要支持 Debian/Ubuntu，dnf/apk 尽力兼容。节点功能需要 systemd。

## 测试/离线生成配置

```bash
GGBOX_DIR=/tmp/ggbox-test GGBOX_BIN=/path/to/sing-box ./gg-vps.sh genconfig
sing-box check -c /tmp/ggbox-test/config.json
```
