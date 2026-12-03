using Tmds.DBus.Protocol;

namespace CalendarDesk.Linux.Tray;

/// <summary>One row of the tray menu (DBusMenu).</summary>
public sealed class MenuNode
{
    public string Label = "";
    public bool Separator;
    public bool Enabled = true;
    public string? IconName;
    public bool? Checked;                       // null: no check mark
    public Action? OnClick;
    public string? Shortcut;                    // shown by some hosts, e.g. "Ctrl+R"
    public static MenuNode Sep() => new() { Separator = true };
}

/// <summary>What the tray icon shows.</summary>
public sealed record TrayLook(string IconName, string Label, string Tooltip, bool Attention);

/// <summary>
/// StatusNotifierItem (org.kde.StatusNotifierItem) plus its DBusMenu (com.canonical.dbusmenu) over the session bus, written directly
/// on Tmds.DBus.Protocol. GNOME shows it only with the AppIndicator extension (Ubuntu enables it by default); KDE, XFCE and others show it natively.
/// </summary>
public delegate void WriterBody(ref MessageWriter w);

public sealed class StatusNotifier : IDisposable
{
    const string ItemIface = "org.kde.StatusNotifierItem", MenuIface = "com.canonical.dbusmenu";
    const string ItemPath = "/StatusNotifierItem", MenuPath = "/MenuBar";
    readonly string _iconThemePath;
    DBusConnection? _conn;
    string _busName = "";
    TrayLook _look = new("calendar-desk-symbolic", "", "Calendar Desk", false);
    List<MenuNode> _menu = new();
    Dictionary<int, MenuNode> _byId = new();
    Dictionary<int, MenuNode> _prevById = new();   // the layout before, for clicks that were sent before the host saw the new one
    int _nextId = 1;
    MenuNode? Find(int id) => _byId.TryGetValue(id, out var n) ? n : _prevById.TryGetValue(id, out var o) ? o : null;
    uint _revision = 1;
    string _menuSig = "";
    readonly SynchronizationContext _ui;
    public event Action? MenuAboutToShow;     // the menu is about to open: rebuild it (runs on the UI thread)
    public event Action? Activated;           // a primary click (hosts that do not show the menu on click)
    public bool Registered { get; private set; }
    public DateTime StartedAt { get; private set; } = DateTime.MaxValue;
    /// <summary>Text beside the icon (Ayatana label). Off by default: with the Ubuntu AppIndicator extension a label stops the menu from opening on click (seen on GNOME 46); the text goes to the tooltip instead.</summary>
    public static bool ShowLabel => Environment.GetEnvironmentVariable("CALDESK_TRAY_LABEL") == "1";

    public StatusNotifier(string iconThemePath, SynchronizationContext ui) { _iconThemePath = iconThemePath; _ui = ui; }

    public async Task StartAsync()
    {
        _conn = new DBusConnection(new DBusConnectionOptions(DBusAddress.Session!) { OnException = e => Console.Error.WriteLine("tray dbus: " + e.Source + " " + e.Exception) });
        await _conn.ConnectAsync();
        _busName = $"org.kde.StatusNotifierItem-{Environment.ProcessId}-1";
        await _conn.RequestNameAsync(_busName, RequestNameOptions.Default);
        _conn.AddMethodHandler(new ItemHandler(this));
        _conn.AddMethodHandler(new MenuHandler(this));
        StartedAt = DateTime.UtcNow;
        await RegisterAsync();
        _ = Task.Run(KeepRegistered);
    }

