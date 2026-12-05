# smartdns-openwrt

面向 **OpenWrt 21.02–23.05**（21.02 / 22.03 / 23.05）分支的 smartdns 打包仓库，只提供精简版：独立 init、独立配置目录（`/etc/smartdns-lite/`）、独立 LuCI 页面。运行期不读写系统自带 `smartdns` 包的配置与 init；注意二进制同样是 `/usr/sbin/smartdns`，因此不能与官方 `smartdns` 包同时安装。

## 包结构

| 软件包 | 内容 | 依赖 |
| --- | --- | --- |
| `smartdns-lite` | 主程序 `/usr/sbin/smartdns`；init 脚本 `/etc/init.d/smartdns-lite`；`/etc/config/smartdns-lite`；`/etc/smartdns-lite/custom.conf` 与 `domain-set`/`ip-set` 目录 | `libc`、`libpthread`、`zlib`、`smartdns-openssl3`（默认安装） |
| `smartdns-openssl3` | OpenSSL 3 运行库：`/usr/lib/smartdns/libssl.so.3`、`libcrypto.so.3`（隐藏包，默认随 `smartdns-lite` 安装） | `libc` |
| `smartdns-ui` | Web 面板：`/usr/lib/smartdns_ui.so` 与 `/usr/share/smartdns/wwwroot` | `smartdns-lite` |
| `luci-app-smartdns-lite` | LuCI 页面（JS、中文翻译、菜单、ACL），本包只有页面资源 | `smartdns-lite`，可选 `smartdns-ui` |

`smartdns-lite` 一个包同时提供二进制、init 与配置，装完即可用；LuCI 页面只负责读写 `/etc/config/smartdns-lite` 与 `/etc/smartdns-lite/`。

安装 `luci-app-smartdns-lite` 时，`Include WebUI` 选项（`PACKAGE_luci-app-smartdns-lite_INCLUDE_WebUI`，**默认关闭**）决定是否一并安装面板。
默认只安装 DNS 服务端；需要面板时，在 menuconfig 中勾选该子选项，或在 `.config` 中写入 `CONFIG_PACKAGE_luci-app-smartdns-lite_INCLUDE_WebUI=y`（等价于直接选中 `CONFIG_PACKAGE_smartdns-ui=y`）。
未安装面板时，LuCI 页面不会显示 Web 面板相关设置。
若曾开启 Web 面板后又卸载 `smartdns-ui`，init 脚本会检测到插件缺失并跳过面板配置，不影响 DNS 服务启动。

## 默认配置

默认值只存在于两处：LuCI 页面的 `o.default` 与 init 脚本的 `config_get` 兜底值，两者逐项一致；出厂 `/etc/config/smartdns-lite` **只保留 `enabled` 与上游服务器**，其余选项一律不预写，用户改过的值才会落到 UCI 里：

| 选项 | 默认值 |
| --- | --- |
| 测速模式 | `tcp-syn:443,tcp-syn:80,ping` |
| 响应模式 | 最快 Ping（`first-ping`） |
| TCP 监听 | 开（`tcp_server`） |
| 双栈 IP 优选 | 关 |
| 域名预加载 | 开 |
| 缓存过期服务 | 开 |
| 缓存大小 | 8000 |
| 持久化缓存 | 关 |
| 解析本地主机名 | 开 |
| mDNS 查询 | 开 |
| 强制 HTTPS SOA | 开 |
| 强制 AAAA SOA | 关 |

上表既是页面默认值，也是 init 脚本的兜底值：不打开页面、不写任何选项，生成的运行配置就按上表取值（`dualstack-ip-selection no`、`cache-persist no` 等）。只有打开页面并保存后，这些值才会写进 `/etc/config/smartdns-lite`。

默认上游服务器：

| 名称 | 地址 | 类型 | 额外参数 |
| --- | --- | --- | --- |
| Alidns | `h3://dns.alidns.com/dns-query` | h3 | |
| DNSPod | `https://doh.pub/dns-query` | https | |
| Bootstrap DNS | `223.5.5.5` | udp | `-bootstrap-dns` |
| Bootstrap DNS | `119.29.29.29` | udp | `-bootstrap-dns` |

只含域名的上游本身需要先解析域名，因此默认附带两个 `-bootstrap-dns` 的纯 IP 上游用于引导。这两条记录不写入 UCI 配置，而是放在 `/etc/smartdns-lite/custom.conf` 中：

```conf
server 223.5.5.5 -bootstrap-dns
server 119.29.29.29 -bootstrap-dns
```

