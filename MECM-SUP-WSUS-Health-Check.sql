USE [SUSDB];
GO

SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

DECLARE @RunTime datetime2(0) = SYSDATETIME();
DECLARE @DetectoidPattern nvarchar(256) = N'Product Detectoid for ProductName TestProduct%';

PRINT REPLICATE('=', 78);
PRINT 'Advanced MECM SUP / WSUS SUSDB Health Check';
PRINT CONCAT('Started: ', CONVERT(varchar(19), @RunTime, 120));
PRINT REPLICATE('=', 78);

/* 1. Database and SQL instance identity */
SELECT
    @RunTime AS AssessmentTime,
    @@SERVERNAME AS SqlServerName,
    DB_NAME() AS DatabaseName,
    CAST(SERVERPROPERTY('Edition') AS nvarchar(128)) AS SqlEdition,
    CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(128)) AS SqlProductVersion,
    CAST(SERVERPROPERTY('ProductLevel') AS nvarchar(128)) AS SqlProductLevel,
    CAST(DATABASEPROPERTYEX(DB_NAME(), 'Status') AS nvarchar(60)) AS DatabaseStatus,
    CAST(DATABASEPROPERTYEX(DB_NAME(), 'Recovery') AS nvarchar(60)) AS RecoveryModel,
    CAST(DATABASEPROPERTYEX(DB_NAME(), 'Updateability') AS nvarchar(60)) AS Updateability;

/* 2. WSUS configuration */
SELECT
    MaxXMLPerRequest,
    CASE
        WHEN MaxXMLPerRequest = 0 THEN 'Unlimited: expected temporarily during KB5121986 recovery'
        WHEN MaxXMLPerRequest = 5242880 THEN 'Default 5 MB value'
        ELSE 'Non-default value: review configuration'
    END AS MaxXMLAssessment
FROM dbo.tbConfigurationC;

/* 3. Microsoft-documented WSUS catalog counts */
DECLARE @ObsoleteUpdates TABLE (LocalUpdateID int);

BEGIN TRY
    INSERT INTO @ObsoleteUpdates
    EXEC dbo.spGetObsoleteUpdatesToCleanup;
END TRY
BEGIN CATCH
    PRINT CONCAT('Unable to execute spGetObsoleteUpdatesToCleanup: ', ERROR_MESSAGE());
END CATCH;

SELECT
    COUNT_BIG(*) AS TotalUpdates,
    SUM(CASE WHEN Declined = 0 THEN CONVERT(bigint, 1) ELSE CONVERT(bigint, 0) END) AS LiveUpdates,
    SUM(CASE WHEN IsSuperseded = 1 THEN CONVERT(bigint, 1) ELSE CONVERT(bigint, 0) END) AS SupersededUpdates,
    SUM(CASE WHEN IsSuperseded = 1 AND Declined = 0 THEN CONVERT(bigint, 1) ELSE CONVERT(bigint, 0) END) AS SupersededNotDeclined,
    SUM(CASE WHEN Declined = 1 THEN CONVERT(bigint, 1) ELSE CONVERT(bigint, 0) END) AS DeclinedUpdates,
    SUM(CASE WHEN IsSuperseded = 1 AND Declined = 1 THEN CONVERT(bigint, 1) ELSE CONVERT(bigint, 0) END) AS SupersededAndDeclined,
    (SELECT COUNT_BIG(*) FROM @ObsoleteUpdates) AS ObsoleteUpdatesEligibleForCleanup
FROM dbo.vwMinimalUpdate;

/* 4. KB5121986 detectoid count */
;WITH AffectedDetectoids AS
(
    SELECT DISTINCT
        u.UpdateID,
        u.LocalUpdateID,
        r.RevisionID,
        tlp.Title
    FROM dbo.tbUpdate AS u
    INNER JOIN dbo.tbRevision AS r
        ON r.LocalUpdateID = u.LocalUpdateID
       AND r.IsLatestRevision = 1
    INNER JOIN dbo.tbProperty AS p
        ON p.RevisionID = r.RevisionID
    INNER JOIN dbo.tbLocalizedPropertyForRevision AS lpr
        ON lpr.RevisionID = r.RevisionID
    INNER JOIN dbo.tbLocalizedProperty AS tlp
        ON tlp.LocalizedPropertyID = lpr.LocalizedPropertyID
    WHERE p.UpdateType = 'Detectoid'
      AND lpr.LanguageID = p.DefaultPropertiesLanguageID
      AND tlp.Title LIKE @DetectoidPattern
)
SELECT COUNT_BIG(*) AS KB5121986AffectedDetectoidCount
FROM AffectedDetectoids;

/* 5. KB5121986 sample list, limited to 200 rows */
;WITH AffectedDetectoids AS
(
    SELECT DISTINCT
        u.UpdateID,
        u.LocalUpdateID,
        r.RevisionID,
        tlp.Title
    FROM dbo.tbUpdate AS u
    INNER JOIN dbo.tbRevision AS r
        ON r.LocalUpdateID = u.LocalUpdateID
       AND r.IsLatestRevision = 1
    INNER JOIN dbo.tbProperty AS p
        ON p.RevisionID = r.RevisionID
    INNER JOIN dbo.tbLocalizedPropertyForRevision AS lpr
        ON lpr.RevisionID = r.RevisionID
    INNER JOIN dbo.tbLocalizedProperty AS tlp
        ON tlp.LocalizedPropertyID = lpr.LocalizedPropertyID
    WHERE p.UpdateType = 'Detectoid'
      AND lpr.LanguageID = p.DefaultPropertiesLanguageID
      AND tlp.Title LIKE @DetectoidPattern
)
SELECT TOP (200)
    UpdateID,
    LocalUpdateID,
    RevisionID,
    Title
