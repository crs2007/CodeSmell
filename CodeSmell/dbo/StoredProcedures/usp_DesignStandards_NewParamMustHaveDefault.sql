-- =============================================
-- Author:		Sharon
-- Create date: 2026-07-19
-- Update date: 29/10/2026 ; By: sharonr - Changed the prev version based on V__
--    On: 18/11/2026 ; By: sharonr
--        ALTER:Due to a bag on sys.parameters with has_default_value value, moved to home made parse
--    On: 25/11/2026 ; By: sharonr
--        ALTER:Fixed collation conflict (Msg 468) between parser output and target DB sys.parameters;
--              re-throw original error when the transaction is doomed instead of masking it with Msg 3930
--    On: 29/11/2026 ; By: sharonr
--        ALTER:Excluded table-valued parameters (READONLY) - they can't declare a default and are
--              implicitly optional (an omitted TVP is an empty table), so they never break callers
--
--
-- Description:	Detects new input parameters added to a stored procedure (ALTER)
--				that are missing a default value. When an existing SP gains a new
--				parameter without a default, all existing callers will break.
--				Uses App_ParameterSnapshot to track previously known parameters
--				and CLR regex to detect default values in the definition text
--				(sys.parameters.has_default_value is unreliable for T-SQL objects).
-- =============================================
CREATE PROCEDURE [dbo].[usp_DesignStandards_NewParamMustHaveDefault]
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
		SELECT OBJECT_NAME(@@PROCID),'You must enter valid local database name insted - ' + ISNULL(N' insted - ' + QUOTENAME(@DatabaseName),N'') ,HOST_NAME(),@LoginName,GETDATE(),@RunningID;  
		RETURN -1;
	END

	DECLARE @sqlCmd NVARCHAR(MAX);

	-- Step 1: Find new input parameters without default values
	-- A parameter is "new" if it exists in sys.parameters but NOT in App_ParameterSnapshot.
	-- Default value detection uses CLR regex on the module definition since
	-- sys.parameters.has_default_value is always 0 for T-SQL objects.
	SELECT	@sqlCmd = CONCAT(N';WITH cte AS
(
	SELECT  CONCAT(s.[name],''.'',o.[name]) FullName, o.type,s.[name] SchemaName,o.[name] ObjectName,
			TRIM(CHAR(9) + CHAR(13) + CHAR(10) + CHAR(32) FROM sm.definition) [definition],
	        CONCAT(s.name,''.'',ca4.SP)SP,ca3.Ver,
	        ROW_NUMBER() OVER (PARTITION BY s.[name],ca4.SP ORDER BY ca3.Ver DESC) SpOrder,
			MAX(ca3.Ver) OVER (PARTITION BY s.[name],ca4.SP) MaxSpVersion,o.object_id
	FROM	',@DBName,N'sys.objects o
			INNER JOIN ',@DBName,N'sys.schemas s ON s.schema_id = o.schema_id
			INNER JOIN ',@DBName,N'sys.sql_modules sm ON sm.object_id = o.object_id
			CROSS APPLY (VALUES(NULLIF(PATINDEX(''%_V[0-9][0-9]'', o.[name]), 0), 2)) ca1(Pat2, Chars)
			CROSS APPLY (VALUES(NULLIF(PATINDEX(''%_V[0-9]'', o.[name]), 0), 1)) ca2(Pat1, Chars)
			CROSS APPLY (VALUES(CONVERT(INT, ISNULL(SUBSTRING(o.[name], ISNULL(ca1.Pat2, ca2.Pat1) + 2, IIF(ca1.Pat2 IS NOT NULL, ca1.Chars, ca2.Chars)), 0)))) ca3(Ver)
			CROSS APPLY (VALUES(ISNULL(SUBSTRING(o.[name], 1, ISNULL(ca1.Pat2, ca2.Pat1) - 1), o.[name]))) ca4(SP)
	WHERE	o.is_ms_shipped = 0
			AND s.[name] NOT IN (''CanDel'')
			AND o.[type] IN (''P'',''PC'')
			AND o.[name] NOT IN (N''fn_diagramobjects'',N''sp_alterdiagram'',N''sp_creatediagram'',N''sp_dropdiagram'',N''sp_helpdiagramdefinition'',N''sp_helpdiagrams'',N''sp_renamediagram'',N''sp_upgraddiagrams'')
)INSERT [',DB_NAME(),'].dbo.App_Exception(MainRunID, DatabaseName, ObjectName, Type, ColumnName, ConstraintName, Message, URL, Severity, ErrorID)
	SELECT	@RunningID,
			@DatabaseName DatabaseName,
			CONCAT(s.[name], ''.'', o.[name]) ObjectName,
			''Design Standards'' [Type],
			p.[name] ColumnName,
			NULL ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM    [',DB_NAME(),'].[Background].[Inner_sql_modules] ism 
			INNER JOIN ',@DBName,N'sys.objects o
				ON ism.[ObjectID] = o.object_id 
				OR (ism.[ObjectID] IS NULL AND o.object_id = OBJECT_ID(''',@DBName,N'''+ism.[FullObjectName]))
			INNER JOIN ',@DBName,N'sys.schemas s ON s.schema_id = o.schema_id
            CROSS APPLY [',DB_NAME(),N'].dbo.ufn_ParseParameterDefaults(ism.[Definition]) pp
			INNER JOIN ',@DBName,N'sys.parameters p ON o.object_id = p.object_id
                AND pp.ParameterName = p.[name] COLLATE DATABASE_DEFAULT

			INNER JOIN cte cv ON cv.FullName = ism.[FullObjectName] COLLATE DATABASE_DEFAULT
			INNER JOIN cte pv ON cv.SP = pv.SP AND cv.Ver -1 = pv.Ver
			LEFT JOIN ',@DBName,N'sys.parameters pvp ON pv.object_id = pvp.object_id
				AND pvp.name = p.name
	WHERE	ism.[MainRunID] = @RunningID
			AND p.parameter_id <> 0
			AND p.is_output = 0
			-- TVPs are optional by nature (omitted = empty table) and cannot have a default
			AND p.is_readonly = 0
			AND o.type IN (''P'',''PC'')
			AND pvp.object_id IS NULL
			-- Check that the parameter does NOT have a default value in the definition
			AND pp.HasDeclaredDefault = 0',
			CASE WHEN @ObjectID IS NOT NULL THEN N'
			AND p.object_id = @ObjectID' ELSE N'' END, N';');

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