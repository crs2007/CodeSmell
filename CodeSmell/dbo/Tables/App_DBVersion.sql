CREATE TABLE [dbo].[App_DBVersion] (
    [ID]      INT           NOT NULL,
    [Version] NVARCHAR (25) NOT NULL
);
GO

ALTER TABLE [dbo].[App_DBVersion]
    ADD CONSTRAINT [PK_App_DBVersion] PRIMARY KEY CLUSTERED ([ID] ASC);
GO

