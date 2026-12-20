CREATE TABLE [History].[App_MainRunParameters] (
    [MainRunID]             INT            NOT NULL,
    [DatabaseName]          [sysname]      NOT NULL,
    [StartDate]             DATE           NULL,
    [EndDate]               DATE           NULL,
    [ObjectName]            [sysname]      NULL,
    [Detail]                BIT            NULL,
    [Part1]                 BIT            NULL,
    [CollectProcDefinition] BIT            NULL,
    [CollectProcName]       BIT            NULL,
    [Code]                  NVARCHAR (MAX) NULL,
    [Debug]                 BIT            NULL,
    [LoginName]             [sysname]      NULL,
    [EventType]             VARCHAR (50)   NULL
);
GO

ALTER TABLE [History].[App_MainRunParameters]
    ADD CONSTRAINT [PK_MainRunParameters] PRIMARY KEY CLUSTERED ([MainRunID] ASC) WITH (FILLFACTOR = 100);
GO

