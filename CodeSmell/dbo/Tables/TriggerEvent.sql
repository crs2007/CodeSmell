CREATE TABLE [dbo].[TriggerEvent] (
    [ID]          INT          NOT NULL,
    [Name]        VARCHAR (50) NOT NULL,
    [BitmaskFlag] INT          NOT NULL,
    [ObjectType]  VARCHAR (2)  NOT NULL,
 CONSTRAINT [PK_TriggerEvent] PRIMARY KEY CLUSTERED ([ID] ASC)
);
GO

CREATE NONCLUSTERED INDEX [IX_TriggerEvent]
    ON [dbo].[TriggerEvent]([Name] ASC)
    INCLUDE([BitmaskFlag]);
GO

EXECUTE sp_addextendedproperty @name = N'Description', @value = N'Trigger Event table', @level0type = N'SCHEMA', @level0name = N'dbo', @level1type = N'TABLE', @level1name = N'TriggerEvent';
GO

