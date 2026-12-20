CREATE VIEW [Debug].vw_MissingSPConfiguration
AS
	SELECT	CONCAT(s.name,'.',p.name) [Missing SP Configuration]
	FROM	sys.schemas s
			INNER JOIN sys.procedures p ON p.schema_id = s.schema_id
			LEFT JOIN dbo.App_GeneralCheck gc ON gc.Name = CONCAT(s.name,'.',p.name)
	WHERE	gc.ID IS NULL
			AND s.name = 'dbo'
			AND p.is_ms_shipped = 0
			AND p.name NOT IN (
			N'usp_SQLskills_ExposeColsInIndexLevels_INCLUDE_UNORDERED',
			N'usp_SQLskills_SQL2008_finddupes_helpindex',
			N'usp_msdb_DeleteBackupHistory',
			N'usp_msdb_DeleteJobHistory',
			N'usp_msdb_DeleteMailHistory',
			N'usp_msdb_DeleteHistory',
			N'usp_App_RunCheck',
			N'usp_App_RunValidationCheckOnSP',
			N'usp_App_TestSP_SupposedToFail',
			N'sp_upgraddiagrams',
			N'sp_helpdiagrams',
			N'sp_helpdiagramdefinition',
			N'sp_creatediagram',
			N'sp_renamediagram',
			N'sp_alterdiagram',
			N'sp_dropdiagram',
			N'usp_App_RunCheck_Object',
			N'usp_Database_LastLogBackup'
			);
GO

