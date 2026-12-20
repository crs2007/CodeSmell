CREATE TABLE [dbo].[App_GeneralCheck] (
    [ID]                   INT            NOT NULL,
    [Name]                 NVARCHAR (255) NOT NULL,
    [IsActive]             BIT            NOT NULL,
    [URL_Reference]        VARCHAR (512)  NULL,
    [SubjectGroupID]       INT            NULL,
    [DBVersionID]          INT            NOT NULL,
    [SeverityID]           INT            NULL,
    [IsOnSingleObject]     BIT            NOT NULL,
    [IsOnSingleObjectOnly] BIT            NOT NULL,
    [IsPhysicalObject]     BIT            NOT NULL,
    [Message]              VARCHAR (1000) NULL,
    [TriggerEvent_Bitmask] INT            NULL,
    [TestOrder]            INT            NOT NULL
);
GO

ALTER TABLE [dbo].[App_GeneralCheck]
    ADD CONSTRAINT [FK_App_GeneralCheck_App_Severity] FOREIGN KEY ([SeverityID]) REFERENCES [dbo].[App_Severity] ([ID]);
GO

ALTER TABLE [dbo].[App_GeneralCheck]
    ADD CONSTRAINT [DF_App_GeneralCheck_IsPhysicalObject] DEFAULT ((0)) FOR [IsPhysicalObject];
GO

ALTER TABLE [dbo].[App_GeneralCheck]
    ADD CONSTRAINT [DF_App_GeneralCheck_IsOnSingleObject] DEFAULT ((0)) FOR [IsOnSingleObject];
GO

ALTER TABLE [dbo].[App_GeneralCheck]
    ADD CONSTRAINT [DF_App_GeneralCheck_IsOnSingleObjectOnly] DEFAULT ((0)) FOR [IsOnSingleObjectOnly];
GO

ALTER TABLE [dbo].[App_GeneralCheck]
    ADD CONSTRAINT [DF_App_GeneralCheck_TestOrder] DEFAULT ((255)) FOR [TestOrder];
GO

ALTER TABLE [dbo].[App_GeneralCheck]
    ADD CONSTRAINT [PK_App_GeneralCheck] PRIMARY KEY CLUSTERED ([ID] ASC) WITH (FILLFACTOR = 100);
GO

