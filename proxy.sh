#!/usr/bin/env bash

# 管理当前 WSL Bash 会话的代理环境变量。 / Manage proxy environment variables for the current WSL Bash session.

_proxy_usage() {
    local script_name="${BASH_SOURCE[0]##*/}"

    printf '%s\n' \
        "用法（仅支持 WSL） / Usage (WSL only):" \
        "  source ./${script_name}" \
        "      自动检测宿主机并使用 7897 端口 / Auto-detect the Windows host and use port 7897" \
        "  source ./${script_name} --server IP:PORT" \
        "  source ./${script_name} server IP:PORT" \
        "      使用指定代理 / Use the specified proxy" \
        "  source ./${script_name} --clear" \
        "  source ./${script_name} clear" \
        "      清除当前 shell 的代理变量 / Clear proxy variables in the current shell" \
        "  ./${script_name} --check [IP:PORT]" \
        "  ./${script_name} check [IP:PORT]" \
        "      检查当前或指定代理 / Check the current or specified proxy" \
        "  ./${script_name} --help" \
        "  ./${script_name} help" \
        "      显示帮助 / Show help" \
        "" \
        "可选环境变量 / Optional environment variables:" \
        "  PROXY_SERVER=IP:PORT       默认代理地址，优先于自动检测 / Default proxy; takes precedence over auto-detection" \
        "  PROXY_HOST=IP              覆盖自动检测的宿主机地址 / Override the auto-detected Windows host" \
        "  PROXY_PORT=PORT            覆盖默认端口 7897 / Override the default port 7897" \
        "  PROXY_CHECK_URL=URL         覆盖连通性检测地址 / Override the connectivity check URL" \
        "  PROXY_CHECK_TIMEOUT=SECONDS 覆盖检测超时（默认 10 秒） / Override the check timeout (default: 10 seconds)"
}

_proxy_detect_os() {
    local kernel_release=""

    if [[ -n "${WSL_DISTRO_NAME:-}" || -n "${WSL_INTEROP:-}" ]]; then
        printf 'wsl\n'
        return 0
    fi

    if [[ -r /proc/sys/kernel/osrelease ]]; then
        IFS= read -r kernel_release < /proc/sys/kernel/osrelease
        case "$kernel_release" in
            *[Mm][Ii][Cc][Rr][Oo][Ss][Oo][Ff][Tt]*|*[Ww][Ss][Ll]*)
                printf 'wsl\n'
                return 0
                ;;
        esac
    fi

    printf 'unsupported\n'
}

_proxy_os_label() {
    case "$1" in
        wsl)
            if [[ -n "${WSL_DISTRO_NAME:-}" ]]; then
                printf 'WSL (%s)' "$WSL_DISTRO_NAME"
            else
                printf 'WSL'
            fi
            ;;
        *) printf '非 WSL 系统 / Non-WSL system' ;;
    esac
}

_proxy_print_install_hint() {
    local capability="$1"
    local package_name="$capability"

    if [[ "$capability" == "ip" ]]; then
        package_name="iproute2"
    fi

    if command -v apt-get >/dev/null 2>&1; then
        printf '安装建议 / Install suggestion: sudo apt-get update && sudo apt-get install -y %s\n' "$package_name"
    elif command -v dnf >/dev/null 2>&1; then
        [[ "$capability" == "ip" ]] && package_name="iproute"
        printf '安装建议 / Install suggestion: sudo dnf install -y %s\n' "$package_name"
    elif command -v yum >/dev/null 2>&1; then
        [[ "$capability" == "ip" ]] && package_name="iproute"
        printf '安装建议 / Install suggestion: sudo yum install -y %s\n' "$package_name"
    elif command -v pacman >/dev/null 2>&1; then
        printf '安装建议 / Install suggestion: sudo pacman -S --needed %s\n' "$package_name"
    elif command -v apk >/dev/null 2>&1; then
        printf '安装建议 / Install suggestion: sudo apk add %s\n' "$package_name"
    else
        printf '请使用当前系统的包管理器安装 %s / Install %s with the current system package manager.\n' "$package_name" "$package_name"
    fi
}

