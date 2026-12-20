# CodeSmell Workspace Instructions

## Project Overview

CodeSmell is an SSDT SQL Server project (.sqlproj) that provides automated code quality checks via DDL triggers and scheduled scans. It deploys as a `.dacpac` and uses CLR assemblies for regex pattern matching.

## Tech Stack

- **SQL Server 2005–2019+** (version-aware checks)
- **SSDT** with MSBuild (Visual Studio 2022)
- **CLR Assembly** (`CodeSmallesCLR`) for regex operations
- **PowerShell** for build automation and policy generation
- **DDL Triggers** for real-time validation on CREATE/ALTER events

## Naming Conventions

### Stored Procedures

All stored procedure names **must** start with `usp_` (lowercase only — never `USP_` or `Usp_`).

| Prefix | Usage | Example |
|--------|-------|---------|
| `usp_<SubjectGroup>_<CheckName>` | Check SPs | `usp_Database_LastBackup` |
| `usp_INNER_<Task>` | Internal/background SPs | `usp_INNER_PopulateTable` |
| `usp_<target>_<Task>` | Maintenance utilities | `usp_msdb_DeleteBackupHistory` |
| `usp_App_<Action>` | Core engine SPs | `usp_App_RunCheck` |

### Subject Groups for Check SPs

Use one of: `Database_`, `Schema_`, `Index_`, `DesignStandard_`, `UserCodeSmells_`, `Bug_`, `DatabaseValidation_`, `Server_`

### Tables

| Prefix | Usage | Example |
|--------|-------|---------|
| `App_<Entity>` | Configuration/registry | `App_GeneralCheck`, `App_Error` |
| `Inner_sql_<Type>` | Background working tables | `Inner_sql_modules` |
| `History.App_<RunType>` | Audit tables | `History.App_MainRun` |
| `Setup_<Entity>` | Setup configuration | `Setup_GlobalParameter` |

### Functions

| Prefix | Usage |
|--------|-------|
| `ufn_Util_clr_<Name>` | CLR regex wrappers |
| `Setup_GetGlobalParm` | Global parameter accessor |

### Schemas

| Schema | Purpose |
|--------|---------|
| `dbo` | Core engine, config tables, check SPs |
| `Setup` | Installation and maintenance |
| `Server` | Server-level checks |
| `History` | Audit trail |
| `Background` | Code extraction and cleaning |
| `Util` | Utility functions |
| `Run` | Execution framework |

## Architecture Rules

### Check SP Signature (Mandatory)

All SP-based checks registered in `App_GeneralCheck` MUST accept these 8 parameters:

```sql
@DatabaseName NVARCHAR(128),
@Message NVARCHAR(MAX) OUTPUT,
@URL_Reference NVARCHAR(500) OUTPUT,
@SeverityName NVARCHAR(50) OUTPUT,
@ObjectID INT OUTPUT,
@CheckID INT OUTPUT,
@LoginName NVARCHAR(128),
@RunningID INT
```

### Two Check Types

1. **SP-Based (GeneralCheck)**: Registered in `dbo.App_GeneralCheck`, executed by `usp_App_RunCheck`
2. **Regex-Based**: Registered in `dbo.App_RegexPattern` + `dbo.App_Error` + `dbo.App_CL_ErrVerPet`, scans cleaned module code via CLR

### Registration

All check configuration goes in `PostDeployment_Data.sql` using idempotent MERGE statements. Never hardcode config data in SP logic.

### ID Ranges

- `App_GeneralCheck`: IDs start at 1000001+
- `App_Error`: IDs 1–179+
- `App_RegexPattern`: IDs 1–188+

### Code Cleaning Pipeline

Background processing removes remarks (`--`, `/* */`) and string literals before regex checks run. Always test regex patterns against cleaned code, not raw definitions.

## File Organization

- **One SQL object per file** (one SP, one table, one function per `.sql` file)
- **Directory = Schema**: Files go in folders matching their schema (`dbo/StoredProcedures/`, `Background/Tables/`)
- **Security**: One file per schema in `Security/` folder
- **PostDeployment_Data.sql**: Single file for ALL reference/config data (MERGE statements)

## Deployment

- Idempotent: Use MERGE with checksums for change detection
- Version-aware: Filter checks by `App_DBVersion` for SQL Server version compatibility
- CLR prerequisites: `TRUSTWORTHY ON`, `clr enabled`
- Build: MSBuild via `tasks.json` → produces `CodeSmell.dacpac`

## Testing

- Use `usp_App_TestSP_SupposedToFail` to validate detection of known-bad code
- Validate findings in `App_Exception` table
- Use `SET CONTEXT_INFO` with `IgnoreCodeSmell=1` to bypass validation during testing
- Test single objects via `usp_App_RunValidationCheckOnSP` with `IsSingleSP=1`

## PowerShell Conventions

- Scripts go in `output/` folder
- Use for build automation and policy pack generation
- Prefer PowerShell over other scripting languages

## When Adding a New Check

1. Create the check SP in `dbo/StoredProcedures/` following the 8-parameter signature
2. Register it in `PostDeployment_Data.sql` via MERGE into `App_GeneralCheck`
3. Assign appropriate `SubjectGroupID`, `SeverityID`, and `TriggerEvent` bitmask
4. Add the `.sql` file to the `.sqlproj`
5. For regex checks: add pattern to `App_RegexPattern`, error to `App_Error`, mapping to `App_CL_ErrVerPet`

## TriggerEvent Bitmask

| Value | Event |
|-------|-------|
| 1 | CREATE_PROCEDURE |
| 2 | ALTER_PROCEDURE |
| 3 | CREATE + ALTER PROCEDURE |
| 16 | CREATE_FUNCTION |
| 32 | ALTER_FUNCTION |
| 51 | All procedures + triggers + functions |
