---
name: codesmell-check
description: "Use when creating, adding, or building a new CodeSmell check or test. Covers both SP-based GeneralCheck and Regex-based code checks. Use for: new check SP, new regex check, registering check in PostDeployment_Data.sql, understanding CodeSmell check architecture."
---

# CodeSmell — Add New Check / Test

## When to Use

- Creating a new SP-based check (GeneralCheck)
- Creating a new regex-based code pattern check
- Registering a check in PostDeployment_Data.sql
- Understanding the CodeSmell check execution flow

## Architecture Overview

CodeSmell has **two types of checks**:

| Type | Registry Table | How It Works |
|------|---------------|--------------|
| **SP-based (GeneralCheck)** | `dbo.App_GeneralCheck` | A stored procedure runs dynamic SQL against target databases and inserts findings into `dbo.App_Exception` |
| **Regex-based (Code Check)** | `dbo.App_Error` + `dbo.App_RegexPettern` + `dbo.App_CL_ErrVerPet` | A regex pattern is matched against SQL module definitions (proc/trigger/function code) |

Orchestrator: `dbo.usp_App_RunCheck` iterates databases and calls each registered check SP.
Single-object validation: `dbo.usp_App_RunValidationCheckOnSP` runs checks against one specific object (used by DDL triggers).

## Reference Data IDs

Before creating any check, understand the lookup values:

### Severity (`dbo.App_Severity`)
| ID | Name |
|----|------|
| 1 | Critical |
| 2 | Major |
| 3 | Minor |
| 4 | Warning |

### Subject Groups (`dbo.App_SubjectGroup`)
| ID | Subject |
|----|---------|
| 1 | User Code Smells |
| 2 | Deprecated Code 2005 |
| 3 | Deprecated Code 2008 |
| 4 | Deprecated Code 2012 |
| 5 | General Code Smells |
| 6 | Schema Validation |
| 7 | Database Validation |
| 8 | Index Validation |
| 9 | Design Standards |

### DB Version (`dbo.App_DBVersion`)
| ID | Version |
|----|---------|
| 9 | 2005 |
| 10 | 2008 |
| 11 | 2012 |
| 12 | 2014 |
| 13 | 2016 |
| 14 | 2017 |
| 15 | 2019 |

### Global Parameters (`dbo.Setup_GlobleParameter`) — accessed via `dbo.Setup_GetGlobalParm(ID)`
| ID | Name | Default |
|----|------|---------|
| 1 | Collation | SQL_Latin1_General_CP1_CI_AS |
| 2 | Min days SQL service up to start check | -14 |
| 3 | Min days to CheckDB Last Known Good | -14 |
| 4 | Min days to Full Backup | -14 |
| 5 | Min days to Log Backup | -7 |
| 6 | Max LOG file size (GB) | 20 |
| 7 | Max msdb file size (GB) | 1 |
| 8 | Percent usage of Identity columns | 70 |
| 9 | MailRecipients | (email) |
| 10 | Debug Level | 0 |

### TriggerEvent Bitmask (`dbo.TriggerEvent`)
| ID | Name | BitmaskFlag | ObjectType |
|----|------|-------------|------------|
| 1 | CREATE_PROCEDURE | 1 | P |
| 2 | ALTER_PROCEDURE | 2 | P |
| 3 | CREATE_TRIGGER | 4 | TR |
| 4 | ALTER_TRIGGER | 8 | TR |
| 5 | CREATE_FUNCTION | 16 | FN |
| 6 | ALTER_FUNCTION | 32 | FN |

Combined bitmask examples: `3` = CREATE+ALTER PROCEDURE, `51` = all procedures+triggers+functions, `12` = CREATE+ALTER TRIGGER.

---

## Procedure A: Creating a New SP-Based Check (GeneralCheck)

### Step 1: Create the Stored Procedure

File location: `CodeSmell/dbo/StoredProcedures/usp_<SubjectGroup>_<CheckName>.sql`

Naming convention: `usp_<SubjectGroup>_<CheckName>` where SubjectGroup is one of:
- `Database` — for database-level validations
- `Schema` — for schema-level validations
- `Index` — for index validations
- `DesignStandard` — for design standard checks
- `UserCodeSmells` — for user-specific code smells
- `Bug` — for known SQL Server bugs
- `DatabaseValidation` — for cross-database validations

