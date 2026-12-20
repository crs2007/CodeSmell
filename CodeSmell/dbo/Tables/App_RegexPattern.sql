CREATE TABLE [dbo].[App_RegexPattern] (
    [ID]    INT             NOT NULL,
    [Regex] NVARCHAR (1000) NOT NULL
);
GO

ALTER TABLE [dbo].[App_RegexPattern]
    ADD CONSTRAINT [PK_App_RegexPattern] PRIMARY KEY CLUSTERED ([ID] ASC) WITH (FILLFACTOR = 100);
GO

