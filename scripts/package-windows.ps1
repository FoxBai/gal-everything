[CmdletBinding()]
param(
    [ValidateSet('x64','arm64')][string]$Arch = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant(),
    [switch]$Test
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$target = if ($Arch -eq 'arm64') { 'aarch64-pc-windows-msvc' } else { 'x86_64-pc-windows-msvc' }
$out = Join-Path $root "dist\GalEverything-win-$Arch"
Push-Location $root
try {
    rustup target add $target
    if ($LASTEXITCODE) { throw 'rustup target failed' }
    # Statically link the Rust side's C runtime for PCs without developer tools.
    $env:CARGO_ENCODED_RUSTFLAGS = '-Ctarget-feature=+crt-static'
    cargo build --release --locked --manifest-path core/Cargo.toml --target $target -p gal-ffi
    if ($LASTEXITCODE) { throw 'Rust build failed' }
    $dll = Join-Path $root "core\target\$target\release\gal_ffi.dll"
    if (!(Test-Path $dll)) { throw 'gal_ffi.dll missing' }

    $font = Join-Path $root 'assets\pack_default\fonts\HarmonyOS_Sans_SC_Regular.ttf'
    $sha = '297b088424be212207df2ce8b98e335468b782aa6b96832af0b8b773d711e2b1'
    if (!(Test-Path $font) -or (Get-FileHash $font).Hash -ne $sha) {
        $uri = 'https://media.githubusercontent.com/media/Jannchie/223/5867a3c846cebf5a53ce40c226bf47dd81e1f098/src/assets/fonts/HarmonyOS_Sans_SC_Regular.ttf'
        Invoke-WebRequest -Uri $uri -OutFile "$font.tmp" -MaximumRetryCount 3
        if ((Get-FileHash "$font.tmp").Hash -ne $sha) { throw 'Font digest did not match' }
        Move-Item "$font.tmp" $font -Force
    }

    # ICO directory containing PNG entries for the desktop, taskbar and Explorer.
    Add-Type -AssemblyName System.Drawing
    $obj = New-Item -ItemType Directory -Path 'apps/windows/obj' -Force
    $source = [Drawing.Bitmap]::FromFile((Resolve-Path 'assets/pack_default/ui/app_icon.png').Path)
    $ico = [IO.BinaryWriter]::new([IO.File]::Create((Join-Path $obj.FullName 'App.ico')))
    try {
        $sizes = @(16,24,32,48,64,128,256)
        $ico.Write([uint16]0); $ico.Write([uint16]1); $ico.Write([uint16]$sizes.Count)
        $offset = 6+16*$sizes.Count
        $data = [IO.MemoryStream]::new()
        foreach ($n in $sizes) {
            $bitmap = [Drawing.Bitmap]::new($source,[int]$n,[int]$n)
            $png = [IO.MemoryStream]::new()
            $bitmap.Save($png,[Drawing.Imaging.ImageFormat]::Png)
            $ico.Write([byte]($n%256)); $ico.Write([byte]($n%256)); $ico.Write([uint16]0)
            $ico.Write([uint16]1); $ico.Write([uint16]32)
            $ico.Write([int]$png.Length); $ico.Write([int]($offset+$data.Length))
            $png.WriteTo($data); $png.Dispose(); $bitmap.Dispose()
        }
        $ico.Write($data.ToArray()); $data.Dispose()
    } finally { $ico.Dispose(); $source.Dispose() }

    if (Test-Path $out) { Remove-Item -LiteralPath $out -Recurse -Force }
    dotnet publish apps/windows/GalEverything.csproj -c Release -r "win-$Arch" --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:EnableCompressionInSingleFile=true "-p:CoreDll=$dll" -o $out
    if ($LASTEXITCODE) { throw 'Windows publish failed' }
    Copy-Item LICENSE $out
    if ($Test) {
        $results = New-Item -ItemType Directory -Force -Path "dist\test-$Arch"
        $fixture = (Resolve-Path 'core/crates/gal-cli/tests/fixtures/mixed-pages.pdf').Path
        $testArgs = '--self-test "{0}" "{1}"' -f $results.FullName,$fixture
        $player = Start-Process -FilePath "$out\GalEverything.exe" -ArgumentList $testArgs -WorkingDirectory $env:TEMP -PassThru
        if (!$player.WaitForExit(150000)) { $player.Kill(); throw 'Windows player timed out' }
        $log = Join-Path $results.FullName 'result.txt'
        if (Test-Path $log) { Get-Content $log }
        if ($player.ExitCode -ne 0 -or !(Test-Path $log)) {
            Get-WinEvent -FilterHashtable @{ LogName='Application'; Id=1000,1026; StartTime=(Get-Date).AddMinutes(-4) } -ErrorAction SilentlyContinue |
                Where-Object { $_.Message -match 'GalEverything.exe' } | Select-Object -First 2 -ExpandProperty Message
            throw "Windows player failed ($($player.ExitCode))"
        }
    }
    Write-Host "Built $out"
} finally {
    Pop-Location
}
