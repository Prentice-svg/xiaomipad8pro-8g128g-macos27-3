# 01 - Windows 11 + WSL2 环境准备与串口桥接

在 Windows 11 下使用 WSL2（Ubuntu 24.04）编译并向小米平板 8 Pro（`piano`）刷入双系统时，核心需要打通三条链路：
1. **Docker + KVM 硬件加速**：用于编译 XNU 内核、驱动集合与组装 `20+ GiB` 的 APFS 系统盘；
2. **WSL2 调用 Windows `fastboot.exe`**：`fastboot` 大传输走 Windows 原生 USB 驱动最稳；
3. **WSL2 经管道访问 Windows `COM` 串口**：RAM Linux 安装器（`1d6b:0104`）在 Windows 下虚拟成 `COM` 口，通过 `scripts/win-stdio-com-bridge.py` + `scripts/wsl-install-wrapper.py` 经标准输入输出管道通信。

---

## 1. Windows 基础工具安装

在 Windows 管理员 PowerShell 中安装必备工具与 Python 依赖：

- **Android Platform Tools**（含 `adb.exe`、`fastboot.exe`，实测 `fastboot 37.0.1`）并加入系统 `PATH`。
- **Python 3.12+（Windows 原生）**，并安装串口库：
  ```powershell
  pip install pyserial
  ```
- **Xiaomi / Qualcomm USB 驱动**：确保平板进入 Fastboot 后设备管理器无感叹号，且 RAM Linux 启动后能识别 `USB 串行设备 (COMx)`（`VID:PID = 1D6B:0104`）。

---

## 2. 将 WSL2 虚拟磁盘迁移至大容量分区（推荐 D 盘）

构建容器镜像、Apple 输入（KDK/SDK）、小米 ROM 及 `20+ GiB` `disk.sparse` 合计需要 **100 GB 以上** 空间。若 C 盘空间紧张，建议先将 `Ubuntu-24.04` 迁移至 D 盘：

```powershell
wsl --shutdown
mkdir D:\WSL\Ubuntu-24.04
wsl --export Ubuntu-24.04 D:\WSL\ubuntu-24.04.tar
wsl --unregister Ubuntu-24.04
wsl --import Ubuntu-24.04 D:\WSL\Ubuntu-24.04 D:\WSL\ubuntu-24.04.tar --version 2
Remove-Item D:\WSL\ubuntu-24.04.tar
```

确认 `/dev/kvm` 与 Docker 在 WSL2 中可用：

```bash
ls -l /dev/kvm
docker info | grep -E "Server Version|Operating System"
```

---

## 3. 创建 `fastboot-win` 包装器

在 WSL2 的 `/root/piano-macos/fastboot-win` 创建可执行包装脚本，使上游 Python 安装器可以直接调用 Windows 侧 `fastboot.exe`：

```bash
mkdir -p /root/piano-macos
cat << 'EOF' > /root/piano-macos/fastboot-win
#!/usr/bin/env bash
set -euo pipefail
args=()
for arg in "$@"; do
    if [[ -e "$arg" ]]; then
        args+=("$(wslpath -w "$arg")")
    else
        args+=("$arg")
    fi
done
exec /mnt/c/platform-tools/fastboot.exe "${args[@]}"
EOF
chmod +x /root/piano-macos/fastboot-win
```

> 请将 `/mnt/c/platform-tools/fastboot.exe` 替换为你本机 `fastboot.exe` 的实际路径（可通过 `which fastboot.exe` 在 WSL 中查看）。

---

## 4. 为什么推荐 Stdio 串口桥而非 TCP 桥

Windows `usbser.sys` 在长时间高吞吐传输（例如写入 `20.87 GiB` `disk.sparse` 或回读 `boot_a`）时，容易在 TCP 转发模式下出现半包阻塞或连接重置。本仓库提供的：
- `scripts/win-stdio-com-bridge.py`：直接将 `COM` 口与 `stdin/stdout` 二进制流绑定，设置 `4 MiB` RX / `256 KiB` TX 缓冲区；
- `scripts/wsl-install-wrapper.py`：自动定位 Windows 侧 `python.exe` 与 `win-stdio-com-bridge.py`（无需手动启动后台服务），并对 `download()` 做 `256 KiB` 分块 `gzip` CRC 校验与 6 次自动重试，对 `read_macos()` 做 32 块分批校验与重试。

如需自定义 Windows Python 路径，可在 WSL 中设置环境变量：
```bash
export WIN_PYTHON="/mnt/c/Users/<YourName>/AppData/Local/Programs/Python/Python312/python.exe"
```
