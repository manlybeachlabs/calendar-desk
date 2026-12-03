using CalendarDesk.Core;
using CoreMenu = CalendarDesk.Core.MenuBuilder;
using CalendarDesk.Linux.Tray;

namespace CalendarDesk.Linux;

/// <summary>Maps the shared core's menu model and bar look onto the tray (DBusMenu rows, icon names).</summary>
public static class Adapter
{
    /// <summary>The core names icons like Mac symbols; the tray uses freedesktop icon names.</summary>
    public static string? Icon(string? sf) => sf switch
    {
        null or "" => null,
        "video" or "video.fill" => "camera-video-symbolic",
        "arrow.clockwise" => "view-refresh-symbolic",
        "calendar" => "x-office-calendar-symbolic",
        "gearshape" => "emblem-system-symbolic",
        "doc.text" or "doc" => "text-x-generic-symbolic",
        "link" => "insert-link-symbolic",
        "globe" => "web-browser-symbolic",
        "arrow.triangle.2.circlepath" => "software-update-available-symbolic",
        _ => null,
    };

    public static string BarIcon(string symbol) => symbol switch
    {
        "beach.umbrella.fill" => "calendar-desk-day-symbolic",
        "moon.stars.fill" => "calendar-desk-night-symbolic",
        _ => "calendar-desk-symbolic",
    };

    public sealed record Handlers(Action<MenuEntry> Click);

    public static List<MenuNode> ToNodes(IReadOnlyList<MenuEntry> entries, Handlers h)
    {
        var o = new List<MenuNode>();
        foreach (var e in entries)
        {
            if (e.IsAlternate) continue;                       // the ⌥ alternate has no counterpart in a tray menu: its Join row below does the job
            if (e.Separator) { o.Add(MenuNode.Sep()); continue; }
            var indent = new string(' ', e.Indent * 3);
            var entry = e;
            o.Add(new MenuNode
            {
                Label = indent + e.Title,
                Enabled = e.Enabled && !e.Header && e.Action != MenuAction.None,
                IconName = Icon(e.Icon),
                OnClick = e.Action == MenuAction.None ? null : () => h.Click(entry),
            });
            if (e.IsEventRow && e.JoinUrl != null)             // the Mac row carries a Join pill; here it is its own row under the meeting
            {
                var je = new MenuEntry { Title = "Join", Action = MenuAction.Join, JoinUrl = e.JoinUrl, Icon = "video" };
                o.Add(new MenuNode { Label = "      " + "Join " + Links.CallServiceName(e.JoinUrl), IconName = Icon("video"), OnClick = () => h.Click(je) });
            }
        }
        return o;
    }
}
