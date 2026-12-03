using System;
using Microsoft.Win32;

namespace CalendarDesk.Windows;

/// <summary>Is a program using the microphone right now? Windows keeps that in the privacy settings' consent store: an app that is recording has a
/// start time and no stop time. Used to show the corner notice instead of the full-screen card during a call.</summary>
public static class Microphone
{
    const string Store = @"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone";

    public static bool InUse()
    {
        if (Env.Get("NEXTCAL_FAKE_MIC") is { } f) return f == "on";
        try
        {
            using var root = Registry.CurrentUser.OpenSubKey(Store);
            return root != null && Any(root, 0);
        }
        catch (Exception e) when (e is System.Security.SecurityException or UnauthorizedAccessException or System.IO.IOException) { return false; }
    }

    static bool Any(RegistryKey key, int depth)
    {
        if (key.GetValue("LastUsedTimeStart") is long start && start > 0 && key.GetValue("LastUsedTimeStop") is long stop && stop == 0) return true;
        if (depth > 2) return false;
        foreach (var name in key.GetSubKeyNames())
        {
            using var sub = key.OpenSubKey(name);
            if (sub != null && Any(sub, depth + 1)) return true;
        }
        return false;
    }
}
