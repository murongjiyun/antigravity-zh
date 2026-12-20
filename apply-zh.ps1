$ErrorActionPreference = 'Stop'

$binDir = Join-Path $env:LOCALAPPDATA 'Programs\Antigravity\resources\bin'
$lsExe = Join-Path $binDir 'language_server.exe'
$lsOrig = Join-Path $binDir 'language_server_orig.exe'
$zhDir = Join-Path $env:LOCALAPPDATA 'antigravity-zh'
$webuiDir = Join-Path $zhDir 'webui'

# Prefer language_server_orig.exe if already patched once
$sourceExe = if (Test-Path $lsOrig) { $lsOrig } else { $lsExe }
if (-not (Test-Path $sourceExe)) {
    throw "Antigravity language_server.exe not found at: $binDir"
}

Write-Host "[1/4] Extracting embedded webui ZIP from $sourceExe ..."
Add-Type -AssemblyName System.IO.Compression.FileSystem
$bytes = [System.IO.File]::ReadAllBytes($sourceExe)

# Locate last EOCD signature (PK 05 06)
$eocd = -1
for ($i = $bytes.Length - 22; $i -ge 0; $i--) {
    if ($bytes[$i] -eq 0x50 -and $bytes[$i+1] -eq 0x4B -and $bytes[$i+2] -eq 0x05 -and $bytes[$i+3] -eq 0x06) {
        $eocd = $i
        break
    }
}
if ($eocd -lt 0) { throw "Embedded ZIP EOCD not found in $sourceExe" }

$cdSize = [BitConverter]::ToUInt32($bytes, $eocd + 12)
$cdOffset = [BitConverter]::ToUInt32($bytes, $eocd + 16)
$commentLen = [BitConverter]::ToUInt16($bytes, $eocd + 20)
$zipStart = [int]($eocd - $cdSize - $cdOffset)
$zipLen = [int](($eocd + 22 + $commentLen) - $zipStart)

if ($bytes[$zipStart] -ne 0x50 -or $bytes[$zipStart+1] -ne 0x4B -or $bytes[$zipStart+2] -ne 0x03 -or $bytes[$zipStart+3] -ne 0x04) {
    throw "Computed ZIP start ($zipStart) is not a valid PK0304 header."
}

if (Test-Path $webuiDir) { Remove-Item $webuiDir -Recurse -Force }
New-Item -ItemType Directory -Path $webuiDir -Force | Out-Null

$zipTmp = Join-Path $zhDir 'webui.zip'
$fs = [System.IO.File]::OpenWrite($zipTmp)
$fs.Write($bytes, $zipStart, $zipLen)
$fs.Close()
[System.IO.Compression.ZipFile]::ExtractToDirectory($zipTmp, $webuiDir)
Remove-Item $zipTmp -Force

Write-Host "[2/4] Enabling enable-i18n switch in webui/main.js ..."
$mainJs = Join-Path $webuiDir 'main.js'
$content = [System.IO.File]::ReadAllText($mainJs, [System.Text.Encoding]::UTF8)
$pattern = 'async function ([A-Za-z0-9_$]+)\(a,b\)\{var c=!!window\.__APP_CONFIG__\?\.devMode,.*?finally\{d\(\)\}\}'
$newContent = [regex]::Replace($content, $pattern, 'async function $1(a,b){return!0}', [System.Text.RegularExpressions.RegexOptions]::Singleline)
if ($newContent -eq $content) {
    throw "Could not find enable-i18n gate function in main.js"
}
[System.IO.File]::WriteAllText($mainJs, $newContent, [System.Text.UTF8Encoding]::new($false))

Write-Host "[3/4] Compiling native wrapper via .NET csc.exe ..."
$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { throw "csc.exe not found at $csc" }

$csPath = Join-Path $zhDir 'ls_wrapper.cs'
$csCode = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Text;

class Program {
    static string QuoteArg(string arg) {
        if (string.IsNullOrEmpty(arg)) return "\"\"";
        bool q = false;
        foreach (char c in arg) {
            if (c == ' ' || c == '\t' || c == '\n' || c == '\v' || c == '"') { q = true; break; }
        }
        if (!q) return arg;
        var sb = new StringBuilder("\"");
        int bs = 0;
        foreach (char c in arg) {
            if (c == '\\') bs++;
            else if (c == '"') { sb.Append('\\', bs * 2 + 1).Append('"'); bs = 0; }
            else { if (bs > 0) { sb.Append('\\', bs); bs = 0; } sb.Append(c); }
        }
        if (bs > 0) sb.Append('\\', bs * 2);
        return sb.Append('"').ToString();
    }

    static int Main(string[] args) {
        string selfDir = Path.GetDirectoryName(typeof(Program).Assembly.Location);
        string origExe = Path.Combine(selfDir, "language_server_orig.exe");
        if (!File.Exists(origExe)) return 1;

        bool probeOnly = false, hasLocale = false, hasBundle = false;
        foreach (string a in args) {
            if (a == "--stamp" || a == "-stamp" || a == "--help" || a == "-help" || a == "-h" || a == "--version") probeOnly = true;
            if (a == "--locale" || a == "-locale" || a.StartsWith("--locale=") || a.StartsWith("-locale=")) hasLocale = true;
            if (a == "--web_bundle_path" || a == "-web_bundle_path" || a.StartsWith("--web_bundle_path=") || a.StartsWith("-web_bundle_path=")) hasBundle = true;
        }

        var finalArgs = new List<string>();
        string webuiDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "antigravity-zh", "webui");
        if (!probeOnly) {
            if (!hasLocale) { finalArgs.Add("--locale"); finalArgs.Add("zh-CN"); }
            if (!hasBundle && Directory.Exists(webuiDir)) { finalArgs.Add("--web_bundle_path"); finalArgs.Add(webuiDir); }
        }
        finalArgs.AddRange(args);

        var quoted = new List<string>(finalArgs.Count);
        foreach (string a in finalArgs) quoted.Add(QuoteArg(a));

        var psi = new ProcessStartInfo {
            FileName = origExe,
            Arguments = string.Join(" ", quoted.ToArray()),
            UseShellExecute = false
        };
        using (var p = Process.Start(psi)) {
            p.WaitForExit();
            return p.ExitCode;
        }
    }
}
'@
[System.IO.File]::WriteAllText($csPath, $csCode, [System.Text.UTF8Encoding]::new($false))

$wrapperExe = Join-Path $zhDir 'language_server_wrapper.exe'
& $csc /nologo /optimize /out:$wrapperExe $csPath
if ($LASTEXITCODE -ne 0) { throw "csc.exe compile failed" }

Write-Host "[4/4] Installing wrapper to $binDir ..."
if (-not (Test-Path $lsOrig)) {
    Move-Item $lsExe $lsOrig -Force
}
Copy-Item $wrapperExe $lsExe -Force

Write-Host "Verifying wrapper (--stamp):"
& $lsExe --stamp
