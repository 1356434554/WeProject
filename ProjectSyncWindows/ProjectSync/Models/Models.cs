using System;
using System.Collections.Generic;
using System.Text.Json.Serialization;

namespace ProjectSync.Models;

public class Project
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Name { get; set; } = "";
    public string Code { get; set; } = "";
    public List<Milestone> Milestones { get; set; } = new();
    public List<Requirement> Requirements { get; set; } = new();
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public int Version { get; set; } = 1;

    public double Progress
    {
        get
        {
            if (Requirements.Count == 0) return 0;
            var completed = Requirements.FindAll(r => r.Status == "completed").Count;
            return (double)completed / Requirements.Count;
        }
    }
}

public class Milestone
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Title { get; set; } = "";
    public DateTime TargetDate { get; set; } = DateTime.UtcNow.AddDays(7);
    public string Status { get; set; } = "upcoming"; // upcoming, in_progress, completed, delayed
    public int SortOrder { get; set; }
    public List<int> ReminderDays { get; set; } = new() { 3, 2, 1 };
    public string ReminderTime { get; set; } = "16:00";
    public HashSet<string> SentReminders { get; set; } = new();
}

public class Requirement
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Title { get; set; } = "";
    public string Description { get; set; } = "";
    public string Assignee { get; set; } = "";
    public string Status { get; set; } = "todo"; // todo, developing, testing, completed
    public int Priority { get; set; } = 2; // 0=P0, 1=P1, 2=P2, 3=P3
    public Guid? MilestoneId { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}
