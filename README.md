# smartdns-openwrt

面向 **OpenWrt 24.10 及以上**的 smartdns 打包仓库，只提供精简版：独立 init、独立配置目录（`/etc/smartdns-lite/`）、独立 LuCI 页面。运行期不读写系统自带 `smartdns` 包的配置与 init；注意二进制同样是 `/usr/sbin/smartdns`，因此不能与官方 `smartdns` 包同时安装。

## 系统要求

| 项目 | 要求 |
| --- | --- |
| OpenWrt | 24.10 及以上（仅 **firewall4 / nftables**，不再支持 iptables / ipset） |
| 浏览器 | 现代浏览器：Chrome / Edge 111+、Firefox 113+、Safari 16.4+ |
| OpenSSL | 系统 **低于 3.5** 时选「Bundled OpenSSL 3.5 runtime」（默认）；**3.5 及以上**改选「System OpenSSL」依赖系统 `libopenssl` |

## 包结构

| 软件包 | 内容 | 依赖 |
| --- | --- | --- |
| `smartdns-lite` | 主程序 `/usr/sbin/smartdns`；init 脚本 `/etc/init.d/smartdns-lite`；`/etc/config/smartdns-lite`；`/etc/smartdns-lite/custom.conf` 与 `domain-set`/`ip-set` 目录 | `libc`、`libpthread`、`zlib`、`firewall4`、`kmod-nft-tproxy`，另依赖 `smartdns-openssl3` 或 `libopenssl`（由构建选项决定，默认选前者，见下） |
| `smartdns-openssl3` | OpenSSL 3.5.9 运行库：`/usr/lib/smartdns/libssl.so.3`、`libcrypto.so.3`（可见包，默认随 `smartdns-lite` 选中；系统 OpenSSL ≥ 3.5 时可不选） | `libc` |
| `smartdns-ui` | Web 面板：`/usr/lib/smartdns_ui.so` 与 `/usr/share/smartdns/wwwroot` | `smartdns-lite` |
| `luci-app-smartdns-lite` | LuCI 页面（ucode 控制器 + 服务端模板、中文翻译、菜单、ACL），本包只有页面资源 | `smartdns-lite`，可选 `smartdns-ui` |

`smartdns-lite` 一个包同时提供二进制、init 与配置，装完即可用；LuCI 页面只负责读写 `/etc/config/smartdns-lite` 与 `/etc/smartdns-lite/`。

**OpenSSL 运行库**：预构建二进制需要 OpenSSL ≥ 3.5，用一组单选（Kconfig `choice`）决定依赖哪一方：

| 选项 | 实际依赖 |
| --- | --- |
| **Bundled OpenSSL 3.5 runtime**（`PACKAGE_smartdns-lite_OPENSSL3`，**默认**） | `smartdns-openssl3`，OpenSSL 3.5.9 装到 `/usr/lib/smartdns/`，不与系统库冲突 |
| **System OpenSSL (3.5 or newer)**（`PACKAGE_smartdns-lite_OPENSSL_SYSTEM`） | 系统 `libopenssl`（实际包名带 ABI 后缀，24.10 为 `libopenssl3`） |

两者互斥，`smartdns-lite` 的依赖随选择自动切换。`smartdns-openssl3` 是**可见包**（Libraries → SSL），也可以单独选中或卸载。

init 启动时只在 `/usr/lib/smartdns/libssl.so.3` 存在时才把它加到 `LD_LIBRARY_PATH` 最前面，因此两种选择都不需要额外配置。

安装 `luci-app-smartdns-lite` 时，`Include WebUI` 选项（`PACKAGE_luci-app-smartdns-lite_INCLUDE_WebUI`，**默认关闭**）决定是否一并安装面板。
默认只安装 DNS 服务端；需要面板时，在 menuconfig 中勾选该子选项，或在 `.config` 中写入 `CONFIG_PACKAGE_luci-app-smartdns-lite_INCLUDE_WebUI=y`（等价于直接选中 `CONFIG_PACKAGE_smartdns-ui=y`）。
未安装面板时，LuCI 页面不会显示 Web 面板相关设置。
若曾开启 Web 面板后又卸载 `smartdns-ui`，init 脚本会检测到插件缺失并跳过面板配置，不影响 DNS 服务启动。

## 默认配置

默认值只存在于两处：LuCI 控制器里的 `DEFAULTS` 与 init 脚本的 `config_get` 兜底值，两者逐项一致；出厂 `/etc/config/smartdns-lite` **只保留 `enabled` 与上游服务器**，其余选项一律不预写，用户改过的值才会落到 UCI 里：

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
- 上传控件由控制器自行落盘：`ad_block_file` 等路径输入框既可直接填写服务器上的绝对路径，也可以选择本地文件上传（保存到 `domain-set`/`ip-set` 目录后自动回填路径）；清空输入框即取消该文件引用。
- 页面实现为 ucode 控制器 + 服务端模板，源码在 `luci-app-smartdns-lite/ucode/`，由 `luci.mk` 安装为 `/usr/share/ucode/luci/controller/smartdns_lite.uc` 与 `/usr/share/ucode/luci/template/smartdns-lite/*.ut`；读写的是 `/etc/config/smartdns-lite` 中**按节类型定位的第一个节**（出厂配置里是匿名节 `config smartdns-lite`，没有名字），与 init 脚本的 `config_foreach smartdns-lite` 完全对应。
- 自定义设置页在 `custom.conf` 编辑框下方提供日志与审计选项：`log_level`、`log_output_mode`、`log_size`、`log_num`、`log_file`，以及 `enable_audit_log`、`audit_log_output_mode`、`audit_log_size`、`audit_log_num`、`audit_log_file`。默认 `log_level=off`、`log_output_mode=syslog`、审计关闭，文件模式为 `64K` × `1`；即默认不记录日志，需要排查问题时再调高级别。

