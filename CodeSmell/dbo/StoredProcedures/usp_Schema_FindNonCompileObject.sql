-- =============================================
-- Author:		Sharon
-- Create date: 09/07/2018
-- Update date: 28/07/2021 @LoginName sysname = NULL,@RunningID INT = NULL. Remove Temp tables
--				18/07/2022 Add reference to dbo.App_IgnoreList
-- Description:	Finds code objects (procedures, functions, views, triggers) that fail to compile
--				when sp_refreshsqlmodule is called. Non-compiling objects indicate broken references,
--				missing dependencies, or syntax errors that will cause runtime failures.
--				Excludes schemas in App_IgnoreList.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Schema_FindNonCompileObject]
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
		
	CREATE TABLE #DBObj(ObjectName NVARCHAR(512) NOT NULL,type_desc sysname NOT NULL);
	DECLARE @Name NVARCHAR(1000);
	DECLARE @Sqltype sysname;
	DECLARE @Result INT;

	SELECT	@sqlCmd = N'
	INSERT #DBObj
	SELECT s.name + ''.'' + o.name,o.type_desc
	FROM   ' + @DBName + N'sys.objects o
			INNER JOIN ' + @DBName + N'sys.schemas s on s.schema_id = o.schema_id
			INNER JOIN [' + DB_NAME() + '].Background.Inner_sql_modules ism ON ism.MainRunID = @RunningID
				AND (ism.ObjectID = o.object_id OR ism.ObjectID is null)
	WHERE  o.type_desc IN ( ''SQL_STORED_PROCEDURE'', ''SQL_TRIGGER'',
						  ''SQL_SCALAR_FUNCTION'', ''SQL_TABLE_VALUED_FUNCTION'',
						  ''SQL_INLINE_TABLE_VALUED_FUNCTION'', ''VIEW'')
			AND s.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm (1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'')
		   --include the following if you have schema bound objects since they are not supported
		   AND ISNULL(OBJECTPROPERTY(o.object_id, ''IsSchemaBound''), 0) = 0
	OPTION(RECOMPILE);';
	EXECUTE sp_executesql @sqlCmd, N'@RunningID int', @RunningID = @RunningID;
	
	BEGIN TRY
		
		DECLARE ObjectCursor CURSOR LOCAL FAST_FORWARD READ_ONLY FOR
		SELECT	ObjectName,
				type_desc
		FROM	#DBObj

		OPEN ObjectCursor;

		FETCH NEXT FROM ObjectCursor INTO @Name,@Sqltype;

		WHILE @@FETCH_STATUS = 0
		BEGIN
			SET @sqlCmd = N'USE [' + @DatabaseName + '];
EXECUTE sp_refreshsqlmodule ''' + @Name + '''';
			--PRINT @Sql;

			BEGIN TRY
				EXECUTE @Result = sp_executesql @sqlCmd;
				IF @Result <> 0
				BEGIN
				    INSERT dbo.App_Exception(MainRunID, DatabaseName, ObjectName, Type, ColumnName, ConstraintName, Message, URL, Severity, ErrorID)
					SELECT	@RunningID,
							@DatabaseName DatabaseName,
							@Name ObjectName,
							@Sqltype Type,
							NULL ColumnName,
							NULL ConstraintName,
							REPLACE(REPLACE(@Message,'$DATA_TYPE$',@Sqltype),'$OBJECT_NAME$',@Name) Message,
							@URL_Reference URL,
							@SeverityName Severity,
							@CheckID;
				END
			END TRY
			BEGIN CATCH
			END CATCH;

			FETCH NEXT FROM ObjectCursor INTO @Name,@Sqltype;
		END;

		CLOSE ObjectCursor;
		DEALLOCATE ObjectCursor;
	END TRY
	BEGIN CATCH
		IF CURSOR_STATUS('local','ObjectCursor') >= 0
		BEGIN
			CLOSE ObjectCursor;
			DEALLOCATE ObjectCursor;
		END
		INSERT dbo.Mng_ApplicationErrorLog(ProcedureName, ErrorMessage, HostName, LoginName, ExecutionTime, MainRunID)
		SELECT OBJECT_NAME(@@PROCID),ERROR_MESSAGE(), HOST_NAME(),@LoginName,GETDATE(),@RunningID; 
		RETURN -1;
	END CATCH
END
GO

