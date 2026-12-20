# CodeSmell

> Automated SQL Server code review and quality enforcement for development teams.

**CodeSmell** is a SQL Server database solution that acts as a real-time code reviewer for your SQL Server environment. It detects code smells, design violations, deprecated patterns, security gaps, and performance anti-patterns — either on demand or automatically via server triggers whenever a developer creates or alters a database object.

---

## Table of Contents

- [Key Features](#key-features)
- [How It Works](#how-it-works)
- [Architecture](#architecture)
- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Usage](#usage)
  - [Database-Wide Scan](#database-wide-scan)
  - [Single Object Validation](#single-object-validation)
  - [Inline Code Validation](#inline-code-validation)
  - [Server-Level Checks](#server-level-checks)
  - [Automatic Enforcement via Server Triggers](#automatic-enforcement-via-server-triggers)
  - [Bypassing CodeSmell](#bypassing-codesmell)
- [Check Categories](#check-categories)
  - [Design Standards](#design-standards)
  - [Schema & Deprecation](#schema--deprecation)
  - [Database Health](#database-health)
  - [Index Optimization](#index-optimization)
  - [Regex-Based Code Pattern Checks](#regex-based-code-pattern-checks)
  - [Server-Level Checks](#server-level-checks-1)
  - [User-Defined Custom Checks](#user-defined-custom-checks)
- [Configuration](#configuration)
  - [Setup Players (Who to Monitor)](#setup-players-who-to-monitor)
  - [General Check Registry](#general-check-registry)
  - [Ignore & Exclusion Lists](#ignore--exclusion-lists)
  - [Severity Levels](#severity-levels)
  - [SQL Server Version Filtering](#sql-server-version-filtering)
- [Adding Custom Checks](#adding-custom-checks)
  - [Adding a Hardcoded Check](#adding-a-hardcoded-check)
  - [Adding a Regex-Based Check](#adding-a-regex-based-check)
- [History & Auditing](#history--auditing)
- [Project Structure](#project-structure)
- [Technology Stack](#technology-stack)
- [Disclaimer & License](#disclaimer--license)

---

## Key Features

- **60+ built-in checks** covering naming conventions, deprecated syntax, performance anti-patterns, index issues, GDPR compliance, and more
- **Real-time enforcement** — integrates via SQL Server DDL triggers to validate code at CREATE/ALTER time
- **Regex + SQL hybrid engine** — combines declarative regex pattern matching (via CLR) with procedural SQL-based checks
- **Version-aware** — checks are filtered by SQL Server version (2005–2019+), so only relevant rules execute
- **Configurable without code changes** — enable/disable checks, adjust severity, add exclusions, all through configuration tables
- **Full audit trail** — every execution is logged with who ran it, what was checked, and what was found
- **Extensible** — add new checks by creating a stored procedure and registering it in a configuration table

---

## How It Works

```
Developer runs CREATE / ALTER PROCEDURE
          │
          ▼
  ┌───────────────────────────┐
  │  DDL Server Trigger       │  ◄── Fires on CREATE/ALTER of procedures,
  │  str_CodeSmell_ObjectChange│      functions, triggers, and tables
  └───────────┬───────────────┘
              │
              ▼
  ┌───────────────────────────┐
  │  Code Extraction &        │  Strips comments (-- and /* */) and
  │  Cleaning (CLR Regex)     │  string literals from the source code
  └───────────┬───────────────┘
              │
              ▼
  ┌───────────────────────────────────────────┐
  │  Phase 1: Hardcoded Checks                │  Runs stored procedures registered
  │  (App_GeneralCheck table → dynamic EXEC)  │  in the configuration table
  ├───────────────────────────────────────────┤
  │  Phase 2: Regex Pattern Checks            │  Applies regex patterns from
  │  (App_CL_ErrVerPet + App_RegexPettern)    │  config against cleaned code
  ├───────────────────────────────────────────┤
  │  Phase 3: Hardcoded Context Checks        │  Cross-developer modification
  │  (Previous modifications, comments, etc.) │  tracking and documentation rules
  └───────────┬───────────────────────────────┘
              │
              ▼
  ┌───────────────────────────┐
  │  Results                  │  Findings inserted to History tables;
  │  (RAISERROR if errors)    │  errors raised back to the developer
  └───────────────────────────┘
```

---

## Architecture

### Schema Organization

| Schema | Purpose |
|--------|---------|
| `dbo` | Core engine — check procedures, configuration tables, views, CLR functions |
| `Setup` | Installation and maintenance — startup, server trigger creation, monitoring |
| `Server` | Server-level checks (passwords, VM memory, etc.) |
| `History` | Execution audit trail — run logs, detailed findings, ignore lists |
| `Background` | Working tables used during check execution (cleaned code storage) |
| `Util` | Utility functions — HTML table generation, email, CLR regex wrappers |

### Key Components

| Component | Description |
|-----------|-------------|
| `usp_App_RunCheck` | Main orchestrator — runs all registered checks against a target database |
| `usp_App_RunCheck_Object` | Runs physical-object checks (tables) against a single object |
| `usp_App_RunValidationCheckOnSP` | Wrapper for single-object code validation (used by triggers and SQLCMD) |
| `Background.usp_INNER_PopulateTable` | Extracts and cleans code definitions using CLR regex functions |
| `App_GeneralCheck` | Configuration table — registry of all check procedures |
| `App_CL_ErrVerPet` | Regex check configuration — maps error IDs to regex patterns |
| CLR Assembly (`CodeSmallesCLR`) | .NET regex functions: `RegexMatch`, `RegexReplace`, `RegexSplit`, `RegexIsMatch` |

---

## Prerequisites

- SQL Server 2005 or later (version-aware checks adapt automatically)
- **CLR enabled** on the SQL Server instance (the setup procedure enables this for you)
- `TRUSTWORTHY` set to `ON` on the CodeSmell database (handled by setup)
- SQL Server Agent (for the automated cleanup job)

---

## Installation

### 1. Deploy the Database

Build the solution — it contains two projects: `CodeSmell` (the database) and `CodeSmallesCLR` (the .NET regex assembly, referenced by `CodeSmell`):

```bash
msbuild CodeSmell.sln /t:Build /p:Configuration=Release
```

Then deploy the resulting `CodeSmell.dacpac` to your SQL Server instance. Keep the `CodeSmallesCLR.dacpac`
produced next to it — publishing needs both, with `IncludeCompositeObjects=True`.

### 2. Seed the Configuration Data

Execute the post-deployment data script to populate all check definitions, error messages, severity levels, and regex patterns:

```sql
-- Run the post-deployment script
:r PostDeployment_Data.sql
```

### 3. Run Setup

```sql
EXECUTE [CodeSmell].[Setup].[usp_StatUp];
```

This will:
- Enable `clr enabled` on the server
- Set the CodeSmell database owner to `sa`
- Enable `TRUSTWORTHY` on the database
- Create the `CodeSmell::Cleanup` SQL Agent job (runs daily at 8 PM to clean history)

### 4. (Optional) Enable Automatic Enforcement

To activate real-time code review via DDL triggers:

```sql
EXECUTE [CodeSmell].[Setup].[usp_CreateServerTrigger];
```

This creates two server-level triggers:
- **`str_CodeSmell_ObjectChange`** — fires on `CREATE_PROCEDURE`, `ALTER_PROCEDURE`, `CREATE_TRIGGER`, `ALTER_TRIGGER`, `CREATE_FUNCTION`, `ALTER_FUNCTION`
- **`str_CodeSmell_PObjectChange`** — fires on `CREATE_TABLE`

#### DDL Validation Failures

After deploying error-handling changes, rerun `Setup.usp_CreateServerTrigger` to regenerate the server triggers.
Code-object validation stops on an execution failure or a negative check return code, including during manual scans.
SSMS Messages includes the target database/object, event, check name/ID, run/session IDs, original SQL error metadata,
and transaction state. The original SQL exception is rethrown rather than replaced by a transaction error.
Checks should use bare `THROW;` in their failure handlers; legacy checks that log and return `-1` cannot preserve native exception metadata.

The runner only attempts table logging when the transaction is not uncommittable. These log rows and run history
can still disappear when the caller's transaction rolls back. For diagnostics outside that transaction, an administrator
can execute [output/enable_ddl_error_diagnostics.sql](output/enable_ddl_error_diagnostics.sql) on SQL Server 2012 or later.
This opt-in Extended Events session records CodeSmell messages to the SQL Server log directory, with five 10 MB rollover files.
The SQL Server service account needs write access. Messages may contain object names, logins, and SQL error text;
restrict access to the files. Event delivery is asynchronous and retention is bounded.

Before production deployment, test in disposable CI and CS databases: force a collation conflict inside a check,
verify its original error plus check/target identity in SSMS, verify the DDL is rejected, and verify the event file
retains the diagnostic after rollback. Repeat inside an explicit transaction, for a negative check return code,
for a logging failure, and for a normal policy violation and successful validation.

### 5. Configure Monitored Users

Add the applications and hosts that should be monitored:

```sql
INSERT INTO [CodeSmell].[dbo].[Setup_Players] (APP_NAME, HOST_NAME)
VALUES ('Microsoft SQL Server Management Studio', '%');
```

Only connections matching entries in `Setup_Players` will be checked by the server triggers.

---

## Usage

### Database-Wide Scan

Scan all objects in a database that were created or modified within a date range:

```sql
DECLARE @O_SQLCMDError NVARCHAR(2048);

EXECUTE [CodeSmell].[dbo].[usp_App_RunCheck]
    @I_DataBaseName         = 'YourDatabase',
    @I_StartDate            = '2024-01-01',
    @I_EndDate              = '2025-12-31',
    @I_ObjectName           = NULL,         -- NULL = all objects
    @I_Detail               = 1,            -- 1 = return detailed results
    @I_Part1                = 1,            -- 1 = run hardcoded checks
    @I_CollectProcDefinition = 1,           -- 1 = run regex checks on code
    @I_CollectProcName      = 1,            -- 1 = run regex checks on names
    @I_Code                 = NULL,         -- NULL = read from sys.sql_modules
    @I_Debug                = 0,
    @I_LoginName            = NULL,
    @O_SQLCMDError          = @O_SQLCMDError OUTPUT;

IF @O_SQLCMDError IS NOT NULL
    SELECT @O_SQLCMDError AS [@O_SQLCMDError];
```

### Single Object Validation

Check a specific table or object:

```sql
EXECUTE [CodeSmell].[dbo].[usp_App_RunCheck_Object]
    @I_DataBaseName = 'YourDatabase',
    @I_StartDate    = '2024-01-01',
    @I_EndDate      = '2025-12-31',
    @I_ObjectName   = 'dbo.YourTableName',
    @I_Debug        = 0;
```

### Inline Code Validation

Validate code before deploying it (useful in CI/CD pipelines or SQLCMD scripts):

```sql
DECLARE @O_SQLCMDError NVARCHAR(2048);

EXECUTE [CodeSmell].[dbo].[usp_App_RunValidationCheckOnSP]
    @I_DataBaseName  = 'YourDatabase',
    @I_ObjectName    = 'dbo.usp_YourProcedure',
    @I_Code          = N'CREATE PROCEDURE dbo.usp_YourProcedure AS BEGIN ... END',
    @I_LoginName     = NULL,
    @O_SQLCMDError   = @O_SQLCMDError OUTPUT,
    @I_EventType     = 'CREATE_PROCEDURE';

IF @O_SQLCMDError IS NOT NULL
    SELECT @O_SQLCMDError AS [@O_SQLCMDError];
```

### Server-Level Checks

Run server-wide health checks (passwords, VM memory, etc.):

```sql
EXECUTE [CodeSmell].[Server].[usp_App_RunCheck];
```

### Automatic Enforcement via Server Triggers

When server triggers are enabled, any `CREATE` or `ALTER` of a procedure, function, trigger, or table will automatically run the relevant checks. If violations are found, the developer receives an error message immediately.

### Bypassing CodeSmell

To temporarily bypass checks (e.g., during emergency deployments):

```sql
EXECUTE sys.sp_set_session_context @key = N'IgnoreCodeSmell', @value = N'1';
-- Your DDL statements here (will not be checked)
```

---

## Check Categories

### Design Standards

| Check Procedure | What It Detects |
|-----------------|-----------------|
| `usp_DesignStandard_ColumnLowerLetter` | Column names starting with a lowercase letter |
| `usp_DesignStandard_InvalidPKName` | Primary key names not following `PK_` naming convention |
| `usp_DesignStandard_InvalidFKName` | Foreign key names not following `FK_` naming convention |
| `usp_DesignStandard_InvalidUQName` | Unique constraint names not following `UQ_` naming convention |
| `usp_DesignStandard_UseOfIdentity` | Use of IDENTITY columns (recommends SEQUENCE instead) |
| `usp_DesignStandard_ProcedureBodyCheck` | Procedure definitions that don't start with CREATE (comments before body) |
| `usp_DesignStandard_UnusedPartition` | Partition schemes/functions with no active partitioning |
| `usp_DesignStandard_MissingGDPRSuportMasking` | Suspected sensitive columns without data masking |
| `usp_DesignStandard_MissingGDPRSuportEncryptionOriginalDataType` | Encrypted columns missing `OriginalDataType` extended property |
| `usp_DesignStandards_CheckInputsPrefix` | Parameters not using `@I_` (input), `@O_` (output), `@IO_` (bidirectional) prefixes |
| `usp_DesignStandards_ThreePartNames` | Code referencing objects outside the current database scope |
| `usp_DesignStandards_CleanOldVersionSPs` | Old versions of stored procedures that should be removed |

### Schema & Deprecation

| Check Procedure | What It Detects |
|-----------------|-----------------|
| `usp_Schema_SelectAll` | `SELECT *` usage in stored procedures and views |
| `usp_Schema_BrokenDependencies` | References to objects that don't exist |
| `usp_Schema_ViewDependOnView` | Views that depend on other views (nested views) |
| `usp_Schema_ClustredUniqueidentifier` | Clustered indexes on `UNIQUEIDENTIFIER` columns |
| `usp_Schema_DeprecatedImageType` | Use of deprecated `TEXT`, `NTEXT`, `IMAGE` data types |
| `usp_Schema_IdentCurrentLeft` | Identity columns approaching maximum value |
| `usp_Schema_NotTrustedConstreints` | Foreign keys and check constraints not trusted (WITH NOCHECK) |
| `usp_Schema_PartitionLevelLockEscalation` | Partitioned tables with incorrect lock escalation settings |
| `usp_Schema_QuotedIdentifierOff` | Objects created with `QUOTED_IDENTIFIER OFF` |
| `usp_Schema_SchemaAsUser` | Schemas that share names with database users |
| `usp_Schema_SmallVariableLength` | `VARCHAR(1)` / `VARCHAR(2)` — should use `CHAR` instead |
| `usp_Schema_TimeStampRowversionNullable` | Nullable `TIMESTAMP`/`ROWVERSION` columns |
| `usp_Schema_TriggerWitoutSETNOCOUNT` | Triggers missing `SET NOCOUNT ON` |
| `usp_Schema_FindNonCompileObject` | Objects that fail to compile |
| `usp_Schema_FindPreviousModifications` | Objects recently modified by another developer |
| `usp_Schema_FindMissingCommentFromToday` | Missing change comments with today's date |
| `usp_Schema_FindMissingExecutePermissions` | Stored procedures without EXECUTE permissions granted |
| `usp_Schema_FindMissingPermissionsForDecrypt` | Missing permissions for decryption operations |
| `usp_Schema_FindMissingPermissionsForEncrypt` | Missing permissions for encryption operations |
| `usp_Schema_FindWrapperToPreviousSPVersion` | Wrapper procedures calling old SP versions |
| `usp_Schema_FindErrorOutputNotInRightUse` | Error output parameters not used correctly |
| `usp_Schema_CurrectDatabase` | References to the current database name in code (non-portable) |
| `usp_Schema_DefaultConstraintThatNotRelevant` | Default constraints on nullable columns |

### Database Health

| Check Procedure | What It Detects |
|-----------------|-----------------|
| `usp_Database_BackupLocation` | Backup files stored on the same drive as data files |
| `usp_Database_CheckDB` | Databases where DBCC CHECKDB hasn't run recently |
| `usp_Database_CollationMismatch` | Columns with collation different from the database default |
| `usp_Database_CollationMismatchTempDB` | Database collation different from TempDB |
| `usp_Database_LastBackup` | Databases without a recent full backup |
| `usp_Database_LastLogBackup` | Databases without a recent transaction log backup |
| `usp_Database_LOGFileSize` | Excessively large log files |
| `usp_Database_LOGFileSizeVSDataFileSize` | Log file size exceeds data file size |
| `usp_Database_msdbDataFileSize` | MSDB database exceeding size thresholds |
| `usp_Database_UnusedParameterOnSP` | Stored procedure parameters that are declared but never used |
| `usp_Database_UnusedSP` | Stored procedures that have never been executed |
| `usp_DatabaseValidation_CheckReferncedDB` | References to databases that don't exist on the server |

### Index Optimization

| Check Procedure | What It Detects |
|-----------------|-----------------|
| `usp_Index_FindDisabledIndexes` | Disabled indexes consuming storage with no benefit |
| `usp_Index_FindIndexesNotInUse` | Indexes that have never been used (since last service restart) |
| `usp_Index_FindMissingIndex` | Missing indexes suggested by the query optimizer |
| `usp_Index_FindNunWithManyColumns` | Non-clustered indexes covering more than 50% of table columns |
| `usp_Index_FindOverLength` | Index keys exceeding the maximum allowed byte length |
| `usp_Index_ViewHeap` | Tables without a clustered index (heap tables) |
| `usp_SQLskills_SQL2008_finddupes` | Duplicate indexes (same key columns) |

### Regex-Based Code Pattern Checks

These checks are configured declaratively in the `App_CL_ErrVerPet` table and use CLR regex functions to scan code. Examples include:

| Pattern | Detection |
|---------|-----------|
| `SELECT *` | Explicit column lists required |
| `SET NOCOUNT ON` | Missing in procedures |
| `@@IDENTITY` | Should use `SCOPE_IDENTITY()` |
| `SET ROWCOUNT` | Deprecated in SQL Server 2012+ |
| `CURSOR` without `LOCAL` | Must use `LOCAL` cursors |
| `timestamp` | Deprecated — use `ROWVERSION` |
| `GROUP BY ALL` | Deprecated syntax |
| Table hints without `WITH` | Deprecated syntax |
| `CROSS JOIN` | Flagged for review |
| `sp_addlogin`, `sp_grantlogin`, etc. | 100+ deprecated system procedures |
| `#` / `##` temp object names | Deprecated naming convention |
| `MD2`, `MD4`, `MD5`, `SHA`, `SHA1` | Weak hash algorithms — use `SHA2_256` / `SHA2_512` |
| `UPDATE()` in triggers | Broken for multi-row updates |

### Server-Level Checks

| Check | What It Detects |
|-------|-----------------|
| Password policy | Weak or non-compliant SQL Server login passwords |
| VM Memory Overhead | Virtual machine memory allocation issues |

### User-Defined Custom Checks

The system includes examples of organization-specific checks that can be customized:

| Check Procedure | Purpose |
|-----------------|---------|
| `usp_UserCodeSmells_db_ReplicationNaming` | Replication table naming conventions |
| `usp_UserCodeSmells_db_ReplicationObject` | Objects that should be partitioned for replication |
| `usp_UserCodeSmells_NonCompiledOldVersionSPs` | Non-compiling old SP versions to move to `CanDel` schema |

---

## Configuration

### Setup Players (Who to Monitor)

The `Setup_Players` table controls which application/host combinations are monitored by the server triggers:

```sql
-- Monitor all SSMS connections
INSERT INTO dbo.Setup_Players (APP_NAME, HOST_NAME)
VALUES ('Microsoft SQL Server Management Studio', '%');

-- Monitor a specific application from a specific host
INSERT INTO dbo.Setup_Players (APP_NAME, HOST_NAME)
VALUES ('MyApp', 'DEV-SERVER%');
```

### General Check Registry

Every check procedure is registered in `App_GeneralCheck`:

| Column | Purpose |
|--------|---------|
| `ID` | Unique check identifier |
| `Name` | Name of the stored procedure to execute |
| `IsActive` | `1` = enabled, `0` = disabled |
| `SeverityID` | Links to `App_Severity` (Warning, Error, Critical) |
| `DBVersionID` | Minimum SQL Server version required |
| `IsPhysicalObject` | `1` = table check, `0` = code object check |
| `IsOnSingleObject` | `1` = applicable to single-object runs |
| `Message` | Error message template (supports `$PLACEHOLDERS$`) |
| `TriggerEvent_Bitmask` | Which DDL events trigger this check |
| `TestOrder` | Execution sequence |

Enable or disable a check:

```sql
-- Disable the "unused SP" check
UPDATE dbo.App_GeneralCheck
SET IsActive = 0
WHERE Name = 'dbo.usp_Database_UnusedSP';
```

### Ignore & Exclusion Lists

**Ignore by schema, database, or object:**

```sql
-- Ignore an entire schema
INSERT INTO dbo.App_IgnoreList (Value, ValueType)
VALUES ('staging', 'Schema');

-- Ignore a specific database
INSERT INTO dbo.App_IgnoreList (Value, ValueType)
VALUES ('TempDB', 'Database');
```

**Exclude specific errors for specific objects:**

```sql
-- Exclude error 1000014 (heap check) for a specific table
INSERT INTO dbo.App_Exclusion (ErrorID, ObjectName, DatabaseName)
VALUES (1000014, 'dbo.LogTable', 'MyDatabase');
```

**Per-run ignore lists** are stored in `History.App_IgnoreList` for specific database/object combinations.

### Severity Levels

Findings are categorized by severity in the `App_Severity` table. This allows teams to prioritize which issues block deployments vs. which are informational warnings.

### SQL Server Version Filtering

Checks are linked to SQL Server versions via `App_DBVersion`. A check with `DBVersionID = 3` (SQL Server 2012) will only execute on SQL Server 2012 or later. This ensures deprecated-syntax checks don't fire on older instances where the syntax is still valid.

---

## Adding Custom Checks

### Adding a Hardcoded Check

1. **Create the stored procedure** following the standard pattern (insert results into `dbo.App_Exception`):

```sql
CREATE PROCEDURE [dbo].[usp_MyCustom_CheckName]
    @DataBaseName SYSNAME,
    @ObjectName SYSNAME = NULL,
    @ID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.App_Exception (ObjectName, [Type], ColumnName, ConstraintName, Message)
    -- Your detection query here
    SELECT
        schema_name + '.' + object_name,
        'TABLE',
        column_name,
        NULL,
        'Your custom error message'
    FROM ...
    WHERE ...;
END;
```

2. **Register it** in `App_GeneralCheck`:

```sql
INSERT INTO dbo.App_GeneralCheck (Name, IsActive, SeverityID, DBVersionID, IsPhysicalObject, Message, TestOrder)
VALUES ('dbo.usp_MyCustom_CheckName', 1, 1, 1, 0, 'Description of what this check finds', 100);
```

3. **Add the error definition** in `App_Error`:

```sql
INSERT INTO dbo.App_Error (ID, Name, Message, URL)
VALUES (1000060, 'dbo.usp_MyCustom_CheckName', 'Your error message', 'https://link-to-docs');
```

### Adding a Regex-Based Check

1. **Add the regex pattern** to `App_RegexPettern`:

```sql
INSERT INTO dbo.App_RegexPettern (Regex)
VALUES ('WAITFOR\s+DELAY');  -- Detect WAITFOR DELAY in code
```

2. **Map it** in `App_CL_ErrVerPet`:

```sql
INSERT INTO dbo.App_CL_ErrVerPet (ErrorID, RegexPetternID, SearchRegexMethodID, CodeTypeID)
VALUES (@ErrorID, @RegexPatternID, 1, 1);
-- SearchRegexMethodID: 1 = "Found in Code" (flag if found), 2 = "Not Found" (flag if missing)
-- CodeTypeID: 1 = Fully cleaned code, 2 = Without remarks only, 3 = Only remarks
```

---

## History & Auditing

Every execution is fully logged:

| Table | What It Stores |
|-------|----------------|
| `History.App_MainRun` | Execution metadata — date, database, server, user, object name |
| `History.App_MainRunParameters` | Full parameter set for each execution |
| `History.App_DetailRun` | Individual findings — object, type, message, severity, error ID |
| `History.App_IgnoreList` | Per-database/object ignore overrides |

**Query recent findings:**

```sql
-- Last 20 findings
SELECT TOP 20
    DR.ObjectName,
    DR.Message,
    DR.Severity,
    MR.DatabaseName,
    MR.ExecuteDate,
    MR.UserName
FROM History.App_DetailRun DR
JOIN History.App_MainRun MR ON DR.MainRunID = MR.ID
ORDER BY MR.ExecuteDate DESC;
```

**View all active checks with configuration:**

```sql
SELECT * FROM [CodeSmell].[dbo].[vw_GeneralCheck]
WHERE IsActive = 1;
```

**Automatic cleanup** runs daily (configured by `Setup.usp_StatUp`) via the `CodeSmell::Cleanup` SQL Agent job, which calls `History.usp_SetCleanUp`.

---

## Project Structure

```
CodeSmell/
├── CodeSmell.sqlproj              # SSDT SQL Server project
├── PostDeployment_Data.sql        # Seed data (errors, regex, config)
│
├── dbo/
│   ├── StoredProcedures/          # 70+ check procedures & core engine
│   ├── Tables/                    # Configuration & runtime tables
│   ├── Views/                     # vw_GeneralCheck, version-specific views
│   ├── Functions/                 # CLR regex wrappers & utilities
│   └── UserDefinedTypes/
│
├── Background/
│   ├── StoredProcedures/          # usp_INNER_PopulateTable (code extraction)
│   └── Tables/                    # Working tables for code cleaning
│
├── History/
│   ├── StoredProcedures/          # Cleanup, ignore lists, query helpers
│   └── Tables/                    # Execution logs & detailed findings
│
├── Server/
│   ├── StoredProcedures/          # Server-level check runner
│   └── Tables/                    # Server check data (passwords, VM)
│
├── Setup/
│   └── StoredProcedures/          # usp_StatUp, usp_CreateServerTrigger
│
├── Util/
│   ├── StoredProcedures/          # Email, HTML, printing utilities
│   └── Functions/                 # Time conversion helpers
│
├── Security/                      # Schema & role definitions
├── Assemblies/                    # CLR_Util assembly (binary, no source)
└── Storage/                       # Filegroup definitions

CodeSmallesCLR/
├── CodeSmallesCLR.sqlproj         # SQLCLR project, referenced by CodeSmell
└── UserDefinedFunctions.cs        # RegexMatch/Replace/Split/IsMatch implementations
```

---

## Technology Stack

| Component | Technology |
|-----------|------------|
| **Platform** | SQL Server 2005–2022+ |
| **Project Type** | SSDT / SQL Server Data Tools (`.sqlproj`) |
| **Build** | MSBuild / `dotnet build` |
| **Languages** | T-SQL, C# (CLR assembly) |
| **Regex Engine** | .NET CLR (`CodeSmallesCLR` assembly) |
| **Scheduling** | SQL Server Agent |
| **Deployment** | DACPAC |

---

## Disclaimer & License

### Disclaimer

This code and information are provided "AS IS" without warranty of any kind, either expressed or implied, including but not limited to the implied warranties of merchantability and/or fitness for a particular purpose.

### Warranty

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

### License

This script is free to download and use for personal, educational, and internal corporate purposes, provided that this header is preserved.
Redistribution or sale of this script, in whole or in part, is prohibited without the author's express written consent.
