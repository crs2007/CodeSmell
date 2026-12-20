-- =============================================
-- Author:		Sharon
-- Create date: 05/07/2014
-- Update date: 24/08/2014 @ObjectID INT
--				13/07/2015 @CheckID INT = NULL
--				28/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
--				18/07/2022 Add reference to dbo.App_IgnoreList
-- Description:	Finds objects (procedures, views, functions, triggers) that reference other objects
--				which no longer exist in the database (broken/orphaned dependencies).
--				Uses sys.sql_expression_dependencies where referenced_id IS NULL, indicating
--				the referenced object cannot be resolved. Excludes cross-database and cross-server
--				references, ambiguous references, and schemas in App_IgnoreList.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Schema_BrokenDependencies]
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
	SELECT	DISTINCT
			@RunningID,
			@DatabaseName DatabaseName,
			SCH.name + ''.'' + OBJ.name ObjectName,
			''Dependencies - '' + CASE 
WHEN OBJECTPROPERTY(DEP.referencing_id,''IsProcedure'') = 1 THEN ''Procedure''
WHEN OBJECTPROPERTY(DEP.referencing_id,''IsView'') = 1 THEN ''View''
WHEN OBJECTPROPERTY(DEP.referencing_id,''IsTable'') = 1 THEN ''Table''
WHEN OBJECTPROPERTY(DEP.referencing_id,''IsSystemTable'') = 1 THEN ''Table''
WHEN OBJECTPROPERTY(DEP.referencing_id,''IsScalarFunction'') = 1 THEN ''Function''
WHEN OBJECTPROPERTY(DEP.referencing_id,''IsTableFunction'') = 1 THEN ''Function''
WHEN OBJECTPROPERTY(DEP.referencing_id,''IsInlineFunction'') = 1 THEN ''Function''
WHEN OBJECTPROPERTY(DEP.referencing_id,''IsTrigger'') = 1 THEN ''Trigger''
WHEN OBJECTPROPERTY(DEP.referencing_id,''IsQueue'') = 1 THEN ''Queue''
ELSE ''ObjectDoesNotExists''
END [Type],
			NULL ColumnName,
			NULL ConstraintName,
			''ReferencedObjectName: '' + ISNULL(DEP.referenced_schema_name,''dbo'') + ''.'' + DEP.referenced_entity_name + '' '' +  @Message Message,
			@URL_Reference URL,
			@SeverityName' + CASE WHEN @CheckID IS NOT NULL THEN ',@CheckID' ELSE N'' END + '
	FROM    ' + @DBName + N'sys.sql_expression_dependencies AS DEP
			INNER JOIN ' + @DBName + N'sys.objects AS OBJ ON DEP.referencing_id = OBJ.object_id
			INNER JOIN ' + @DBName + N'sys.schemas AS SCH ON OBJ.schema_id = SCH.schema_id
			INNER JOIN [' + DB_NAME() + '].Background.Inner_sql_modules ism ON ism.MainRunID = @RunningID
				AND (ism.ObjectID = OBJ.object_id OR ism.ObjectID is null)
	WHERE	DEP.referenced_id IS NULL
			AND DEP.referenced_server_name IS NULL
			AND DEP.referenced_database_name IS NULL
			AND DEP.is_ambiguous = 0
			AND DEP.referenced_schema_name IS NOT NULL
			AND SCH.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'')
			;';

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

