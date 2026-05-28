using System;
using System.Linq;

namespace ProjectSync.Services;

/// <summary>
/// 6位项目码生成器（排除易混淆字符）
/// </summary>
public static class CodeGenerator
{
    private const string Charset = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
    private static readonly Random _random = new();

    public static string Generate(int length = 6)
    {
        return new string(Enumerable.Range(0, length)
            .Select(_ => Charset[_random.Next(Charset.Length)])
            .ToArray());
    }

    public static bool IsValid(string code)
    {
        return code.Length == 6 && code.All(c => Charset.Contains(c));
    }

    public static string Formatted(string code)
    {
        if (code.Length != 6) return code;
        return $"{code[..3]}-{code[3..]}";
    }
}
