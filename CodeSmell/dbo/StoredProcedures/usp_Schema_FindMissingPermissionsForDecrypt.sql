-- =============================================
-- Author:		mariabr
-- Create date: 2021-11-29
-- Update date: 21/12/2022 Sharon - Fix call with @ObjectID as null
-- Description:	Finds stored procedures that use decryption functions (e.g., DecryptByKey) but
--				whose executing role/user is missing CONTROL permissions on the required certificate.
--				Without the proper certificate permissions, decryption operations will fail at runtime.
-- =============================================
CREATE PROCEDURE [dbo].[usp_Schema_FindMissingPermissionsForDecrypt]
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

	DECLARE @DB_ID INT;
	SELECT @DB_ID = database_id FROM sys.databases WHERE name = @DatabaseName;

	IF @@ROWCOUNT = 0 
	BEGIN
		INSERT dbo.Mng_ApplicationErrorLog(ProcedureName, ErrorMessage, HostName, LoginName, ExecutionTime, MainRunID)
		SELECT OBJECT_NAME(@@PROCID),'You must enter valid local database name instead - ' + ISNULL(N' instead - ' + QUOTENAME(@DatabaseName),N'') ,HOST_NAME(),@LoginName,GETDATE(),@RunningID;  
		RETURN -1;
	END
	DECLARE @sqlCmd NVARCHAR(MAX);

	SELECT	@sqlCmd = N'
	;WITH FindIfObjectRelevant AS 
		(
			SELECT TOP(1) ISNULL([ObjectID],object_id) object_id FROM [' + DB_NAME() + '].[Background].[Inner_sql_modules] LEFT JOIN ' + @DBName + 'sys.objects ON OBJECT_ID(''' + @DBName + '''+[FullObjectName]) = object_id
			WHERE	[MainRunID] = @RunningID
					AND RTRIM(LTRIM(REPLACE(REPLACE(
					[' + DB_NAME() + '].[dbo].[ufn_Util_CLR_RegexReplace](definition,N''(--.*)|(((\/\*)[\w\W]*?(\*\/)))'','''',0), CHAR(10), ''''), CHAR(13), '' '')))  LIKE ''%DECRYPTBYKEYAUTOCERT%''
		),Per AS
		(
			SELECT *
			FROM   (
					VALUES   (''EncryptionGDPRCert'', ''CERTIFICATE'', ''CONTROL'')
							,(''EncryptionGDPRCert_BAK'', ''CERTIFICATE'', ''CONTROL'')
					) V (ObjectName, ObjectType, PermissionName)
		),Roles AS 
		(		
		SELECT dp.name AS principal_name, 
				p.grantee_principal_id AS princ_id,
				p.major_id,                      
				dp.type_desc AS principal_type_desc,
				p.class_desc,
				f.object_id,
				CASE p.class_desc
						        WHEN ''DATABASE'' THEN @DatabaseName
						        WHEN ''SCHEMA'' THEN OBJECT_SCHEMA_NAME(p.major_id, '+ CONVERT(NVARCHAR(5),@DB_ID)+')
						        WHEN ''OBJECT_OR_COLUMN'' THEN OBJECT_SCHEMA_NAME(p.major_id, '+ CONVERT(NVARCHAR(5),@DB_ID)+') + ''.'' + OBJECT_NAME(p.major_id,'+ CONVERT(NVARCHAR(5),@DB_ID)+ ')
						        ELSE NULL END 
						                    AS object_name,
				p.permission_name,
				p.state_desc AS permission_state_desc                                        
		FROM     ' + @DBName + 'sys.database_permissions p
				INNER JOIN ' + @DBName + 'sys.database_principals dp ON p.grantee_principal_id = dp.principal_id
				CROSS JOIN FindIfObjectRelevant f
		WHERE  p.major_id = f.object_id
			)
		INSERT [' + DB_NAME() + '].dbo.App_Exception(MainRunID, DatabaseName, ObjectName, Type, ColumnName, ConstraintName, Message, URL, Severity, ErrorID)
		SELECT	
			@RunningID,
			@DatabaseName DatabaseName,
			r.object_name ObjectName,
			''DesignStandard'' Type,
			NULL ColumnName,
			''CERTIFICATE'' ConstraintName,
			REPLACE(REPLACE(REPLACE(@Message, ''$PERMISSION_TYPE$'',pe.PermissionName), ''$OBJECT_TYPE$'',pe.ObjectType), ''$OBJECT_NAME$'', [cert].name) AS Message,
			@URL_Reference URL,
			@SeverityName Severity,
			@CheckID
		FROM Per Pe
			CROSS JOIN Roles r 
			LEFT JOIN ' + @DBName + 'sys.certificates [cert] ON cert.name = Pe.ObjectName
			LEFT JOIN ' + @DBName + 'sys.database_permissions p ON p.major_id = [cert].[certificate_id] 
				AND p.class_desc = pe.ObjectType
				AND p.grantee_principal_id = r.princ_id
			LEFT JOIN ' + @DBName + 'sys.database_principals dp ON p.grantee_principal_id = dp.principal_id
				AND dp.type = ''R''
				AND r.principal_name = dp.name
		WHERE  dp.name IS NULL;	
		 '	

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