**MANDATORY SP Signature** — all 8 parameters, in this exact order:

```sql
CREATE PROCEDURE [dbo].[usp_<SubjectGroup>_<CheckName>]
    @DatabaseName sysname,
    @Message NVARCHAR(1000),
    @URL_Reference VARCHAR(512),
    @SeverityName sysname,
    @ObjectID INT = NULL,
    @CheckID INT = NULL,
    @LoginName sysname = NULL,
    @RunningID INT = NULL
```

### Step 2: SP Body Template

```sql
-- =============================================
-- Author:      <AuthorName>
-- Create date: <DD/MM/YYYY>
-- Update date: 
-- Description: <What the check validates and why it matters>
-- =============================================
CREATE PROCEDURE [dbo].[usp_<SubjectGroup>_<CheckName>]
    @DatabaseName sysname,
    @Message NVARCHAR(1000),
    @URL_Reference VARCHAR(512),
    @SeverityName sysname,
    @ObjectID INT = NULL,
    @CheckID INT = NULL,
    @LoginName sysname = NULL,
    @RunningID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @DBName NVARCHAR(129),
            @StartDate DATE,    
            @EndDate DATE;
    SELECT  @StartDate = StartDate, @EndDate = EndDate
    FROM    [History].[App_MainRunParameters] WITH(NOLOCK)
    WHERE   MainRunID = @RunningID;

    -- Local DB Only
    SELECT  @DBName = QUOTENAME(name) + N'.'
    FROM    sys.databases 
    WHERE   name = @DatabaseName;
    
    IF @@ROWCOUNT = 0 
    BEGIN
        INSERT dbo.Mng_ApplicationErrorLog(ProcedureName, ErrorMessage, HostName, LoginName, ExecutionTime, MainRunID)
        SELECT OBJECT_NAME(@@PROCID),'You must enter valid local database name insted - ' + ISNULL(N' insted - ' + QUOTENAME(@DatabaseName),N'') ,HOST_NAME(),@LoginName,GETDATE(),@RunningID;  
        RETURN -1;
    END
    DECLARE @sqlCmd NVARCHAR(MAX);

    SELECT  @sqlCmd = CONCAT(N'INSERT [',DB_NAME(),'].dbo.App_Exception(MainRunID, DatabaseName, ObjectName, Type, ColumnName, ConstraintName, Message, URL, Severity, ErrorID)
    SELECT  @RunningID,
            @DatabaseName DatabaseName,
            -- <ObjectName expression> ObjectName,
            ''<Type>'' Type,
            -- <ColumnName expression or NULL> ColumnName,
            NULL ConstraintName,
            @Message Message,
            @URL_Reference URL,
            @SeverityName Severity,
            @CheckID
    FROM    ',@DBName,N'sys.<your_source_table>
    WHERE   <your_conditions>',IIF(@StartDate IS NOT NULL AND @EndDate IS NOT NULL,'
            AND <date_column> BETWEEN @StartDate AND @EndDate',''),';');

    BEGIN TRY
        EXECUTE sp_executesql @sqlCmd, 
                N'@DatabaseName sysname,
                @Message NVARCHAR(1000),
                @URL_Reference VARCHAR(512),
                @SeverityName sysname,
                @ObjectID INT,
                @CheckID INT,
                @RunningID INT,
                @StartDate DATE,    
                @EndDate DATE', 
                @DatabaseName = @DatabaseName,
                @Message = @Message,
                @URL_Reference = @URL_Reference,
                @SeverityName = @SeverityName,
                @ObjectID = @ObjectID,
                @CheckID = @CheckID,
                @RunningID = @RunningID,
                @StartDate = @StartDate,
                @EndDate = @EndDate;
    END TRY
    BEGIN CATCH
        INSERT dbo.Mng_ApplicationErrorLog(ProcedureName, ErrorMessage, HostName, LoginName, ExecutionTime, MainRunID)
        SELECT OBJECT_NAME(@@PROCID),ERROR_MESSAGE(), HOST_NAME(),@LoginName,GETDATE(),@RunningID; 
        RETURN -1;
    END CATCH
END
GO
```

