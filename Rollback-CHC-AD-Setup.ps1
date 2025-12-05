<#
.SYNOPSIS
    Rollback script for Change Healthcare Cardiology AD setup

.DESCRIPTION
    This script removes all AD users and groups created by Create-CHC-AD-Objects.ps1
    Use this if you need to start over or clean up a test environment.

.PARAMETER OUPath
    The Organizational Unit where objects were created

.PARAMETER WhatIf
    Shows what would be deleted without actually deleting

.PARAMETER Force
    Skip confirmation prompts

.EXAMPLE
    .\Rollback-CHC-AD-Setup.ps1 -OUPath "OU=CHC,DC=hospital,DC=local" -WhatIf
    
.EXAMPLE
    .\Rollback-CHC-AD-Setup.ps1 -OUPath "OU=CHC,DC=hospital,DC=local" -Force

.NOTES
    WARNING: This will permanently delete users and groups!
    Use with extreme caution in production environments.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [string]$OUPath,
    
    [Parameter(Mandatory=$false)]
    [switch]$WhatIf,
    
    [Parameter(Mandatory=$false)]
    [switch]$Force
)

#Requires -Modules ActiveDirectory
#Requires -RunAsAdministrator

$script:RollbackResults = @{
    UsersRemoved = 0
    UsersFailed = 0
    GroupsRemoved = 0
    GroupsFailed = 0
    Errors = @()
}

# Define users to remove
$usersToRemove = @(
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

# Define groups to remove
$groupsToRemove = @(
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

function Remove-CHCUser {
    param(
        [string]$Username
    )
    
    try {
        $user = Get-ADUser -Filter "SamAccountName -eq '$Username'" -ErrorAction SilentlyContinue
        
        if (-not $user) {
            Write-Host "  User '$Username' not found (already removed or never existed)" -ForegroundColor Gray
            return
        }
        
        if ($WhatIf) {
            Write-Host "  [WHATIF] Would remove user: $Username" -ForegroundColor Yellow
            return
        }
        
        Remove-ADUser -Identity $Username -Confirm:$false -ErrorAction Stop
        Write-Host "  ✓ Removed user: $Username" -ForegroundColor Green
        $script:RollbackResults.UsersRemoved++
        
    } catch {
        Write-Error "  Failed to remove user '$Username': $_"
        $script:RollbackResults.UsersFailed++
        $script:RollbackResults.Errors += "User '$Username': $_"
    }
}

function Remove-CHCGroup {
    param(
        [string]$GroupName
    )
    
    try {
        $group = Get-ADGroup -Filter "SamAccountName -eq '$GroupName'" -ErrorAction SilentlyContinue
        
        if (-not $group) {
            Write-Host "  Group '$GroupName' not found (already removed or never existed)" -ForegroundColor Gray
            return
        }
        
        if ($WhatIf) {
            Write-Host "  [WHATIF] Would remove group: $GroupName" -ForegroundColor Yellow
            return
        }
        
        Remove-ADGroup -Identity $GroupName -Confirm:$false -ErrorAction Stop
        Write-Host "  ✓ Removed group: $GroupName" -ForegroundColor Green
        $script:RollbackResults.GroupsRemoved++
        
    } catch {
        Write-Error "  Failed to remove group '$GroupName': $_"
        $script:RollbackResults.GroupsFailed++
        $script:RollbackResults.Errors += "Group '$GroupName': $_"
    }
}

# Main Script
Write-Host "`n========================================" -ForegroundColor Red
Write-Host "CHC AD Setup ROLLBACK" -ForegroundColor Red
Write-Host "========================================`n" -ForegroundColor Red

if ($WhatIf) {
    Write-Host "⚠️  WHATIF MODE - No changes will be made`n" -ForegroundColor Yellow
} else {
    Write-Host "⚠️  WARNING: This will permanently delete AD objects!`n" -ForegroundColor Red
}

Write-Host "Target OU: $OUPath`n" -ForegroundColor Cyan
Write-Host "Objects to be removed:" -ForegroundColor Cyan
Write-Host "  - $($usersToRemove.Count) users" -ForegroundColor White
Write-Host "  - $($groupsToRemove.Count) groups`n" -ForegroundColor White

# Confirmation
if (-not $Force -and -not $WhatIf) {
    Write-Host "This action cannot be undone!" -ForegroundColor Red
    $confirmation = Read-Host "Type 'DELETE' to confirm rollback"
    
    if ($confirmation -ne 'DELETE') {
        Write-Host "`n✗ Rollback cancelled" -ForegroundColor Yellow
        exit 0
    }
}

# ==============================================
# PHASE 1: Remove Users
# ==============================================
Write-Host "`nPHASE 1: Removing Users" -ForegroundColor Yellow
Write-Host "=======================`n" -ForegroundColor Yellow

foreach ($user in $usersToRemove) {
    Remove-CHCUser -Username $user
}

# ==============================================
# PHASE 2: Remove Groups
# ==============================================
Write-Host "`n`nPHASE 2: Removing Groups" -ForegroundColor Yellow
Write-Host "========================`n" -ForegroundColor Yellow

foreach ($group in $groupsToRemove) {
    Remove-CHCGroup -GroupName $group
}

# ==============================================
# Summary
# ==============================================
Write-Host "`n`n========================================" -ForegroundColor Yellow
Write-Host "Rollback Summary" -ForegroundColor Yellow
Write-Host "========================================`n" -ForegroundColor Yellow

if ($WhatIf) {
    Write-Host "WHATIF mode - no changes were made`n" -ForegroundColor Yellow
} else {
    Write-Host "Users:" -ForegroundColor Cyan
    Write-Host "  Removed: $($script:RollbackResults.UsersRemoved)" -ForegroundColor $(if ($script:RollbackResults.UsersFailed -eq 0) { "Green" } else { "Yellow" })
    Write-Host "  Failed: $($script:RollbackResults.UsersFailed)" -ForegroundColor $(if ($script:RollbackResults.UsersFailed -eq 0) { "Green" } else { "Red" })
    
    Write-Host "`nGroups:" -ForegroundColor Cyan
    Write-Host "  Removed: $($script:RollbackResults.GroupsRemoved)" -ForegroundColor $(if ($script:RollbackResults.GroupsFailed -eq 0) { "Green" } else { "Yellow" })
    Write-Host "  Failed: $($script:RollbackResults.GroupsFailed)" -ForegroundColor $(if ($script:RollbackResults.GroupsFailed -eq 0) { "Green" } else { "Red" })
    
    if ($script:RollbackResults.Errors.Count -gt 0) {
        Write-Host "`n⚠️  ERRORS:" -ForegroundColor Red
        foreach ($error in $script:RollbackResults.Errors) {
            Write-Host "  • $error" -ForegroundColor Red
        }
    }
    
    $totalSuccess = $script:RollbackResults.UsersRemoved + $script:RollbackResults.GroupsRemoved
    $totalFailed = $script:RollbackResults.UsersFailed + $script:RollbackResults.GroupsFailed
    
    if ($totalFailed -eq 0) {
        Write-Host "`n✓ Rollback completed successfully" -ForegroundColor Green
    } else {
        Write-Host "`n⚠️  Rollback completed with errors" -ForegroundColor Yellow
        Write-Host "Review errors above and manually address any failed deletions" -ForegroundColor Yellow
    }
}

Write-Host "`n"
