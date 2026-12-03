using CalendarDesk.Linux;

// Calendar Desk for Linux: C# on .NET 8, GTK 4 + libadwaita through Gir.Core.
if (args.Contains("--uninstall-user-data")) return Cleanup.Run();   // no window: used by the package's clean uninstall
if (args.Contains("--version")) { Console.WriteLine("Calendar Desk " + SettingsWindow.Version); return 0; }
Env.PickBackend(Native.LayerShellAvailable);   // before GTK starts
var app = new CalendarDeskApp();
return app.Run(args);
