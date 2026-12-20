# OneClick DD 一键 DD 重装

官方镜像一键 DD：Linux 云镜像校验后写入整盘；Windows 只用微软官方评估 ISO/VHD。
**不用第三方改版 Windows 包、没有默认密码、没有激活绕过。**

> ⚠️ DD 会**清空目标整块硬盘**。请先备份。建议在服务商救援模式 / Live 系统里运行。

## 支持

| ID | 系统 | 方式 |
|---|---|---|
| `debian13` / `debian12` | Debian 13 / 12 | 官方 cloud 镜像 DD |
| `ubuntu2404` / `ubuntu2204` | Ubuntu 24.04 / 22.04 LTS | 官方 cloud 镜像 DD |
| `rocky9` | Rocky Linux 9 | 官方 GenericCloud DD |
| `alma9` | AlmaLinux 9 | 官方 GenericCloud DD |
| `win2025` / `win2022` | Windows Server 2025 / 2022 评估版 | 微软官方 ISO 下载（180 天评估） |
| `win11ltsc` | Windows 11 Enterprise LTSC 2024 评估版 | 微软官方 ISO 下载 |

Windows 说明：官方 ISO 不能直接 raw DD 到硬盘可靠启动，所以脚本只负责从微软
官方链接下载 ISO，你在服务商后台挂载 ISO + VNC 安装，或写 U 盘安装。
如果你有微软官方 VHD/VHDX 直链，可用 `--custom-url ... --format vhdx` 真 DD。
自定义链接只允许厂商官方域名（脚本内白名单）。

## 用法

```bash
git clone https://github.com/xpsesei/oneclick-dd.git
cd oneclick-dd
bash dd.sh --list
# 先看计划（不下载、不写盘）
bash dd.sh --os debian13 --disk /dev/vda --dry-run
# 救援模式里正式 DD（会要求输入 ERASE /dev/vda 二次确认，并设置 root 密码/SSH 公钥）
sudo bash dd.sh --os debian13 --disk /dev/vda --ssh-key ~/.ssh/id_ed25519.pub
# Windows 官方 ISO 下载
bash dd.sh --os win2025
```

依赖：`curl qemu-img(qemu-utils) lsblk blockdev sha256sum/sha512sum`，root 权限，x86_64。

## 安全设计

1. 镜像只来自厂商官方域名，`--custom-url` 同样走白名单；
2. Linux 镜像用官方 SHA256/SHA512 校验文件验证，校验不过拒绝写盘；
3. 拒绝分区设备（`/dev/sda1`），只接受整盘；显示磁盘信息后须手输
   `ERASE /dev/xxx` + `YES` 两次确认；
4. 默认拒绝覆盖正在运行的系统盘（救援模式运行）；`--allow-running-disk`
   为实验模式且不注入凭据，可能无法登录；
5. 不设默认密码：交互设置 root 密码（≥10 位）或注入你的 SSH 公钥，
   写入新系统后才重启；
6. Windows 评估版遵守微软评估许可（Server 180 天），不含激活工具。

## 常见问题

- **DD 后连不上 SSH**：首次启动 cloud-init 扩容需几分钟；确认服务商安全组放行 22；
  部分云镜像网卡名/驱动不同，优先选 Debian `generic`（非 genericcloud）。
- **磁盘太小**：脚本会按镜像虚拟大小拦截，Windows VHD 需 ≥ 40G 左右。
- **想装中文 Windows**：去微软评估中心选简体中文 ISO，下载后挂载安装；
  或把官方中文 ISO 直链用 `--custom-url --format iso` 下载（仍是下载模式）。

## 一键 DD 菜单（Windows 精简包）

在 Linux VPS 上一条命令打开菜单，选编号 DD Windows（镜像从原站下载，本仓库不存镜像）：

```bash
wget --no-check-certificate -O dd-menu.sh https://raw.githubusercontent.com/xpsesei/oneclick-dd/main/dd-menu.sh && bash dd-menu.sh
```

只看清单：`bash dd-menu.sh --list`。整盘写入、原数据清空；装完第一件事修改 Administrator 默认密码。详见 README-dd-menu.md。
