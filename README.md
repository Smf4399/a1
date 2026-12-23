# 企业 IT 实验环境（IT Lab）

> 用一台个人电脑 + VMware 搭出的迷你企业 IT 环境：Windows Server 域控 / DNS / DHCP、2 台域客户端、1 台 Ubuntu 服务器、Docker 内网应用、Zabbix 监控、ITSM 工单演练。
>
> 目标：覆盖企业 IT 运维中的 **操作系统、AD 域 / 容器、网络排障、音视频会议、ITIL / ITSM**，并产出 3 份可展示的交付文档。
>
> 状态：部署方案、脚本与文档模板已准备完成；请按第 3 节在虚拟机中实际执行，再把真实结果和截图补进 `evidence/` 与文档。文档中的“示例根因”和示例数据，执行后按实际情况替换。

## 1. 项目目标

- [ ] 部署一台 Windows Server 域控（AD DS + DNS + DHCP），域名为 `lab.internal`
- [ ] 2 台 Windows 客户端加入域，通过 AD DHCP 获取地址
- [ ] 1 台 Ubuntu Server 安装 Docker，部署内网 Web 应用
- [ ] 部署 Zabbix 7.0 LTS，监控 Windows / Linux 主机
- [ ] 用 Jira Service Management 或飞书 / 钉钉服务台演练事件管理闭环
- [ ] 产出三份文档：
  - [《AD 账户入离职操作手册》](docs/01-AD账户入离职操作手册.md)
  - [《网络故障排查案例集》](docs/02-网络故障排查案例集.md)
  - [《ITSM 事件管理操作说明》](docs/03-ITSM事件管理操作说明.md)

## 2. 环境规划

### 2.1 主机清单

| 主机名 | 角色 | 操作系统 | IP | 建议配置 |
|---|---|---|---|---|
| DC01 | AD DS、DNS、DHCP | Windows Server 2022（评估版即可） | 192.168.10.10/24（静态） | 4 vCPU / 4 GB / 60 GB |
| CL01 | 域客户端 1 | Windows 10 或 11 | 192.168.10.100–200（DHCP） | 2 vCPU / 2–4 GB / 50 GB |
| CL02 | 域客户端 2 | Windows 10 或 11 | 192.168.10.100–200（DHCP） | 2 vCPU / 2–4 GB / 50 GB |
| APP01 | Docker 应用、Zabbix | Ubuntu Server 24.04 LTS | 192.168.10.30/24（静态） | 4 vCPU / 6 GB / 60 GB |
| — | ITSM 工单系统 | 云端（Jira SM 免费版 / 飞书服务台 / 钉钉 ITSM） | 公网访问 | 浏览器即可 |

> 宿主机建议 32 GB 内存；最低 16 GB（客户端给 2 GB，关闭不必要的图形特效，或只同时开 DC01 + CL01 + APP01）。每装完一台就拍一个 VMware 快照。

### 2.2 网络规划

- VMware NAT 网段：`192.168.10.0/24`
- VMware NAT 网关：`192.168.10.2`（以你机器上虚拟网络编辑器的实际值为准）
- **关闭 VMware 自带 DHCP**：虚拟网络编辑器 → VMnet8 → 取消“使用本地 DHCP 服务”，确保客户端从 AD 的 DHCP 获取地址。
- DC01 静态地址 `192.168.10.10`，APP01 静态地址 `192.168.10.30`；客户端走 DHCP（地址池 `192.168.10.100–192.168.10.200`）。
- DHCP 下发的 DNS、网关：DNS = `192.168.10.10`，网关 = `192.168.10.2`。
- DC01 的 DNS 转发器：`223.5.5.5`、`119.29.29.29`（可按你的网络环境调整）。
- Windows 服务器防火墙保持开启；域网络配置文件生效即可。

### 2.3 域名与账号

- 域名：`lab.internal`（NetBIOS：`LAB`）
- 管理员：`LAB\Administrator`
- DSRM 密码：安装时自行设置，**不要写进仓库**
- 示例员工：`zhangsan`（IT）、`lisi`（Finance）、`wangwu`（Sales）
- OU 结构：

```text
DC=lab,DC=internal
└── OU=Company
    ├── OU=IT
    ├── OU=Finance
    ├── OU=Sales
    ├── OU=Disabled Users
    └── OU=Groups
```

### 2.4 拓扑

