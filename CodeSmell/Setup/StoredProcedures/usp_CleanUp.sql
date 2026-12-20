-- =============================================
-- Author:		Sharon
-- Create date: 16/07/2018
--				On: 30/07/2021 ; By: sharonr
--					ALTER - Adds cleaning from [Background].[Inner_sql_DefinitionRegex]/Inner_sql_modules/Inner_sql_ObjectNameRegex and [dbo].[App_Exception]

-- Description:	CleanUp.
-- =============================================
CREATE PROCEDURE Setup.usp_CleanUp
AS
BEGIN
	SET NOCOUNT ON;
	
	IF EXISTS(SELECT TOP (1) 1 FROM sys.server_principals WHERE name = 'CodeSmell')
	BEGIN
	    DROP LOGIN [CodeSmell];
	END

	IF EXISTS (SELECT TOP (1) 1 FROM msdb.dbo.sysjobs WHERE name = N'CodeSmell::Cleanup') 
	BEGIN
	    EXECUTE msdb.dbo.sp_delete_job @job_name = N'CodeSmell::Cleanup', @delete_unused_schedule=1;
	END
END
GO

