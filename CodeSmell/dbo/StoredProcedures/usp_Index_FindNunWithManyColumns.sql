-- =============================================
-- Author:		Sharon
-- Create date: 17/03/2013
-- Update date: 24/08/2014 @ObjectID INT
--				13/07/2015 @CheckID INT = NULL
--				26/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
--				18/07/2022 Add reference to dbo.App_IgnoreList
-- Description:	Finds non-unique, non-clustered indexes where the number of key columns
--				exceeds 50% of the total columns in the table. Such wide indexes are often
--				a sign of poor index design - they consume excessive storage, slow down writes,
--				and may indicate the developer intended a covering index but should have used
--				INCLUDE columns instead. Excludes system schemas and schemas in App_IgnoreList.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Index_FindNunWithManyColumns]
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
			S.name + ''.'' + t.name ObjectName,
			''Index'' Type,
			NULL ColumnName,
			I.NAME ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM    ' + @DBName + N'sys.tables t
			INNER JOIN ' + @DBName + N'SYS.schemas S ON S.schema_id = t.schema_id
			INNER JOIN ' + @DBName + N'sys.indexes i ON t.object_id = i.object_id
			INNER JOIN [' + DB_NAME() + '].Background.Inner_sql_modules ism ON ism.MainRunID = @RunningID
				AND ism.Type = ''U''
				AND (ism.ObjectID = t.object_id OR ism.ObjectID is null)
			CROSS APPLY (SELECT	TOP 1  COUNT_BIG(1) NumberOfColumns
						 FROM	' + @DBName + N'sys.index_columns ic
						 WHERE	ic.object_id = i.object_id
								AND ic.index_id = i.index_id
								AND ic.is_included_column = 0) ls
			CROSS APPLY (SELECT	TOP 1  COUNT_BIG(1) NumberOfColumns
						 FROM	' + @DBName + N'sys.columns c
						 WHERE	c.object_id = t.object_id) c
	WHERE   i.type > 1 --non
			AND i.is_unique = 0
			AND S.name != ''sys''
			AND S.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'')
			AND LS.NumberOfColumns /CONVERT(FLOAT,c.NumberOfColumns) > 0.5;';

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

