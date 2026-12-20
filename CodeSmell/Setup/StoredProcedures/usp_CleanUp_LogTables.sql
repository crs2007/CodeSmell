CREATE PROCEDURE [Setup].[usp_CleanUp_LogTables] AS
-- =============================================
-- Author:		Sharon
-- Create date: 16/07/2018
--	  On: 30/07/2021 ; By: sharonr
--		  ALTER - Adds cleaning from [Background].[Inner_sql_DefinitionRegex]/Inner_sql_modules/Inner_sql_ObjectNameRegex and [dbo].[App_Exception]
--    On: 19/07/2022 ; By: sharonr
--        ALTER: Adds cleaning from [History].[App_MainRunParameters]
--    On: 18/10/2022 ; By: sharonr
--        ALTER: Adds cleaning from [History].[Debug_DetailRun]
--
-- Description:	CleanUp.
-- =============================================
BEGIN
	SET NOCOUNT ON;
	
	-- Clean Log Table
	TRUNCATE TABLE dbo.Mng_ApplicationErrorLog;
	TRUNCATE TABLE History.App_DetailRun;
	TRUNCATE TABLE [History].[App_MainRunParameters];
	TRUNCATE TABLE [dbo].[App_Exception];
	TRUNCATE TABLE [Background].[Inner_sql_ObjectNameRegex];
	TRUNCATE TABLE [Background].[Inner_sql_modules];
	TRUNCATE TABLE [Background].[Inner_sql_DefinitionRegex];
	TRUNCATE TABLE [History].[Debug_DetailRun];
	
	DELETE History.App_MainRun;
END
GO

