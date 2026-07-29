# MECM SUP / WSUS Health Check Script Documentation

## Overview

This SQL script performs a read-only health assessment of a Microsoft Configuration Manager Software Update Point (SUP) and the associated WSUS SUSDB database.

The script is intended to provide a quick operational view of:

- WSUS database health
- Software update catalog health
- KB5121986 detectoid exposure
- Database growth and capacity usage
- Index fragmentation and statistics health
- Synchronization visibility
- Active SQL activity affecting SUSDB performance

The script does not modify data, perform cleanup actions, decline updates, reindex databases, or change Configuration Manager settings.

This script was generated with the assistance of AI and was reviewed and verified by Pablo A.

---

## Assessment Areas

### 1. SQL Server and Database Information

Collects general information about the SQL instance and SUSDB database, including:

- SQL Server name
- SQL version and edition
- Database status
- Recovery model
- Database updateability status
- Assessment execution timestamp

Purpose:

- Validate the database being assessed.
- Document the environment during troubleshooting.
- Provide baseline information for support cases.

---

### 2. WSUS Configuration Validation

Reviews the WSUS configuration value:

- MaxXMLPerRequest

Purpose:

- Identify non-default WSUS XML response limits.
- Verify temporary KB5121986 mitigation settings.
- Confirm whether the environment has been returned to its default configuration after remediation.

---

### 3. WSUS Catalog Health Assessment

Retrieves software update catalog statistics, including:

- Total updates
- Active updates
- Superseded updates
- Superseded updates not yet declined
- Declined updates
- Superseded and declined updates
- Updates considered obsolete and eligible for cleanup

Purpose:

- Measure overall WSUS catalog health.
- Identify excessive metadata accumulation.
- Determine whether maintenance activities may be required.

---

### 4. KB5121986 Detectoid Validation

Searches SUSDB for the test detectoids associated with the WSUS synchronization issue documented in KB5121986.

Purpose:

- Determine whether affected detectoids remain in the WSUS catalog.
- Validate remediation efforts.
- Confirm cleanup success after execution of the Microsoft cleanup process.

Output includes:

- Total affected detectoid count
- Detectoid identification information
- Detectoid titles

---

### 5. Detectoid Sample Reporting

Provides a sample listing of detected KB5121986-related objects.

Purpose:

- Allow administrators to review affected records.
- Validate that results match Microsoft's documented detectoid pattern.
- Assist troubleshooting and remediation validation.

---

### 6. Database Capacity Assessment

Reports SQL database file information including:

- Data files
- Log files
- Allocated space
- Used space
- Free space
- Auto-growth settings

Purpose:

- Identify storage capacity issues.
- Detect abnormal database growth.
- Review growth configurations that may impact performance.

---

### 7. SUSDB Table Size Analysis

Identifies the largest tables in SUSDB.

Metrics reported include:

- Table name
- Schema name
- Row counts
- Reserved space
- Used space

Purpose:

- Understand metadata growth.
- Identify tables consuming the largest amount of storage.
- Support database capacity planning.

---

### 8. Index Fragmentation Assessment

Reviews SQL index fragmentation levels.

Purpose:

- Identify indexes that may benefit from maintenance.
- Highlight potential performance degradation.
- Support WSUS database optimization activities.

Metrics include:

- Fragmentation percentage
- Page counts
- Index names
- Table names

---

### 9. SQL Statistics Health Assessment

Evaluates database statistics age and modification activity.

Purpose:

- Identify outdated statistics.
- Determine whether statistics maintenance may be required.
- Assist with SQL performance troubleshooting.

Metrics include:

- Last update date
- Rows sampled
- Modification counts

---

### 10. WSUS Synchronization Information

Attempts to retrieve synchronization information when the WSUS synchronization view exists in the database schema.

Purpose:

- Provide visibility into recent synchronization activity.
- Support software update synchronization troubleshooting.
- Correlate database health with synchronization performance.

If the synchronization view is unavailable, the script generates an informational message and administrators should review:

- WSyncMgr.log
- WCM.log
- WSUS synchronization history

---

### 11. Active SQL Request Analysis

Displays currently executing SQL requests running against SUSDB.

Purpose:

- Identify long-running SQL operations.
- Detect blocking activity.
- Troubleshoot database performance issues.
- Investigate maintenance-related resource utilization.

Metrics include:

- Session ID
- Command type
- Wait information
- CPU utilization
- Duration
- Reads and writes
- Active SQL statement text

---

## Typical Use Cases

This script is commonly used for:

- WSUS performance troubleshooting
- MECM Software Update Point troubleshooting
- KB5121986 validation and remediation checks
- SUSDB capacity reviews
- Pre-maintenance assessments
- Post-maintenance validation
- Health checks before upgrade activities
- Reactive troubleshooting during synchronization failures

---

## Operational Notes

- The script is read-only.
- No data is modified.
- No updates are declined.
- No records are deleted.
- No indexes are rebuilt.
- No Configuration Manager settings are changed.
- Results should be captured before and after remediation activities for comparison.

---

## Related MECM Logs for Validation

Database health should be correlated with the following Configuration Manager logs:

- WSyncMgr.log
- WCM.log
- SUPSetup.log
- SMS_WSUS_SYNC_MANAGER component status
- SMS_WSUS_CONFIGURATION_MANAGER component status

Reviewing both SQL results and MECM logs provides a more complete understanding of Software Update Point health.