### 域名规则与 TPROXY（仅 firewall4）

域名规则页只提供 **NFTset** 名称与「使用内置 IP 规则」两种方式，不再提供 ipset：

- **NFTset Name**：填写 `#4:family#table#set` / `#6:family#table#set`，由 smartdns 把命中域名的 IP 直接写入现有的 nft 集合，需自行在 fw4 中建好集合与规则。
- **使用内置 IP 规则**：勾选后只需填写 **TPROXY 服务端口**，init 会自行创建 nft 表 `smartdns_lite`（IPv4/IPv6 各一个集合、一条 prerouting 链），并写入 `ip rule add fwmark 1104 lookup 981` 与 `table 981` 的本地路由；域名命中后解析结果进集合，流量按 `mark 1104` 重定向到本机 TPROXY 端口。停止服务或取消勾选时会自动清理这些表和路由。该功能需要内核模块 `nft_tproxy`，已通过 `kmod-nft-tproxy` 随本包自动安装。

## 兼容性

- **平台**：仅面向 OpenWrt 24.10 及以上；使用 firewall4（nftables），不再提供 iptables / ip6tables / ipset 分支，`smartdns-lite` 直接依赖 `firewall4`。
- **LuCI 接口**：页面是 24.10 的 **ucode 服务端渲染视图**（`menu.d` 里注册 `type: "function"` 的动作），依赖 ucode 的 `fs` / `uci` / `ubus` 模块与 `luci.core`（翻译）、`luci.http`（`formvalue` / `setfilehandler` / `redirect`）；保存与重启走 POST 并校验 CSRF token，状态栏由页面内的 XHR 轮询 `/status` 片段。不再使用 `form.*`、`poll`、`cgi-io`、`fs.exec`，也不再兼容 21.02–23.05 的旧 LuCI 与客户端 JS 表单框架。
- **浏览器**：现代浏览器（Chrome / Edge 111+、Firefox 113+、Safari 16.4+）。页面主体由服务端生成，前端只用到 `querySelectorAll`、`addEventListener`、`XMLHttpRequest` 级 API，不做旧内核兼容，不支持 IE。
- **Shell**：init 脚本为 POSIX sh（busybox ash），无 bash 语法；TPROXY 相关操作只依赖 `nft`、`ip`（由 firewall4 提供）。

## 安装与启用

从源码编译固件时，`rootfs.mk` 会自动执行 `rc.common <init> enable`，无需额外操作。
通过 `opkg` 安装 `.ipk` 时（24.10 仍为 opkg；更新版本若已切换 apk，请换成 `apk add`），需要手动启用：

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

- **OpenSSL 版本**：预构建二进制导入了带 `OPENSSL_3.2.0` / `OPENSSL_3.3.0` 版本标记的符号，需要 OpenSSL ≥ 3.5；而 OpenWrt 24.10 自带 3.0.x，符号不满足。因此默认选中 `smartdns-openssl3`（Libraries → SSL 下的可见包），把两个库放到 `/usr/lib/smartdns/`，由 init 在启动时按需加入 `LD_LIBRARY_PATH`；系统已有 ≥ 3.5 时改选「System OpenSSL」，改为依赖系统 `libopenssl`（实际包名带 ABI 后缀，24.10 为 `libopenssl3`）。
- **Rust 工具链**：`smartdns-ui` 由 Rust 编写，交叉编译成本高，直接使用预构建产物。

只能覆盖官方提供预构建的架构：`aarch64`、`arm`（armv7）、`x86_64`。

## 升级版本

修改 `smartdns/Makefile` 中的 `PKG_VERSION`，并按架构更新 `PKG_HASH`（对应 release 资产 `smartdns_with_ui.1.2026.v<版本>.<架构>.tar.gz`）。
三个软件包共用同一压缩包，版本与哈希只需维护一处。

GitHub Actions 的 `Update smartdns` 工作流会自动完成这一步：抓取上游最新稳定版、下载三个架构的资产、校验内容并回写 `smartdns/Makefile`。它**只改 `smartdns/Makefile`**——版本号变化时把 `PKG_RELEASE` 重置为 1，仅 `PKG_HASH` 变化时递增 1，两者都没变则跳过提交。`luci-app-smartdns-lite` 的版本号不由工作流维护，需要时手工修改。

## 构建

```sh
# 在 OpenWrt 24.10 及以上的源码树中
ln -s /path/to/smartdns-openwrt/smartdns package/smartdns
ln -s /path/to/smartdns-openwrt/luci-app-smartdns-lite package/luci-app-smartdns-lite

make menuconfig   # Network -> IP Addresses and Names -> smartdns-lite / smartdns-ui；LuCI -> Applications -> luci-app-smartdns-lite
make package/smartdns/compile V=s
make package/luci-app-smartdns-lite/compile V=s
```

`Include WebUI` 默认关闭：只装服务端时无需额外操作；需要 Web 面板时，请在选择 `luci-app-smartdns-lite` 后勾选该子选项，或直接选中 `smartdns-ui`（两者等价），否则 `smartdns-ui` 不会被编译进固件。