```mermaid
flowchart LR
    subgraph LAN["VMware NAT 192.168.10.0/24"]
        DC01["DC01<br/>Windows Server<br/>AD DS · DNS · DHCP<br/>192.168.10.10"]
        CL01["CL01<br/>Windows 10/11 域客户端"]
        CL02["CL02<br/>Windows 10/11 域客户端"]
        APP01["APP01<br/>Ubuntu Server<br/>Docker · Zabbix · Agent"]
        APP01 --> WEB["内网 Web 应用<br/>:8081"]
        APP01 --> ZBX["Zabbix Server<br/>Web :8080 / Server :10051"]
    end
    CL01 -. 域认证 / DNS / DHCP .-> DC01
    CL02 -. 域认证 / DNS / DHCP .-> DC01
    APP01 -. DNS 查询 .-> DC01
    ITSM["ITSM 工单系统<br/>Jira SM / 飞书 / 钉钉"] -. 工单流转 .-> DC01
    ZBX -. 监控 Agent :10050 .-> DC01
    ZBX -. 监控 Agent :10050 .-> CL01
    ZBX -. 监控 Agent :10050 .-> CL02
```

## 3. 部署步骤

> 所有 PowerShell 脚本需在**管理员**窗口运行。脚本默认参数与上面的规划一致，如改了网段 / 域名，请同步改参数。

**先准备项目文件**：把本仓库复制到每台 Windows 虚拟机的 `C:\it-lab`（可从 GitHub 下载 ZIP 解压，或用 VMware 共享文件夹 / 拖拽）。下面的 Windows 命令默认当前目录为 `C:\it-lab`，执行前先 `cd C:\it-lab`。如果 PowerShell 提示脚本被禁止运行或文件被锁定：

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
Unblock-File .\scripts\windows\*.ps1
```

如使用 `git clone`，进入仓库目录后再运行命令。

### 第 1 步：准备虚拟机与网络

1. 安装 VMware Workstation，创建 VMnet8（NAT）网段 `192.168.10.0/24`，确认网关地址。
2. 在 VMnet8 中关闭 VMware 的 DHCP 服务。
3. 依次建好 DC01、CL01、CL02、APP01 四台虚拟机并安装系统。
4. 备份 / 快照：`01-系统安装完成`。

### 第 2 步：部署 DC01

1. 给 DC01 配置静态 IP：

```powershell
New-NetIPAddress -InterfaceAlias "Ethernet0" -IPAddress 192.168.10.10 -PrefixLength 24 -DefaultGateway 192.168.10.2
Get-NetIPConfiguration
```

> 网卡名称用 `Get-NetAdapter` 确认，可能是 `Ethernet0` 或 `Ethernet`。

2. 安装 AD DS 并提升为域控（脚本执行完会自动重启）：

```powershell
.\scripts\windows\01-Install-ADDSForest.ps1 -DomainName lab.internal -NetbiosName LAB
```

3. 重启后用 `LAB\Administrator` 登录，确认 DNS 指向本机：

```powershell
Set-DnsClientServerAddress -InterfaceAlias "Ethernet0" -ServerAddresses 127.0.0.1
```

4. 配置 DNS 转发器、DHCP 地址池：

```powershell
.\scripts\windows\02-Configure-DNS-DHCP.ps1
```

5. 创建 OU、组、示例用户：

```powershell
.\scripts\windows\03-Create-OUs-Groups-Users.ps1
```

6. 验证：

```powershell
Get-ADDomain
Get-ADOrganizationalUnit -Filter * | Select-Object Name, DistinguishedName
Get-ADUser -Filter * | Select-Object Name, SamAccountName, Enabled
Get-DhcpServerv4Scope
Get-DhcpServerv4OptionValue -ScopeId 192.168.10.0
```

7. 在 DNS 中为 APP01 增加 A 记录（可选，方便后用域名访问）：

```powershell
Add-DnsServerResourceRecordA -Name "app01" -ZoneName "lab.internal" -IPv4Address 192.168.10.30
```

### 第 3 步：部署客户端并加域

1. 启动 CL01 / CL02，确认获取到 DHCP 地址：

```powershell
ipconfig /all
# 期望：IP 为 192.168.10.100–200，DNS 为 192.168.10.10，DNS 后缀 lab.internal
```

2. 把仓库复制到客户端（如 `C:\it-lab`），然后加域（重启后生效）：

```powershell
cd C:\it-lab
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\scripts\windows\06-Join-Domain.ps1 -DomainName lab.internal -DcIP 192.168.10.10
```

3. 重启后用域账号登录，验证：

```cmd
whoami
ipconfig /all
systeminfo | findstr /B /C:"Domain"
nltest /dsgetdc:lab.internal
```

> 加域失败先看第 4 步前的 DNS 是否指向 DC01；再看客户端时间偏差是否超过 5 分钟。

### 第 4 步：部署 APP01（Ubuntu + Docker + Zabbix）

**准备项目文件**：可以直接 clone 本仓库；如果还没推送，用共享文件夹 / scp 把仓库复制到 `/opt/a1`：

```bash
sudo apt-get update && sudo apt-get install -y git
sudo git clone https://github.com/Smf4399/a1.git /opt/a1   # 仓库已推送时使用
cd /opt/a1
```

下面的 Linux 命令默认当前目录为仓库根目录（如 `/opt/a1`）。

1. 设置静态 IP。网卡名用 `ip -br link` 查看，编辑 netplan 文件（示例为 `/etc/netplan/01-netcfg.yaml`，实际文件名可能是 `50-cloud-init.yaml`）：

```yaml
network:
  version: 2
  ethernets:
    ens33:
      dhcp4: false
      addresses: [192.168.10.30/24]
      routes:
        - to: default
          via: 192.168.10.2
      nameservers:
        addresses: [192.168.10.10, 223.5.5.5]
