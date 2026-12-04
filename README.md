# smartdns-openwrt

面向 **OpenWrt 24.10 / 25.12 / main 及以上版本** 的 smartdns 打包仓库，仅支持 **firewall4**，包含 `smartdns-lite`（二进制与精简配置）、Web 面板以及基于 **ucode** 的精简版 LuCI 应用。服务端、Web 面板与 LuCI 页面拆分为独立软件包，可分别安装、升级。

本仓库只提供一个 LuCI 应用：`luci-app-smartdns-lite`。旧版完整版 LuCI 应用与完整版配置包均已移除，只保留精简版的服务配置与页面。

## 包结构

| 软件包 | 内容 | 依赖 |
| --- | --- | --- |
| `smartdns-lite` | 主程序 `/usr/sbin/smartdns`、独立 init 脚本 `/etc/init.d/smartdns-lite`、`/etc/config/smartdns-lite`、`/etc/smartdns-lite/custom.conf` 与 `domain-set`/`ip-set` 目录 | `libc`、`libpthread`、`zlib`、`firewall4`；系统 OpenSSL < 3.5 时加 `smartdns-openssl3`，≥ 3.5 时加 `libopenssl` |
| `smartdns-openssl3` | OpenSSL 3 运行库：`/usr/lib/smartdns/libssl.so.3`、`libcrypto.so.3`（隐藏包，系统 OpenSSL < 3.5 时安装） | `libc` |
| `smartdns-ui` | Web 面板：`/usr/lib/smartdns_ui.so` 与 `/usr/share/smartdns/wwwroot` | `smartdns-lite` |
| `luci-app-smartdns-lite` | 精简版 LuCI 页面（ucode 模板、ucode 控制器、中文翻译、菜单、ACL） | `luci-base`、`smartdns-lite`，可选 `smartdns-ui` |

`smartdns-lite` 同时包含二进制、init 脚本与配置文件；LuCI 应用只包含页面资源，不再包含任何 JS 视图文件。

精简版由自己的 init 直接启动独立的 `smartdns-lite` 实例，不提供完整版的 `/etc/init.d/smartdns` 与 `/etc/config/smartdns`。

安装 `luci-app-smartdns-lite` 时，`Include WebUI` 选项（`PACKAGE_luci-app-smartdns-lite_INCLUDE_WebUI`，**默认关闭**）决定是否一并安装面板。默认只安装 DNS 服务端；需要面板时，在 menuconfig 中勾选该子选项，或在 `.config` 中写入 `CONFIG_PACKAGE_luci-app-smartdns-lite_INCLUDE_WebUI=y`（等价于直接选中 `CONFIG_PACKAGE_smartdns-ui=y`）。未安装面板时，页面不会显示 WebUI 相关设置；init 脚本也会跳过面板配置，不影响 DNS 服务启动。

## 默认配置

页面默认值如下；出厂 UCI 配置写入其中大部分键，未写入的键由 init 兜底值决定，打开页面保存一次后按表中取值：

| 选项 | 默认值 |
| --- | --- |
| 测速模式 | `tcp-syn:443,tcp-syn:80,ping` |
| 响应模式 | 最快 Ping（`first-ping`） |
| 双栈 IP 优选 | 开 |
| 域名预加载 | 开 |
| 缓存过期服务 | 开 |
| 缓存大小 | 8000 |
| 持久化缓存 | 开 |
| 缓存文件 | `/etc/smartdns-lite/smartdns.cache` |
| 解析本地主机名 | 开 |
| mDNS 查询 | 开 |
| 强制 HTTPS SOA | 开 |
| 强制 AAAA SOA | 关 |
| Domain TTL Min | 600 |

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

因此 UCI 中的上游只有 Alidns（h3）与 DNSPod（https）两条 `list servers`；Bootstrap 则随自定义配置一起显示和编辑，不再出现在上游列表中。

## 关于 luci-app-smartdns-lite

`luci-app-smartdns-lite` 是面向“只做国内分流 / 分流域名”场景的精简配置页面，核心与配置由 `smartdns-lite` 提供，本包只包含页面资源。

