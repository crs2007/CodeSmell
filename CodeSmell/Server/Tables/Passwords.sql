CREATE TABLE [Server].[Passwords] (
    [Password] VARCHAR (50) NOT NULL,
 CONSTRAINT [PK_Passwords] PRIMARY KEY CLUSTERED ([Password] ASC)
);
GO

EXECUTE sp_addextendedproperty @name = N'Description', @value = N'Passwords table', @level0type = N'SCHEMA', @level0name = N'Server', @level1type = N'TABLE', @level1name = N'Passwords';
GO

