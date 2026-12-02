param([Parameter(Mandatory=$true)][string]$IPv4,[Parameter(Mandatory=$true)][string]$IPv6,[Parameter(Mandatory=$true)][string]$WanInterface)
$results = @()
foreach ($target in @($IPv4,$IPv6)) {
    foreach ($port in @(22,8080,8443)) {
        Write-Host "Testing ${target}:$port"
        try {
            $r = Test-NetConnection -ComputerName $target -Port $port -WarningAction SilentlyContinue -ErrorAction Stop
            $ok = ($r.InterfaceAlias -eq $WanInterface -and $null -ne $r.SourceAddress -and $r.PingSucceeded -and -not $r.TcpTestSucceeded)
            $row = [PSCustomObject]@{Target=$target;Port=$port;SourceIP=$r.SourceAddress;Interface=$r.InterfaceAlias;Ping=$r.PingSucceeded;Accessible=$r.TcpTestSucceeded;Pass=$ok}
        } catch {
            Write-Warning "Test failed: $($_.Exception.Message)"
            $row = [PSCustomObject]@{Target=$target;Port=$port;SourceIP='';Interface='';Ping=$false;Accessible=$null;Pass=$false}
        }
        $results += $row
        $row | Format-List | Out-Host
    }
}
$results | Format-Table -AutoSize | Out-Host
if ($results.Count -ne 6 -or @($results | Where-Object { -not $_.Pass }).Count -ne 0) { Write-Error 'One or more WAN checks failed or were inconclusive'; exit 1 }
Write-Host 'PASS all six upstream management TCP checks; not a VPN-side or UDP test.'
exit 0