    /// <summary>The host (GNOME Shell with the AppIndicator extension, plasmashell) may start after us or restart: every few seconds check who owns the watcher name and register again when it changed or the first try failed.</summary>
    async Task KeepRegistered()
    {
        string? owner = null;
        while (_conn != null)
        {
            await Task.Delay(5000);
            try
            {
                string? now = null;
                try { now = await _conn!.CallMethodAsync(BuildGetNameOwner(), (Message m, object? _) => m.GetBodyReader().ReadString(), null); } catch { }
                if (now == null) { Registered = false; owner = null; continue; }   // no watcher at the moment
                if (owner == null && Registered) owner = now;   // the first registration worked: only a later change registers again
                else if (!Registered || now != owner) { owner = now; await RegisterAsync(); }
            }
            catch { }
        }
    }
    MessageBuffer BuildGetNameOwner()
    {
        using var w = _conn!.GetMessageWriter();
        w.WriteMethodCallHeader("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetNameOwner", "s");
        w.WriteString("org.kde.StatusNotifierWatcher");
        return w.CreateMessage();
    }

    async Task RegisterAsync()
    {
        try
        {
            await _conn!.CallMethodAsync(BuildRegister());
            Registered = true;
        }
        catch (Exception e) { Registered = false; Console.Error.WriteLine("tray: no StatusNotifierWatcher (" + e.Message + ")"); }
    }

    MessageBuffer BuildRegister()
    {
        using var w = _conn!.GetMessageWriter();
        w.WriteMethodCallHeader("org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher", "org.kde.StatusNotifierWatcher", "RegisterStatusNotifierItem", "s");
        w.WriteString(_busName);
        return w.CreateMessage();
    }

    public void SetLook(TrayLook look)
    {
        var old = _look; _look = look;
        if (_conn == null) return;
        if (old.IconName != look.IconName || old.Attention != look.Attention) { Signal(ItemIface, "NewIcon"); Signal(ItemIface, "NewAttentionIcon"); Signal(ItemIface, "NewStatus", "s", (ref MessageWriter w) => w.WriteString(look.Attention ? "NeedsAttention" : "Active")); }
        if (old.Label != look.Label && ShowLabel) Signal(ItemIface, "XAyatanaNewLabel", "ss", (ref MessageWriter w) => { w.WriteString(look.Label); w.WriteString(look.Label); });
        if (old.Tooltip != look.Tooltip) Signal(ItemIface, "NewToolTip");
    }

    public void SetMenu(List<MenuNode> items)
    {
        var sig = string.Join("\n", items.Select(n => $"{n.Separator}|{n.Label}|{n.Enabled}|{n.IconName}|{n.Checked}"));
        if (sig == _menuSig) { _menu = items; var same = new Dictionary<int, MenuNode>(); int k = 0; foreach (var key in _byId.Keys.OrderBy(x => x)) same[key] = items[k++]; _byId = same; return; }   // nothing changed: same ids, no layout signal (the host would ask again)
        // a changed layout gets new ids that were never used before: a host that keeps items by id (the GNOME AppIndicator extension) then drops the old rows
        // instead of showing them next to the new ones
        var by = new Dictionary<int, MenuNode>();
        foreach (var n in items) by[_nextId++] = n;
        _prevById = _byId; _menu = items; _byId = by;           // replaced as a whole: a layout request in flight keeps the old one
        _menuSig = sig; _revision++;
        if (_conn != null) Signal(MenuIface, "LayoutUpdated", "ui", (ref MessageWriter w) => { w.WriteUInt32(_revision); w.WriteInt32(0); }, MenuPath);
    }

    void Signal(string iface, string member, string? sig = null, WriterBody? body = null, string path = ItemPath)
    {
        try
        {
            var w = _conn!.GetMessageWriter();
            w.WriteSignalHeader(null, path, iface, member, sig);
            body?.Invoke(ref w);
            _conn.TrySendMessage(w.CreateMessage());
        }
        catch { }
    }

