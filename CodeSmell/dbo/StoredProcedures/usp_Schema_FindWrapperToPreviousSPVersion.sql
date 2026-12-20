-- =============================================
-- Author:		sharonr
-- Create date: 06/10/2022
-- Update date: 13/11/2022 Add compare to full list of SPs to find the last version of SP
--				22/12/2022 Sharon - Fix call with @ObjectID as null
-- Description:	Detects versioned stored procedures (pattern: <name>_V<N>) that simply wrap/call
--				a previous version of the same SP instead of containing their own logic.
--				Wrapper procedures add unnecessary call stack depth and should be replaced
--				with the actual implementation.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Schema_FindWrapperToPreviousSPVersion]
	@DatabaseName sysname,
	@Message NVARCHAR(1000),
	@URL_Reference VARCHAR(512),
	@SeverityName sysname,
	@ObjectID INT = NULL,
	@CheckID INT = NULL,
	@LoginName sysname = NULL,
	@RunningID INT = NULL,
	@Debug BIT = 0 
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
	DECLARE @FixedJoin NVARCHAR(MAX) = N'
			CROSS APPLY (VALUES(NULLIF(PATINDEX(''%_V[0-9][0-9]'', o.name), 0), 2)) ca1(Pat2, Chars)
			CROSS APPLY (VALUES(NULLIF(PATINDEX(''%_V[0-9]'', o.name), 0), 1)) ca2(Pat1, Chars)
			CROSS APPLY (VALUES(CONVERT(INT, ISNULL(SUBSTRING(o.name, ISNULL(ca1.Pat2, ca2.Pat1) + 2, IIF(ca1.Pat2 IS NOT NULL, ca1.Chars, ca2.Chars)), 0)))) ca3(Ver)
			CROSS APPLY (VALUES(CONCAT(s.name, ''.'',ISNULL(SUBSTRING(o.name, 1, ISNULL(ca1.Pat2, ca2.Pat1) - 1), o.name)))) ca4(SP)';
	SELECT	@sqlCmd = N';WITH FullSPList AS (SELECT  CONCAT(s.name,''.'',o.name) FullName, ca4.SP, ca3.Ver,ROW_NUMBER() OVER (PARTITION BY ca4.SP ORDER BY ca3.Ver desc) SpOrder,MAX(ca3.Ver) OVER (PARTITION BY ca4.SP) MaxSpVersion
	FROM	' + @DBName + N'sys.objects					   o
			INNER JOIN ' + @DBName + N'sys.schemas			s ON s.schema_id = o.schema_id' + @FixedJoin + '
	WHERE	o.type = ''P'' AND o.is_ms_shipped = 0
), MainSP AS(
	SELECT	ism.[FullObjectName], ca4.SP
	FROM	[' + DB_NAME() + '].[Background].[Inner_sql_modules] ism
			INNER JOIN ' + @DBName + N'sys.objects o ON o.object_id = ISNULL(ism.[ObjectID],OBJECT_ID(''' + @DBName + '''+ism.[FullObjectName]))
			INNER JOIN ' + @DBName + N'sys.schemas s ON s.schema_id = o.schema_id' + @FixedJoin + '
	WHERE	o.type = ''P'' AND o.is_ms_shipped = 0 AND ism.[MainRunID] = @RunningID
),PrevSP AS(
	SELECT o.object_id,CONCAT(s.name,''.'',o.name)FullObjectName, ROW_NUMBER() OVER (PARTITION BY ca4.SP ORDER BY ca3.Ver desc) SpOrder
	FROM	' + @DBName + N'sys.objects					   o
			INNER JOIN ' + @DBName + N'sys.schemas			s ON s.schema_id = o.schema_id' + @FixedJoin + '
			INNER JOIN MainSP P ON P.SP = ca4.SP
	WHERE	o.type = ''P'' AND o.is_ms_shipped = 0
)';
SELECT	@sqlCmd += N',ref_list AS
	(SELECT o.object_id,CONCAT(s.name,''.'',o.name)FullObjectName,
			CONVERT(NVARCHAR(MAX),CONCAT(s.name,''.'',o.name)) AS PathSP,
			CONVERT(BIGINT,1) SpOrder,CONCAT(s.name,''.'',o.name)Anchor
	FROM	' + @DBName + N'sys.objects	o
			INNER JOIN ' + @DBName + N'sys.schemas s ON s.schema_id = o.schema_id' + @FixedJoin + '
			INNER JOIN PrevSP P ON P.object_id = o.object_id
	WHERE	o.type = ''P'' AND o.is_ms_shipped = 0 AND P.SpOrder = 2
	UNION ALL
	SELECT o.object_id,CONCAT(s.name,''.'',o.name) AS FullObjectName,
		CONCAT(s.name,''.'',o.name ,''->'',rl.PathSP) AS PathSP,
		ROW_NUMBER() OVER (PARTITION BY ca4.SP ORDER BY ca3.Ver desc) SpOrder,rl.Anchor
	FROM	ref_list								   rl
		INNER JOIN ' + @DBName + N'sys.sql_expression_dependencies ed2 ON rl.object_id = ed2.referenced_id
		INNER JOIN ' + @DBName + N'sys.objects o ON ed2.referencing_id = o.object_id
		INNER JOIN ' + @DBName + N'sys.schemas s ON s.schema_id = o.schema_id' + @FixedJoin + '
	WHERE	ed2.referenced_id <> ed2.referencing_id -- To prevent a loop
		AND o.type = ''P'' AND o.is_ms_shipped = 0 AND s.name	NOT LIKE ''%CanDel%''
)INSERT [' + DB_NAME() + '].dbo.App_Exception(MainRunID, DatabaseName, ObjectName, Type, ColumnName, ConstraintName, Message, URL, Severity, ErrorID)
SELECT	@RunningID,
		@DatabaseName DatabaseName,
		rl.FullObjectName ObjectName,
		''Design Standards'' Type,
		rl.PathSP ColumnName,
		N''Caller'' ConstraintName,
		REPLACE(REPLACE(@Message,''$OBJECT_NAME$'',rl.FullObjectName),''$OBJECT_NAME2$'',rl.Anchor) Message,
		@URL_Reference URL,
		@SeverityName Severity,
		@CheckID
FROM    ref_list rl INNER JOIN FullSPList FL ON rl.FullObjectName = FL.FullName AND FL.SpOrder = 1 
WHERE rl.PathSP != rl.FullObjectName AND rl.SpOrder = 1;';

	BEGIN TRY
		IF @Debug = 1
		BEGIN
		    EXECUTE [Util].[usp_PrintMax] @sqlCmd;
		END
		ELSE	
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

