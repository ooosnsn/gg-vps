# gg-vps.sh —— gg 自己的 VPS 一键脚本

VPS 系统调教 + sing-box 节点搭建 + 一键 DD 重装系统 + 甬哥五合一精装桶，单文件 bash，中文菜单。
功能灵感来自科技lion kejilion/sh（Apache-2.0）的 VPS 管理思路与老王 eooce/Sing-box（MIT）的多协议节点思路；本脚本为原创实现，未复制其代码。**无任何统计上报/遥测。**

## 安装

在 VPS 上用 root 执行：

```bash
bash <(curl -sL gg.2788818.xyz)
```

root 首次运行菜单会自动安装快捷命令到 `/usr/local/bin/gg`（不再询问，版本变化时自动同步），以后在任何目录直接输入 `gg` 打开菜单。`gg update` 可从 GitHub 更新到最新版。

快捷命令一览：`gg` = 本脚本菜单；`yg` = 甬哥五合一菜单；`lw` = 老王脚本菜单。甬哥与老王原装入口都叫 `sb` 会互相覆盖，本脚本把它们按归属复制成 `yg` / `lw`（复制件，互不影响），原 `sb` 保留兼容。

命令行入口：

```bash
gg            # 中文交互菜单
gg info       # 系统概览（只读，不需 root）
gg nodes      # 查看节点链接与订阅
gg restart    # 重启节点服务
gg dd         # 一键 DD 重装系统（清空整盘！）
gg yg         # 甬哥五合一精装桶
gg help       # 帮助
```

## 功能

主菜单：1 系统概览 / 2 系统调教 / 3 Docker 管理 / 4 网络测试 / 5 节点搭建 / 6 节点管理 / 7 备份与恢复 / 8 一键DD重装系统 / 9 甬哥五合一精装桶

- **系统调教**：系统更新、垃圾清理、BBR、swap、时区 Asia/Shanghai、DNS 优化、SSH 端口修改、fail2ban、防火墙端口（ufw 优先）、常用工具、内核参数优化、改主机名、重启服务器。改系统文件前自动备份，破坏性操作二次确认。
- **Docker 管理**：安装、容器启停/重启/日志、镜像列表、清理无用镜像。
- **网络测试**：ping、下载测速、IP 信息、端口监听、回程路由。
- **节点搭建**：从 SagerNet/sing-box 官方 Release 下载最新内核（amd64/arm64 自动识别），独立目录 `/etc/ggbox`、systemd 服务 `gg-singbox`，不与老王原脚本的 `/etc/sing-box` 冲突。
  - 一键四协议：**VLESS-Reality / Hysteria2 / TUIC / VMess-WS**，可选加 **AnyTLS / SS2022 / Socks5 / Snell v6**（节点管理选 16 增删，sing-box 内核原生入站，mode=default，链接为小火箭格式 `snell://base64(chacha20-ietf-poly1305:PSK@host:port)?version=6&mode=default&reuse=1&udp=1`（明文 PSK 写法小火箭导入密码为空） 进订阅；Snell 无 SNI，不参与免流切换），可选 Argo cloudflared 快速隧道。
  - DNS/路由带实测修复设置：Google 8.8.8.8 + `ipv4_only`、route sniff + resolve、`auto_detect_interface`（缺这个会导致部分站点打不开）。
  - **一键免流 SNI（Jetpac/Red Bull）**：节点管理选 9，一键切 maps.google.com（回车默认）/ api.whatsapp.com / grab.com / wa.me / a-trust.at（Red Bull 实测免流），也可直接输入自定义域名（格式校验，不合法重输），选 6 恢复默认 www.microsoft.com。切换时**全协议同步**：Reality 的 SNI 与握手域名、HY2/TUIC/AnyTLS 链接 sni、自签证书（CN+SAN 跟随域名自动重生成）、HY2 伪装站（masquerade）全部换成所选域名，链接与 base64 订阅自动重新生成，HY2 链接带证书指纹 `pinSHA256`。**切换后客户端必须更新订阅/重新导入链接**，否则旧 HY2 链接的指纹 pin 会失效。平时改端口/增删协议不会换证书，指纹保持稳定。
  - 输出全部链接 + base64 订阅，存 `/etc/ggbox/links.txt`、`sub.txt`；可选订阅 HTTP 服务（随机 token 路径）。
  - **端口跳跃（HY2/TUIC）**：节点管理选 14，分别开启/修改/关闭 Hysteria2 与 TUIC 的 UDP 端口跳跃。原理是 iptables/ip6tables nat PREROUTING 把一段 UDP 端口范围 DNAT 到协议主端口，客户端在范围内跳端口，服务端只监听主端口，抗封锁/绕运营商 UDP QoS。范围格式 `起始-结束`（回车默认 HY2 `40000-41000`、TUIC `41001-42000`），校验 1000-65535、起始<结束、最多 10000 个端口、不得与本脚本其他协议端口或另一协议的跳跃范围重叠。规则下发幂等（先删指向主端口的旧规则再加，不堆积、不动别人的 PREROUTING 规则），改 HY2/TUIC 主端口时跳跃自动跟随新主端口；开机由 `gg-hop.service` 自动恢复，两个都关时自动 disable 并删规则。无 iptables/systemctl 时明确报错不开启。
    - **HY2** 链接自动带 `&mport=起始-结束`，客户端更新订阅后自动跳端口。
    - **TUIC** 链接不带 `mport`（与甬哥做法一致）：服务端多端口复用已生效，但客户端需手动把端口改到范围内任意端口，或使用支持多端口的客户端配置。
    - **云厂商安全列表/防火墙必须放行整个 UDP 跳跃范围**，只放主端口的话跳跃端口不通。
