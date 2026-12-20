-- =============================================
-- Author:		Sharon
-- Create date: 2021-11-29
-- Update date: 22/12/2022 Sharon - Fix call with @ObjectID as null
--				11/02/2025 Sharon - Add handale worng diraction of the parameter.
-- Description:	Validates that stored procedure parameters follow the input/output prefix convention:
--				@I_ for input, @O_ for output, @IO_/@OI_ for input-output parameters.
--				Also detects mismatches where a parameter has an output prefix (@O_) but is not
--				declared as OUTPUT, or has an input prefix (@I_) but is declared as OUTPUT.
--				Helps enforce consistent parameter naming across stored procedures.
-- =============================================
CREATE PROCEDURE [dbo].[usp_DesignStandards_CheckInputsPrefix]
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
			CONCAT(s.name, ''.'', o.name) ObjectName,
			''Design Standards'' Type,
			p.name ColumnName,
			NULL ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM    [' + DB_NAME() + '].[Background].[Inner_sql_modules] ism
			INNER JOIN ' + @DBName + N'sys.procedures o ON o.object_id = ISNULL(ism.[ObjectID],OBJECT_ID(''' + @DBName + '''+ism.[FullObjectName]))
			INNER JOIN ' + @DBName + N'sys.schemas s ON s.schema_id = o.schema_id
			INNER JOIN ' + @DBName + N'sys.parameters p ON p.object_id = o.object_id
			CROSS APPLY (SELECT TOP (1) SUBSTRING(p.name,0,CHARINDEX(''_'',p.name))COLLATE Latin1_General_CS_AI)CA([InputPrefix])
	WHERE	ism.[MainRunID] = @RunningID
			AND [InputPrefix] NOT IN (''@O'',''@I'',''@IO'',''@OI'')
	UNION ALL
	SELECT	@RunningID,
			@DatabaseName DatabaseName,
			CONCAT(s.name, ''.'', o.name) ObjectName,
			''Design Standards'' Type,
			p.name ColumnName,
			''Output prefix while missing OUTPUT defenition'' ConstraintName,
			CONCAT(@Message,''(Output prefix while missing OUTPUT defenition)'')  Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM    [' + DB_NAME() + '].[Background].[Inner_sql_modules] ism
			INNER JOIN ' + @DBName + N'sys.procedures o ON o.object_id = ISNULL(ism.[ObjectID],OBJECT_ID(''' + @DBName + '''+ism.[FullObjectName]))
			INNER JOIN ' + @DBName + N'sys.schemas s ON s.schema_id = o.schema_id
			INNER JOIN ' + @DBName + N'sys.parameters p ON p.object_id = o.object_id
			CROSS APPLY (SELECT TOP (1) SUBSTRING(p.name,0,CHARINDEX(''_'',p.name))COLLATE Latin1_General_CS_AI)CA([InputPrefix])
	WHERE	ism.[MainRunID] = @RunningID
			AND [InputPrefix] IN (''@O'',''@IO'',''@OI'')
			AND p.is_output = 0
	UNION ALL
	SELECT	@RunningID,
			@DatabaseName DatabaseName,
			CONCAT(s.name, ''.'', o.name) ObjectName,
			''Design Standards'' Type,
			p.name ColumnName,
			''Input prefix while set as OUTPUT defenition'' ConstraintName,
			CONCAT(@Message,''(Input prefix while set as OUTPUT defenition)'') Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM    [' + DB_NAME() + '].[Background].[Inner_sql_modules] ism
			INNER JOIN ' + @DBName + N'sys.procedures o ON o.object_id = ISNULL(ism.[ObjectID],OBJECT_ID(''' + @DBName + '''+ism.[FullObjectName]))
			INNER JOIN ' + @DBName + N'sys.schemas s ON s.schema_id = o.schema_id
			INNER JOIN ' + @DBName + N'sys.parameters p ON p.object_id = o.object_id
			CROSS APPLY (SELECT TOP (1) SUBSTRING(p.name,0,CHARINDEX(''_'',p.name))COLLATE Latin1_General_CS_AI)CA([InputPrefix])
	WHERE	ism.[MainRunID] = @RunningID
			AND [InputPrefix] = ''@I''
			AND p.is_output = 1;';
	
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

