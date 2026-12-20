-- =============================================
-- Author:		Sharon
-- Create date: 3/3/2014
-- Update date: 24/08/2014 @ObjectID INT
--				13/07/2015 @CheckID INT = NULL
--				28/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
-- Description:	Finds columns whose collation differs from the database default collation.
--				Collation mismatches can cause implicit conversions in joins and comparisons,
--				leading to performance issues and unexpected sort/comparison behavior.
--				Excludes system and internal tables. When start/end dates are provided,
--				only checks columns with matching extended property 'CREATE' timestamps.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Database_CollationMismatch]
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

	SELECT	@sqlCmd = CONCAT(N'INSERT [',DB_NAME(),'].dbo.App_Exception(MainRunID, DatabaseName, ObjectName, Type, ColumnName, ConstraintName, Message, URL, Severity, ErrorID)
	SELECT	@RunningID,
			@DatabaseName DatabaseName,
			OBJECT_SCHEMA_NAME(o.object_id,DB_ID(''',@DatabaseName,''')) + ''.'' + o.name ObjectName,
			''Collation'' Type,
			c.name + '' ('' + C.collation_name + '')'' ColumnName,
			NULL AS ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM	sys.databases db
			CROSS JOIN ',@DBName,N'sys.columns c
			INNER JOIN ',@DBName,N'SYS.objects o ON c.object_id = o.object_id',IIF(@StartDate IS NOT NULL AND @EndDate IS NOT NULL,'
			INNER JOIN sys.extended_properties ep ON ep.major_id = o.object_id
				AND c.column_id = ep.minor_id
				AND (TRY_CONVERT(VARCHAR(10),ep.value,112) >= @StartDate OR o.modify_date >= @EndDate)
				AND ep.class_desc = ''OBJECT_OR_COLUMN''
				AND ep.name = N''CREATE''',''),'
	WHERE	db.name = @DatabaseName
			AND db.collation_name != c.collation_name
			AND c.object_id > 99
			AND o.type NOT IN  (''S'',''IT''); -- SYSTEM_TABLE/INTERNAL_TABLE');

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

