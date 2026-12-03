<#
.SYNOPSIS
Validate an owner-Windows DPAPI provider bundle, then optionally import via Admin.
.DESCRIPTION
Default PLAN makes no network requests. -Apply prompts for an Admin session,
stages new credentials paused, probes requested enabled keys, and activates only
successful routes. Probes consume provider tokens. No secret is written to disk.
Run on the Windows account that encrypted the bundle, without a transcript or
PowerShell debug tracing. DPAPI CurrentUser files cannot be copied to Linux and
decrypted there. Existing credentials are never replaced by this importer.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$VaultPath,
    [string]$ApiBase = 'https://api.altverse.web.id/api/v1',
    [switch]$Apply,
    [switch]$AllowLocal
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Resolve-AIImportApiBase {
    param([string]$Value, [switch]$AllowLocal)
    $uri = $null
    if (-not [Uri]::TryCreate($Value, [UriKind]::Absolute, [ref]$uri) -or $uri.UserInfo -ne '' -or $uri.Query -ne '' -or $uri.Fragment -ne '' -or $uri.AbsolutePath.TrimEnd('/') -cne '/api/v1') {
        throw 'Alamat API tidak diizinkan.'
    }
    $production = $uri.Scheme -ceq 'https' -and $uri.DnsSafeHost -ceq 'api.altverse.web.id' -and $uri.Port -eq 443
    $local = $AllowLocal -and $uri.Scheme -ceq 'http' -and @('127.0.0.1', 'localhost') -ccontains $uri.DnsSafeHost
    if (-not ($production -or $local)) { throw 'Gunakan API produksi HTTPS atau -AllowLocal untuk HTTP 127.0.0.1/localhost.' }
    return $uri.AbsoluteUri.TrimEnd('/')
}

function Assert-AIImportFields {
    param($Value, [string[]]$Names)
    if ($null -eq $Value) { throw 'Struktur bundle tidak valid.' }
    foreach ($name in $Names) {
        if ($null -eq $Value.PSObject.Properties[$name]) { throw 'Isian bundle wajib belum lengkap.' }
    }
}
function Assert-AIImportInteger {
    param($Value, [int]$Minimum, [int]$Maximum)
    if ((-not ($Value -is [int] -or $Value -is [long])) -or $Value -lt $Minimum -or $Value -gt $Maximum) { throw 'Batas angka bundle tidak valid.' }
}
function Assert-AIImportText {
    param($Value, [int]$Maximum)
    if (-not ($Value -is [string]) -or $Value.Length -lt 1 -or $Value.Length -gt $Maximum -or $Value -cne $Value.Trim() -or $Value -match '\p{Cc}') { throw 'Metadata bundle tidak valid.' }
}
function Assert-AIImportBundle {
    param($Bundle)
    Assert-AIImportFields $Bundle @('format', 'providers')
    if ($Bundle.format -cne 'altverse-provider-import-v1' -or -not ($Bundle.providers -is [Array]) -or $Bundle.providers.Count -lt 1 -or $Bundle.providers.Count -gt 50) { throw 'Format bundle tidak didukung.' }
    $names = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $secrets = New-Object 'System.Collections.Generic.List[string]'
    $metadata = New-Object 'System.Collections.Generic.List[string]'
    $count = 0
    foreach ($provider in $Bundle.providers) {
        Assert-AIImportFields $provider @('name', 'kind', 'endpoint', 'model', 'enabled', 'supports_vision', 'max_output_tokens', 'timeout_seconds', 'keys')
        Assert-AIImportText $provider.name 80
        Assert-AIImportText $provider.model 128
        Assert-AIImportText $provider.endpoint 512
        if (-not $names.Add($provider.name)) { throw 'Nama provider berulang dalam bundle.' }
        if (@('openai_compatible', 'openai_compatible_system', 'openai_responses', 'anthropic', 'gemini') -cnotcontains $provider.kind) { throw 'Format API bundle belum didukung.' }
        if (-not ($provider.enabled -is [bool]) -or -not ($provider.supports_vision -is [bool]) -or $provider.model -match '[\s?#]') { throw 'Model atau status bundle tidak valid.' }
        Assert-AIImportInteger $provider.max_output_tokens 64 16000
        Assert-AIImportInteger $provider.timeout_seconds 10 120
        $endpoint = $null
        if (-not [Uri]::TryCreate($provider.endpoint, [UriKind]::Absolute, [ref]$endpoint) -or $endpoint.Scheme -cne 'https' -or $endpoint.UserInfo -ne '' -or $endpoint.Query -ne '' -or $endpoint.Fragment -ne '') { throw 'Endpoint provider wajib HTTPS tanpa kredensial, query, atau fragmen.' }
        if (-not ($provider.keys -is [Array]) -or $provider.keys.Count -lt 1) { throw 'Setiap provider wajib memiliki key.' }
        $labels = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        $metadata.Add($provider.name); $metadata.Add($provider.kind); $metadata.Add($provider.endpoint); $metadata.Add($provider.model)
        foreach ($key in $provider.keys) {
            Assert-AIImportFields $key @('label', 'secret', 'enabled', 'max_concurrent')
            Assert-AIImportText $key.label 80
            if (-not $labels.Add($key.label)) { throw 'Label key berulang dalam provider.' }
            if (-not ($key.secret -is [string]) -or $key.secret.Length -lt 8 -or $key.secret.Length -gt 4096 -or $key.secret -match '[^\x21-\x7e]' -or -not ($key.enabled -is [bool])) { throw 'Secret atau status key bundle tidak valid.' }
            Assert-AIImportInteger $key.max_concurrent 1 16
            $metadata.Add($key.label); $secrets.Add($key.secret)
            $count++
        }
    }
    if ($count -gt 200) { throw 'Maksimal 200 key per bundle.' }
    foreach ($field in $metadata) {
        foreach ($secret in $secrets) {
            if ($field.Contains($secret)) { throw 'Secret tidak boleh berada dalam metadata.' }
        }
    }
}

