# This file is dot-sourced by the release builder. Work only on staged copies.
function Get-ReleasePartHash($Entry) {
    $stream = $Entry.Open()
    try { [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)) }
    finally { $stream.Dispose() }
}

function Protect-TemplateExamples([string] $TemplateRoot, [hashtable] $Expected) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $part = 'xl/sharedStrings.xml'
    $pattern = [regex]::new('(?i)[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}')
    $ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'
    $mapping = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($name in ($Expected.Keys | Sort-Object)) {
        $path = Join-Path $TemplateRoot $name
        $beforeHash = (Get-FileHash -LiteralPath $path).Hash.ToLowerInvariant()
        $untouched = @{}
        $zip = [IO.Compression.ZipFile]::Open($path, [IO.Compression.ZipArchiveMode]::Update)
        try {
            foreach ($e in $zip.Entries | Where-Object { $_.FullName -ne $part }) {
                $untouched[$e.FullName] = Get-ReleasePartHash $e
            }
            $entry = $zip.GetEntry($part)
            if (!$entry) { throw "Missing shared strings in $name" }
            $time = $entry.LastWriteTime
            $stream = $entry.Open()
            try { $xml = [Xml.Linq.XDocument]::Load($stream, [Xml.Linq.LoadOptions]::PreserveWhitespace) }
            finally { $stream.Dispose() }
            if ($xml.Root.Name -ne [Xml.Linq.XName]::Get('sst', $ns)) { throw "Invalid shared strings in $name" }
            $nodes = @($xml.Descendants([Xml.Linq.XName]::Get('t', $ns)))
            $hits = @(foreach ($n in $nodes) { $pattern.Matches($n.Value) })
            if ($hits.Count -ne $Expected[$name]) { throw "Example-address count changed in $name; review release rules" }
            foreach ($n in $nodes) {
                $n.Value = $pattern.Replace($n.Value, [Text.RegularExpressions.MatchEvaluator] {
                    param($m)
                    if (!$mapping.ContainsKey($m.Value)) {
                        $mapping.Add($m.Value, ('apex-demo-{0:D2}@example.com' -f ($mapping.Count + 1)))
                    }
                    return $mapping[$m.Value]
                })
            }
            $entry.Delete()
            $next = $zip.CreateEntry($part, [IO.Compression.CompressionLevel]::Optimal)
            $next.LastWriteTime = $time
            $writer = $next.Open()
            try { $xml.Save($writer, [Xml.Linq.SaveOptions]::DisableFormatting) }
            finally { $writer.Dispose() }
        } finally { $zip.Dispose() }

        $zip = [IO.Compression.ZipFile]::OpenRead($path)
        try {
            if ($zip.Entries.Count -ne ($untouched.Count + 1)) { throw "Workbook part count changed in $name" }
            foreach ($key in $untouched.Keys) {
                $e = $zip.GetEntry($key)
                if (!$e -or (Get-ReleasePartHash $e) -ne $untouched[$key]) { throw "Unexpected workbook change in $name" }
            }
            $stream = $zip.GetEntry($part).Open()
            try { $actual = [Xml.Linq.XDocument]::Load($stream, [Xml.Linq.LoadOptions]::PreserveWhitespace) }
            finally { $stream.Dispose() }
            if (![Xml.Linq.XNode]::DeepEquals($xml.Root, $actual.Root)) { throw "Shared-string readback failed in $name" }
        } finally { $zip.Dispose() }

        [pscustomobject]@{
            Template = $name
            EmailOccurrencesReplaced = $hits.Count
            SharedStrings = $nodes.Count
            OtherPartsVerifiedUnchanged = $untouched.Count
            OriginalSha256 = $beforeHash
            StagedSha256 = (Get-FileHash -LiteralPath $path).Hash.ToLowerInvariant()
        }
    }
}
