-- =============================================
-- Author:		Sharon
-- Create date: 23/10/2013
-- Update date: 24/08/2014 @ObjectID INT
--				13/07/2015 @CheckID INT = NULL
--				30/07/2018 AND s.name NOT IN (''db_denydatawriter'',''db_owner'',''db_accessadmin'',''db_securityadmin'',''db_ddladmin'',''db_backupoperator'',''db_datareader'',''db_datawriter'',''db_denydatareader'')
--				26/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
--				18/07/2022 Add reference to dbo.App_IgnoreList
--				23/03/2023 Change sys.sysusers DMV to sys.database_principals DMV
-- Description:	Finds schemas that are owned by individual user principals rather than roles.
--				Schemas owned by users create dependency issues - the user cannot be dropped
--				without first reassigning schema ownership. Best practice is to have schemas
--				owned by database roles. Excludes built-in roles and schemas in App_IgnoreList.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Schema_SchemaAsUser]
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

	SELECT	@sqlCmd = CONCAT(N'INSERT [' + DB_NAME() + '].dbo.App_Exception(MainRunID, DatabaseName, ObjectName, Type, ColumnName, ConstraintName, Message, URL, Severity, ErrorID)
	SELECT	DISTINCT @RunningID,
			@DatabaseName DatabaseName,
			s.name ObjectName,
			''Schema'' Type,
			NULL ColumnName,
			''DROP SCHEMA '' + QUOTENAME(s.name) + '';'' ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM	' + @DBName + N'sys.database_principals u
			INNER JOIN ' + @DBName + N'sys.schemas s ON s.name = u.name
	WHERE	u.principal_id > 4
			AND s.name NOT IN (''db_denydatawriter'',''db_owner'',''db_accessadmin'',''db_securityadmin'',''db_ddladmin'',''db_backupoperator'',''db_datareader'',''db_datawriter'',''db_denydatareader'')
			AND s.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'')
			',CASE	WHEN @StartDate IS NOT NULL AND @EndDate IS NULL THEN 'AND u.create_date >= @StartDate'
					WHEN @StartDate IS NULL AND @EndDate IS NOT NULL THEN 'AND u.create_date <= @EndDate'
					WHEN @StartDate IS NOT NULL AND @EndDate IS NOT NULL THEN 'AND u.create_date BETWEEN @StartDate AND @EndDate'
				ELSE '' END ,'
			AND u.type NOT IN (''R'')
	OPTION(RECOMPILE);');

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

