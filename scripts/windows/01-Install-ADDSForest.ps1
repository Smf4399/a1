<#
.SYNOPSIS
    Promote this server to the first domain controller of a new forest.
.DESCRIPTION
    Installs Active Directory Domain Services and DNS, then creates the
    forest/domain. The server restarts automatically when installation is
    complete. Run this script on a fresh Windows Server with a static IP.
.PARAMETER DomainName
    AD domain name. Default: lab.internal
.PARAMETER NetbiosName
    NetBIOS domain name. Default: LAB
.PARAMETER SafeModePassword
    DSRM recovery password. If omitted, the script prompts for it.
.EXAMPLE
    .\01-Install-ADDSForest.ps1 -DomainName lab.internal -NetbiosName LAB
#>
#Requires -Version 5.1
#Requires -RunAsAdministrator

[CmdletBinding()]
param(
    [string]$DomainName = 'lab.internal',
    [string]$NetbiosName = 'LAB',
    [SecureString]$SafeModePassword
)

$ErrorActionPreference = 'Stop'

if (-not $SafeModePassword) {
    $SafeModePassword = Read-Host -Prompt 'Enter DSRM recovery password' -AsSecureString
    $confirm = Read-Host -Prompt 'Confirm DSRM recovery password' -AsSecureString
    if ((ConvertFrom-SecureString $SafeModePassword) -ne (ConvertFrom-SecureString $confirm)) {
        throw 'DSRM passwords do not match.'
    }
}

try {
    Import-Module ADDSDeployment -ErrorAction Stop
}
catch {
    throw 'ADDSDeployment module not found. Run this on Windows Server.'
}

if (Get-Service -Name NTDS -ErrorAction SilentlyContinue) {
    throw 'Active Directory Domain Services is already installed on this server.'
}

Write-Host ("Promoting {0} to domain controller for {1} ..." -f $env:COMPUTERNAME, $DomainName)

Install-ADDSForest `
    -DomainName $DomainName `
    -DomainNetbiosName $NetbiosName `
    -ForestMode WinThreshold `
    -DomainMode WinThreshold `
    -InstallDns:$true `
    -CreateDnsDelegation:$false `
    -DatabasePath 'C:\Windows\NTDS' `
    -LogPath 'C:\Windows\NTDS' `
    -SysvolPath 'C:\Windows\SYSVOL' `
    -SafeModeAdministratorPassword $SafeModePassword `
    -Force

# The cmdlet normally restarts the server itself. If it returns, reboot now.
if (Get-Service -Name NTDS -ErrorAction SilentlyContinue) {
    Write-Host 'AD DS installation finished. Restarting the server now ...'
    Restart-Computer -Force
}