_proxy_detect_wsl_host() {
    local networking_mode=""
    local route_output=""
    local resolver_key=""
    local resolver_value=""
    local resolver_rest=""
    local index=0
    local -a route_parts=()

    # mirrored 模式共享回环地址；NAT 模式优先使用默认网关。 / Mirrored mode shares loopback; NAT mode prefers the default gateway.
    if command -v wslinfo >/dev/null 2>&1; then
        networking_mode="$(wslinfo --networking-mode 2>/dev/null)"
        case "$networking_mode" in
            mirrored|Mirrored)
                printf '127.0.0.1\n'
                return 0
                ;;
        esac
    fi

    if command -v ip >/dev/null 2>&1; then
        route_output="$(ip -4 route show default 2>/dev/null)"
        read -r -a route_parts <<< "$route_output"
        for ((index = 0; index + 1 < ${#route_parts[@]}; index++)); do
            if [[ "${route_parts[$index]}" == "via" ]]; then
                printf '%s\n' "${route_parts[$((index + 1))]}"
                return 0
            fi
        done
    else
        printf '提示：缺少可选命令 ip（iproute2），改用 /etc/resolv.conf 检测宿主机 / Note: optional command ip (iproute2) is missing; using /etc/resolv.conf to detect the Windows host.\n' >&2
    fi

    if [[ -r /etc/resolv.conf ]]; then
        while IFS=$' \t' read -r resolver_key resolver_value resolver_rest; do
            if [[ "$resolver_key" == "nameserver" && -n "$resolver_value" ]]; then
                printf '%s\n' "$resolver_value"
                return 0
            fi
        done < /etc/resolv.conf
    fi

    printf '错误：无法检测 WSL 宿主机地址，可使用 --server IP:PORT 或设置 PROXY_HOST / Error: unable to detect the WSL Windows host; use --server IP:PORT or set PROXY_HOST.\n' >&2
    if ! command -v ip >/dev/null 2>&1; then
        _proxy_print_install_hint ip >&2
    fi
    return 1
}

_proxy_default_host() {
    local os="$1"

    if [[ -n "${PROXY_HOST:-}" ]]; then
        printf '%s\n' "$PROXY_HOST"
        return 0
    fi

    if [[ "$os" != "wsl" ]]; then
        printf '错误：此脚本仅支持 WSL / Error: this script supports WSL only.\n' >&2
        return 1
    fi

    _proxy_detect_wsl_host
}

_proxy_parse_server() {
    local input="$1"
    local host=""
    local port=""
    local remainder=""
    local numeric_port=0

    # 将主机名、IPv4 或带方括号的 IPv6 统一为代理 URL。 / Normalize hostnames, IPv4, or bracketed IPv6 into a proxy URL.
    if [[ "$input" == *://* ]]; then
        printf '错误：代理地址应为 IP:PORT，不要包含协议 / Error: use IP:PORT without a URL scheme: %s\n' "$input" >&2
        return 1
    fi

    if [[ "$input" == \[* ]]; then
        if [[ "$input" != *\]:* ]]; then
            printf '错误：IPv6 地址必须使用 [IP]:PORT 格式 / Error: IPv6 addresses must use [IP]:PORT: %s\n' "$input" >&2
            return 1
        fi
        host="${input#\[}"
        host="${host%%\]*}"
        remainder="${input#*\]}"
        if [[ "$remainder" != :* ]]; then
            printf '错误：无效的代理地址 / Error: invalid proxy address: %s\n' "$input" >&2
            return 1
        fi
        port="${remainder#:}"
    else
        host="${input%:*}"
        port="${input##*:}"
        if [[ "$host" == "$input" ]]; then
            printf '错误：代理地址缺少端口，应为 IP:PORT / Error: proxy address is missing a port; expected IP:PORT: %s\n' "$input" >&2
            return 1
        fi
        if [[ "$host" == *:* ]]; then
            printf '错误：IPv6 地址必须使用 [IP]:PORT 格式 / Error: IPv6 addresses must use [IP]:PORT: %s\n' "$input" >&2
            return 1
        fi
    fi

    case "$host" in
        ""|*[[:space:]]*|*'/'*|*'['*|*']'*)
            printf '错误：无效的代理主机 / Error: invalid proxy host: %s\n' "$host" >&2
            return 1
            ;;
    esac

    if [[ ! "$port" =~ ^[0-9]+$ || ${#port} -gt 5 ]]; then
        printf '错误：无效的代理端口 / Error: invalid proxy port: %s\n' "$port" >&2
        return 1
    fi

    numeric_port=$((10#$port))
    if ((numeric_port < 1 || numeric_port > 65535)); then
        printf '错误：代理端口必须在 1 到 65535 之间 / Error: proxy port must be between 1 and 65535: %s\n' "$port" >&2
        return 1
    fi

    _proxy_server_host="$host"
    _proxy_server_port="$numeric_port"
    if [[ "$host" == *:* ]]; then
        _proxy_server_value="[$host]:$numeric_port"
    else
        _proxy_server_value="$host:$numeric_port"
    fi
    _proxy_server_url="http://${_proxy_server_value}"
}

_proxy_resolve_default_server() {
    local os="$1"
    local server="${PROXY_SERVER:-}"
    local host=""
    local port="${PROXY_PORT:-7897}"

    if [[ -z "$server" ]]; then
        host="$(_proxy_default_host "$os")" || return 1
        if [[ "$host" == \[*\] ]]; then
            host="${host#\[}"
            host="${host%\]}"
        fi
        if [[ "$host" == *:* ]]; then
            server="[$host]:$port"
        else
            server="$host:$port"
        fi
    fi

    _proxy_parse_server "$server"
}

_proxy_from_environment() {
    if [[ -n "${https_proxy:-}" ]]; then
        printf '%s\n' "$https_proxy"
    elif [[ -n "${HTTPS_PROXY:-}" ]]; then
        printf '%s\n' "$HTTPS_PROXY"
    elif [[ -n "${http_proxy:-}" ]]; then
        printf '%s\n' "$http_proxy"
    elif [[ -n "${HTTP_PROXY:-}" ]]; then
        printf '%s\n' "$HTTP_PROXY"
    elif [[ -n "${all_proxy:-}" ]]; then
        printf '%s\n' "$all_proxy"
    elif [[ -n "${ALL_PROXY:-}" ]]; then
        printf '%s\n' "$ALL_PROXY"
    fi
}

_proxy_redact_url() {
    local url="$1"
    local scheme=""
    local remainder=""

    case "$url" in
        *://*@*)
            scheme="${url%%://*}"
            remainder="${url#*://}"
            remainder="${remainder#*@}"
            printf '%s://***@%s' "$scheme" "$remainder"
            ;;
        *) printf '%s' "$url" ;;
    esac
}

_proxy_append_no_proxy() {
    local current="$1"
    local item="$2"

    case ",$current," in
        *",$item,"*) printf '%s' "$current" ;;
        ,,) printf '%s' "$item" ;;
        *) printf '%s,%s' "$current" "$item" ;;
    esac
}

_proxy_apply() {
    local proxy_url="$1"
    local bypass="${no_proxy:-${NO_PROXY:-}}"

    bypass="$(_proxy_append_no_proxy "$bypass" 'localhost')"
    bypass="$(_proxy_append_no_proxy "$bypass" '127.0.0.1')"
    bypass="$(_proxy_append_no_proxy "$bypass" '::1')"

    # 同时设置大小写变量以兼容常见 CLI。 / Set both lowercase and uppercase variables for common CLI compatibility.
    if ! export \
        http_proxy="$proxy_url" \
        https_proxy="$proxy_url" \
        HTTP_PROXY="$proxy_url" \
        HTTPS_PROXY="$proxy_url" \
        all_proxy="$proxy_url" \
        ALL_PROXY="$proxy_url" \
        no_proxy="$bypass" \
        NO_PROXY="$bypass"; then
        printf '错误：无法写入代理环境变量 / Error: unable to export proxy environment variables.\n' >&2
        return 1
    fi
}

_proxy_clear() {
    if ! unset \
        http_proxy https_proxy HTTP_PROXY HTTPS_PROXY \
        all_proxy ALL_PROXY ftp_proxy FTP_PROXY no_proxy NO_PROXY; then
        printf '错误：部分代理变量无法清除，可能已被设置为只读 / Error: some proxy variables could not be cleared because they may be read-only.\n' >&2
        return 1
    fi
}

_proxy_report_check_dependency() {
    if command -v curl >/dev/null 2>&1; then
        printf '依赖检查：curl 可用 / Dependency check: curl is available.\n'
    elif command -v wget >/dev/null 2>&1; then
        printf '依赖检查：curl 缺失，将使用 wget 执行 check / Dependency check: curl is missing; check will use wget.\n'
    else
        printf '警告：缺少 curl 或 wget，代理已配置，但 check 命令不可用 / Warning: curl and wget are missing; the proxy is configured, but check is unavailable.\n' >&2
        _proxy_print_install_hint curl >&2
    fi
}

_proxy_check() {
    local proxy_url="$1"
    local os_label="$2"
    local check_url="${PROXY_CHECK_URL:-https://www.gstatic.com/generate_204}"
    local timeout="${PROXY_CHECK_TIMEOUT:-10}"
    local displayed_proxy=""
    local http_code=""
    local check_status=0
    local use_proxy=0

    if [[ ! "$timeout" =~ ^[0-9]+$ || ${#timeout} -gt 4 ]] || ((10#$timeout < 1)); then
        printf '错误：PROXY_CHECK_TIMEOUT 必须是正整数 / Error: PROXY_CHECK_TIMEOUT must be a positive integer.\n' >&2
        return 1
    fi

    case "$check_url" in
        http://*|https://*) ;;
        *)
            printf '错误：PROXY_CHECK_URL 必须使用 http:// 或 https:// / Error: PROXY_CHECK_URL must use http:// or https://.\n' >&2
            return 1
            ;;
    esac

    printf '系统 / System: %s\n' "$os_label"
    if [[ -n "$proxy_url" ]]; then
        use_proxy=1
        displayed_proxy="$(_proxy_redact_url "$proxy_url")"
        printf '检测模式 / Mode: proxy\n'
        printf '检测代理 / Proxy: %s\n' "$displayed_proxy"
    else
        printf '检测模式 / Mode: direct\n'
        printf '提示：当前环境未设置代理，正在进行直连网络检测 / Note: no proxy is configured; testing direct internet connectivity.\n'
    fi
    printf '检测地址 / Check URL: %s\n' "$check_url"

    if command -v curl >/dev/null 2>&1; then
        printf '检测工具 / Tool: curl\n'
        if ((use_proxy == 1)); then
            http_code="$(curl \
                --proxy "$proxy_url" \
                --noproxy '' \
                --connect-timeout 3 \
                --max-time "$timeout" \
                --location \
                --silent \
                --show-error \
                --fail \
                --output /dev/null \
                --write-out '%{http_code}' \
                "$check_url")"
        else
            http_code="$(curl \
                --connect-timeout 3 \
                --max-time "$timeout" \
                --location \
                --silent \
                --show-error \
                --fail \
                --output /dev/null \
                --write-out '%{http_code}' \
                "$check_url")"
        fi
        check_status=$?
        if ((check_status == 0)); then
            if ((use_proxy == 1)); then
                printf '结果：代理可用 / Result: proxy is available (HTTP %s).\n' "$http_code"
            else
                printf '结果：直连网络可用（未设置代理） / Result: direct internet is reachable (no proxy configured, HTTP %s).\n' "$http_code"
            fi
            return 0
        fi
    elif command -v wget >/dev/null 2>&1; then
        printf '检测工具 / Tool: wget\n'
        if ((use_proxy == 1)); then
            if http_proxy="$proxy_url" \
                https_proxy="$proxy_url" \
                HTTP_PROXY="$proxy_url" \
                HTTPS_PROXY="$proxy_url" \
                no_proxy='' \
                NO_PROXY='' \
                wget --spider --timeout="$timeout" --tries=1 "$check_url" >/dev/null 2>&1; then
                printf '结果：代理可用 / Result: proxy is available.\n'
                return 0
            fi
        else
            if wget --spider --timeout="$timeout" --tries=1 "$check_url" >/dev/null 2>&1; then
                printf '结果：直连网络可用（未设置代理） / Result: direct internet is reachable (no proxy configured).\n'
                return 0
            fi
        fi
    else
        printf '错误：check 需要 curl 或 wget，当前均未安装 / Error: check requires curl or wget, but neither is installed.\n' >&2
        _proxy_print_install_hint curl >&2
        return 1
    fi

    if ((use_proxy == 1)); then
        printf '结果：代理不可用，请确认代理程序已启动并允许 WSL 连接 / Result: proxy is unavailable; ensure it is running and allows WSL connections.\n' >&2
    else
        printf '结果：直连网络不可用（且未设置代理） / Result: direct internet is unreachable (and no proxy configured).\n' >&2
    fi
    return 1
}

_proxy_main() {
    local action="set"
    local server_argument=""
    local os=""
    local os_label=""
    local proxy_url=""
    local is_sourced=0
    local _proxy_server_host=""
    local _proxy_server_port=""
    local _proxy_server_value=""
    local _proxy_server_url=""

    if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then
        is_sourced=1
    fi

    case "${1:-}" in
        "")
            action="set"
            ;;
        set)
            action="set"
            if (($# > 2)); then
                printf '错误：set 最多接受一个 IP:PORT 参数 / Error: set accepts at most one IP:PORT argument.\n' >&2
                _proxy_usage >&2
                return 2
            fi
            server_argument="${2:-}"
            ;;
        --server|server)
            action="set"
            if (($# != 2)); then
                printf '错误：%s 需要一个 IP:PORT 参数 / Error: %s requires one IP:PORT argument.\n' "$1" "$1" >&2
                _proxy_usage >&2
                return 2
            fi
            server_argument="$2"
            ;;
        --server=*)
            action="set"
            if (($# != 1)); then
                printf '错误：--server=IP:PORT 后不能再附加参数 / Error: no additional arguments are allowed after --server=IP:PORT.\n' >&2
                return 2
            fi
            server_argument="${1#--server=}"
            ;;
        --clear|clear)
            action="clear"
            if (($# != 1)); then
                printf '错误：%s 不接受额外参数 / Error: %s does not accept additional arguments.\n' "$1" "$1" >&2
                return 2
            fi
            ;;
        --check|check)
            action="check"
            if (($# > 2)); then
                printf '错误：%s 最多接受一个 IP:PORT 参数 / Error: %s accepts at most one IP:PORT argument.\n' "$1" "$1" >&2
                return 2
            fi
            server_argument="${2:-}"
            ;;
        --check=*)
            action="check"
            if (($# != 1)); then
                printf '错误：--check=IP:PORT 后不能再附加参数 / Error: no additional arguments are allowed after --check=IP:PORT.\n' >&2
                return 2
            fi
            server_argument="${1#--check=}"
            ;;
        --help|-h|help)
            _proxy_usage
            return 0
            ;;
        *)
            printf '错误：未知命令 / Error: unknown command: %s\n' "$1" >&2
            _proxy_usage >&2
            return 2
            ;;
    esac

    os="$(_proxy_detect_os)"
    os_label="$(_proxy_os_label "$os")"

    if [[ "$os" != "wsl" ]]; then
        printf '错误：此脚本仅支持 WSL，当前环境不是 WSL / Error: this script supports WSL only; the current environment is not WSL.\n' >&2
        return 1
    fi

    case "$action" in
        set)
            # 子进程不能修改父 shell，因此设置和清除必须通过 source。 / A child process cannot modify its parent shell, so setting and clearing must be sourced.
            if ((is_sourced == 0)); then
                printf '错误：直接执行无法修改当前 shell / Error: direct execution cannot modify the current shell.\n' >&2
                printf '请使用 / Use: source ./%s' "${BASH_SOURCE[0]##*/}" >&2
                if [[ -n "$server_argument" ]]; then
                    printf ' --server %s' "$server_argument" >&2
                fi
                printf '\n' >&2
                return 2
            fi

            if [[ -n "$server_argument" ]]; then
                _proxy_parse_server "$server_argument" || return 1
            else
                _proxy_resolve_default_server "$os" || return 1
            fi
            _proxy_apply "$_proxy_server_url" || return 1

            printf '系统 / System: %s\n' "$os_label"
            printf '代理已设置 / Proxy configured: %s\n' "$_proxy_server_url"
            printf '作用域：当前 shell / Scope: current shell\n'
            _proxy_report_check_dependency
            ;;
        clear)
            if ((is_sourced == 0)); then
                printf '错误：直接执行无法清除当前 shell / Error: direct execution cannot clear the current shell.\n' >&2
                printf '请使用 / Use: source ./%s --clear\n' "${BASH_SOURCE[0]##*/}" >&2
                return 2
            fi
            _proxy_clear || return 1
            printf '系统 / System: %s\n' "$os_label"
            printf '当前 shell 的代理变量已清除 / Proxy variables cleared from the current shell.\n'
            ;;
        check)
            if [[ -n "$server_argument" ]]; then
                _proxy_parse_server "$server_argument" || return 1
                proxy_url="$_proxy_server_url"
            else
                proxy_url="$(_proxy_from_environment)"
            fi
            _proxy_check "$proxy_url" "$os_label"
            ;;
    esac
}

_proxy_main "$@"
_proxy_result=$?

# source 完成后移除内部函数，避免污染当前 shell。 / Remove internal functions after sourcing to avoid polluting the current shell.
unset -f \
    _proxy_usage \
    _proxy_detect_os \
    _proxy_os_label \
    _proxy_print_install_hint \
    _proxy_detect_wsl_host \
    _proxy_default_host \
    _proxy_parse_server \
    _proxy_resolve_default_server \
    _proxy_from_environment \
    _proxy_redact_url \
    _proxy_append_no_proxy \
    _proxy_apply \
    _proxy_clear \
    _proxy_report_check_dependency \
    _proxy_check \
    _proxy_main

if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then
    case "$_proxy_result" in
        0) unset _proxy_result; return 0 ;;
        2) unset _proxy_result; return 2 ;;
        *) unset _proxy_result; return 1 ;;
    esac
fi

exit "$_proxy_result"
