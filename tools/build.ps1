# Build from an ASCII path because Hvigor resolves junctions before checking paths.
$ErrorActionPreference = "Stop"
$source = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$stage = Join-Path ([System.IO.Path]::GetTempPath()) ("WhereDidMoneyGo-" + [guid]::NewGuid().ToString("N"))
if ($stage -match '[^a-zA-Z0-9_:.\\() @/-]') { throw "Set TEMP to a writable ASCII path." }
New-Item -ItemType Directory -Path $stage | Out-Null
foreach ($name in @("AppScope", "hvigor", "build-profile.json5", "hvigorfile.ts", "oh-package.json5", "oh-package-lock.json5", "code-linter.json5")) {
    $item = Join-Path $source $name
    if (Test-Path -LiteralPath $item) { Copy-Item -LiteralPath $item -Destination $stage -Recurse }
}
$entry = New-Item -ItemType Directory -Path (Join-Path $stage "entry")
foreach ($name in @("src", "hvigorfile.ts", "obfuscation-rules.txt", "oh-package.json5", "build-profile.json5")) {
    Copy-Item -LiteralPath (Join-Path "$source/entry" $name) -Destination $entry.FullName -Recurse
}
Push-Location $stage
try {
    devecocli.cmd build
    if ($LASTEXITCODE -ne 0) { throw "Hvigor failed. See $stage" }
    $out = New-Item -ItemType Directory -Force -Path "$source/dist"
    Copy-Item -Path "$stage/entry/build/default/outputs/default/*.hap" -Destination $out.FullName -Force
    Get-ChildItem -Path "$($out.FullName)/*.hap" | Get-FileHash -Algorithm SHA256
} finally { Pop-Location }
