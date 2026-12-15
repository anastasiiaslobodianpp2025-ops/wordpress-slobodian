$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
$openssl = Get-Command openssl.exe -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source
if (-not $openssl) {
    $paths = @("$env:ProgramFiles\OpenSSL-Win64\bin\openssl.exe", "$env:ProgramFiles\Git\usr\bin\openssl.exe", 'C:\OpenSSL-Win64\bin\openssl.exe')
    $openssl = $paths | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $openssl) { throw 'Install OpenSSL and add it to PATH.' }
function Invoke-OpenSSL {
    & $openssl @args
    if ($LASTEXITCODE -ne 0) { throw "OpenSSL failed (exit $LASTEXITCODE)." }
}
if (-not (Test-Path '.env')) {
    $rootPassword = Invoke-OpenSSL rand -hex 24
    $userPassword = Invoke-OpenSSL rand -hex 24
    @("MYSQL_DATABASE=wordpress_slobodian", "MYSQL_ROOT_PASSWORD=$rootPassword", "MYSQL_USER=wp_slobodian", "MYSQL_PASSWORD=$userPassword") | Set-Content -Encoding ascii .env
    Write-Host 'Created .env with random passwords.'
}
$key = 'nginx-conf/anastasiia-slobodian.key'
$cert = 'nginx-conf/anastasiia-slobodian.crt'
$renew = (-not (Test-Path $key)) -or (-not (Test-Path $cert))
if (-not $renew) {
    & $openssl x509 -checkend 2592000 -noout -in $cert | Out-Null
    $renew = $LASTEXITCODE -ne 0
}
if ($renew) {
    if (-not (Test-Path $key)) { Invoke-OpenSSL genrsa -out $key 2048 }
    Invoke-OpenSSL req -new -x509 -key $key -out $cert -days 365 -subj '/C=UA/ST=Lviv/L=Lviv/O=LPNU/OU=CAD/CN=anastasiia-slobodian.local' -addext 'subjectAltName=DNS:anastasiia-slobodian.local,DNS:www.anastasiia-slobodian.local'
    Write-Host 'Created or renewed certificate.'
    if (Get-Command docker -ErrorAction SilentlyContinue) {
        $running = docker compose ps --status running --services
        if ($LASTEXITCODE -eq 0 -and $running -contains 'webserver-slobodian') {
            docker compose exec -T webserver-slobodian nginx -t
            if ($LASTEXITCODE -ne 0) { throw 'Nginx config check failed.' }
            docker compose exec -T webserver-slobodian nginx -s reload
            if ($LASTEXITCODE -ne 0) { throw 'Nginx reload failed.' }
        }
    }
} else {
    Write-Host 'Certificate is valid for at least 30 more days.'
}
Invoke-OpenSSL x509 -in $cert -noout -subject -dates
