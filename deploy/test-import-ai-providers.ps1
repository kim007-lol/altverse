# Credential-free regression fixtures. This helper never contacts a provider.
param([string]$TransportBase = '')
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$script:Checks = 0
function Assert-ImportFixture([bool]$Condition, [string]$Name) {
    if (-not $Condition) { throw ('Fixture failed: ' + $Name) }
    $script:Checks++
}
$source = Join-Path $PSScriptRoot 'import-ai-providers.ps1'
Assert-ImportFixture (Test-Path -LiteralPath $source) 'secure importer exists'
$tokens = $null
$parseErrors = $null
$null = [System.Management.Automation.Language.Parser]::ParseFile($source, [ref]$tokens, [ref]$parseErrors)
Assert-ImportFixture (@($parseErrors).Count -eq 0) 'PowerShell syntax'
Add-Type -AssemblyName System.Security
$canary = 'fixture-import-canary-not-a-real-api-key'
$fixtureBundle = [pscustomobject]@{
    format = 'altverse-provider-import-v1'
    providers = @([pscustomobject]@{
        name = 'Fixture Gateway'; kind = 'openai_compatible'; endpoint = 'https://api.example.test/v1/chat/completions'
        model = 'fixture-model'; enabled = $true; supports_vision = $false; max_output_tokens = 1024; timeout_seconds = 30
        keys = @([pscustomobject]@{ label = 'fixture-key'; secret = $canary; enabled = $true; max_concurrent = 1 })
    })
}
$vault = Join-Path ([IO.Path]::GetTempPath()) ('altverse-import-fixture-' + [Guid]::NewGuid().ToString('N') + '.dpapi')
$plain = [Text.Encoding]::UTF8.GetBytes(($fixtureBundle | ConvertTo-Json -Depth 10 -Compress))
try {
    $encrypted = [Security.Cryptography.ProtectedData]::Protect($plain, $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
    [IO.File]::WriteAllBytes($vault, $encrypted)
    $plan = @(. $source -VaultPath $vault)
    Assert-ImportFixture (($plan -join "`n") -match 'PLAN') 'plan is default'
    Assert-ImportFixture (-not (($plan -join "`n").Contains($canary))) 'plan excludes secret'
    if ($TransportBase -ne '') {
        $fixtureBase = Resolve-AIImportApiBase -Value $TransportBase -AllowLocal
        Assert-ImportFixture ($fixtureBase.StartsWith('http://127.0.0.1:')) 'transport fixture strictly loopback'
        Add-Type -AssemblyName System.Net.Http
        $fixtureHandler = New-Object Net.Http.HttpClientHandler
        $fixtureHandler.AllowAutoRedirect = $false; $fixtureHandler.UseProxy = $false; $fixtureHandler.UseCookies = $false
        $fixtureClient = New-Object Net.Http.HttpClient $fixtureHandler
        try {
            $reply = Invoke-AIImportRequest -Client $fixtureClient -Base $fixtureBase -Method POST -Path '/fixture/ok' -Token 'fixture-access-token' -Body @{ api_key = $canary }
            Assert-ImportFixture ($reply.marker -ceq 'fixture') 'HTTP JSON body and envelope work'
            foreach ($path in @('/fixture/redirect', '/fixture/error', '/fixture/oversized')) {
                $rejected = $false
                try { $null = Invoke-AIImportRequest -Client $fixtureClient -Base $fixtureBase -Method GET -Path $path } catch { $rejected = $true; Assert-ImportFixture (-not $_.Exception.Message.Contains($canary)) 'transport error redacted' }
                Assert-ImportFixture $rejected 'redirect/error/oversized response rejected'
            }
        } finally { $fixtureClient.Dispose(); $fixtureHandler.Dispose() }
    }

    foreach ($badBase in @('http://api.altverse.web.id/api/v1', 'https://api.altverse.web.id.evil.test/api/v1', 'https://api.altverse.web.id/api/v1?x=1', 'https://user@api.altverse.web.id/api/v1', 'https://api.altverse.web.id:444/api/v1', 'http://127.0.0.1:8080/api/v1')) {
        $rejected = $false
        try { $null = Resolve-AIImportApiBase -Value $badBase } catch { $rejected = $true }
        Assert-ImportFixture $rejected 'nonallowlisted API base rejected'
    }
    Assert-ImportFixture ((Resolve-AIImportApiBase -Value 'http://127.0.0.1:8080/api/v1' -AllowLocal) -eq 'http://127.0.0.1:8080/api/v1') 'explicit loopback fixture allowed'
    foreach ($badBase in @('http://192.168.1.10:8080/api/v1', 'http://localhost.evil.test/api/v1', 'http://127.0.0.2:8080/api/v1')) {
        $rejected = $false
        try { $null = Resolve-AIImportApiBase -Value $badBase -AllowLocal } catch { $rejected = $true }
        Assert-ImportFixture $rejected 'AllowLocal cannot target another host'
    }
    $leaky = $fixtureBundle | ConvertTo-Json -Depth 10 | ConvertFrom-Json
    $leaky.providers[0].name = $canary
    $rejected = $false
    try { Assert-AIImportBundle -Bundle $leaky } catch { $rejected = $true; Assert-ImportFixture (-not $_.Exception.Message.Contains($canary)) 'validation error redacted' }
    Assert-ImportFixture $rejected 'secret in metadata rejected'

    function Read-Host {
        param([string]$Prompt, [switch]$AsSecureString)
        if ($AsSecureString) { return (ConvertTo-SecureString 'fixture-password-not-real' -AsPlainText -Force) }
        return 'fixture-admin@example.test'
    }
    $script:Requests = New-Object 'System.Collections.Generic.List[object]'
    $script:Providers = New-Object 'System.Collections.Generic.List[object]'
    $script:ProbeOK = $true
    $script:ConflictKey = $false
    $script:LoginRole = 'admin'
    function Invoke-AIImportRequest {
        param($Client, [string]$Base, [string]$Method, [string]$Path, [string]$Token, $Body)
        $revision = $null
        if ($null -ne $Body -and $Body.Contains('expected_provider_revision')) { $revision = $Body.expected_provider_revision }
        if ($null -ne $Body -and $Body.Contains('expected_revision')) { $revision = $Body.expected_revision }
        $script:Requests.Add([pscustomobject]@{ method = $Method; path = $Path; revision = $revision })
        if ($Path -eq '/auth/login') { return [pscustomobject]@{ user = [pscustomobject]@{ role = $script:LoginRole }; access_token = 'fixture-access-token'; refresh_token = 'fixture-refresh-token' } }
        if ($Path -eq '/auth/me') { return [pscustomobject]@{ role = 'admin' } }
        if ($Path -eq '/auth/logout') { return $null }
        if ($Path -eq '/admin/ai/providers' -and $Method -eq 'GET') { return [pscustomobject]@{ supported_kinds = @('openai_compatible'); providers = @($script:Providers.ToArray()) } }
        if ($Path -eq '/admin/ai/providers' -and $Method -eq 'POST') {
            Assert-ImportFixture (-not $Body.enabled) 'new provider staged paused'
            $provider = [pscustomobject]@{ id = 11; revision = 3; name = $Body.name; kind = $Body.kind; endpoint = $Body.endpoint; model = $Body.model; enabled = $false; supports_vision = $Body.supports_vision; max_output_tokens = $Body.max_output_tokens; timeout_seconds = $Body.timeout_seconds; keys = @() }
            $script:Providers.Add($provider)
            return $provider
        }
        if ($Path -eq '/admin/ai/providers/11/keys' -and $Method -eq 'POST') {
            Assert-ImportFixture ($Body.expected_provider_revision -eq 3) 'parent revision sent'
            Assert-ImportFixture (-not $Body.enabled) 'new key staged paused'
            if ($script:ConflictKey) { throw 'HTTP 409: configuration changed.' }
            $key = [pscustomobject]@{ id = 21; provider_id = 11; revision = 5; label = $Body.label; enabled = $false; max_concurrent = $Body.max_concurrent; masked_key = (([string][char]0x2022) * 4 + $Body.api_key.Substring($Body.api_key.Length - 4)); status = 'disabled'; health_status = 'unknown' }
            $script:Providers[0].keys = @($key)
            return $key
        }
        if ($Path -eq '/admin/ai/keys/21/test') {
            Assert-ImportFixture ($Body.expected_revision -eq 5) 'probe key revision sent'
            $script:Providers[0].keys[0].health_status = $(if ($script:ProbeOK) { 'ready' } else { 'forbidden' })
            return [pscustomobject]@{ ok = $script:ProbeOK; key = $script:Providers[0].keys[0] }
        }
        if ($Path -eq '/admin/ai/keys/21' -and $Method -eq 'PUT') {
            Assert-ImportFixture ($Body.expected_revision -eq 5 -and $Body.enabled -and $Body.api_key -eq '') 'key activation changes no secret'
            $script:Providers[0].keys[0].enabled = $true
            $script:Providers[0].keys[0].revision = 6
            return $null
        }
        if ($Path -eq '/admin/ai/providers/11' -and $Method -eq 'PUT') {
            Assert-ImportFixture ($Body.expected_revision -eq 3 -and $Body.enabled) 'provider activation revision sent'
            $script:Providers[0].enabled = $true
            $script:Providers[0].revision = 4
            return $null
        }
        throw 'Unexpected fixture request.'
    }
    $result = @(Invoke-AIProviderImport -Bundle $fixtureBundle -Base 'http://127.0.0.1:8080/api/v1' -Apply)
    Assert-ImportFixture ($script:Providers[0].enabled -and $script:Providers[0].keys[0].enabled) 'successful tested route activated'
    Assert-ImportFixture (-not (($result -join "`n").Contains($canary))) 'apply output excludes secret'
    $priorWrites = @($script:Requests | Where-Object { $_.method -ne 'GET' -and $_.path -notlike '/auth/*' }).Count
    $repeat = @(Invoke-AIProviderImport -Bundle $fixtureBundle -Base 'http://127.0.0.1:8080/api/v1' -Apply)
    $afterWrites = @($script:Requests | Where-Object { $_.method -ne 'GET' -and $_.path -notlike '/auth/*' }).Count
    Assert-ImportFixture ($priorWrites -eq $afterWrites) 'existing exact metadata skipped without write or probe'
    Assert-ImportFixture (($repeat -join "`n") -match 'kesamaan secret tidak diverifikasi') 'idempotent skip is honest'

    $script:Providers[0].keys[0].masked_key = 'different'
    $rejected = $false
    try { $null = Invoke-AIProviderImport -Bundle $fixtureBundle -Base 'http://127.0.0.1:8080/api/v1' -Apply } catch { $rejected = $true }
    Assert-ImportFixture $rejected 'existing label with different mask stops safely'

    $script:Providers.Clear()
    $script:ProbeOK = $false
    $null = Invoke-AIProviderImport -Bundle $fixtureBundle -Base 'http://127.0.0.1:8080/api/v1' -Apply
    Assert-ImportFixture (-not $script:Providers[0].enabled -and -not $script:Providers[0].keys[0].enabled) 'probe data.ok=false remains paused'

    $script:Providers.Clear()
    $paused = $fixtureBundle | ConvertTo-Json -Depth 10 | ConvertFrom-Json
    $paused.providers[0].enabled = $false
    $paused.providers[0].keys[0].enabled = $false
    $before = @($script:Requests | Where-Object { $_.path -like '*/test' }).Count
    $null = Invoke-AIProviderImport -Bundle $paused -Base 'http://127.0.0.1:8080/api/v1' -Apply
    $after = @($script:Requests | Where-Object { $_.path -like '*/test' }).Count
    Assert-ImportFixture ($before -eq $after -and -not $script:Providers[0].enabled -and -not $script:Providers[0].keys[0].enabled) 'disabled inventory skips probe and stays paused'

    $script:LoginRole = 'reader'
    $before = @($script:Requests | Where-Object { $_.path -like '/admin/*' }).Count
    $rejected = $false
    try { $null = Invoke-AIProviderImport -Bundle $fixtureBundle -Base 'http://127.0.0.1:8080/api/v1' -Apply } catch { $rejected = $true }
    $after = @($script:Requests | Where-Object { $_.path -like '/admin/*' }).Count
    Assert-ImportFixture ($rejected -and $before -eq $after) 'nonadmin session rejected before configuration access'
    $script:LoginRole = 'admin'

    $script:Providers.Clear()
    $script:ProbeOK = $true
    $script:ConflictKey = $true
    $before = @($script:Requests | Where-Object { $_.path -eq '/admin/ai/providers/11/keys' }).Count
    $rejected = $false
    try { $null = Invoke-AIProviderImport -Bundle $fixtureBundle -Base 'http://127.0.0.1:8080/api/v1' -Apply } catch { $rejected = $true }
    $after = @($script:Requests | Where-Object { $_.path -eq '/admin/ai/providers/11/keys' }).Count
    Assert-ImportFixture ($rejected -and $after - $before -eq 1) '409 stops without retry'
    Write-Output ('PASS: ' + $script:Checks + ' credential-free importer checks; provider/production network never used.')
} finally {
    [Array]::Clear($plain, 0, $plain.Length)
    if (Test-Path -LiteralPath $vault) { Remove-Item -LiteralPath $vault -Force }
}
