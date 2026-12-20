#!/bin/bash
# One-click DD menu (images are downloaded from their original host, not redistributed here)
set -u
BASE="https://d.02es.com"
declare -a NAMES URLS
add(){ NAMES+=("$1"); URLS+=("$2"); }
add "Windows Server 2008 R2 64位 精简版" "$BASE/Windows/Win_Server2008R2_sp1_64_Administrator_nat.ee.gz"
add "Windows Server 2012 R2 64位 精简版" "$BASE/Windows/Win_Server2012R2_64_Administrator_nat.ee.gz"
add "Windows Server 2016 64位 精简版" "$BASE/Windows/Win_Server2016_64_Administrator_nat.ee.gz"
add "Windows Server 2019 64位 精简版" "$BASE/Windows/Win_Server2019_64_Administrator_WinSrv2019dc-Chinese.gz"
add "Windows Server 2022 64位 精简版" "$BASE/Windows/Win_Server2022_64_Administrator_nat.ee.gz"
add "Windows Server 2022 DataCenter版" "$BASE/Windows/Disk_Windows_Server_2022_DataCenter_CN_v2.12.vhd.gz"
add "Windows 7 32位 精简版" "$BASE/Windows/Win7_86_Administrator_nat.ee.gz"
add "Windows 7 SP1 64位 企业精简版" "$BASE/Windows/Win7_sp1_64_Administrator_nat.ee.gz"
add "Windows 8.1 64位 专业精简版" "$BASE/Windows/Win8.1_64_Administrator_nat.ee.gz"
add "Windows 10 2016 LTSB 64位 企业深度精简版" "$BASE/Windows/Win10_2016LTSB_64_Administrator_nat.ee.gz"
add "Windows 10 2019 LTSC 64位 企业适量精简版" "$BASE/Windows/Win10_2019LTSC_64_Administrator_Vicer.gz"

if [[ "${1:-}" == "--list" ]]; then
  for i in "${!NAMES[@]}"; do printf "%2d) %s\n" $((i+1)) "${NAMES[$i]}"; done
  exit 0
fi
[[ $EUID -ne 0 ]] && { echo "请用 root 运行: sudo bash $0"; exit 1; }
echo "=== 一键 DD 菜单（整盘写入，原系统数据全部清空）==="
for i in "${!NAMES[@]}"; do printf "%2d) %s\n" $((i+1)) "${NAMES[$i]}"; done
read -rp "输入编号: " n
[[ "$n" =~ ^[0-9]+$ ]] && (( n>=1 && n<=${#NAMES[@]} )) || { echo "编号无效"; exit 1; }
echo "已选: ${NAMES[$((n-1))]}"
read -rp "确认整盘 DD？输入 YES 继续: " ok
[[ "$ok" == "YES" ]] || { echo "已取消"; exit 0; }
# prerequisites
if command -v apt-get >/dev/null; then apt-get update -y && apt-get install -y xz-utils openssl gawk file wget curl screen || true
elif command -v yum >/dev/null; then yum install -y xz openssl gawk file glibc-common wget curl screen || true; fi
# fix wget hanging on IPv6 (observed on Huawei Cloud)
grep -q "prefer-family" /etc/wgetrc 2>/dev/null || echo "prefer-family = IPv4" >> /etc/wgetrc
cd /root || cd /
if ! wget --no-check-certificate -qO InstallNET.sh "$BASE/InstallNET.sh"; then
  curl -kL -o InstallNET.sh "$BASE/InstallNET.sh" || { echo "脚本下载失败"; exit 1; }
fi
echo "开始 DD，机器将自动重启。装完第一件事: 修改 Administrator 默认密码！"
bash InstallNET.sh -dd "${URLS[$((n-1))]}"