function Read-AIImportBundle {
    param([string]$Path)
    $encrypted = $null
    $plain = $null
    $json = $null
    try {
        if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw 'Windows diperlukan.' }
        $fullPath = [IO.Path]::GetFullPath($Path)
        if ($fullPath.StartsWith('\\') -or -not [IO.File]::Exists($fullPath)) { throw 'Vault lokal diperlukan.' }
        $length = (New-Object IO.FileInfo $fullPath).Length
        if ($length -lt 1 -or $length -gt 1MB) { throw 'Ukuran vault tidak valid.' }
        Add-Type -AssemblyName System.Security
        $encrypted = [IO.File]::ReadAllBytes($fullPath)
        $plain = [Security.Cryptography.ProtectedData]::Unprotect($encrypted, $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
        if ($plain.Length -gt 1MB) { throw 'Bundle terlalu besar.' }
        $json = (New-Object Text.UTF8Encoding $false, $true).GetString($plain)
        $bundle = $json | ConvertFrom-Json
        Assert-AIImportBundle -Bundle $bundle
        return $bundle
    } catch {
        throw 'Vault tidak dapat dibaca atau formatnya tidak valid. Gunakan akun Windows pemilik bundle.'
    } finally {
        if ($null -ne $plain) { [Array]::Clear($plain, 0, $plain.Length) }
        if ($null -ne $encrypted) { [Array]::Clear($encrypted, 0, $encrypted.Length) }
        $json = $null
    }
}

