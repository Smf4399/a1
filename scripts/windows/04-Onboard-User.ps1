<#
.SYNOPSIS
    Create a new AD user (onboarding) and add the user to the requested groups.
.DESCRIPTION
    Run on DC01 as a domain administrator. Uses the lab OU structure
    OU=<Department>,OU=Company,<domain DN>.
    If no initial password is supplied, a random password is generated and
    printed once to the console. The user must change it at first logon.
    An audit line is appended to C:\ADLogs\onboarding.csv.
.PARAMETER SamAccountName
    sAMAccountName for the user, for example 'zhaoliu'.
.PARAMETER DisplayName
    Display name, for example 'Liu Zhao'.
.PARAMETER Department
    Target department OU: IT, Finance or Sales. Default: IT
.PARAMETER Groups
    Security groups to add the user to. Default: GG-<Department>
.PARAMETER InitialPassword
    Initial password as SecureString. If omitted, one is generated.
.EXAMPLE
    .\04-Onboard-User.ps1 -SamAccountName zhaoliu -DisplayName 'Liu Zhao' -Department IT
.EXAMPLE
    .\04-Onboard-User.ps1 -SamAccountName zhaoliu -DisplayName 'Liu Zhao' -Department Sales -Groups GG-Sales,GG-IT
#>
#Requires -Version 5.1
#Requires -RunAsAdministrator

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[a-zA-Z0-9._-]+$')]
    [string]$SamAccountName,

    [Parameter(Mandatory = $true)]
    [string]$DisplayName,

    [string]$GivenName,
    [string]$Surname,

    [string]$Department = 'IT',
    [string[]]$Groups = @(),
    [SecureString]$InitialPassword,
    [string]$LogPath = 'C:\ADLogs\onboarding.csv'
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory -ErrorAction Stop

$domain = Get-ADDomain
$baseDN = $domain.DistinguishedName
$domainName = $domain.DNSRoot
$ouDN = "OU={0},OU=Company,{1}" -f $Department, $baseDN

if (-not (Get-ADOrganizationalUnit -Identity $ouDN -ErrorAction SilentlyContinue)) {
    throw ("OU not found: {0}. Run 03-Create-OUs-Groups-Users.ps1 first." -f $ouDN)
}

if (Get-ADUser -Filter "SamAccountName -eq '$SamAccountName'" -ErrorAction SilentlyContinue) {
    throw ("User already exists: {0}" -f $SamAccountName)
}

if (-not $Groups -or $Groups.Count -eq 0) {
    $Groups = @("GG-$Department")
}

$generatedPassword = $false
$initialPasswordPlain = $null

if (-not $InitialPassword) {
    $chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'
    $randomPart = -join (1..10 | ForEach-Object { $chars[(Get-Random -Maximum $chars.Length)] })
    $initialPasswordPlain = "Lab@{0}9" -f $randomPart
    $InitialPassword = ConvertTo-SecureString -String $initialPasswordPlain -AsPlainText -Force
    $generatedPassword = $true
}

$userParams = @{
    Name                  = $DisplayName
    DisplayName           = $DisplayName
    SamAccountName        = $SamAccountName
    UserPrincipalName     = ("{0}@{1}" -f $SamAccountName, $domainName)
    Path                  = $ouDN
    AccountPassword       = $InitialPassword
    ChangePasswordAtLogon = $true
    Enabled               = $true
    Department            = $Department
}
if ($GivenName) { $userParams.GivenName = $GivenName }
if ($Surname)   { $userParams.Surname = $Surname }

New-ADUser @userParams

$addedGroups = @()
foreach ($group in $Groups) {
    if (-not (Get-ADGroup -Identity $group -ErrorAction SilentlyContinue)) {
        Write-Warning ("Group not found, skipped: {0}" -f $group)
        continue
    }
    Add-ADGroupMember -Identity $group -Members $SamAccountName
    $addedGroups += $group
}

# --- audit log ---
$logDir = Split-Path -Parent $LogPath
if ($logDir -and -not (Test-Path -LiteralPath $logDir)) {
    New-Item -ItemType Directory -Path $logDir -Force | Out-Null
}

$entry = [pscustomobject]@{
    Timestamp      = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    Action         = 'Onboard'
    SamAccountName = $SamAccountName
    DisplayName    = $DisplayName
    Path           = $ouDN
    GroupsAdded    = ($addedGroups -join ';')
    Operator       = $env:USERNAME
}
$entry | Export-Csv -Path $LogPath -Append -NoTypeInformation -Encoding UTF8

Write-Host ''
Write-Host ("Onboarded user: {0} ({1})" -f $SamAccountName, $DisplayName)
Write-Host ("OU: {0}" -f $ouDN)
Write-Host ("Groups: {0}" -f ($addedGroups -join ', '))
if ($generatedPassword) {
    Write-Host ("Initial password (shown once, change at first logon): {0}" -f $initialPasswordPlain)
}
else {
    Write-Host 'Initial password: supplied by caller (not printed).'
}
Write-Host ("Audit log: {0}" -f $LogPath)
