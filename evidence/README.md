# 实验证据（截图）清单

把做实验时的截图按下面命名放到本目录。所有截图请先检查并脱敏：
**遮住密码、DSRM 密码、真实邮箱、手机号、真实公司/客户信息**。

| 文件名（建议） | 内容 | 状态 |
|---|---|---|
| `01-dc-域控安装完成.png` | DC01 上 `Get-ADDomain` / 服务器管理器显示 AD DS 已安装 | [ ] |
| `02-AD-OU结构.png` | ADUC 中的 Company / IT / Finance / Sales / Disabled Users / Groups | [ ] |
| `03-AD-用户创建.png` | `04-Onboard-User.ps1` 执行结果（不含密码） | [ ] |
| `04-AD-离职回收.png` | 离职用户已禁用、位于 Disabled Users、组已移除 | [ ] |
| `05-AD-审计日志.png` | `C:\ADLogs\onboarding.csv` / `offboarding.csv` 脱敏记录 | [ ] |
| `06-客户端加域.png` | CL01/CL02 的 `whoami`、`systeminfo` 域信息 | [ ] |
| `07-DHCP租约.png` | `Get-DhcpServerv4Lease` 或客户端 `ipconfig /all` | [ ] |
| `08-Ubuntu-Docker-ps.png` | APP01 上 `docker ps` 显示门户与 Zabbix 容器 | [ ] |
| `09-内网应用.png` | 浏览器访问 `http://192.168.10.30:8081` | [ ] |
| `10-Zabbix-主机.png` | Zabbix 中 4 台主机有监控数据 | [ ] |
| `11-Zabbix-告警与恢复.png` | 停止/启动 Agent 触发和恢复告警（可选） | [ ] |
| `12-ITSM-工单列表.png` | 至少 4 类工单及状态 | [ ] |
| `13-ITSM-工单详情.png` | 一张完整工单（字段、流转、解决说明） | [ ] |
| `14-ITSM-SLA或队列.png` | 队列/SLA/优先级配置 | [ ] |

**小贴士**：

- 截图尽量包含命令或界面标题，能看出是哪个系统、哪台主机；
- 同一项保留“修复前/修复后”两张更有说服力；
- 如果截图里有 IP，实验 IP（192.168.10.x）可以保留；其他敏感信息打码；
- 演示前先确认这些文件存在且能打开，避免临场找不到。