    // ---- StatusNotifierItem ----
    VariantValue ItemProp(string name) => name switch
    {
        "Category" => "ApplicationStatus",
        "Id" => "calendar-desk",
        "Title" => "Calendar Desk",
        "Status" => _look.Attention ? "NeedsAttention" : "Active",
        "WindowId" => 0,
        "IconName" => _look.IconName,
        "IconThemePath" => _iconThemePath,
        "OverlayIconName" => "",
        "AttentionIconName" => _look.IconName,
        "AttentionMovieName" => "",
        "ItemIsMenu" => false,
        "Menu" => new ObjectPath(MenuPath),
        "XAyatanaLabel" => ShowLabel ? _look.Label : "",
        "XAyatanaLabelGuide" => "",
        "XAyatanaOrderingIndex" => 0u,
        _ => default,
    };
    static readonly string[] ItemProps = { "Category", "Id", "Title", "Status", "WindowId", "IconName", "IconThemePath", "OverlayIconName", "AttentionIconName", "AttentionMovieName", "ItemIsMenu", "Menu", "XAyatanaLabel", "XAyatanaLabelGuide", "XAyatanaOrderingIndex" };

    sealed class ItemHandler : IPathMethodHandler
    {
        readonly StatusNotifier _s; public ItemHandler(StatusNotifier s) { _s = s; }
        public string Path => ItemPath; public bool HandlesChildPaths => false;
        public ValueTask HandleMethodAsync(MethodContext ctx)
        {
            var m = ctx.Request; var member = m.MemberAsString;
            if (m.InterfaceAsString == "org.freedesktop.DBus.Properties")
            {
                var r = m.GetBodyReader(); var iface = r.ReadString();
                if (member == "GetAll")
                {
                    var d = new Dictionary<string, VariantValue>();
                    foreach (var p in ItemProps) d[p] = _s.ItemProp(p);
                    using var w = ctx.CreateReplyWriter("a{sv}"); w.WriteDictionary(d); ctx.Reply(w.CreateMessage());
                }
                else if (member == "Get")
                {
                    var pname = r.ReadString();
                    if (!ItemProps.Contains(pname)) { ctx.ReplyError("org.freedesktop.DBus.Error.UnknownProperty", "No property " + pname); return default; }
                    var v = _s.ItemProp(pname);
                    using var w = ctx.CreateReplyWriter("v"); w.WriteVariant(v); ctx.Reply(w.CreateMessage());
                }
                else ctx.ReplyUnknownMethodError();
                return default;
            }
            switch (member)
            {
                case "Activate": case "SecondaryAction": _s._ui.Post(_ => _s.Activated?.Invoke(), null); Empty(ctx); break;
                case "ContextMenu": case "Scroll": Empty(ctx); break;
                default: ctx.ReplyUnknownMethodError(); break;
            }
            return default;
        }
    }

    static void Empty(MethodContext ctx) { using var w = ctx.CreateReplyWriter(null); ctx.Reply(w.CreateMessage()); }

    // ---- DBusMenu ----
    Dictionary<string, VariantValue> NodeProps(MenuNode n)
    {
        var d = new Dictionary<string, VariantValue>();
        if (n.Separator) { d["type"] = "separator"; return d; }
        d["label"] = n.Label;
        if (!n.Enabled) d["enabled"] = false;
        if (n.IconName != null) d["icon-name"] = n.IconName;
        if (n.Checked != null) { d["toggle-type"] = "checkmark"; d["toggle-state"] = n.Checked.Value ? 1 : 0; }
        if (n.Shortcut != null) { /* shortcut is a(as): omitted, the label carries no accelerator */ }
        return d;
    }

    void WriteLayoutItem(ref MessageWriter w, Dictionary<int, MenuNode> by, int id, int depth)
    {
        w.WriteStructureStart();
        w.WriteInt32(id);
        if (id == 0) w.WriteDictionary(new Dictionary<string, VariantValue> { ["children-display"] = "submenu" });
        else w.WriteDictionary(by.TryGetValue(id, out var node) ? NodeProps(node) : new Dictionary<string, VariantValue>());
        var start = w.WriteArrayStart(DBusType.Variant);
        if (id == 0 && depth != 0)
            foreach (var kv in by)
            {
                w.WriteSignature("(ia{sv}av)");
                WriteLayoutItem(ref w, by, kv.Key, 0);
            }
        w.WriteArrayEnd(start);
    }

