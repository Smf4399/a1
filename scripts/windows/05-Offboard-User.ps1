<#
.SYNOPSIS
    Offboard an AD user: disable, remove groups, move to Disabled Users OU, audit.
.DESCRIPTION
    Run on DC01 as a domain administrator.
    Steps:
      1. Disable the account
      2. Remove all group memberships except the primary Domain Users group
      3. Move the account to OU=Disabled Users,OU=Company,<domain DN>
      4. Append an offboarding note to the user description
      5. Append an audit line to C:\ADLogs\offboarding.csv
.PARAMETER SamAccountName
    sAMAccountName of the leaver.
.PARAMETER Note
    Optional note, for example the ticket number.
.EXAMPLE
    .\05-Offboard-User.ps1 -SamAccountName wangwu -Note 'INC-0001'
#>
#Requires -Version 5.1
#Requires -RunAsAdministrator

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[a-zA-Z0-9._-]+$')]
    [string]$SamAccountName,

    [string]$Note = '',
    [string]$LogPath = 'C:\ADLogs\offboarding.csv'
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory -ErrorAction Stop

if ($SamAccountName -ieq 'Administrator') {
    throw 'Refusing to offboard the built-in Administrator account.'
}

$user = Get-ADUser -Identity $SamAccountName -Properties Description, MemberOf -ErrorAction Stop
$domain = Get-ADDomain
$baseDN = $domain.DistinguishedName
$disabledOU = "OU=Disabled Users,OU=Company,{0}" -f $baseDN

if (-not (Get-ADOrganizationalUnit -Identity $disabledOU -ErrorAction SilentlyContinue)) {
    throw ("OU not found: {0}. Run 03-Create-OUs-Groups-Users.ps1 first." -f $disabledOU)
}

# 1. Disable
if ($user.Enabled) {
    Disable-ADAccount -Identity $SamAccountName
    Write-Host ("Disabled account: {0}" -f $SamAccountName)
}
else {
    Write-Host ("Account already disabled: {0}" -f $SamAccountName)
}

# 2. Remove group memberships (except primary Domain Users)
$groupsToRemove = @(
    Get-ADPrincipalGroupMembership -Identity $SamAccountName |
        Where-Object { $_.Name -ne 'Domain Users' }
)
$removedGroupNames = @()
if ($groupsToRemove.Count -gt 0) {
    $removedGroupNames = @($groupsToRemove | ForEach-Object { $_.Name })
    Remove-ADPrincipalGroupMembership `
        -Identity $SamAccountName `
        -MemberOf $groupsToRemove `
        -Confirm:$false
    Write-Host ("Removed from groups: {0}" -f ($removedGroupNames -join ', '))
}
else {
    Write-Host 'No group memberships to remove.'
}

# 3. Move to Disabled Users OU
$currentParent = $user.DistinguishedName -replace '^CN=[^,]+,', ''
if ($currentParent -ne $disabledOU) {
    Move-ADObject -Identity $user.DistinguishedName -TargetPath $disabledOU
    Write-Host ("Moved account to: {0}" -f $disabledOU)
}
else {
    Write-Host 'Account is already in Disabled Users OU.'
}

# 4. Description note
$stamp = (Get-Date).ToString('yyyy-MM-dd')
$description = "Offboarded $stamp"
if ($user.Description) {
    $description = "{0} | {1}" -f $user.Description, $description
}
if ($Note) {
    $description = "{0} | {1}" -f $description, $Note
}
Set-ADUser -Identity $SamAccountName -Description $description

# 5. Audit log
$logDir = Split-Path -Parent $LogPath
if ($logDir -and -not (Test-Path -LiteralPath $logDir)) {
    New-Item -ItemType Directory -Path $logDir -Force | Out-Null
}

$entry = [pscustomobject]@{
    Timestamp          = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    Action             = 'Offboard'
    SamAccountName     = $SamAccountName
    DisplayName        = $user.Name
    GroupsRemoved      = ($removedGroupNames -join ';')
    DisabledOU         = $disabledOU
    Note               = $Note
    Operator           = $env:USERNAME
}
$entry | Export-Csv -Path $LogPath -Append -NoTypeInformation -Encoding UTF8

Write-Host ''
Write-Host ("Offboarding completed for {0}." -f $SamAccountName)
Write-Host ("Audit log: {0}" -f $LogPath)
