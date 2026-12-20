-- =============================================
-- Author:		Sharon
-- Create date: 16/06/2013
--				13/07/2015 @CheckID INT = NULL
--				26/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
-- Description:	Checks for databases in Full or Bulk-Logged recovery model that have not had
--				a transaction log backup within the threshold defined in Global Parameter #5.
--				Missing log backups cause the transaction log to grow unbounded and prevent
--				point-in-time recovery. Excludes tempdb, model, databases being restored,
--				log shipping standbys, and database snapshots.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Database_LastLogBackup]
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
	DECLARE @sqlCmd NVARCHAR(MAX);

	SELECT	@sqlCmd = N'INSERT [' + DB_NAME() + '].dbo.App_Exception(MainRunID, DatabaseName, ObjectName, Type, ColumnName, ConstraintName, Message, URL, Severity, ErrorID)
	SELECT	@RunningID,
			d.[name] DatabaseName,
			''Database '' + ( d.Name COLLATE database_default ) + '' is in '' + d.recovery_model_desc + '' recovery mode but has not had a log backup in the last week.'' ObjectName,
			''Backup''Type,
			NULL ColumnName,
			NULL ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM    master.sys.databases d
			LEFT JOIN msdb.dbo.backupset b ON d.name = b.database_name
				AND b.type = ''L''
				AND b.backup_finish_date >= DATEADD(dd, ' + dbo.Setup_GetGlobalParm (5) + N', GETDATE()) 
	WHERE   d.recovery_model IN ( 1, 2 )
			AND d.database_id NOT IN ( 2, 3 )
			AND d.source_database_id IS NULL
			AND d.state != 1 /* Not currently restoring, like log shipping databases */
			AND d.is_in_standby = 0 /* Not a log shipping target database */
			AND d.source_database_id IS NULL /* Excludes database snapshots */
			AND b.backup_set_id IS NULL
			AND d.name = @DatabaseName;';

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

