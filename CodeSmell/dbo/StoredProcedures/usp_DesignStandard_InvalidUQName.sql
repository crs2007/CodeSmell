-- =============================================
-- Author:		Sharon
-- Create date: 22/12/2013
-- Update date: 24/08/2014 @ObjectID INT
--				13/07/2015 @CheckID INT = NULL
--				26/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
--				13/10/2022 Adds sys.schemas + @StartDate AND @EndDate
--				24/03/2023 Sharon - Change type + filter out App_IgnoreList
-- Description:	Validates that unique constraint names follow the naming convention: UQ_<TableName>_<suffix>.
--				Reports unique constraints whose names do not start with 'UQ_<TableName>'.
--				Excludes CDC schema, Table Types, Microsoft-shipped objects, and schemas in App_IgnoreList.
--				When start/end dates are provided, only checks constraints created within that range.
-- =============================================
CREATE PROCEDURE [dbo].[usp_DesignStandard_InvalidUQName]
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
	DECLARE @DBName NVARCHAR(129),
			@StartDate DATE,    
            @EndDate DATE;
	SELECT	@StartDate = StartDate, @EndDate = EndDate
	FROM	[History].[App_MainRunParameters] WITH(NOLOCK)
	WHERE	MainRunID = @RunningID;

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

	SELECT	@sqlCmd = CONCAT(N'INSERT [',DB_NAME(),N'].dbo.App_Exception(MainRunID, DatabaseName, ObjectName, Type, ColumnName, ConstraintName, Message, URL, Severity, ErrorID)
	SELECT	DISTINCT @RunningID,
			@DatabaseName DatabaseName,
			S.name + ''.'' + O.name ObjectName,
			''Design Standards'' Type,
			NULL ColumnName,
			kc.name + '' - Current UQ Name'' ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
			-- ''UQ_'' + O.name + ''_#ColumnName# - Required UQ Name'' Script
	FROM	',@DBName,N'sys.key_constraints kc
			INNER JOIN ',@DBName,N'sys.objects O ON O.object_id = kc.parent_object_id
			INNER JOIN ',@DBName,N'sys.schemas S ON S.schema_id = O.schema_id
	WHERE   kc.name NOT LIKE ''UQ_'' + O.name + ''%''
			AND kc.type_desc = ''UNIQUE_CONSTRAINT''
			AND O.is_ms_shipped = 0
			AND S.name <> ''cdc''
			AND S.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'')
			AND O.name NOT IN ( ''systranschemas'',''sysdiagrams'')',IIF(@StartDate IS NOT NULL AND @EndDate IS NOT NULL,'
			AND kc.create_date BETWEEN @StartDate AND @EndDate',''),'
			AND O.type != ''TT'';  -- Table Type');

	BEGIN TRY
		EXECUTE sp_executesql @sqlCmd, 
				N'@DatabaseName sysname,
				@Message NVARCHAR(1000),
				@URL_Reference VARCHAR(512),
				@SeverityName sysname,
				@ObjectID INT,
				@CheckID INT,
				@RunningID INT,
				@StartDate DATE,    
				@EndDate DATE', 
				@DatabaseName = @DatabaseName,
				@Message = @Message,
				@URL_Reference = @URL_Reference,
				@SeverityName = @SeverityName,
				@ObjectID = @ObjectID,
				@CheckID = @CheckID,
				@RunningID = @RunningID,
				@StartDate = @StartDate,
				@EndDate = @EndDate;
	END TRY
	BEGIN CATCH
		INSERT dbo.Mng_ApplicationErrorLog(ProcedureName, ErrorMessage, HostName, LoginName, ExecutionTime, MainRunID)
		SELECT OBJECT_NAME(@@PROCID),ERROR_MESSAGE(), HOST_NAME(),@LoginName,GETDATE(),@RunningID; 
		RETURN -1;
	END CATCH
END
GO

