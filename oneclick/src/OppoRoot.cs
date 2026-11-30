using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading;

// ============================================================
//  OPPO PYC110 (A7 Pro Max 5G) One-Click Root
//  ColorOS 16.1 / Android 16 / kernel 6.12.58-android16-6
//
//  Flow (verified 2026-11-29, ~1 min after first setup):
//    1. activate Shark Shell via start.sh
//    2. restart Shark app  -> "Shark Shell authorized"
//    3. tap "One-Click Jailbreak"  -> KernelSU LKM loads
//    4. verify uid=0
//
//  Root is TEMPORARY: after a reboot, run this again.
// ============================================================

namespace OppoRoot
{
    static class Program
    {
        static string _dir;
        static string _adb;
        static string _serial;
        static int _step;
        const int TotalSteps = 7;

        const string SharkPkg = "com.shark.kty";
        const string KsuPkg = "me.weishu.kernelsu";

        static void Main(string[] args)
        {
            Console.OutputEncoding = Encoding.UTF8;
            _dir = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
            _adb = ResolveAdb();

            Banner();
            try
            {
                if (!Step1_CheckAdb()) return;
                if (!Step2_FindDevice()) return;
                if (!Step3_CheckFirmware()) return;
                if (Step4_CheckApks()) return;
                Step5_ActivateShark();
                if (!Step6_Jailbreak()) return;
                Step7_Harden();
                Done();
            }
            catch (Exception ex)
            {
                Console.ForegroundColor = ConsoleColor.Red;
                Console.WriteLine();
                Console.WriteLine("  [X] Unexpected error: " + ex.Message);
                Console.ResetColor();
                Fail();
            }
            Pause();
        }

