CREATE TABLE [Server].[VM_MemoryOverhead] (
    [VM_Memory_MB_From] INT        NOT NULL,
    [VM_Memory_MB_Till] INT        NOT NULL,
    [vCPU]              INT        NOT NULL,
    [Memory_MB]         FLOAT (53) NOT NULL,
 CONSTRAINT [PK_VM_MemoryOverhead] PRIMARY KEY CLUSTERED ([vCPU] ASC, [VM_Memory_MB_From] ASC, [VM_Memory_MB_Till] ASC)
);
GO
EXECUTE sp_addextendedproperty @name = N'Description', @value = N'VM Memory Overhead table', @level0type = N'SCHEMA', @level0name = N'Server', @level1type = N'TABLE', @level1name = N'VM_MemoryOverhead';