FROM AffectedDetectoids
ORDER BY Title, UpdateID;

/* 6. Database-file capacity */
SELECT
    df.file_id AS FileID,
    df.name AS LogicalFileName,
    df.type_desc AS FileType,
    df.physical_name AS PhysicalPath,
    CAST(df.size / 128.0 AS decimal(18,2)) AS AllocatedMB,
    CAST(FILEPROPERTY(df.name, 'SpaceUsed') / 128.0 AS decimal(18,2)) AS UsedMB,
    CAST((df.size - FILEPROPERTY(df.name, 'SpaceUsed')) / 128.0 AS decimal(18,2)) AS FreeMB,
    CASE
        WHEN df.is_percent_growth = 1 THEN CONCAT(df.growth, '%')
        ELSE CONCAT(CAST(df.growth / 128.0 AS decimal(18,2)), ' MB')
    END AS AutoGrowth
FROM sys.database_files AS df
ORDER BY df.type, df.file_id;

/* 7. Largest SUSDB tables */
SELECT TOP (25)   
    s.name AS SchemaName,   
    t.name AS TableName,    
    SUM(p.rows) AS TotalRows,   
    CAST(SUM(a.total_pages) * 8.0 / 1024 AS decimal(18,2)) AS ReservedMB,    
    CAST(SUM(a.used_pages) * 8.0 / 1024 AS decimal(18,2)) AS UsedMB
FROM sys.tables AS t
INNER JOIN sys.schemas AS s
    ON s.schema_id = t.schema_id
INNER JOIN sys.indexes AS i
    ON i.object_id = t.object_id
INNER JOIN sys.partitions AS p
    ON p.object_id = i.object_id
   AND p.index_id = i.index_id
INNER JOIN sys.allocation_units AS a
    ON a.container_id = p.partition_id
WHERE i.index_id IN (0, 1)
GROUP BY s.name, t.name
ORDER BY ReservedMB DESC, TotalRows DESC;

/* 8. Index fragmentation; diagnostic only */
SELECT
    OBJECT_SCHEMA_NAME(ips.object_id) AS SchemaName,
    OBJECT_NAME(ips.object_id) AS TableName,
    i.name AS IndexName,
    ips.index_type_desc AS IndexType,
    ips.page_count AS PageCount,
    CAST(ips.avg_page_space_used_in_percent AS decimal(6,2)) AS PageDensityPercent,
    CAST(ips.avg_fragmentation_in_percent AS decimal(6,2)) AS FragmentationPercent
FROM sys.dm_db_index_physical_stats(DB_ID(), NULL, NULL, NULL, 'SAMPLED') AS ips
INNER JOIN sys.indexes AS i
    ON i.object_id = ips.object_id
   AND i.index_id = ips.index_id
WHERE ips.index_id > 0
  AND ips.page_count >= 1000
  AND ips.avg_fragmentation_in_percent >= 10
ORDER BY ips.avg_fragmentation_in_percent DESC, ips.page_count DESC;

/* 9. Statistics age */
SELECT TOP (50)
    OBJECT_SCHEMA_NAME(st.object_id) AS SchemaName,
    OBJECT_NAME(st.object_id) AS ObjectName,
    st.name AS StatisticsName,
    sp.last_updated AS LastStatisticsUpdate,
    sp.rows AS RowsAtLastUpdate,
    sp.rows_sampled AS RowsSampled,
    sp.modification_counter AS ModificationsSinceUpdate
FROM sys.stats AS st
CROSS APPLY sys.dm_db_stats_properties(st.object_id, st.stats_id) AS sp
WHERE OBJECTPROPERTY(st.object_id, 'IsUserTable') = 1
   OR OBJECTPROPERTY(st.object_id, 'IsIndexed') = 1
ORDER BY
    CASE WHEN sp.last_updated IS NULL THEN 0 ELSE 1 END,
    sp.last_updated,
    sp.modification_counter DESC;

/* 10. Recent WSUS synchronization records, when the public view exists */
IF OBJECT_ID(N'dbo.vwLastSynchronizationInfo', N'V') IS NOT NULL
BEGIN
    SELECT TOP (20) *
    FROM dbo.vwLastSynchronizationInfo;
END
ELSE
BEGIN
    PRINT 'vwLastSynchronizationInfo is not present on this WSUS schema; use WSyncMgr.log and WSUS synchronization history.';
END;

/* 11. Active SQL requests in SUSDB */
SELECT
    r.session_id AS SessionID,
    r.status AS RequestStatus,
    r.command AS SqlCommand,
    r.blocking_session_id AS BlockingSessionID,
    r.wait_type AS WaitType,
    r.wait_time AS WaitTimeMs,
    r.cpu_time AS CpuTimeMs,
    r.total_elapsed_time AS ElapsedTimeMs,
    r.logical_reads AS LogicalReads,
    r.writes AS Writes,
    SUBSTRING(
        txt.text,
        (r.statement_start_offset / 2) + 1,
        ((CASE r.statement_end_offset
            WHEN -1 THEN DATALENGTH(txt.text)
            ELSE r.statement_end_offset
          END - r.statement_start_offset) / 2) + 1
    ) AS CurrentStatement
FROM sys.dm_exec_requests AS r
CROSS APPLY sys.dm_exec_sql_text(r.sql_handle) AS txt
WHERE r.database_id = DB_ID()
  AND r.session_id <> @@SPID
ORDER BY r.total_elapsed_time DESC;

PRINT REPLICATE('=', 78);
PRINT CONCAT('Completed: ', CONVERT(varchar(19), SYSDATETIME(), 120));
PRINT REPLICATE('=', 78);
GO
