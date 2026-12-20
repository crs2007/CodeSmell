-- =============================================
-- Author:		Sharon
-- Create date: 17/06/2013
-- Update date: 24/08/2014 @ObjectID INT
--				13/07/2015 @CheckID INT = NULL
--				28/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
--				20/07/2022 Replacing DBCC SQLPERF(LOGSPACE) https://social.technet.microsoft.com/Forums/lync/en-US/560feb5d-cafe-459c-b6d8-8613f5a11e89/is-there-something-like-dbcc-sqlperflogspace-that-will-show-be-a-list-of-the-databases-and-how?forum=sqldatabaseengine
-- Description:	Detects when the transaction log file size exceeds the threshold (in MB)
--				defined in Global Parameter #6. Uses sys.dm_os_performance_counters
--				to read 'Log File(s) Size (KB)' and 'Log File(s) Used Size (KB)'.
--				Reports the total log size in GB and the free space percentage.
--				An oversized log file may indicate missing log backups, long-running
--				transactions, or replication latency issues.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Database_LOGFileSize]
	@DatabaseName sysname,
	@Message NVARCHAR(1000),
	@URL_Reference VARCHAR(512),
	@SeverityName sysname,
	@ObjectID INT = NULL,
	@CheckID INT = NULL,
	@LoginName sysname = NULL,
	@RunningID INT = NULL
AS
BEGIN
	SET NOCOUNT ON;
	DECLARE @DBName NVARCHAR(129);	
	
	IF EXISTS(SELECT TOP (1) 1
	FROM	[History].[App_MainRunParameters] WITH(NOLOCK)
	WHERE	MainRunID = @RunningID
			AND (StartDate IS NOT NULL OR EndDate IS NOT NULL))
	BEGIN
	    RETURN;
	END

	-- Local DB Only
	SELECT  @DBName = QUOTENAME(name) + N'.'
	FROM    sys.databases 
	WHERE	name = @DatabaseName;
	
	IF @@ROWCOUNT = 0 
	BEGIN
		INSERT dbo.Mng_ApplicationErrorLog(ProcedureName, ErrorMessage, HostName, LoginName, ExecutionTime, MainRunID)
		SELECT OBJECT_NAME(@@PROCID),'You must enter valid local database name instead - ' + ISNULL(N' instead - ' + QUOTENAME(@DatabaseName),N'') ,HOST_NAME(),@LoginName,GETDATE(),@RunningID;  
		RETURN -1;
	END
	DECLARE @sqlCmd NVARCHAR(max);
	
	SELECT	@sqlCmd = N'INSERT [' + DB_NAME() + '].dbo.App_Exception(MainRunID, DatabaseName, ObjectName, Type, ColumnName, ConstraintName, Message, URL, Severity, ErrorID)
	SELECT	@RunningID,
			@DatabaseName DatabaseName,
			''LOG File size is '' + CONVERT(NVARCHAR(100),pc1.cntr_value / 1024.0 / 1024) + '' (GB) with '' + CONVERT(NVARCHAR(100),100 - CAST(pc2.cntr_value * 100.0 / pc1.cntr_value AS DEC(5, 2))) + ''% free space.'' ObjectName,
			''File'' Type,
			NULL ColumnName,
			NULL ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM	sys.dm_os_performance_counters		AS pc1
			INNER JOIN sys.dm_os_performance_counters AS pc2 ON pc1.instance_name = pc2.instance_name
	WHERE	pc1.object_name LIKE ''%Databases%''
			AND pc2.object_name LIKE ''%Databases%''
			AND pc1.counter_name = ''Log File(s) Size (KB)''
			AND pc2.counter_name = ''Log File(s) Used Size (KB)''
			AND pc1.instance_name NOT IN ( ''_Total'', ''mssqlsystemresource'' )
			AND pc1.cntr_value > 0
			AND RTRIM(pc1.instance_name) = @DatabaseName
			AND pc1.cntr_value / 1024.0 > CONVERT(REAL,' + dbo.Setup_GetGlobalParm (6) + N');';

	BEGIN TRY
		EXECUTE sp_executesql @sqlCmd, 
				N'@DatabaseName sysname,
				@Message NVARCHAR(1000),
				@URL_Reference VARCHAR(512),
				@SeverityName sysname,
				@ObjectID INT,
				@CheckID INT,
				@RunningID INT', 
				@DatabaseName = @DatabaseName,
				@Message = @Message,
				@URL_Reference = @URL_Reference,
				@SeverityName = @SeverityName,
				@ObjectID = @ObjectID,
				@CheckID = @CheckID,
				@RunningID = @RunningID;
	END TRY
	BEGIN CATCH
		INSERT dbo.Mng_ApplicationErrorLog(ProcedureName, ErrorMessage, HostName, LoginName, ExecutionTime, MainRunID)
		SELECT OBJECT_NAME(@@PROCID),ERROR_MESSAGE(), HOST_NAME(),@LoginName,GETDATE(),@RunningID; 
		RETURN -1;
	END CATCH
END
GO

