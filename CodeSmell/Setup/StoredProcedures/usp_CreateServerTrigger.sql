-- =============================================
-- Author:		Sharon
-- Create date: 27/12/2018
-- Update Date: 05/07/2021 Update the logic
--				31/10/2021  Change at order - delete first, than create
--				10/11/2026  Preserve original code-object validation errors and report target and transaction details
-- Description:	usp_CreateServerTrigger
-- =============================================
CREATE PROCEDURE [Setup].[usp_CreateServerTrigger]
	@I_Debug BIT = 0
AS
BEGIN
	SET NOCOUNT ON;
	
	DECLARE @cmd NVARCHAR(MAX) = '',
			@Print NVARCHAR(2048),
			@TriggerName sysname = N'str_CodeSmell_PObjectChange';


	IF EXISTS ( SELECT	TOP (1) 1
	FROM	master.sys.server_triggers
	WHERE	name LIKE 'str_CodeSmell_%'
	)
	BEGIN
		SELECT	@cmd += 'DROP TRIGGER [' + name + '] ON ALL SERVER;
'
		FROM	master.sys.server_triggers
		WHERE	name LIKE 'str_CodeSmell_%';
	    IF @I_Debug = 1 PRINT @cmd;
		ELSE EXECUTE sys.sp_executesql @cmd;
	END

	SELECT @cmd = CONCAT('CREATE TRIGGER ',QUOTENAME(@TriggerName),' 	
	ON ALL SERVER FOR CREATE_TABLE
---------------------------------------------------------------------------------------
-- #####					DEV ONLY!!!											#### --
---------------------------------------------------------------------------------------
-- Application Module:	CodeSmell
-- Procedure Name:		',@TriggerName,'
-- Create date:			',CONVERT(VARCHAR(25),GETDATE(),121),'
-- Author:				sharonr
-- Description:			this trigger will raise alerts for changes in marked objects
--
-- Updates : 
--	On: 31/10/2021	By: sharonr
--		Added support to  IIF(DatabaseName = '''',''master'',DatabaseName)
--	
--
---------------------------------------------------------------------------------------
-- #####					DEV ONLY!!!											#### --
---------------------------------------------------------------------------------------
AS
BEGIN
	SET NOCOUNT ON
	SET ANSI_WARNINGS ON			 			 		
	DECLARE @Alert			VARCHAR(1000) = ''### Server Trigger ',@TriggerName,''',
			@ObjectName		sysname,
			@DatabaseName	sysname,
			@Code			NVARCHAR(MAX),
			@Date			DATE = GETDATE();

	BEGIN TRY
			
		IF EXISTS(--CodeSmell
			SELECT TOP (1) 1 FROM [CodeSmell].[dbo].Setup_Players P WHERE APP_NAME() = P.APP_NAME AND HOST_NAME() LIKE P.HOST_NAME
			)
		BEGIN
			;WITH EventCTE AS
			(
				SELECT	EVENTDATA()		ED
			),
			ObjectCTE AS
			(
				SELECT	ISNULL(x.value(''DatabaseName[1]'',	''sysname''),''master'')		DatabaseName,
						CONCAT(x.value(''SchemaName[1]'', ''sysname'')	, ''.'', x.value(''ObjectName[1]'', ''sysname'')) ObjectName,
						x.value(''TSQLCommand[1]'', ''nvarchar(MAX)'') Command
				FROM	EventCTE
						CROSS APPLY ED.nodes(''EVENT_INSTANCE[1]'') T(x)		
			)			
			--INSERT db_workspace.dbo.XXX20180805 (datetimeX, UserName, Prog,DatabaseName,ObjectName,HostName) 
			SELECT	@DatabaseName	= IIF(DatabaseName = '''',''master'',DatabaseName),
					@ObjectName		= ObjectName,
					@Code			= Command
			FROM	ObjectCTE;
			--WAITFOR DELAY ''00:00:10.000''
			IF LEN(@Code) > 10 AND @DatabaseName != ''master''
			BEGIN
				EXECUTE [CodeSmell].[dbo].[usp_App_RunCheck_Object] @DatabaseName, @Date,@Date, @ObjectName, 0;
			END
				
		END

	END TRY
	BEGIN CATCH			
		SET @Alert = CONCAT(@Alert, '' failed: '', ERROR_MESSAGE(), '' (line: '', ERROR_LINE(), '')'')
		PRINT @Alert
	END CATCH
END;');	
	BEGIN TRY		
	    IF @I_Debug = 1 PRINT @cmd;
		ELSE EXECUTE sys.sp_executesql @cmd;
	END TRY
	BEGIN CATCH
		SELECT @Print = CONCAT('Failed creating ',@TriggerName,'. Error - ',ERROR_MESSAGE());
		RAISERROR (@Print,16,1);
	END CATCH
	---------------------------------------------------
	
	SET @TriggerName = N'str_CodeSmell_ObjectChange';

	SELECT @cmd = CONCAT('CREATE TRIGGER ',QUOTENAME(@TriggerName),' 	
	ON ALL SERVER FOR CREATE_PROCEDURE, ALTER_PROCEDURE, CREATE_TRIGGER, ALTER_TRIGGER, CREATE_FUNCTION, ALTER_FUNCTION
---------------------------------------------------------------------------------------
-- #####					DEV ONLY!!!											#### --
---------------------------------------------------------------------------------------
-- Application Module:	CodeSmell
-- Procedure Name:		',@TriggerName,'
-- Create date:			',CONVERT(VARCHAR(25),GETDATE(),121),'
-- Author:				sharonr
-- Description:			this trigger will raise alerts for changes in marked objects
--
-- Updates :
--	On: 07/07/2020; By: sharonr
--			Adds support with @LoginName
--
--	On: 13/08/2020	By: sharonr
--		Added suport of get outpot to PARSI via SQLCMD
--		New output parameter @O_SQLCMDError
--
--	On: 02/07/2021	By: sharonr
--		Added @I_EventType to activate test only on specific event
--
--	On: 31/10/2021	By: sharonr
--		Added support to  IIF(DatabaseName = '''',''master'',DatabaseName)
--
--	On: 10/11/2026
--		Report target, event, SQL error and transaction details; rethrow the original validation error
--
---------------------------------------------------------------------------------------
-- #####					DEV ONLY!!!											#### --
---------------------------------------------------------------------------------------
AS
BEGIN
	SET NOCOUNT ON;
	SET ANSI_WARNINGS ON;
	SET XACT_ABORT ON;
	IF SESSION_CONTEXT(N''IgnoreCodeSmell'') = N''1''
	BEGIN
		PRINT(''Ignoring Code Smell'');
		RETURN;
	END		 			 		
	DECLARE @Alert			NVARCHAR(2048) = N''### Server Trigger ',@TriggerName,''',
			@ObjectName		sysname,
			@DatabaseName	sysname,
			@Code			NVARCHAR(MAX),
			@LoginName		sysname,
			@O_SQLCMDError	NVARCHAR(2048),
			@EventType		VARCHAR(50);

	BEGIN TRY
			
		IF EXISTS(--CodeSmell
			SELECT TOP (1) 1 FROM [CodeSmell].[dbo].Setup_Players P WHERE APP_NAME() = P.APP_NAME AND HOST_NAME() LIKE P.HOST_NAME
			)
		BEGIN
			;WITH EventCTE AS
			(
				SELECT	EVENTDATA()		ED
			),
			ObjectCTE AS
			(
				SELECT	ISNULL(x.value(''DatabaseName[1]'',	''sysname''),''master'') DatabaseName,
						CONCAT(x.value(''SchemaName[1]'', ''sysname'')	, ''.'', x.value(''ObjectName[1]'', ''sysname'')) ObjectName,
						x.value(''TSQLCommand[1]'', ''nvarchar(MAX)'') Command, 
						x.value(''LoginName[1]'', ''varchar(256)'') LoginName,
						x.value(''EventType[1]'',	 ''varchar(50)'')EventType
				FROM	EventCTE
						CROSS APPLY ED.nodes(''EVENT_INSTANCE[1]'') T(x)		
			)			
			--INSERT db_workspace.dbo.XXX20180805 (datetimeX, UserName, Prog,DatabaseName,ObjectName,HostName) 
			SELECT	@DatabaseName	= IIF(DatabaseName = '''',''master'',DatabaseName),
					@ObjectName		= ObjectName,
					@Code			= Command,
					@LoginName		= LoginName,
					@EventType		= EventType
			FROM	ObjectCTE;
			--WAITFOR DELAY ''00:00:10.000''
			IF LEN(@Code) > 105 AND @DatabaseName != ''master''
			BEGIN
				EXECUTE [CodeSmell].[dbo].[usp_App_RunValidationCheckOnSP] @DatabaseName, @ObjectName, @Code, @LoginName, @O_SQLCMDError OUTPUT,@EventType;
				IF @O_SQLCMDError IS NOT NULL
				BEGIN
					RAISERROR (N''%s'', 16, 1, @O_SQLCMDError);
				END
			END
				
		END

																 														 
	END TRY
	BEGIN CATCH	
		SET @Alert = CONCAT(@Alert, N'' failed. Target='', QUOTENAME(@DatabaseName), N''.'', @ObjectName,
			N''; Event='', @EventType, N''; SessionID='', @@SPID,
			N''; Error='', ERROR_NUMBER(), N''; Procedure='', COALESCE(ERROR_PROCEDURE(), N''(dynamic SQL)''),
			N''; Line='', ERROR_LINE(), N''; XACT_STATE='', XACT_STATE(), N''; TranCount='', @@TRANCOUNT,
			N''; '', LEFT(ERROR_MESSAGE(), 1000));
		RAISERROR(N''%s'', 10, 1, @Alert) WITH NOWAIT;
		THROW;
	END CATCH			 				 
END;');
	
	BEGIN TRY
	    IF @I_Debug = 1 PRINT @cmd;
		ELSE EXECUTE sys.sp_executesql @cmd;
	END TRY
	BEGIN CATCH
		SELECT @Print = CONCAT('Failed creating ',@TriggerName,'. Error - ',ERROR_MESSAGE());
		RAISERROR (@Print,16,1);
	END CATCH
END
GO

