using Microsoft.SqlServer.Server;
using System;
using System.Collections;
using System.Data.SqlTypes;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;

public class UserDefinedFunctions
{
    public static void FillRegexMatchRow(object input, [SqlFacet(MaxSize = -1)] out SqlString match)
    {
        match = new SqlString(input.ToString());
    }

    public static void FillRegexRow(object input, [SqlFacet(MaxSize = -1)] out SqlString match)
    {
        match = new SqlString(input.ToString());
    }

    [SqlFunction(DataAccess=DataAccessKind.None, IsDeterministic=true, IsPrecise=true, Name="ufn_Util_clr_RegexIsMatch", SystemDataAccess=SystemDataAccessKind.None)]
    public static SqlBoolean RegexIsMatch([SqlFacet(MaxSize=-1)] SqlString Input, SqlString Pattern, SqlBoolean IsCS)
    {
        bool flag = false;
        try
        {
            Regex regex;
            if (IsCS.IsTrue)
            {
                regex = new Regex(Pattern.Value);
            }
            else
            {
                RegexOptions ignoreCase = RegexOptions.IgnoreCase;
                regex = new Regex(Pattern.Value, ignoreCase);
            }
            flag = regex.IsMatch(Input.ToString());
        }
        catch (Exception)
        {
        }
        return new SqlBoolean(flag);
    }

    [SqlFunction(DataAccess=DataAccessKind.None, IsDeterministic=true, IsPrecise=true, Name="ufn_Util_clr_RegexMatch", SystemDataAccess=SystemDataAccessKind.None, FillRowMethodName="FillRegexMatchRow", TableDefinition="MatchText nvarchar(MAX)")]
    public static IEnumerable RegexMatch([SqlFacet(MaxSize=-1)] SqlString Input, SqlString Pattern, SqlBoolean IsCS, SqlInt32 arg)
    {
        IEnumerable enumerable;
        if ((Input.IsNull | Pattern.IsNull) | arg.IsNull)
        {
            enumerable = string.Empty;
        }
        else
        {
            RegexOptions options = !IsCS.IsTrue ? (RegexOptions.Multiline | RegexOptions.IgnoreCase) : RegexOptions.Multiline;
            MatchCollection matchs = Regex.Matches(Input.Value, Pattern.Value, options);
            string[] strArray = new string[matchs.Count];
            int index = 0;
            while (true)
            {
                if (index >= strArray.Length)
                {
                    enumerable = strArray;
                    break;
                }
                strArray[index] = matchs[index].Groups[arg.Value].Value;
                index++;
            }
        }
        return enumerable;
    }

    [return: SqlFacet(MaxSize=-1)]
    [SqlFunction(DataAccess=DataAccessKind.None, IsDeterministic=true, IsPrecise=true, Name="ufn_Util_clr_RegexReplace", SystemDataAccess=SystemDataAccessKind.None)]
    public static SqlString RegexReplace([SqlFacet(MaxSize=-1)] SqlString Input, SqlString Pattern, [SqlFacet(MaxSize=-1)] SqlString Replacement, SqlBoolean IsCS)
    {
        SqlString @null;
        if (!(Input.IsNull | Pattern.IsNull))
        {
            RegexOptions options = !IsCS.IsTrue ? (RegexOptions.Multiline | RegexOptions.IgnoreCase) : RegexOptions.Multiline;
            try
            {
                return new SqlString(Regex.Replace(Input.Value, Pattern.Value, Replacement.Value, options));
            }
            catch
            {
            }
            @null = SqlString.Null;
        }
        else
        {
            @null = SqlString.Null;
        }
        return @null;
    }

    [SqlFunction(DataAccess=DataAccessKind.None, IsDeterministic=true, IsPrecise=true, Name="ufn_Util_clr_RegexSplit", SystemDataAccess=SystemDataAccessKind.None, FillRowMethodName="FillRegexRow", TableDefinition="MatchText nvarchar(MAX)")]
    public static IEnumerable RegexSplit([SqlFacet(MaxSize=-1)] SqlString Input, SqlString Pattern, SqlBoolean IsCS)
    {
        IEnumerable enumerable;
        if (Input.IsNull | Pattern.IsNull)
        {
            enumerable = string.Empty;
        }
        else
        {
            RegexOptions options = !IsCS.IsTrue ? (RegexOptions.Multiline | RegexOptions.IgnoreCase) : RegexOptions.Multiline;
            enumerable = Regex.Split(Input.Value, Pattern.Value, options);
        }
        return enumerable;
    }
}

