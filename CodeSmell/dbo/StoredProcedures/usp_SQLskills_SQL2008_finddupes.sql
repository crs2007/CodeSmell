-- =============================================
-- Author:		Kimberly L. Tripp
-- Create date: <Create Date,,>
-- Update date: 24/08/2014 @ObjectID INT
--				13/07/2015 @CheckID INT = NULL
--				26/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
--				18/07/2022 Add reference to dbo.App_IgnoreList
-- Description:	Detects duplicate indexes across all user tables in a given database.
--				For each table, calls usp_SQLskills_SQL2008_finddupes_helpindex to analyze
--				index structure (columns_in_tree, columns_in_leaf, filter_definition, uniqueness).
--				Two indexes are considered duplicates when they share the same tree columns,
--				leaf columns, filter definition, and uniqueness attribute.
--				Reports results to dbo.App_Exception with a ready-to-use DROP INDEX statement.
--				Originally by Kimberly L. Tripp (SQLskills.com).
-- =============================================
CREATE PROCEDURE [dbo].[usp_SQLskills_SQL2008_finddupes]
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
    IF @DatabaseName = N'tempdb' 
    BEGIN
		INSERT dbo.Mng_ApplicationErrorLog(ProcedureName, ErrorMessage, HostName, LoginName, ExecutionTime, MainRunID)
		SELECT OBJECT_NAME(@@PROCID),'WARNING: This procedure cannot be run against tempdb. Skipping tempdb.',HOST_NAME(),@LoginName,GETDATE(),@RunningID;  
		RETURN -1;
    END
	DECLARE @sqlCmd NVARCHAR(MAX);

    DECLARE @ObjID INT ,			-- the object id of the table
			@ObjName NVARCHAR(776) = NULL ,		-- the table to check for duplicates
												-- when NULL it will check ALL tables
			@SchemaName SYSNAME ,
			@TableName SYSNAME ,
			@ExecStr NVARCHAR(4000);

-- Check to see the the table exists and initialize @ObjID.
    SELECT  @SchemaName = PARSENAME(@ObjName, 2)

    IF @SchemaName IS NULL 
        SELECT  @SchemaName = SCHEMA_NAME()

-- Check to see the the table exists and initialize @ObjID.
    IF @ObjName IS NOT NULL 
        BEGIN
            SELECT  @ObjID = OBJECT_ID(@ObjName)
	
            IF @ObjID IS NULL 
                BEGIN
                    RAISERROR(15009,-1,-1,@ObjName,@DatabaseName)
        -- select * from sys.messages where message_id = 15009
                    RETURN (1)
                END
        END

    CREATE TABLE #DropIndexes
        (
          DatabaseName SYSNAME ,
          SchemaName SYSNAME ,
          TableName SYSNAME ,
          IndexName SYSNAME ,
          DropStatement NVARCHAR(2000)
        )

    CREATE TABLE #FindDupes
        (
          index_id INT ,
          is_disabled BIT ,
          index_name NVARCHAR(129) ,
          index_description VARCHAR(210) ,
          index_keys NVARCHAR(2126) ,
          included_columns NVARCHAR(MAX) ,
          filter_definition NVARCHAR(MAX) ,
          columns_in_tree NVARCHAR(2126) ,
          columns_in_leaf NVARCHAR(MAX)
        );

    CREATE TABLE #obj
        (
          SchemaName SYSNAME ,
          [name] SYSNAME
        );
    SET @sqlCmd = N'
INSERT #obj (SchemaName,[name])
SELECT  s.name, o.name
FROM    ' + @DBName + 'sys.objects o
		INNER JOIN ' + @DBName + 'sys.schemas s ON o.schema_id = s.schema_id
		INNER JOIN [' + DB_NAME() + '].Background.Inner_sql_modules ism ON ism.MainRunID = @RunningID
			AND ism.Type = ''U''
			AND (ism.ObjectID = o.object_id OR ism.ObjectID is null)
WHERE   o.type = ''U''
		AND s.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'')';

    EXECUTE sys.sp_executesql @sqlCmd, N'@DatabaseName sysname, @RunningID INT', @DatabaseName = @DatabaseName, @RunningID = @RunningID;

	-- OPEN CURSOR OVER TABLE(S)
    DECLARE TableCursor CURSOR LOCAL STATIC
    FOR
        SELECT  SchemaName , name
        FROM    #obj
        ORDER BY SchemaName , name;
	    
    OPEN TableCursor 

    FETCH TableCursor INTO @SchemaName, @TableName;

-- For each table, list the add the duplicate indexes and save 
-- the info in a temporary table that we'll print out at the end.

    WHILE @@fetch_status >= 0 
    BEGIN
        TRUNCATE TABLE #FindDupes;
        SELECT  @ExecStr = 'EXECUTE dbo.usp_SQLskills_SQL2008_finddupes_helpindex  ''' + @DatabaseName + ''', '''
                + QUOTENAME(@SchemaName) + N'.' + QUOTENAME(@TableName)
                + N''',@LoginName,@RunningID;';
	
        EXECUTE sys.sp_executesql @ExecStr,N'@LoginName sysname,@RunningID INT',@LoginName = @LoginName, @RunningID = @RunningID;
		--SELECT * FROM #FindDupes
        INSERT  #DropIndexes(DatabaseName, SchemaName, TableName, IndexName, DropStatement)
        SELECT DISTINCT
                @DatabaseName ,
                @SchemaName ,
                @TableName ,
                t1.index_name ,
                N'DROP INDEX ' + QUOTENAME(@SchemaName, N']')
                + N'.' + QUOTENAME(@TableName, N']') + N'.'
                + t1.index_name
        FROM    #FindDupes AS t1
                INNER JOIN #FindDupes AS t2 ON t1.columns_in_tree = t2.columns_in_tree
                                            AND t1.columns_in_leaf = t2.columns_in_leaf
                                            AND ISNULL(t1.filter_definition,1) = ISNULL(t2.filter_definition,1)
                                            AND PATINDEX('%unique%',
                                                    t1.index_description) = PATINDEX('%unique%',
                                                    t2.index_description)
                                            AND t1.index_id > t2.index_id;
                
        FETCH TableCursor INTO @SchemaName, @TableName;
    END
	
    DEALLOCATE TableCursor;

	-- DISPLAY THE RESULTS
	SELECT	@sqlCmd = N'INSERT [' + DB_NAME() + '].dbo.App_Exception(MainRunID, DatabaseName, ObjectName, Type, ColumnName, ConstraintName, Message, URL, Severity, ErrorID)
	SELECT	DISTINCT @RunningID,
			@DatabaseName DatabaseName,
			SchemaName + N''.'' + TableName ObjectName,
			''Index'' Type,
			IndexName ColumnName,
			DropStatement ConstraintName,
			@Message Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
	FROM	#DropIndexes;';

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

