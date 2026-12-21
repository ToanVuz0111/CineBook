param(
    [Parameter(Mandatory)] [ValidatePattern('^CineBook_TV4_Bench_[A-Za-z0-9_]+$')] [string]$Database,
    [Parameter(Mandatory)] [string]$OutputDir,
    [string]$Server = 'localhost'
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$null = New-Item -ItemType Directory -Path $OutputDir
$connection = New-Object System.Data.SqlClient.SqlConnection "Server=$Server;Database=$Database;Integrated Security=true;Encrypt=true;TrustServerCertificate=true;Application Name=CineBook TV4 measurement"
$messages = New-Object 'System.Collections.Generic.List[string]'
$connection.add_InfoMessage({param($sender,$eventArgs) $messages.Add($eventArgs.Message)})
$connection.Open()
$cmd = $connection.CreateCommand()
$cmd.CommandTimeout = 180
function Execute($sql) {
    $cmd.CommandText = $sql
    [void]$cmd.ExecuteNonQuery()
}
$baseline = @{}
try {
    $cmd.CommandText = "SELECT COUNT(*) FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.Payments') AND name='IX_Payments_TransactionUtc'"
    if ($cmd.ExecuteScalar() -ne 0) {throw 'Start from the baseline setup without the reporting index.'}
    foreach ($phase in 'baseline','indexed') {
        if ($phase -eq 'indexed') {Execute (Get-Content -Raw "$root/indexes/02_payment_reporting.sql")}
        foreach ($kind in '01_daily_revenue','02_movie_revenue') {
            $query = Get-Content -Raw "$root/queries/$kind.sql"
            foreach ($window in 'day','month') {
                $end = if ($window -eq 'day') {'2026-12-01T17:00:00'} else {'2026-12-31T17:00:00'}
                $statement = "DECLARE @FromUtc datetime2(3)='2026-11-30T17:00:00', @ToUtcExclusive datetime2(3)='$end'; $query"
                $key = "$kind-$window"
                foreach ($run in 0..4) {
                    # One warmup, three timed executions, one separately instrumented plan.
                    Execute 'SET NOCOUNT ON; SET STATISTICS IO, TIME OFF; SET STATISTICS XML OFF;'
                    if ($run -in 1..3) {Execute 'SET STATISTICS IO, TIME ON'}
                    if ($run -eq 4) {Execute 'SET STATISTICS XML ON'}
                    $messages.Clear()
                    $cmd.CommandText = $statement
                    $reader = $cmd.ExecuteReader()
                    try {
                        $rows = while ($reader.Read()) {
                            $record = [ordered]@{}
                            for ($col=0; $col -lt $reader.FieldCount; $col++) {
                                $value = $reader.GetValue($col)
                                if ($value -is [datetime]) {$value=$value.ToString('yyyy-MM-dd')}
                                $record[$reader.GetName($col)] = if ($value -isnot [DBNull]) {$value}
                            }
                            [pscustomobject]$record
                        }
                        if ($run -eq 4) {
                            if (!$reader.NextResult() -or !$reader.Read()) {throw 'Missing actual execution plan'}
                            $plan = $reader.GetString(0)
                            if ($plan -notmatch 'RunTimeCountersPerThread') {throw 'Missing runtime counters'}
                            [IO.File]::WriteAllText("$OutputDir/$phase-$key.sqlplan",$plan)
                        }
                        while ($reader.NextResult()) {while ($reader.Read()) {}}
                    } finally {$reader.Close()}
                    $json = ConvertTo-Json -InputObject @($rows) -Compress
                    if (!$baseline.ContainsKey($key)) {
                        $baseline[$key]=$json
                        $json | Set-Content -Encoding utf8 "$OutputDir/$key.json"
                    } elseif ($baseline[$key] -cne $json) {throw "Result mismatch: $phase $key run $run"}
                    if ($run -in 1..3) {$messages | Set-Content "$OutputDir/$phase-$key-$run.txt"}
                }
            }
        }
        Execute 'SET STATISTICS XML OFF'
    }
} finally {$connection.Dispose()}
