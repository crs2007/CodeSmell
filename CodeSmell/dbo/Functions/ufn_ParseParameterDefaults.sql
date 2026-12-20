-- =============================================
-- Author:		Sharon
-- Create date: 18/11/2026
-- Description:	Parses one existing T-SQL procedure/function definition.
--              Returns:
--                parameter_id
--                ParameterName
--                is_output
--                is_readonly
--                HasDeclaredDefault
--                DefaultKind: NoDefault / NullDefault / OtherDefault
--                ErrorMessage

--              NULL, empty, unavailable, or unrecognized headers return one error row.
--              A valid parameterless module returns zero rows.

--              Intended for definitions from sys.sql_modules.
--              This reads the declaration header; it is not a full T-SQL syntax validator.
-- =============================================
CREATE FUNCTION [dbo].[ufn_ParseParameterDefaults]
(
    @Definition nvarchar(max)
)
RETURNS @Result TABLE
(
    parameter_id       int,
    ParameterName      nvarchar(128),
    is_output          bit,
    is_readonly        bit,
    HasDeclaredDefault bit,
    DefaultKind        varchar(16),
    ErrorMessage       nvarchar(4000)
)
AS
BEGIN
    DECLARE @Tokens TABLE
    (
        TokenId   int IDENTITY(1,1) PRIMARY KEY,
        Kind      char(1) NOT NULL,
        TokenText nvarchar(max)
    );

    DECLARE
        @i             int = 1,
        @j             int,
        @Length        int = LEN(@Definition + N'#') - 1,
        @Depth         int = 0,
        @CommentDepth  int,
        @SeenModule    bit = 0,
        @HeaderEnded   bit = 0,
        @Closed        bit,
        @Character     nchar(1),
        @Delimiter     nchar(1),
        @Pair          nvarchar(2),
        @Kind          char(1),
        @Token         nvarchar(max),
        @Error         nvarchar(4000),
        @Separators    nvarchar(100) = N'(),;.=+-*/%<>!|&^~:''"[]';

    IF @Definition IS NULL OR @Length = 0
        SET @Error = N'Definition is NULL or empty; defaults are unknown.';

    WHILE @Error IS NULL AND @i <= @Length
    BEGIN
        SELECT
            @Character = SUBSTRING(@Definition, @i, 1),
            @Pair = SUBSTRING(@Definition, @i, 2);

        -- Whitespace and an optional initial BOM.
        IF UNICODE(@Character) IN (9, 10, 11, 12, 13, 32)
           OR (@i = 1 AND UNICODE(@Character) = 65279)
        BEGIN
            SET @i += 1;
            CONTINUE;
        END;

        -- Line comment.
        IF @Pair = N'--'
        BEGIN
            SET @i += 2;

            WHILE @i <= @Length
              AND UNICODE(SUBSTRING(@Definition, @i, 1)) NOT IN (10, 13)
                SET @i += 1;

            CONTINUE;
        END;

        -- Block comment; nested comments are supported.
        IF @Pair = N'/*'
        BEGIN
            SET @CommentDepth = 1;
            SET @i += 2;

            WHILE @i <= @Length AND @CommentDepth > 0
            BEGIN
                SET @Pair = SUBSTRING(@Definition, @i, 2);

                IF @Pair = N'/*'
                BEGIN
                    SET @CommentDepth += 1;
                    SET @i += 2;
                END
                ELSE IF @Pair = N'*/'
                BEGIN
                    SET @CommentDepth -= 1;
                    SET @i += 2;
                END
                ELSE
                    SET @i += 1;
            END;

            IF @CommentDepth <> 0
                SET @Error = N'Unterminated block comment in declaration.';

            CONTINUE;
        END;

        /*
            Strings and quoted identifiers.

            Both "NULL" and [NULL] remain quoted tokens, regardless of
            QUOTED_IDENTIFIER; neither is the unquoted NULL keyword.
        */
        IF @Character IN (N'''', N'"', N'[')
        BEGIN
            SET @Kind =
                CASE WHEN @Character = N'''' THEN 'S' ELSE 'Q' END;

            SET @Delimiter =
                CASE WHEN @Character = N'[' THEN N']' ELSE @Character END;

            SET @Closed = 0;
            SET @i += 1;

            WHILE @i <= @Length
            BEGIN
                IF SUBSTRING(@Definition, @i, 1) = @Delimiter
                BEGIN
                    -- Escaped quote, double quote, or closing bracket.
                    IF SUBSTRING(@Definition, @i + 1, 1) = @Delimiter
                        SET @i += 2;
                    ELSE
                    BEGIN
                        SET @i += 1;
                        SET @Closed = 1;
                        BREAK;
                    END;
                END
                ELSE
                    SET @i += 1;
            END;

            IF @Closed = 0
                SET @Error = N'Unterminated string or quoted identifier in declaration.';
            ELSE
                INSERT @Tokens (Kind, TokenText)
                VALUES (@Kind, NULL);

            CONTINUE;
        END;

        -- Punctuation, including parentheses within data types.
        IF CHARINDEX(@Character, @Separators) > 0
        BEGIN
            IF @Character = N'('
                SET @Depth += 1;
            ELSE IF @Character = N')'
            BEGIN
                SET @Depth -= 1;

                IF @Depth < 0
                    SET @Error = N'Unexpected closing parenthesis in declaration.';
            END;

            INSERT @Tokens (Kind, TokenText)
            VALUES ('P', @Character);

            SET @i += 1;
            CONTINUE;
        END;

        -- Unquoted word or parameter name.
        SET @j = @i;

        WHILE @i <= @Length
        BEGIN
            SET @Character = SUBSTRING(@Definition, @i, 1);

            IF UNICODE(@Character) IN (9, 10, 11, 12, 13, 32)
               OR CHARINDEX(@Character, @Separators) > 0
                BREAK;

            SET @i += 1;
        END;

        SET @Token = SUBSTRING(@Definition, @j, @i - @j);

        SET @Kind =
            CASE WHEN LEFT(@Token, 1) = N'@' THEN 'V' ELSE 'W' END;

        IF @Kind = 'W'
        BEGIN
            IF @SeenModule = 0
               AND @Token COLLATE Latin1_General_100_CI_AS
                   IN (N'PROC', N'PROCEDURE', N'FUNCTION')
            BEGIN
                SET @SeenModule = 1;

                -- Ignore anything preceding the module declaration.
                DELETE FROM @Tokens;
            END
            ELSE IF @SeenModule = 1
                AND @Depth = 0
                AND @Token COLLATE Latin1_General_100_CI_AS
                    IN (N'AS', N'WITH', N'FOR', N'RETURNS')
            BEGIN
                SET @HeaderEnded = 1;
                BREAK;
            END;
        END;

        INSERT @Tokens (Kind, TokenText)
        VALUES (@Kind, @Token);
    END;

    IF @Error IS NULL
       AND (@SeenModule = 0 OR @HeaderEnded = 0 OR @Depth <> 0)
        SET @Error = N'Could not identify a complete procedure/function declaration header.';

    IF @Error IS NULL
       AND EXISTS
       (
           SELECT 1
           FROM @Tokens
           WHERE Kind = 'V'
             AND LEN(TokenText + N'#') - 1 > 128
       )
        SET @Error = N'A parameter name exceeds 128 characters.';

    IF @Error IS NOT NULL
    BEGIN
        INSERT @Result
        (
            parameter_id,
            ParameterName,
            is_output,
            is_readonly,
            HasDeclaredDefault,
            DefaultKind,
            ErrorMessage
        )
        VALUES
        (
            NULL, NULL, NULL, NULL, NULL, 'Unknown', @Error
        );

        RETURN;
    END;

    ;WITH Declarations AS
    (
        SELECT
            CONVERT(int, ROW_NUMBER() OVER (ORDER BY TokenId))
                AS parameter_id,
            CONVERT(nvarchar(128), TokenText) AS ParameterName,
            TokenId AS StartTokenId,
            LEAD(TokenId) OVER (ORDER BY TokenId) AS NextParameterTokenId
        FROM @Tokens
        WHERE Kind = 'V'
    )
    INSERT @Result
    (
        parameter_id,
        ParameterName,
        is_output,
        is_readonly,
        HasDeclaredDefault,
        DefaultKind,
        ErrorMessage
    )
    SELECT
        d.parameter_id,
        d.ParameterName,
        CONVERT(bit, flags.IsOutput),
        CONVERT(bit, flags.IsReadOnly),
        CONVERT(bit, CASE WHEN eq.TokenId IS NULL THEN 0 ELSE 1 END),
        CASE
            WHEN eq.TokenId IS NULL
                THEN 'No Default'
            WHEN val.Kind = 'W'
             AND val.TokenText COLLATE Latin1_General_100_CI_AS = N'NULL'
                THEN 'NULL'
            ELSE 'Other Default'
        END,
        NULL
    FROM Declarations AS d
    OUTER APPLY
    (
        SELECT TOP (1)
            t.TokenId
        FROM @Tokens AS t
        WHERE t.TokenId > d.StartTokenId
          AND
          (
              d.NextParameterTokenId IS NULL
              OR t.TokenId < d.NextParameterTokenId
          )
          AND t.Kind = 'P'
          AND t.TokenText = N'='
        ORDER BY t.TokenId
    ) AS eq
    LEFT JOIN @Tokens AS val
        ON val.TokenId = eq.TokenId + 1
    OUTER APPLY
    (
        SELECT
            COALESCE(MAX
            (
                CASE
                    WHEN t.Kind = 'W'
                     AND t.TokenText COLLATE Latin1_General_100_CI_AS
                         IN (N'OUT', N'OUTPUT')
                    THEN 1 ELSE 0
                END
            ), 0) AS IsOutput,
            COALESCE(MAX
            (
                CASE
                    WHEN t.Kind = 'W'
                     AND t.TokenText COLLATE Latin1_General_100_CI_AS
                         = N'READONLY'
                    THEN 1 ELSE 0
                END
            ), 0) AS IsReadOnly
        FROM @Tokens AS t
        WHERE t.TokenId > d.StartTokenId
          AND
          (
              d.NextParameterTokenId IS NULL
              OR t.TokenId < d.NextParameterTokenId
          )
    ) AS flags;

    RETURN;
END;