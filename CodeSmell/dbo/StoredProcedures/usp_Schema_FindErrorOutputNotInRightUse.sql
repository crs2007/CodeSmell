-- =============================================
-- Author:		sharonr
-- Create date: 06/10/2022
-- Update date: 21/12/2022 Ignore HW application HistoryDbServer
--				21/12/2022 Sharon - Fix call with @ObjectID as null
-- Description:	Finds stored procedures that reference error output parameters (@O_ErrCode, @O_ErrMsg)
--				in their body but do not actually declare those parameters. This suggests the procedure
--				was copied from a template or another SP but the error output contract was not properly
--				implemented. Excludes procedures granted EXECUTE to the 'HistoryDbServer' principal.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Schema_FindErrorOutputNotInRightUse]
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
		ism.[FullObjectName] ObjectName,
		''Design Standards'' Type,
		V.ParameterName ColumnName,
		NULL ConstraintName,
		@Message Message,
		@URL_Reference URL,
		@SeverityName Severity,
		@CheckID
FROM	[' + DB_NAME() + '].[Background].[Inner_sql_modules] ism
		LEFT JOIN ' + @DBName + 'sys.objects o ON ISNULL(ism.[ObjectID],OBJECT_ID(''' + @DBName + '''+ism.[FullObjectName])) = o.object_id
		LEFT JOIN ' + @DBName + 'sys.schemas s ON s.schema_id = o.schema_id
		CROSS JOIN (VALUES(''@O_ErrCode''),(''@O_ErrMsg''))V(ParameterName)
		LEFT JOIN ' + @DBName + 'sys.parameters p ON p.object_id = ISNULL(ism.[ObjectID],OBJECT_ID(''' + @DBName + '''+ism.[FullObjectName])) AND p.name = V.ParameterName
		LEFT JOIN ' + @DBName + 'sys.database_permissions dp ON dp.permission_name = ''EXECUTE'' AND ((dp.class_desc = ''SCHEMA'' AND dp.major_id = s.schema_id) OR (dp.major_id = ISNULL([ObjectID],OBJECT_ID(''' + @DBName + '''+[FullObjectName]))))
		LEFT JOIN ' + @DBName + 'sys.database_principals dpr ON dp.grantee_principal_id = dpr.principal_id AND dpr.name = ''HistoryDbServer''
WHERE	ism.type = ''P''
		AND p.name IS NULL
		AND ism.Definition LIKE ''%'' + V.ParameterName + ''%''
		AND dpr.principal_id IS NULL
		AND ism.[MainRunID] = @RunningID';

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

