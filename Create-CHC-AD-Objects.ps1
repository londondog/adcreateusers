<#
.SYNOPSIS
    Automated creation of Active Directory Users and Groups for Change Healthcare Cardiology

.DESCRIPTION
    This script creates all required AD users and groups for Change Healthcare Cardiology
    based on the Product Specs and Requirements Workbook.

.PARAMETER OUPath
    The Organizational Unit where users and groups will be created (e.g., "OU=CHC,DC=hospital,DC=local")

.PARAMETER PasswordLength
    Length of auto-generated passwords (default: 16)

.PARAMETER ExportPasswords
    If specified, exports passwords to a secure CSV file

.EXAMPLE
    .\Create-CHC-AD-Objects.ps1 -OUPath "OU=CHC,DC=hospital,DC=local" -ExportPasswords

.NOTES
    Requirements:
    - Run with Domain Admin privileges
    - Active Directory PowerShell module must be installed
    - Review and customize default values before running
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [string]$OUPath,
    
    [Parameter(Mandatory=$false)]
    [int]$PasswordLength = 16,
    
    [Parameter(Mandatory=$false)]
    [switch]$ExportPasswords,
    
    [Parameter(Mandatory=$false)]
    [string]$PasswordExportPath = "C:\Temp\CHC_Passwords_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"
)

#Requires -Modules ActiveDirectory
#Requires -RunAsAdministrator

# Function to generate secure passwords
function New-SecurePassword {
    param(
        [int]$Length = 16
    )
    
    # Characters allowed (excluding special chars: & " ' | ~ ` ^ < = @)
    $upperCase = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
    $lowerCase = 'abcdefghijklmnopqrstuvwxyz'
    $numbers = '0123456789'
    $specialAllowed = '!#$%()*+,-./:;?[]_{}'
    
    $allChars = $upperCase + $lowerCase + $numbers + $specialAllowed
    
    # Ensure password has at least one of each type
    $password = @(
        $upperCase[(Get-Random -Maximum $upperCase.Length)]
        $lowerCase[(Get-Random -Maximum $lowerCase.Length)]
        $numbers[(Get-Random -Maximum $numbers.Length)]
        $specialAllowed[(Get-Random -Maximum $specialAllowed.Length)]
    )
    
    # Fill the rest randomly
    for ($i = $password.Count; $i -lt $Length; $i++) {
        $password += $allChars[(Get-Random -Maximum $allChars.Length)]
    }
    
    # Shuffle the password
    $shuffled = ($password | Get-Random -Count $password.Count) -join ''
    
    return $shuffled
}

# Function to create AD user
function New-CHCUser {
    param(
        [string]$Username,
        [string]$Description,
        [string]$UserType,
        [bool]$PasswordNeverExpires = $true,
        [string]$OUPath
    )
    
    try {
        # Check if user already exists
        $existingUser = Get-ADUser -Filter "SamAccountName -eq '$Username'" -ErrorAction SilentlyContinue
        if ($existingUser) {
            Write-Warning "User '$Username' already exists. Skipping..."
            return $null
        }
        
        # Generate password
        $password = New-SecurePassword -Length $PasswordLength
        $securePassword = ConvertTo-SecureString $password -AsPlainText -Force
        
        # Create user
        $userParams = @{
            Name = $Username
            SamAccountName = $Username
            UserPrincipalName = "$Username@$((Get-ADDomain).DNSRoot)"
            DisplayName = $Username
            Description = $Description
            Path = $OUPath
            AccountPassword = $securePassword
            Enabled = $true
            PasswordNeverExpires = $PasswordNeverExpires
            CannotChangePassword = $false
            ChangePasswordAtLogon = $false
        }
        
        New-ADUser @userParams
        Write-Host "✓ Created user: $Username" -ForegroundColor Green
        
        return @{
            Username = $Username
            Password = $password
            UserType = $UserType
        }
        
    } catch {
        Write-Error "Failed to create user '$Username': $_"
        return $null
    }
}