页面已用 **ucode** 重构：表单由 `ucode/template/smartdns-lite/index.ut` 在服务端渲染，保存、文件上传、状态查询和重启由 `ucode/controller/smartdns_lite.uc` 处理。仓库中不再有 `htdocs/luci-static/resources/view/` 下的 JS 视图；页面只保留少量内联脚本用于标签页切换、动态列表增删和状态轮询。

精简版**不依赖** `/etc/init.d/smartdns`：它的 init 脚本把页面设置生成为完整的 `/var/etc/smartdns/smartdns-lite.conf`，以 procd 服务 `smartdns-lite` 启动独立的 smartdns 实例，不写入 `smartdns` 的 UCI 配置，也不调用完整版的 init。三种模式的行为：

| 模式 | 监听端口 | 对 dnsmasq 的处理 |
| --- | --- | --- |
| Main DNS Server | 53 | 接管：dnsmasq 关闭 DNS（`port=0`），并通过 DHCP option 6 把网关地址下发给客户端 |
| Upstream DNS Server | 自定义（默认 6053） | 不修改 dnsmasq，适合客户端手动指向该端口 |
| Dnsmasq Upstream Server | 自定义（默认 6053） | 把 dnsmasq 的上游指向 `127.0.0.1:<端口>` |

使用要点：

- 必须先安装 `smartdns-lite`（本包依赖已声明）；页面状态栏展示的是 `smartdns-lite` 服务的运行状态。
- `Main DNS Server` 模式依赖 `network.lan.ipaddr`；取不到 LAN 地址时不会接管 dnsmasq，smartdns 会因 53 端口被占用而启动失败，此时请改用其余两种模式或手动释放 53 端口。
- 关闭本页面中的 `enabled` 后，会删除生成的配置、恢复 dnsmasq 并停止实例；执行 `/etc/init.d/smartdns-lite stop` 同样会恢复 dnsmasq 并清理 TPROXY 规则。
- 页面分为基础设置、高级设置、家长控制、域名规则、CloudFlare CDN IP 与自定义设置六个标签页，覆盖上游、广告拦截、服务模式/端口、测速与响应模式、缓存、本地主机名、mDNS、SOA、域名 TTL、家长控制、域名分流、TPROXY、nftset 以及日志与审计选项。
- 安装 `smartdns-ui` 后，基础设置页会显示 WebUI 选项（启用、端口、数据库目录、日志保存天数）；启用后 `plugin smartdns_ui.so`、`data-dir` 等指令写入本页面生成的配置文件，运行状态右侧同时出现“打开 WebUI”按钮。默认数据目录为 `/var/lib/smartdns-lite`，避免与完整版数据库互相影响。
- 精简版使用独立的 `/etc/smartdns-lite/` 目录：自定义配置页读写 `/etc/smartdns-lite/custom.conf`，上传目录为 `/etc/smartdns-lite/{domain-set,ip-set}`，缓存文件默认 `/etc/smartdns-lite/smartdns.cache`。运行配置为 `/var/etc/smartdns/smartdns-lite.conf`。
- 自定义设置页在 `custom.conf` 编辑框下方提供日志与审计选项：`log_level`、`log_output_mode`、`log_size`、`log_num`、`log_file`，以及 `enable_audit_log`、`audit_log_output_mode`、`audit_log_size`、`audit_log_num`、`audit_log_file`。精简版默认 `log_level=off`、`log_output_mode=syslog`、审计关闭，其余默认值与完整版相同（文件模式 `64K` × `1`）。

## 兼容性

- **系统**：仅面向 OpenWrt **24.10 / 25.12 / main 及以上版本**，且使用 **firewall4**；不再支持 iptables/ip6tables/ipset。
- **LuCI**：ucode 模板与控制器需要支持 ucode 的 LuCI（OpenWrt 24.10 及以上）。旧版 21.02 的 JS/Lua 视图接口不再适用。
- **前端**：页面主体由服务端渲染，仅使用少量现代 DOM API（`fetch`、`querySelectorAll`、`closest`、`cloneNode`）实现标签页、动态列表与状态轮询；请使用 Chrome/Edge 80+、Firefox 74+、Safari 13.1+，不支持 IE。
- **Shell**：精简版 init 脚本为 POSIX sh（busybox ash），无 bash 语法；TPROXY 规则由 `nft` 创建与清理，随 `firewall4` 依赖安装，不再调用 `iptables`/`ip6tables`/`ipset`；下载列表功能依赖 `wget`（HTTPS 链接需带 libustream 的 busybox wget 或 wget-ssl）。
- **构建**：`rules.mk` 强制使用 bash；init 脚本由 `smartdns-lite` 以 `INSTALL_BIN` 安装为 0755，不依赖仓库检出时的文件权限位。

