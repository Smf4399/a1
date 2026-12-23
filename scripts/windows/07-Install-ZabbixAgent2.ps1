<#
.SYNOPSIS
    Install the Zabbix Agent 2 MSI on Windows and point it to the lab server.
.DESCRIPTION
    Download the Zabbix Agent 2 Windows MSI for Zabbix 7.0 first, then run this
    script as Administrator. The agent HOSTNAME must match the host name in
    the Zabbix frontend.
.PARAMETER MsiPath
    Path to the downloaded zabbix_agent2-7.0.x-windows-amd64.msi file.
.PARAMETER Server
    Zabbix server IP. Default: 192.168.10.30
.PARAMETER HostName
    Agent Hostname value. Default: the computer name (DC01, CL01, ...).
.EXAMPLE
    .\07-Install-ZabbixAgent2.ps1 -MsiPath 'C:\temp\zabbix_agent2-7.0.10-windows-amd64.msi' -Server 192.168.10.30
#>
#Requires -Version 5.1
#Requires -RunAsAdministrator

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$MsiPath,

    [string]$Server = '192.168.10.30',
    [string]$HostName = $env:COMPUTERNAME
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $MsiPath)) {
    throw ("MSI file not found: {0}" -f $MsiPath)
}

$msiArgs = @(
    '/i', ('"{0}"' -f $MsiPath),
    '/qn',
    ("SERVER={0}" -f $Server),
    ("SERVERACTIVE={0}" -f $Server),
    ("HOSTNAME={0}" -f $HostName)
)

Write-Host ("Installing Zabbix Agent 2 from {0} ..." -f $MsiPath)
$process = Start-Process -FilePath 'msiexec.exe' -ArgumentList $msiArgs -Wait -PassThru
if ($process.ExitCode -ne 0) {
    throw ("msiexec failed with exit code {0}. Check the MSI file and the installation log." -f $process.ExitCode)
}

$service = Get-Service -Name 'Zabbix Agent 2' -ErrorAction SilentlyContinue
if (-not $service) {
    $service = Get-Service -Name 'Zabbix Agent' -ErrorAction SilentlyContinue
}
if (-not $service) {
    throw 'Zabbix agent service not found after installation. Check the MSI and the service name.'
}

Set-Service -Name $service.Name -StartupType Automatic
Start-Service -Name $service.Name

# Allow passive checks only from the Zabbix server.
$ruleName = 'Zabbix Agent 2 (TCP 10050)'
if (-not (Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule `
        -DisplayName $ruleName `
        -Direction Inbound `
        -Protocol TCP `
        -LocalPort 10050 `
        -RemoteAddress $Server `
        -Action Allow `
        -Profile Domain,Private | Out-Null
}

Write-Host ''
Write-Host ("Zabbix agent installed. Service: {0} ({1})" -f $service.Name, $service.Status)
Write-Host ("Server: {0}; Hostname: {1}" -f $Server, $HostName)
Write-Host 'Make sure a host with the same name and an Agent interface on port 10050 exists in Zabbix.'
