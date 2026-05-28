using System;
using System.IO;
using System.Text.Json;
using System.Collections.Generic;
using System.Linq;
using ProjectSync.Models;

namespace ProjectSync.Services;

/// <summary>
/// JSON 文件持久化管理器
/// </summary>
public class PersistenceManager
{
    private static readonly Lazy<PersistenceManager> _instance = new(() => new PersistenceManager());
    public static PersistenceManager Shared => _instance.Value;

    private readonly string _dataDir;
    private readonly JsonSerializerOptions _options;

    private PersistenceManager()
    {
        _dataDir = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
            "ProjectSync", "projects"
        );
        Directory.CreateDirectory(_dataDir);

        _options = new JsonSerializerOptions
        {
            WriteIndented = true,
            PropertyNamingPolicy = JsonNamingPolicy.CamelCase
        };
    }

    public void Save(Project project)
    {
        var path = Path.Combine(_dataDir, $"{project.Code}.json");
        var json = JsonSerializer.Serialize(project, _options);
        File.WriteAllText(path, json);
        // 记录最后使用的项目码
        File.WriteAllText(Path.Combine(_dataDir, ".last"), project.Code);
    }

    public Project? Load(string code)
    {
        var path = Path.Combine(_dataDir, $"{code}.json");
        if (!File.Exists(path)) return null;
        var json = File.ReadAllText(path);
        return JsonSerializer.Deserialize<Project>(json, _options);
    }

    public Project? LoadLastProject()
    {
        var lastFile = Path.Combine(_dataDir, ".last");
        if (!File.Exists(lastFile)) return null;
        var code = File.ReadAllText(lastFile).Trim();
        return Load(code);
    }

    public List<Project> ListProjects()
    {
        var projects = new List<Project>();
        foreach (var file in Directory.GetFiles(_dataDir, "*.json"))
        {
            try
            {
                var json = File.ReadAllText(file);
                var project = JsonSerializer.Deserialize<Project>(json, _options);
                if (project != null) projects.Add(project);
            }
            catch { }
        }
        return projects.OrderByDescending(p => p.CreatedAt).ToList();
    }

    public void Delete(string code)
    {
        var path = Path.Combine(_dataDir, $"{code}.json");
        if (File.Exists(path)) File.Delete(path);
    }
}
