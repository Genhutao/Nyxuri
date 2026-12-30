using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;

// Compiled as a windowless disposable executable. It has no activation or
// network code and can only finish a pre-created challenge next to itself.
internal static class BackendLaunchProbe
{
    private static int Main(string[] args)
    {
        try
        {
            Guid token;
            if (args.Length != 1 || !Guid.TryParseExact(args[0], "N", out token)) return 2;
            string root = Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location);
            if (Environment.GetEnvironmentVariable("NYXURI_TEST_MODE") != "1" ||
                !String.Equals(Path.GetDirectoryName(root), Environment.GetEnvironmentVariable("HOME"),
                               StringComparison.OrdinalIgnoreCase)) return 3;
            string request = Path.Combine(root, token.ToString("N") + ".waiting");
            if (!File.Exists(request)) return 4;
            using (var process = Process.GetCurrentProcess())
                File.WriteAllText(request, process.Id.ToString());
            File.Move(request, Path.ChangeExtension(request, ".done"));
            return 0;
        }
        catch { return 1; }
    }
}
