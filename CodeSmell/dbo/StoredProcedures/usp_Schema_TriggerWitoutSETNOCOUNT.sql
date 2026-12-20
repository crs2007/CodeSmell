-- =============================================
-- Author:		Sharon
-- Create date: 10/06/2013
-- Update date: 24/08/2014 @ObjectID INT
--				13/07/2015 @CheckID INT = NULL
--				28/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
--				18/07/2022 Add reference to dbo.App_IgnoreList
-- Description:	Finds triggers that do not contain SET NOCOUNT ON in their body.
--				Without SET NOCOUNT ON, triggers send row-count messages to the client which can
--				cause the error: 'A trigger returned a resultset and/or was running with
--				SET NOCOUNT OFF while another outstanding result set was active.'
--				This is especially problematic with ORM frameworks and linked server queries.
--				Excludes schemas in App_IgnoreList.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Schema_TriggerWitoutSETNOCOUNT]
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

	SELECT	@sqlCmd = N'
;WITH TrigerDef AS (
	SELECT	s.name + N''.'' + ISNULL(OBJECT_NAME(tr.parent_id,DB_ID(''' + @DatabaseName + N''')),N'''') TableName,
			tr.name COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' AS TriggerName,
			[dbo].[ufn_Util_CLR_RegexReplace](sm.definition,''(--.*)|(((/\*)+?[\w\W]+?(\*/)+))'',N'''',0)  COLLATE ' + dbo.Setup_GetGlobalParm (1) + N' [Definition] 
	FROM	' + @DBName + N'sys.sql_modules sm
			INNER JOIN ' + @DBName + N'sys.objects o ON sm.object_id = o.object_id
			INNER JOIN ' + @DBName + N'sys.triggers tr ON sm.object_id = tr.object_id
			INNER JOIN ' + @DBName + N'sys.schemas AS s ON o.schema_id = s.schema_id
			INNER JOIN [' + DB_NAME() + '].Background.Inner_sql_modules ism ON ism.MainRunID = @RunningID
				AND ((ism.ObjectID = tr.object_id AND ism.Type = ''TR'') OR (ism.ObjectID = tr.parent_id AND ism.Type = ''U'') OR ism.ObjectID is null)
	WHERE	tr.parent_class_desc != ''DATABASE''
			AND s.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'')
)INSERT [' + DB_NAME() + '].dbo.App_Exception(MainRunID, DatabaseName, ObjectName, Type, ColumnName, ConstraintName, Message, URL, Severity, ErrorID)
SELECT	@RunningID,
		@DatabaseName DatabaseName,
		TD.TableName + '' - '' + TD.TriggerName ObjectName,
		''Trigger'' Type,
		NULL ColumnName,
		NULL ConstraintName,
		@Message Message,
		@URL_Reference URL,
		@SeverityName Severity,
		@CheckID
FROM	TrigerDef TD
WHERE	[dbo].[ufn_Util_clr_RegexIsMatch] (TD.Definition,''(SET\s*NOCOUNT\s*ON)'',0) = 0;';
	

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