### Key Patterns in the SP Body

1. **Dynamic SQL with CONCAT**: Build `@sqlCmd` using `CONCAT()` with `@DBName` prefix on all target database catalog views. The INSERT target always points back to the CodeSmell database using `[',DB_NAME(),'].dbo.App_Exception`.

2. **App_Exception INSERT columns** (exactly 10, in order):
   - `MainRunID` — always `@RunningID`
   - `DatabaseName` — always `@DatabaseName`
   - `ObjectName` — the object where the issue was found (schema.name format)
   - `Type` — category string (e.g., `'Collation'`, `'Design Standards'`, `'Database Validation'`)
   - `ColumnName` — additional detail or NULL
   - `ConstraintName` — constraint name or NULL
   - `Message` — always `@Message`
   - `URL` — always `@URL_Reference`
   - `Severity` — always `@SeverityName`
   - `ErrorID` — always `@CheckID`

3. **Date filtering**: When `@StartDate` and `@EndDate` are available (from `History.App_MainRunParameters`), add a date filter to only check objects created/modified within the range. Use `IIF(@StartDate IS NOT NULL AND @EndDate IS NOT NULL, ...)` to conditionally append the WHERE clause.

4. **IgnoreList filtering**: Filter out schemas/databases/objects from `dbo.App_IgnoreList`:
   ```sql
   AND S.name NOT IN (SELECT [Value] COLLATE ' + dbo.Setup_GetGlobalParm(1) + ' FROM [' + DB_NAME() + '].dbo.App_IgnoreList WHERE [ValueType] = ''Schema'')
   ```

5. **sp_executesql parameters**: Always pass all 7+ parameters even if not all are used in the query.

6. **Error handling**: TRY/CATCH block that logs errors to `dbo.Mng_ApplicationErrorLog` and returns -1.

### Step 3: Register in PostDeployment_Data.sql

Find the `dbo.App_GeneralCheck` XML block in `CodeSmell/PostDeployment_Data.sql` and add a new `<row>` element.

**ID allocation**: Current IDs are in the `1000001`–`1000058` range. Use the next available ID.

**Row format**:
```xml
<row>
  <ID>{next_id}</ID>
  <Name>dbo.usp_{SubjectGroup}_{CheckName}</Name>
  <IsActive>1</IsActive>
  <URL_Reference>{url_or_omit_if_none}</URL_Reference>
  <SubjectGroupID>{1-9}</SubjectGroupID>
  <DBVersionID>{9-15}</DBVersionID>
  <SeverityID>{1-4}</SeverityID>
  <IsOnSingleObject>{0_or_1}</IsOnSingleObject>
  <IsOnSingleObjectOnly>{0_or_1}</IsOnSingleObjectOnly>
  <IsPhysicalObject>{0_or_1}</IsPhysicalObject>
  <Message>{check_message}</Message>
  <TriggerEvent_Bitmask>{bitmask_or_omit}</TriggerEvent_Bitmask>
  <TestOrder>255</TestOrder>
  <__RowCheckSum>{checksum}</__RowCheckSum>
</row>
```

**Flag meanings**:
- `IsOnSingleObject` = 1: Check can run on a single object (used by DDL trigger validation)
- `IsOnSingleObjectOnly` = 1: Check ONLY runs on single object mode (not during full scan)
- `IsPhysicalObject` = 1: Check targets physical objects (tables) vs code objects (SPs, views)
- `TriggerEvent_Bitmask`: Which DDL events trigger this check (see bitmask table above). Omit for checks that only run during full scan.
- `TestOrder`: Execution order (default 255; use 0 for high-priority checks)

**Checksum**: Calculate using `CHECKSUM(ID,Name,IsActive,URL_Reference,SubjectGroupID,DBVersionID,SeverityID,IsOnSingleObject,IsOnSingleObjectOnly,IsPhysicalObject,Message,TriggerEvent_Bitmask,TestOrder)` on the server, or temporarily use a placeholder and let the MERGE handle it.

### Step 4: Add to SQL Project

The `.sql` file in `CodeSmell/dbo/StoredProcedures/` should auto-include in the `.sqlproj`. Verify by building using the workspace build task.

---