因此 UCI 中的上游只有 Alidns（h3）与 DNSPod（https）两条 `list servers`；Bootstrap 则随自定义配置一起显示和编辑，不出现在上游列表中。

## 关于 luci-app-smartdns-lite

`luci-app-smartdns-lite` 是面向“只做国内分流 / 分流域名”场景的精简配置页面，核心与配置由 `smartdns-lite` 提供，本包只包含页面资源。

init 脚本把页面设置生成为完整的 `/var/etc/smartdns/smartdns-lite.conf`，以 procd 服务 `smartdns-lite` 启动独立的 smartdns 实例，不读写系统自带 `smartdns` 包的配置，也不调用它的 init。三种模式的行为：

| 模式 | 监听端口 | 对 dnsmasq 的处理 |
| --- | --- | --- |
| Main DNS Server | 53 | 接管：dnsmasq 关闭 DNS（`port=0`），并通过 DHCP option 6 把网关地址下发给客户端 |
| Upstream DNS Server | 自定义（默认 6053） | 不修改 dnsmasq，适合客户端手动指向该端口 |
| Dnsmasq Upstream Server | 自定义（默认 6053） | 把 dnsmasq 的上游指向 `127.0.0.1:<端口>` |

使用要点：

- 必须先安装 `smartdns-lite`（本包依赖已声明）；页面状态栏展示的是 `smartdns-lite` 服务的运行状态。
- `Main DNS Server` 模式依赖 `network.lan.ipaddr`；取不到 LAN 地址时不会接管 dnsmasq，smartdns 会因 53 端口被占用而启动失败，此时请改用其余两种模式或手动释放 53 端口。
- 关闭本页面中的 `enabled` 后，会删除生成的配置、恢复 dnsmasq 并停止实例；执行 `/etc/init.d/smartdns-lite stop` 同样会恢复 dnsmasq 并清理 TPROXY 规则。
- 默认同时监听 UDP 与 TCP（`bind` + `bind-tcp`），可用基本设置页的「TCP 服务器」开关关闭。关闭后 UDP 响应被截断（TC=1）时，客户端改走 TCP 会超时，一般不建议关闭。
- 基本设置页按「服务配置 → 上游 → 面板」分组：服务开关、服务模式、端口、TCP 监听，然后是上游服务器与广告拦截域名列表，装了 `smartdns-ui` 时末尾是 WebUI 选项。高级设置页按「测速与响应 → 缓存 → 本地解析 → SOA → TTL」分组。
- 安装 `smartdns-ui` 后，基本设置页会显示 WebUI 选项（启用、端口、数据库目录、日志保存天数）；启用后 `plugin smartdns_ui.so`、`data-dir` 等指令写入本页面生成的配置文件，运行状态右侧同时出现“打开 WebUI”按钮。默认数据目录为 `/var/lib/smartdns-lite`。
- 配置与运行文件集中在 `/etc/smartdns-lite/`：自定义配置页读写 `/etc/smartdns-lite/custom.conf`，上传目录为 `/etc/smartdns-lite/{domain-set,ip-set}`，缓存文件默认 `/etc/smartdns-lite/smartdns.cache`；运行配置为 `/var/etc/smartdns/smartdns-lite.conf`。
- 自定义设置页在 `custom.conf` 编辑框下方提供日志与审计选项：`log_level`、`log_output_mode`、`log_size`、`log_num`、`log_file`，以及 `enable_audit_log`、`audit_log_output_mode`、`audit_log_size`、`audit_log_num`、`audit_log_file`。默认 `log_level=off`、`log_output_mode=syslog`、审计关闭，文件模式为 `64K` × `1`；即默认不记录日志，需要排查问题时再调高级别。

## 兼容性（OpenWrt 21.02–23.05）

- **LuCI 接口**：已对照 `openwrt/luci` 的 `openwrt-21.02` 分支逐项确认，页面使用的 `poll`（内置类与 `poll.add`）、`fs.stat/fs.trimmed/fs.exec`、`uci.get_first/unload/sections`、`ui.createHandlerFn`、`L.resolveDefault`、`form.Value`（含 `value()` 预设）、`form.FileUpload`（`root_directory`）、`form.SectionValue`、`form.GridSection`、`form.DynamicList`、`form.TextValue`、`validation` 的 `port`/`uinteger`/`ipaddr`/`or()` 均可用，不依赖 ucode 或 23.05+ 才有的接口，因此同样适用于 21.02–23.05。
- **前端语法**：页面使用 ES2020（可选链 `?.`、空值合并 `??`、`replaceChildren`、`String.prototype.includes`、`startsWith`），在 21.02–23.05 的 LuCI 中不做转译。`replaceChildren` 需要 Chrome/Edge 86+、Firefox 78+、Safari 14+，更旧的浏览器上状态栏会一直停在“正在收集数据”；不支持 IE（按设计不再兼容旧标准）。
- **Shell**：init 脚本为 POSIX sh（busybox ash），无 bash 语法；依赖 `iptables`/`ip6tables`，TPROXY 规则在存在 `nft` 时优先使用 nftables，`ipset` 仅在使用 ipset 规则时需要。
- **构建**：`rules.mk` 强制使用 bash，Makefile 中的花括号展开安全；init 脚本由 `smartdns-lite` 以 `INSTALL_BIN` 安装为 0755，不依赖仓库检出时的文件权限位。

