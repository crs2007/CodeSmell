CREATE PROCEDURE [Util].[usp_ScriptTableData]
	@I_TableName		sysname,
	@I_PrintOutput		BIT			 = 0,
	@O_Script			NVARCHAR(MAX) OUTPUT
WITH EXECUTE AS OWNER
AS
------------------------------------------------------------------
-- Application Module:	Utilities
-- Procedure Name:		Util.USP_ScroptTableData		
-- Created:				31/07/2021
-- Author:				sharonr
-- Description:			this sp try to pull data from tables.
--
-- Updates: 
--    On: 12/08/2026 ; By: sharonr
--        ALTER:Added  @crlf and formated haeder
--        FIX:MERGE ON clause now includes all key columns and errors when no key exists
--        FIX:Type mapping for bigint/sysname/decimal/datetime2, n-types use character length, unmapped types raise an error
--
--    On: 13/08/2026 ; By: sharonr
--        FIX:Identity columns are excluded from the MERGE UPDATE SET (Msg 8102)
--        FIX:An empty table no longer nulls out the whole generated script
--		
--
--
--
------------------------------------------------------------------
BEGIN
	SET NOCOUNT ON;
	SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

	DECLARE @cmd					NVARCHAR(MAX) = '',
			@ColumnList				NVARCHAR(MAX) = '',
			@CheckSumColumnList		NVARCHAR(MAX) = '',
			@UpdateColumnList		NVARCHAR(MAX) = '',
			@XmlValueColumnList		NVARCHAR(MAX) = '',
			@MatchKey				NVARCHAR(MAX) = '',
			@UnmappedColumns		NVARCHAR(MAX),
			@TableRawXML			XML,
			@crlf					NVARCHAR(5) = CHAR(13) + CHAR(10);

	SELECT @O_Script = CONCAT(@O_Script,@crlf,@crlf,' /**************************************************************************/',@crlf,
                   N' /**',REPLICATE('*', (67 - LEN(@I_TableName)) / 2),' ',@I_TableName,' ' ,REPLICATE('*', (67 - LEN(@I_TableName)) / 2 + (67 - LEN(@I_TableName)) % 2),'***/',@crlf,
                   N' /**************************************************************************/',@crlf,@crlf,
				   N'DECLARE @TableData XML = N');

	-- get table metadata
	SELECT	c.name,		
		CASE WHEN ic.object_id IS NOT NULL THEN 1 ELSE 0 END is_pk,		
		c.is_identity,		
		CASE 
			WHEN t.name IN ('bigint', 'int', 'smallint', 'tinyint', 'bit', 'xml', 'datetime', 'smalldatetime', 'date', 'time', 'uniqueidentifier', 'money', 'smallmoney', 'float', 'real') 
				THEN t.name
			WHEN t.name IN ('sysname')
				THEN 'nvarchar(128)'
			WHEN t.name IN ('nchar', 'nvarchar') 
				THEN t.name + '(' + CASE WHEN c.max_length = -1 THEN 'MAX' ELSE CONVERT(NVARCHAR(10), c.max_length / 2) END + ')'
			WHEN t.name IN ('char', 'varchar', 'binary', 'varbinary') 
				THEN t.name + '(' + CASE WHEN c.max_length = -1 THEN 'MAX' ELSE CONVERT(NVARCHAR(10), c.max_length) END + ')'
			WHEN t.name IN ('numeric', 'decimal')
				THEN  t.name + '(' + CONVERT(NVARCHAR(10), c.precision) + ', ' +  CONVERT(NVARCHAR(10), c.scale) + ')'
			WHEN t.name IN ('datetime2', 'datetimeoffset')
				THEN  t.name + '(' + CONVERT(NVARCHAR(10), c.scale) + ')'
		END ScriptType,
		CASE 
			WHEN t.name IN ('xml') 
				THEN 'CONVERT(NVARCHAR(MAX), ' + c.name + ')'
			ELSE  c.name
		END CheckSumColumn,
		c.column_id
		INTO	#columns
		FROM	sys.columns c
				INNER JOIN sys.types t ON c.user_type_id = t.user_type_id
				LEFT JOIN sys.indexes i ON i.object_id = c.object_id AND i.is_primary_key = 1
				LEFT JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.column_id = c.column_id AND i.index_id = ic.index_id 
		WHERE	c.object_id = OBJECT_ID(@I_TableName)
		ORDER BY c.column_id

		-- an unmapped type would be dropped from the generated column lists without any error
		SELECT	@UnmappedColumns = 
			STUFF(
				CONVERT(NVARCHAR(MAX), 
					(
					SELECT	', ' + name
					FROM	#columns
					WHERE	ScriptType IS NULL
					ORDER BY column_id
					FOR XML PATH('')
					)
				), 1, 2, '');

		IF @UnmappedColumns IS NOT NULL
		BEGIN
			DROP TABLE #columns;
			RAISERROR(N'Util.usp_ScriptTableData: table %s has columns with an unsupported data type: %s', 16, 1, @I_TableName, @UnmappedColumns);
			RETURN;
		END

		SELECT	@ColumnList = 
			SUBSTRING( 
				CONVERT(NVARCHAR(MAX), 
					(
					SELECT	',' + name  
					FROM	#columns
					ORDER BY column_id
					FOR XML PATH('')
					)
				), 2, 50000),
		@CheckSumColumnList = 
			SUBSTRING( 
				CONVERT(NVARCHAR(MAX), 
					(
					SELECT	',' + CheckSumColumn  
					FROM	#columns
					ORDER BY column_id
					FOR XML PATH('')
					)
				), 2, 50000),
		@UpdateColumnList = 
			SUBSTRING( 
				CONVERT(NVARCHAR(MAX), 
					(
					SELECT	',' + name + ' = src.' + name
					FROM	#columns
					WHERE	is_identity = 0	-- an identity column can't be updated, not even under IDENTITY_INSERT
					ORDER BY column_id
					FOR XML PATH('')
					)
				), 2, 50000),
		@XmlValueColumnList = 
			SUBSTRING( 
				CONVERT(NVARCHAR(MAX), 
					(
					SELECT	CASE WHEN ScriptType = 'xml' THEN ',c.query(''' + name + '/*'')' + name  
							ELSE ',c.value(''' + name + '[1]'', ''' + ScriptType + ''') ' + name  
							END 
					FROM	#columns
					ORDER BY column_id
					FOR XML PATH('')
					)
				), 2, 50000)

		-- all PK columns must be joined, otherwise the generated MERGE gets an empty/partial ON clause
		SELECT	@MatchKey =
			STUFF(
				CONVERT(NVARCHAR(MAX),
					(
					SELECT	' AND src.' + name + ' = trg.' + name
					FROM	#columns
					WHERE	is_pk = 1
					ORDER BY column_id
					FOR XML PATH('')
					)
				), 1, 5, '');

		IF @MatchKey IS NULL
		BEGIN
			-- no primary key: fall back to the first unique index
			SELECT	@MatchKey =
				STUFF(
					CONVERT(NVARCHAR(MAX),
						(
						SELECT	' AND src.' + c.name + ' = trg.' + c.name
						FROM	sys.index_columns ic
								INNER JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
						WHERE	ic.object_id = i.object_id
								AND ic.index_id = i.index_id
								AND ic.is_included_column = 0
						ORDER BY ic.key_ordinal
						FOR XML PATH('')
						)
					), 1, 5, '')
			FROM	sys.indexes i
			WHERE	i.object_id = OBJECT_ID(@I_TableName)
					AND i.is_unique = 1
					AND i.is_disabled = 0
			ORDER BY i.index_id;
		END

		IF @MatchKey IS NULL
		BEGIN
			DROP TABLE #columns;
			RAISERROR(N'Util.usp_ScriptTableData: table %s has no primary key or unique index, a MERGE match key cannot be generated.', 16, 1, @I_TableName);
			RETURN;
		END

		-- create select command to get the table data as XML
		SELECT	@cmd = CONCAT(@crlf,'SET @XmlOut = (',@crlf,
						N'SELECT	',@ColumnList,',',@crlf,
						N'		CHECKSUM(',@CheckSumColumnList,') [__RowCheckSum]',@crlf,
						N'FROM	',@I_TableName ,@crlf,
						N'FOR XML PATH(''row''),ROOT(''data'')',@crlf,
						N')');

	-- get the table data as XML
	EXECUTE sys.sp_executesql @cmd, N'@XmlOut XML OUT', @XmlOut = @TableRawXML OUT;

	-- ISNULL keeps an empty table from turning the whole script into NULL
	SELECT @O_Script = CONCAT(@O_Script, '''', REPLACE(ISNULL(CONVERT(NVARCHAR(MAX), @TableRawXML), N'<data/>'), '''', ''''''), '''')

	IF EXISTS (SELECT TOP 1 1 FROM #columns WHERE is_identity = 1)
	BEGIN
		SET @O_Script = CONCAT(@O_Script,@crlf,'SET IDENTITY_INSERT ',@I_TableName,' ON;',@crlf);
	END

	SELECT @O_Script = CONCAT(@O_Script,@crlf,
				   N';WITH trg AS',@crlf,
                   N'(',@crlf,
                   N'	SELECT	*,',@crlf,
                   N'			CHECKSUM(',@CheckSumColumnList,') [__RowCheckSum]',@crlf,
                   N'	FROM	',@I_TableName,@crlf,
                   N')',@crlf,
                   N'MERGE	trg',@crlf,
                   N'USING	(',@crlf,
                   N'		SELECT	',@XmlValueColumnList,@crlf,
                   N'				,c.value(''__RowCheckSum[1]'', ''int'') __RowCheckSum',@crlf,
                   N'		FROM	@TableData.nodes(''/data/row'') as T(C) ',@crlf,
                   N'		) src',@crlf,
                   N'ON ',@MatchKey,@crlf,
                   N'WHEN MATCHED AND trg.__RowCheckSum != src.__RowCheckSum THEN ',@crlf,
                   N'	UPDATE SET',@crlf,
                   N'			',@UpdateColumnList,@crlf,
                   N'WHEN NOT MATCHED THEN ',@crlf,
                   N'	INSERT (',@ColumnList,') VALUES (src.',REPLACE(@ColumnList, ',', ',src.'),')',@crlf,
                   N'WHEN NOT MATCHED BY SOURCE THEN',@crlf,
                   N'	DELETE;',@crlf);


	IF EXISTS (SELECT TOP (1) 1 FROM #columns WHERE is_identity = 1)
	BEGIN
		SET @O_Script = CONCAT(@O_Script,@crlf,'SET IDENTITY_INSERT ',@I_TableName,' OFF;',@crlf);
	END
	SET @O_Script = CONCAT(@O_Script,@crlf,'GO',@crlf);
	/**************** Print Max *************************/
	IF @I_PrintOutput = 1
	BEGIN
		EXECUTE [Util].[usp_PrintMax] @O_Script;
	END 
	DROP TABLE #columns;
END
GO