    sealed class MenuHandler : IPathMethodHandler
    {
        readonly StatusNotifier _s; public MenuHandler(StatusNotifier s) { _s = s; }
        public string Path => MenuPath; public bool HandlesChildPaths => false;
        public ValueTask HandleMethodAsync(MethodContext ctx)
        {
            var m = ctx.Request; var member = m.MemberAsString;
            if (m.InterfaceAsString == "org.freedesktop.DBus.Properties")
            {
                var r0 = m.GetBodyReader(); r0.ReadString();
                VariantValue Prop(string n) => n switch { "Version" => 3u, "TextDirection" => "ltr", "Status" => "normal", "IconThemePath" => new VariantValue(), _ => default };
                if (member == "GetAll")
                {
                    using var w = ctx.CreateReplyWriter("a{sv}");
                    w.WriteDictionary(new Dictionary<string, VariantValue> { ["Version"] = 3u, ["TextDirection"] = "ltr", ["Status"] = "normal" });
                    ctx.Reply(w.CreateMessage());
                }
                else if (member == "Get")
                {
                    var pn = r0.ReadString();
                    if (pn is not ("Version" or "TextDirection" or "Status")) { ctx.ReplyError("org.freedesktop.DBus.Error.UnknownProperty", "No property " + pn); return default; }
                    using var w = ctx.CreateReplyWriter("v"); w.WriteVariant(Prop(pn)); ctx.Reply(w.CreateMessage());
                }
                else ctx.ReplyUnknownMethodError();
                return default;
            }
            var r = m.GetBodyReader();
            switch (member)
            {
                case "GetLayout":
                {
                    int parent = r.ReadInt32(); int depth = r.ReadInt32();
                    var by = _s._byId; var rev = _s._revision;
                    var w = ctx.CreateReplyWriter("u(ia{sv}av)");
                    w.WriteUInt32(rev);
                    _s.WriteLayoutItem(ref w, by, parent == 0 ? 0 : parent, depth == 0 ? 0 : -1);
                    ctx.Reply(w.CreateMessage());
                    break;
                }
                case "GetGroupProperties":
                {
                    var ids = r.ReadArrayOfInt32();
                    using var w = ctx.CreateReplyWriter("a(ia{sv})");
                    var a = w.WriteArrayStart(DBusType.Struct);
                    foreach (var id in ids)
                        if (_s.Find(id) is { } n) { w.WriteStructureStart(); w.WriteInt32(id); w.WriteDictionary(_s.NodeProps(n)); }
                    w.WriteArrayEnd(a);
                    ctx.Reply(w.CreateMessage());
                    break;
                }
                case "GetProperty":
                {
                    int id = r.ReadInt32(); var name = r.ReadString();
                    using var w = ctx.CreateReplyWriter("v");
                    var d = _s.Find(id) is { } n ? _s.NodeProps(n) : new();
                    w.WriteVariant(d.TryGetValue(name, out var v) ? v : (VariantValue)"");
                    ctx.Reply(w.CreateMessage());
                    break;
                }
                case "Event":
                {
                    int id = r.ReadInt32(); var type = r.ReadString();
                    if (type == "clicked" && _s.Find(id) is { } n && n.Enabled) _s._ui.Post(_ => n.OnClick?.Invoke(), null);
                    Empty(ctx);
                    break;
                }
                case "EventGroup":
                {
                    using var w = ctx.CreateReplyWriter("ai"); var a = w.WriteArrayStart(DBusType.Int32); w.WriteArrayEnd(a); ctx.Reply(w.CreateMessage());
                    break;
                }
                case "AboutToShow":
                {
                    _s._ui.Post(_ => _s.MenuAboutToShow?.Invoke(), null);
                    using var w = ctx.CreateReplyWriter("b"); w.WriteBool(true); ctx.Reply(w.CreateMessage());
                    break;
                }
                default: ctx.ReplyUnknownMethodError(); break;
            }
            return default;
        }
    }

    public void Dispose() { _conn?.Dispose(); }
}
