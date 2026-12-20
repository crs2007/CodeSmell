CREATE TABLE [Background].[Inner_sql_ObjectNameRegex] (
    [ID]                  INT             NOT NULL,
    [FullObjectName]      [sysname]       NOT NULL,
    [SearchRegexMethodID] INT             NOT NULL,
    [ObjectName]          [sysname]       NOT NULL,
    [MainRunID]           INT             NOT NULL,
    [Regex]               NVARCHAR (1000) NULL,
    [NotIn_RegexPettern]  NVARCHAR (1000) NULL,
    [CodeTypeID]          TINYINT         NULL
);
GO

CREATE CLUSTERED INDEX [CIX_Inner_sql_ObjectNameRegex]
    ON [Background].[Inner_sql_ObjectNameRegex]([MainRunID] ASC) WITH (DATA_COMPRESSION = PAGE);
GO

