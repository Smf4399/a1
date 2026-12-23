<#
.SYNOPSIS
    Create the lab OU structure, security groups and three sample users.
.DESCRIPTION
    Run this on DC01 after AD DS is installed and the DHCP/DNS script has run.
    OU structure: OU=Company with child OUs IT, Finance, Sales, Disabled Users, Groups.
    Groups: GG-IT, GG-Finance, GG-Sales.
    Users: zhangsan (IT), lisi (Finance), wangwu (Sales).
.PARAMETER CompanyOU
    Name of the root company OU. Default: Company
.PARAMETER InitialPassword
    Initial password for the sample users. If omitted, the script prompts.
.EXAMPLE
    .\03-Create-OUs-Groups-Users.ps1
#>
#Requires -Version 5.1
#Requires -RunAsAdministrator

[CmdletBinding()]
param(
    [string]$CompanyOU = 'Company',
    [SecureString]$InitialPassword
)

$ErrorActionPreference = 'Stop'

Import-Module ActiveDirectory -ErrorAction Stop
$domain = Get-ADDomain
$baseDN = $domain.DistinguishedName
$domainName = $domain.DNSRoot

if (-not $InitialPassword) {
    $InitialPassword = Read-Host -Prompt 'Enter initial password for sample users' -AsSecureString
    $confirm = Read-Host -Prompt 'Confirm initial password' -AsSecureString
    if ((ConvertFrom-SecureString $InitialPassword) -ne (ConvertFrom-SecureString $confirm)) {
        throw 'Passwords do not match.'
    }
}

function Ensure-OU {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$ParentDN
    )
    $dn = "OU={0},{1}" -f $Name, $ParentDN
    if (-not (Get-ADOrganizationalUnit -Identity $dn -ErrorAction SilentlyContinue)) {
        New-ADOrganizationalUnit -Name $Name -Path $ParentDN -ProtectedFromAccidentalDeletion $true
        Write-Host ("Created OU: {0}" -f $dn)
    }
    else {
        Write-Host ("OU exists: {0}" -f $dn)
    }
    return $dn
}

# --- OUs ---
$companyDN = Ensure-OU -Name $CompanyOU -ParentDN $baseDN
foreach ($ouName in @('IT', 'Finance', 'Sales', 'Disabled Users', 'Groups')) {
    Ensure-OU -Name $ouName -ParentDN $companyDN | Out-Null
}

$groupsDN = "OU=Groups,OU={0},{1}" -f $CompanyOU, $baseDN

# --- Groups ---
$groupDefs = @{
    'GG-IT'      = 'IT department global group'
    'GG-Finance' = 'Finance department global group'
    'GG-Sales'   = 'Sales department global group'
}
foreach ($groupName in $groupDefs.Keys) {
    if (-not (Get-ADGroup -Filter "SamAccountName -eq '$groupName'" -ErrorAction SilentlyContinue)) {
        New-ADGroup `
            -Name $groupName `
            -SamAccountName $groupName `
            -GroupScope Global `
            -GroupCategory Security `
            -Path $groupsDN `
            -Description $groupDefs[$groupName]
        Write-Host ("Created group: {0}" -f $groupName)
    }
    else {
        Write-Host ("Group exists: {0}" -f $groupName)
    }
}

# --- Sample users ---
function New-LabUser {
    param(
        [Parameter(Mandatory = $true)][string]$Sam,
        [Parameter(Mandatory = $true)][string]$GivenName,
        [Parameter(Mandatory = $true)][string]$Surname,
        [Parameter(Mandatory = $true)][string]$Department,
        [Parameter(Mandatory = $true)][string]$Group
    )

    if (Get-ADUser -Filter "SamAccountName -eq '$Sam'" -ErrorAction SilentlyContinue) {
        Write-Host ("User exists: {0}" -f $Sam)
        return
    }

    $displayName = "{0} {1}" -f $GivenName, $Surname
    $userDN = "OU={0},OU={1},{2}" -f $Department, $CompanyOU, $baseDN
    New-ADUser `
        -Name $displayName `
        -DisplayName $displayName `
        -GivenName $GivenName `
        -Surname $Surname `
        -SamAccountName $Sam `
        -UserPrincipalName ("{0}@{1}" -f $Sam, $domainName) `
        -Path $userDN `
        -AccountPassword $InitialPassword `
        -ChangePasswordAtLogon $true `
        -Enabled $true `
        -Department $Department

    Add-ADGroupMember -Identity $Group -Members $Sam
    Write-Host ("Created user: {0} ({1}) in {2}" -f $Sam, $displayName, $Department)
}

New-LabUser -Sam 'zhangsan' -GivenName 'San' -Surname 'Zhang' -Department 'IT' -Group 'GG-IT'
New-LabUser -Sam 'lisi' -GivenName 'Si' -Surname 'Li' -Department 'Finance' -Group 'GG-Finance'
New-LabUser -Sam 'wangwu' -GivenName 'Wu' -Surname 'Wang' -Department 'Sales' -Group 'GG-Sales'

Write-Host ''
Write-Host 'Done. Current domain users:'
Get-ADUser -Filter * -Properties Department | Select-Object Name, SamAccountName, Enabled, Department | Format-Table -AutoSize
