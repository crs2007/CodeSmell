CREATE FUNCTION [Util].[UDF_ConvertTimeToHHMMSS](@I_Time DECIMAL(28, 3), @I_Unit VARCHAR(20))
RETURNS VARCHAR(20)
AS
--------------------------------------------------------------------------------------------------------------------------
-- Application Module:	Util
-- Procedure Name:      Util.UDF_ConvertTimeToHHMMSS
-- Create date:			22/06/2022
-- Author:				sharonr
-- Description:			Get Convert Time To HHMMSS(String)
--
-- Updates :  
--	On: ; By: 
--
--------------------------------------------------------------------------------------------------------------------------
BEGIN

	DECLARE @seconds DECIMAL(18, 3),
			@minutes INT,
			@hours	 INT;

	IF(@I_Unit = 'hour' OR @I_Unit = 'hh')
		SET @seconds = @I_Time * 60 * 60;
	ELSE IF(@I_Unit = 'minute' OR @I_Unit = 'mi' OR @I_Unit = 'n')
		SET @seconds = @I_Time * 60;
	ELSE IF(@I_Unit = 'second' OR @I_Unit = 'ss' OR @I_Unit = 's')
		SET @seconds = @I_Time;
	ELSE
		SET @seconds = 0; -- unknown time units

	SET @hours = CONVERT(INT, @seconds / 60 / 60);
	SET @minutes = CONVERT(INT, (@seconds / 60) - (@hours * 60));
	SET @seconds = @seconds % 60;

	RETURN CONCAT(REPLICATE('0',2 - LEN(@hours)),@hours,':'
		   , REPLICATE('0',2 - LEN(@minutes)),@minutes, ':'
		   , REPLICATE('0',6 - LEN(@seconds)),@seconds);

END;
GO

