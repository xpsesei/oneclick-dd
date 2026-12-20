# 一键 DD 菜单脚本

在 Linux VPS 上选编号，一键 DD Windows。镜像从原站下载，本仓库不存镜像文件。

## 用法
```bash
wget --no-check-certificate -O dd-menu.sh <本仓库 raw 地址> && bash dd-menu.sh
```
只看清单：`bash dd-menu.sh --list`

## 说明
- 整盘写入，原系统数据全部清空，操作前确认已备份。
- 脚本自动装前提组件，并给 wget 加 IPv4 优先（修复部分云厂商 IPv6 卡下载）。
- 装完第一件事：修改 Administrator 默认密码，并关闭不用的端口。
- 镜像为第三方精简包，系统版本较旧者已停更，自行评估风险。
