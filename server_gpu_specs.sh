#!/usr/bin/env bash
# server_gpu_specs.sh — Detect server hardware and GPU specifications

set -euo pipefail

divider="=============================================="

echo "$divider"
echo "  SERVER & GPU SPECIFICATION REPORT"
echo "  $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "$divider"

# --- OS & Kernel ---
echo ""
echo ">> OS & Kernel"
echo "  Hostname : $(hostname 2>/dev/null || echo 'N/A')"
echo "  OS       : $(cat /etc/os-release 2>/dev/null | grep '^PRETTY_NAME=' | cut -d= -f2- | tr -d '"' || uname -s)"
echo "  Kernel   : $(uname -r)"
echo "  Arch     : $(uname -m)"

# --- CPU ---
echo ""
echo ">> CPU"
if [ -f /proc/cpuinfo ]; then
    model=$(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | xargs)
    sockets=$(grep 'physical id' /proc/cpuinfo | sort -u | wc -l)
    cores=$(grep -c '^processor' /proc/cpuinfo)
    echo "  Model   : ${model:-N/A}"
    echo "  Sockets : ${sockets:-N/A}"
    echo "  vCPUs   : ${cores:-N/A}"
else
    echo "  $(lscpu 2>/dev/null | head -20 || echo 'CPU info not available')"
fi

# --- Memory ---
echo ""
echo ">> Memory"
if command -v free &>/dev/null; then
    free -h | awk '/^Mem:/ {printf "  Total: %s  |  Used: %s  |  Free: %s  |  Available: %s\n", $2, $3, $4, $7}'
    free -h | awk '/^Swap:/ {printf "  Swap : %s  |  Used: %s  |  Free: %s\n", $2, $3, $4}'
else
    echo "  $(cat /proc/meminfo 2>/dev/null | head -5 || echo 'Memory info not available')"
fi

# --- Disk ---
echo ""
echo ">> Disk"
df -h / 2>/dev/null | awk 'NR==2 {printf "  Root (/) : %s total, %s used, %s avail (%s)\n", $2, $3, $4, $5}' || echo "  Disk info not available"

# --- GPU (NVIDIA) ---
echo ""
echo ">> GPU — NVIDIA"
if command -v nvidia-smi &>/dev/null; then
    echo ""
    nvidia-smi --query-gpu=index,name,driver_version,memory.total,memory.used,memory.free,temperature.gpu,power.draw,power.limit,utilization.gpu,compute_cap \
        --format=csv,noheader 2>/dev/null | while IFS=, read -r idx name driver mem_tot mem_used mem_free temp power plimit util cap; do
        echo "  GPU $idx"
        echo "    Name         : $name"
        echo "    Driver       : $driver"
        echo "    Memory       : $mem_used /$mem_tot (free: $mem_free)"
        echo "    Temperature  : ${temp} C"
        echo "    Power        : $power / $plimit"
        echo "    GPU Util     : $util"
        echo "    Compute Cap  : $cap"
        echo ""
    done

    echo "  CUDA Version : $(nvidia-smi 2>/dev/null | grep -oP 'CUDA Version: \K[\d.]+' || echo 'N/A')"
else
    echo "  nvidia-smi not found — no NVIDIA GPU detected or drivers not installed."
fi

# --- GPU (AMD) ---
echo ""
echo ">> GPU — AMD"
if command -v rocm-smi &>/dev/null; then
    rocm-smi --showproductname --showmeminfo vram --showtemp 2>/dev/null || echo "  rocm-smi found but query failed."
elif [ -d /sys/class/drm ]; then
    for card in /sys/class/drm/card*/device; do
        if [ -f "$card/vendor" ]; then
            vendor=$(cat "$card/vendor" 2>/dev/null)
            if [ "$vendor" = "0x1002" ]; then
                device=$(cat "$card/device" 2>/dev/null || echo "unknown")
                echo "  AMD GPU detected: device ID $device (install rocm-smi for details)"
            fi
        fi
    done | head -5
    if [ -z "$(ls /sys/class/drm/card*/device/vendor 2>/dev/null | head -1)" ]; then
        echo "  No AMD GPU detected."
    fi
else
    echo "  No AMD GPU detected."
fi

# --- GPU (Intel) ---
echo ""
echo ">> GPU — Intel"
if command -v xpu-smi &>/dev/null; then
    xpu-smi discovery 2>/dev/null || echo "  xpu-smi found but query failed."
else
    # Check lspci for Intel GPUs
    if command -v lspci &>/dev/null; then
        intel_gpu=$(lspci 2>/dev/null | grep -i 'vga\|3d\|display' | grep -i intel || true)
        if [ -n "$intel_gpu" ]; then
            echo "  $intel_gpu"
        else
            echo "  No Intel GPU detected."
        fi
    else
        echo "  lspci not available — cannot check for Intel GPU."
    fi
fi

# --- All PCI GPUs / Accelerators ---
echo ""
echo ">> All PCI Display / 3D / Accelerator Devices"
if command -v lspci &>/dev/null; then
    lspci 2>/dev/null | grep -iE 'vga|3d|display|accelerator' | sed 's/^/  /' || echo "  None found."
else
    echo "  lspci not available."
fi

echo ""
echo "$divider"
echo "  Report complete."
echo "$divider"