```

```bash
sudo netplan apply
sudo hostnamectl set-hostname APP01
```

2. 安装 Docker 与 Compose：

```bash
sudo bash scripts/linux/01-install-docker.sh
```

3. 部署内网应用（Nginx 静态服务台门户，端口 8081）：

```bash
sudo mkdir -p /opt/it-lab
sudo cp -r docker/app /opt/it-lab/app
cd /opt/it-lab/app
sudo docker compose up -d
sudo docker compose ps
curl -I http://127.0.0.1:8081
```

4. 部署 Zabbix 7.0 LTS：

```bash
sudo cp -r docker/zabbix /opt/it-lab/zabbix
cd /opt/it-lab/zabbix
sudo cp .env.example .env
sudo nano .env          # 修改 POSTGRES_PASSWORD，不要用示例值
sudo docker compose up -d
sudo docker compose ps
```

5. 为 APP01 安装 Zabbix Agent 2：

```bash
sudo bash scripts/linux/02-install-zabbix-agent2.sh 192.168.10.30 APP01
```

6. 浏览器访问 Zabbix：`http://192.168.10.30:8080`，默认账号 `Admin` / `zabbix`，**首次登录后立即修改密码**。

7. 在 Zabbix 中添加主机（Data collection → Hosts → Create host）：
   - APP01：模板 `Linux by Zabbix agent 2`，Agent 接口 `192.168.10.30:10050`
   - CL01 / CL02：模板 `Windows by Zabbix agent 2`，接口用各自 `ipconfig /all` 查到的实际 DHCP 地址，端口 `10050`
   - DC01：模板 `Windows by Zabbix agent 2`，接口 `192.168.10.10:10050`
   - 主机名要与 Agent 配置里的 `Hostname` 一致。

8. 在 Windows 主机安装 Zabbix Agent 2（先用浏览器下载对应 MSI，或用共享目录拷进去）：

```powershell
.\scripts\windows\07-Install-ZabbixAgent2.ps1 -MsiPath "C:\temp\zabbix_agent2-7.0.x-windows-amd64.msi" -Server 192.168.10.30
```

### 第 5 步：ITSM 工单演练

1. 任选其一：Jira Service Management 免费版、飞书服务台、钉钉 ITSM。
2. 建项目和服务台，按 [《ITSM 事件管理操作说明》](docs/03-ITSM事件管理操作说明.md) 创建请求类型、字段、队列和优先级。
3. 每种场景各走一遍：账号开通 / 离职、网络故障、内网应用不可用、会议室投屏失败。
4. 保存脱敏截图，导出工单流转记录。

### 第 6 步：演练与交付

1. 按第 5 节“验收清单”逐项验收。
2. 截图存 `evidence/`（清单见 [evidence/README.md](evidence/README.md)），注意脱敏。
3. 把三份文档和你自己的项目复盘放进仓库。

## 4. 常用验证命令

```powershell
# Windows / AD
ipconfig /all
nslookup dc01.lab.internal
nltest /dsgetdc:lab.internal
Get-ADUser -Filter * | Select-Object Name, Enabled
Get-ADPrincipalGroupMembership zhangsan | Select-Object Name
Get-DhcpServerv4Lease -ScopeId 192.168.10.0
Get-Service NTDS, DNS, DHCPServer
# 网络与端口
Test-NetConnection 192.168.10.30 -Port 8081
Test-NetConnection 192.168.10.30 -Port 8080
Test-NetConnection 192.168.10.10 -Port 10050
```

