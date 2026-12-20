-- =============================================
-- Author:		Sharon
-- Create date: 16/10/2013
-- Update date: 24/08/2014 @ObjectID INT
--				13/07/2015 @CheckID INT = NULL
--				26/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
--				18/07/2022 Add reference to dbo.App_IgnoreList
-- Description:	Finds foreign key and check constraints that are marked as NOT TRUSTED.
--				Untrusted constraints are not used by the query optimizer for query plan
--				optimization (e.g., constraint elimination, simplification). They should
--				be re-enabled WITH CHECK to restore optimizer trust and ensure data integrity.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Schema_NotTrustedConstreints]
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
	SELECT	DISTINCT @RunningID,
			@DatabaseName DatabaseName,
			S.name + ''.'' + O.name ObjectName,
			I.type_desc Type,
			NULL ColumnName,
			I.Name ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM    ' + @DBName + N'sys.foreign_keys i
			INNER JOIN ' + @DBName + N'sys.objects o ON i.parent_object_id = o.object_id
			INNER JOIN ' + @DBName + N'sys.schemas s ON o.schema_id = s.schema_id
			INNER JOIN [' + DB_NAME() + '].Background.Inner_sql_modules ism ON ism.MainRunID = @RunningID
				AND ism.Type = ''U''
				AND (ism.ObjectID = o.object_id OR ism.ObjectID is null)
	WHERE   i.is_not_trusted = 1
			AND i.is_not_for_replication = 0
			AND i.is_disabled = 0
			AND s.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'')
	UNION ALL 
	SELECT  @RunningID,
			@DatabaseName DatabaseName,
			S.name + ''.'' + O.name ObjectName,
			I.type_desc Type,
			NULL ColumnName,
			I.Name ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM    ' + @DBName + N'SYS.check_constraints i
			INNER JOIN ' + @DBName + N'sys.objects o ON i.parent_object_id = o.object_id
			INNER JOIN ' + @DBName + N'sys.schemas s ON I.schema_id = s.schema_id
			INNER JOIN [' + DB_NAME() + '].Background.Inner_sql_modules ism ON ism.MainRunID = @RunningID
				AND ism.Type = ''U''
				AND (ism.ObjectID = o.object_id OR ism.ObjectID is null)
	WHERE   i.is_not_trusted = 1
			AND i.is_not_for_replication = 0
			AND i.is_disabled = 0
			AND s.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'');';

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

