-- =============================================
-- Author:		Sharon
-- Create date: 11/06/2013
-- Update date: 24/08/2014 @ObjectID INT
--				13/07/2015 @CheckID INT = NULL
--				28/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
--				18/07/2022 Ignore changes table
-- Description:	Finds columns using variable-length data types (varchar, nvarchar, varbinary)
--				with a very small maximum length (1 or 2). At such small sizes, the variable-length
--				overhead (2 bytes for offset) makes them less efficient than fixed-length types
--				(char, nchar, binary). These columns should likely use fixed-length types instead.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Schema_SmallVariableLength]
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
			@DatabaseName DatabaseName,
			OBJECT_SCHEMA_NAME(t.object_id,DB_ID(''' + @DatabaseName + ''')) + ''.'' + t.name ObjectName,
			''Variable Type'' Type,
			c.name ColumnName,
			NULL ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM	' + @DBName + N'sys.columns c
			INNER JOIN ' + @DBName + N'sys.tables t ON c.object_id = t.object_id
	WHERE	c.system_type_id IN (165,167,231) -- varbinary|varchar|nvarchar
			AND c.max_length BETWEEN 1 AND 2
			AND t.name != ''sysdiagrams''
			AND c.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Column'')
			' + CASE WHEN @ObjectID IS NOT NULL THEN 'AND @ObjectID = t.object_id;' ELSE + '' END;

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

