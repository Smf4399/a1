<#
.SYNOPSIS
    Set DNS to the lab DC and join a Windows client to the AD domain.
.DESCRIPTION
    Run on CL01 / CL02 in an elevated PowerShell window.
    The script:
      1. Finds the adapter with the default route (or uses -InterfaceAlias)
      2. Sets DNS to the domain controller (default 192.168.10.10)
      3. Checks SRV records for the domain
      4. Joins the computer to the domain and optionally restarts
.PARAMETER DomainName
    AD domain name. Default: lab.internal
.PARAMETER DcIP
    Domain controller IP. Default: 192.168.10.10
.PARAMETER Credential
    Account with permission to join computers (for example LAB\Administrator).
    If omitted, Get-Credential prompts.
.PARAMETER Restart
    Restart automatically after the join.
.EXAMPLE
    .\06-Join-Domain.ps1 -DomainName lab.internal -DcIP 192.168.10.10 -Restart
#>
#Requires -Version 5.1
#Requires -RunAsAdministrator

[CmdletBinding()]
param(
    [string]$DomainName = 'lab.internal',
    [string]$DcIP = '192.168.10.10',
    [string]$InterfaceAlias,
    [PSCredential]$Credential,
    [switch]$Restart
)

$ErrorActionPreference = 'Stop'

$computer = Get-CimInstance -ClassName Win32_ComputerSystem
if ($computer.PartOfDomain) {
    throw ("This computer is already joined to domain {0}." -f $computer.Domain)
}

if (-not $InterfaceAlias) {
    $defaultRoute = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
        Sort-Object RouteMetric, InterfaceMetric |
        Select-Object -First 1
    if (-not $defaultRoute) {
        throw 'No default route found. Configure the network adapter first.'
    }
    $InterfaceAlias = (Get-NetAdapter -InterfaceIndex $defaultRoute.InterfaceIndex).Name
}

if (-not $Credential) {
    $Credential = Get-Credential -Message 'Enter a domain account that can join computers (for example LAB\Administrator)'
}

Write-Host ("Using adapter: {0}" -f $InterfaceAlias)
Set-DnsClientServerAddress -InterfaceAlias $InterfaceAlias -ServerAddresses $DcIP
Clear-DnsClientCache

Write-Host ("Checking DNS SRV records on {0} ..." -f $DcIP)
$srv = Resolve-DnsName -Name ("_ldap._tcp.dc._msdcs.{0}" -f $DomainName) -Type SRV -Server $DcIP -ErrorAction SilentlyContinue
if (-not $srv) {
    Write-Warning ("Could not resolve the AD LDAP SRV record for {0}. Check the DC DNS service and the domain name." -f $DomainName)
}

try {
    Add-Computer -DomainName $DomainName -Credential $Credential -Force -Restart:$Restart -ErrorAction Stop
}
catch {
    throw ("Domain join failed: {0}. Check DNS, the joining account and clock skew (less than 5 minutes)." -f $_.Exception.Message)
}

if ($Restart) {
    Write-Host 'Domain join succeeded. Restarting ...'
}
else {
    Write-Host 'Domain join succeeded. Restart the computer, then log on with a domain account.'
}
