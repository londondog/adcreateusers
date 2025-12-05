# Change Healthcare Cardiology - Active Directory Automation Guide

## Overview

This package contains PowerShell scripts to automate the creation and validation of Active Directory users and groups required for Change Healthcare Cardiology deployment.

## Package Contents

1. **Create-CHC-AD-Objects.ps1** - Main automation script
2. **Validate-CHC-AD-Setup.ps1** - Validation script
3. **README.md** - This documentation file

## Prerequisites

### System Requirements
- Windows Server with Active Directory Domain Services
- PowerShell 5.1 or later
- Active Directory PowerShell module installed
- Domain Admin privileges

### Before You Begin
1. Create an Organizational Unit (OU) for CHC objects (e.g., `OU=CHC,DC=hospital,DC=local`)
2. Ensure you have proper backup procedures in place
3. Review your organization's password policies
4. Verify network connectivity to domain controllers

## Quick Start

### Step 1: Create AD Objects

```powershell
# Basic usage
.\Create-CHC-AD-Objects.ps1 -OUPath "OU=CHC,DC=hospital,DC=local"

# With password export
.\Create-CHC-AD-Objects.ps1 -OUPath "OU=CHC,DC=hospital,DC=local" -ExportPasswords

# Custom password length
.\Create-CHC-AD-Objects.ps1 -OUPath "OU=CHC,DC=hospital,DC=local" -PasswordLength 20 -ExportPasswords
```

### Step 2: Validate Setup

```powershell
.\Validate-CHC-AD-Setup.ps1 -OUPath "OU=CHC,DC=hospital,DC=local"
```

## What Gets Created

### AD Users (18 accounts)

| Username | Type | Purpose |
|----------|------|---------|
| CHCservice | Service | Background services and installations |
| CHCadmin | Administrative | Remote connections by CHC personnel |
| CHCsetup | Administrative | Installations in hardened systems |
| CHCel | Administrative | ELI Link SQL user |
| CHChemo | Shared | Hemo station logins |
| CHCsqlSyncTableUser | Service | Database hardening |
| CHCDpool | System | IIS Cardiology Web app pool |
| CHCRpool | System | IIS MCREPORTING app pool |
| CHCuser | Shared | Client station logins |
| Cogadmin | Shared | Analytics administrator |
| CHCcrn | Service | IBM Cognos 11 service |
| CHCsqlservice | Service | SQL Server service |
| CHCsqlagent | Service | SQL Server Agent service |
| CHCsqladmin | Interactive | SQL administrator |
| CHCsqlproxy | Service | SQL file housekeeping proxy |
| CHCStation | Service | Product configuration (CHC 15.1+) |
| CHCSSH | Service | SSH tunnel (CHC 15.1 SP1+) |
| CHCPOU | Service | SSH tunnel (CHC 15.1 SP1+) |

### AD Groups (14 groups)

| Group Name | Purpose |
|------------|---------|
| CHC_Admins_Group | Service accounts - Local Administrators |
| CHC_Users_Group | User accounts - Local Users |
| CHC_Web_Group | IIS application pool accounts |
| CHC_Hemo_Group | Hemo users (CHC 15.0) |
| CHC_SRC_QueryUsers_Group | Analytics query users |
| CHC_SRC_SimpleUsers_Group | Analytics simple users (Cognos 10.2.2-) |
| CHC_SRC_Administrators_Group | Analytics administrators (Cognos 10.2.2-) |
| CHC_LogonAsService_Group | Service logon permissions |
| CHC_DBA_Group | SQL accounts with SYSADMIN |
| CHC_MMC_RDS_Group | MMC over RDS solution |
| CHC_SQLServerFileHouseKeepingProxy_Group | SQL proxy accounts |
| CHC_SyncTables_Group | SQL sync table accounts |
| CHC_Security_Group | identityclients.json permissions |
| CHCWebApi | EMR user authentication (CHC 14.2+) |

### Group Memberships

The script automatically configures the following memberships:

**CHC_Admins_Group:**
- CHCservice
- CHCadmin
- CHCsetup
- CHCsqlagent
- CHCcrn

**CHC_Users_Group:**
- CHCsqlSyncTableUser
- CHCuser

**CHC_Web_Group:**
- CHCDpool
- CHCRpool

**CHC_Hemo_Group:**
- CHChemo

**CHC_SRC_Administrators_Group:**
- Cogadmin

**CHC_LogonAsService_Group:**
- CHCservice
- CHCcrn
- CHCsqlservice
- CHCStation
- CHCsqlagent

**CHC_DBA_Group:**
- CHCsqladmin
- CHCsqlagent
- CHCsetup

**CHC_SQLServerFileHouseKeepingProxy_Group:**
- CHCsqlproxy

**CHC_SyncTables_Group:**
- CHCservice
- CHCsqlSyncTableUser

**CHC_Security_Group:**
- CHC_Admins_Group
- CHCDpool
- CHCRpool
- CHCsqlSyncTableUser

## Password Management

### Auto-Generated Passwords