        // -------------------------------------------------- helpers
        static string ResolveAdb()
        {
            var pathVar = Environment.GetEnvironmentVariable("PATH") ?? "";
            foreach (var p in pathVar.Split(';'))
            {
                if (string.IsNullOrWhiteSpace(p)) continue;
                try { var c = Path.Combine(p.Trim(), "adb.exe"); if (File.Exists(c)) return c; } catch { }
            }
            var la = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            var pf = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
            string[] common =
            {
                Path.Combine(@"C:\Users\" + Environment.UserName, "software", "adb", "adb.exe"),
                @"C:\platform-tools\adb.exe",
                @"C:\adb\adb.exe",
                Path.Combine(la, "Android", "Sdk", "platform-tools", "adb.exe"),
                Path.Combine(pf, "platform-tools", "adb.exe")
            };
            foreach (var c in common) if (File.Exists(c)) return c;
            return Path.Combine(_dir, "bin", "adb.exe");
        }

        static void Banner()
        {
            Console.WriteLine();
            Console.ForegroundColor = ConsoleColor.Cyan;
            Console.WriteLine("  ============================================================");
            Console.WriteLine("    OPPO PYC110  -  One-Click Root");
            Console.WriteLine("    ColorOS 16.1  /  kernel 6.12.58-android16-6");
            Console.WriteLine("  ============================================================");
            Console.ResetColor();
            Console.WriteLine();
        }

        static void Ok(string m) { Console.ForegroundColor = ConsoleColor.Green; Console.Write("  [OK] "); Console.ResetColor(); Console.WriteLine(m); }
        static void Info(string m) { Console.WriteLine("  " + m); }
        static void Warn(string m) { Console.ForegroundColor = ConsoleColor.Yellow; Console.WriteLine("  [!] " + m); Console.ResetColor(); }
        static void Err(string m) { Console.ForegroundColor = ConsoleColor.Red; Console.WriteLine("  [X] " + m); Console.ResetColor(); }
        static void Head(string m)
        {
            _step++;
            Console.WriteLine();
            Console.ForegroundColor = ConsoleColor.Cyan;
            Console.Write("  [" + _step + "/" + TotalSteps + "] ");
            Console.ResetColor();
            Console.WriteLine(m);
        }

        static void Pause()
        {
            if (Console.IsInputRedirected) return;
            Console.WriteLine();
            Console.Write("  Press any key to exit . . . ");
            try { Console.ReadKey(true); } catch { }
            Console.WriteLine();
        }

        class Res { public int Code; public string Out; public string Err; }
        static Res Run(string exe, string args, int timeoutMs = 120000, bool echo = false)
        {
            var psi = new ProcessStartInfo(exe, args)
            {
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true,
                WorkingDirectory = _dir,
                StandardOutputEncoding = Encoding.UTF8,
                StandardErrorEncoding = Encoding.UTF8
            };
            var sb = new StringBuilder();
            var eb = new StringBuilder();
            using (var p = new Process())
            {
                p.StartInfo = psi;
                p.OutputDataReceived += (s, e) => { if (e.Data != null) { sb.AppendLine(e.Data); if (echo) Console.WriteLine("      " + e.Data); } };
                p.ErrorDataReceived += (s, e) => { if (e.Data != null) { eb.AppendLine(e.Data); if (echo) Console.WriteLine("      " + e.Data); } };
                p.Start();
                p.BeginOutputReadLine();
                p.BeginErrorReadLine();
                if (!p.WaitForExit(timeoutMs))
                {
                    try { p.Kill(); } catch { }
                    return new Res { Code = -1, Out = sb.ToString(), Err = "timeout" };
                }
                p.WaitForExit();
                return new Res { Code = p.ExitCode, Out = sb.ToString(), Err = eb.ToString() };
            }
        }

        static Res Adb(string args, int timeoutMs = 120000, bool echo = false)
        {
            string full = args;
            if (!string.IsNullOrEmpty(_serial) &&
                !args.StartsWith("start-server") && !args.StartsWith("kill-server") && !args.StartsWith("devices"))
                full = "-s " + _serial + " " + args;
            return Run(_adb, full, timeoutMs, echo);
        }

        static Res Sh(string cmd, int timeoutMs = 120000, bool echo = false)
        {
            return Adb("shell \"" + cmd.Replace("\"", "\\\"") + "\"", timeoutMs, echo);
        }

        static Res ShSu(string cmd, int timeoutMs = 300000, bool echo = false)
        {
            return Adb("shell \"su -c \\\"" + cmd.Replace("\"", "\\\"") + "\\\"\"", timeoutMs, echo);
        }

        static bool Ask(string q)
        {
            if (Console.IsInputRedirected) return false;
            Console.WriteLine();
            Console.ForegroundColor = ConsoleColor.Yellow;
            Console.Write("  " + q + " [y/N] ");
            Console.ResetColor();
            var k = Console.ReadKey(true);
            Console.WriteLine(k.KeyChar);
            return k.Key == ConsoleKey.Y;
        }

        static bool PkgInstalled(string pkg)
        {
            var r = Sh("pm list packages " + pkg);
            return r.Out.Contains("package:" + pkg);
        }

        // -------------------------------------------------- steps
        static bool Step1_CheckAdb()
        {
            Head("Checking adb...");
            if (!File.Exists(_adb))
            {
                Err("adb.exe not found");
                Info("Install Android SDK platform-tools, or put adb.exe in:");
                Info("  " + Path.Combine(_dir, "bin"));
                Fail();
                return false;
            }
            Info("using " + _adb);
            Run(_adb, "kill-server", 15000);
            Run(_adb, "start-server", 30000);
            Thread.Sleep(1500);
            Ok("adb ready");
            return true;
        }

        static bool Step2_FindDevice()
        {
            Head("Looking for device...");
            var r = Run(_adb, "devices", 30000);
            foreach (var ln in r.Out.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries))
            {
                var t = ln.Trim();
                if (t.EndsWith("\tdevice") || t.EndsWith(" device"))
                {
                    _serial = t.Split('\t', ' ')[0].Trim();
                    break;
                }
            }
            if (string.IsNullOrEmpty(_serial))
            {
                Err("No device found");
                Console.WriteLine();
                Info("Check:");
                Info("  1) USB cable connected");
                Info("  2) Settings > About > tap Build number 7x > Developer options > USB debugging = ON");
                Info("  3) Tapped 'Allow' on the phone prompt");
                Console.WriteLine();
                Console.WriteLine(r.Out);
                Fail();
                return false;
            }
            Ok("device: " + _serial);
            return true;
        }

        static bool Step3_CheckFirmware()
        {
            Head("Checking firmware...");
            string ver = Sh("getprop ro.build.version.incremental").Out.Trim();
            string ker = Sh("uname -r").Out.Trim();
            string model = Sh("getprop ro.product.model").Out.Trim();
            Console.WriteLine();
            Info("Model:  " + model);
            Info("ROM:    " + ver);
            Info("Kernel: " + ker);
            Console.WriteLine();

            if (!ker.Contains("6.12.58-android16-6"))
            {
                Warn("KERNEL MISMATCH");
                Info("expected: 6.12.58-android16-6-g7704a1ae279b-ab15213644-4k");
                Info("actual:   " + ker);
                Info("The system may have been updated. The exploit may not work.");
                Info("A failed attempt cannot brick the phone (reboot restores).");
                if (!Ask("Continue anyway?")) { Fail(); return false; }
            }
            else Ok("kernel matches");
            return true;
        }

