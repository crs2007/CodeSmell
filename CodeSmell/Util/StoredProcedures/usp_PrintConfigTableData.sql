CREATE PROCEDURE [Util].[usp_PrintConfigTableData]
WITH EXECUTE AS OWNER
AS
------------------------------------------------------------------
-- Application Module:	Utilities
-- Procedure Name:		Util.USP_PrintConfigTableData		
-- Created:				31/07/2021
-- Author:				sharonr
-- Description:			this sp Prints data from importent tables.
--
-- Updates: 
--	On: 13/08/2026 ; By: sharonr
--		FIX:Tables are scripted in FK dependency order (parents first)
--		
--
--
------------------------------------------------------------------
BEGIN
	SET NOCOUNT ON;

	DECLARE	@crlf		NVARCHAR(5) = CHAR(13) + CHAR(10);
	DECLARE @TableName	sysname,
			@Script		NVARCHAR(MAX),
			@FullScript NVARCHAR(MAX) = CONCAT(N'USE [',DB_NAME(),'];',@crlf,N'GO',@crlf,N'SET NOCOUNT ON;',@crlf,N'GO',@crlf,N'--This page is result of ',OBJECT_SCHEMA_NAME(@@PROCID),'.',OBJECT_NAME(@@PROCID),@crlf);

	DECLARE curTableName CURSOR FAST_FORWARD READ_ONLY FOR 
	SELECT	s.name + '.' + t.name
	FROM	(VALUES
				(1 , N'App_CodeType'),
				(2 , N'App_DBVersion'),
				(3 , N'App_enum_SearchRegexMethod'),
				(4 , N'App_Severity'),
				(5 , N'App_SubjectGroup'),
				(6 , N'App_RegexPattern'),
				(7 , N'App_Error'),
				(8 , N'App_GeneralCheck'),
				(9 , N'App_CL_ErrVerPet'),
				(10, N'App_SQLServerVersion'),
				(11, N'Setup_GlobalParameter'),
				(12, N'TriggerEvent'),
				(13, N'Passwords'),
				(14, N'VM_MemoryOverhead')
			) o (SortOrder, TableName)	-- a referenced table must be merged before the table that references it
			INNER JOIN sys.tables t ON t.name = o.TableName
			INNER JOIN sys.schemas s ON s.schema_id = t.schema_id
	ORDER BY o.SortOrder;
	OPEN curTableName;

	FETCH NEXT FROM curTableName INTO @TableName;

	WHILE @@FETCH_STATUS = 0
	BEGIN
		SELECT @Script = NULL;
		EXECUTE [Util].[usp_ScriptTableData] @I_TableName = @TableName,			-- sysname
											 @I_PrintOutput = 0,			-- bit
											 @O_Script = @Script OUTPUT;
		SELECT @FullScript = @FullScript + '
' + ISNULL(@Script,'');
		FETCH NEXT FROM curTableName INTO @TableName;
	END

	CLOSE curTableName;
	DEALLOCATE curTableName;

	EXECUTE [Util].[usp_PrintMax] @FullScript;
END
GO