function Invoke-AIImportRequest {
    param($Client, [string]$Base, [string]$Method, [string]$Path, [string]$Token, $Body)
    $request = $null; $response = $null; $stream = $null; $buffer = $null; $memory = $null; $bytes = $null; $json = $null; $deadline = $null
    $status = 0
    try {
        $request = New-Object Net.Http.HttpRequestMessage ([Net.Http.HttpMethod]::new($Method)), ($Base + $Path)
        if ($Token -ne '') { $request.Headers.Authorization = New-Object Net.Http.Headers.AuthenticationHeaderValue 'Bearer', $Token }
        if ($null -ne $Body) {
            $json = $Body | ConvertTo-Json -Depth 12 -Compress
            $request.Content = New-Object Net.Http.StringContent $json, ([Text.Encoding]::UTF8), 'application/json'
        }
        $deadline = New-Object Threading.CancellationTokenSource
        $deadline.CancelAfter([TimeSpan]::FromSeconds(150))
        $response = $Client.SendAsync($request, [Net.Http.HttpCompletionOption]::ResponseHeadersRead, $deadline.Token).GetAwaiter().GetResult()
        $status = [int]$response.StatusCode
        if ($status -lt 200 -or $status -ge 300) { throw 'Respons API ditolak.' }
        $stream = $response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
        $memory = New-Object IO.MemoryStream
        $buffer = New-Object byte[] 8192
        while ($true) {
            $readTask = $stream.ReadAsync($buffer, 0, $buffer.Length, $deadline.Token)
            $readTask.Wait($deadline.Token)
            $read = $readTask.GetAwaiter().GetResult()
            if ($read -le 0) { break }
            if ($memory.Length + $read -gt 1MB) { throw 'Respons API terlalu besar.' }
            $memory.Write($buffer, 0, $read)
        }
        $bytes = $memory.ToArray()
        $parsed = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
        if ($null -eq $parsed -or -not ($parsed.success -is [bool]) -or -not $parsed.success) { throw 'Envelope API tidak valid.' }
        if ($null -ne $parsed.PSObject.Properties['data']) { return $parsed.data }
        return $null
    } catch {
        if ($status -eq 409) { throw 'Konfigurasi berubah (HTTP 409). Impor dihentikan tanpa retry atau overwrite.' }
        if ($status -ge 300) { throw ('API menolak permintaan (HTTP ' + $status + '). Periksa rilis, sesi Admin, dan konfigurasi HTTPS.') }
        throw 'Permintaan atau respons API gagal. Tidak ada retry otomatis.'
    } finally {
        if ($null -ne $buffer) { [Array]::Clear($buffer, 0, $buffer.Length) }
        if ($null -ne $bytes) { [Array]::Clear($bytes, 0, $bytes.Length) }
        if ($null -ne $memory) { $memory.Dispose() }
        if ($null -ne $stream) { $stream.Dispose() }
        if ($null -ne $response) { $response.Dispose() }
        if ($null -ne $request) { $request.Dispose() }
        if ($null -ne $deadline) { $deadline.Dispose() }
        $json = $null
    }
}
function Get-AIImportProvider {
    param($Snapshot, [string]$Name)
    Assert-AIImportFields $Snapshot @('providers', 'supported_kinds')
    $matches = @($Snapshot.providers | Where-Object { $_.name -ieq $Name })
    if ($matches.Count -gt 1) { throw 'Nama provider ambigu di Admin. Selesaikan manual sebelum impor.' }
    if ($matches.Count -eq 1) { return $matches[0] }
    return $null
}
function Get-AIImportKey {
    param($Provider, [string]$Label)
    $matches = @($Provider.keys | Where-Object { $_.label -ieq $Label })
    if ($matches.Count -gt 1) { throw 'Label key ambigu di Admin. Selesaikan manual sebelum impor.' }
    if ($matches.Count -eq 1) { return $matches[0] }
    return $null
}
function Assert-AIImportProviderMatch {
    param($Actual, $Desired, [bool]$Enabled)
    Assert-AIImportFields $Actual @('id', 'revision', 'name', 'kind', 'endpoint', 'model', 'enabled', 'supports_vision', 'max_output_tokens', 'timeout_seconds', 'keys')
    foreach ($field in @('name', 'kind', 'endpoint', 'model', 'supports_vision', 'max_output_tokens', 'timeout_seconds')) {
        if ($Actual.$field -cne $Desired.$field) { throw 'Metadata provider dengan nama yang sama berbeda. Tidak ada overwrite otomatis.' }
    }
    if ($Actual.enabled -ne $Enabled -or $Actual.id -lt 1 -or $Actual.revision -lt 1) { throw 'Status atau revisi provider berubah. Periksa Admin sebelum melanjutkan.' }
}
function Assert-AIImportKeyMatch {
    param($Actual, $Desired, [bool]$Enabled)
    Assert-AIImportFields $Actual @('id', 'revision', 'label', 'enabled', 'max_concurrent', 'masked_key')
    $mask = ([string][char]0x2022) * 4 + $Desired.secret.Substring($Desired.secret.Length - 4)
    if ($Actual.label -cne $Desired.label -or $Actual.enabled -ne $Enabled -or $Actual.max_concurrent -ne $Desired.max_concurrent -or $Actual.masked_key -cne $mask -or $Actual.id -lt 1 -or $Actual.revision -lt 1) {
        throw 'Metadata atau mask key dengan label yang sama berbeda. Tidak ada overwrite otomatis.'
    }
}
function New-AIImportProviderBody {
    param($Provider, [bool]$Enabled, [long]$Revision = 0)
    return @{ name = $Provider.name; kind = $Provider.kind; endpoint = $Provider.endpoint; model = $Provider.model; enabled = $Enabled; supports_vision = $Provider.supports_vision; max_output_tokens = $Provider.max_output_tokens; timeout_seconds = $Provider.timeout_seconds; expected_revision = $Revision }
}