# Function to create AD group
function New-CHCGroup {
    param(
        [string]$GroupName,
        [string]$Description,
        [string]$OUPath,
        [string]$Scope = "Global"
    )
    
    try {
        # Check if group already exists
        $existingGroup = Get-ADGroup -Filter "SamAccountName -eq '$GroupName'" -ErrorAction SilentlyContinue
        if ($existingGroup) {
            Write-Warning "Group '$GroupName' already exists. Skipping..."
            return $false
        }
        
        # Create group
        New-ADGroup -Name $GroupName `
                    -SamAccountName $GroupName `
                    -GroupScope $Scope `
                    -GroupCategory Security `
                    -Description $Description `
                    -Path $OUPath
        
        Write-Host "✓ Created group: $GroupName" -ForegroundColor Green
        return $true
        
    } catch {
        Write-Error "Failed to create group '$GroupName': $_"
        return $false
    }
}

# Function to add user to group
function Add-CHCUserToGroup {
    param(
        [string]$Username,
        [string]$GroupName
    )
    
    try {
        Add-ADGroupMember -Identity $GroupName -Members $Username -ErrorAction Stop
        Write-Host "  ✓ Added $Username to $GroupName" -ForegroundColor Cyan
    } catch {
        Write-Warning "  Failed to add $Username to $GroupName: $_"
    }
}

# Main Script
Write-Host "`n========================================" -ForegroundColor Yellow
Write-Host "Change Healthcare Cardiology AD Setup" -ForegroundColor Yellow
Write-Host "========================================`n" -ForegroundColor Yellow

# Verify OU exists
try {
    Get-ADOrganizationalUnit -Identity $OUPath -ErrorAction Stop | Out-Null
    Write-Host "✓ Target OU verified: $OUPath`n" -ForegroundColor Green
} catch {
    Write-Error "OU Path '$OUPath' not found. Please create it first or verify the path."
    exit 1
}

# Store passwords for export
$passwordList = @()

# ==============================================
# PHASE 1: Create AD Groups
# ==============================================
Write-Host "`nPHASE 1: Creating AD Groups" -ForegroundColor Yellow
Write-Host "============================`n" -ForegroundColor Yellow

$groups = @(
    @{Name="CHC_Admins_Group"; Description="CHC Admin Group - Contains CHC service accounts, member of Local Administrators"},
    @{Name="CHC_Users_Group"; Description="CHC User Group - Contains CHC user accounts, member of Local Users"},
    @{Name="CHC_Web_Group"; Description="CHC Web Group - Contains IIS Application Pool accounts"},
    @{Name="CHC_Hemo_Group"; Description="CHC Hemo Users Group (for CHC 15.0)"},
    @{Name="CHC_SRC_QueryUsers_Group"; Description="CHC Analytics reporting query users"},
    @{Name="CHC_SRC_SimpleUsers_Group"; Description="Optional - for users that only run CHC Analytics reports (Cognos 10.2.2 or lower)"},
    @{Name="CHC_SRC_Administrators_Group"; Description="Cognos reporting administrators (Cognos 10.2.2 or lower)"},
    @{Name="CHC_LogonAsService_Group"; Description="Group for Log On As a Service Permissions"},
    @{Name="CHC_DBA_Group"; Description="Required for SQL accounts - needs SYSADMIN permissions"},
    @{Name="CHC_MMC_RDS_Group"; Description="MMC over Remote Desktop Service solution"},
    @{Name="CHC_SQLServerFileHouseKeepingProxy_Group"; Description="Required for SQL Proxy accounts"},
    @{Name="CHC_SyncTables_Group"; Description="Required for SQL Sync Table accounts"},
    @{Name="CHC_Security_Group"; Description="For identityclients.json file permissions (CHC 14.2 or higher)"},
    @{Name="CHCWebApi"; Description="For EMR user authentication (CHC 14.2 or higher)"}
)

foreach ($group in $groups) {
    New-CHCGroup -GroupName $group.Name -Description $group.Description -OUPath $OUPath
}

# ==============================================
# PHASE 2: Create AD Users
# ==============================================
Write-Host "`n`nPHASE 2: Creating AD Users" -ForegroundColor Yellow
Write-Host "==========================`n" -ForegroundColor Yellow

$users = @(
    @{Username="CHCservice"; Description="CHC default service account for background services and installations"; UserType="Service"},
    @{Username="CHCadmin"; Description="CHC administrative account for remote connections"; UserType="Administrative"},
    @{Username="CHCsetup"; Description="Installation/upgrade user for hardened systems - Windows Admin + SQL sysadmin"; UserType="Administrative"},
    @{Username="CHCel"; Description="ELI Link SQL user account (for ELI Link 5.1.2)"; UserType="Administrative"},
    @{Username="CHChemo"; Description="Account for login on Hemo stations"; UserType="Shared"},
    @{Username="CHCsqlSyncTableUser"; Description="Dedicated user for DB hardening"; UserType="Service"},
    @{Username="CHCDpool"; Description="IIS Cardiology Web application pool account (CHC 14.1+)"; UserType="System"},
    @{Username="CHCRpool"; Description="IIS MCREPORTING application pool account (CHC 14.1+)"; UserType="System"},
    @{Username="CHCuser"; Description="Account for login on client stations"; UserType="Shared"},
    @{Username="Cogadmin"; Description="CHC Analytics Administrator"; UserType="Shared"},
    @{Username="CHCcrn"; Description="IBM Cognos 11 Service account for hardened systems"; UserType="Service"},
    @{Username="CHCsqlservice"; Description="Dedicated log on user for SQL Server service"; UserType="Service"},
    @{Username="CHCsqlagent"; Description="Dedicated log on user for SQL Server Agent service"; UserType="Service"},
    @{Username="CHCsqladmin"; Description="SQL Administrator - SysAdmin permissions on SQL, no OS permissions"; UserType="Interactive"},
    @{Username="CHCsqlproxy"; Description="SQL Proxy account for File Housekeeping Job (CmdExec)"; UserType="Service"},
    @{Username="CHCStation"; Description="Product configuration and software update (CHC 15.1+)"; UserType="Service"},
    @{Username="CHCSSH"; Description="SSH connection between Cardiology and POU Systems (CHC 15.1 SP1+)"; UserType="Service"},
    @{Username="CHCPOU"; Description="SSH connection between POU and Cardiology Systems (CHC 15.1 SP1+)"; UserType="Service"}
)

foreach ($user in $users) {
    $result = New-CHCUser -Username $user.Username `
                          -Description $user.Description `
                          -UserType $user.UserType `
                          -PasswordNeverExpires $true `
                          -OUPath $OUPath
    
    if ($result) {
        $passwordList += $result
    }
}

# ==============================================
# PHASE 3: Configure Group Memberships
# ==============================================
Write-Host "`n`nPHASE 3: Configuring Group Memberships" -ForegroundColor Yellow
Write-Host "=======================================`n" -ForegroundColor Yellow

# CHC_Admins_Group members
Write-Host "Configuring CHC_Admins_Group..." -ForegroundColor Cyan
$adminMembers = @("CHCservice", "CHCadmin", "CHCsetup", "CHCsqlagent", "CHCcrn")
foreach ($member in $adminMembers) {
    Add-CHCUserToGroup -Username $member -GroupName "CHC_Admins_Group"
}

# CHC_Users_Group members
Write-Host "`nConfiguring CHC_Users_Group..." -ForegroundColor Cyan
$userMembers = @("CHCsqlSyncTableUser", "CHCuser")
foreach ($member in $userMembers) {
    Add-CHCUserToGroup -Username $member -GroupName "CHC_Users_Group"
}

# CHC_Web_Group members
Write-Host "`nConfiguring CHC_Web_Group..." -ForegroundColor Cyan
$webMembers = @("CHCDpool", "CHCRpool")
foreach ($member in $webMembers) {
    Add-CHCUserToGroup -Username $member -GroupName "CHC_Web_Group"
}

# CHC_Hemo_Group members
Write-Host "`nConfiguring CHC_Hemo_Group..." -ForegroundColor Cyan
Add-CHCUserToGroup -Username "CHChemo" -GroupName "CHC_Hemo_Group"

# CHC_SRC_Administrators_Group members
Write-Host "`nConfiguring CHC_SRC_Administrators_Group..." -ForegroundColor Cyan
Add-CHCUserToGroup -Username "Cogadmin" -GroupName "CHC_SRC_Administrators_Group"

# CHC_LogonAsService_Group members
Write-Host "`nConfiguring CHC_LogonAsService_Group..." -ForegroundColor Cyan
$serviceMembers = @("CHCservice", "CHCcrn", "CHCsqlservice", "CHCStation", "CHCsqlagent")
foreach ($member in $serviceMembers) {
    Add-CHCUserToGroup -Username $member -GroupName "CHC_LogonAsService_Group"
}

# CHC_DBA_Group members
Write-Host "`nConfiguring CHC_DBA_Group..." -ForegroundColor Cyan
$dbaMembers = @("CHCsqladmin", "CHCsqlagent", "CHCsetup")
foreach ($member in $dbaMembers) {
    Add-CHCUserToGroup -Username $member -GroupName "CHC_DBA_Group"
}

# CHC_SQLServerFileHouseKeepingProxy_Group members
Write-Host "`nConfiguring CHC_SQLServerFileHouseKeepingProxy_Group..." -ForegroundColor Cyan
Add-CHCUserToGroup -Username "CHCsqlproxy" -GroupName "CHC_SQLServerFileHouseKeepingProxy_Group"

# CHC_SyncTables_Group members
Write-Host "`nConfiguring CHC_SyncTables_Group..." -ForegroundColor Cyan
$syncMembers = @("CHCservice", "CHCsqlSyncTableUser")
foreach ($member in $syncMembers) {
    Add-CHCUserToGroup -Username $member -GroupName "CHC_SyncTables_Group"
}

# CHC_Security_Group members
Write-Host "`nConfiguring CHC_Security_Group..." -ForegroundColor Cyan
$securityMembers = @("CHC_Admins_Group", "CHCDpool", "CHCRpool", "CHCsqlSyncTableUser")
foreach ($member in $securityMembers) {
    try {
        Add-ADGroupMember -Identity "CHC_Security_Group" -Members $member -ErrorAction Stop
        Write-Host "  ✓ Added $member to CHC_Security_Group" -ForegroundColor Cyan
    } catch {
        Write-Warning "  Failed to add $member to CHC_Security_Group: $_"
    }
}

# ==============================================
# PHASE 4: Export Passwords (if requested)
# ==============================================
if ($ExportPasswords -and $passwordList.Count -gt 0) {
    Write-Host "`n`nPHASE 4: Exporting Passwords" -ForegroundColor Yellow
    Write-Host "============================`n" -ForegroundColor Yellow
    
    try {
        # Ensure directory exists
        $exportDir = Split-Path $PasswordExportPath -Parent
        if (-not (Test-Path $exportDir)) {
            New-Item -ItemType Directory -Path $exportDir -Force | Out-Null
        }
        
        $passwordList | Export-Csv -Path $PasswordExportPath -NoTypeInformation -Encoding UTF8
        
        # Secure the file
        $acl = Get-Acl $PasswordExportPath
        $acl.SetAccessRuleProtection($true, $false)
        $acl.Access | ForEach-Object { $acl.RemoveAccessRule($_) | Out-Null }
        $adminRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
            [System.Security.Principal.WindowsIdentity]::GetCurrent().Name,
            "FullControl",
            "Allow"
        )
        $acl.AddAccessRule($adminRule)
        Set-Acl $PasswordExportPath $acl
        
        Write-Host "✓ Passwords exported to: $PasswordExportPath" -ForegroundColor Green
        Write-Host "  File has been secured with permissions for current user only" -ForegroundColor Yellow
    } catch {
        Write-Error "Failed to export passwords: $_"
    }
}

# ==============================================
# Summary
# ==============================================
Write-Host "`n`n========================================" -ForegroundColor Yellow
Write-Host "Setup Complete!" -ForegroundColor Yellow
Write-Host "========================================`n" -ForegroundColor Yellow

Write-Host "Summary:" -ForegroundColor Cyan
Write-Host "  Groups Created: $($groups.Count)" -ForegroundColor White
Write-Host "  Users Created: $($users.Count)" -ForegroundColor White
if ($ExportPasswords) {
    Write-Host "  Passwords Exported: $PasswordExportPath" -ForegroundColor White
}

Write-Host "`n⚠️  IMPORTANT NEXT STEPS:" -ForegroundColor Yellow
Write-Host "1. Configure Kerberos AES encryption for: CHCcrn, CHCsqlservice, CHCsqlagent" -ForegroundColor White
Write-Host "2. Add CHC_Admins_Group to Local Administrators on all CHC servers/workstations" -ForegroundColor White
Write-Host "3. Add CHC_Users_Group to Local Users on all CHC workstations" -ForegroundColor White
Write-Host "4. Add CHC_Web_Group to Local Users on web servers" -ForegroundColor White
Write-Host "5. Configure Local GPO for CHCcrn (Log on as batch job, service, impersonate client)" -ForegroundColor White
Write-Host "6. Configure Local GPO for CHCStation (Log on as a service)" -ForegroundColor White
Write-Host "7. Grant SYSADMIN permissions to CHC_DBA_Group in SQL Server" -ForegroundColor White
Write-Host "8. Remove Domain Users from Local Users group on CHC systems" -ForegroundColor White
Write-Host "9. Store passwords securely and distribute to authorized personnel only" -ForegroundColor White
Write-Host "`n✓ Script execution completed successfully`n" -ForegroundColor Green
