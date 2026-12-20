CREATE TABLE [History].[App_IgnoreList] (
    [ID]           INT            IDENTITY (1, 1) NOT NULL,
    [ObjectName]   NVARCHAR (255) NOT NULL,
    [DatabaseName] [sysname]      NOT NULL,
    [ErrorID]      INT            NOT NULL
);
GO

ALTER TABLE [History].[App_IgnoreList]
    ADD CONSTRAINT [PK_App_IgnoreList] PRIMARY KEY CLUSTERED ([ID] ASC);
GO

