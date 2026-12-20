-- =============================================
-- Author:		Sharon
-- Create date: 22/12/2013
-- Update date: 24/08/2014 @ObjectID INT
--				13/07/2015 @CheckID INT = NULL
--				26/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
--				13/10/2022 Adds sys.schemas + @StartDate AND @EndDate
--				24/03/2023 Sharon - Change type + filter out App_IgnoreList
-- Description:	Validates that primary key constraint names follow the naming convention: PK_<TableName>.
--				Reports primary keys where the constraint name does not match the expected pattern.
--				Excludes schemas in the App_IgnoreList and Microsoft-shipped objects.
--				When start/end dates are provided, only checks constraints created within that range.
-- =============================================
CREATE PROCEDURE [dbo].[usp_DesignStandard_InvalidPKName]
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
			''PK_'' + O.name + '' - Required PK Name'' ColumnName,
			C.name + '' - Current PK Name'' ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
			--''EXECUTE sys.sp_rename  @objname = N'''''' + S.name + ''.'' + C.name + '''''', @newname = N''''PK_'' + O.name + '''''', @objtype = ''''OBJECT'''''' Script
	FROM	',@DBName,N'sys.key_constraints C
			INNER JOIN ',@DBName,N'sys.objects O ON O.object_id = C.parent_object_id
			INNER JOIN ',@DBName,N'sys.schemas S ON S.schema_id = O.schema_id
	WHERE   C.name <> ''PK_'' + O.name
			AND C.type_desc = ''PRIMARY_KEY_CONSTRAINT''
			AND S.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'')
			AND O.is_ms_shipped = 0',IIF(@StartDate IS NOT NULL AND @EndDate IS NOT NULL,'
			AND C.create_date BETWEEN @StartDate AND @EndDate',''),';');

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