function Invoke-AIProviderImport {
    param($Bundle, [string]$Base, [switch]$Apply)
    Assert-AIImportBundle -Bundle $Bundle
    Write-Output $(if ($Apply) { 'APPLY: impor melalui Admin; uji key memakai token provider.' } else { 'PLAN: validasi lokal saja; tanpa login, jaringan, atau perubahan.' })
    foreach ($provider in $Bundle.providers) {
        Write-Output ('Provider: ' + $provider.name + '; model=' + $provider.model + '; format=' + $provider.kind + '; aktif=' + $provider.enabled + '; key=' + $provider.keys.Count)
        foreach ($key in $provider.keys) { Write-Output ('  Label: ' + $key.label + '; aktif=' + $key.enabled + '; konkurensi=' + $key.max_concurrent) }
    }
    if (-not $Apply) { return }

    Add-Type -AssemblyName System.Net.Http
    $handler = New-Object Net.Http.HttpClientHandler
    $handler.AllowAutoRedirect = $false; $handler.UseProxy = $false; $handler.UseCookies = $false
    $client = New-Object Net.Http.HttpClient $handler
    $client.Timeout = [TimeSpan]::FromSeconds(150)
    $token = ''; $refresh = ''; $loginBody = $null; $secure = $null; $bstr = [IntPtr]::Zero
    try {
        $email = Read-Host 'Email Admin'
        if ($email.Length -gt 254 -or $email -notmatch '^[^\s@]+@[^\s@]+\.[^\s@]+$') { throw 'Email Admin tidak valid.' }
        $secure = Read-Host 'Password Admin' -AsSecureString
        try {
            $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
            $loginBody = @{ email = $email; password = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
            $session = Invoke-AIImportRequest -Client $client -Base $Base -Method POST -Path '/auth/login' -Body $loginBody
        } finally {
            if ($null -ne $loginBody) { $loginBody.password = $null; $loginBody = $null }
            if ($bstr -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr); $bstr = [IntPtr]::Zero }
            if ($null -ne $secure) { $secure.Dispose(); $secure = $null }
        }
        Assert-AIImportFields $session @('access_token', 'refresh_token', 'user')
        $token = $session.access_token; $refresh = $session.refresh_token
        if ($session.user.role -cne 'admin' -or $token -notmatch '^[A-Za-z0-9._-]+$' -or $refresh -eq '') { throw 'Sesi Admin yang valid diperlukan.' }
        $session = $null
        $me = Invoke-AIImportRequest -Client $client -Base $Base -Method GET -Path '/auth/me' -Token $token
        if ($me.role -cne 'admin') { throw 'Role Admin diperlukan.' }
        $snapshot = Invoke-AIImportRequest -Client $client -Base $Base -Method GET -Path '/admin/ai/providers' -Token $token
        # Preflight all existing labels before any mutation. Later writes still
        # carry revisions; this is not a cross-request database transaction.
        foreach ($desired in $Bundle.providers) {
            if ($snapshot.supported_kinds -cnotcontains $desired.kind) { throw 'Backend belum mendukung format bundle. Rilis backend terlebih dahulu.' }
            $existing = Get-AIImportProvider $snapshot $desired.name
            if ($null -eq $existing) { continue }
            Assert-AIImportProviderMatch $existing $desired $desired.enabled
            foreach ($key in $desired.keys) {
                $match = Get-AIImportKey $existing $key.label
                if ($null -ne $match) { Assert-AIImportKeyMatch $match $key $key.enabled }
            }
        }
        foreach ($desired in $Bundle.providers) {
            $snapshot = Invoke-AIImportRequest -Client $client -Base $Base -Method GET -Path '/admin/ai/providers' -Token $token
            $provider = Get-AIImportProvider $snapshot $desired.name
            $created = $null -eq $provider
            if ($created) {
                $provider = Invoke-AIImportRequest -Client $client -Base $Base -Method POST -Path '/admin/ai/providers' -Token $token -Body (New-AIImportProviderBody $desired $false)
            }
            $providerEnabled = $(if ($created) { $false } else { $desired.enabled })
            Assert-AIImportProviderMatch $provider $desired $providerEnabled
            $providerRevision = $provider.revision
            $allPassed = $true; $enabledCount = 0; $enabledByLabel = @{}
            foreach ($key in $desired.keys) {
                $snapshot = Invoke-AIImportRequest -Client $client -Base $Base -Method GET -Path '/admin/ai/providers' -Token $token
                $current = Get-AIImportProvider $snapshot $desired.name
                Assert-AIImportProviderMatch $current $desired $providerEnabled
                if ($current.revision -ne $providerRevision) { throw 'Revisi provider berubah selama impor. Hentikan dan periksa Admin.' }
                $existingKey = Get-AIImportKey $current $key.label
                if ($null -ne $existingKey) {
                    Assert-AIImportKeyMatch $existingKey $key $key.enabled
                    Write-Output ('Sudah ada: ' + $key.label + '; metadata dan mask cocok, kesamaan secret tidak diverifikasi; tanpa overwrite atau probe ulang.')
                    $enabledByLabel[$key.label] = $key.enabled
                    if ($key.enabled) { $enabledCount++ }
                    continue
                }
                $keyBody = @{ label = $key.label; api_key = $key.secret; enabled = $false; max_concurrent = $key.max_concurrent; expected_provider_revision = $providerRevision }
                try {
                    $saved = Invoke-AIImportRequest -Client $client -Base $Base -Method POST -Path ('/admin/ai/providers/' + $current.id + '/keys') -Token $token -Body $keyBody
                } finally { $keyBody.api_key = $null; $keyBody = $null }
                Assert-AIImportKeyMatch $saved $key $false
                $enabledByLabel[$key.label] = $false
                if (-not ($desired.enabled -and $key.enabled)) { Write-Output ('Dijeda: ' + $key.label + '; tanpa probe.'); continue }
                $probe = Invoke-AIImportRequest -Client $client -Base $Base -Method POST -Path ('/admin/ai/keys/' + $saved.id + '/test') -Token $token -Body @{ expected_revision = $saved.revision }
                if (-not ($probe.ok -is [bool]) -or -not $probe.ok) {
                    $allPassed = $false
                    Write-Output ('Uji gagal: ' + $key.label + '; tetap dijeda. Periksa status di Admin. HTTP 200 tidak berarti data.ok=true.')
                    continue
                }
                $null = Invoke-AIImportRequest -Client $client -Base $Base -Method PUT -Path ('/admin/ai/keys/' + $saved.id) -Token $token -Body @{ label = $key.label; api_key = ''; enabled = $true; max_concurrent = $key.max_concurrent; expected_revision = $saved.revision }
                $enabledCount++
                $enabledByLabel[$key.label] = $true
                Write-Output ('Uji lulus: ' + $key.label + '; key aktif. Uji ini memeriksa kontrak probe, bukan seluruh kualitas cerita.')
            }
            if ($created -and $desired.enabled -and $allPassed -and $enabledCount -gt 0) {
                $null = Invoke-AIImportRequest -Client $client -Base $Base -Method PUT -Path ('/admin/ai/providers/' + $provider.id) -Token $token -Body (New-AIImportProviderBody $desired $true $providerRevision)
                $providerEnabled = $true
                Write-Output ('Provider aktif: ' + $desired.name)
            } elseif ($created) { Write-Output ('Provider tetap dijeda: ' + $desired.name + '; aktivasi manual setelah pemeriksaan bila diperlukan.') }
            $readback = Invoke-AIImportRequest -Client $client -Base $Base -Method GET -Path '/admin/ai/providers' -Token $token
            $verified = Get-AIImportProvider $readback $desired.name
            Assert-AIImportProviderMatch $verified $desired $providerEnabled
            foreach ($key in $desired.keys) { Assert-AIImportKeyMatch (Get-AIImportKey $verified $key.label) $key $enabledByLabel[$key.label] }
            Write-Output ('Read-back terverifikasi: ' + $desired.name + '; metadata dan mask tersimpan sesuai hasil impor.')
        }
        Write-Output 'Impor selesai. Periksa pool dan jalankan smoke test author sebelum membuka fitur ke pengguna.'
    } finally {
        if ($token -ne '' -and $refresh -ne '') {
            try { $null = Invoke-AIImportRequest -Client $client -Base $Base -Method POST -Path '/auth/logout' -Token $token -Body @{ refresh_token = $refresh } }
            catch { Write-Output 'Sesi import belum dapat dicabut. Keluar atau cabut sesi ini melalui akun Admin.' }
        }
        $token = ''; $refresh = ''; $session = $null
        $client.Dispose(); $handler.Dispose()
    }
}

$bundle = $null
try {
    $base = Resolve-AIImportApiBase -Value $ApiBase -AllowLocal:$AllowLocal
    $bundle = Read-AIImportBundle -Path $VaultPath
    Invoke-AIProviderImport -Bundle $bundle -Base $base -Apply:$Apply
} catch {
    Write-Output 'GAGAL: impor dihentikan. Periksa vault, target API, role Admin, atau konflik di Admin. Perubahan sebelumnya mungkin sudah tersimpan; tidak ada retry, overwrite, rollback data, atau deploy otomatis.'
    if ($MyInvocation.InvocationName -eq '.') { throw 'Impor dihentikan secara aman.' }
    exit 1
} finally {
    if ($null -ne $bundle) {
        foreach ($provider in $bundle.providers) { foreach ($key in $provider.keys) { $key.secret = $null } }
    }
    $bundle = $null
}
