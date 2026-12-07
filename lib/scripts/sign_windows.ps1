param(
    [Parameter(Mandatory = $true)]
    [string[]]$Files
)

$ErrorActionPreference = 'Stop'

$b64 = [string]$env:SIGN_KEYSTORE_BASE64
$storePass = [string]$env:KEYSTORE_PASSWORD
$keyAlias = [string]$env:KEY_ALIAS
$keyPass = [string]$env:KEY_PASSWORD

if ([string]::IsNullOrWhiteSpace($b64) -or [string]::IsNullOrWhiteSpace($storePass)) {
    Write-Host '::warning::SIGN_KEYSTORE_BASE64 or KEYSTORE_PASSWORD not configured; skipping Windows Authenticode signing.'
    exit 0
}

if ([string]::IsNullOrWhiteSpace($keyPass)) {
    $keyPass = $storePass
}

$signtool = @(
    Get-ChildItem -Path 'D:\Program Files (x86)\Windows Kits\10\bin\*\*\signtool.exe', 'C:\Program Files (x86)\Windows Kits\10\bin\*\*\signtool.exe' -ErrorAction SilentlyContinue
) | Sort-Object {
    $archRank = 0
    if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') {
        if ($_.Directory.Name -ieq 'arm64') { $archRank = 3 }
        elseif ($_.Directory.Name -ieq 'x64') { $archRank = 2 }
        elseif ($_.Directory.Name -ieq 'x86') { $archRank = 1 }
    }
    else {
        if ($_.Directory.Name -ieq 'x64') { $archRank = 3 }
        elseif ($_.Directory.Name -ieq 'x86') { $archRank = 2 }
    }
    $verName = $_.Directory.Parent.Name
    "{0}_{1}" -f $archRank, $verName
} -Descending | Select-Object -First 1 -ExpandProperty FullName

if (-not $signtool) {
    throw 'signtool.exe not found in Windows Kits.'
}
Write-Host "Using signtool: $signtool"

$tempRoot = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { [System.IO.Path]::GetTempPath() }
$guid = [System.Guid]::NewGuid().ToString('N')
$srcPath = Join-Path $tempRoot "pilibro_sign_src_$guid.bin"
$pfxPath = Join-Path $tempRoot "pilibro_sign_$guid.pfx"

try {
    $rawBytes = [System.Convert]::FromBase64String($b64.Trim())
    [System.IO.File]::WriteAllBytes($srcPath, $rawBytes)

    # JKS magic header is 0xFEEDFEED; PKCS#12 starts with ASN.1 SEQUENCE (0x30)
    $isJks = ($rawBytes.Length -ge 4) -and ($rawBytes[0] -eq 0xFE) -and ($rawBytes[1] -eq 0xED) -and ($rawBytes[2] -eq 0xFE) -and ($rawBytes[3] -eq 0xED)
    if ($isJks) {
        $keytool = (Get-Command keytool -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source)
        if (-not $keytool -and $env:JAVA_HOME) {
            $cand = Join-Path $env:JAVA_HOME 'bin\keytool.exe'
            if (Test-Path $cand) { $keytool = $cand }
        }
        if (-not $keytool) {
            $keytool = @(
                Get-ChildItem -Path 'D:\Program Files\*\*\bin\keytool.exe', 'C:\Program Files\*\*\bin\keytool.exe' -ErrorAction SilentlyContinue
            ) | Select-Object -First 1 -ExpandProperty FullName
        }
        if (-not $keytool) {
            throw 'Keystore is legacy JKS format but keytool.exe was not found to convert it to PKCS#12.'
        }

        Write-Host "Converting JKS keystore to PKCS#12 using $keytool"
        $ktArgs = @(
            '-importkeystore',
            '-srckeystore', $srcPath,
            '-srcstoretype', 'JKS',
            '-srcstorepass', $storePass,
            '-srckeypass', $keyPass,
            '-destkeystore', $pfxPath,
            '-deststoretype', 'PKCS12',
            '-deststorepass', $storePass,
            '-noprompt'
        )
        if (-not [string]::IsNullOrWhiteSpace($keyAlias)) {
            $ktArgs += @('-srcalias', $keyAlias)
        }
        & $keytool @ktArgs
        if ($LASTEXITCODE -ne 0) {
            throw "keytool conversion failed with exit code $LASTEXITCODE"
        }
    }
    else {
        Write-Host 'Keystore is already PKCS#12; using directly.'
        Copy-Item -Path $srcPath -Destination $pfxPath -Force
    }

    $tsaServers = @(
        'http://timestamp.digicert.com',
        'http://timestamp.sectigo.com',
        'http://timestamp.globalsign.com/tsa/r6advanced1'
    )

    foreach ($file in $Files) {
        $resolved = (Resolve-Path $file).Path
        Write-Host "Signing $resolved ..."
        $signed = $false
        foreach ($tsa in $tsaServers) {
            & $signtool sign /fd sha256 /f $pfxPath /p $storePass /tr $tsa /td sha256 $resolved
            if ($LASTEXITCODE -eq 0) {
                Write-Host "Signed successfully with TSA: $tsa"
                $signed = $true
                break
            }
            Write-Host "::warning::Signing with TSA $tsa failed (exit $LASTEXITCODE), trying next TSA..."
        }
        if (-not $signed) {
            throw "Failed to sign $resolved with all configured TSA servers."
        }
    }
}
finally {
    Remove-Item -Path $srcPath, $pfxPath -Force -ErrorAction SilentlyContinue
}