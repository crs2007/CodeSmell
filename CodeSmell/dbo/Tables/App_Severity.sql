CREATE TABLE [dbo].[App_Severity] (
    [ID]   INT       IDENTITY (1, 1) NOT NULL,
    [Name] [sysname] NOT NULL
);
GO

ALTER TABLE [dbo].[App_Severity]
    ADD CONSTRAINT [PK_App_Severity] PRIMARY KEY CLUSTERED ([ID] ASC);
GO

