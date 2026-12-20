CREATE TYPE [dbo].[IgnoreList] AS TABLE (
    [ErrorID]    INT            NOT NULL,
    [ObjectName] NVARCHAR (255) NOT NULL);
GO

