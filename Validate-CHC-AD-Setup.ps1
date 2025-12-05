<#
.SYNOPSIS
    Validates Change Healthcare Cardiology AD setup

.DESCRIPTION
    This script validates that all required AD users, groups, and memberships
    have been created correctly for Change Healthcare Cardiology

.PARAMETER OUPath
    The Organizational Unit where users and groups should exist

.EXAMPLE
    .\Validate-CHC-AD-Setup.ps1 -OUPath "OU=CHC,DC=hospital,DC=local"

.NOTES
    Run this after executing Create-CHC-AD-Objects.ps1
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [string]$OUPath
)

#Requires -Modules ActiveDirectory

$script:ValidationResults = @{
    UsersFound = 0
    UsersMissing = 0
    GroupsFound = 0
    GroupsMissing = 0
    MembershipsCorrect = 0
    MembershipsIncorrect = 0
    Errors = @()
}

function Test-CHCUser {
    param(
        [string]$Username,
        [string]$ExpectedDescription
    )
    
    try {
        $user = Get-ADUser -Filter "SamAccountName -eq '$Username'" -Properties Description, PasswordNeverExpires
        
        if ($user) {
            Write-Host "✓ User found: $Username" -ForegroundColor Green
            
            # Check PasswordNeverExpires
            if (-not $user.PasswordNeverExpires) {
                Write-Warning "  ⚠️  PasswordNeverExpires is FALSE (should be TRUE)"
                $script:ValidationResults.Errors += "User '$Username': PasswordNeverExpires not set"
            }
            
            $script:ValidationResults.UsersFound++
            return $true
        } else {
            Write-Host "✗ User NOT found: $Username" -ForegroundColor Red
            $script:ValidationResults.UsersMissing++
            $script:ValidationResults.Errors += "User '$Username' not found"
            return $false
        }
    } catch {
        Write-Host "✗ Error checking user '$Username': $_" -ForegroundColor Red
        $script:ValidationResults.UsersMissing++
        $script:ValidationResults.Errors += "Error checking user '$Username': $_"
        return $false
    }
}

function Test-CHCGroup {
    param(
        [string]$GroupName
    )
    
    try {
        $group = Get-ADGroup -Filter "SamAccountName -eq '$GroupName'"
        
        if ($group) {
            Write-Host "✓ Group found: $GroupName" -ForegroundColor Green
            $script:ValidationResults.GroupsFound++
            return $true
        } else {
            Write-Host "✗ Group NOT found: $GroupName" -ForegroundColor Red
            $script:ValidationResults.GroupsMissing++
            $script:ValidationResults.Errors += "Group '$GroupName' not found"
            return $false
        }
    } catch {
        Write-Host "✗ Error checking group '$GroupName': $_" -ForegroundColor Red
        $script:ValidationResults.GroupsMissing++
        $script:ValidationResults.Errors += "Error checking group '$GroupName': $_"
        return $false
    }
}

function Test-CHCGroupMembership {
    param(
        [string]$Username,
        [string]$GroupName
    )
    
    try {
        $member = Get-ADGroupMember -Identity $GroupName | Where-Object { $_.SamAccountName -eq $Username }
        
        if ($member) {
            Write-Host "  ✓ $Username is member of $GroupName" -ForegroundColor Cyan
            $script:ValidationResults.MembershipsCorrect++
            return $true
        } else {
            Write-Host "  ✗ $Username is NOT a member of $GroupName" -ForegroundColor Red
            $script:ValidationResults.MembershipsIncorrect++
            $script:ValidationResults.Errors += "$Username is not a member of $GroupName"
            return $false
        }
    } catch {
        Write-Host "  ✗ Error checking membership: $_" -ForegroundColor Red
        $script:ValidationResults.MembershipsIncorrect++
        $script:ValidationResults.Errors += "Error checking $Username membership in $GroupName: $_"
        return $false
    }
}