        // returns true if prerequisite APKs are missing (caller should stop)
        static bool Step4_CheckApks()
        {
            Head("Checking installed apps...");
            bool shark = PkgInstalled(SharkPkg);
            bool ksu = PkgInstalled(KsuPkg);

            Ok((shark ? "Shark" : "Shark MISSING") + " / " + (ksu ? "KernelSU" : "KernelSU MISSING"));

            if (shark && ksu) return false;

            Console.WriteLine();
            Warn("Required apps are missing. Install them first.");
            Console.WriteLine();
            Info("Files in apk\\ folder:");
            Info("  Shark-Moto-v2.6.26.apk        -> " + SharkPkg);
            Info("  KernelSU-v3.3.1-me.weishu.apk -> " + KsuPkg);
            Console.WriteLine();
            Info("Install command (run these, then re-run this exe):");
            Info("  adb install -r apk\\Shark-Moto-v2.6.26.apk");
            Info("  adb install -r apk\\KernelSU-v3.3.1-me.weishu.apk");
            Console.WriteLine();
            Info("IMPORTANT: KernelSU must be the OFFICIAL package (me.weishu.kernelsu).");
            Info("Shark's late-load only searches a hardcoded manager list that");
            Info("does NOT include forks like com.qiuyu.ksu - that was the cause");
            Info("of 8 consecutive failures during development.");

            if (Ask("Install both APKs automatically now?"))
            {
                string sharkApk = Path.Combine(_dir, "apk", "Shark-Moto-v2.6.26.apk");
                string ksuApk = Path.Combine(_dir, "apk", "KernelSU-v3.3.1-me.weishu.apk");
                if (File.Exists(ksuApk)) { Info("installing KernelSU..."); Adb("install -r \"" + ksuApk + "\"", 180000, true); }
                if (File.Exists(sharkApk)) { Info("installing Shark..."); Adb("install -r \"" + sharkApk + "\"", 180000, true); }
                Thread.Sleep(2000);
                if (PkgInstalled(SharkPkg) && PkgInstalled(KsuPkg))
                {
                    Ok("both apps installed");
                    return false;
                }
            }

            Fail();
            return true;
        }

        static void Step5_ActivateShark()
        {
            Head("Activating Shark Shell...");
            const string startSh = "/storage/emulated/0/Android/data/com.shark.kty/files/start.sh";

            var chk = Sh("ls " + startSh);
            if (chk.Out.Contains("No such file"))
            {
                Warn("start.sh not found - launch Shark app once so it creates it");
                Info("  adb shell monkey -p com.shark.kty -c android.intent.category.LAUNCHER 1");
                Sh("monkey -p " + SharkPkg + " -c android.intent.category.LAUNCHER 1", 60000);
                Thread.Sleep(8000);
                chk = Sh("ls " + startSh);
            }

            var r = Sh("sh " + startSh, 60000);
            var outp = (r.Out + r.Err).Trim();
            if (outp.Contains("started") || r.Code == 0)
            {
                Ok("Shark Shell started");
            }
            else
            {
                Warn("start.sh output: " + outp);
                Info("continuing anyway - the app may still connect");
            }

            // restart Shark so it picks up the shell service
            Sh("am force-stop " + SharkPkg, 30000);
            Thread.Sleep(2000);
            Sh("monkey -p " + SharkPkg + " -c android.intent.category.LAUNCHER 1", 60000);
            Thread.Sleep(6000);
            Ok("Shark app restarted");
        }

        // Locate the "One-Click Jailbreak" row by dumping the UI hierarchy
        // instead of hard-coding screen coordinates. Fixed coordinates broke
        // on 2026-12-01: the row sits at y~1162, not 1244, and eyeballing a
        // screenshot is unreliable because it is scaled.
        // Returns "x y" or null.
        static string FindJailbreakButton()
        {
            try
            {
                Sh("uiautomator dump /sdcard/_ksu_ui.xml", 30000);
                var r = Adb("shell cat /sdcard/_ksu_ui.xml", 30000);
                if (r.Code != 0 || string.IsNullOrEmpty(r.Out)) return null;

                // Find text="一键越狱" then walk backwards to the enclosing
                // clickable node and take its bounds centre.
                int idx = r.Out.IndexOf("一键越狱");
                if (idx < 0) return null;

                int nodeStart = r.Out.LastIndexOf("<node", idx);
                if (nodeStart < 0) return null;

                // Scan backwards from the text node for clickable="true".
                int searchEnd = nodeStart;
                for (int hop = 0; hop < 6 && searchEnd > 0; hop++)
                {
                    int candStart = r.Out.LastIndexOf("<node", searchEnd - 1);
                    if (candStart < 0) break;
                    int candEnd = r.Out.IndexOf(">", candStart);
                    if (candEnd < 0) break;
                    string node = r.Out.Substring(candStart, candEnd - candStart);

                    if (node.Contains("clickable=\"true\""))
                    {
                        var m = System.Text.RegularExpressions.Regex.Match(
                            node, @"bounds=""\[(\d+),(\d+)\]\[(\d+),(\d+)\]""");
                        if (m.Success)
                        {
                            int x = (int.Parse(m.Groups[1].Value) + int.Parse(m.Groups[3].Value)) / 2;
                            int y = (int.Parse(m.Groups[2].Value) + int.Parse(m.Groups[4].Value)) / 2;
                            return x + " " + y;
                        }
                    }
                    searchEnd = candStart;
                }
            }
            catch { }
            return null;
        }