The script generates secure passwords with:
- 16 characters (default, configurable)
- Mix of uppercase, lowercase, numbers, and special characters
- Excludes prohibited characters: `& " ' | ~ ` ^ < = @`

### Password Export

When using `-ExportPasswords` switch:
- Creates a CSV file with all generated passwords
- File is secured with permissions for current user only
- Store this file securely (password vault, encrypted storage)
- Default location: `C:\Temp\CHC_Passwords_YYYYMMDD_HHmmss.csv`

### Special Password Requirements

**CHCsqlproxy**: Password MUST NOT contain the `=` (equal) character, or DB hardening scripts will fail.

## Post-Creation Configuration

### 1. Configure Kerberos Encryption

For the following accounts, enable Kerberos AES encryption:
- CHCcrn
- CHCsqlservice
- CHCsqlagent

**Steps:**
1. Open Active Directory Users and Computers
2. For each user → Properties → Account tab
3. Check these options:
   - "This account supports Kerberos AES 128 bit encryption"
   - "This account supports Kerberos AES 256 bit encryption"

### 2. Configure Local Group Memberships

**On all CHC servers and workstations:**
- Add `CHC_Admins_Group` to Local Administrators group

**On all CHC workstations:**
- Add `CHC_Users_Group` to Local Users group
- Remove `Domain Users` from Local Users group

**On web servers:**
- Add `CHC_Web_Group` to Local Users group

### 3. Configure Group Policy Objects (GPO)

**For CHCcrn** (Web Server):
```
Computer Configuration → Windows Settings → Security Settings → 
Local Policies → User Rights Assignment
```
Add CHCcrn to:
- Log on as a batch job
- Log on as a service
- Impersonate a client after authentication

**For CHCStation** (Servers/Stations):
```
Computer Configuration → Windows Settings → Security Settings → 
Local Policies → User Rights Assignment
```
Add CHCStation to:
- Log on as a service

### 4. Configure SQL Server Permissions

**Grant SYSADMIN role to CHC_DBA_Group:**
1. Open SQL Server Management Studio
2. Security → Logins → Right-click CHC_DBA_Group → Properties
3. Server Roles → Check "sysadmin"

### 5. Configure SQL Server Services

**SQL Server Service:**
- Set to run as: `CHCsqlservice`

**SQL Server Agent Service:**
- Set to run as: `CHCsqlagent`

## Troubleshooting

### Common Issues

**Issue: "Cannot find OU Path"**
- Verify the OU exists: `Get-ADOrganizationalUnit -Filter * | Select DistinguishedName`
- Check for typos in the path

**Issue: "Access Denied"**
- Ensure you're running PowerShell as Administrator
- Verify you have Domain Admin privileges
- Check domain controller connectivity

**Issue: "Module not found"**
- Install AD PowerShell: `Install-WindowsFeature RSAT-AD-PowerShell`
- Or: Add via Settings → Optional Features → RSAT: Active Directory

**Issue: "User already exists"**
- Script will skip existing users and continue
- Use validation script to check configuration
- Manually delete users if recreating: `Remove-ADUser -Identity username`

**Issue: "Password doesn't meet complexity requirements"**
- Increase `-PasswordLength` parameter
- Review domain password policy

### Validation Failures

If validation script reports issues:

1. **Missing users/groups**: Re-run creation script
2. **Incorrect memberships**: Manually add using:
   ```powershell
   Add-ADGroupMember -Identity GroupName -Members Username
   ```
3. **PasswordNeverExpires not set**:
   ```powershell
   Set-ADUser -Identity Username -PasswordNeverExpires $true
   ```

## Security Best Practices

1. **Password Storage**
   - Store exported passwords in enterprise password vault
   - Delete CSV file after importing to vault
   - Never email passwords

2. **Account Monitoring**
   - Enable audit logging for privileged accounts
   - Monitor failed login attempts
   - Regular password rotation (except service accounts per CHC requirements)

3. **Least Privilege**
   - Review group memberships regularly
   - Remove unnecessary administrative access
   - Document any changes

4. **Service Accounts**
   - Use separate service accounts per service
   - Never use interactive login for service accounts
   - Monitor for unusual activity

## Customization

### Modifying User/Group Names

The script can be customized if your organization requires different naming:

```powershell
# Example: Change prefix from CHC to MED
$users = @(
    @{Username="MEDservice"; Description="..."; UserType="Service"},
    # ... continue pattern
)
```

### Adding Custom Groups

To add additional groups:

```powershell
$customGroups = @(
    @{Name="CHC_Custom_Group"; Description="Custom group for..."}
)
$groups += $customGroups
```

## Version Requirements by CHC Version

### Change Healthcare Cardiology 14.1+
- CHCDpool, CHCRpool required
- CHC_Web_Group required

### Change Healthcare Cardiology 14.2+
- CHC_Security_Group required
- CHCWebApi group required

### Change Healthcare Cardiology 15.0
- CHC_Hemo_Group required

### Change Healthcare Cardiology 15.1+
- CHCStation required

### Change Healthcare Cardiology 15.1 SP1+
- CHCSSH, CHCPOU required

### Cognos 10.2.2 or lower
- CHC_SRC_SimpleUsers_Group required
- CHC_SRC_Administrators_Group required

## Support and Documentation

### Related Documentation
- Change Healthcare Cardiology IT Admin Guide
- Product Specs and Requirements Workbook
- SQL Server hardening guide

### Logging

The scripts output detailed logging to console. To capture:

```powershell
.\Create-CHC-AD-Objects.ps1 -OUPath "..." | Tee-Object -FilePath "CHC-AD-Setup-Log.txt"
```

## License and Disclaimer

These scripts are provided as automation tools for Change Healthcare Cardiology deployment. 

**Disclaimer:**
- Test in non-production environment first
- Ensure proper backups are in place
- Verify compliance with organizational policies
- Review and understand all actions before execution

## Change Log

**Version 1.0**
- Initial release
- Automated creation of 18 users and 14 groups
- Automated group membership configuration
- Password generation and export
- Validation script
- Comprehensive documentation

---

**Last Updated:** 2024
**Document Version:** 1.0
