CREATE VIEW [dbo].[vw_Error_SQL_Server_2008] AS
	SELECT	E.ID ,
			E.Name ,
			E.Message ,
			E.URL_Reference ,
			E.IsCheckOnProcName,
			RP.Regex,
			v.Version
	FROM	dbo.App_Error E
			INNER JOIN dbo.App_CL_ErrVerPet CL ON E.ID = CL.ErrorID
			INNER JOIN dbo.App_DBVersion V ON e.DBVersionID = V.ID
			INNER JOIN dbo.App_RegexPattern RP ON RP.ID = CL.RegexPetternID
	WHERE	V.ID <= 10
			AND E.IsActive = 1
	UNION ALL 
	SELECT	ID ,
	        Name ,
	        Message ,
	        URL_Reference ,
	        CAST(NULL AS BIT) IsCheckOnProcName,
			CAST(NULL AS NVARCHAR(1000)) Regex,
			'ALL' Version
	FROM	[dbo].[App_GeneralCheck]
	WHERE	IsActive = 1
GO