# Main Validation
Write-Host "`n========================================" -ForegroundColor Yellow
Write-Host "CHC AD Setup Validation" -ForegroundColor Yellow
Write-Host "========================================`n" -ForegroundColor Yellow

# ==============================================
# Validate Groups
# ==============================================
Write-Host "VALIDATING GROUPS" -ForegroundColor Yellow
Write-Host "=================`n" -ForegroundColor Yellow

$requiredGroups = @(
    "CHC_Admins_Group",
    "CHC_Users_Group",
    "CHC_Web_Group",
    "CHC_Hemo_Group",
    "CHC_SRC_QueryUsers_Group",
    "CHC_SRC_SimpleUsers_Group",
    "CHC_SRC_Administrators_Group",
    "CHC_LogonAsService_Group",
    "CHC_DBA_Group",
    "CHC_MMC_RDS_Group",
    "CHC_SQLServerFileHouseKeepingProxy_Group",
    "CHC_SyncTables_Group",
    "CHC_Security_Group",
    "CHCWebApi"
)

foreach ($group in $requiredGroups) {
    Test-CHCGroup -GroupName $group
}

# ==============================================
# Validate Users
# ==============================================
Write-Host "`n`nVALIDATING USERS" -ForegroundColor Yellow
Write-Host "================`n" -ForegroundColor Yellow

$requiredUsers = @(
    "CHCservice",
    "CHCadmin",
    "CHCsetup",
    "CHCel",
    "CHChemo",
    "CHCsqlSyncTableUser",
    "CHCDpool",
    "CHCRpool",
    "CHCuser",
    "Cogadmin",
    "CHCcrn",
    "CHCsqlservice",
    "CHCsqlagent",
    "CHCsqladmin",
    "CHCsqlproxy",
    "CHCStation",
    "CHCSSH",
    "CHCPOU"
)

foreach ($user in $requiredUsers) {
    Test-CHCUser -Username $user
}

# ==============================================
# Validate Group Memberships
# ==============================================
Write-Host "`n`nVALIDATING GROUP MEMBERSHIPS" -ForegroundColor Yellow
Write-Host "============================`n" -ForegroundColor Yellow

Write-Host "CHC_Admins_Group memberships:" -ForegroundColor Cyan
$adminMembers = @("CHCservice", "CHCadmin", "CHCsetup", "CHCsqlagent", "CHCcrn")
foreach ($member in $adminMembers) {
    Test-CHCGroupMembership -Username $member -GroupName "CHC_Admins_Group"
}

Write-Host "`nCHC_Users_Group memberships:" -ForegroundColor Cyan
$userMembers = @("CHCsqlSyncTableUser", "CHCuser")
foreach ($member in $userMembers) {
    Test-CHCGroupMembership -Username $member -GroupName "CHC_Users_Group"
}

Write-Host "`nCHC_Web_Group memberships:" -ForegroundColor Cyan
$webMembers = @("CHCDpool", "CHCRpool")
foreach ($member in $webMembers) {
    Test-CHCGroupMembership -Username $member -GroupName "CHC_Web_Group"
}

Write-Host "`nCHC_Hemo_Group memberships:" -ForegroundColor Cyan
Test-CHCGroupMembership -Username "CHChemo" -GroupName "CHC_Hemo_Group"

Write-Host "`nCHC_SRC_Administrators_Group memberships:" -ForegroundColor Cyan
Test-CHCGroupMembership -Username "Cogadmin" -GroupName "CHC_SRC_Administrators_Group"

Write-Host "`nCHC_LogonAsService_Group memberships:" -ForegroundColor Cyan
$serviceMembers = @("CHCservice", "CHCcrn", "CHCsqlservice", "CHCStation", "CHCsqlagent")
foreach ($member in $serviceMembers) {
    Test-CHCGroupMembership -Username $member -GroupName "CHC_LogonAsService_Group"
}

Write-Host "`nCHC_DBA_Group memberships:" -ForegroundColor Cyan
$dbaMembers = @("CHCsqladmin", "CHCsqlagent", "CHCsetup")
foreach ($member in $dbaMembers) {
    Test-CHCGroupMembership -Username $member -GroupName "CHC_DBA_Group"
}