```bash
# Linux / Docker / Zabbix
ip -br a
ss -lntp
docker ps
docker compose -f /opt/it-lab/zabbix/docker-compose.yml ps
systemctl status docker zabbix-agent2 --no-pager
journalctl -u zabbix-agent2 -n 50 --no-pager
```

## 5. 验收清单

- [ ] DC01 域控安装成功，`Get-ADDomain` 正常输出 `lab.internal`
- [ ] DNS 能解析 `dc01.lab.internal`、`lab.internal` 和 `app01.lab.internal`
- [ ] DHCP 已授权，CL01/CL02 拿到 `192.168.10.100–200` 的地址且 DNS 为 `192.168.10.10`
- [ ] CL01、CL02 成功加域并能用域账号登录
- [ ] 用 OU 分组管理用户，能演示入职建号、离职禁用并移入 `Disabled Users`
- [ ] APP01 Docker 内网应用可访问 `http://192.168.10.30:8081`
- [ ] Zabbix 可访问 `http://192.168.10.30:8080`，4 台主机显示监控数据
- [ ] 演练一次 Agent 停止告警与恢复
- [ ] ITSM 至少完成 4 类工单闭环，有截图和记录
- [ ] 三份文档完成，`evidence/` 有脱敏截图
- [ ] 仓库中没有密码、DSRM 密码、token 等敏感信息

## 6. 四周安排

| 周次 | 任务 | 产出 |
|---|---|---|
| 第 1 周 | 建虚拟机与网络；部署 DC01（AD/DNS/DHCP）；两台客户端加域 | 域控与加域截图、DHCP 租约 |
| 第 2 周 | 部署 APP01；安装 Docker；跑通内网应用；写 AD 手册草稿 | 内网应用可访问；AD 手册 |
| 第 3 周 | 部署 Zabbix 与 Agent；配置主机与告警；搭 ITSM 工单流程 | Zabbix 监控截图；ITSM 工单记录 |
| 第 4 周 | 做故障演练、补截图、完成三份文档与验收；整理交付物 | 完整项目交付物 |

## 7. 目录结构

```text
.
├── README.md
├── docs/
│   ├── 01-AD账户入离职操作手册.md
│   ├── 02-网络故障排查案例集.md
│   └── 03-ITSM事件管理操作说明.md
├── evidence/
│   └── README.md
├── scripts/
│   ├── windows/
│   │   ├── 01-Install-ADDSForest.ps1
│   │   ├── 02-Configure-DNS-DHCP.ps1
│   │   ├── 03-Create-OUs-Groups-Users.ps1
│   │   ├── 04-Onboard-User.ps1
│   │   ├── 05-Offboard-User.ps1
│   │   ├── 06-Join-Domain.ps1
│   │   └── 07-Install-ZabbixAgent2.ps1
│   └── linux/
│       ├── 01-install-docker.sh
│       └── 02-install-zabbix-agent2.sh
└── docker/
    ├── app/
    │   ├── docker-compose.yml
    │   └── html/index.html
    └── zabbix/
        ├── docker-compose.yml
        └── .env.example
```

## 8. 安全与合规

- 本项目只用于个人学习，**不要**放入任何公司真实数据、真实域名、真实账号。
- 不把密码写入脚本、README、Git 或截图；Zabbix 部署用 `.env` 文件，已加入 `.gitignore`。
- Zabbix 默认口令 `Admin/zabbix` 只用于首次登录，登录后立即修改；实验环境也不建议暴露到公网。
- 对外分享或演示前检查截图：遮住密码、邮箱、真实 IP、工单中的个人信息。
- 移除实验环境时，按顺序停服务、删虚拟机与快照，释放磁盘。

## 9. 参考

- [Microsoft Learn](https://learn.microsoft.com/zh-cn/training/)
- [Windows Server AD DS 文档](https://learn.microsoft.com/zh-cn/windows-server/identity/ad-ds/active-directory-domain-services)
- [Ubuntu Server 文档](https://documentation.ubuntu.com/server/)
- [Docker 入门](https://docs.docker.com/get-started/)
- [Zabbix 7.0 容器部署](https://www.zabbix.com/documentation/7.0/en/manual/installation/containers)
- [Zabbix Windows Agent 安装](https://www.zabbix.com/documentation/7.0/en/manual/installation/install_from_packages/win_msi)
- [ITIL 4 Foundation](https://www.peoplecert.org/browse-certifications/it-governance-and-service-management/ITIL-1/itil-4-foundation)
- [Jira Service Management](https://www.atlassian.com/software/jira/service-management)