## Procedure B: Creating a New Regex-Based Check

Regex checks scan SQL module definitions (stored procedure, trigger, function code text) for patterns.

### Step 1: Add Regex Pattern to `App_RegexPettern`

In `PostDeployment_Data.sql`, find the `dbo.App_RegexPettern` XML block. Add a new row:

```xml
<row><ID>{next_regex_id}</ID><Regex>{regex_pattern}</Regex><__RowCheckSum>{checksum}</__RowCheckSum></row>
```

Current max regex ID is ~188. Use the next available.

### Step 2: Add Error Definition to `App_Error`

In the `dbo.App_Error` XML block, add:

```xml
<row>
  <ID>{next_error_id}</ID>
  <Name>{check_category_name}</Name>
  <IsActive>1</IsActive>
  <URL_Reference>{url_or_omit}</URL_Reference>
  <IsCheckOnProcName>0</IsCheckOnProcName>
  <SubjectGroupID>{1-9}</SubjectGroupID>
  <DBVersionID>{9-15}</DBVersionID>
  <SeverityID>{1-4}</SeverityID>
  <Message>{descriptive_message}</Message>
  <__RowCheckSum>{checksum}</__RowCheckSum>
</row>
```

- `IsCheckOnProcName`: Set to `1` if the regex should match against the procedure NAME (not body). Usually `0`.

### Step 3: Link Pattern to Error in `App_CL_ErrVerPet`

In the `dbo.App_CL_ErrVerPet` XML block, add:

```xml
<row>
  <ID>{next_link_id}</ID>
  <RegexPetternID>{regex_pattern_id}</RegexPetternID>
  <ErrorID>{error_id}</ErrorID>
  <SearchRegexMethodID>{1_or_2}</SearchRegexMethodID>
  <CodeTypeID>{1_or_2}</CodeTypeID>
  <__RowCheckSum>{checksum}</__RowCheckSum>
</row>
```

**SearchRegexMethodID**:
- `1` = Found In Code (flag if pattern IS found)
- `2` = Not Found In Code (flag if pattern is NOT found)

**CodeTypeID** (`dbo.App_CodeType`):
- `1` = Totally Cleaned (no remarks, no texts — whitespace stripped)
- `2` = Without remarks only
- `3` = Only remarks

**Optional elements**:
- `<NotIn_RegexPetternID>{id}</NotIn_RegexPetternID>` — exclude matches that also match this pattern (exception pattern)
- `<TriggerEvent_Bitmask>{bitmask}</TriggerEvent_Bitmask>` — which DDL events trigger this check

### One Error, Multiple Patterns

You can link multiple regex patterns to the same ErrorID by creating multiple `App_CL_ErrVerPet` rows with the same `ErrorID` but different `RegexPetternID` values.

---

## Building

Build the project using the workspace build task: **sqlproj: Build CodeSmell** (MSBuild).

This builds `CodeSmell/CodeSmell.sqlproj` and produces `CodeSmell.dacpac`.

---

## Testing

1. **Unit test pattern**: See `dbo.usp_App_TestSP_SupposedToFail` — a stored procedure designed to violate checks so they can be validated.

2. **Single object validation**: `dbo.usp_App_RunValidationCheckOnSP` runs checks against a specific object, used by DDL triggers for real-time validation.

3. **Full scan**: `dbo.usp_App_RunCheck` orchestrates all checks across databases.

---

## Quick Reference — Existing Check Examples

| Check SP | Subject | What It Does |
|----------|---------|--------------|
| `usp_Database_CollationMismatch` | Database | Finds columns with collation different from DB default |
| `usp_DesignStandard_InvalidPKName` | Design Standards | Validates PK constraint naming: `PK_<TableName>` |
| `usp_Database_LOGFileSize` | Database | Alerts when LOG file exceeds threshold |
| `usp_Schema_ClustredUniqueidentifier` | Schema | Flags clustered indexes on GUID columns |
| `usp_Database_UnusedSP` | Database | Finds stored procedures never executed since service start |
| `usp_DesignStandard_ColumnLowerLetter` | Design Standards | Finds columns starting with lowercase |

Study these files in `CodeSmell/dbo/StoredProcedures/` for concrete implementation patterns.
