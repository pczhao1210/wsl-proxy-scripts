# WSL Proxy Script

为当前 WSL Bash 会话自动配置 Windows 宿主机代理。仅支持 WSL。

Automatically configure the Windows host proxy for the current WSL Bash session. WSL only.

## 功能 / Features

- 自动识别 WSL mirrored 或 NAT 网络模式 / Detect WSL mirrored or NAT networking
- 默认使用 Windows 宿主机的 `7897` 端口 / Use port `7897` on the Windows host by default
- 支持自定义 `IP:PORT`、主机名及 `[IPv6]:PORT` / Support custom `IP:PORT`, hostnames, and `[IPv6]:PORT`
- 同时设置大小写代理环境变量，并保留已有 `no_proxy` / Set lowercase and uppercase proxy variables while preserving `no_proxy`
- 支持设置、清除及连通性检查 / Support setup, cleanup, and connectivity checks
- 检查 `ip`、`curl` 或 `wget` 依赖并提供安装建议 / Check `ip`, `curl`, or `wget` dependencies and provide install suggestions

## 要求 / Requirements

- WSL 1 或 WSL 2 / WSL 1 or WSL 2
- Bash
- `ip`（推荐，用于 NAT 宿主机检测） / `ip` (recommended for NAT host detection)
- `curl` 或 `wget`（用于 `check`） / `curl` or `wget` (for `check`)

Ubuntu/Debian 安装依赖 / Install dependencies on Ubuntu/Debian:

```bash
sudo apt-get update && sudo apt-get install -y iproute2 curl
```

## 一键执行 / One-line Setup

命令会从 GitHub 下载并 `source` 脚本，使代理变量保留在当前 shell。

The command downloads and sources the script from GitHub so proxy variables remain in the current shell.

使用 curl / With curl:

```bash
source <(curl -fsSL https://raw.githubusercontent.com/pczhao1210/wsl-proxy-scripts/main/proxy.sh)
```

使用 wget / With wget:

```bash
source <(wget -qO- https://raw.githubusercontent.com/pczhao1210/wsl-proxy-scripts/main/proxy.sh)
```

指定代理 / Specify a proxy:

```bash
source <(curl -fsSL https://raw.githubusercontent.com/pczhao1210/wsl-proxy-scripts/main/proxy.sh) --server 172.20.0.1:7897
source <(wget -qO- https://raw.githubusercontent.com/pczhao1210/wsl-proxy-scripts/main/proxy.sh) --server 172.20.0.1:7897
```

> 执行远程脚本前请先检查其内容。 / Review a remote script before executing it.

```bash
curl -fsSL https://raw.githubusercontent.com/pczhao1210/wsl-proxy-scripts/main/proxy.sh | less
wget -qO- https://raw.githubusercontent.com/pczhao1210/wsl-proxy-scripts/main/proxy.sh | less
```

## 本地使用 / Local Usage

下载脚本并添加执行权限 / Download the script and make it executable:

```bash
curl -fsSLo proxy.sh https://raw.githubusercontent.com/pczhao1210/wsl-proxy-scripts/main/proxy.sh && chmod +x proxy.sh
```

或使用 wget / Or use wget:

```bash
wget -qO proxy.sh https://raw.githubusercontent.com/pczhao1210/wsl-proxy-scripts/main/proxy.sh && chmod +x proxy.sh
```

### 配置代理 / Configure Proxy

自动检测 Windows 宿主机并使用默认端口 `7897`：

Auto-detect the Windows host and use the default port `7897`:

```bash
source ./proxy.sh
```

指定代理地址 / Specify a proxy address:

```bash
source ./proxy.sh --server 172.20.0.1:7897
source ./proxy.sh server 172.20.0.1:7897
```

也支持主机名和 IPv6 / Hostnames and IPv6 are also supported:

```bash
source ./proxy.sh --server host.docker.internal:7897
source ./proxy.sh --server '[fd00::1]:7897'
```

> 配置命令必须使用 `source`。直接执行脚本无法修改父 shell 的环境变量。
>
> Configuration commands must use `source`. Direct execution cannot modify the parent shell environment.

### 清除代理 / Clear Proxy

```bash
source ./proxy.sh --clear
source ./proxy.sh clear
```

### 检查代理 / Check Proxy

检查当前环境中的代理；若未配置，则检查自动检测的默认地址：

Check the proxy in the current environment; if none is configured, check the auto-detected default address:

```bash
./proxy.sh --check
./proxy.sh check
```

检查指定代理 / Check a specified proxy:

```bash
./proxy.sh check 172.20.0.1:7897
./proxy.sh --check=172.20.0.1:7897
```

### 帮助 / Help

```bash
./proxy.sh --help
./proxy.sh help
```

## 环境变量 / Environment Variables

| 变量 / Variable | 说明 / Description | 默认值 / Default |
| --- | --- | --- |
| `PROXY_SERVER` | 完整代理地址，优先于自动检测 / Full proxy address; takes precedence over auto-detection | 自动检测 / Auto-detected |
| `PROXY_HOST` | 覆盖 Windows 宿主机地址 / Override the Windows host address | 自动检测 / Auto-detected |
| `PROXY_PORT` | 代理端口 / Proxy port | `7897` |
| `PROXY_CHECK_URL` | 连通性检测地址 / Connectivity check URL | `https://www.gstatic.com/generate_204` |
| `PROXY_CHECK_TIMEOUT` | 检测超时秒数 / Check timeout in seconds | `10` |

示例 / Examples:

```bash
PROXY_PORT=7890 source ./proxy.sh
PROXY_HOST=172.20.0.1 source ./proxy.sh
PROXY_SERVER=172.20.0.1:7890 source ./proxy.sh
PROXY_CHECK_TIMEOUT=5 ./proxy.sh check
```

优先级 / Precedence:

```text
--server > PROXY_SERVER > PROXY_HOST + PROXY_PORT > 自动检测 + 7897
--server > PROXY_SERVER > PROXY_HOST + PROXY_PORT > auto-detection + 7897
```

## 设置的变量 / Exported Variables

脚本会设置以下变量 / The script exports these variables:

```text
http_proxy  https_proxy  all_proxy
HTTP_PROXY  HTTPS_PROXY  ALL_PROXY
no_proxy    NO_PROXY
```

`no_proxy` 和 `NO_PROXY` 会保留已有值，并加入 `localhost`、`127.0.0.1` 和 `::1`。

Existing `no_proxy` and `NO_PROXY` values are preserved, and `localhost`, `127.0.0.1`, and `::1` are added.

## 故障排查 / Troubleshooting

如果 `check` 失败 / If `check` fails:

1. 确认 Windows 代理程序正在运行。 / Ensure the Windows proxy application is running.
2. 确认代理程序允许 LAN 或 WSL 连接。 / Ensure the proxy application allows LAN or WSL connections.
3. 确认端口与代理程序监听端口一致。 / Ensure the port matches the proxy application's listening port.
4. 在 mirrored 模式下通常使用 `127.0.0.1`；NAT 模式通常使用默认网关。 / Mirrored mode usually uses `127.0.0.1`; NAT mode usually uses the default gateway.
5. 使用明确地址重试：`./proxy.sh check IP:PORT`。 / Retry with an explicit address: `./proxy.sh check IP:PORT`.