- **节点管理**：状态/启停/重启、看链接、改端口、增删可选协议、一键免流 SNI、端口跳跃、节点国旗（选 15，给节点名加国旗 emoji 前缀，纠正小火箭等客户端按 IP 库误判国旗，如澳洲机显示台湾）、更新内核、卸载（先备份，跳跃规则一并清理）。
- **备份与恢复**：`/etc/ggbox` 打包到 `/root/ggbox-backups/`，可列出/恢复。
- **一键 DD 重装系统**（`gg dd`）：菜单选系统，下载上游脚本运行（不嵌入上游代码）。支持 Debian 10-13、Ubuntu 20.04-26.04、Rocky/Alma/Oracle Linux 9-10、Fedora 43-44、CentOS 9-10、Alpine、Arch、Kali、openEuler、openSUSE Tumbleweed、fnOS 飞牛、Windows 7/10/11、Windows Server 2019/2022/2025、Windows 11 ARM、自定义 DD 镜像、Alpine 救援系统、netboot.xyz。
  - 后端分工与科技lion 一致：Linux/自定义DD/救援/netboot/Win7/Win11 ARM 走 [bin456789/reinstall](https://github.com/bin456789/reinstall)；Alpine 与主流 Windows 走 [leitbogioro/Tools](https://github.com/leitbogioro/Tools) 的 InstallNET.sh。感谢两位上游作者。
  - 安全流程比原版更严：红字警告 + 显示当前机器信息防装错；执行前完整打印将运行的命令（密码打码）；必须输入大写 `DD` 再加一次 y/n 双重确认，取消则不下载不运行；上游脚本失败不重启；成功后 10 秒倒计时可 Ctrl+C 取消重启。
  - Linux 可自设 root 密码、SSH 端口、静态 IP `--ci`。**默认密码警告**：不设密码时 root 默认 `123@@@`（InstallNET 的 Alpine 为 `LeitboGi0ro`、Windows 为 `Teddysun.com`，reinstall 的 Windows 为 `123@@@`），都是公开默认值，**装完第一时间改密码**。
  - **静态 IP 必须加 `--ci`**：静态 IP 机器装 Debian/Ubuntu/RHEL 系时在菜单里选加 `--ci`，否则新系统可能没网；DHCP 机器（如甲骨文默认）不要加。
- **甬哥五合一精装桶**（`gg yg`）：菜单壳集成上游 [yonggekkk/sing-box-yg](https://github.com/yonggekkk/sing-box-yg)（GPL-3.0，感谢甬哥kkk），下载运行其 `sb.sh`，不嵌入上游代码。五协议共存：**Vless-reality-vision / Vmess-ws(tls)+Argo / Hysteria-2 / Tuic-v5 / Anytls**。
  - 独家点：自签/acme 双证书切换、Argo 固定+临时双隧道共存、Psiphon 赛风分流、本地 IP 订阅、Mihomo 与 sing-box 客户端配置生成。它与 gg 自带五协议功能重叠，独家价值就在这些。
  - 子菜单：安装/更新、进入甬哥主菜单、查看节点/订阅、服务状态（只读）、卸载、修复快捷命令。配置在 `/etc/s-box`，服务名 `sing-box`/`argo`，快捷命令 `yg`。
  - **快捷命令已分家**：甬哥与老王原装入口都叫 `sb`，后装的会覆盖先装的 `sb`（节点本身不互相删除）。安装/更新甬哥后本脚本自动修复，也可在子菜单选 6 手动修复：按内容判归属，把甬哥入口复制为 `/usr/local/bin/yg`、老王入口（真身 `/etc/sing-box/sb.sh`）复制为 `/usr/local/bin/lw`，是复制件不是软链，之后 `sb` 再被谁覆盖都不影响 `yg`/`lw`。以后甬哥输 `yg`、老王输 `lw`。
  - 与 gg 自带节点（`/etc/ggbox`）、老王（`/etc/sing-box`）可并存，但端口不能撞；甲骨文等云厂商控制台要放行它用的 TCP/UDP 端口（HY2/TUIC 是 UDP）。
  - 安装前会打印将下载的 URL 与将运行的命令并要求确认，取消则不下载不运行；卸载走甬哥自己菜单（选 2），本脚本不直接删 `/etc/s-box`。

## 注意事项

- **DD 重装会清空整盘**，预计约 15 分钟失联，务必提前备份。甲骨文 ARM/UEFI 机器慎用 Windows（Win11 ARM 镜像为第三方打包）；OpenVZ/LXC 容器不支持 DD。改 SSH 端口重装前先在云控制台安全列表放行新端口。

- **甲骨文等云厂商必须在控制台安全列表放行端口**：Reality/VMess/AnyTLS/SS2022/Socks5/Snell 是 TCP，Hysteria2/TUIC 是 **UDP**。只放 TCP 的话 HY2/TUIC 不通。脚本搭建完会明确列出要放行的端口。开启端口跳跃后，跳跃的**整个 UDP 范围**也要放行。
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