## 安装与启用

从源码编译固件时，`rootfs.mk` 会自动执行 `rc.common <init> enable`，无需额外操作。
通过 `opkg` 安装 `.ipk` 时（本仓库不再提供 postinst/prerm），需要手动启用：

```sh
/etc/init.d/smartdns-lite enable
```

升级：

```sh
opkg upgrade smartdns-lite smartdns-ui luci-app-smartdns-lite
```

`/etc/config/smartdns-lite` 与 `/etc/smartdns-lite/custom.conf` 已注册为 conffile，会保留用户修改。

> 从旧版本升级时，包名已从 `smartdns-core` + `smartdns-lite-conf` 合并为 `smartdns-lite`。请先备份 `/etc/config/smartdns-lite` 与 `/etc/smartdns-lite/`，执行 `opkg remove smartdns-core smartdns-lite-conf`（或更早的单包 `smartdns`），再安装 `smartdns-lite` 与 `luci-app-smartdns-lite`。旧版本遗留的 `/etc/init.d/smartdns`、`/etc/config/smartdns` 与 `/etc/smartdns/` 本仓库已不再提供，可手动删除。

## 为什么使用预构建二进制

本仓库直接使用 [PikuZheng/smartdns](https://github.com/PikuZheng/smartdns) 发布的 `smartdns_with_ui` 预构建包，其中已包含 **OpenSSL 3.5.9 (LTS)** 与 **smartdns-ui**。原因如下：

- **OpenSSL 版本**：OpenWrt 21.02 / 22.03 自带的 OpenSSL 为 1.1.1，缺少 QUIC / HTTP3 所需的 TLS 接口，因此 **不支持 DoQ / DoH3**；23.05 的 OpenSSL 3.0.x 也不满足预构建二进制的符号要求。预构建包内置 OpenSSL 3.5.9 LTS，从而补齐 DoQ / DoH3 支持。
- **运行库安装策略**：预构建二进制导入了带 `OPENSSL_3.2.0` / `OPENSSL_3.3.0` 版本标记的符号，而 OpenWrt 21.02–23.05 均不含 OpenSSL 3.5（21.02 / 22.03 为 1.1.1，23.05 为 3.0.x）。因此不再判断系统 OpenSSL 版本，默认安装隐藏包 `smartdns-openssl3`，把两个库放到 `/usr/lib/smartdns/`。init 脚本启动时设置 `LD_LIBRARY_PATH=/usr/lib/smartdns:/usr/lib:/lib`，确保加载自带库。
- **Rust 工具链**：`smartdns-ui` 由 Rust 编写，而 OpenWrt 21.02 的软件源中没有 Rust，无法在 21.02 上现场编译面板，只能使用预构建产物。

只能覆盖官方提供预构建的架构：`aarch64`、`arm`（armv7）、`x86_64`。

## 升级版本

修改 `smartdns/Makefile` 中的 `PKG_VERSION`，并按架构更新 `PKG_HASH`（对应 release 资产 `smartdns_with_ui.1.2026.v<版本>.<架构>.tar.gz`）。
三个软件包共用同一压缩包，版本与哈希只需维护一处。

## 构建

```sh
# 在 OpenWrt 21.02–23.05 源码树中
ln -s /path/to/smartdns-openwrt/smartdns package/smartdns
ln -s /path/to/smartdns-openwrt/luci-app-smartdns-lite package/luci-app-smartdns-lite

make menuconfig   # Network -> IP Addresses and Names -> smartdns-lite / smartdns-ui；LuCI -> Applications -> luci-app-smartdns-lite
make package/smartdns/compile V=s
make package/luci-app-smartdns-lite/compile V=s
```

`Include WebUI` 默认关闭：只装服务端时无需额外操作；需要 Web 面板时，请在选择 `luci-app-smartdns-lite` 后勾选该子选项，或直接选中 `smartdns-ui`（两者等价），否则 `smartdns-ui` 不会被编译进固件。
