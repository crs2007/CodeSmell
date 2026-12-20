CREATE TABLE [History].[Debug_DetailRun] (
    [ID]            BIGINT         IDENTITY (1, 1) NOT NULL,
    [MainRunID]     INT            NOT NULL,
    [CatalogNumber] NVARCHAR (255) NULL,
    [Topic]         NVARCHAR (255) NULL,
    [StartDate]     DATETIME       NOT NULL,
    [EndDate]       DATETIME       NULL,
    [HHMMSS]        AS             ([Util].[UDF_ConvertTimeToHHMMSS](datediff_big(second,[StartDate],[EndDate]),'second'))
);
GO

ALTER TABLE [History].[Debug_DetailRun]
    ADD CONSTRAINT [PK_Debug_DetailRun] PRIMARY KEY CLUSTERED ([ID] ASC);
GO

ALTER TABLE [History].[Debug_DetailRun]
    ADD CONSTRAINT [FK_Debug_DetailRun_App_MainRun] FOREIGN KEY ([MainRunID]) REFERENCES [History].[App_MainRun] ([ID]);
GO

CREATE NONCLUSTERED INDEX [IX_Debug_DetailRun_MainRunID]
    ON [History].[Debug_DetailRun]([MainRunID] ASC) WITH (DATA_COMPRESSION = PAGE);
GO