## 安装与启用

从源码编译固件时，`rootfs.mk` 会自动执行 `rc.common <init> enable`，无需额外操作。
通过 `opkg` 安装 `.ipk` 时（本仓库不再提供 postinst/prerm），需要手动启用：

```sh
/etc/init.d/smartdns-lite enable
```

升级时：

```sh
opkg upgrade smartdns-lite luci-app-smartdns-lite
```

从旧版升级时，请先卸载已不再提供的完整版 LuCI 应用、完整版配置包、`smartdns-core` 与 `smartdns-lite-conf`，再安装 `smartdns-lite`。卸载前请备份 `/etc/config/smartdns`、`/etc/config/smartdns-lite`、`/etc/smartdns/` 与 `/etc/smartdns-lite/`。

`/etc/config/smartdns-lite` 与 `/etc/smartdns-lite/custom.conf` 已注册为 conffile，会保留用户修改。

## 为什么使用预构建二进制

本仓库直接使用 [PikuZheng/smartdns](https://github.com/PikuZheng/smartdns) 发布的 `smartdns_with_ui` 预构建包，其中已包含 **OpenSSL 3.5.9 (LTS)** 与 **smartdns-ui**。原因如下：

- **OpenSSL 版本**：OpenWrt 21.02 / 22.03 自带的 OpenSSL 为 1.1.1，缺少 QUIC / HTTP3 所需的 TLS 接口，因此 **不支持 DoQ / DoH3**；预构建包内置 OpenSSL 3.5.9 LTS，从而补齐 DoQ / DoH3 支持。
- **运行库安装策略**：预构建二进制导入了带 `OPENSSL_3.2.0` / `OPENSSL_3.3.0` 版本标记的符号，因此只有系统 OpenSSL ≥ 3.5 时才能直接复用系统库。24.10 自带 OpenSSL 3.0.x，不满足要求；25.12 / main 若提供 OpenSSL ≥ 3.5 才使用系统库。否则由隐藏包 `smartdns-openssl3` 把两个库安装到 `/usr/lib/smartdns/`。init 脚本启动时设置 `LD_LIBRARY_PATH=/usr/lib/smartdns:/usr/lib:/lib`，因此两种情况都能正确加载。
- **Rust 工具链**：`smartdns-ui` 由 Rust 编写，而 OpenWrt 21.02 的软件源中没有 Rust，无法在 21.02 上现场编译面板，只能使用预构建产物。

只能覆盖官方提供预构建的架构：`aarch64`、`arm`（armv7）、`x86_64`。

## 升级版本

修改 `smartdns/Makefile` 中的 `PKG_VERSION`，并按架构更新 `PKG_HASH`（对应 release 资产 `smartdns_with_ui.1.2026.v<版本>.<架构>.tar.gz`）。`smartdns-lite`、`smartdns-ui` 与 `smartdns-openssl3` 共用同一压缩包，版本与哈希只需维护一处。

## 构建

```sh
# 在支持 ucode 的 OpenWrt 源码树中（24.10 / 25.12 / main 及以上）
ln -s /path/to/smartdns-openwrt/smartdns feeds/package/smartdns
ln -s /path/to/smartdns-openwrt/luci-app-smartdns-lite feeds/luci/applications/luci-app-smartdns-lite

make menuconfig   # Network -> IP Addresses and Names -> smartdns-lite/smartdns-ui；LuCI -> Applications -> luci-app-smartdns-lite
make package/smartdns/compile V=s
make package/luci-app-smartdns-lite/compile V=s
```

`Include WebUI` 默认关闭：只装服务端时无需额外操作；需要 Web 面板时，请在选择 `luci-app-smartdns-lite` 后勾选该子选项，或直接选中 `smartdns-ui`（两者等价），否则 `smartdns-ui` 不会被编译进固件。
