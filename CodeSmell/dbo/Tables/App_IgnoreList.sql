CREATE TABLE [dbo].[App_IgnoreList] (
    [Value]     [sysname] NOT NULL,
    [ValueType] [sysname] NOT NULL,
    CONSTRAINT [PK_App_IgnoreList] PRIMARY KEY CLUSTERED ([Value] ASC, [ValueType] ASC)
);
GO