        static bool Step6_Jailbreak()
        {
            Head("Triggering jailbreak...");
            Info("A black screen for 10-60 s is NORMAL (race stage).");
            Console.WriteLine();

            // Resolve the button position from the live UI tree.
            string pos = FindJailbreakButton();
            if (pos != null)
                Info("Located 'One-Click Jailbreak' at (" + pos + ")");
            else
            {
                pos = "636 1162";   // measured on PYC110, ColorOS 16.1
                Warn("UI dump failed; falling back to (" + pos + ")");
            }

            // try up to 3 rounds
            for (int round = 1; round <= 3; round++)
            {
                if (round > 1)
                {
                    Console.WriteLine();
                    Warn("attempt " + round + "/3 ...");
                    Sh("am force-stop " + SharkPkg, 30000);
                    Thread.Sleep(2000);
                    Sh("monkey -p " + SharkPkg + " -c android.intent.category.LAUNCHER 1", 60000);
                    Thread.Sleep(6000);
                    // Re-resolve after restart: layout may have shifted.
                    string again = FindJailbreakButton();
                    if (again != null) pos = again;
                }

                Sh("input tap " + pos, 30000);

                // wait up to 90 s for root
                for (int i = 0; i < 18; i++)
                {
                    Thread.Sleep(5000);
                    var chk = ShSu("id");
                    if (chk.Code == 0 && chk.Out.Contains("uid=0"))
                    {
                        Ok("uid=0 obtained");
                        return true;
                    }
                    Console.Write(".");
                }
                Console.WriteLine();
            }

            Err("jailbreak did not yield root after 3 attempts");
            Console.WriteLine();
            Info("Possible reasons:");
            Info("  - Shark app not showing 'Shark Shell authorized' (re-run exe)");
            Info("  - Tap coordinates changed (screen size/resolution differs)");
            Info("  - Kernel updated (exploit patched)");
            Console.WriteLine();
            Info("Manual fallback:");
            Info("  1) open Shark app on the phone");
            Info("  2) confirm it says 'Shark Shell authorized'");
            Info("  3) tap 'One-Click Jailbreak' manually");
            Fail();
            return false;
        }

        static void Step7_Harden()
        {
            Head("System hardening (OTA / ads / telemetry)...");
            string h = Path.Combine(_dir, "harden.sh");
            if (!File.Exists(h)) { Warn("harden.sh missing - skipped"); return; }

            Adb("push \"" + h + "\" /data/local/tmp/harden.sh", 60000);
            var r = ShSu("sh /data/local/tmp/harden.sh", 240000);
            foreach (var ln in r.Out.Split('\n'))
            {
                var t = ln.Trim();
                if (t.Length == 0) continue;
                if (t.StartsWith("[") || t.Contains("OK") || t.Contains("SKIP") ||
                    t.Contains("disabled") || t.Contains("roo") || t.Contains("SELinux"))
                    Console.WriteLine("      " + t);
            }
            Ok("hardening applied");
        }

        static void Done()
        {
            Console.WriteLine();
            Console.ForegroundColor = ConsoleColor.Green;
            Console.WriteLine("  ============================================================");
            Console.WriteLine("    DONE");
            Console.WriteLine("  ============================================================");
            Console.ResetColor();
            Console.WriteLine();
            Info("Verify root:");
            Info("  adb -s " + _serial + " shell su -c id");
            Console.WriteLine();
            Warn("Root is TEMPORARY. After a reboot, run this exe again (~1 min).");
            Info("Disabled packages (OTA/ads) persist across reboots.");
        }

        static void Fail()
        {
            Console.WriteLine();
            Console.ForegroundColor = ConsoleColor.Red;
            Console.WriteLine("  ------------------------------------------------------------");
            Console.WriteLine("   Not completed. Fix the issue above and run again.");
            Console.WriteLine("  ------------------------------------------------------------");
            Console.ResetColor();
        }
    }
}
