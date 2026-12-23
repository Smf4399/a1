<#
.SYNOPSIS
    Configure DNS forwarders and an authorized DHCP scope on the domain controller.
.DESCRIPTION
    Run this on DC01 after AD DS promotion.
    - Sets DNS forwarders
    - Creates the reverse lookup zone for the /24 lab subnet
    - Installs DHCP, authorizes it in AD, creates a scope and sets options
.PARAMETER DomainName
    AD domain name. Default: lab.internal
.PARAMETER DcIP
    Static IP address of this domain controller. Default: 192.168.10.10
.PARAMETER ScopeId
    DHCP scope network ID. Default: 192.168.10.0
.PARAMETER StartRange / EndRange
    DHCP address range. Defaults: 192.168.10.100 - 192.168.10.200
.PARAMETER Router
    Default gateway handed out by DHCP. Default: 192.168.10.2
.PARAMETER DnsForwarders
    Upstream DNS servers. Default: 223.5.5.5, 119.29.29.29
.EXAMPLE
    .\02-Configure-DNS-DHCP.ps1
#>
#Requires -Version 5.1
#Requires -RunAsAdministrator

[CmdletBinding()]
param(
    [string]$DomainName = 'lab.internal',
    [string]$DcIP = '192.168.10.10',
    [string]$ScopeId = '192.168.10.0',
    [string]$StartRange = '192.168.10.100',
    [string]$EndRange = '192.168.10.200',
    [string]$Router = '192.168.10.2',
    [string[]]$DnsForwarders = @('223.5.5.5', '119.29.29.29')
)

$ErrorActionPreference = 'Stop'

$adDomain = Get-ADDomain -ErrorAction Stop
if ($adDomain.DNSRoot -ne $DomainName) {
    Write-Warning ("Current AD domain is {0}, but -DomainName is {1}." -f $adDomain.DNSRoot, $DomainName)
}

Import-Module DnsServer -ErrorAction Stop

# --- DNS ---
Write-Host 'Configuring DNS forwarders ...'
Set-DnsServerForwarder -IPAddress $DnsForwarders

$octets = $ScopeId.Split('.')
$reverseZone = "{0}.{1}.{2}.in-addr.arpa" -f $octets[2], $octets[1], $octets[0]
if (-not (Get-DnsServerZone -Name $reverseZone -ErrorAction SilentlyContinue)) {
    Write-Host ("Creating reverse lookup zone {0} ..." -f $reverseZone)
    Add-DnsServerPrimaryZone -NetworkId ("{0}/24" -f $ScopeId) -ReplicationScope Domain | Out-Null
}

# --- DHCP role ---
$dhcpFeature = Get-WindowsFeature -Name DHCP -ErrorAction Stop
if (-not $dhcpFeature.Installed) {
    Write-Host 'Installing DHCP role ...'
    Install-WindowsFeature -Name DHCP -IncludeManagementTools | Out-Null
}

Start-Service -Name DhcpServer -ErrorAction SilentlyContinue
$dhcpService = Get-Service -Name DhcpServer -ErrorAction Stop
if ($dhcpService.Status -ne 'Running') {
    Start-Service -Name DhcpServer
}

# --- Authorize DHCP server in AD ---
$dcFqdn = "{0}.{1}" -f $env:COMPUTERNAME, $DomainName
$authorized = @(Get-DhcpServerInDC -ErrorAction SilentlyContinue)
$alreadyAuthorized = $authorized | Where-Object { $_.DnsName -eq $dcFqdn }
if (-not $alreadyAuthorized) {
    Write-Host ("Authorizing DHCP server {0} ({1}) in AD ..." -f $dcFqdn, $DcIP)
    Add-DhcpServerInDC -DnsName $dcFqdn -IPAddress $DcIP | Out-Null
}
else {
    Write-Host ("DHCP server {0} is already authorized." -f $dcFqdn)
}

# --- Scope ---
$scope = Get-DhcpServerv4Scope -ScopeId $ScopeId -ErrorAction SilentlyContinue
if (-not $scope) {
    Write-Host ("Creating DHCP scope {0} ({1}-{2}) ..." -f $ScopeId, $StartRange, $EndRange)
    Add-DhcpServerv4Scope `
        -Name 'Lab Clients' `
        -StartRange $StartRange `
        -EndRange $EndRange `
        -SubnetMask '255.255.255.0' `
        -State Active | Out-Null
}
else {
    Write-Host ("DHCP scope {0} already exists; updating options only." -f $ScopeId)
}

Set-DhcpServerv4OptionValue `
    -ScopeId $ScopeId `
    -Router $Router `
    -DnsServer $DcIP `
    -DnsDomain $DomainName | Out-Null

Write-Host ''
Write-Host 'DNS / DHCP configuration complete.'
Get-DhcpServerv4Scope -ScopeId $ScopeId | Format-Table ScopeId, Name, StartRange, EndRange, State -AutoSize
Get-DhcpServerv4OptionValue -ScopeId $ScopeId | Format-Table OptionId, Value -AutoSize
Write-Host ("DNS forwarders: {0}" -f ($DnsForwarders -join ', '))
Write-Host ("Reverse zone: {0}" -f $reverseZone)
