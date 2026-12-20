-- =============================================
-- Author:		sharonr
-- Create date: 2020-11-09
-- Update date: 26/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
--				18/07/2022 Add reference to dbo.App_IgnoreList
--				30/03/2023 Add additional filter to avoid XML parsing - SED.referenced_entity_name NOT IN (''value'')
--				09/08/2023 Add @ObjectID into where filter
--				19/09/2023 Add <> @DatabaseName into where filter
--				30/03/2023 Add additional filter to avoid XML parsing - query
--				02/03/2026 Add additional filter to avoid XML\JSON parsing - exist, nodes
-- Description:	Finds code objects that use three-part naming (Database.Schema.Object) to reference
--				objects in other databases. Three-part names create cross-database dependencies that
--				break portability and complicate deployment. Excludes system databases
--				(master, msdb, model, tempdb), the current database, XML/JSON methods
--				(value, query, exist, nodes, etc.), and databases/schemas in App_IgnoreList.
-- =============================================
CREATE PROCEDURE [dbo].[usp_DesignStandards_ThreePartNames]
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
			S.name + ''.'' + O.name ObjectName,
			''Design Standards'' Type,
			CONCAT(SED.referenced_database_name,''.'',SED.referenced_schema_name,''.'',SED.referenced_entity_name) ColumnName,
			CASE WHEN SED.referenced_database_name = ''' + @DBName + N''' AND SED.referenced_server_name IS NULL THEN ''Internal'' ELSE ''External'' END ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM    ' + @DBName + N'sys.sql_expression_dependencies SED
			INNER JOIN ' + @DBName + N'sys.objects O ON O.object_id = SED.referencing_id
			INNER JOIN ' + @DBName + N'sys.schemas S ON S.schema_id = O.schema_id
			INNER JOIN [' + DB_NAME() + '].Background.Inner_sql_modules ism ON ism.MainRunID = @RunningID
				AND (ism.ObjectID = O.object_id OR ism.ObjectID is null)
	WHERE	SED.referenced_database_name IS NOT NULL
			AND LEN(SED.referenced_database_name) > 2
			AND SED.referenced_database_name NOT IN (''master'',''msdb'',''model'',''tempdb'',ISNULL(@DatabaseName,''''))
			AND SED.referenced_entity_name NOT IN (''value'',''query'', ''exist'', ''nodes'', ''modify'', ''JSON_VALUE'', ''JSON_QUERY'', ''OPENJSON'')
			AND S.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'')
			AND SED.referenced_database_name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''External'')
			AND (@ObjectID = O.object_id OR @ObjectID IS NULL);';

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
		-- Inside the DDL trigger the transaction is doomed; logging would fail with 3930 and hide the real error.
		IF XACT_STATE() = -1 THROW;
		INSERT dbo.Mng_ApplicationErrorLog(ProcedureName, ErrorMessage, HostName, LoginName, ExecutionTime, MainRunID)
		SELECT OBJECT_NAME(@@PROCID),ERROR_MESSAGE(), HOST_NAME(),@LoginName,GETDATE(),@RunningID; 
		RETURN -1;
	END CATCH
END
GO