Write-Host "`nCHC_SQLServerFileHouseKeepingProxy_Group memberships:" -ForegroundColor Cyan
Test-CHCGroupMembership -Username "CHCsqlproxy" -GroupName "CHC_SQLServerFileHouseKeepingProxy_Group"

Write-Host "`nCHC_SyncTables_Group memberships:" -ForegroundColor Cyan
$syncMembers = @("CHCservice", "CHCsqlSyncTableUser")
foreach ($member in $syncMembers) {
    Test-CHCGroupMembership -Username $member -GroupName "CHC_SyncTables_Group"
}

# ==============================================
# Summary Report
# ==============================================
Write-Host "`n`n========================================" -ForegroundColor Yellow
Write-Host "VALIDATION SUMMARY" -ForegroundColor Yellow
Write-Host "========================================`n" -ForegroundColor Yellow

$totalUsers = $script:ValidationResults.UsersFound + $script:ValidationResults.UsersMissing
$totalGroups = $script:ValidationResults.GroupsFound + $script:ValidationResults.GroupsMissing
$totalMemberships = $script:ValidationResults.MembershipsCorrect + $script:ValidationResults.MembershipsIncorrect

Write-Host "Users:" -ForegroundColor Cyan
Write-Host "  Found: $($script:ValidationResults.UsersFound) / $totalUsers" -ForegroundColor $(if ($script:ValidationResults.UsersMissing -eq 0) { "Green" } else { "Yellow" })
Write-Host "  Missing: $($script:ValidationResults.UsersMissing)" -ForegroundColor $(if ($script:ValidationResults.UsersMissing -eq 0) { "Green" } else { "Red" })

Write-Host "`nGroups:" -ForegroundColor Cyan
Write-Host "  Found: $($script:ValidationResults.GroupsFound) / $totalGroups" -ForegroundColor $(if ($script:ValidationResults.GroupsMissing -eq 0) { "Green" } else { "Yellow" })
Write-Host "  Missing: $($script:ValidationResults.GroupsMissing)" -ForegroundColor $(if ($script:ValidationResults.GroupsMissing -eq 0) { "Green" } else { "Red" })

Write-Host "`nMemberships:" -ForegroundColor Cyan
Write-Host "  Correct: $($script:ValidationResults.MembershipsCorrect) / $totalMemberships" -ForegroundColor $(if ($script:ValidationResults.MembershipsIncorrect -eq 0) { "Green" } else { "Yellow" })
Write-Host "  Incorrect: $($script:ValidationResults.MembershipsIncorrect)" -ForegroundColor $(if ($script:ValidationResults.MembershipsIncorrect -eq 0) { "Green" } else { "Red" })

if ($script:ValidationResults.Errors.Count -gt 0) {
    Write-Host "`n⚠️  ERRORS FOUND:" -ForegroundColor Red
    foreach ($error in $script:ValidationResults.Errors) {
        Write-Host "  • $error" -ForegroundColor Red
    }
}

$allPassed = ($script:ValidationResults.UsersMissing -eq 0) -and 
             ($script:ValidationResults.GroupsMissing -eq 0) -and 
             ($script:ValidationResults.MembershipsIncorrect -eq 0)

if ($allPassed) {
    Write-Host "`n✓ ALL VALIDATIONS PASSED!" -ForegroundColor Green
    Write-Host "`nNext steps:" -ForegroundColor Yellow
    Write-Host "1. Configure Kerberos encryption for service accounts" -ForegroundColor White
    Write-Host "2. Configure Group Policy Objects (GPOs)" -ForegroundColor White
    Write-Host "3. Add groups to local computer groups" -ForegroundColor White
    Write-Host "4. Configure SQL Server permissions" -ForegroundColor White
    exit 0
} else {
    Write-Host "`n✗ VALIDATION FAILED - Please review errors above" -ForegroundColor Red
    exit 1
}
