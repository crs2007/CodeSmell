CREATE PROCEDURE [Util].[usp_clr_ExecuteByDotNet]
@ServerName NVARCHAR (128) NULL, @DatabaseName NVARCHAR (128) NULL, @LoginName NVARCHAR (128) NULL, @Password NVARCHAR (128) NULL, @TSQL NVARCHAR (MAX) NULL, @Timeout INT NULL, @Duration INT NULL OUTPUT
AS EXTERNAL NAME [CLR_Util].[CLR_Util.StoredProcedures].[usp_clr_ExecuteByDotNet]
GO

