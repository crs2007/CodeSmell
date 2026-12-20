-- =============================================
-- Author:		Sharon
-- Create date: 2025
-- Update date: 11/08/2026 sharonr - Fix false positives: the previous BEGIN/END depth counter
--				flagged every procedure whose body is wrapped in BEGIN...END or that uses
--				BEGIN TRY. Also fixed the missing object filter (a full-database scan picked an
--				arbitrary definition) and switched to the string-stripped Definition column.
-- Description:	Detects stored procedures that contain CREATE TABLE #temp inside a conditional
--				block (IF / ELSE / WHILE). Such patterns prevent SQL Server from caching the
--				temporary table across executions, causing tempdb allocation overhead per call.
--
--				Algorithm: normalises the definition (comments and string literals are already
--				removed by the Background population step), then walks the BEGIN/END block
--				structure keeping a stack that records, per open block, whether it was opened
--				by IF/ELSE/WHILE. A finding is raised only when a CREATE TABLE # is reached
--				while at least one *conditional* block is open, so the procedure body BEGIN,
--				BEGIN TRY/CATCH, BEGIN TRANSACTION and CASE...END are ignored.
-- =============================================
CREATE PROCEDURE [dbo].[usp_DesignStandard_TempTableConditionalCreate]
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

	-- Local DB Only
	IF NOT EXISTS(SELECT TOP(1) 1 FROM sys.databases WHERE name = @DatabaseName)
	BEGIN
		INSERT dbo.Mng_ApplicationErrorLog(ProcedureName, ErrorMessage, HostName, LoginName, ExecutionTime, MainRunID)
		SELECT OBJECT_NAME(@@PROCID), 'You must enter valid local database name instead - ' + ISNULL(N' instead - ' + QUOTENAME(@DatabaseName), N''), HOST_NAME(), @LoginName, GETDATE(), @RunningID;
		RETURN -1;
	END

	DECLARE @Candidate TABLE (RowID INT IDENTITY(1,1) NOT NULL PRIMARY KEY, FullObjectName sysname NOT NULL, Code NVARCHAR(MAX) NOT NULL);
	DECLARE @Stack TABLE (Lvl INT NOT NULL PRIMARY KEY, IsCond BIT NOT NULL);
	DECLARE @Flagged TABLE (FullObjectName sysname NOT NULL PRIMARY KEY);

	DECLARE @MaxPos INT = 2147483647;
	DECLARE @RowID INT = 0,
			@Obj sysname,
			@Code NVARCHAR(MAX),
			@Peek NVARCHAR(30),
			@Depth INT,
			@CondDepth INT,
			@CaseDepth INT,
			@Pending BIT,
			@IsCond BIT,
			@Min INT,
			@pBegin INT, @pEnd INT, @pCase INT, @pIf INT, @pWhile INT, @pElse INT, @pSemi INT, @pTemp INT;

	BEGIN TRY
		-- Pad punctuation and collapse whitespace so every keyword becomes space delimited.
		INSERT	@Candidate(FullObjectName, Code)
		SELECT	ism.FullObjectName,
				N' ' + N.Norm + N' '
		FROM	[Background].[Inner_sql_modules] ism
				CROSS APPLY (VALUES(UPPER(dbo.ufn_Util_clr_RegexReplace(
										dbo.ufn_Util_clr_RegexReplace(ism.[Definition], N'([();,])', N' $1 ', 0)
										, N'\s+', N' ', 0)))) N(Norm)
		WHERE	ism.[MainRunID] = @RunningID
				AND ism.[Type] = 'P'
				AND (@ObjectID IS NULL OR ism.[ObjectID] IS NULL OR ism.[ObjectID] = @ObjectID)
				AND N.Norm LIKE N'%CREATE TABLE #%';

		WHILE 1 = 1
		BEGIN
			SELECT	TOP(1) @RowID = c.RowID, @Obj = c.FullObjectName, @Code = c.Code
			FROM	@Candidate c
			WHERE	c.RowID > @RowID
			ORDER BY c.RowID;

			IF @@ROWCOUNT = 0 BREAK;

			DELETE @Stack;
			SELECT	@Depth = 0, @CondDepth = 0, @CaseDepth = 0, @Pending = 0;

			SELECT	@pBegin = ISNULL(NULLIF(CHARINDEX(N' BEGIN ',         @Code), 0), @MaxPos),
					@pEnd   = ISNULL(NULLIF(CHARINDEX(N' END ',           @Code), 0), @MaxPos),
					@pCase  = ISNULL(NULLIF(CHARINDEX(N' CASE ',          @Code), 0), @MaxPos),
					@pIf    = ISNULL(NULLIF(CHARINDEX(N' IF ',            @Code), 0), @MaxPos),
					@pWhile = ISNULL(NULLIF(CHARINDEX(N' WHILE ',         @Code), 0), @MaxPos),
					@pElse  = ISNULL(NULLIF(CHARINDEX(N' ELSE ',          @Code), 0), @MaxPos),
					@pSemi  = ISNULL(NULLIF(CHARINDEX(N';',               @Code), 0), @MaxPos),
					@pTemp  = ISNULL(NULLIF(CHARINDEX(N' CREATE TABLE #', @Code), 0), @MaxPos);

			WHILE 1 = 1
			BEGIN
				SET @Min = (SELECT MIN(P) FROM (VALUES(@pBegin),(@pEnd),(@pCase),(@pIf),(@pWhile),(@pElse),(@pSemi),(@pTemp)) V(P));
				IF @Min = @MaxPos BREAK;

				IF @Min = @pTemp
				BEGIN
					IF @CondDepth > 0
					BEGIN
						INSERT @Flagged(FullObjectName) VALUES(@Obj);
						BREAK;
					END
					SET @Pending = 0;
					SET @pTemp = ISNULL(NULLIF(CHARINDEX(N' CREATE TABLE #', @Code, @Min + 1), 0), @MaxPos);
				END
				ELSE IF @Min = @pIf
				BEGIN
					SET @Pending = 1;
					SET @pIf = ISNULL(NULLIF(CHARINDEX(N' IF ', @Code, @Min + 1), 0), @MaxPos);
				END
				ELSE IF @Min = @pWhile
				BEGIN
					SET @Pending = 1;
					SET @pWhile = ISNULL(NULLIF(CHARINDEX(N' WHILE ', @Code, @Min + 1), 0), @MaxPos);
				END
				ELSE IF @Min = @pElse
				BEGIN
					SET @Pending = 1;
					SET @pElse = ISNULL(NULLIF(CHARINDEX(N' ELSE ', @Code, @Min + 1), 0), @MaxPos);
				END
				ELSE IF @Min = @pSemi
				BEGIN
					SET @Pending = 0;
					SET @pSemi = ISNULL(NULLIF(CHARINDEX(N';', @Code, @Min + 1), 0), @MaxPos);
				END
				ELSE IF @Min = @pCase
				BEGIN
					SET @CaseDepth += 1;
					SET @pCase = ISNULL(NULLIF(CHARINDEX(N' CASE ', @Code, @Min + 1), 0), @MaxPos);
				END
				ELSE IF @Min = @pBegin
				BEGIN
					SET @Peek = SUBSTRING(@Code, @Min, 30);

					-- BEGIN TRAN / DIALOG / CONVERSATION open no block, so they are not pushed.
					IF @Peek NOT LIKE N' BEGIN TRAN%' AND @Peek NOT LIKE N' BEGIN DI%' AND @Peek NOT LIKE N' BEGIN CONVERSATION%'
					BEGIN
						SET @IsCond = CASE WHEN @Peek LIKE N' BEGIN TRY%' OR @Peek LIKE N' BEGIN CATCH%' THEN 0 ELSE @Pending END;
						SET @Depth += 1;
						INSERT @Stack(Lvl, IsCond) VALUES(@Depth, @IsCond);
						SET @CondDepth += @IsCond;
					END

					SET @Pending = 0;
					SET @pBegin = ISNULL(NULLIF(CHARINDEX(N' BEGIN ', @Code, @Min + 1), 0), @MaxPos);
				END
				ELSE
				BEGIN
					IF @CaseDepth > 0
						SET @CaseDepth -= 1;
					ELSE IF @Depth > 0
					BEGIN
						SELECT @IsCond = s.IsCond FROM @Stack s WHERE s.Lvl = @Depth;
						DELETE @Stack WHERE Lvl = @Depth;
						SET @CondDepth -= ISNULL(@IsCond, 0);
						SET @Depth -= 1;
					END

					SET @Pending = 0;
					SET @pEnd = ISNULL(NULLIF(CHARINDEX(N' END ', @Code, @Min + 1), 0), @MaxPos);
				END
			END
		END

		INSERT	dbo.App_Exception(MainRunID, DatabaseName, ObjectName, Type, ColumnName, ConstraintName, Message, URL, Severity, ErrorID)
		SELECT	@RunningID,
				@DatabaseName,
				f.FullObjectName,
				N'TempTable',
				NULL,
				NULL,
				@Message,
				@URL_Reference,
				@SeverityName,
				@CheckID
		FROM	@Flagged f;
	END TRY
	BEGIN CATCH
		-- Inside the DDL trigger the transaction is doomed; logging would fail with 3930 and hide the real error.
		IF XACT_STATE() = -1 THROW;
		INSERT dbo.Mng_ApplicationErrorLog(ProcedureName, ErrorMessage, HostName, LoginName, ExecutionTime, MainRunID)
		SELECT OBJECT_NAME(@@PROCID), ERROR_MESSAGE(), HOST_NAME(), @LoginName, GETDATE(), @RunningID;
		RETURN -1;
	END CATCH
END
GO
