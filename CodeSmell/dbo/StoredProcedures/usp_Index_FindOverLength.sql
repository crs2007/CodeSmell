-- =============================================
-- Author:		Sharon
-- Create date: 17/03/2013
-- Update date: 24/08/2014 @ObjectID INT
--				13/07/2015 @CheckID INT = NULL
--				26/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
--				18/07/2022 Add reference to dbo.App_IgnoreList
-- Description:	Finds indexes whose key columns exceed the maximum allowed key size:
--				900 bytes for clustered indexes/primary keys, 1700 bytes for non-clustered indexes.
--				Oversized index keys can cause insert/update failures at runtime when actual data
--				exceeds the limit. Calculates total max_length of all key columns (excluding
--				INCLUDE columns). Excludes system schemas and schemas in App_IgnoreList.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Index_FindOverLength]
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
			i.NAME ConstraintName,
			REPLACE(REPLACE(@Message,''$indexType$'',''clustered index or primary key''),''$bytes$'',''900'') Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM    ' + @DBName + N'sys.tables t
			INNER JOIN ' + @DBName + N'sys.schemas S ON S.schema_id = t.schema_id
			INNER JOIN ' + @DBName + N'sys.indexes i ON t.object_id = i.object_id
			INNER JOIN [' + DB_NAME() + '].Background.Inner_sql_modules ism ON ism.MainRunID = @RunningID
				AND ism.Type = ''U''
				AND (ism.ObjectID = t.object_id OR ism.ObjectID is null)
			CROSS APPLY (SELECT	TOP 1  SUM(C.max_length) LengthSizeInByte
						 FROM	' + @DBName + N'sys.index_columns ic
								INNER JOIN ' + @DBName + N'sys.columns c ON c.object_id = ic.object_id
															AND c.column_id = ic.column_id
						 WHERE	ic.object_id = i.object_id
								AND ic.index_id = i.index_id
								AND ic.is_included_column = 0) ls
	WHERE   i.type = 1 --Only for clustered index key
			AND S.name != ''sys''
			AND S.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'')
			AND LS.LengthSizeInByte > 900
	UNION ALL
	SELECT	DISTINCT @RunningID,
			@DatabaseName DatabaseName,
			S.name + ''.'' + t.name ObjectName,
			''Index'' Type,
			NULL ColumnName,
			i.NAME ConstraintName,
			REPLACE(REPLACE(@Message,''$indexType$'',''non-clustered index''),''$bytes$'',''1700'') Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM    ' + @DBName + N'sys.tables t
			INNER JOIN ' + @DBName + N'sys.schemas S ON S.schema_id = t.schema_id
			INNER JOIN ' + @DBName + N'sys.indexes i ON t.object_id = i.object_id
			INNER JOIN [' + DB_NAME() + '].Background.Inner_sql_modules ism ON ism.MainRunID = @RunningID
				AND ism.Type = ''U''
				AND (ism.ObjectID = t.object_id OR ism.ObjectID is null)
			CROSS APPLY (SELECT	TOP 1  SUM(C.max_length) LengthSizeInByte
						 FROM	' + @DBName + N'sys.index_columns ic
								INNER JOIN ' + @DBName + N'sys.columns c ON c.object_id = ic.object_id
															AND c.column_id = ic.column_id
						 WHERE	ic.object_id = i.object_id
								AND ic.index_id = i.index_id
								AND ic.is_included_column = 0) ls
	WHERE   i.type > 1 --Only for non clustered index key
			AND S.name != ''sys''
			AND S.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'')
			AND LS.LengthSizeInByte > 1700;';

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

