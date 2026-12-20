CREATE TABLE [dbo].[App_ParameterSnapshot] (
    [DatabaseName]  SYSNAME       NOT NULL,
    [ObjectID]      INT           NOT NULL,
    [ParameterName] SYSNAME       NOT NULL,
    [CapturedAt]    DATETIME      NOT NULL CONSTRAINT [DF_App_ParameterSnapshot_CapturedAt] DEFAULT (GETDATE()),
    CONSTRAINT [PK_App_ParameterSnapshot] PRIMARY KEY CLUSTERED ([DatabaseName], [ObjectID], [ParameterName])
);
GO
