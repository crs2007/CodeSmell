CREATE TABLE [dbo].[Setup_GlobalParameter] (
    [ID]    INT            NOT NULL,
    [Name]  NVARCHAR (255) NOT NULL,
    [Value] NVARCHAR (255) NOT NULL
);
GO

ALTER TABLE [dbo].[Setup_GlobalParameter]
    ADD CONSTRAINT [PK_Setup_GlobalParameter] PRIMARY KEY CLUSTERED ([ID] ASC);
GO

